import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/documents/document_uploader.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/core/tasks/task_documents.dart';
import 'package:yuvomi_mobile/features/tasks/task_documents_section.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/leave_page.dart';
import '../support/memory_session_store.dart';

/// The documents of a task: read, attached, uploaded, unlinked.
void main() {
  late FakeServer server;
  late AppDatabase db;

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  List<Override> overrides({
    String access = 'write',
    int me = 1,
    String documents = 'write',
  }) => [
    sessionStoreProvider.overrideWithValue(
      MemorySessionStore(
        Session(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          account: Account(
            user: SessionUser(
              id: me,
              username: me == 1 ? 'ada' : 'ben',
              displayName: me == 1 ? 'Ada' : 'Ben',
              avatarColor: '#FF2D55',
            ),
            modules: {'tasks': access, 'documents': documents},
          ),
        ),
      ),
    ),
    databaseProvider.overrideWithValue(db),
    httpClientFactoryProvider.overrideWithValue(() => server.client),
    reminderNotifierProvider.overrideWithValue(FakeNotifier()),
    backgroundJobsProvider.overrideWithValue(FakeJobs()),
  ];

  Future<ProviderContainer> container({int me = 1}) async {
    final c = ProviderContainer(overrides: overrides(me: me));
    addTearDown(c.dispose);
    await c.read(authProvider.future);
    return c;
  }

  late int hedge;
  late int bill;
  late int manual;
  late int secret;

  setUp(() {
    // Ada's task, and three documents: two of the family, one private one
    // of Ben's.
    hedge = server.addTask('Hecke schneiden');
    bill = server.addDocument('Rechnung Heizung');
    manual = server.addDocument('Anleitung Rasenmäher', mime: 'text/plain');
    secret = server.addDocument('Ben privat', visibility: 'private', by: 2);
  });

  TaskRow row(
    int serverId, {
    String visibility = 'all',
    String assignees = '[]',
    int by = 1,
  }) => TaskRow(
    id: 1,
    serverId: serverId,
    title: 'Hecke schneiden',
    category: 'misc',
    priority: 'none',
    status: 'open',
    assigneeIds: assignees,
    createdBy: by,
    isRecurring: false,
    recurrenceFromCompletion: false,
    rotationPool: '[]',
    points: 0,
    visibility: visibility,
    locked: false,
    countdown: false,
    isRoutine: false,
    tags: '[]',
    externalSource: 'local',
    pendingDelete: false,
  );

  Matcher fails(TaskDocumentFailure failure) => throwsA(
    isA<TaskDocumentException>().having((e) => e.failure, 'failure', failure),
  );

  group('the documents of a task', () {
    test('are listed by name, only those the account sees', () async {
      server.taskDocumentLinks[hedge] = [bill, manual, secret];
      final c = await container();

      final linked = await c.read(taskDocumentsServiceProvider).linked(hedge);

      expect(linked.map((d) => d.name), [
        'Anleitung Rasenmäher',
        'Rechnung Heizung',
      ]);
      expect(linked.first.mimeType, 'text/plain');
      expect(linked.first.fileSize, 4);
    });

    test('one attached keeps what the account does not see', () async {
      server.taskDocumentLinks[hedge] = [secret];
      final c = await container();
      final documents = c.read(taskDocumentsServiceProvider);

      final now = await documents.attach(hedge, bill);

      expect(now.map((d) => d.id), [bill]);
      expect(server.bodies['PUT /tasks/$hedge/documents'], {
        'document_ids': [bill],
      });
      expect(server.taskDocumentLinks[hedge], unorderedEquals([secret, bill]));

      final puts = server.requests.where((r) => r.startsWith('PUT')).length;
      await documents.attach(hedge, bill);
      expect(
        server.requests.where((r) => r.startsWith('PUT')),
        hasLength(puts),
      );
    });

    test('one unlinked stays a document', () async {
      server.taskDocumentLinks[hedge] = [bill, manual];
      final c = await container();

      final now = await c
          .read(taskDocumentsServiceProvider)
          .detach(hedge, manual);

      expect(now.map((d) => d.id), [bill]);
      expect(server.documents.any((d) => d['id'] == manual), isTrue);
    });

    test('somebody else locked task refuses, a private one is gone', () async {
      final locked = server.addTask('Ada gesperrt', locked: true);
      final private = server.addTask('Ada geheim', visibility: 'private');
      server.userId = 2;
      final c = await container(me: 2);
      final documents = c.read(taskDocumentsServiceProvider);

      await expectLater(
        documents.attach(locked, bill),
        fails(TaskDocumentFailure.locked),
      );
      await expectLater(
        documents.linked(private),
        fails(TaskDocumentFailure.gone),
      );
    });

    test('without the right to read documents', () async {
      server.tasksReadDocuments = false;
      final c = await container();

      await expectLater(
        c.read(taskDocumentsServiceProvider).linked(hedge),
        fails(TaskDocumentFailure.noDocuments),
      );
    });

    test('without a connection', () async {
      server.offline = true;
      final c = await container();

      await expectLater(
        c.read(taskDocumentsServiceProvider).attach(hedge, bill),
        fails(TaskDocumentFailure.offline),
      );
    });
  });

  group('a file uploaded for a task', () {
    late Directory root;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('yuvomi-task-document');
    });

    tearDown(() => root.delete(recursive: true));

    Future<TaskDocumentUpload> upload(ProviderContainer c, TaskRow task) async {
      final path = '${root.path}/zettel.pdf';
      await File(path).writeAsBytes(const [37, 80, 68, 70]);
      return TaskDocumentUpload(
        uploader: DocumentUploader(
          api: ApiClient(
            server: Uri.parse('https://yuvomi.test'),
            credential: server.credential,
            httpClient: server.client,
          ),
          store: AreaStore(db),
          refresh: () async {},
          refreshRights: () async {},
          sessionEnded: () async {},
        ),
        documents: c.read(taskDocumentsServiceProvider),
        task: task,
        file: SharedFile(
          path: path,
          name: 'zettel.pdf',
          size: 4,
          mime: 'application/pdf',
        ),
      );
    }

    Future<Map<String, dynamic>> run(
      TaskDocumentUpload upload, {
      String key = 'k1',
    }) async {
      final outcome = await upload.run(
        name: 'Zettel',
        category: 'other',
        folderName: 'Aufgaben',
        key: key,
      );
      expect(outcome.upload, isNull);
      expect(outcome.attach, isNull);
      return server.documents.last;
    }

    test('lies in the folder "Aufgaben" and hangs at the task', () async {
      final c = await container();

      final filed = await run(await upload(c, row(hedge)));

      expect(filed['name'], 'Zettel');
      expect(filed['visibility'], 'family');
      final folder = server.documentFolders.singleWhere(
        (f) => f['module_key'] == 'tasks',
      );
      expect(folder['name'], 'Aufgaben');
      expect(filed['folder_id'], folder['id']);
      expect(server.taskDocumentLinks[hedge], [filed['id']]);
    });

    test('is as visible as the task', () async {
      final c = await container();

      final mine = await run(
        await upload(c, row(hedge, visibility: 'private')),
      );
      expect(mine['visibility'], 'private');

      final ours = await run(
        await upload(
          c,
          row(hedge, visibility: 'assignees', assignees: '[2]', by: 1),
        ),
        key: 'k2',
      );
      expect(ours['visibility'], 'restricted');
      expect(ours['allowed_member_ids'], unorderedEquals([1, 2]));
    });

    test('filed but not attached is only attached the second time', () async {
      final c = await container();
      final task = await upload(c, row(hedge));
      server.tasks[hedge]!['locked'] = 1;
      server.tasks[hedge]!['created_by'] = 2;

      final first = await task.run(
        name: 'Zettel',
        category: 'other',
        folderName: 'Aufgaben',
        key: 'k1',
      );
      expect(first.attach?.failure, TaskDocumentFailure.locked);
      expect(task.filed, isTrue);

      server.tasks[hedge]!['locked'] = 0;
      final second = await task.run(
        name: 'Zettel',
        category: 'other',
        folderName: 'Aufgaben',
        key: 'k2',
      );
      expect(second.attach, isNull);
      expect(
        server.requests.where((r) => r == 'POST /documents'),
        hasLength(1),
      );
    });
  });

  group('the section', () {
    setUpAll(initializeDateFormatting);

    Future<void> show(
      WidgetTester tester, {
      bool mayChange = true,
      String documents = 'write',
    }) async {
      tester.view
        ..physicalSize = const Size(800, 2400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(documents: documents),
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: ListView(
                children: [
                  TaskDocumentsSection(
                    task: row(hedge),
                    mayChange: mayChange,
                    mayUpload: mayChange,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await settle(tester);
    }

    testWidgets('lists the documents and unlinks one', (tester) async {
      server.taskDocumentLinks[hedge] = [bill, manual];
      await show(tester);

      expect(find.text('Dokumente'), findsOneWidget);
      expect(find.text('Anleitung Rasenmäher'), findsOneWidget);
      expect(find.text('Rechnung Heizung'), findsOneWidget);

      await tester.tap(find.byTooltip('Rechnung Heizung entfernen'));
      await settle(tester);

      expect(find.text('Rechnung Heizung'), findsNothing);
      expect(server.taskDocumentLinks[hedge], [manual]);
    });

    testWidgets('unlinking goes on when the page is left', (tester) async {
      server.taskDocumentLinks[hedge] = [bill, manual];
      await show(tester);
      await leaveDuring(
        tester,
        server,
        'PUT',
        () => tester.tap(find.byTooltip('Rechnung Heizung entfernen')),
      );
      expect(server.taskDocumentLinks[hedge], [manual]);
    });

    testWidgets('attaches one that lies under "Documents"', (tester) async {
      await AreaStore(db).replace(documentsArea, [
        for (final d in server.documents.where((d) => d['id'] != secret))
          documentRow(d),
      ], idOf: documentRowId);
      await show(tester);
      expect(find.text('Noch nichts angehängt'), findsOneWidget);

      await tester.tap(find.text('Dokument anhängen'));
      await tester.pumpAndSettle();
      expect(find.text('Datei hochladen'), findsOneWidget);
      await tester.tap(find.text('Vorhandenes Dokument'));
      await tester.pumpAndSettle();
      expect(find.text('Dokument auswählen'), findsOneWidget);
      await tester.tap(find.text('Rechnung Heizung'));
      await settle(tester);

      expect(server.taskDocumentLinks[hedge], [bill]);
      expect(find.text('Rechnung Heizung'), findsOneWidget);
      expect(find.text('Noch nichts angehängt'), findsNothing);
    });

    testWidgets('only shows what may not be changed', (tester) async {
      server.taskDocumentLinks[hedge] = [bill];
      await show(tester, mayChange: false);

      expect(find.text('Rechnung Heizung'), findsOneWidget);
      expect(find.text('Dokument anhängen'), findsNothing);
      expect(find.byTooltip('Rechnung Heizung entfernen'), findsNothing);
    });

    testWidgets('is not there without documents', (tester) async {
      server.tasksReadDocuments = false;
      await show(tester);

      expect(find.text('Dokumente'), findsNothing);
    });

    testWidgets('without a connection', (tester) async {
      server.taskDocumentLinks[hedge] = [bill];
      server.offline = true;
      await show(tester);

      expect(
        find.text('Dokumente konnten nicht geladen werden.'),
        findsOneWidget,
      );
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('Rechnung Heizung'), findsOneWidget);
    });
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}
