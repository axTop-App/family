import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/contacts/contact_draft.dart';
import 'package:yuvomi_mobile/core/contacts/contact_failure.dart';
import 'package:yuvomi_mobile/core/contacts/contact_writer.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart';
import 'package:yuvomi_mobile/core/db/database.dart';

import '../support/fake_server.dart';

/// Changing contacts and categories on the server, and what every refusal
/// sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late ContactWriter writer;
  var refreshed = 0;
  var rights = 0;
  var ended = 0;
  var keys = 0;

  ApiClient api() => ApiClient(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    httpClient: server.client,
  );

  /// Brings the device in line with the server, as a sync does.
  Future<void> pull() async {
    final categories = await api().get('/contacts/categories') as Map;
    final rows = <Map<String, dynamic>>[...(categories['data'] as List).cast()];
    for (final contact in server.contacts) {
      rows.add(contactRow(contact, details: contact));
    }
    await store.replace(contactsArea, rows, idOf: contactRowId);
  }

  Future<List<Map<String, dynamic>>> rows() => store.read(contactsArea);
  Future<Contact?> held(int id) async => contactOf(await rows(), id);
  Future<List<String>> categoryKeys() async => [
    for (final c in contactCategoriesOf(await rows())) c.key,
  ];
  Future<ContactCategory> category(String key) async =>
      contactCategoriesOf(await rows()).firstWhere((c) => c.key == key);
  Map<String, dynamic> onServer(int id) =>
      server.contacts.firstWhere((c) => c['id'] == id);
  ContactFailureKind? kind(ContactFailure? failure) => failure?.kind;

  late int doctor;
  late int school;
  late int member;

  setUp(() async {
    refreshed = rights = ended = keys = 0;
    // One by one, as a server before v2.97.0 takes them; the last group
    // of this file is about many at once.
    server = FakeServer()
      ..clock = (() => DateTime.utc(2026, 11, 28, 13))
      ..version = '2.96.0';
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    writer = ContactWriter(
      api: api(),
      store: store,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
      newKey: () => 'fresh-${++keys}',
    );
    doctor = server.addContact(
      'Petra Maria Özdemir',
      category: 'doctor',
      firstName: 'Petra',
      middleName: 'Maria',
      lastName: 'Özdemir',
      prefix: 'Dr.',
      organization: 'Praxis am Park',
      phone: '0221 1',
      phones: [('Praxis', '0221 1'), ('Notfall', '0171 2'), ('other', '3')],
      addresses: [
        {'id': 1, 'label': 'Praxis', 'street': 'Parkstraße 12', 'city': 'Köln'},
      ],
    );
    school = server.addContact(
      'Grundschule Lindenhof',
      category: 'school',
      phone: '0221 998877',
    );
    member = server.addContact(
      'Kind',
      member: 4,
      email: 'kind@example.org',
      emails: [('other', 'kind@example.org')],
    );
    await pull();
  });

  tearDown(() => db.close());

  group('filing several contacts in a row', () {
    final contactPost = RegExp(r'/contacts$');
    List<ContactToFile> three() => [
      (
        draft: const ContactDraft(
          firstName: 'Ada',
          lastName: 'Lovelace',
          prefix: 'Lady',
          phones: [ContactEntry('111', label: 'cell')],
        ),
        key: 'key-ada',
      ),
      (draft: const ContactDraft(lastName: 'Alan Turing'), key: 'key-alan'),
      (
        draft: const ContactDraft(firstName: 'Grace', lastName: 'Hopper'),
        key: 'key-grace',
      ),
    ];
    List<String> names() => [
      for (final contact in server.contacts.skip(3)) contact['name'] as String,
    ];
    Future<bool> noWait(Duration delay, bool Function() cancelled) async =>
        true;

    test('all are filed in their order, each under its key, and the '
        'contacts are read again once', () async {
      final steps = <String>[];
      final result = await writer.createAll(
        three(),
        onProgress: (step, total) => steps.add('$step/$total'),
      );

      expect(result.filed, {0, 1, 2});
      expect(result.failed, isEmpty);
      expect(result.stopped, isNull);
      expect(result.cancelled, isFalse);
      expect(steps, ['1/3', '2/3', '3/3']);
      expect(names(), ['Ada Lovelace', 'Alan Turing', 'Grace Hopper']);
      expect(server.contacts[3]['name_prefix'], 'Lady');
      expect(refreshed, 1);
      // The device holds them before that reading, numbers and all.
      final ada = await held(server.contacts[3]['id'] as int);
      expect(ada?.phones.single.value, '111');
      expect(ada?.phones.single.label, 'cell');

      // Sent again with the same keys, the server files nothing twice.
      final again = await writer.createAll(three());
      expect(again.filed, {0, 1, 2});
      expect(server.contacts, hasLength(6));
    });

    test('a contact the server does not take is kept with its reason, the '
        'others go through', () async {
      server.refusals.add((
        method: 'POST',
        path: contactPost,
        status: 400,
        reason: 'contacts_selected_category_not_found',
      ));

      final result = await writer.createAll(three());

      expect(result.filed, {1, 2});
      expect(result.failed.keys, [0]);
      expect(kind(result.failed[0]), ContactFailureKind.categoryMissing);
      expect(result.stopped, isNull);
      expect(names(), ['Alan Turing', 'Grace Hopper']);
      expect(refreshed, 1);
    });

    test('without a connection the run ends with what went through', () async {
      final all = three();
      await writer.createAll([all[0]]);
      expect(refreshed, 1);

      server.offline = true;
      final rest = await writer.createAll([all[1], all[2]]);

      expect(kind(rest.stopped), ContactFailureKind.offline);
      expect(rest.filed, isEmpty);
      expect(rest.failed, isEmpty);
      expect(names(), ['Ada Lovelace']);
      // Nothing was sent, so there is nothing to read again.
      expect(refreshed, 1);
    });

    test('an answer that never arrives ends the run; the same key files '
        'the contact once', () async {
      server.unanswered.add((method: 'POST', path: contactPost));

      final result = await writer.createAll(three());

      expect(kind(result.stopped), ContactFailureKind.unanswered);
      expect(result.filed, isEmpty);
      expect(names(), ['Ada Lovelace']);
      expect(refreshed, 1);

      final again = await writer.createAll(three());
      expect(again.filed, {0, 1, 2});
      expect(names(), ['Ada Lovelace', 'Alan Turing', 'Grace Hopper']);
    });

    test('a throttled request waits as long as the server says and is '
        'sent again', () async {
      server
        ..retryAfter = 24
        ..failures.add((method: 'POST', path: contactPost, status: 429));
      final waits = <Duration>[];

      final result = await writer.createAll(
        three(),
        wait: (delay, cancelled) async {
          waits.add(delay);
          return true;
        },
      );

      expect(result.filed, {0, 1, 2});
      expect(waits, [const Duration(seconds: 24)]);
      expect(names(), hasLength(3));
    });

    test('throttled again and again the run ends after the third '
        'wait', () async {
      for (var i = 0; i < 4; i++) {
        server.failures.add((method: 'POST', path: contactPost, status: 429));
      }
      final waits = <Duration>[];

      final result = await writer.createAll(
        three(),
        wait: (delay, cancelled) async {
          waits.add(delay);
          return true;
        },
      );

      expect(kind(result.stopped), ContactFailureKind.temporary);
      expect(result.filed, isEmpty);
      expect(waits, const [
        Duration(seconds: 1),
        Duration(seconds: 2),
        Duration(seconds: 4),
      ]);
      expect(names(), isEmpty);
    });

    test('ended by the person before the next contact, and while it '
        'waits', () async {
      var asked = 0;
      final before = await writer.createAll(
        three(),
        cancelled: () => ++asked > 1,
        wait: noWait,
      );
      expect(before.cancelled, isTrue);
      expect(before.stopped, isNull);
      expect(before.filed, {0});
      expect(names(), ['Ada Lovelace']);

      server.failures.add((method: 'POST', path: contactPost, status: 429));
      final waiting = await writer.createAll(
        three().sublist(1),
        wait: (delay, cancelled) async => false,
      );
      expect(waiting.cancelled, isTrue);
      expect(waiting.filed, isEmpty);
      expect(names(), ['Ada Lovelace']);
    });

    test('rights that are gone end the run and are read again', () async {
      server.refusals.add((
        method: 'POST',
        path: contactPost,
        status: 403,
        reason: 'module_read_only',
      ));

      final result = await writer.createAll(three());

      expect(kind(result.stopped), ContactFailureKind.readOnly);
      expect(result.filed, isEmpty);
      expect(rights, 1);
      expect(names(), isEmpty);

      server.failures.add((method: 'POST', path: contactPost, status: 401));
      final out = await writer.createAll(three());
      expect(kind(out.stopped), ContactFailureKind.signedOut);
      expect(ended, 1);
    });
  });

  group('filing a contact', () {
    const draft = ContactDraft(
      firstName: 'Jana',
      lastName: 'Berg',
      category: 'craftsman',
      phones: [
        ContactEntry('0221 5550', label: 'Büro'),
        ContactEntry('0170'),
      ],
    );

    test('the server files it and the device holds it with its numbers '
        'without reading again', () async {
      expect(await writer.create(draft, key: 'k1'), isNull);

      final filed = server.contacts.last;
      expect(filed['name'], 'Jana Berg');
      expect(filed['phone'], '0221 5550');
      expect(server.headers['POST /contacts']!['Idempotency-Key'], 'k1');
      final onDevice = (await held(filed['id'] as int))!;
      expect(onDevice.category, 'craftsman');
      expect(onDevice.phones.map((p) => (p.label, p.value)), [
        ('Büro', '0221 5550'),
        (null, '0170'),
      ]);
      expect(refreshed, 1);
    });

    test('sent twice after an answer that got lost, it is there '
        'once', () async {
      server.unanswered.add((method: 'POST', path: '/contacts'));

      expect(
        kind(await writer.create(draft, key: 'k1')),
        ContactFailureKind.unanswered,
      );
      expect(refreshed, 1);
      expect(await writer.create(draft, key: 'k1'), isNull);

      expect(
        server.contacts.where((c) => c['name'] == 'Jana Berg'),
        hasLength(1),
      );
    });

    test('a key the server knows with another content is given up for a '
        'new one', () async {
      expect(await writer.create(draft, key: 'k1'), isNull);

      expect(
        await writer.create(const ContactDraft(lastName: 'Anders'), key: 'k1'),
        isNull,
      );

      expect(server.headers['POST /contacts']!['Idempotency-Key'], 'fresh-1');
      expect(server.contacts.last['name'], 'Anders');
    });

    test('a category that is gone is said and the contacts are read '
        'again', () async {
      server.contactCategories.removeWhere((c) => c['key'] == 'craftsman');

      expect(
        kind(await writer.create(draft, key: 'k1')),
        ContactFailureKind.categoryMissing,
      );
      expect(refreshed, 1);
      expect(server.contacts, hasLength(3));
    });

    test('without a connection nothing is sent and nothing read', () async {
      server.offline = true;

      expect(
        kind(await writer.create(draft, key: 'k1')),
        ContactFailureKind.offline,
      );
      expect(refreshed, 0);
    });

    test('what the server does not take is said', () async {
      expect(
        kind(
          await writer.create(
            const ContactDraft(
              lastName: 'Berg',
              emails: [ContactEntry('ohne-at')],
            ),
            key: 'k1',
          ),
        ),
        ContactFailureKind.invalid,
      );
    });
  });

  group('many at once, as a server since v2.97.0 takes them', () {
    setUp(() {
      server.version = '2.100.0';
      writer = ContactWriter(
        api: api(),
        store: store,
        refresh: () async => refreshed++,
        refreshRights: () async => rights++,
        sessionEnded: () async => ended++,
      );
    });

    List<ContactToFile> two() => [
      (draft: const ContactDraft(lastName: 'Ada Lovelace'), key: 'key-ada'),
      (draft: const ContactDraft(lastName: 'Alan Turing'), key: 'key-alan'),
    ];

    test('contacts are filed in one request and held at once', () async {
      final steps = <String>[];
      final result = await writer.createAll(
        two(),
        onProgress: (step, total) => steps.add('$step/$total'),
      );

      expect(result.filed, {0, 1});
      expect(result.failed, isEmpty);
      expect(steps, ['2/2']);
      expect(server.requests.where((r) => r.startsWith('POST')), [
        'POST /contacts/import',
      ]);
      expect(server.contacts, hasLength(5));
      expect(refreshed, 1);
    });

    test('contacts are deleted in one request; one of a member stays and '
        'is said', () async {
      final rows = await store.read(contactsArea);
      final all = [for (final row in rows) ?Contact.fromRow(row)];
      final result = await writer.deleteAll(all);

      expect(server.requests.where((r) => r.startsWith('DELETE')), [
        'DELETE /contacts',
      ]);
      expect(server.bodies['DELETE /contacts'], {
        'ids': [for (final c in all) c.id],
      });
      expect(result.deleted, 3);
      expect(result.failure?.kind, ContactFailureKind.memberContact);
      expect([for (final c in server.contacts) c['id']], [member]);
    });
  });

  group('changing a contact', () {
    Future<ContactFailure?> change(
      int id,
      ContactDraft Function(ContactDraft draft) to,
    ) async {
      final contact = (await held(id))!;
      return writer.update(contact, to(ContactDraft.of(contact)));
    }

    ContactDraft withNotes(ContactDraft d, String notes) => ContactDraft(
      firstName: d.firstName,
      lastName: d.lastName,
      category: d.category,
      phones: d.phones,
      emails: d.emails,
      address: d.address,
      birthday: d.birthday,
      birthdayYearUnknown: d.birthdayYearUnknown,
      notes: notes,
    );

    test('a fourth number comes on top, and what the form does not have '
        'stays', () async {
      expect(
        await change(
          doctor,
          (d) => ContactDraft(
            firstName: d.firstName,
            lastName: d.lastName,
            category: d.category,
            phones: [
              ...d.phones,
              const ContactEntry('112', label: 'Not'),
            ],
          ),
        ),
        isNull,
      );

      final now = onServer(doctor);
      expect((now['phones'] as List).map((p) => (p as Map)['value']), [
        '0221 1',
        '0171 2',
        '3',
        '112',
      ]);
      expect(now['organization'], 'Praxis am Park');
      expect(now['name_prefix'], 'Dr.');
      expect(now['middle_name'], 'Maria');
      expect(now['addresses'], hasLength(1));
      expect(server.bodies['PUT /contacts/$doctor']!.keys, ['phone', 'phones']);
      final onDevice = (await held(doctor))!;
      expect(onDevice.phones, hasLength(4));
      expect(onDevice.organization, 'Praxis am Park');
      expect(refreshed, 1);
    });

    test('the only number taken away leaves none, the plain one '
        'neither', () async {
      expect(
        await change(
          school,
          (d) => ContactDraft(lastName: d.lastName, category: d.category),
        ),
        isNull,
      );

      expect(onServer(school)['phone'], isNull);
      expect((await held(school))!.phones, isEmpty);
    });

    test('a new name takes the parts the form does not have '
        'along', () async {
      expect(
        await change(
          doctor,
          (d) => ContactDraft(
            firstName: 'Petra',
            lastName: 'Klein',
            category: d.category,
            phones: d.phones,
          ),
        ),
        isNull,
      );

      expect(onServer(doctor)['name'], 'Petra Maria Klein');
      expect((await held(doctor))!.fullName, 'Dr. Petra Maria Klein');
    });

    test('notes are set and cleared', () async {
      expect(await change(doctor, (d) => withNotes(d, 'Mittwochs zu')), isNull);
      expect((await held(doctor))!.notes, 'Mittwochs zu');

      expect(await change(doctor, (d) => withNotes(d, '')), isNull);
      expect(onServer(doctor)['notes'], isNull);
      expect((await held(doctor))!.notes, isNull);
    });

    test('nothing is sent where nothing changed', () async {
      expect(await change(doctor, (d) => d), isNull);

      expect(server.requests.where((r) => r.startsWith('PUT')), isEmpty);
      expect(refreshed, 0);
    });

    test('the notes of a member are saved and its e-mail addresses left '
        'alone', () async {
      expect(await change(member, (d) => withNotes(d, 'Allergie')), isNull);

      expect(server.bodies['PUT /contacts/$member'], {'notes': 'Allergie'});
      expect(onServer(member)['email'], 'kind@example.org');
      final onDevice = (await held(member))!;
      expect(onDevice.notes, 'Allergie');
      expect(onDevice.isMember, isTrue);
      expect(onDevice.memberColor, '#FF2D55');
    });

    test('a server that protects the e-mail addresses is said and the '
        'contacts are read again', () async {
      server.refusals.add((
        method: 'PUT',
        path: '/contacts/',
        status: 403,
        reason: 'contact_email_protected',
      ));

      expect(
        kind(await change(school, (d) => withNotes(d, 'x'))),
        ContactFailureKind.emailProtected,
      );
      expect(refreshed, 1);
    });

    test('a contact that is gone is taken off the device', () async {
      final contact = (await held(school))!;
      server.contacts.removeWhere((c) => c['id'] == school);

      expect(
        kind(
          await writer.update(
            contact,
            withNotes(ContactDraft.of(contact), 'x'),
          ),
        ),
        ContactFailureKind.gone,
      );
      expect(await held(school), isNull);
    });

    test('a right that was taken away is said and the rights are read '
        'again', () async {
      server.areaAccess['contacts'] = 'read';
      expect(
        kind(await change(school, (d) => withNotes(d, 'x'))),
        ContactFailureKind.readOnly,
      );
      server.areaAccess['contacts'] = 'none';
      expect(
        kind(await change(school, (d) => withNotes(d, 'x'))),
        ContactFailureKind.noAccess,
      );
      expect(rights, 2);
      expect(onServer(school)['notes'], isNull);
    });

    test('a server that cannot right now changes nothing', () async {
      server.failures.add((method: 'PUT', path: '/contacts/', status: 503));
      expect(
        kind(await change(school, (d) => withNotes(d, 'x'))),
        ContactFailureKind.temporary,
      );
      server.failures.add((method: 'PUT', path: '/contacts/', status: 429));
      expect(
        kind(await change(school, (d) => withNotes(d, 'x'))),
        ContactFailureKind.temporary,
      );
      expect(refreshed, 0);
      expect((await held(school))!.notes, isNull);
    });

    test('an answer that got lost is said and the contacts are read '
        'again', () async {
      server.unanswered.add((method: 'PUT', path: '/contacts/'));

      expect(
        kind(await change(school, (d) => withNotes(d, 'x'))),
        ContactFailureKind.unanswered,
      );
      expect(refreshed, 1);
    });

    test('a sign-in that ended is passed on', () async {
      final contact = (await held(school))!;
      server.credential = 'other';

      expect(
        kind(
          await writer.update(
            contact,
            withNotes(ContactDraft.of(contact), 'x'),
          ),
        ),
        ContactFailureKind.signedOut,
      );
      expect(ended, 1);
    });
  });

  group('deleting a contact', () {
    test('it is gone from the server and the device', () async {
      expect(await writer.delete((await held(school))!), isNull);

      expect(server.contacts.map((c) => c['id']), isNot(contains(school)));
      expect(await held(school), isNull);
      expect(refreshed, 1);
    });

    test('one somebody else deleted says so and goes from the '
        'device', () async {
      final contact = (await held(school))!;
      server.contacts.removeWhere((c) => c['id'] == school);

      expect(kind(await writer.delete(contact)), ContactFailureKind.gone);
      expect(await held(school), isNull);
    });

    test('the contact of a member stays and the contacts are read '
        'again', () async {
      expect(
        kind(await writer.delete((await held(member))!)),
        ContactFailureKind.memberContact,
      );
      expect(server.contacts, hasLength(3));
      expect(await held(member), isNotNull);
      expect(refreshed, 1);
    });
  });

  group('categories', () {
    test('a new one stands at the end, with its tone', () async {
      expect(
        await writer.createCategory(
          ' Vereine ',
          color: 'var(--color-danger)',
          key: 'c1',
        ),
        isNull,
      );

      expect(await categoryKeys(), [
        'doctor',
        'school',
        'craftsman',
        'misc',
        'vereine',
      ]);
      final filed = await category('vereine');
      expect(filed.name, 'Vereine');
      expect(filed.color, 'var(--color-danger)');
      expect(await held(doctor), isNotNull);
      expect(refreshed, 1);
    });

    test('a name that is taken is said and nothing filed', () async {
      await writer.createCategory('Vereine', color: null, key: 'c1');

      expect(
        kind(await writer.createCategory('vereine', color: null, key: 'c2')),
        ContactFailureKind.nameTaken,
      );
      expect(server.contactCategories, hasLength(5));
    });

    test('a new tone alone leaves a built-in category its translated '
        'name', () async {
      expect(
        await writer.changeCategory(
          await category('school'),
          color: 'var(--color-warning)',
        ),
        isNull,
      );

      expect(server.bodies['PUT /contacts/categories/school'], {
        'color': 'var(--color-warning)',
      });
      final school = await category('school');
      expect(school.translated, isTrue);
      expect(school.color, 'var(--color-warning)');
      expect(await categoryKeys(), ['doctor', 'school', 'craftsman', 'misc']);
    });

    test('a new name holds from then on, and no tone is none', () async {
      expect(
        await writer.changeCategory(
          await category('school'),
          name: 'Schulen',
          color: null,
        ),
        isNull,
      );

      expect(server.bodies['PUT /contacts/categories/school'], {
        'name': 'Schulen',
        'color': null,
      });
      final school = await category('school');
      expect(school.name, 'Schulen');
      expect(school.translated, isFalse);
      expect(school.color, isNull);
    });

    test('nothing is sent where name and tone stay', () async {
      expect(
        await writer.changeCategory(
          await category('school'),
          color: 'var(--color-success)',
        ),
        isNull,
      );
      expect(server.requests.where((r) => r.startsWith('PUT')), isEmpty);
    });

    test('a new order is the order of the device at once', () async {
      expect(
        await writer.reorderCategories([
          'misc',
          'doctor',
          'school',
          'craftsman',
        ]),
        isNull,
      );

      expect(await categoryKeys(), ['misc', 'doctor', 'school', 'craftsman']);
      expect(groupContacts(await rows()).first.category.key, 'misc');
      expect(await held(school), isNotNull);
    });

    test('one without contacts is deleted', () async {
      expect(await writer.deleteCategory(await category('craftsman')), isNull);

      expect(await categoryKeys(), ['doctor', 'school', 'misc']);
      expect(server.contactCategories, hasLength(3));
    });

    test('one that still has contacts stays, with their number', () async {
      server.addContact('Zweite Schule', category: 'school');

      expect(
        await writer.deleteCategory(await category('school')),
        const ContactFailure(ContactFailureKind.inUse, count: 2),
      );
      expect(await categoryKeys(), contains('school'));
      expect(refreshed, 1);
    });

    test('the last one stays', () async {
      server.contacts.clear();
      server.contactCategories.removeWhere((c) => c['key'] != 'misc');

      expect(
        kind(await writer.deleteCategory(await category('misc'))),
        ContactFailureKind.lastCategory,
      );
    });

    test('one somebody else deleted is said and all is read again', () async {
      final craftsman = await category('craftsman');
      server.contactCategories.removeWhere((c) => c['key'] == 'craftsman');

      expect(
        kind(
          await writer.changeCategory(craftsman, name: 'Handwerk', color: null),
        ),
        ContactFailureKind.categoryGone,
      );
      expect(
        kind(await writer.deleteCategory(craftsman)),
        ContactFailureKind.categoryGone,
      );
      expect(refreshed, 2);
    });

    test('without a connection nothing changes', () async {
      server.offline = true;

      expect(
        kind(await writer.reorderCategories(['misc'])),
        ContactFailureKind.offline,
      );
      expect(
        kind(await writer.createCategory('Neu', color: null, key: 'c1')),
        ContactFailureKind.offline,
      );
      expect(await categoryKeys(), ['doctor', 'school', 'craftsman', 'misc']);
    });

    test('an account that may only read is refused', () async {
      server.areaAccess['contacts'] = 'read';

      expect(
        kind(await writer.createCategory('Neu', color: null, key: 'c1')),
        ContactFailureKind.readOnly,
      );
      expect(rights, 1);
    });
  });
}
