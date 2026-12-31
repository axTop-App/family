import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_receipts.dart';
import 'package:yuvomi_mobile/core/budget/budget_writer.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_uploader.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/share/file_out.dart';
import 'package:yuvomi_mobile/core/share/page_out.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_actions.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/budget_receipts_section.dart';
import 'package:yuvomi_mobile/features/budget/budget_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// Takes the files handed out instead of the share menu.
class _Out implements FileOut {
  final shared = <(String, String, String)>[];
  OutOutcome answer = OutOutcome.done;

  @override
  Future<OutOutcome> shareFile(
    String fileName,
    List<int> bytes,
    String mime,
  ) async {
    shared.add((fileName, utf8.decode(bytes), mime));
    return answer;
  }
}

/// Receipts at the entries of the budget, and a month as a CSV file.
void main() {
  setUpAll(initializeDateFormatting);

  group('Modell', () {
    test('the receipts are read with their names; none where the account '
        'may not read the documents', () {
      final entry = BudgetEntry.fromJson({
        'id': 2,
        'title': 'Semmeln',
        'amount': -4.2,
        'date': '2026-12-13',
        'attachments': [
          {'id': 1, 'document_id': 7, 'name': 'Bon Semmeln'},
          {'id': 2, 'document_id': 8, 'original_name': 'bon.pdf'},
          {'id': 3, 'name': 'ohne Dokument'},
        ],
      })!;
      expect(entry.attachments, 3);
      expect(entry.receipts, [
        (documentId: 7, name: 'Bon Semmeln'),
        (documentId: 8, name: 'bon.pdf'),
      ]);
      final hidden = BudgetEntry.fromJson({
        'id': 3,
        'title': 'Miete',
        'amount': -950,
        'date': '2026-12-03',
        'attachments': null,
      })!;
      expect(hidden.receipts, isNull);
    });

    test('a receipt is called as in the web app, the title cut where the '
        'name would be too long', () async {
      final l = await AppLocalizations.delegate.load(const Locale('de'));
      final entry = BudgetEntry.fromJson({
        'id': 2,
        'title': 'Semmeln',
        'amount': -4.2,
        'date': '2026-12-13',
      })!;
      expect(budgetReceiptName(l, entry), 'Beleg: Semmeln (13.12.2026)');
      final long = BudgetEntry.fromJson({
        'id': 2,
        'title': 'x' * 300,
        'amount': -4.2,
        'date': '2026-12-13',
      })!;
      final name = budgetReceiptName(l, long);
      expect(name.length, lessThanOrEqualTo(200));
      expect(name, endsWith('x (13.12.2026)'));
    });
  });

  group('Server', () {
    late FakeServer server;
    late AppDatabase db;
    late ApiClient api;
    late BudgetWriter writer;
    late DocumentUploader uploader;
    late Directory root;
    late int semmeln;
    late int bon;
    var rights = 0;

    setUp(() async {
      rights = 0;
      server = FakeServer()..clock = () => _now;
      db = AppDatabase(NativeDatabase.memory());
      root = await Directory.systemTemp.createTemp('yuvomi-budget-receipt');
      api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
      writer = BudgetWriter(
        api: api,
        refresh: () async {},
        refreshRights: () async => rights++,
        sessionEnded: () async {},
      );
      uploader = DocumentUploader(
        api: api,
        store: AreaStore(db),
        refresh: () async {},
        refreshRights: () async {},
        sessionEnded: () async {},
      );
      semmeln = server.addBudgetEntry('Semmeln', -4.2, '2026-12-13')!;
      server.addBudgetEntry('Miete', -950, '2026-12-03', subcategory: 'rent');
      bon = server.addDocument('Bon Semmeln', category: 'finance');
    });

    tearDown(() async {
      await db.close();
      await root.delete(recursive: true);
    });

    Map<String, dynamic> entry(int id) =>
        server.budgetEntries.firstWhere((e) => e['id'] == id);

    test('the receipts of an entry are set alone, and the answer names '
        'them', () async {
      final answer = await writer.setReceipts(semmeln, [bon]);

      expect(answer.failure, isNull);
      expect(answer.receipts, [(documentId: bon, name: 'Bon Semmeln')]);
      expect(server.bodies['PUT /budget/$semmeln'], {
        'attachment_document_ids': [bon],
      });
      expect(entry(semmeln)['title'], 'Semmeln');
      expect(entry(semmeln)['attachments'], hasLength(1));

      final none = await writer.setReceipts(semmeln, []);
      expect(none.receipts, isEmpty);
      expect(entry(semmeln)['attachments'], isEmpty);
    });

    test('without the right to read the documents the server refuses, and '
        'the rights are read anew', () async {
      server.inventoryReadsDocuments = false;

      final answer = await writer.setReceipts(semmeln, [bon]);

      expect(answer.failure, BudgetWriteFailure.noDocuments);
      expect(rights, 1);
    });

    test('a file becomes a document of the family in the folder of the '
        'budget and a receipt of the entry, filed once', () async {
      final path = '${root.path}/bon.pdf';
      await File(path).writeAsBytes([37, 80, 68, 70]);
      server.budgetEntries.removeWhere((e) => e['id'] == semmeln);
      final upload = BudgetReceiptUpload(
        uploader: uploader,
        writer: writer,
        entry: semmeln,
        held: const [],
        file: SharedFile(path: path, name: 'bon.pdf', size: 4),
      );
      Future<BudgetReceiptOutcome> run() => upload.run(
        name: 'Beleg: Semmeln (13.12.2026)',
        category: budgetReceiptCategory,
        folderName: 'Belege',
        key: 'k1',
      );

      // The entry is gone: filed, not attached.
      final first = await run();
      expect(first.upload, isNull);
      expect(first.attach, BudgetWriteFailure.gone);
      expect(upload.filed, isTrue);
      final filed = server.documents.last;
      expect(filed['name'], 'Beleg: Semmeln (13.12.2026)');
      expect(filed['category'], 'finance');
      expect(filed['visibility'], 'family');
      expect(server.documentFolders.single['module_key'], 'budget');
      expect(server.documentFolders.single['name'], 'Belege');

      // Back again: the second try attaches and files nothing.
      server.budgetEntries.add({
        ...server.budgetEntries.first,
        'id': semmeln,
        'title': 'Semmeln',
        'attachments': <Object>[],
      });
      final posts = server.requests.where((r) => r == 'POST /documents');
      final before = posts.length;
      final second = await run();
      expect(second.attach, isNull);
      expect(second.receipts?.single.documentId, filed['id']);
      expect(posts.length, before);
    });

    test('a first and a last day are read as one CSV file', () async {
      final bytes = await BudgetReader(api)
          .exportRange('2026-12-01', '2026-12-05', null);
      final text = utf8.decode(bytes);
      expect(text, contains('2026-12-03,"Miete",-950.00'));
      expect(server.budgetExports, ['2026-12-01..2026-12-05']);
    });

    test('a month is read as the CSV file of the server', () async {
      final bytes = await BudgetReader(api).export('2026-12', null);
      // With the mark spreadsheets read as UTF-8 by.
      expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
      final text = utf8.decode(bytes);
      expect(text, startsWith('Date,Title,Amount'));
      expect(text, contains('2026-12-03,"Miete",-950.00'));
      expect(server.budgetExports, ['2026-12']);
    });
  });

  group('Oberfläche', () {
    late FakeServer server;
    late AppDatabase db;
    late ApiClient api;
    late SyncEngine engine;
    late _Out out;
    late int semmeln;
    late int bon;
    late int rechnung;

    setUp(() async {
      chosenAppLanguage = 'de';
      out = _Out();
      server = FakeServer()..clock = () => _now;
      db = AppDatabase(NativeDatabase.memory());
      api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
      engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: api,
        clock: () => _now,
      )..readableModules = const {'shopping', 'tasks', 'budget', 'documents'};
      bon = server.addDocument('Bon Semmeln', category: 'finance');
      rechnung = server.addDocument('Rechnung Bäcker', category: 'finance');
      semmeln = server.addBudgetEntry(
        'Semmeln',
        -4.2,
        '2026-12-13',
        attachments: [
          {'id': 1, 'document_id': bon, 'name': 'Bon Semmeln'},
        ],
      )!;
      server
        ..addBudgetEntry('Miete', -950, '2026-12-03')
        ..addBudgetEntry('Kaffee', -7, '2026-11-20');
      await engine.run();
    });

    tearDown(() {
      chosenAppLanguage = null;
      return db.close();
    });

    Future<GoRouter> pump(
      WidgetTester tester, {
      bool readsDocuments = true,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      Future<void> sync() async {
        try {
          await engine.run(fresh: true);
        } on Exception {
          return;
        }
      }

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              appBar: AppBar(
                actions: [
                  Consumer(
                    builder: (context, ref, _) => TextButton(
                      onPressed: () => exportBudgetMonth(context, ref),
                      child: const Text('CSV'),
                    ),
                  ),
                  Consumer(
                    builder: (context, ref, _) => TextButton(
                      onPressed: () => exportBudgetRange(context, ref),
                      child: const Text('Zeitraum'),
                    ),
                  ),
                ],
              ),
              body: const BudgetMonthView(),
            ),
          ),
          GoRoute(
            path: '/more/documents/:id',
            builder: (context, state) =>
                Text('Dokument ${state.pathParameters['id']}'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
            budgetReaderProvider.overrideWithValue(BudgetReader(api)),
            clockProvider.overrideWith(_FixedClock.new),
            budgetRefreshProvider.overrideWithValue(sync),
            budgetMayWriteProvider.overrideWithValue(true),
            budgetReadsDocumentsProvider.overrideWithValue(readsDocuments),
            budgetFilesDocumentsProvider.overrideWithValue(false),
            fileOutProvider.overrideWithValue(out),
            budgetWriterProvider.overrideWithValue(
              BudgetWriter(
                api: api,
                refresh: sync,
                refreshRights: () async {},
                sessionEnded: () async {},
              ),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
      return router;
    }

    List<Object?> held() => [
      for (final receipt
          in server.budgetEntries.firstWhere(
                (e) => e['id'] == semmeln,
              )['attachments']
              as List)
        (receipt as Map)['document_id'],
    ];

    testWidgets('a receipt is attached from the documents of the device and '
        'detached after asking', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Semmeln'));
      await tester.pumpAndSettle();
      expect(find.text('Belege'), findsOneWidget);
      expect(find.text('Bon Semmeln'), findsOneWidget);

      await tester.tap(find.text('Beleg hinzufügen'));
      await tester.pumpAndSettle();
      // Without the right to file documents only what is there.
      expect(find.text('Datei hochladen'), findsNothing);
      await tester.tap(find.text('Vorhandenes Dokument'));
      await tester.pumpAndSettle();
      // What hangs there already is not offered again.
      expect(find.text('Bon Semmeln'), findsOneWidget);
      await tester.tap(find.text('Rechnung Bäcker'));
      await tester.pumpAndSettle();
      expect(held(), [bon, rechnung]);
      expect(find.text('Rechnung Bäcker'), findsOneWidget);

      await tester.tap(find.byTooltip('Beleg lösen').first);
      await tester.pumpAndSettle();
      expect(find.text('Beleg „Bon Semmeln“ lösen?'), findsOneWidget);
      await tester.tap(find.text('Lösen'));
      await tester.pumpAndSettle();
      expect(held(), [rechnung]);
      expect(find.text('Bon Semmeln'), findsNothing);
    });

    testWidgets('the stretch to export begins with the days of the month '
        'shown, also where it starts on another day', (tester) async {
      server.budgetMonthStart = 6;
      await tester.runAsync(() => engine.run(fresh: true));
      await pump(tester);
      // The square glyphs of the test font need the room in the picker.
      tester.view.physicalSize = const Size(2700, 2400);
      await tester.tap(find.text('Zeitraum'));
      await tester.pumpAndSettle();
      final picker = tester.widget<DateRangePickerDialog>(
        find.byType(DateRangePickerDialog),
      );
      expect(
        picker.initialDateRange,
        DateTimeRange(start: DateTime(2026, 12, 6), end: DateTime(2027, 1, 5)),
      );
    });

    testWidgets('a receipt the device holds opens its document', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('Semmeln'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bon Semmeln'));
      await tester.pumpAndSettle();
      expect(find.text('Dokument $bon'), findsOneWidget);
    });

    testWidgets('without the right to read the documents nothing is '
        'attached', (tester) async {
      await pump(tester, readsDocuments: false);
      await tester.tap(find.text('Semmeln'));
      await tester.pumpAndSettle();
      expect(find.text('Bon Semmeln'), findsOneWidget);
      expect(find.text('Beleg hinzufügen'), findsNothing);
      expect(find.byTooltip('Beleg lösen'), findsNothing);
    });

    testWidgets('offline a receipt is not attached, and the app says '
        'why', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Miete'));
      await tester.pumpAndSettle();
      expect(
        find.text('Kassenbon oder Rechnung zu dieser Buchung.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Beleg hinzufügen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vorhandenes Dokument'));
      await tester.pumpAndSettle();
      server.offline = true;
      await tester.tap(find.text('Rechnung Bäcker'));
      await tester.pumpAndSettle();
      // In the sheet: a snack bar of the page would be hidden behind it.
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(
            'Belege anhängen und lösen geht nur mit Verbindung zum Server.',
          ),
        ),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Rechnung Bäcker'), findsNothing);
      server.offline = false;
    });

    testWidgets('the month shown is handed out as a CSV file', (tester) async {
      await pump(tester);
      await tester.tap(find.text('CSV'));
      await tester.pumpAndSettle();
      expect(out.shared.single.$1, 'budget-2026-12.csv');
      expect(out.shared.single.$2, contains('"Semmeln",-4.20'));
      expect(out.shared.single.$3, 'text/csv');

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CSV'));
      await tester.pumpAndSettle();
      expect(out.shared.last.$1, 'budget-2026-11.csv');
      expect(out.shared.last.$2, contains('"Kaffee",-7.00'));
      expect(out.shared.last.$2, isNot(contains('Semmeln')));
    });

    testWidgets('offline, or with nothing that takes the file, the app '
        'says so', (tester) async {
      await pump(tester);
      server.offline = true;
      await tester.tap(find.text('CSV'));
      await tester.pumpAndSettle();
      expect(
        find.text('Der Export braucht Verbindung zum Server.'),
        findsOneWidget,
      );
      expect(out.shared, isEmpty);

      server.offline = false;
      out.answer = OutOutcome.noApp;
      await tester.tap(find.text('CSV'));
      await tester.pumpAndSettle();
      expect(
        find.text('Auf diesem Gerät nimmt keine App die Datei an.'),
        findsOneWidget,
      );
    });
  });
}
