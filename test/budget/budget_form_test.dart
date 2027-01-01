import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_writer.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/look/clock.dart' show numericDate;
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/core/time/household_time.dart';
import 'package:yuvomi_mobile/features/budget/budget_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/split_expenses_screen.dart';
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

/// Writing in the budget from its pages.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late ApiClient api;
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
    start = server.addBudgetEntry(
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
      parent: start,
    )!;
    final power = server.addBudgetEntry(
      'Strom',
      -80,
      '2026-10-15',
      recurring: true,
      confirm: true,
    )!;
    server
      ..addBudgetEntry('Strom', -80, '2026-12-15', parent: power, pending: true)
      ..addBudgetEntry('Umbuchung', -100, '2026-12-02', transfer: true);
    await engine.run();
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  Future<GoRouter> pump(
    WidgetTester tester, {
    bool mayWrite = true,
    String? zone,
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
        GoRoute(
          path: '/more/budget/loans/:loanId',
          builder: (context, state) => Scaffold(
            body: Text('Darlehen ${state.pathParameters['loanId']}'),
          ),
        ),
        GoRoute(
          path: '/more/budget/split/:id/expense',
          builder: (context, state) {
            final prefill = state.extra! as SplitPrefill;
            return Text('Geteilt ${prefill.cents} ${prefill.currency}');
          },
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
          if (zone != null)
            householdZoneProvider.overrideWith((ref) => Stream.value(zone)),
          budgetRefreshProvider.overrideWithValue(sync),
          budgetMayWriteProvider.overrideWithValue(mayWrite),
          budgetMeProvider.overrideWithValue(1),
          splitGroupsProvider(false).overrideWith(
            (ref) async => const [
              SplitGroup(id: 7, name: 'Urlaub', currency: 'EUR'),
            ],
          ),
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

  Map<String, dynamic>? row(String title) {
    for (final entry in server.budgetEntries) {
      if (entry['title'] == title) return entry;
    }
    return null;
  }

  Future<void> chooseCategory(WidgetTester tester, String label) async {
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  Future<void> openEntry(WidgetTester tester, String title) async {
    await tester.ensureVisible(find.text(title).first);
    await tester.tap(find.text(title).first);
    await tester.pumpAndSettle();
  }

  group('Anlegen', () {
    testWidgets('a new expense goes to the server and into the month', (
      tester,
    ) async {
      final router = await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      expect(find.text('Neue Buchung'), findsOne);

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      // The amount is the first thing missing; a title is not asked for.
      expect(
        find.text(
          'Gib einen Betrag über null ein, mit höchstens zwei Stellen '
          'nach dem Komma.',
        ),
        findsOne,
      );
      expect(
        find.text('Gib einen Titel mit höchstens 200 Zeichen ein.'),
        findsNothing,
      );

      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '3,50');
      await tester.enterText(find.widgetWithText(TextField, 'Titel'), 'Brot');
      await chooseCategory(tester, 'Lebensmittel');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      final filed = row('Brot')!;
      expect(filed['amount'], -3.5);
      expect(filed['category'], 'food');
      expect(filed['date'], '2026-12-12');
      expect(find.text('Neue Buchung'), findsNothing);
      expect(find.text('Brot'), findsOne);
      expect(find.text('−3,50 €'), findsOne);
    });

    testWidgets('without a title the entry is called as its category, and '
        'the form says so under the empty field', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      // Nothing to fill in before a category is chosen.
      expect(find.textContaining('Ohne Titel'), findsNothing);

      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '3,50');
      await chooseCategory(tester, 'Lebensmittel');
      expect(find.text('Ohne Titel: „Lebensmittel“'), findsOne);

      // Typed, the hint is gone; cleared, it is back.
      await tester.enterText(find.widgetWithText(TextField, 'Titel'), 'Brot');
      await tester.pump();
      expect(find.textContaining('Ohne Titel'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, 'Titel'), '  ');
      await tester.pump();
      expect(find.text('Ohne Titel: „Lebensmittel“'), findsOne);

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(server.bodies['POST /budget']!['title'], 'Lebensmittel');
      final filed = row('Lebensmittel')!;
      expect(filed['amount'], -3.5);
      expect(filed['category'], 'food');
      expect(find.text('Neue Buchung'), findsNothing);
      expect(find.text('Lebensmittel'), findsWidgets);
    });

    testWidgets('with a subcategory it is called as that', (tester) async {
      final router = await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '12');
      await chooseCategory(tester, 'Wohnen / Zuhause');
      expect(find.text('Ohne Titel: „Miete / Kreditrate“'), findsOne);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      final body = server.bodies['POST /budget']!;
      expect(body['title'], 'Miete / Kreditrate');
      expect(body['category'], 'housing');
      expect(body['subcategory'], 'rent_mortgage');
      expect(row('Miete / Kreditrate'), isNotNull);
    });

    testWidgets('a title of more than 200 signs is still refused', (
      tester,
    ) async {
      final router = await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '3,50');
      await chooseCategory(tester, 'Lebensmittel');
      // The field itself stops at 200 signs: more only comes from outside.
      tester
              .widget<TextField>(find.widgetWithText(TextField, 'Titel'))
              .controller!
              .text =
          'x' * 201;
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(
        find.text('Gib einen Titel mit höchstens 200 Zeichen ein.'),
        findsOne,
      );
      expect(server.bodies['POST /budget'], isNull);
    });

    testWidgets('without network the form says so and keeps what was typed', (
      tester,
    ) async {
      final router = await pump(tester);
      router.push('/more/budget/new');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Einnahme'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '2500');
      await tester.enterText(find.widgetWithText(TextField, 'Titel'), 'Gehalt');
      await chooseCategory(tester, 'Erwerbseinkommen');

      server.offline = true;
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Ohne Verbindung zum Server geht das nicht. '
          'Deine Eingaben bleiben stehen.',
        ),
        findsOne,
      );
      expect(find.text('Gehalt'), findsOne);
      expect(row('Gehalt'), isNull);

      server.offline = false;
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(row('Gehalt')!['amount'], 2500);
    });
  });

  group('Serie', () {
    testWidgets('an occurrence changed for all coming sends only what '
        'changed', (tester) async {
      await pump(tester);
      await openEntry(tester, 'Miete');
      expect(find.text('Teil einer Serie'), findsOne);
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      // The rhythm belongs to the first entry.
      expect(find.text('Wiederkehrend'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'Titel'),
        'Kaltmiete',
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alle künftigen Buchungen ändern'));
      await tester.pumpAndSettle();

      expect(server.bodies['PUT /budget/$coming/series'], {
        'title': 'Kaltmiete',
      });
      expect(find.text('Kaltmiete'), findsOne);
    });

    testWidgets('a title cleared while changing stays what it was: alone '
        'it goes along again, for all coming it is left out', (tester) async {
      await pump(tester);
      await openEntry(tester, 'Miete');
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Titel'), '');
      await tester.pump();
      expect(find.text('Ohne Titel: „Miete“'), findsOne);
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '950');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nur diese Buchung'));
      await tester.pumpAndSettle();

      final alone = server.bodies['PUT /budget/$coming']!;
      expect(alone['title'], 'Miete');
      expect(alone['amount'], -950);
      expect(row('Miete'), isNotNull);

      await openEntry(tester, 'Miete');
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Titel'), ' ');
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '960');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alle künftigen Buchungen ändern'));
      await tester.pumpAndSettle();

      expect(server.bodies['PUT /budget/$coming/series'], {'amount': -960});
    });

    testWidgets('an occurrence changed alone keeps the series', (tester) async {
      await pump(tester);
      await openEntry(tester, 'Miete');
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '950');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nur diese Buchung'));
      await tester.pumpAndSettle();

      final body = server.bodies['PUT /budget/$coming']!;
      expect(body['amount'], -950);
      expect(body.containsKey('is_recurring'), isFalse);
      // In the row of the entry; the sum of the month says the same.
      expect(find.widgetWithText(ListTile, '−950,00 €'), findsOne);
    });

    testWidgets('the first entry switched to no repeating ends the series '
        'without asking', (tester) async {
      final router = await pump(tester);
      final first = BudgetEntry.fromJson(
        server.budgetEntries.firstWhere((r) => r['id'] == start),
      )!;
      router.push('/more/budget/edit', extra: first);
      await tester.pumpAndSettle();
      // Under the switches of the series, at the end of the form.
      await tester.scrollUntilVisible(
        find.text(
          'Ein geänderter Rhythmus gilt ab heute für die ganze '
          'Serie.',
        ),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Wiederkehrend'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wiederkehrend'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(find.text('Nur diese Buchung'), findsNothing);
      expect(server.bodies['PUT /budget/$start']!['is_recurring'], false);
      expect(
        server.budgetEntries.firstWhere(
          (r) => r['id'] == start,
        )['is_recurring'],
        0,
      );
    });

    testWidgets('an occurrence deleted with its whole series', (tester) async {
      await pump(tester);
      await openEntry(tester, 'Miete');
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gesamte Serie löschen'));
      await tester.pumpAndSettle();

      expect(row('Miete'), isNull);
      expect(row('Strom'), isNotNull);
      expect(find.text('Miete'), findsNothing);
    });

    testWidgets('an expected entry is booked with the amount the person '
        'gives', (tester) async {
      await pump(tester);
      await openEntry(tester, 'Strom');
      await tester.tap(find.text('Buchen'));
      await tester.pumpAndSettle();
      expect(find.text('Buchung bestätigen'), findsOne);
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '83,40');
      await tester.tap(find.text('Buchen').last);
      await tester.pumpAndSettle();

      final booked = server.budgetEntries.firstWhere(
        (r) => r['title'] == 'Strom' && r['recurrence_parent_id'] != null,
      );
      expect(booked['amount'], -83.4);
      expect(booked['is_pending'], 0);
      expect(find.text('Buchung bestätigen'), findsNothing);
    });
  });

  testWidgets('an amount left alone is not sent: its third place and the '
      'rate it was booked with stay', (tester) async {
    final dinar = server.addBudgetAccount('Dinar', currency: 'KWD');
    server
      ..addBudgetEntry('Zug', -1.234, '2026-12-08', accountId: dinar)
      ..addBudgetEntry(
        'Maut',
        -2.345,
        '2026-12-09',
        pending: true,
        accountId: dinar,
      );
    await engine.run(fresh: true);
    await pump(tester);
    expect(find.textContaining('−1,234'), findsOne);
    final amount = find.widgetWithText(TextField, 'Betrag');
    Map<String, dynamic> sent(String title, [String way = '']) =>
        server.bodies['${way.isEmpty ? 'PUT' : 'PATCH'} '
            '/budget/${row(title)!['id']}$way']!;

    await openEntry(tester, 'Zug');
    await tester.tap(find.text('Bearbeiten'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(amount).controller!.text, '1,234');
    await tester.enterText(find.widgetWithText(TextField, 'Titel'), 'Bahn');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(row('Bahn')!['amount'], -1.234);
    expect(sent('Bahn').containsKey('amount'), isFalse);

    await openEntry(tester, 'Bahn');
    await tester.tap(find.text('Bearbeiten'));
    await tester.pumpAndSettle();
    await tester.enterText(amount, '1,2345');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(find.textContaining('höchstens 3 Stellen'), findsOne);
    await tester.enterText(amount, '1,235');
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(row('Bahn')!['amount'], -1.235);

    await openEntry(tester, 'Maut');
    await tester.tap(find.text('Buchen'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(amount).controller!.text, '2,345');
    await tester.tap(find.text('Buchen').last);
    await tester.pumpAndSettle();
    expect(row('Maut')!['amount'], -2.345);
    expect(sent('Maut', '/confirm').containsKey('amount'), isFalse);
  });

  testWidgets('a new entry begins on the day of the household', (tester) async {
    final router = await pump(tester, zone: 'Pacific/Kiritimati');
    final ahead = householdToday('Pacific/Kiritimati', _now);
    expect(ahead.day, isNot(_now.day));
    unawaited(router.push('/more/budget/new'));
    await tester.pumpAndSettle();
    expect(find.text(numericDate(ahead)), findsOne);
  });

  testWidgets('on an account in another currency an entry is changed, booked '
      'and shared in that', (tester) async {
    final franc = server.addBudgetAccount('Franken', currency: 'CHF');
    server
      ..addBudgetEntry(
        'Zug',
        -30,
        '2026-12-08',
        accountId: franc,
        responsible: [
          {'id': 1, 'display_name': 'Ada', 'color': '#FF3B30'},
        ],
      )
      ..addBudgetEntry(
        'Maut',
        -40,
        '2026-12-09',
        pending: true,
        accountId: franc,
      );
    await engine.run(fresh: true);
    String? unit(WidgetTester tester) => tester
        .widget<TextField>(find.widgetWithText(TextField, 'Betrag'))
        .decoration!
        .suffixText;

    await pump(tester);
    await openEntry(tester, 'Maut');
    await tester.tap(find.text('Buchen'));
    await tester.pumpAndSettle();
    expect(unit(tester), 'CHF');
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    await openEntry(tester, 'Zug');
    await tester.tap(find.text('Bearbeiten'));
    await tester.pumpAndSettle();
    expect(unit(tester), 'CHF');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await openEntry(tester, 'Zug');
    await tester.ensureVisible(find.text('In geteilte Ausgaben übernehmen'));
    await tester.tap(find.text('In geteilte Ausgaben übernehmen'));
    await tester.pumpAndSettle();
    expect(find.text('Geteilt 3000 CHF'), findsOne);
  });

  group('Rechte', () {
    testWidgets('reading only, an entry offers nothing to change', (
      tester,
    ) async {
      await pump(tester, mayWrite: false);
      await openEntry(tester, 'Miete');
      expect(find.text('Bearbeiten'), findsNothing);
      expect(find.text('Löschen'), findsNothing);
    });

    testWidgets('the payment of a loan leads to its loan, and since Nr. 104 '
        'it is changed in the app', (tester) async {
      server.addBudgetEntry('Kreditrate', -200, '2026-12-05', loanId: 7);
      await engine.run(fresh: true);
      await pump(tester);
      await openEntry(tester, 'Kreditrate');
      expect(find.text('Bearbeiten'), findsOne);
      await tester.tap(find.text('Darlehen öffnen'));
      await tester.pumpAndSettle();
      expect(find.text('Darlehen 7'), findsOne);
    });

    testWidgets('a failure of the server stays in the form', (tester) async {
      await pump(tester);
      await openEntry(tester, 'Miete');
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      server.budgetEntries.removeWhere((r) => r['id'] == coming);
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '950');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nur diese Buchung'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          budgetWriteFailureText(
            lookupAppLocalizations(const Locale('de')),
            BudgetWriteFailure.gone,
          ),
        ),
        findsOne,
      );
    });
  });
}
