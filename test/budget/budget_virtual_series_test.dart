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
import 'package:yuvomi_mobile/features/budget/budget_entry_sheet.dart';
import 'package:yuvomi_mobile/features/budget/budget_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/budget_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 12, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// The first entry of a yearly series of 1200 that is spread over the
/// months, as the server sends it: the amount is the share of a month.
BudgetEntry _insurance({bool smoothed = true}) => BudgetEntry.fromJson({
  'id': 7,
  'title': 'Versicherung',
  'amount': smoothed ? -100 : -1200,
  'date': '2026-11-05',
  'category': 'financial_other',
  'is_recurring': 1,
  'recurrence_interval': 'yearly',
  'recurrence_interval_count': 1,
  'recurrence_virtual': smoothed ? 1 : 0,
  'recurrence_full_amount': smoothed ? -1200 : null,
})!;

/// "Virtuelles Budget": the amount of a series spread evenly over the
/// months, set and taken back in the app.
void main() {
  setUpAll(initializeDateFormatting);

  group('Was der Server bekommt', () {
    test('the entry reads what the period costs, without a sign', () {
      final entry = _insurance();
      expect(entry.smoothed, isTrue);
      expect(entry.cents, -10000);
      expect(entry.fullCents, 120000);
      expect(_insurance(smoothed: false).fullCents, isNull);
    });

    test('the form of the first entry shows the period, not the share', () {
      final draft = BudgetDraft.of(_insurance());
      expect(draft.amount, '1200');
      expect(draft.smoothed, isTrue);
      expect(draft.interval, 'yearly');
      // An occurrence is what it is: the share, and no switch.
      final occurrence = BudgetEntry.fromJson({
        'id': 8,
        'title': 'Versicherung',
        'amount': -100,
        'date': '2026-12-05',
        'category': 'financial_other',
        'recurrence_parent_id': 7,
        'recurrence_virtual': 0,
      })!;
      expect(BudgetDraft.of(occurrence).amount, '100');
      expect(BudgetDraft.of(occurrence).smoothed, isFalse);
      // A first entry the server gave no period for keeps its amount.
      final bare = BudgetEntry.fromJson({
        'id': 9,
        'title': 'Alt',
        'amount': -50,
        'date': '2026-11-05',
        'category': 'food',
        'is_recurring': 1,
        'recurrence_virtual': 1,
      })!;
      expect(BudgetDraft.of(bare).amount, '50');
    });

    test('a new series says whether it is spread', () {
      const draft = BudgetDraft(
        date: '2026-12-12',
        amount: '1200',
        title: 'Versicherung',
        category: 'housing',
        repeat: true,
        interval: 'yearly',
        smoothed: true,
      );
      final body = budgetCreateBody(draft, personal: false);
      expect(body['amount'], -1200);
      expect(body['recurrence_virtual'], true);
      expect(
        budgetCreateBody(
          draft.copyWith(smoothed: false),
          personal: false,
        )['recurrence_virtual'],
        false,
      );
      // Without a series there is nothing to spread.
      expect(
        budgetCreateBody(
          draft.copyWith(repeat: false),
          personal: false,
        ).containsKey('recurrence_virtual'),
        isFalse,
      );
    });

    test('the first entry alone sends the amount of the period', () {
      final entry = _insurance();
      final after = BudgetDraft.of(entry).copyWith(amount: '2400');
      final body = budgetEntryBody(entry, after, personal: false);
      expect(body['amount'], -2400);
      expect(body['recurrence_virtual'], true);
      expect(body['is_recurring'], true);
    });

    test('for all coming the amount goes along where the spreading is '
        'switched, and only then', () {
      final entry = _insurance();
      final before = BudgetDraft.of(entry);
      // Nothing but the title: no amount.
      final renamed = budgetSeriesBody(
        entry,
        before,
        before.copyWith(title: 'Haftpflicht'),
        personal: false,
      );
      expect(renamed['title'], 'Haftpflicht');
      expect(renamed.containsKey('amount'), isFalse);
      expect(renamed['recurrence_virtual'], true);
      // Switched off: the server would take the share for the period.
      final off = budgetSeriesBody(
        entry,
        before,
        before.copyWith(smoothed: false),
        personal: false,
      );
      expect(off['recurrence_virtual'], false);
      expect(off['amount'], -1200);
      // Switched on at a series that was not spread.
      final plain = _insurance(smoothed: false);
      final on = budgetSeriesBody(
        plain,
        BudgetDraft.of(plain),
        BudgetDraft.of(plain).copyWith(smoothed: true),
        personal: false,
      );
      expect(on['recurrence_virtual'], true);
      expect(on['amount'], -1200);
      // The switch is part of the rhythm: it alone makes the form differ.
      expect(before.copyWith(smoothed: false).rhythmDiffers(before), isTrue);
      expect(before.rhythmDiffers(before), isFalse);
    });

    test('a transfer never names the field', () {
      const draft = BudgetDraft(
        date: '2026-12-12',
        transfer: true,
        amount: '50',
        accountId: 1,
        toAccountId: 2,
        repeat: true,
        smoothed: true,
      );
      final body = budgetTransferBody(
        draft,
        fallbackTitle: 'Umbuchung',
        personal: false,
      );
      expect(body['is_recurring'], true);
      expect(body.containsKey('recurrence_virtual'), isFalse);
    });

    test('the first entry of a smoothed series may be changed', () {
      expect(
        budgetEditingOf(_insurance(), mayWrite: true, personal: false, me: 1),
        BudgetEditing.change,
      );
      expect(
        budgetEditingOf(_insurance(), mayWrite: false, personal: false, me: 1),
        BudgetEditing.none,
      );
    });

    test('the test server spreads as measured', () {
      expect(FakeServer.budgetMonthlyShare(-1200, 'yearly', 1), -100);
      expect(FakeServer.budgetMonthlyShare(-30, 'weekly', 1), -130);
      expect(FakeServer.budgetMonthlyShare(-200, 'yearly', 1), -16.67);
      expect(FakeServer.budgetMonthlyShare(-90, 'monthly', 3), -30);
    });
  });

  group('In der App', () {
    late FakeServer server;
    late AppDatabase db;
    late SyncEngine engine;
    late ApiClient api;
    late int start;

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
      // A yearly series of 1200, spread: the first entry in November, the
      // occurrences of December (past) and of the 20th (coming).
      start = server.addBudgetEntry(
        'Versicherung',
        -100,
        '2026-11-05',
        category: 'housing',
        recurring: true,
        interval: 'yearly',
        smoothed: true,
        full: -1200,
      )!;
      server
        ..addBudgetEntry(
          'Versicherung',
          -100,
          '2026-12-05',
          category: 'housing',
          parent: start,
        )
        ..addBudgetEntry(
          'Versicherung',
          -100,
          '2026-12-20',
          category: 'housing',
          parent: start,
        );
      await engine.run();
    });

    tearDown(() {
      chosenAppLanguage = null;
      return db.close();
    });

    Future<GoRouter> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 3200);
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
            builder: (context, state) =>
                const Scaffold(body: BudgetMonthView()),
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
          GoRoute(
            path: '/sheet',
            builder: (context, state) => Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showBudgetEntrySheet(
                    context,
                    state.extra! as BudgetEntry,
                  ),
                  child: const Text('Blatt'),
                ),
              ),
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
            budgetReaderProvider.overrideWithValue(BudgetReader(api)),
            clockProvider.overrideWith(_FixedClock.new),
            budgetRefreshProvider.overrideWithValue(sync),
            budgetMayWriteProvider.overrideWithValue(true),
            budgetMeProvider.overrideWithValue(1),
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
        // The database lets go of what the page watched on the next turn.
        await tester.pump(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
      return router;
    }

    Map<String, dynamic> row(int id) =>
        server.budgetEntries.firstWhere((r) => r['id'] == id);

    BudgetEntry first() => BudgetEntry.fromJson(row(start))!;

    Future<void> tapKey(WidgetTester tester, String key) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
    }

    testWidgets('a new yearly expense is spread: the switch stands under '
        'the rhythm, and the month shows the share', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      // Only a series has something to spread.
      expect(find.byKey(const ValueKey('budget smoothed')), findsNothing);

      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '600');
      await tester.enterText(find.widgetWithText(TextField, 'Titel'), 'GEZ');
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lebensmittel').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Wiederkehrend'));
      await tester.tap(find.text('Wiederkehrend'));
      await tester.pumpAndSettle();
      expect(
        find.text('Virtuelles Budget (gleichmäßig auf Monate verteilen)'),
        findsOne,
      );
      await tester.ensureVisible(find.text('Monate'));
      await tester.tap(find.text('Monate'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jahre').last);
      await tester.pumpAndSettle();
      await tapKey(tester, 'budget smoothed');
      await save(tester);

      final body = server.bodies['POST /budget']!;
      expect(body['amount'], -600);
      expect(body['recurrence_interval'], 'yearly');
      expect(body['recurrence_virtual'], true);
      final filed = server.budgetEntries.firstWhere((r) => r['title'] == 'GEZ');
      expect(filed['amount'], -50);
      expect(filed['recurrence_full_amount'], -600);
      // In the month: the share, marked as not what was paid.
      expect(find.text('−50,00\u00a0€'), findsOne);
      expect(find.textContaining('virtuell'), findsWidgets);
    });

    testWidgets('the first entry opens with 1200, and 2400 saved for this '
        'entry alone is 2400 a year at the server', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/edit', extra: first());
      await tester.pumpAndSettle();
      final amount = find.widgetWithText(TextField, 'Betrag');
      expect(tester.widget<TextField>(amount).controller!.text, '1200');
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('budget smoothed')),
            )
            .value,
        isTrue,
      );

      await tester.enterText(amount, '2400');
      await save(tester);
      await tester.tap(find.text('Nur diese Buchung'));
      await tester.pumpAndSettle();

      final body = server.bodies['PUT /budget/$start']!;
      expect(body['amount'], -2400);
      expect(body['recurrence_virtual'], true);
      expect(row(start)['amount'], -200);
      expect(row(start)['recurrence_full_amount'], -2400);
    });

    testWidgets('switched off, the amount goes along with the rhythm to the '
        'series, without a question', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/edit', extra: first());
      await tester.pumpAndSettle();
      await tapKey(tester, 'budget smoothed');
      await save(tester);

      expect(find.text('Nur diese Buchung'), findsNothing);
      final body = server.bodies['PUT /budget/$start/series']!;
      expect(body['recurrence_virtual'], false);
      expect(body['amount'], -1200);
      expect(body.containsKey('title'), isFalse);
      // The occurrence to come is what the year costs, the one behind
      // stays.
      final coming = server.budgetEntries.firstWhere(
        (r) => r['date'] == '2026-12-20',
      );
      final past = server.budgetEntries.firstWhere(
        (r) => r['date'] == '2026-12-05',
      );
      expect(coming['amount'], -1200);
      expect(past['amount'], -100);
      expect(row(start)['recurrence_virtual'], 0);
    });

    testWidgets('the sheet of the first entry names the spreading and what '
        'the period costs, and offers to edit', (tester) async {
      final router = await pump(tester);
      router.push('/sheet', extra: first());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Blatt'));
      await tester.pumpAndSettle();

      expect(find.text('−100,00\u00a0€'), findsOne);
      expect(find.text('Jedes Jahr · Virtuelles Budget'), findsOne);
      expect(
        find.text('−1.200,00\u00a0€ je Periode, auf die Monate verteilt'),
        findsOne,
      );
      expect(
        find.text('Diese Buchung änderst du in der Web-App.'),
        findsNothing,
      );
      expect(find.text('Bearbeiten'), findsOne);
    });

    testWidgets('a transfer has no such switch', (tester) async {
      server
        ..addBudgetAccount('Giro')
        ..addBudgetAccount('Sparen');
      await engine.run(fresh: true);
      final router = await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Umbuchung'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Wiederkehrend'));
      await tester.tap(find.text('Wiederkehrend'));
      await tester.pumpAndSettle();
      expect(find.text('Erst nach Bestätigung buchen'), findsWidgets);
      expect(find.byKey(const ValueKey('budget smoothed')), findsNothing);
    });
  });
}
