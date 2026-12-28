import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_files.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// How the documents reach the device and stay in line with the server,
/// and what becomes of the files the device keeps.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late AreaStore store;
  late Directory root;
  late DocumentFiles files;
  late DateTime now;

  setUpAll(initializeDateFormatting);

  setUp(() async {
    now = DateTime.utc(2026, 11, 28, 12);
    server = FakeServer()..clock = () => now;
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    root = await Directory.systemTemp.createTemp('yuvomi-documents');
    files = DocumentFiles(() async => root);
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
      clock: () => now,
      documentFiles: files,
    )..readableModules = const {'shopping', 'tasks', 'documents'};
    final insurance = server.addDocumentFolder('Versicherungen');
    server
      ..addDocument('Police', folder: insurance, expires: '2026-12-20')
      ..addDocument('Impfpass', subject: 4)
      ..addDocument('Zeugnis', by: 4)
      ..addDocument('Tagebuch', by: 4, visibility: 'private')
      ..addDocument('Gehalt', by: 4, visibility: 'restricted', allowed: [3])
      ..addDocument('Für mich', by: 4, visibility: 'restricted', allowed: [1])
      ..addDocument('Alter Vertrag', archived: true);
  });

  tearDown(() async {
    await db.close();
    await root.delete(recursive: true);
  });

  // One read of the folders stands for one read of the area.
  int reads() =>
      server.requests.where((r) => r == 'GET /documents/folders').length;
  Future<List<HouseholdDocument>> held() async =>
      documentsOf(await store.read(documentsArea));
  Future<List<String>> names() async => [
    for (final document in await held()) document.name,
  ];
  Future<void> keep(String name) async => files.save(
    (await held()).firstWhere((d) => d.name == name),
    Uint8List.fromList([1, 2, 3]),
  );

  // Not the private one of somebody else, not the one restricted to others,
  // not the archived one.
  const all = ['Für mich', 'Impfpass', 'Police', 'Zeugnis'];

  test('a run reads folders and the documents the account may see, and no '
      'file', () async {
    await engine.run();

    final rows = await store.read(documentsArea);
    expect(await names(), all);
    expect(documentFoldersOf(rows).single.name, 'Versicherungen');
    expect(rows.any((row) => row.containsKey('external_meta')), isFalse);
    expect(await store.watchLoaded(documentsArea).first, isTrue);
    expect(server.requests.where((r) => r.contains('download')), isEmpty);
    expect(await files.heldIds(), isEmpty);
  });

  test('what was put aside is read as well and kept apart, and its file '
      'stays on the device', () async {
    await engine.run();

    final rows = await store.read(documentsArea);
    expect(await names(), isNot(contains('Alter Vertrag')));
    final archived = archivedDocumentsOf(rows).single;
    expect(archived.name, 'Alter Vertrag');
    expect(archived.archived, isTrue);
    expect(server.queries['GET /documents'], {'status': 'archived'});

    await files.save(archived, Uint8List.fromList([1, 2, 3]));
    await engine.run(fresh: true);
    expect(await files.heldIds(), {archived.id});
  });

  test('the documents are read again after ten minutes, or when asked '
      'for', () async {
    await engine.run();
    now = now.add(const Duration(minutes: 9));
    await engine.run();
    expect(reads(), 1);

    now = now.add(const Duration(minutes: 2));
    await engine.run();
    expect(reads(), 2);

    await engine.run(fresh: true);
    expect(reads(), 3);
  });

  test('a document uploaded in the web app is there after the next '
      'read', () async {
    await engine.run();
    server.addDocument('Neu');

    await engine.run(fresh: true);

    expect(await names(), contains('Neu'));
  });

  test('a document the server no longer names leaves the device with its '
      'file; the other files stay', () async {
    await engine.run();
    await keep('Police');
    await keep('Impfpass');
    server.documents.removeWhere((d) => d['name'] == 'Police');

    await engine.run(fresh: true);

    expect(await names(), ['Für mich', 'Impfpass', 'Zeugnis']);
    expect(await files.heldIds(), {2});
  });

  test('an error while reading keeps documents and files and lets the run '
      'go on', () async {
    await engine.run();
    await keep('Police');
    server.areaBroken.add('documents');

    final report = await engine.run(fresh: true);

    expect(report.busy, isFalse);
    expect(await names(), all);
    expect(await files.heldIds(), {1});
  });

  test('a refusal removes documents and files from the device', () async {
    await engine.run();
    await keep('Police');
    server.areaAccess['documents'] = 'none';

    final report = await engine.run(fresh: true);

    expect(report.forbiddenModules, contains('documents'));
    expect(await store.read(documentsArea), isEmpty);
    expect(await files.heldIds(), isEmpty);
  });

  test('an account without the right, or a household that switched the '
      'documents off, keeps nothing', () async {
    await engine.run();
    await keep('Police');
    engine.readableModules = const {'shopping', 'tasks'};

    await engine.run(fresh: true);

    expect(reads(), 1);
    expect(await store.read(documentsArea), isEmpty);
    expect(await files.heldIds(), isEmpty);
  });

  test('a run in the background reads the documents as well and looks '
      'after the files', () async {
    await engine.run();
    await keep('Police');
    server.documents.removeWhere((d) => d['name'] == 'Police');
    now = now.add(const Duration(minutes: 11));
    final sessions = MemorySessionStore(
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
          modules: {'tasks': 'write', 'shopping': 'write', 'documents': 'read'},
        ),
      ),
    );

    final outcome = await runBackgroundSync(
      store: sessions,
      db: db,
      notifier: FakeNotifier(),
      jobs: FakeJobs(),
      httpClient: server.client,
      clock: () => now,
      texts: () => lookupAppLocalizations(const Locale('de')),
      documentFiles: files,
    );

    expect(outcome, BackgroundOutcome.synced);
    expect(await names(), ['Für mich', 'Impfpass', 'Zeugnis']);
    expect(await files.heldIds(), isEmpty);
  });
}
