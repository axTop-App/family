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
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_entry_sheet.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/split_expense_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/split_expenses_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';
import '../support/split_seed.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

const _group = SplitGroup(id: 1, name: 'WG', role: 'owner');
const List<SplitMember> _members = [
  (userId: 2, name: 'Ben', role: 'owner', color: null),
  (userId: 1, name: 'Ada', role: 'admin', color: null),
];

/// Writing the shared expenses: expenses in the four ways of splitting,
/// payments and taking them back.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late BudgetWriter writer;

  setUp(() {
    chosenAppLanguage = 'de';
    server = FakeServer()
      ..clock = (() => _now)
      ..splitPayments.add(1);
    db = AppDatabase(NativeDatabase.memory());
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    writer = BudgetWriter(
      api: api,
      refresh: () async {},
      refreshRights: () async {},
      sessionEnded: () async {},
    );
    seedSplit(server);
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  group('Entwurf', () {
    SplitExpenseDraft fresh({SplitGroup group = _group}) =>
        SplitExpenseDraft.fresh(
          group: group,
          members: _members,
          me: 2,
          today: '2026-12-13',
        );

    test('an entry handed over fills a new expense; those responsible who '
        'are in the group share it', () {
      SplitExpenseDraft from(List<int> people) => SplitExpenseDraft.prefilled(
        group: _group,
        members: _members,
        me: 2,
        prefill: SplitPrefill(
          title: 'Supermarkt',
          cents: 5437,
          currency: 'EUR',
          date: '2026-12-19',
          people: people,
        ),
      );
      final draft = from([1, 6]);
      expect(draft.title, 'Supermarkt');
      expect(draft.amount, '54,37');
      expect(draft.currency, 'EUR');
      expect(draft.date, '2026-12-19');
      expect(draft.payer, 2);
      expect(draft.participants, {1});
      expect(draft.fault, isNull);
      // Nobody of them in the group: the group shares it.
      expect(from([6]).participants, {1, 2});
    });

    test('an entry keeps its amount in every currency', () {
      String amount(String currency, int cents, [int? mills]) =>
          SplitExpenseDraft.prefilled(
            group: _group,
            members: _members,
            me: 2,
            prefill: SplitPrefill(
              title: 'x',
              cents: cents,
              mills: mills,
              currency: currency,
              date: '2026-12-19',
            ),
          ).amount;
      expect(amount('JPY', 120000), '1200');
      expect(amount('KWD', 123), '1,230');
      expect(amount('KWD', 123, 1234), '1,234');
    });

    test('a new expense: paid by me, shared by all in the group way', () {
      final draft = fresh(
        group: const SplitGroup(
          id: 1,
          name: 'WG',
          defaultMethod: 'percentage',
          defaultConfig: {2: '60', 1: '40.5'},
        ),
      );
      expect(draft.payer, 2);
      expect(draft.participants, {1, 2});
      expect(draft.method, 'percentage');
      expect(draft.valueOf(1), '40,5');
      expect(draft.date, '2026-12-13');
    });

    test('in equal parts the body carries text and no splits', () {
      final draft = fresh().copyWith(title: ' Pizza ', amount: '24');
      expect(draft.fault, isNull);
      expect(draft.body(), {
        'title': 'Pizza',
        'amount': '24.00',
        'currency': 'EUR',
        'expense_date': '2026-12-13',
        'payer_id': 2,
        'split_method': 'equal',
        'budget_category': null,
        'description': null,
        'participants': [2, 1],
        'splits': <Object>[],
      });
      expect(
        draft.body(replace: true),
        containsPair('converted_amount', '24.00'),
      );
      expect(
        draft.body(replace: true),
        containsPair('exchange_snapshot', null),
      );
    });

    test('checks as the web app does', () {
      final base = fresh().copyWith(title: 'Strom', amount: '10');
      expect(fresh().fault, SplitFault.amount);
      expect(fresh().copyWith(amount: '10').fault, SplitFault.title);
      expect(base.copyWith(amount: '1,005').fault, SplitFault.amount);
      expect(base.copyWith(amount: '0').fault, SplitFault.amount);
      expect(base.copyWith(participants: {}).fault, SplitFault.participants);

      final percent = base
          .copyWith(method: 'percentage')
          .withValue(2, '40')
          .withValue(1, '50');
      expect(percent.total, 9000);
      expect(percent.fault, SplitFault.split);
      final whole = percent.withValue(1, '60');
      expect(whole.fault, isNull);
      expect(whole.body()['splits'], [
        {'user_id': 2, 'percentage': '40.00'},
        {'user_id': 1, 'percentage': '60.00'},
      ]);

      final exact = base
          .copyWith(method: 'exact')
          .withValue(2, '3,00')
          .withValue(1, '3,00');
      expect(exact.fault, SplitFault.split);
      expect(exact.withValue(1, '7').body()['splits'], [
        {'user_id': 2, 'amount': '3.00'},
        {'user_id': 1, 'amount': '7.00'},
      ]);

      final shares = base.copyWith(method: 'shares').withValue(2, '1');
      expect(shares.withValue(1, '0').fault, SplitFault.split);
      expect(shares.withValue(1, '1000000').fault, isNull);
      expect(shares.withValue(1, '1000001').fault, SplitFault.split);
      expect(shares.withValue(1, '2').body()['splits'], [
        {'user_id': 2, 'shares': 1},
        {'user_id': 1, 'shares': 2},
      ]);
      // Only those taking part count.
      expect(shares.copyWith(participants: {2}).fault, isNull);
    });

    test('editing derives the values from the stored shares', () {
      const expense = SplitExpense(
        id: 3,
        groupId: 1,
        title: 'Sh',
        money: SplitMoney('10.00', 'EUR'),
        payerId: 2,
        method: 'shares',
        date: '2026-12-10',
        shares: [
          (userId: 1, name: 'Ada', money: SplitMoney('3.34', 'EUR')),
          (userId: 2, name: 'Ben', money: SplitMoney('6.66', 'EUR')),
        ],
      );
      final draft = SplitExpenseDraft.of(expense, _members);
      expect(draft.amount, '10,00');
      expect(draft.method, 'shares');
      expect([draft.valueOf(1), draft.valueOf(2)], ['167', '333']);
      final percent = draft.copyWith(method: 'percentage');
      expect([percent.valueOf(1), percent.valueOf(2)], ['33,40', '66,60']);
      expect(percent.fault, isNull);
      final exact = draft.copyWith(method: 'exact');
      expect([exact.valueOf(1), exact.valueOf(2)], ['3,34', '6,66']);
      expect(draft == SplitExpenseDraft.of(expense, _members), isTrue);
      expect(draft.withValue(1, '168') == draft, isFalse);
    });
  });

  group('Writer', () {
    test('files, replaces and deletes expenses', () async {
      expect(
        await writer.saveSplitExpense(
          group: 1,
          body: {'title': 'Pizza', 'amount': '24.00'},
          key: 'k1',
        ),
        isNull,
      );
      expect(server.splitWrites.last.path, 'groups/1/expenses');
      server.wrongOnPurpose = true;
      expect(
        await writer.saveSplitExpense(
          group: 1,
          id: 1,
          body: {'title': 'X', 'amount': '1.00'},
          key: 'k2',
        ),
        BudgetWriteFailure.refused,
      );
      server.splitForbidden.add(1);
      expect(await writer.deleteSplitExpense(1), BudgetWriteFailure.notOwner);
      expect(await writer.deleteSplitExpense(99), isNull);
      server.splitGroups.first['status'] = 'archived';
      expect(
        await writer.saveSplitExpense(
          group: 2,
          body: {'title': 'A', 'amount': '1.00'},
          key: 'k3',
        ),
        BudgetWriteFailure.archived,
      );
    });

    test('notes payments and takes them back once', () async {
      expect(
        await writer.settleSplit(
          group: 1,
          payer: 2,
          payee: 1,
          amount: '10.00',
          currency: 'EUR',
          key: 'k',
        ),
        isNull,
      );
      expect(server.splitWrites.last.body, {
        'payer_id': 2,
        'payee_id': 1,
        'amount': '10.00',
        'currency': 'EUR',
      });
      expect(
        (await writer.reverseSplitSettlement(group: 1, settlement: 1)).failure,
        isNull,
      );
      expect(
        (await writer.reverseSplitSettlement(group: 1, settlement: 1)).failure,
        isNull,
      );
      expect(server.splitWrites.last.path, 'groups/1/settlements/1/reverse');
    });
  });

  group('Seiten', () {
    Future<void> pump(
      WidgetTester tester, {
      bool mayWrite = true,
      String at = '/more/budget/split/1',
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: at,
        routes: [
          GoRoute(path: '/', builder: (context, state) => const _HandPage()),
          GoRoute(
            path: '/more/budget/split',
            builder: (context, state) => const Text('Alle Gruppen'),
          ),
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
              expense: state.extra is SplitExpense
                  ? state.extra! as SplitExpense
                  : null,
              prefill: state.extra is SplitPrefill
                  ? state.extra! as SplitPrefill
                  : null,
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
            budgetMayWriteProvider.overrideWithValue(mayWrite),
            budgetWriterProvider.overrideWithValue(writer),
            budgetHeldProvider.overrideWithValue(
              const BudgetHeld(
                categories: {
                  'groceries': BudgetCategory(
                    key: 'groceries',
                    label: 'Lebensmittel',
                    income: false,
                  ),
                },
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

    Finder field(String label) =>
        find.ancestor(of: find.text(label), matching: find.byType(TextField));

    group('from a budget entry', () {
      Future<void> hand(WidgetTester tester) async {
        await pump(tester, at: '/');
        await tester.tap(find.text('Buchung'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('budget to split')));
        await tester.pumpAndSettle();
      }

      String text(WidgetTester tester, String label) =>
          tester.widget<TextField>(field(label)).controller!.text;

      testWidgets('asks which group where there are several, then fills the '
          'expense; it goes with those responsible in the group', (
        tester,
      ) async {
        await hand(tester);
        expect(find.text('In welche Gruppe?'), findsOneWidget);
        expect(find.text('Alte Reise'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('split choose 1')));
        await tester.pumpAndSettle();

        expect(text(tester, 'Titel'), 'Supermarkt');
        expect(text(tester, 'Betrag'), '54,37');
        await tester.tap(find.text('Speichern'));
        await tester.pumpAndSettle();
        final sent = server.splitWrites.single;
        expect(sent.path, 'groups/1/expenses');
        expect(sent.body, containsPair('title', 'Supermarkt'));
        expect(sent.body, containsPair('amount', '54.37'));
        expect(sent.body, containsPair('expense_date', '2026-12-12'));
        expect(sent.body['participants'], [1]);
      });

      testWidgets('one group opens at once; none opens the shared expenses', (
        tester,
      ) async {
        server.splitGroups.removeWhere((g) => g['id'] == 2);
        await hand(tester);
        expect(find.text('In welche Gruppe?'), findsNothing);
        expect(text(tester, 'Titel'), 'Supermarkt');
        // Left untouched, the form goes without asking.
        final NavigatorState navigator = tester.state(
          find.byType(Navigator).last,
        );
        await navigator.maybePop();
        await tester.pumpAndSettle();
        expect(find.text('Buchung'), findsOneWidget);

        server.splitGroups.removeWhere((g) => g['id'] == 1);
        await tester.tap(find.text('Buchung'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('budget to split')));
        await tester.pumpAndSettle();
        expect(find.text('Alle Gruppen'), findsOneWidget);
      });

      testWidgets('offline it says so and stays', (tester) async {
        server.offline = true;
        await hand(tester);
        expect(find.text('In welche Gruppe?'), findsNothing);
        expect(find.textContaining('Verbindung'), findsWidgets);
        expect(find.text('Buchung'), findsOneWidget);
      });
    });

    testWidgets('a new expense goes as text and shows in the list', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Ausgabe hinzufügen'));
      await tester.pumpAndSettle();
      expect(find.text('Alle zahlen den gleichen Anteil.'), findsOneWidget);

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Gib einen Betrag über 0 ein, mit höchstens 2 Stellen nach '
          'dem Komma.',
        ),
        findsOneWidget,
      );
      await tester.enterText(field('Betrag'), '24');
      await tester.enterText(field('Titel'), 'Pizza');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final sent = server.splitWrites.single;
      expect(sent.path, 'groups/1/expenses');
      expect(sent.body, containsPair('amount', '24.00'));
      expect(sent.body, containsPair('split_method', 'equal'));
      expect(sent.body['participants'], [2, 1]);
      expect(find.text('Ausgabe gespeichert.'), findsOneWidget);
      expect(find.text('Pizza'), findsOneWidget);
    });

    testWidgets('percentages that are not 100 stay on the form', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Ausgabe hinzufügen'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Betrag'), '10');
      await tester.enterText(field('Titel'), 'Strom');
      await tester.tap(find.text('Gleich'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Prozent').last);
      await tester.pumpAndSettle();
      final values = find.descendant(
        of: find.byType(Row),
        matching: find.byType(TextField),
      );
      await tester.enterText(values.at(values.evaluate().length - 2), '40');
      await tester.enterText(values.last, '50');
      await tester.pump();
      const hint =
          'Gib für jedes ausgewählte Mitglied einen Prozentsatz ein. Die '
          'Summe muss 100 % sein. Aktuelle Summe: 90 %';
      expect(find.text(hint), findsOneWidget);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.splitWrites, isEmpty);
      final shown = tester.widget<Text>(find.text(hint));
      expect(
        shown.style?.color,
        Theme.of(tester.element(find.text(hint))).colorScheme.error,
      );
    });

    testWidgets('own expenses can be changed and deleted', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Wocheneinkauf'));
      await tester.pumpAndSettle();
      expect(find.text('Bearbeiten'), findsOneWidget);
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      expect(find.text('Ausgabe bearbeiten'), findsOneWidget);
      await tester.enterText(field('Titel'), 'Großeinkauf');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final sent = server.splitWrites.single;
      expect(sent.method, 'PUT');
      expect(sent.path, 'expenses/1');
      expect(sent.body, containsPair('title', 'Großeinkauf'));
      expect(sent.body, containsPair('description', null));
      expect(sent.body, containsPair('budget_category', 'groceries'));

      await tester.tap(find.text('Großeinkauf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('„Großeinkauf“ löschen?'), findsOneWidget);
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(server.splitWrites.last.method, 'DELETE');
      expect(find.text('„Großeinkauf“ gelöscht.'), findsOneWidget);
      expect(find.text('Großeinkauf'), findsNothing);
    });

    testWidgets('what others entered stays as it is for a plain member', (
      tester,
    ) async {
      server.splitGroups[1]['member_role'] = 'guest';
      server.splitExpenses[1]!.first['created_by'] = 1;
      await pump(tester);
      await tester.tap(find.text('Strom Dezember'));
      await tester.pumpAndSettle();
      expect(find.text('Bearbeiten'), findsNothing);
      expect(find.text('Löschen'), findsNothing);
    });

    testWidgets('a debt is settled and a payment taken back', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Ausgleichen'));
      await tester.pumpAndSettle();
      expect(find.text('10,00'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Zahlung eintragen'));
      await tester.pumpAndSettle();
      expect(server.splitWrites.single.body, {
        'payer_id': 2,
        'payee_id': 1,
        'amount': '10.00',
        'currency': 'EUR',
      });
      expect(find.text('Zahlung eingetragen.'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Stornieren'), 300);
      await tester.ensureVisible(find.text('Stornieren'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stornieren'));
      await tester.pumpAndSettle();
      expect(find.text('Diese Zahlung stornieren?'), findsOneWidget);
      expect(find.textContaining('Ada an Ben, 10,00'), findsOneWidget);
      await tester.tap(find.text('Stornieren').last);
      await tester.pumpAndSettle();
      expect(server.splitWrites.last.path, 'groups/1/settlements/1/reverse');
      expect(find.text('Zahlung storniert.'), findsOneWidget);
    });

    testWidgets('the same person cannot pay themselves', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Ausgleichen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ada').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ben').last);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Zahler und Empfänger müssen zwei verschiedene Personen sein.',
        ),
        findsOneWidget,
      );
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Zahlung eintragen'),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('read-only and archived groups offer no writing', (
      tester,
    ) async {
      await pump(tester, mayWrite: false);
      expect(find.byTooltip('Ausgabe hinzufügen'), findsNothing);
      expect(find.text('Ausgleichen'), findsNothing);
      await tester.scrollUntilVisible(find.text('Zahlung eingetragen'), 300);
      expect(find.text('Stornieren'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await pump(tester, at: '/more/budget/split/3');
      expect(find.text('Alte Reise'), findsOneWidget);
      expect(find.byTooltip('Ausgabe hinzufügen'), findsNothing);
    });
  });
}

/// A page with an entry whose sheet hands it to the shared expenses.
class _HandPage extends StatelessWidget {
  const _HandPage();

  static const entry = BudgetEntry(
    id: 4,
    title: 'Supermarkt',
    cents: -5437,
    date: '2026-12-12',
    category: 'groceries',
    responsible: [
      (id: 1, name: 'Ada', color: null),
      (id: 6, name: 'Clara', color: null),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: TextButton(
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        builder: (context) => Consumer(
          builder: (context, ref, _) => OutlinedButton(
            key: const ValueKey('budget to split'),
            onPressed: () => handBudgetEntryToSplit(context, ref, entry),
            child: const Text('Übernehmen'),
          ),
        ),
      ),
      child: const Text('Buchung'),
    ),
  );
}
