import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/birthdays/birthday_draft.dart';
import 'package:yuvomi_mobile/core/birthdays/birthday_import.dart';
import 'package:yuvomi_mobile/core/birthdays/birthday_writer.dart';
import 'package:yuvomi_mobile/core/birthdays/birthdays.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart' show contactsArea;
import 'package:yuvomi_mobile/core/db/database.dart';

import '../support/fake_server.dart';

/// Birthdays and the contacts of the household: taking over, linking, and
/// what every refusal sets in motion.
void main() {
  test('the link goes only where it changed', () {
    final draft = BirthdayDraft(
      name: 'Petra',
      birthDate: DateTime.utc(1975, 3, 14),
      contactId: 3,
    );
    expect(birthdayBody(draft, null)['contact_id'], 3);
    expect(
      birthdayBody(draft.copyWith(contactId: () => null), null),
      isNot(contains('contact_id')),
    );
    expect(birthdayBody(draft, draft), isEmpty);
    expect(birthdayBody(draft.copyWith(contactId: () => null), draft), {
      'contact_id': null,
    });
  });

  test('the contacts a birthday may be linked to', () {
    final contacts = [
      {'id': 1, 'name': 'Ada', 'family_user_id': 1},
      {'id': 3, 'name': 'Petra Özdemir'},
      {'id': 4, 'name': 'Onkel Paul'},
      {'id': 6, 'name': 'Hausarzt'},
      {'key': 'doctor', 'name': null},
    ];
    final birthdays = [
      {
        'id': 5,
        'name': 'Onkel Paul',
        'birth_date': '1958-01-03',
        'contact_id': 4,
      },
      {'id': 6, 'name': 'Petra', 'birth_date': '1975-03-14', 'contact_id': 3},
    ];
    expect(
      [for (final c in freeContactsFor(null, contacts, birthdays)) c.id],
      [6],
    );
    expect(
      [for (final c in freeContactsFor(6, contacts, birthdays)) c.id],
      [6, 3],
    );
    expect(birthdayOfContact(birthdays, 4)?.id, 5);
    expect(birthdayOfContact(birthdays, 6), isNull);
  });

  test('an anniversary shares a contact and takes it from no birthday', () {
    final contacts = [
      {'id': 3, 'name': 'Petra'},
      {'id': 4, 'name': 'Paul'},
    ];
    final days = [
      {'id': 5, 'name': 'Paul', 'birth_date': '1958-01-03', 'contact_id': 4},
      {
        'id': 6,
        'name': 'Hochzeit',
        'kind': 'anniversary',
        'birth_date': '2017-01-12',
        'contact_id': 3,
      },
    ];
    List<int?> free({bool shared = false}) => [
      for (final c in freeContactsFor(null, contacts, days, shared: shared))
        c.id,
    ];
    expect(free(), [3]);
    expect(free(shared: true), [4, 3]);
    expect(birthdayOfContact(days, 3), isNull);
  });

  group('on the server', () {
    late FakeServer server;
    late AppDatabase db;
    late AreaStore store;
    late BirthdayWriter writer;
    var refreshed = 0;
    var rights = 0;

    setUp(() {
      refreshed = rights = 0;
      server = FakeServer()..clock = () => DateTime.utc(2026, 12, 13, 12);
      db = AppDatabase(NativeDatabase.memory());
      store = AreaStore(db);
      writer = BirthdayWriter(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        store: store,
        refresh: () async => refreshed++,
        refreshRights: () async => rights++,
        sessionEnded: () async {},
      );
    });

    tearDown(() => db.close());

    int contact(String name, {String? birthday, bool noYear = false}) {
      final id = server.addContact(name);
      server.contacts.last
        ..['birthday'] = birthday
        ..['birthday_year_unknown'] = noYear;
      return id;
    }

    test('reads the candidates, with a birthday of the same name to link '
        'instead', () async {
      final petra = contact('Petra Özdemir', birthday: '1975-03-14');
      final paul = contact('Onkel Paul', birthday: '1958-01-03');
      contact('Hausarzt');
      final paulsDay = server.addBirthday('Onkel Paul', '1958-01-03');

      final got = await writer.candidates();
      final rows = {for (final c in got.candidates!.withBirthday) c.id: c};
      expect(rows[petra]!.alreadyImported, isFalse);
      expect(rows[petra]!.suggestedBirthdayId, isNull);
      expect(rows[paul]!.suggestedBirthdayId, paulsDay);
      expect(rows[paul]!.birthday, DateTime.utc(1958, 1, 3));
      expect(got.candidates!.withoutBirthday, ['Hausarzt']);
    });

    test('takes over in batches of 500 and links', () async {
      final petra = contact('Petra Özdemir', birthday: '1975-03-14');
      final lina = contact('Lina', birthday: '2000-08-02', noYear: true);
      final outcome = await writer.importContacts([
        petra,
        lina,
        for (var i = 0; i < 499; i++) 9000 + i,
      ]);
      expect(outcome.imported, 2);
      expect(outcome.failure, isNull);
      expect(
        server.requests.where((r) => r == 'POST /birthdays/import'),
        hasLength(2),
      );
      expect(server.birthdays.map((b) => b['contact_id']), [petra, lina]);
      expect(server.birthdays.last['year_unknown'], 1);
      expect(refreshed, 1);

      final paul = contact('Onkel Paul', birthday: '1958-01-03');
      final day = server.addBirthday('Onkel Paul', '1958-01-03');
      expect(await writer.link(day, paul), isNull);
      expect(server.bodies['PUT /birthdays/$day'], {'contact_id': paul});
      final kept = birthdayOf(await store.read(birthdaysArea), day)!;
      expect(kept.contactId, paul);
      expect(await writer.link(day, null), isNull);
      expect(server.birthdays.last['contact_id'], isNull);
    });

    test('the contact keeps its name after a change: the server names it in '
        'the list only', () async {
      final paul = contact('Paul Meier');
      final day = server.addBirthday('Onkel Paul', '1958-01-03');
      Future<Birthday> held() async =>
          birthdayOf(await store.read(birthdaysArea), day)!;
      await store.put(contactsArea, '$paul', {'id': paul, 'name': 'Paul M.'});

      expect(await writer.link(day, paul), isNull);
      expect((await held()).contactName, 'Paul M.');

      // Without the contacts the name stays that of the list before.
      await store.remove(contactsArea, '$paul');
      final before = BirthdayDraft.of(await held());
      expect(
        await writer.update(day, before.copyWith(name: 'Paul'), before),
        isNull,
      );
      expect((await held()).name, 'Paul');
      expect((await held()).contactName, 'Paul M.');

      expect(await writer.link(day, null), isNull);
      expect((await held()).contactName, isNull);
    });

    test('a refusal of a link says why', () async {
      final paul = contact('Onkel Paul', birthday: '1958-01-03');
      final taken = server.addBirthday(
        'Onkel Paul',
        '1958-01-03',
        fields: {'contact_id': paul},
      );
      final oma = server.addBirthday('Oma Grete', '1941-12-20');
      final ada = server.addBirthday(
        'Ada',
        '1988-12-14',
        fields: {'family_user_id': 1},
      );
      expect(taken, isNot(oma));

      expect(await writer.link(oma, paul), BirthdayFailure.contactTaken);
      expect(await writer.link(ada, paul), BirthdayFailure.memberNotLinkable);
      expect(await writer.link(oma, 999), BirthdayFailure.contactMissing);

      server.areaAccess['contacts'] = 'none';
      expect(await writer.link(oma, paul), BirthdayFailure.contactsDenied);
      expect(rights, 1);
      expect(
        (await writer.candidates()).failure,
        BirthdayFailure.contactsDenied,
      );
      // Taking the link away needs no contacts.
      expect(await writer.link(taken, null), isNull);
    });
  });
}
