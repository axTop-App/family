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

const List<SplitMember> _members = [
  (userId: 2, name: 'Ben', role: 'owner', color: null),
  (userId: 1, name: 'Ada', role: 'admin', color: null),
];

/// "Hotel": 10 USD that came to 9 EUR, as the throwaway server hands it
/// out, the rate as text.
Map<String, dynamic> _hotel({
  String converted = '9.00',
  String into = 'EUR',
  List<(int, String, String)> splits = const [
    (1, 'Ada', '4.50'),
    (2, 'Ben', '4.50'),
  ],
  Object? rate = '{"rate":0.9,"source":"probe"}',
}) => {
  ...splitExpenseRow(7, 'Hotel', '10.00'),
  'currency': 'USD',
  'converted_amount': converted,
  'converted_currency': into,
  'exchange_snapshot': rate,
  'splits': [
    for (final (user, name, share) in splits)
      {
        'user_id': user,
        'display_name': name,
        'amount': share,
        'currency': into,
      },
  ],
};

/// An expense paid in one currency and counted in another is changed in
/// the app: the conversion stays while amount and currency do.
void main() {
  setUpAll(initializeDateFormatting);

  group('Entwurf', () {
    SplitExpenseDraft draft([Map<String, dynamic>? row]) =>
        SplitExpenseDraft.of(SplitExpense.fromJson(row ?? _hotel())!, _members);

    test('the rate is read from the text of the server, and what is no '
        'object counts as none', () {
      final hotel = SplitExpense.fromJson(_hotel())!;
      expect(hotel.foreign, isTrue);
      expect(hotel.converted!.amount, '9.00');
      expect(hotel.snapshot, {'rate': 0.9, 'source': 'probe'});
      expect(SplitExpense.fromJson(_hotel(rate: {'rate': 1.5}))!.snapshot, {
        'rate': 1.5,
      });
      for (final odd in <Object?>[null, 'null', '"abc"', '[1]', 'kaputt', 7]) {
        expect(
          SplitExpense.fromJson(_hotel(rate: odd))!.snapshot,
          isNull,
          reason: '$odd',
        );
      }
      // An expense in its own currency has no conversion to keep.
      final plain = SplitExpense.fromJson({
        ...splitExpenseRow(1, 'Brot', '3.00'),
        'converted_amount': '3.00',
        'converted_currency': 'EUR',
      })!;
      expect(plain.foreign, isFalse);
      expect(SplitExpenseDraft.of(plain, _members).conversion, isNull);
    });

    test('unchanged, the conversion goes back as it came', () {
      final hotel = draft();
      expect(hotel.kept, isNotNull);
      final body = hotel.copyWith(title: 'Hotel Lissabon').body(replace: true);
      expect(body, containsPair('amount', '10.00'));
      expect(body, containsPair('currency', 'USD'));
      expect(body, containsPair('converted_amount', '9.00'));
      expect(body, containsPair('converted_currency', 'EUR'));
      expect(body['exchange_snapshot'], {'rate': 0.9, 'source': 'probe'});
      // The same amount typed another way is still the same amount.
      expect(hotel.copyWith(amount: '10').kept, isNotNull);
      expect(hotel.copyWith(amount: '10,0').kept, isNotNull);
      // A conversion without a rate goes back without one.
      final bare = draft(_hotel(rate: null)).body(replace: true);
      expect(bare, containsPair('converted_amount', '9.00'));
      expect(bare.containsKey('exchange_snapshot'), isTrue);
      expect(bare['exchange_snapshot'], isNull);
    });

    test('another amount or currency ends it: what was typed counts, '
        'without a rate', () {
      final hotel = draft();
      for (final changed in [
        hotel.copyWith(amount: '12'),
        hotel.copyWith(currency: 'EUR'),
      ]) {
        expect(changed.kept, isNull);
        final body = changed.body(replace: true);
        expect(body['converted_amount'], body['amount']);
        expect(body['converted_currency'], body['currency']);
        expect(body['exchange_snapshot'], isNull);
        expect(changed.shareCurrency, changed.currency);
      }
      // Back to what it was, the conversion is there again.
      expect(
        hotel.copyWith(amount: '12').copyWith(amount: '10,00').kept,
        isNotNull,
      );
      // What cannot be read keeps nothing.
      expect(hotel.copyWith(amount: 'abc').kept, isNull);
      // A new expense has none, whatever is typed.
      expect(hotel.body().containsKey('converted_amount'), isFalse);
    });

    test('exact shares of a kept conversion stand in its currency and add '
        'up to the converted amount', () {
      final hotel = draft().copyWith(method: 'exact');
      expect(hotel.shareCurrency, 'EUR');
      expect(hotel.shareBasis, 900);
      // As stored: 4,50 each, in EUR.
      expect([hotel.valueOf(1), hotel.valueOf(2)], ['4,50', '4,50']);
      expect(hotel.fault, isNull);
      // 6 + 4 is what was paid, not what it came to: the server refuses.
      final paid = hotel.withValue(1, '6').withValue(2, '4');
      expect(paid.total, 1000);
      expect(paid.fault, SplitFault.split);
      final counted = hotel.withValue(1, '5').withValue(2, '4');
      expect(counted.fault, isNull);
      expect(counted.body(replace: true)['splits'], [
        {'user_id': 2, 'amount': '4.00'},
        {'user_id': 1, 'amount': '5.00'},
      ]);
      // With another amount the shares count against what was typed.
      final ended = counted.copyWith(amount: '12');
      expect(ended.shareBasis, 1200);
      expect(ended.fault, SplitFault.split);
      expect(ended.withValue(1, '8').fault, isNull);
    });

    test('the places of the shares are those the server keeps for the '
        'conversion, not those the currency is shown with', () {
      // Paid in a currency without places, counted in one with three.
      final row = {
        ..._hotel(
          converted: '3.581',
          into: 'KWD',
          splits: [(1, 'Ada', '1.791'), (2, 'Ben', '1.790')],
        ),
        'amount': '1500',
        'currency': 'JPY',
      };
      final hotel = draft(row).copyWith(method: 'exact');
      expect(hotel.digits, 0);
      expect(hotel.shareDigits, 3);
      expect(hotel.shareBasis, 3581);
      expect([hotel.valueOf(1), hotel.valueOf(2)], ['1,791', '1,790']);
      expect(hotel.fault, isNull);
      final body = hotel.body(replace: true);
      expect(body, containsPair('amount', '1500'));
      expect(body, containsPair('converted_amount', '3.581'));
      expect(body['splits'], [
        {'user_id': 2, 'amount': '1.790'},
        {'user_id': 1, 'amount': '1.791'},
      ]);
      // The server keeps two places where the field shows none: "900.00"
      // is the 900 that was typed.
      final yen = draft({..._hotel(), 'amount': '900.00', 'currency': 'JPY'});
      expect(yen.copyWith(amount: '900').kept, isNotNull);
      expect(yen.copyWith(amount: '901').kept, isNull);
    });
  });

  group('Seiten', () {
    late FakeServer server;
    late AppDatabase db;
    late ApiClient api;
    late BudgetWriter writer;

    setUp(() {
      chosenAppLanguage = 'de';
      server = FakeServer()..clock = () => _now;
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
      server.splitExpenses[1]!.insert(0, _hotel());
    });

    tearDown(() {
      chosenAppLanguage = null;
      return db.close();
    });

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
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
              expense: state.extra is SplitExpense
                  ? state.extra! as SplitExpense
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
            budgetMayWriteProvider.overrideWithValue(true),
            budgetWriterProvider.overrideWithValue(writer),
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

    String hint(WidgetTester tester) => tester
        .widget<Text>(find.byKey(const ValueKey('split conversion')))
        .data!;

    Future<void> open(WidgetTester tester) async {
      await pump(tester);
      await tester.tap(find.text('Hotel'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Web-App'), findsNothing);
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      expect(find.text('Ausgabe bearbeiten'), findsOneWidget);
    }

    Map<String, dynamic> stored() =>
        server.splitExpenses[1]!.firstWhere((row) => row['id'] == 7);

    testWidgets('a converted expense is changed in the app; the title alone '
        'keeps the conversion and its rate', (tester) async {
      await open(tester);
      expect(hint(tester), contains('Umgerechnet in 9,00\u00a0€.'));
      await tester.enterText(field('Titel'), 'Hotel Lissabon');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      final sent = server.splitWrites.single;
      expect(sent.method, 'PUT');
      expect(sent.path, 'expenses/7');
      expect(sent.body, containsPair('amount', '10.00'));
      expect(sent.body, containsPair('currency', 'USD'));
      expect(sent.body, containsPair('converted_amount', '9.00'));
      expect(sent.body, containsPair('converted_currency', 'EUR'));
      expect(sent.body['exchange_snapshot'], {'rate': 0.9, 'source': 'probe'});
      expect(stored()['title'], 'Hotel Lissabon');
      expect(stored()['converted_amount'], '9.00');
      expect(stored()['exchange_snapshot'], '{"rate":0.9,"source":"probe"}');
      expect(find.text('Ausgabe gespeichert.'), findsOneWidget);
    });

    testWidgets('exact shares are typed in the currency of the conversion '
        'and checked against it', (tester) async {
      await open(tester);
      await tester.tap(find.text('Gleich'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exakter Betrag').last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Exakte Anteile in EUR, umgerechnet aus 10,00'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Aktuelle Summe: 9,00\u00a0€'),
        findsOneWidget,
      );
      // The shares carry the currency they are counted in.
      expect(find.text('EUR'), findsNWidgets(2));

      final values = find.descendant(
        of: find.byType(Row),
        matching: find.byType(TextField),
      );
      // What was paid does not add up to what it came to.
      await tester.enterText(values.at(values.evaluate().length - 2), '6');
      await tester.enterText(values.last, '4');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.splitWrites, isEmpty);

      await tester.enterText(values.at(values.evaluate().length - 2), '5');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final sent = server.splitWrites.single;
      expect(sent.body, containsPair('split_method', 'exact'));
      expect(sent.body, containsPair('converted_amount', '9.00'));
      expect(sent.body['splits'], [
        {'user_id': 2, 'amount': '5.00'},
        {'user_id': 1, 'amount': '4.00'},
      ]);
      final part = (stored()['splits'] as List).first as Map;
      expect(
        (part['user_id'], part['amount'], part['currency']),
        (1, '4.00', 'EUR'),
      );
    });

    testWidgets('another amount ends the conversion, and the form says so', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(field('Betrag'), '12');
      await tester.pumpAndSettle();
      expect(
        hint(tester),
        'Die Umrechnung entfällt: Die Anteile zählen jetzt in USD.',
      );
      // Typed back, it stays.
      await tester.enterText(field('Betrag'), '10');
      await tester.pumpAndSettle();
      expect(hint(tester), contains('Umgerechnet in 9,00\u00a0€.'));

      await tester.enterText(field('Betrag'), '12');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final sent = server.splitWrites.single;
      expect(sent.body, containsPair('amount', '12.00'));
      expect(sent.body, containsPair('converted_amount', '12.00'));
      expect(sent.body, containsPair('converted_currency', 'USD'));
      expect(sent.body['exchange_snapshot'], isNull);
      expect(stored()['exchange_snapshot'], isNull);
    });

    testWidgets('an expense in its own currency says nothing of a '
        'conversion', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Wocheneinkauf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('split conversion')), findsNothing);
    });

    test('the test server takes the rate as an object only and counts '
        'exact shares against the converted amount, as measured', () async {
      Map<String, Object?> body(Object? rate, List<String> shares) => {
        'title': 'Hotel',
        'description': null,
        'amount': '10.00',
        'currency': 'USD',
        'converted_amount': '9.00',
        'converted_currency': 'EUR',
        'exchange_snapshot': rate,
        'split_method': 'exact',
        'expense_date': '2026-12-10',
        'splits': [
          for (final (index, share) in shares.indexed)
            {'user_id': index + 1, 'amount': share},
        ],
      };
      Future<BudgetWriteFailure?> put(Map<String, Object?> body) =>
          writer.saveSplitExpense(group: 1, id: 7, body: body, key: 'k');
      server.wrongOnPurpose = true;
      expect(await put(body('abc', ['5.00', '4.00'])), isNotNull);
      expect(await put(body(null, ['6.00', '4.00'])), isNotNull);
      expect(await put(body({'rate': 0.9}, ['5.00', '4.00'])), isNull);
      expect(stored()['exchange_snapshot'], '{"rate":0.9}');
    });
  });
}
