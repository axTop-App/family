import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_draft.dart';
import 'package:yuvomi_mobile/core/budget/budget_writer.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/budget_screen.dart';
import 'package:yuvomi_mobile/features/budget/split_expenses_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';
import '../support/split_seed.dart';

final _now = DateTime(2026, 12, 12, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// The last day of a series, and sharing a new entry with a group.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late ApiClient api;
  late BudgetWriter writer;
  late int start;
  late int coming;

  setUpAll(initializeDateFormatting);

  setUp(() async {
    chosenAppLanguage = 'de';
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
    )..readableModules = const {'shopping', 'tasks', 'budget'};
    writer = BudgetWriter(
      api: api,
      refresh: () async {
        try {
          await engine.run(fresh: true);
        } on Exception {
          return;
        }
      },
      refreshRights: () async {},
      sessionEnded: () async {},
    );
    start = server.addBudgetEntry(
      'Miete',
      -900,
      '2026-10-20',
      category: 'housing',
      subcategory: 'rent_mortgage',
      recurring: true,
    )!;
    server.addBudgetEntry(
      'Miete',
      -900,
      '2026-11-20',
      category: 'housing',
      subcategory: 'rent_mortgage',
      parent: start,
    );
    coming = server.addBudgetEntry(
      'Miete',
      -900,
      '2026-12-20',
      category: 'housing',
      subcategory: 'rent_mortgage',
      parent: start,
    )!;
    seedSplit(server);
    await engine.run();
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  Future<GoRouter> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: BudgetMonthView()),
        ),
        GoRoute(
          path: '/more/budget/new',
          builder: (context, state) => const BudgetFormScreen(),
        ),
        GoRoute(
          path: '/more/budget/edit',
          builder: (context, state) =>
              BudgetFormScreen(entry: state.extra! as BudgetEntry),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
          apiClientProvider.overrideWithValue(api),
          budgetReaderProvider.overrideWithValue(BudgetReader(api)),
          splitReaderProvider.overrideWithValue(SplitReader(api)),
          clockProvider.overrideWith(_FixedClock.new),
          budgetRefreshProvider.overrideWithValue(writer.refresh),
          budgetMayWriteProvider.overrideWithValue(true),
          budgetMeProvider.overrideWithValue(1),
          budgetWriterProvider.overrideWithValue(writer),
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

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  /// Chooses the [day] of the month the calendar shows.
  Future<void> pickDay(WidgetTester tester, String day) async {
    await tester.tap(
      find.descendant(
        of: find.byType(CalendarDatePicker),
        matching: find.text(day),
      ),
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> row(int id) =>
      server.budgetEntries.firstWhere((e) => e['id'] == id);
  bool held(int id) => server.budgetEntries.any((e) => e['id'] == id);
  Future<BudgetEntry> entry(int id) async {
    final answer = await api.get(
      '/budget',
      query: {'month': '${row(id)['date']}'.substring(0, 7)},
    ) as Map;
    return BudgetEntry.fromJson(
      (answer['data'] as List).cast<Map<String, dynamic>>().firstWhere(
        (e) => e['id'] == id,
      ),
    )!;
  }

  /// Ends the series from outside the app.
  Future<void> endOn(String day) =>
      api.put('/budget/$start/series', body: {'end_date': day});

  /// Chooses what the entry is filed under.
  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  final end = find.byKey(const ValueKey('budget series end'));
  final split = find.byKey(const ValueKey('budget split'));

  group('Entwurf', () {
    const draft = BudgetDraft(
      title: 'Kurs',
      amount: '20',
      date: '2026-12-12',
      category: 'food',
      repeat: true,
    );

    test('the end goes along only for a series', () {
      final ended = draft.copyWith(end: () => '2027-03-01');
      expect(
        budgetCreateBody(ended, personal: false)['end_date'],
        '2027-03-01',
      );
      expect(
        budgetCreateBody(draft, personal: false).containsKey('end_date'),
        isFalse,
      );
      expect(
        budgetCreateBody(
          ended.copyWith(repeat: false),
          personal: false,
        ).containsKey('end_date'),
        isFalse,
      );
    });

    test('an end before the beginning is a fault, on the day itself not', () {
      BudgetDraftFault? fault(String end) =>
          draft.copyWith(end: () => end).fault;
      expect(fault('2026-12-11'), BudgetDraftFault.end);
      expect(fault('2026-12-12'), isNull);
      expect(
        draft.copyWith(repeat: false, end: () => '2026-12-11').fault,
        isNull,
      );
    });

    test(
      'a first entry that was moved keeps the day its series begins',
      () async {
        await endOn('2027-01-31');
        row(start)['date'] = '2026-10-22';
        final held = BudgetDraft.of(await entry(start));
        expect(held.end, '2027-01-31');
        expect(held.beginsOn, '2026-10-20');
        // Given another day, the series begins there.
        expect(held.copyWith(date: '2026-10-07').beginsOn, '2026-10-07');
        // An occurrence has no end of its own to change.
        expect(BudgetDraft.of(await entry(coming)).end, isNull);
      },
    );

    test('changing only the end sends nothing else', () async {
      final first = await entry(start);
      final before = BudgetDraft.of(first);
      final after = before.copyWith(end: () => '2027-01-31');
      expect(budgetSeriesBody(first, before, after, personal: false), {
        'end_date': '2027-01-31',
      });
      expect(budgetSeriesBody(first, after, before, personal: false), {
        'end_date': null,
      });
      expect(
        budgetSeriesBody(
          first,
          before,
          after.copyWith(title: 'Kaltmiete'),
          personal: false,
        ),
        allOf(
          containsPair('end_date', '2027-01-31'),
          containsPair('title', 'Kaltmiete'),
        ),
      );
    });
  });

  group('Serienende', () {
    testWidgets('a new series gets its last day', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '20');
      await tester.enterText(find.widgetWithText(TextField, 'Titel'), 'Kurs');
      await choose(tester, 'Lebensmittel');
      expect(end, findsNothing);
      await tapText(tester, 'Wiederkehrend');
      expect(find.text('Kein Ende'), findsOne);
      await tester.ensureVisible(end);
      await tester.pumpAndSettle();
      await tester.tap(end);
      await tester.pumpAndSettle();
      await pickDay(tester, '30');
      expect(find.text('30.12.2026'), findsOne);
      await tapText(tester, 'Speichern');
      expect(server.bodies['POST /budget']!['end_date'], '2026-12-30');
      // Nothing of it in January.
      await api.get('/budget', query: {'month': '2027-01'});
      expect(
        server.budgetEntries.where((e) => e['title'] == 'Kurs'),
        hasLength(1),
      );
    });

    testWidgets('the end is taken away again before saving', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '20');
      await tester.enterText(find.widgetWithText(TextField, 'Titel'), 'Kurs');
      await choose(tester, 'Lebensmittel');
      await tapText(tester, 'Wiederkehrend');
      await tester.ensureVisible(end);
      await tester.pumpAndSettle();
      await tester.tap(end);
      await tester.pumpAndSettle();
      await pickDay(tester, '30');
      await tester.tap(find.byTooltip('Ende entfernen'));
      await tester.pumpAndSettle();
      expect(find.text('Kein Ende'), findsOne);
      await tapText(tester, 'Speichern');
      expect(server.bodies['POST /budget']!.containsKey('end_date'), isFalse);
    });

    testWidgets('deleting an occurrence can end the series on a day', (
      tester,
    ) async {
      await pump(tester);
      await tapText(tester, 'Miete');
      await tapText(tester, 'Löschen');
      await tapText(tester, 'Diese Serie endet am ...');
      // Proposed is the day of the entry.
      expect(find.text('20.12.2026'), findsWidgets);
      await tester.tap(end);
      await tester.pumpAndSettle();
      await pickDay(tester, '15');
      await tapText(tester, 'Speichern');

      expect(server.bodies['PUT /budget/$coming/series'], {
        'end_date': '2026-12-15',
      });
      expect(held(coming), isFalse);
      expect(held(start), isTrue);
      expect(
        server.budgetEntries.where((e) => e['title'] == 'Miete'),
        hasLength(2),
      );
      expect(find.text('Serie gespeichert'), findsOne);
    });

    testWidgets('a series of transfers has no end to choose', (tester) async {
      await tester.runAsync(() async {
        server.addBudgetTransfer(
          'Sparen',
          50,
          '2026-12-03',
          from: server.addBudgetAccount('Giro'),
          to: server.addBudgetAccount('Tagesgeld'),
          recurring: true,
        );
        await engine.run(fresh: true);
      });
      await pump(tester);
      await tapText(tester, 'Sparen');
      await tapText(tester, 'Löschen');
      expect(find.text('Gesamte Serie löschen'), findsOne);
      expect(find.text('Diese Serie endet am ...'), findsNothing);
    });

    testWidgets('the sheet of an entry names the end, and the end is taken '
        'away', (tester) async {
      await tester.runAsync(() async {
        await endOn('2027-01-31');
        await engine.run(fresh: true);
      });
      await pump(tester);
      await tapText(tester, 'Miete');
      expect(find.textContaining('bis 31.01.2027'), findsOne);
      await tapText(tester, 'Löschen');
      await tapText(tester, 'Diese Serie endet am ...');
      expect(find.text('31.01.2027'), findsOne);
      await tester.tap(find.byTooltip('Ende entfernen'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Speichern');
      expect(server.bodies['PUT /budget/$coming/series'], {'end_date': null});
      expect(held(coming), isTrue);
    });

    testWidgets('the first entry, opened and only ended, leaves every value '
        'alone', (tester) async {
      final router = await pump(tester);
      late BudgetEntry first;
      await tester.runAsync(() async => first = await entry(start));
      router.push('/more/budget/edit', extra: first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(end);
      await tester.pumpAndSettle();
      await tester.tap(end);
      await tester.pumpAndSettle();
      await pickDay(tester, '31');
      await tapText(tester, 'Speichern');
      // Nobody is asked what it is for: an end is of the series.
      expect(find.text('Nur diese Buchung'), findsNothing);
      expect(server.bodies['PUT /budget/$start/series'], {
        'end_date': '2026-10-31',
      });
      expect(held(coming), isFalse);
    });

    testWidgets('a series switched off says that it is not running', (
      tester,
    ) async {
      await pump(tester);
      await tapText(tester, 'Miete');
      await tapText(tester, 'Löschen');
      await tapText(tester, 'Diese Serie endet am ...');
      row(start)['is_recurring'] = 0;
      await tapText(tester, 'Speichern');
      expect(
        find.textContaining('Diese Serie ist bereits abgeschaltet'),
        findsOne,
      );
    });

    testWidgets('an older server neither takes an end nor a split', (
      tester,
    ) async {
      server.version = '2.95.0';
      await tester.runAsync(() => engine.run(fresh: true));
      final router = await pump(tester);
      await tapText(tester, 'Miete');
      await tapText(tester, 'Löschen');
      expect(find.text('Gesamte Serie löschen'), findsOne);
      expect(find.text('Diese Serie endet am ...'), findsNothing);
      await tapText(tester, 'Abbrechen');
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      expect(split, findsNothing);
      await tapText(tester, 'Wiederkehrend');
      expect(end, findsNothing);
    });
  });

  group('Aufteilen', () {
    Future<void> fill(
      WidgetTester tester, {
      String amount = '24',
      String? account,
      String? responsible,
    }) async {
      final router = await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), amount);
      await tester.enterText(find.widgetWithText(TextField, 'Titel'), 'Pizza');
      await choose(tester, 'Lebensmittel');
      if (account != null) {
        await tapText(tester, 'Kein Konto');
        await tapText(tester, account);
      }
      if (responsible != null) await tapText(tester, responsible);
      await tester.ensureVisible(split);
      await tester.pumpAndSettle();
      await tester.tap(split);
      await tester.pumpAndSettle();
    }

    Future<void> inGroup(WidgetTester tester, String name) async {
      await tester.tap(find.byKey(const ValueKey('budget split group')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    testWidgets('the entry and the expense are filed in one go', (
      tester,
    ) async {
      await fill(tester);
      await inGroup(tester, 'WG');
      await tapText(tester, 'Speichern');
      expect(server.bodies['POST /budget']!['split'], {
        'group_id': 1,
        'payer_id': 1,
        'split_method': 'equal',
        'participants': [2, 1],
        'splits': <Object>[],
      });
      final shared = server.splitExpenses[1]!.first;
      expect(shared['title'], 'Pizza');
      expect(shared['amount'], '24.00');
      expect(shared['payer_id'], 1);
      expect(find.text('Buchung hinzugefügt und aufgeteilt'), findsOne);
      // The next one proposes the group of this one.
      expect(await db.readMeta(budgetSplitGroupKey), '1');
    });

    testWidgets('the group of the last time is proposed', (tester) async {
      await tester.runAsync(() => db.writeMeta(budgetSplitGroupKey, '1'));
      await fill(tester);
      expect(find.text('WG'), findsOne);
      expect(find.text('Urlaub Lissabon'), findsNothing);
    });

    testWidgets('shares that do not add up hold the form back', (tester) async {
      await fill(tester);
      await inGroup(tester, 'WG');
      await tester.tap(find.byKey(const ValueKey('budget split method 1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exakter Betrag').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('exact-1')), '10');
      await tester.enterText(find.byKey(const ValueKey('exact-2')), '10');
      await tapText(tester, 'Speichern');
      expect(server.bodies['POST /budget'], isNull);
      await tester.enterText(find.byKey(const ValueKey('exact-2')), '14');
      await tester.pumpAndSettle();
      await tapText(tester, 'Speichern');
      expect((server.bodies['POST /budget']!['split'] as Map)['splits'], [
        {'user_id': 2, 'amount': '14.00'},
        {'user_id': 1, 'amount': '10.00'},
      ]);
    });

    testWidgets('an account in another currency sets the places of the '
        'shares', (tester) async {
      await tester.runAsync(() async {
        server.addBudgetAccount('Tokio', currency: 'JPY');
        await engine.run(fresh: true);
      });
      await fill(tester, amount: '1000', account: 'Tokio');
      await inGroup(tester, 'WG');
      await tester.tap(find.byKey(const ValueKey('budget split method 1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exakter Betrag').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('exact-1')), '600');
      await tester.enterText(find.byKey(const ValueKey('exact-2')), '400');
      await tester.pumpAndSettle();
      await tapText(tester, 'Speichern');
      expect((server.bodies['POST /budget']!['split'] as Map)['splits'], [
        {'user_id': 2, 'amount': '400'},
        {'user_id': 1, 'amount': '600'},
      ]);
    });

    testWidgets('those responsible share it, as far as they are in the '
        'group', (tester) async {
      await fill(tester, responsible: 'Ben');
      await inGroup(tester, 'WG');
      await tapText(tester, 'Speichern');
      expect((server.bodies['POST /budget']!['split'] as Map)['participants'], [
        2,
      ]);
    });

    testWidgets('only a single booked expense is shared', (tester) async {
      await fill(tester);
      await tapText(tester, 'Einnahme');
      expect(split, findsNothing);
      await tapText(tester, 'Ausgabe');
      expect(split, findsOne);
      await tapText(tester, 'Wiederkehrend');
      expect(split, findsNothing);
      await tapText(tester, 'Wiederkehrend');
      expect(split, findsOne);
      final waits = find.byKey(const ValueKey('budget waits'));
      await tester.ensureVisible(waits);
      await tester.pumpAndSettle();
      await tester.tap(waits);
      await tester.pumpAndSettle();
      expect(split, findsNothing);
      await tester.tap(waits);
      await tapText(tester, 'Wiederkehrend');
      await choose(tester, 'Lebensmittel');
      await tapText(tester, 'Speichern');
      expect(server.bodies['POST /budget']!.containsKey('split'), isFalse);
    });

    testWidgets('a group archived in the meantime: nothing is filed, and the '
        'form says why', (tester) async {
      await fill(tester);
      await inGroup(tester, 'WG');
      server.splitGroups.firstWhere((g) => g['id'] == 1)['status'] = 'archived';
      await tapText(tester, 'Speichern');
      expect(server.budgetEntries.where((e) => e['title'] == 'Pizza'), isEmpty);
      expect(find.textContaining('Diese Gruppe ist archiviert'), findsOne);
      expect(find.text('Neue Buchung'), findsOne);
      expect(await db.readMeta(budgetSplitGroupKey), isNull);
    });

    testWidgets('somebody who left the group is named as the reason', (
      tester,
    ) async {
      await fill(tester);
      await inGroup(tester, 'WG');
      server.splitMembers[1]!.removeWhere((m) => m['user_id'] == 2);
      await tapText(tester, 'Speichern');
      expect(server.budgetEntries.where((e) => e['title'] == 'Pizza'), isEmpty);
      expect(find.textContaining('gehört nicht zu dieser Gruppe'), findsOne);
    });

    testWidgets('without a group there is nothing to choose', (tester) async {
      server.splitGroups.clear();
      final router = await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      expect(split, findsNothing);
    });
  });
}
