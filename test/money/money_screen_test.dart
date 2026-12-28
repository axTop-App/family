import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/money/money.dart';
import 'package:yuvomi_mobile/core/money/money_failure.dart';
import 'package:yuvomi_mobile/features/money/money_screen.dart';
import 'package:yuvomi_mobile/features/money/money_sheet.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// What the card, the page and the form of the pocket money show.
void main() {
  setUpAll(initializeDateFormatting);

  // The space between amount and sign does not break.
  String eur(String amount) => '$amount €';

  MoneyAccount account({int balance = 500, MoneyPlan? plan}) => MoneyAccount(
    userId: 4,
    balance: balance,
    currency: 'EUR',
    digits: 2,
    plan: plan,
  );

  const weekly = MoneyPlan(
    amount: 200,
    monthly: false,
    nextDay: '2026-11-30',
    paused: false,
  );

  const kiosk = MoneyRequest(
    id: 4,
    kind: MoneyRequestKind.withdrawal,
    amount: 200,
    state: MoneyRequestState.open,
    createdAt: '2026-11-26T19:57:14Z',
    note: 'Kiosk',
  );

  MoneyRequest decided(int id, MoneyRequestState state) => MoneyRequest(
    id: id,
    kind: MoneyRequestKind.deposit,
    amount: 50,
    state: state,
    createdAt: '2026-11-28T14:08:44Z',
    decidedAt: '2026-11-28T14:08:53Z',
    decidedBy: 'Dev Admin',
  );

  MoneyEntry entry(
    int id,
    int delta,
    MoneyEntryKind kind, {
    String? reason,
    String? actor = 'Dev Admin',
  }) => MoneyEntry(
    id: id,
    delta: delta,
    kind: kind,
    createdAt: '2026-11-28T14:09:01Z',
    reason: reason,
    actor: actor,
  );

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(1080, 4200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );
    await tester.pump();
  }

  group('the card in the overview', () {
    testWidgets('names the balance and opens the page', (tester) async {
      var opened = 0;
      await show(tester, MoneyCard(account: account(), onTap: () => opened++));
      expect(find.text('Taschengeld'), findsOneWidget);
      expect(find.text(eur('5,00')), findsOneWidget);
      await tester.tap(find.text('Taschengeld'));
      expect(opened, 1);
    });
  });

  group('the page', () {
    Widget page(
      MoneyBook book, {
      bool canWrite = true,
      List<MoneyRequestKind>? asked,
      List<MoneyRequest>? cancelled,
      int? cancelling,
    }) => MoneyView(
      book: book,
      canWrite: canWrite,
      cancelling: cancelling,
      onAsk: (kind) => asked?.add(kind),
      onCancel: (request) => cancelled?.add(request),
    );

    testWidgets('balance and weekly plan with the next credit', (tester) async {
      await show(tester, page(MoneyBook(account: account(plan: weekly))));
      expect(find.text(eur('5,00')), findsOneWidget);
      expect(
        find.textContaining(
          '${eur('2,00')} jede Woche · nächste Gutschrift am Mo., 30.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a paused monthly plan says so instead of a day', (
      tester,
    ) async {
      await show(
        tester,
        page(
          MoneyBook(
            account: account(
              plan: const MoneyPlan(
                amount: 1000,
                monthly: true,
                nextDay: '2026-11-30',
                paused: true,
              ),
            ),
          ),
        ),
      );
      expect(
        find.text('${eur('10,00')} jeden Monat · pausiert'),
        findsOneWidget,
      );
    });

    testWidgets('without a plan there is no line for it', (tester) async {
      await show(tester, page(MoneyBook(account: account())));
      expect(find.textContaining('jede Woche'), findsNothing);
      expect(find.textContaining('pausiert'), findsNothing);
    });

    testWidgets('an open request with kind, amount, note and state, and the '
        'way to take it back', (tester) async {
      final cancelled = <MoneyRequest>[];
      await show(
        tester,
        page(
          MoneyBook(account: account(), open: const [kiosk]),
          cancelled: cancelled,
        ),
      );
      expect(find.text('Offene Anfragen'), findsOneWidget);
      expect(find.text('Auszahlung · ${eur('2,00')}'), findsOneWidget);
      expect(find.text('„Kiosk“'), findsOneWidget);
      expect(find.textContaining('offen · Wartet'), findsOneWidget);
      await tester.tap(find.text('Zurückziehen'));
      expect(cancelled, [kiosk]);
    });

    testWidgets('decided requests are folded, with their number; opened, '
        'each says how it ended and who decided', (tester) async {
      await show(
        tester,
        page(
          MoneyBook(
            account: account(),
            decided: [
              decided(20, MoneyRequestState.rejected),
              decided(19, MoneyRequestState.accepted),
              decided(18, MoneyRequestState.withdrawn),
            ],
          ),
        ),
      );
      expect(find.text('Offene Anfragen'), findsNothing);
      expect(find.text('Entschiedene Anfragen (3)'), findsOneWidget);
      expect(find.textContaining('angenommen'), findsNothing);
      await tester.tap(find.text('Entschiedene Anfragen (3)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('angenommen · Dev Admin'), findsOneWidget);
      expect(find.textContaining('abgelehnt · Dev Admin'), findsOneWidget);
      expect(find.textContaining('zurückgezogen'), findsOneWidget);
      expect(find.text('Einzahlung · ${eur('0,50')}'), findsNWidgets(3));
      // Nothing decided is taken back.
      expect(find.text('Zurückziehen'), findsNothing);
    });

    testWidgets('without requests both sections are missing', (tester) async {
      await show(tester, page(MoneyBook(account: account())));
      expect(find.text('Offene Anfragen'), findsNothing);
      expect(find.textContaining('Entschiedene Anfragen'), findsNothing);
      expect(find.text('Noch keine Buchungen'), findsOneWidget);
    });

    testWidgets('the history names amount with sign, reason or kind, and who '
        'booked', (tester) async {
      await show(
        tester,
        page(
          MoneyBook(
            account: account(),
            entries: [
              entry(53, 200, MoneyEntryKind.allowance, actor: null),
              entry(52, -50, MoneyEntryKind.adjustment),
              entry(49, -400, MoneyEntryKind.withdrawal, reason: 'Messung A'),
              entry(48, -100, MoneyEntryKind.withdrawal),
              entry(47, 50, MoneyEntryKind.deposit),
              entry(46, 1, MoneyEntryKind.other),
              entry(
                4,
                500,
                MoneyEntryKind.credit,
                reason: 'Taschengeld November',
              ),
            ],
          ),
        ),
      );
      expect(find.text('Verlauf'), findsOneWidget);
      expect(find.text('Taschengeld'), findsOneWidget);
      expect(find.text('+${eur('2,00')}'), findsOneWidget);
      expect(find.text('Korrektur'), findsOneWidget);
      expect(find.text('−${eur('0,50')}'), findsOneWidget);
      expect(find.text('Messung A'), findsOneWidget);
      expect(find.text('−${eur('4,00')}'), findsOneWidget);
      expect(find.text('Auszahlung'), findsOneWidget);
      expect(find.text('Einzahlung'), findsOneWidget);
      expect(find.text('Buchung'), findsOneWidget);
      expect(find.text('Taschengeld November'), findsOneWidget);
      expect(find.text('+${eur('5,00')}'), findsOneWidget);
      expect(find.textContaining('· Dev Admin'), findsNWidgets(6));
      expect(find.textContaining('Web-App'), findsNothing);
    });

    testWidgets('with as many entries as the device keeps, older ones are in '
        'the web app', (tester) async {
      await show(
        tester,
        page(
          MoneyBook(
            account: account(),
            entries: [
              for (var i = moneyEntryLimit; i > 0; i--)
                entry(i, 1, MoneyEntryKind.credit),
            ],
          ),
        ),
      );
      await tester.drag(find.byType(ListView), const Offset(0, -100000));
      await tester.pump();
      expect(
        find.text('Ältere Buchungen stehen in der Web-App.'),
        findsOneWidget,
      );
    });

    testWidgets('asking for a withdrawal and for a deposit', (tester) async {
      final asked = <MoneyRequestKind>[];
      await show(tester, page(MoneyBook(account: account()), asked: asked));
      await tester.tap(find.text('Auszahlen'));
      await tester.tap(find.text('Einzahlen'));
      expect(asked, [MoneyRequestKind.withdrawal, MoneyRequestKind.deposit]);
    });

    testWidgets('with nothing on the account only a deposit can be asked '
        'for', (tester) async {
      final asked = <MoneyRequestKind>[];
      await show(
        tester,
        page(MoneyBook(account: account(balance: 0)), asked: asked),
      );
      await tester.tap(find.text('Auszahlen'));
      await tester.tap(find.text('Einzahlen'));
      expect(asked, [MoneyRequestKind.deposit]);
    });

    testWidgets('an account that may only read sees everything and can do '
        'nothing', (tester) async {
      await show(
        tester,
        page(
          MoneyBook(account: account(), open: const [kiosk]),
          canWrite: false,
        ),
      );
      expect(find.text(eur('5,00')), findsOneWidget);
      expect(find.text('Auszahlung · ${eur('2,00')}'), findsOneWidget);
      expect(find.text('Auszahlen'), findsNothing);
      expect(find.text('Einzahlen'), findsNothing);
      expect(find.text('Zurückziehen'), findsNothing);
      expect(find.textContaining('nur lesen'), findsOneWidget);
    });

    testWidgets('while one request is taken back none can be', (tester) async {
      final cancelled = <MoneyRequest>[];
      await show(
        tester,
        page(
          MoneyBook(account: account(), open: const [kiosk]),
          cancelled: cancelled,
          cancelling: 4,
        ),
      );
      await tester.tap(find.text('Zurückziehen'));
      expect(cancelled, isEmpty);
    });

    testWidgets('in English', (tester) async {
      await show(
        tester,
        page(
          MoneyBook(
            account: account(plan: weekly),
            open: const [kiosk],
            entries: [entry(52, -50, MoneyEntryKind.adjustment)],
          ),
        ),
        locale: 'en',
      );
      expect(find.text('€5.00'), findsOneWidget);
      expect(
        find.textContaining('€2.00 every week · next credit on'),
        findsOneWidget,
      );
      expect(find.text('Withdrawal · €2.00'), findsOneWidget);
      expect(find.text('Correction'), findsOneWidget);
      expect(find.text('Withdraw'), findsOneWidget);
    });
  });

  group('the form', () {
    late List<({MoneyRequestKind kind, int minor, String key, String? note})>
    sent;
    late List<MoneyFailure?> answers;

    setUp(() {
      sent = [];
      answers = [];
    });

    Widget form({
      MoneyRequestKind kind = MoneyRequestKind.withdrawal,
      int balance = 500,
    }) {
      var keys = 0;
      return Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (context) => MoneySheet(
                account: account(balance: balance),
                kind: kind,
                newKey: () => 'key-${++keys}',
                send:
                    ({
                      required kind,
                      required minor,
                      required key,
                      note,
                    }) async {
                      sent.add((
                        kind: kind,
                        minor: minor,
                        key: key,
                        note: note,
                      ));
                      return answers.isEmpty ? null : answers.removeAt(0);
                    },
              ),
            ),
            child: const Text('open'),
          ),
        ),
      );
    }

    Future<void> open(WidgetTester tester, Widget child) async {
      await show(tester, child);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Finder amountField() => find.byType(TextField).first;
    Finder noteField() => find.byType(TextField).last;
    bool canSend(WidgetTester tester, [String label = 'Anfragen']) =>
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, label))
            .onPressed !=
        null;

    testWidgets('a withdrawal goes out with amount and note, and the page '
        'says that an admin has to agree', (tester) async {
      await open(tester, form());
      expect(find.text('Auszahlung anfragen'), findsOneWidget);
      expect(find.text(eur('5,00')), findsOneWidget);
      expect(find.textContaining('Ein Admin muss zustimmen'), findsOneWidget);
      expect(canSend(tester), isFalse);

      await tester.enterText(amountField(), '1,50');
      await tester.enterText(noteField(), ' Eis ');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Anfragen'));
      await tester.pumpAndSettle();

      expect(sent, [
        (
          kind: MoneyRequestKind.withdrawal,
          minor: 150,
          key: 'key-1',
          note: 'Eis',
        ),
      ]);
      expect(find.text('Auszahlung anfragen'), findsNothing);
      expect(find.textContaining('Anfrage gestellt'), findsOneWidget);
    });

    testWidgets('a deposit without a note', (tester) async {
      await open(tester, form(kind: MoneyRequestKind.deposit));
      expect(find.text('Einzahlung anfragen'), findsOneWidget);
      await tester.enterText(amountField(), '10');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Anfragen'));
      await tester.pumpAndSettle();
      expect(
        (sent.single.kind, sent.single.minor, sent.single.note),
        (MoneyRequestKind.deposit, 1000, null),
      );
    });

    testWidgets('too many places and zero cannot be sent', (tester) async {
      await open(tester, form());
      await tester.enterText(amountField(), '1,234');
      await tester.pump();
      expect(canSend(tester), isFalse);
      await tester.enterText(amountField(), '0');
      await tester.pump();
      expect(canSend(tester), isFalse);
      await tester.enterText(amountField(), '2,5');
      await tester.pump();
      expect(canSend(tester), isTrue);
    });

    testWidgets('a withdrawal over the balance says so and cannot be sent', (
      tester,
    ) async {
      await open(tester, form());
      await tester.enterText(amountField(), '5,01');
      await tester.pump();
      expect(find.text('So viel ist nicht auf dem Konto.'), findsOneWidget);
      expect(canSend(tester), isFalse);
      await tester.enterText(amountField(), '5,00');
      await tester.pump();
      expect(find.text('So viel ist nicht auf dem Konto.'), findsNothing);
      expect(canSend(tester), isTrue);
    });

    testWidgets('a deposit over the balance can be sent', (tester) async {
      await open(tester, form(kind: MoneyRequestKind.deposit));
      await tester.enterText(amountField(), '20');
      await tester.pump();
      expect(canSend(tester), isTrue);
    });

    testWidgets('the note takes 500 characters and no more', (tester) async {
      await open(tester, form());
      await tester.enterText(noteField(), 'x' * 520);
      await tester.pump();
      expect(
        tester.widget<TextField>(noteField()).controller!.text.length,
        500,
      );
    });

    testWidgets('without a connection the form stays with what was typed, '
        'and the same content goes out again under the same key', (
      tester,
    ) async {
      answers = [MoneyFailure.offline, null];
      await open(tester, form());
      await tester.enterText(amountField(), '1,50');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Anfragen'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Verbindung nötig'), findsOneWidget);
      expect(find.text('1,50'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Erneut versuchen'));
      await tester.pumpAndSettle();
      expect([for (final s in sent) s.key], ['key-1', 'key-1']);
      expect(find.text('Auszahlung anfragen'), findsNothing);
    });

    testWidgets('after a try without an answer the fields are fixed, so the '
        'next try is the same request', (tester) async {
      answers = [MoneyFailure.unanswered, null];
      await open(tester, form());
      await tester.enterText(amountField(), '1,50');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Anfragen'));
      await tester.pumpAndSettle();

      expect(find.textContaining('höchstens einmal'), findsOneWidget);
      expect(tester.widget<TextField>(amountField()).enabled, isFalse);
      expect(tester.widget<TextField>(noteField()).enabled, isFalse);
      await tester.tap(find.widgetWithText(FilledButton, 'Erneut versuchen'));
      await tester.pumpAndSettle();
      expect(
        [for (final s in sent) (s.key, s.minor)],
        [('key-1', 150), ('key-1', 150)],
      );
    });

    testWidgets('other content gets another key', (tester) async {
      answers = [MoneyFailure.temporary, null];
      await open(tester, form());
      await tester.enterText(amountField(), '1,50');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Anfragen'));
      await tester.pumpAndSettle();
      expect(find.textContaining('kann gerade nicht'), findsOneWidget);

      await tester.enterText(amountField(), '2');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Erneut versuchen'));
      await tester.pumpAndSettle();
      expect(
        [for (final s in sent) (s.key, s.minor)],
        [('key-1', 150), ('key-2', 200)],
      );
    });

    testWidgets('a balance that no longer covers it and an amount the server '
        'does not take are said in the form', (tester) async {
      answers = [MoneyFailure.insufficientFunds, MoneyFailure.invalid];
      await open(tester, form());
      await tester.enterText(amountField(), '1,50');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Anfragen'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Guthaben reicht'), findsOneWidget);
      expect(find.text('Auszahlung anfragen'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Anfragen'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Betrag wurde nicht'), findsOneWidget);
      expect(find.text('Auszahlung anfragen'), findsOneWidget);
    });

    testWidgets('a refusal that nothing in the form can put right closes it '
        'and is said on the page', (tester) async {
      answers = [MoneyFailure.readOnly];
      await open(tester, form());
      await tester.enterText(amountField(), '1,50');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Anfragen'));
      await tester.pumpAndSettle();
      expect(find.text('Auszahlung anfragen'), findsNothing);
      expect(find.textContaining('nur lesen'), findsOneWidget);
    });

    testWidgets('closing the form sends nothing', (tester) async {
      await open(tester, form());
      await tester.enterText(amountField(), '1,50');
      await tester.pump();
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(sent, isEmpty);
    });

    testWidgets('a second tap while a request is on its way sends nothing', (
      tester,
    ) async {
      await open(tester, form());
      await tester.enterText(amountField(), '1,50');
      await tester.pump();
      final button = find.byType(FilledButton);
      await tester.tap(button);
      await tester.tap(button, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(sent, hasLength(1));
    });
  });
}
