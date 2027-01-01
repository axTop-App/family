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
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 12, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

const _single =
    'Diese Buchung steht als erwartet da und zählt erst, wenn du sie buchst.';
const _each =
    'Jede Buchung der Serie steht als erwartet da und zählt erst, wenn du '
    'sie buchst.';
const _bookedAtOnce =
    'Dieser Server bucht einzelne Buchungen sofort: Die Buchung ist gebucht. '
    '„Erst nach Bestätigung“ kennt er nur für Serien.';

/// "Book only after confirmation" for an entry or transfer of its own.
void main() {
  setUpAll(initializeDateFormatting);

  BudgetEntry entry(Map<String, dynamic> more) => BudgetEntry.fromJson({
    'id': 7,
    'title': 'Semmeln',
    'amount': -4.2,
    'date': '2026-12-12',
    'category': 'food',
    'subcategory': '',
    ...more,
  })!;

  group('Modell', () {
    test('the form reads whether the entry itself waits', () {
      final waiting = BudgetDraft.of(entry({'is_pending': 1}));
      expect(waiting.pending, isTrue);
      expect(waiting.waits, isTrue);

      final booked = BudgetDraft.of(entry({'is_pending': 0}));
      expect(booked.pending, isFalse);
      expect(booked.waits, isFalse);

      // The first entry of a series has the switch of its series.
      final series = BudgetDraft.of(
        entry({'is_recurring': 1, 'recurrence_confirm': 1}),
      );
      expect(series.pending, isFalse);
      expect(series.confirm, isTrue);
      expect(series.waits, isTrue);
      expect(series.copyWith(repeat: false).waits, isFalse);

      // One the series made waits by itself.
      final made = BudgetDraft.of(
        entry({'recurrence_parent_id': 3, 'is_pending': 1}),
      );
      expect(made.repeat, isFalse);
      expect(made.pending, isTrue);

      // What a subscription will pay is no entry that could be held back.
      expect(BudgetDraft.of(entry({'expected': true})).pending, isFalse);
    });

    test('a new entry waits only where it is asked to, a series by its '
        'own switch', () {
      const draft = BudgetDraft(
        date: '2026-12-12',
        amount: '10',
        title: 'Rechnung',
        category: 'food',
      );
      expect(
        budgetCreateBody(draft, personal: false).containsKey('is_pending'),
        isFalse,
      );
      expect(
        budgetCreateBody(
          draft.copyWith(pending: true),
          personal: false,
        )['is_pending'],
        true,
      );
      final series = budgetCreateBody(
        draft.copyWith(repeat: true, confirm: true, pending: true),
        personal: false,
      );
      expect(series['recurrence_confirm'], true);
      expect(series.containsKey('is_pending'), isFalse);
    });

    test('changing an entry sends it only where it differs', () {
      final booked = entry({'is_pending': 0});
      final before = BudgetDraft.of(booked);
      expect(
        budgetEntryBody(
          booked,
          before.copyWith(title: 'Brot'),
          personal: false,
        ).containsKey('is_pending'),
        isFalse,
      );
      expect(
        budgetEntryBody(
          booked,
          before.copyWith(pending: true),
          personal: false,
        )['is_pending'],
        true,
      );
      final waiting = entry({'is_pending': 1});
      expect(
        budgetEntryBody(
          waiting,
          BudgetDraft.of(waiting).copyWith(pending: false),
          personal: false,
        )['is_pending'],
        false,
      );
      expect(budgetWaitBody(waiting, BudgetDraft.of(waiting)), isEmpty);
      expect(budgetWaitBody(booked, before.copyWith(pending: true)), {
        'is_pending': true,
      });
    });

    test('the same figure goes again where it came to stand for something '
        'else', () {
      final booked = entry({'is_recurring': 1, 'is_smoothed': 0});
      final before = BudgetDraft.of(booked);
      bool sent(BudgetDraft after) =>
          budgetEntryBody(booked, after, personal: false).containsKey('amount');
      expect(sent(before.copyWith(title: 'Brot')), isFalse);
      expect(sent(before.copyWith(income: !before.income)), isTrue);
      expect(sent(before.copyWith(smoothed: !before.smoothed)), isTrue);
    });

    test('the payment of a loan and a series never send it', () {
      final rate = entry({'loan_id': 1, 'is_pending': 0});
      expect(
        budgetEntryBody(
          rate,
          BudgetDraft.of(rate).copyWith(pending: true),
          personal: false,
        ).containsKey('is_pending'),
        isFalse,
      );

      // Ending a series that waits leaves its first, booked payment alone.
      final first = entry({'is_recurring': 1, 'recurrence_confirm': 1});
      final ended = budgetEntryBody(
        first,
        BudgetDraft.of(first).copyWith(repeat: false),
        personal: false,
      );
      expect(ended['is_recurring'], false);
      expect(ended.containsKey('is_pending'), isFalse);

      final made = entry({'recurrence_parent_id': 3});
      final draft = BudgetDraft.of(made);
      expect(
        budgetSeriesBody(
          made,
          draft,
          draft.copyWith(title: 'Brot', pending: true),
          personal: false,
        ),
        {'title': 'Brot'},
      );
    });

    test('a transfer of its own waits, one in a series follows its series', () {
      const draft = BudgetDraft(
        date: '2026-12-12',
        transfer: true,
        amount: '20',
        accountId: 1,
        toAccountId: 2,
      );
      Map<String, Object?> body(BudgetDraft d, {BudgetEntry? of}) =>
          budgetTransferBody(
            d,
            fallbackTitle: 'x',
            personal: false,
            create: of == null,
            entry: of,
          );

      expect(body(draft).containsKey('is_pending'), isFalse);
      expect(body(draft.copyWith(pending: true))['is_pending'], true);
      final series = body(
        draft.copyWith(repeat: true, confirm: true, pending: true),
      );
      expect(series['recurrence_confirm'], true);
      expect(series.containsKey('is_pending'), isFalse);

      final own = entry({
        'amount': -20,
        'account_id': 1,
        'transfer_entry_id': 8,
        'transfer_account_id': 2,
      });
      expect(body(draft, of: own).containsKey('is_pending'), isFalse);
      expect(body(draft.copyWith(pending: true), of: own)['is_pending'], true);

      final made = entry({
        'amount': -20,
        'account_id': 1,
        'transfer_entry_id': 8,
        'transfer_account_id': 2,
        'recurrence_parent_id': 3,
      });
      expect(
        body(draft.copyWith(pending: true), of: made).containsKey('is_pending'),
        isFalse,
      );
    });
  });

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late SyncEngine engine;
  late int giro;
  late int sparbuch;
  late int semmeln;
  late int coming;
  late int power;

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
    giro = server.addBudgetAccount('Giro', starting: 1000);
    sparbuch = server.addBudgetAccount('Sparbuch', type: 'savings');
    semmeln = server.addBudgetEntry(
      'Semmeln',
      -4.2,
      '2026-12-12',
      accountId: giro,
    )!;
    final rent = server.addBudgetEntry(
      'Miete',
      -900,
      '2026-10-03',
      category: 'housing',
      subcategory: 'rent_mortgage',
      recurring: true,
    )!;
    coming = server.addBudgetEntry(
      'Miete',
      -900,
      '2026-12-20',
      category: 'housing',
      subcategory: 'rent_mortgage',
      parent: rent,
    )!;
    power = server.addBudgetEntry(
      'Strom',
      -80,
      '2026-10-15',
      recurring: true,
      confirm: true,
    )!;
    server
      ..addBudgetEntry('Rate', -150, '2026-12-05', loan: true)
      ..addBudgetTransfer(
        'Sparen',
        100,
        '2026-12-10',
        from: giro,
        to: sparbuch,
      );
    await engine.run();
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  Map<String, dynamic> row(int id) =>
      server.budgetEntries.firstWhere((e) => e['id'] == id);

  Iterable<Map<String, dynamic>> named(String title) =>
      server.budgetEntries.where((e) => e['title'] == title);

  group('Server', () {
    BudgetWriter writer() => BudgetWriter(
      api: api,
      refresh: () async {},
      refreshRights: () async {},
      sessionEnded: () async {},
    );

    test('the answer says whether the entry waits; an older server takes '
        'the wish and books', () async {
      Object? said;
      Object? waits() => ((said! as Map)['data'] as Map)['is_pending'];
      const body = {
        'title': 'Rechnung',
        'amount': -10,
        'date': '2026-12-12',
        'category': 'food',
        'is_pending': true,
      };

      expect(
        await writer().create(body, key: 'k1', answered: (a) => said = a),
        isNull,
      );
      expect(waits(), 1);
      final id = named('Rechnung').single['id'] as int;
      expect(
        await writer().update(id, {
          'is_pending': false,
        }, answered: (a) => said = a),
        isNull,
      );
      expect(waits(), 0);
      expect(row(id)['title'], 'Rechnung');

      server.singlePending = false;
      expect(
        await writer().create(
          {...body, 'title': 'Alt'},
          key: 'k2',
          answered: (a) => said = a,
        ),
        isNull,
      );
      expect(waits(), 0);
      expect(named('Alt').single['is_pending'], 0);
    });

    test('both sides of a transfer wait and are released together', () async {
      Object? said;
      expect(
        await writer().createTransfer(
          {
            'title': 'Rücklage',
            'amount': 20,
            'date': '2026-12-12',
            'from_account_id': giro,
            'to_account_id': sparbuch,
            'is_pending': true,
          },
          key: 'k1',
          answered: (a) => said = a,
        ),
        isNull,
      );
      expect(((said! as Map)['data'] as Map)['is_pending'], 1);
      expect(named('Rücklage').map((e) => e['is_pending']), [1, 1]);

      final arriving = named('Rücklage')
          .firstWhere((e) => (e['amount'] as num) > 0);
      expect(
        await writer().updateTransfer(arriving['id'] as int, {
          'is_pending': false,
        }),
        isNull,
      );
      expect(named('Rücklage').map((e) => e['is_pending']), [0, 0]);
    });
  });

  group('Formular', () {
    late GoRouter router;

    Future<void> pump(WidgetTester tester) async {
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

      router = GoRouter(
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
            builder: (context, state) => BudgetFormScreen.of(state.extra),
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
        await tester.pump(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
    }

    final waits = find.byKey(const ValueKey('budget waits'));

    bool on(WidgetTester tester) => tester.widget<SwitchListTile>(waits).value;

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> edit(WidgetTester tester, int id) async {
      router.push('/more/budget/edit', extra: BudgetEntry.fromJson(row(id))!);
      await tester.pumpAndSettle();
    }

    Future<void> chooseCategory(WidgetTester tester, String label) async {
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
    }

    testWidgets('a new expense waits: in the list as expected, in no sum', (
      tester,
    ) async {
      await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      expect(on(tester), isFalse);
      expect(find.text(_single), findsOne);

      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '10');
      await tester.enterText(
        find.widgetWithText(TextField, 'Titel'),
        'Rechnung',
      );
      await chooseCategory(tester, 'Lebensmittel');
      await tap(tester, waits);
      expect(on(tester), isTrue);
      await save(tester);

      expect(server.bodies['POST /budget']!['is_pending'], true);
      expect(named('Rechnung').single['is_pending'], 1);
      expect(find.text(_bookedAtOnce), findsNothing);
      expect(find.text('Rechnung'), findsOne);
      expect(find.textContaining('Erwartet'), findsWidgets);
      expect(find.textContaining('1 erwartete Buchung'), findsOne);
    });

    testWidgets('one switch for both: switching the rhythm keeps what was '
        'chosen and changes what it says', (tester) async {
      await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '10');
      await tester.enterText(find.widgetWithText(TextField, 'Titel'), 'Abo');
      await chooseCategory(tester, 'Lebensmittel');
      await tap(tester, waits);
      await tap(tester, find.text('Wiederkehrend'));

      expect(waits, findsOne);
      expect(on(tester), isTrue);
      expect(find.text(_each), findsOne);
      expect(find.text(_single), findsNothing);
      // Before the rhythm, as in the web app.
      expect(
        tester.getTopLeft(waits).dy,
        lessThan(tester.getTopLeft(find.text('Wiederkehrend')).dy),
      );
      await save(tester);

      final body = server.bodies['POST /budget']!;
      expect(body['recurrence_confirm'], true);
      expect(body.containsKey('is_pending'), isFalse);
    });

    testWidgets('a booked entry is held back and released again; untouched, '
        'nothing is said of it', (tester) async {
      await pump(tester);
      await edit(tester, semmeln);
      expect(on(tester), isFalse);
      await tap(tester, waits);
      await save(tester);
      expect(server.bodies['PUT /budget/$semmeln']!['is_pending'], true);
      expect(row(semmeln)['is_pending'], 1);

      await edit(tester, semmeln);
      expect(on(tester), isTrue);
      await tester.enterText(find.widgetWithText(TextField, 'Titel'), 'Brot');
      await save(tester);
      expect(
        server.bodies['PUT /budget/$semmeln']!.containsKey('is_pending'),
        isFalse,
      );
      expect(row(semmeln)['is_pending'], 1);

      await edit(tester, semmeln);
      await tap(tester, waits);
      await save(tester);
      expect(server.bodies['PUT /budget/$semmeln']!['is_pending'], false);
      expect(row(semmeln)['is_pending'], 0);
    });

    testWidgets('ending a series that waits shows the switch off and keeps '
        'its first payment booked', (tester) async {
      await pump(tester);
      await edit(tester, power);
      expect(on(tester), isTrue);
      expect(find.text(_each), findsOne);

      await tap(tester, find.text('Wiederkehrend'));
      expect(on(tester), isFalse);
      expect(find.text(_single), findsOne);
      await save(tester);

      final body = server.bodies['PUT /budget/$power']!;
      expect(body['is_recurring'], false);
      expect(body.containsKey('is_pending'), isFalse);
      expect(row(power)['is_pending'], 0);
    });

    testWidgets('at an entry of a series the switch is that entry\'s, also '
        'with "all coming"', (tester) async {
      await pump(tester);
      await edit(tester, coming);
      expect(on(tester), isFalse);
      expect(find.text(_single), findsOne);
      await tester.enterText(
        find.widgetWithText(TextField, 'Titel'),
        'Kaltmiete',
      );
      await tap(tester, waits);
      await save(tester);
      await tester.tap(find.text('Alle künftigen Buchungen ändern'));
      await tester.pumpAndSettle();

      expect(server.bodies['PUT /budget/$coming/series'], {
        'title': 'Kaltmiete',
      });
      expect(server.bodies['PUT /budget/$coming'], {'is_pending': true});
      expect(row(coming)['is_pending'], 1);
      expect(row(coming)['title'], 'Kaltmiete');

      // The switch alone: nothing for the series to take.
      server.bodies.remove('PUT /budget/$coming/series');
      await edit(tester, coming);
      expect(on(tester), isTrue);
      await tap(tester, waits);
      await save(tester);
      await tester.tap(find.text('Alle künftigen Buchungen ändern'));
      await tester.pumpAndSettle();
      expect(server.bodies.containsKey('PUT /budget/$coming/series'), isFalse);
      expect(server.bodies['PUT /budget/$coming'], {'is_pending': false});
      expect(row(coming)['is_pending'], 0);
    });

    testWidgets('the payment of a loan has no such switch', (tester) async {
      await pump(tester);
      await edit(tester, named('Rate').single['id'] as int);
      expect(find.widgetWithText(TextField, 'Titel'), findsOne);
      expect(waits, findsNothing);
    });

    testWidgets('a new transfer waits with both its sides, and is released '
        'from its form', (tester) async {
      await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Umbuchung'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '20');
      await tester.enterText(
        find.widgetWithText(TextField, 'Titel'),
        'Rücklage',
      );
      expect(find.text(_single), findsOne);
      await tap(tester, waits);
      await save(tester);

      expect(server.bodies['POST /budget/transfers']!['is_pending'], true);
      expect(named('Rücklage').map((e) => e['is_pending']), [1, 1]);

      await tester.tap(find.text('Rücklage').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      expect(on(tester), isTrue);
      await tap(tester, waits);
      await save(tester);

      final leaving = named('Rücklage')
          .firstWhere((e) => (e['amount'] as num) < 0)['id'];
      final arriving = named('Rücklage')
          .firstWhere((e) => (e['amount'] as num) > 0)['id'];
      final sent =
          server.bodies['PUT /budget/transfers/$leaving'] ??
          server.bodies['PUT /budget/transfers/$arriving'];
      expect(sent!['is_pending'], false);
      expect(named('Rücklage').map((e) => e['is_pending']), [0, 0]);
    });

    testWidgets('a transfer that is changed without the switch says nothing '
        'of it', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Sparen').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      expect(on(tester), isFalse);
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '120');
      await save(tester);

      final sent = server.bodies.entries
          .firstWhere((e) => e.key.startsWith('PUT /budget/transfers/'))
          .value;
      expect(sent.containsKey('is_pending'), isFalse);
      expect(named('Sparen').map((e) => e['is_pending']), [0, 0]);
    });

    testWidgets('an older server books at once, and the app says so', (
      tester,
    ) async {
      server.singlePending = false;
      await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '10');
      await tester.enterText(
        find.widgetWithText(TextField, 'Titel'),
        'Rechnung',
      );
      await chooseCategory(tester, 'Lebensmittel');
      await tap(tester, waits);
      await save(tester);

      expect(server.bodies['POST /budget']!['is_pending'], true);
      expect(named('Rechnung').single['is_pending'], 0);
      expect(find.text('Neue Buchung'), findsNothing);
      expect(find.text(_bookedAtOnce), findsOne);
    });
  });
}
