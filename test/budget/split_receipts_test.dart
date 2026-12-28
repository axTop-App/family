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
import 'package:yuvomi_mobile/core/budget/budget_writer.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_source.dart';
import 'package:yuvomi_mobile/core/documents/document_uploader.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/documents/folder_upload.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/split_expense_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/split_expenses_screen.dart';
import 'package:yuvomi_mobile/features/budget/split_receipts_field.dart';
import 'package:yuvomi_mobile/features/documents/documents_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';
import '../support/split_seed.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

class _Source implements DocumentSource {
  SourcedDocuments answer = const SourcedDocuments();

  @override
  Future<SourcedDocuments> pick(
    List<String> types, {
    int max = documentPickMax,
  }) async => answer;

  @override
  Future<SourcedDocuments> photo() async => answer;

  @override
  Future<SourcedTree?> tree() => throw UnimplementedError();

  @override
  Future<FetchedFile> fetch(TreeFile file) => throw UnimplementedError();
}

const List<SplitMember> _members = [
  (userId: 2, name: 'Ben', role: 'owner', color: null),
  (userId: 1, name: 'Ada', role: 'admin', color: null),
];

/// Receipts of the shared expenses and the proof of a payment.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late BudgetWriter writer;
  late DocumentUploader uploader;
  late Directory root;
  late int bon;
  late int auszug;
  var rights = 0;

  setUp(() async {
    chosenAppLanguage = 'de';
    rights = 0;
    server = FakeServer()..clock = () => _now;
    db = AppDatabase(NativeDatabase.memory());
    root = await Directory.systemTemp.createTemp('yuvomi-split-receipt');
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
    seedSplit(server);
    bon = server.addDocument('Bon Wocheneinkauf', category: 'finance');
    auszug = server.addDocument('Kontoauszug', category: 'finance');
    final store = AreaStore(db);
    for (final row in server.documents) {
      await store.put(documentsArea, documentRowId(row)!, documentRow(row));
    }
  });

  tearDown(() async {
    chosenAppLanguage = null;
    await db.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  Map<String, dynamic> expenseRow(int id) =>
      server.splitExpenses[1]!.firstWhere((e) => e['id'] == id);

  List<Object?> held(int id) => [
    for (final receipt in expenseRow(id)['attachments'] as List)
      (receipt as Map)['document_id'],
  ];

  Future<SharedFile> file(String name) async {
    final path = '${root.path}/$name';
    await File(path).writeAsBytes([37, 80, 68, 70]);
    return SharedFile(path: path, name: name, size: 4);
  }

  group('Entwurf', () {
    test('an expense reads its receipts by name; without the right to read '
        'documents it has none', () {
      final expense = SplitExpense.fromJson({
        ...splitExpenseRow(1, 'Wocheneinkauf', '60.00'),
        'attachments': [
          {'id': 1, 'document_id': 7, 'kind': 'receipt', 'name': 'Bon'},
        ],
      })!;
      expect(expense.receipts, [(documentId: 7, name: 'Bon')]);
      expect(expense.attachments, 1);

      final hidden = SplitExpense.fromJson({
        ...splitExpenseRow(1, 'Wocheneinkauf', '60.00'),
        'attachments': null,
      })!;
      expect(hidden.receipts, isEmpty);
    });

    test('a new expense names its receipts when it has any; a change only '
        'when they differ', () {
      final expense = SplitExpense.fromJson({
        ...splitExpenseRow(
          1,
          'Wocheneinkauf',
          '60.00',
          splits: [(1, 'Ada', '30.00'), (2, 'Ben', '30.00')],
        ),
        'attachments': [
          {'id': 1, 'document_id': 7, 'name': 'Bon'},
        ],
      })!;
      final shown = SplitExpenseDraft.of(expense, _members);
      expect(shown.receipts, [7]);

      // Only the amount: the receipts stay as they are on the server.
      final amount = shown.copyWith(amount: '61,00').expenseBody(shown: shown);
      expect(amount.containsKey('attachment_document_ids'), isFalse);
      expect(amount['converted_amount'], '61.00');

      final added = shown.expenseBody(shown: shown, uploaded: [9]);
      expect(added['attachment_document_ids'], [7, 9]);
      final removed = shown
          .copyWith(receipts: const [])
          .expenseBody(shown: shown);
      expect(removed['attachment_document_ids'], isEmpty);
      expect(shown.copyWith(receipts: const []) == shown, isFalse);

      final fresh = SplitExpenseDraft.fresh(
        group: const SplitGroup(id: 1, name: 'WG', role: 'owner'),
        members: _members,
        me: 2,
        today: '2026-12-13',
      ).copyWith(title: 'Pizza', amount: '24');
      expect(fresh.expenseBody().containsKey('attachment_document_ids'), false);
      expect(fresh.expenseBody().containsKey('converted_amount'), false);
      expect(fresh.expenseBody(uploaded: [9])['attachment_document_ids'], [9]);
    });

    test('a receipt is called as in the web app, cut to fit', () {
      final l = lookupAppLocalizations(const Locale('de'));
      expect(
        splitReceiptName(l, title: 'Pizza', group: 'WG', file: 'bon.pdf'),
        'Beleg: Pizza (WG)',
      );
      expect(
        splitReceiptName(l, title: ' ', group: 'WG', file: 'bon.pdf'),
        'Beleg: bon.pdf (WG)',
      );
      final long = splitReceiptName(
        l,
        title: 'x' * 300,
        group: 'WG',
        file: 'bon.pdf',
      );
      expect(long, hasLength(200));
      expect(long, endsWith('x (WG)'));
      expect(
        splitProofName(l, group: 'WG', file: 'ueberweisung.png'),
        'Zahlungsnachweis WG: ueberweisung.png',
      );
    });
  });

  group('Server', () {
    test('chosen files become documents of the family in the folder of the '
        'shared expenses, each filed once', () async {
      final filing = SplitReceiptFiling(uploader);
      final files = [
        (key: 'k1', file: await file('bon.pdf')),
        (key: 'k2', file: await file('quittung.pdf')),
      ];
      final first = await filing.file(
        files,
        name: (file) => 'Beleg: ${file.name}',
        folderName: 'Gemeinsame Ausgaben',
      );
      expect(first.failure, isNull);
      expect(first.documents, hasLength(2));
      final filed = server.documents.firstWhere(
        (d) => d['id'] == first.documents.first,
      );
      expect(filed['name'], 'Beleg: bon.pdf');
      expect(filed['category'], 'finance');
      expect(filed['visibility'], 'family');
      expect(server.documentFolders.single['module_key'], 'splitExpenses');
      expect(server.documentFolders.single['name'], 'Gemeinsame Ausgaben');

      final posts = server.requests.where((r) => r == 'POST /documents');
      final before = posts.length;
      final second = await filing.file(
        files,
        name: (file) => 'Beleg: ${file.name}',
        folderName: 'Gemeinsame Ausgaben',
      );
      expect(second.documents, first.documents);
      expect(posts.length, before);
    });

    test('a payment carries its proof; without the right to read documents '
        'the server refuses and the rights are read anew', () async {
      final ok = await writer.settleSplit(
        group: 1,
        payer: 2,
        payee: 1,
        amount: '10.00',
        currency: 'EUR',
        proof: auszug,
        key: 'p1',
      );
      expect(ok, isNull);
      expect(
        server
            .bodies['POST /split-expenses/groups/1/settlements']?['proof_document_id'],
        auszug,
      );

      server.inventoryReadsDocuments = false;
      final refused = await writer.settleSplit(
        group: 1,
        payer: 2,
        payee: 1,
        amount: '10.00',
        currency: 'EUR',
        proof: auszug,
        key: 'p2',
      );
      expect(refused, BudgetWriteFailure.noDocuments);
      expect(rights, 1);
    });
  });

  group('Seiten', () {
    late _Source source;
    late SharedFile bonJpg;
    late SharedFile bonPdf;
    late SharedFile png;

    // Files are written before the test: real input and output does not
    // finish inside a widget test unless it is let run.
    setUp(() async {
      source = _Source();
      bonJpg = await file('bon.jpg');
      bonPdf = await file('bon.pdf');
      png = await file('ueberweisung.png');
    });

    /// Lets the reading of a file being filed finish.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 40)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    Future<void> pump(
      WidgetTester tester, {
      bool readsDocuments = true,
      bool filesDocuments = true,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: '/more/budget/split/1',
        routes: [
          GoRoute(
            path: '/more/budget/split/:groupId',
            builder: (context, state) => SplitGroupScreen(
              groupId: int.parse(state.pathParameters['groupId']!),
            ),
          ),
          GoRoute(
            path: '/more/budget/split/:groupId/expense',
            builder: (context, state) => SplitExpenseFormScreen(
              groupId: int.parse(state.pathParameters['groupId']!),
              expense: state.extra as SplitExpense?,
            ),
          ),
          GoRoute(
            path: '/more/documents/:id',
            builder: (context, state) => Scaffold(
              appBar: AppBar(),
              body: Text('Dokument ${state.pathParameters['id']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
            splitReaderProvider.overrideWithValue(SplitReader(api)),
            clockProvider.overrideWith(_FixedClock.new),
            budgetMeProvider.overrideWithValue(2),
            budgetMayWriteProvider.overrideWithValue(true),
            budgetWriterProvider.overrideWithValue(writer),
            budgetReadsDocumentsProvider.overrideWithValue(readsDocuments),
            budgetFilesDocumentsProvider.overrideWithValue(filesDocuments),
            documentUploaderProvider.overrideWithValue(uploader),
            documentSourceProvider.overrideWithValue(source),
            documentDropCacheProvider.overrideWithValue(() async => root),
            budgetHeldProvider.overrideWithValue(const BudgetHeld()),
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
    }

    Finder field(String label) =>
        find.ancestor(of: find.text(label), matching: find.byType(TextField));

    Future<void> scrollTo(WidgetTester tester, Finder target) async {
      await tester.dragUntilVisible(
        target,
        find.byType(ListView),
        const Offset(0, -300),
      );
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
    }

    testWidgets('a new expense takes a document and a file; the file is '
        'filed only on saving, named after the expense', (tester) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Ausgabe hinzufügen'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Titel'), 'Pizza');
      await tester.enterText(field('Betrag'), '24');

      await scrollTo(tester, find.text('Beleg hinzufügen'));
      expect(
        find.text('Kassenbon oder Rechnung zu dieser Ausgabe.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Beleg hinzufügen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vorhandenes Dokument'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kontoauszug'));
      await tester.pumpAndSettle();
      expect(find.text('Kontoauszug'), findsOneWidget);

      source.answer = SourcedDocuments(files: [bonJpg]);
      await scrollTo(tester, find.text('Beleg hinzufügen'));
      await tester.tap(find.text('Beleg hinzufügen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Datei hochladen'));
      await tester.pumpAndSettle();
      expect(find.text('Wird beim Speichern hochgeladen'), findsOneWidget);
      final before = server.documents.length;
      expect(server.documents, hasLength(before));

      await tester.tap(find.text('Speichern'));
      await settle(tester);
      final filed = server.documents.last;
      expect(server.documents, hasLength(before + 1));
      expect(filed['name'], 'Beleg: Pizza (WG)');
      final body = server.bodies['POST /split-expenses/groups/1/expenses']!;
      expect(body['attachment_document_ids'], [auszug, filed['id']]);
      expect(find.text('Ausgabe gespeichert.'), findsOneWidget);
    });

    testWidgets('a receipt is taken off in the form, and only then sent; '
        'the sheet shows receipts by name and opens one', (tester) async {
      expenseRow(1)['attachments'] = [
        {'id': 1, 'document_id': bon, 'name': 'Bon Wocheneinkauf'},
      ];
      await pump(tester);
      await tester.tap(find.text('Wocheneinkauf'));
      await tester.pumpAndSettle();
      expect(find.text('Belege'), findsOneWidget);
      await tester.tap(find.text('Bon Wocheneinkauf'));
      await tester.pumpAndSettle();
      expect(find.text('Dokument $bon'), findsOneWidget);
      await tester.tap(find.byTooltip('Zurück'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Wocheneinkauf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.byTooltip('Bon Wocheneinkauf entfernen'));
      await tester.tap(find.byTooltip('Bon Wocheneinkauf entfernen'));
      await tester.pumpAndSettle();
      expect(find.text('Bon Wocheneinkauf'), findsNothing);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        server
            .bodies['PUT /split-expenses/expenses/1']?['attachment_document_ids'],
        isEmpty,
      );
      expect(held(1), isEmpty);
    });

    testWidgets('a file that cannot be filed keeps the form and its inputs', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Ausgabe hinzufügen'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Titel'), 'Pizza');
      await tester.enterText(field('Betrag'), '24');
      source.answer = SourcedDocuments(files: [bonPdf]);
      await scrollTo(tester, find.text('Beleg hinzufügen'));
      await tester.tap(find.text('Beleg hinzufügen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Datei hochladen'));
      await tester.pumpAndSettle();

      server.offline = true;
      await tester.tap(find.text('Speichern'));
      await settle(tester);
      expect(find.text('Ausgabe hinzufügen'), findsOneWidget);
      expect(server.bodies['POST /split-expenses/groups/1/expenses'], isNull);
      await scrollTo(tester, find.text('Wird beim Speichern hochgeladen'));
      expect(find.text('Wird beim Speichern hochgeladen'), findsOneWidget);
    });

    testWidgets('without the right to read documents there are no receipts '
        'and no proof', (tester) async {
      await pump(tester, readsDocuments: false);
      await tester.tap(find.byTooltip('Ausgabe hinzufügen'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(find.text('Beleg hinzufügen'), findsNothing);
      expect(find.text('Belege'), findsNothing);
      await tester.tap(find.byTooltip('Zurück'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ausgleichen'));
      await tester.pumpAndSettle();
      expect(find.text('Zahlungsnachweis'), findsNothing);
      expect(find.text('Nachweis hinzufügen'), findsNothing);
    });

    testWidgets('a payment takes one proof from the documents', (tester) async {
      await pump(tester, filesDocuments: false);
      await tester.tap(find.text('Ausgleichen'));
      await tester.pumpAndSettle();
      expect(find.text('Zahlungsnachweis'), findsOneWidget);
      expect(
        find.text('Ein Nachweis, etwa der Screenshot der Überweisung.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Nachweis hinzufügen'));
      await tester.pumpAndSettle();
      // Without the right to file documents only what is there.
      expect(find.text('Datei hochladen'), findsNothing);
      await tester.tap(find.text('Vorhandenes Dokument'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kontoauszug'));
      await tester.pumpAndSettle();
      expect(find.text('Kontoauszug'), findsOneWidget);
      // One proof only.
      expect(find.text('Nachweis hinzufügen'), findsNothing);

      await tester.tap(find.widgetWithText(FilledButton, 'Zahlung eintragen'));
      await tester.pumpAndSettle();
      expect(
        server
            .bodies['POST /split-expenses/groups/1/settlements']?['proof_document_id'],
        auszug,
      );
    });

    testWidgets('a proof file is filed when the payment is registered', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('Ausgleichen'));
      await tester.pumpAndSettle();
      source.answer = SourcedDocuments(files: [png]);
      await tester.tap(find.text('Nachweis hinzufügen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Foto aufnehmen'));
      await tester.pumpAndSettle();
      expect(find.text('Wird beim Eintragen hochgeladen'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Zahlung eintragen'));
      await settle(tester);
      final filed = server.documents.last;
      expect(filed['name'], 'Zahlungsnachweis WG: ueberweisung.png');
      expect(
        server
            .bodies['POST /split-expenses/groups/1/settlements']?['proof_document_id'],
        filed['id'],
      );
    });
  });
}
