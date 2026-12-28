import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/money/money_admin.dart';
import 'package:yuvomi_mobile/core/rewards/rewards_reader.dart';
import 'package:yuvomi_mobile/features/money/money_account_screen.dart';
import 'package:yuvomi_mobile/features/money/money_admin_screen.dart';

import 'account_pages.dart';

/// Every account of pocket money, managed with the administration.
void main() {
  setUpAll(initializeDateFormatting);

  group('page', () {
    late AccountPages app;

    setUp(() {
      app = AccountPages();
      app.server
        ..openMoneyAccount(
          2,
          plan: {
            'amount_minor': 250,
            'frequency': 'weekly',
            'next_run_date': '2026-12-14',
          },
        )
        ..bookMoney(2, 1000);
    });

    Future<void> show(WidgetTester tester) async {
      await app.show(tester, const MoneyAdminScreen());
      // Runs before the helper closes the database, which the member
      // pictures watch.
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }

    /// Opens the menu of [name]'s row and picks [item].
    Future<void> pick(WidgetTester tester, String name, String item) async {
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, name),
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
      await app.settle(tester);
      await tester.tap(find.text(item).last);
      await app.settle(tester);
    }

    Future<void> enter(WidgetTester tester, String label, String text) async {
      await tester.enterText(find.widgetWithText(TextField, label), text);
      await tester.pump();
    }

    Future<void> press(WidgetTester tester, String button) async {
      await tester.tap(find.widgetWithText(FilledButton, button));
      await app.settle(tester);
    }

    testWidgets('lists every account with balance and plan', (tester) async {
      await show(tester);

      expect(find.text('Ben'), findsOneWidget);
      expect(find.textContaining('10,00'), findsOneWidget);
      expect(find.textContaining('2,50'), findsOneWidget);
      expect(find.textContaining('jede Woche'), findsOneWidget);
      // Ada has none yet.
      expect(find.text('Konto eröffnen'), findsOneWidget);
    });

    testWidgets('credits with a reason', (tester) async {
      await show(tester);
      await pick(tester, 'Ben', 'Buchen');

      await enter(tester, 'Betrag', '5,5');
      expect(find.textContaining('Danach 15,50'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Grund (optional)'),
        'Zeugnis',
      );
      await tester.pump();
      await press(tester, 'Gutschreiben');

      expect(app.server.moneyBalanceOf(2), 1550);
      expect(app.server.moneyLedger.last['reason'], 'Zeugnis');
      expect(find.textContaining('für Ben gutgeschrieben'), findsOneWidget);
      // Read again.
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Ben'),
          matching: find.textContaining('15,50'),
        ),
        findsOneWidget,
      );
      expect(await app.db.readMeta(rewardsDueKey), '1');
    });

    testWidgets('the system asks before each booking; who gives up books '
        'nothing', (tester) async {
      await show(tester);
      await pick(tester, 'Ben', 'Buchen');
      app.vault.prompts.clear();
      app.vault.fault = VaultFault.canceled;

      await enter(tester, 'Betrag', '5,5');
      await press(tester, 'Gutschreiben');
      expect(app.server.moneyBalanceOf(2), 1000);
      expect(
        find.text('Nicht bestätigt, es wurde nichts geändert.'),
        findsOneWidget,
      );

      await press(tester, 'Gutschreiben');
      expect(app.server.moneyBalanceOf(2), 1550);
      expect(
        [for (final prompt in app.vault.prompts) prompt.title],
        ['Buchung bestätigen', 'Buchung bestätigen'],
      );
    });

    testWidgets('a deduction above the balance is not sent', (tester) async {
      await show(tester);
      await pick(tester, 'Ben', 'Buchen');

      await tester.tap(find.text('Abziehen'));
      await tester.pump();
      await enter(tester, 'Betrag', '12');

      expect(find.text('So viel ist nicht auf dem Konto.'), findsOne);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Abziehen'))
            .onPressed,
        isNull,
      );

      await enter(tester, 'Betrag', '4');
      await press(tester, 'Abziehen');
      expect(app.server.moneyBalanceOf(2), 600);
    });

    testWidgets('booking again after a lost answer books once', (tester) async {
      await show(tester);
      await pick(tester, 'Ben', 'Buchen');
      await enter(tester, 'Betrag', '1');
      app.server.dropped.add((method: 'POST', path: '/rewards/money/entries'));

      await press(tester, 'Gutschreiben');
      expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
      await press(tester, 'Gutschreiben');

      expect(app.server.moneyBalanceOf(2), 1100);
    });

    testWidgets('opens an account and closes it again', (tester) async {
      await show(tester);

      await tester.tap(find.text('Konto eröffnen'));
      await app.settle(tester);
      await tester.tap(find.text('Ada'));
      await app.settle(tester);
      expect(app.server.moneyAccounts, contains(1));
      expect(find.text('Konto für Ada eröffnet.'), findsOneWidget);

      final menu = find.descendant(
        of: find.widgetWithText(ListTile, 'Ada'),
        matching: find.byType(PopupMenuButton<String>),
      );
      await tester.tap(menu);
      await app.settle(tester);
      await tester.tap(find.text('Konto schließen'));
      await app.settle(tester);
      expect(find.text('Konto von Ada schließen?'), findsOneWidget);
      await tester.tap(find.text('Konto schließen').last);
      await app.settle(tester);

      expect(app.server.moneyAccounts, isNot(contains(1)));
      expect(find.text('Konto von Ada geschlossen.'), findsOneWidget);
    });

    testWidgets('an account with money offers no closing', (tester) async {
      await show(tester);
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Ben'),
          matching: find.byType(PopupMenuButton<String>),
        ),
      );
      await app.settle(tester);

      expect(find.text('Buchen'), findsOneWidget);
      expect(find.text('Gutschrift nach Plan'), findsOneWidget);
      expect(find.text('Konto schließen'), findsNothing);
    });

    testWidgets('a former member is only paid out', (tester) async {
      app.server.deactivatedMoney.add(2);
      await show(tester);
      expect(find.text('Ben · Ehemalig'), findsOneWidget);

      await pick(tester, 'Ben · Ehemalig', 'Abziehen');

      expect(find.byType(SegmentedButton<bool>), findsNothing);
      expect(
        find.text('Ehemalige Mitglieder werden nur noch ausgezahlt.'),
        findsOneWidget,
      );
      await enter(tester, 'Betrag', '10');
      await press(tester, 'Abziehen');
      expect(app.server.moneyBalanceOf(2), 0);
    });

    testWidgets('without the administration it says where it opens', (
      tester,
    ) async {
      await show(tester);
      await app.unlock.forget();
      expect(app.admin.stage, AdminStage.none);

      await tester.drag(find.text('Ben'), const Offset(0, 600));
      await app.settle(tester);

      expect(
        find.text(
          'Zum Verwalten des Taschengelds melde zuerst die Verwaltung an '
          '(Mehr → Verwaltung).',
        ),
        findsOneWidget,
      );
    });
  });

  group('account page', () {
    late AccountPages app;

    // A Monday: a weekly plan on Mondays credits at once.
    final monday = DateTime(2026, 12, 14, 10);

    HouseholdAccount ben() => HouseholdAccount.fromJson({
      'id': 2,
      'display_name': 'Ben',
      'avatar_color': '#0A84FF',
      'balance_minor': 1000,
      'currency': 'EUR',
      'minor_unit': 2,
      'former': false,
      'closable': false,
      'plan': app.server.moneyAccounts[2]!['plan'],
    })!;

    setUp(() {
      app = AccountPages();
      app.server
        ..openMoneyAccount(2)
        ..bookMoney(2, 1000, reason: 'Oma');
      app.server.clock = () => monday;
    });

    Future<void> show(WidgetTester tester) async {
      await app.show(tester, MoneyAccountScreen(account: ben()));
    }

    testWidgets('shows balance, plan and the bookings with who booked', (
      tester,
    ) async {
      await show(tester);

      // The balance, and the one booking that made it.
      expect(find.textContaining('10,00'), findsNWidgets(2));
      expect(find.text('Guthaben'), findsOneWidget);
      expect(find.text('Kein Plan'), findsOneWidget);
      expect(find.text('Oma'), findsOneWidget);
      expect(find.textContaining('Ada'), findsOneWidget);
      expect(find.text('Gutschrift nach Plan'), findsOneWidget);
    });

    testWidgets('a plan on today credits at once and names the next day', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.text('Gutschrift nach Plan'));
      await app.settle(tester);

      expect(find.text('Montag'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '2,5');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
      await app.settle(tester);

      final plan = app.server.moneyAccounts[2]!['plan'] as Map;
      expect(plan['amount_minor'], 250);
      expect(plan['frequency'], 'weekly');
      expect(plan['anchor_day'], 1);
      expect(app.server.plansCreditedToday, 1);
      expect(find.text('Plan für Ben gespeichert.'), findsOneWidget);
      // Read again: the credit of today and the next day.
      expect(find.textContaining('12,50'), findsOneWidget);
      expect(find.textContaining('jede Woche'), findsOneWidget);
      // Named whole: the booking carries the time of the real clock, and on
      // the real 21 December that is the same day.
      expect(
        find.textContaining('nächste Gutschrift am Mo., 21. Dez.'),
        findsOneWidget,
      );
    });

    testWidgets('the system asks before a plan is saved; who gives up '
        'changes nothing', (tester) async {
      await show(tester);
      await tester.tap(find.text('Gutschrift nach Plan'));
      await app.settle(tester);
      app.vault.prompts.clear();
      app.vault.fault = VaultFault.canceled;

      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '2,5');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
      await app.settle(tester);
      expect(app.server.moneyAccounts[2]!['plan'], isNull);
      expect(app.server.plansCreditedToday, 0);
      expect(
        find.text('Nicht bestätigt, es wurde nichts geändert.'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
      await app.settle(tester);
      expect(
        (app.server.moneyAccounts[2]!['plan'] as Map)['amount_minor'],
        250,
      );
      expect(
        [for (final prompt in app.vault.prompts) prompt.title],
        ['Buchung bestätigen', 'Buchung bestätigen'],
      );
    });

    testWidgets('monthly on a day, paused', (tester) async {
      await show(tester);
      await tester.tap(find.text('Gutschrift nach Plan'));
      await app.settle(tester);

      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '20');
      await tester.tap(find.text('Monatlich'));
      await app.settle(tester);
      await tester.tap(find.byType(DropdownMenu<int>));
      await app.settle(tester);
      await tester.tap(find.text('15.').last);
      await app.settle(tester);
      await tester.tap(find.text('Plan pausieren'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
      await app.settle(tester);

      final plan = app.server.moneyAccounts[2]!['plan'] as Map;
      expect(plan['frequency'], 'monthly');
      expect(plan['anchor_day'], 15);
      expect(plan['paused'], isTrue);
      expect(find.textContaining('pausiert'), findsOneWidget);
    });

    testWidgets('a plan is filled in and can be ended after asking', (
      tester,
    ) async {
      app.server.moneyAccounts[2]!['plan'] = {
        'amount_minor': 300,
        'currency': 'EUR',
        'minor_unit': 2,
        'frequency': 'weekly',
        'anchor_day': 5,
        'next_run_date': '2026-12-18',
        'paused': false,
      };
      await show(tester);
      await tester.tap(find.text('Gutschrift nach Plan'));
      await app.settle(tester);

      expect(find.widgetWithText(TextField, '3'), findsOneWidget);
      expect(find.text('Freitag'), findsOneWidget);
      await tester.tap(find.text('Plan beenden'));
      await app.settle(tester);
      expect(find.text('Plan für Ben beenden?'), findsOneWidget);
      await tester.tap(find.text('Plan beenden').last);
      await app.settle(tester);

      expect(app.server.moneyAccounts[2]!['plan'], isNull);
      expect(find.text('Plan für Ben beendet.'), findsOneWidget);
      expect(find.text('Kein Plan'), findsOneWidget);
      expect(app.server.moneyBalanceOf(2), 1000);
    });
  });

  test('reads an account of the household', () {
    final account = HouseholdAccount.fromJson({
      'id': 3,
      'display_name': 'Cleo',
      'avatar_color': '#34C759',
      'balance_minor': 0,
      'currency': 'CHF',
      'minor_unit': 2,
      'former': true,
      'closable': true,
      'plan': null,
    })!;
    expect(account.userId, 3);
    expect(account.account.currency, 'CHF');
    expect(account.former, isTrue);
    expect(account.closable, isTrue);
    expect(account.account.plan, isNull);
  });
}
