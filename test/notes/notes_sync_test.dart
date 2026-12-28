import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/notes/notes.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// How the notes reach the device and stay in line with the server.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late AreaStore store;
  late DateTime now;

  ApiClient api() => ApiClient(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    httpClient: server.client,
  );

  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime.utc(2026, 11, 28, 12);
    server = FakeServer()..clock = () => now;
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: api(),
      clock: () => now,
    )..readableModules = const {'shopping', 'tasks', 'notes'};
    server
      ..addNote('Name: Gast', title: 'WLAN Gäste', pinned: true)
      ..addNote('- [ ] Pässe', title: 'Packliste', at: 5)
      ..addNote('Geschenkidee', by: 4, private: true, at: 6)
      ..addNote('- [ ] Lego', title: 'Wunschzettel', by: 4, at: 7);
  });

  tearDown(() => db.close());

  int reads() => server.requests.where((r) => r == 'GET /notes').length;
  Future<List<String>> held() async => [
    for (final row in await store.read(notesArea))
      if (!isNoteCategoryRow(row)) noteRowId(row)!,
  ];
  Future<List<NoteCategory>> catalogue() async =>
      noteCategoriesOf(await store.read(notesArea));

  // The pinned one, then the one changed last; not the private note of
  // somebody else.
  const all = ['1', '4', '2'];

  test('a run reads the notes the account may see', () async {
    await engine.run();

    expect(await held(), all);
    expect(await store.watchLoaded(notesArea).first, isTrue);
    final rows = await store.read(notesArea);
    expect(rows.any((row) => row.containsKey('creator_avatar')), isFalse);
  });

  test('a run reads the categories the account sees, whose they are and '
      'whether it may manage those of the household', () async {
    final home = server.addNoteCategory('Haushalt', household: true);
    final own = server.addNoteCategory('Privat');
    server.addNoteCategory('Geheim', owner: 4);
    server.addNote('Mit Kategorien', at: 8, categoryIds: [home, own]);

    await engine.run();

    expect(await catalogue(), [
      NoteCategory(id: home, name: 'Haushalt', household: true),
      NoteCategory(id: own, name: 'Privat'),
    ]);
    final rows = await store.read(notesArea);
    expect(canManageHouseholdCategories(rows), isFalse);
    final note = notesOf(rows).firstWhere((n) => n.content == 'Mit Kategorien');
    expect(note.categoryIds, {home, own});

    server.notesManageHousehold = true;
    await engine.run(fresh: true);
    expect(canManageHouseholdCategories(await store.read(notesArea)), isTrue);
  });

  test('a category deleted elsewhere goes, a renamed one carries its new '
      'name', () async {
    final home = server.addNoteCategory('Haushalt', household: true);
    final own = server.addNoteCategory('Privat');
    await engine.run();
    server
      ..noteCategories.removeWhere((category) => category['id'] == own)
      ..noteCategories.first['name'] = 'Zuhause';

    await engine.run(fresh: true);

    expect(await catalogue(), [
      NoteCategory(id: home, name: 'Zuhause', household: true),
    ]);
    expect(await held(), all);
  });

  test('two runs within ten minutes read once, one somebody asked for '
      'reads at once', () async {
    await engine.run();
    now = now.add(const Duration(minutes: 5));
    await engine.run();
    expect(reads(), 1);

    await engine.run(fresh: true);
    expect(reads(), 2);
  });

  test('a note deleted elsewhere goes, a new one comes', () async {
    await engine.run();
    server
      ..notes.removeWhere((note) => note['id'] == 2)
      ..addNote('Neu', at: 9);

    await engine.run(fresh: true);

    expect(await held(), ['1', '5', '4']);
  });

  test('without a connection the last state stays', () async {
    await engine.run();
    server.offline = true;

    await expectLater(engine.run(fresh: true), throwsA(isA<ApiException>()));

    expect(await held(), all);
  });

  test('an error of the server keeps the last state and lets the run get '
      'through', () async {
    await engine.run();
    final readAt = await db.readMeta(AreaStore.readAtKey(notesArea));
    server
      ..areaBroken.add('notes')
      ..notes.clear();
    now = now.add(const Duration(minutes: 11));

    final report = await engine.run();

    expect(report.busy, isFalse);
    expect(await held(), all);
    expect(await db.readMeta(AreaStore.readAtKey(notesArea)), readAt);
  });

  test('a refusal takes the notes off the device and is '
      'reported', () async {
    await engine.run();
    server.areaAccess['notes'] = 'none';

    final report = await engine.run(fresh: true);

    expect(report.forbiddenModules, contains('notes'));
    expect(await held(), isEmpty);
    expect(await store.watchLoaded(notesArea).first, isFalse);
  });

  test('an account without the right reads nothing and keeps '
      'nothing', () async {
    await engine.run();
    engine.readableModules = const {'shopping', 'tasks'};

    await engine.run(fresh: true);

    expect(reads(), 1);
    expect(await held(), isEmpty);
  });

  test('a run in the background reads the notes as well', () async {
    final store = MemorySessionStore(
      Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        account: const Account(
          user: SessionUser(
            id: 1,
            username: 'ada',
            displayName: 'Ada',
            avatarColor: '#FF2D55',
          ),
          modules: {'tasks': 'write', 'shopping': 'write', 'notes': 'read'},
        ),
      ),
    );

    final outcome = await runBackgroundSync(
      store: store,
      db: db,
      notifier: FakeNotifier(),
      jobs: FakeJobs(),
      httpClient: server.client,
      clock: () => now,
      texts: () => lookupAppLocalizations(const Locale('de')),
    );

    expect(outcome, BackgroundOutcome.synced);
    expect(await held(), all);
  });
}
