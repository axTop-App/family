import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/rewards/reward_decisions.dart';
import 'package:yuvomi_mobile/core/rewards/rewards_reader.dart';
import 'package:yuvomi_mobile/features/rewards/reward_requests_screen.dart';

import 'account_pages.dart';

/// Deciding the household's requests for rewards and pocket money with the
/// administration, and taking a decision back.
void main() {
  late AccountPages app;
  late int ice;
  late int cinema;

  setUpAll(initializeDateFormatting);

  setUp(() {
    app = AccountPages();
    final server = app.server
      ..setParticipant(1, true)
      ..setParticipant(2, true);
    ice = server.addReward('Eis essen', 10, quantity: 1);
    cinema = server.addReward('Kinoabend', 50);
    server.addBonus(2, 80);
  });

  Future<void> show(WidgetTester tester) async {
    await app.show(tester, const RewardRequestsScreen());
    // Runs before the helper closes the database: the pictures of the
    // members are watched there and let go of on the next turn.
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  Finder card(String reward) =>
      find.ancestor(of: find.text(reward), matching: find.byType(Card));

  Future<void> tapIn(WidgetTester tester, String reward, String button) async {
    await tester.tap(
      find.descendant(of: card(reward), matching: find.text(button)),
    );
    await app.settle(tester);
  }

  testWidgets('shows everybody\'s open requests with what they leave', (
    tester,
  ) async {
    app.server.addRedemption(2, cinema, note: 'Neuer Film');
    app.server.addRedemption(1, ice);
    final decided = app.server.addRedemption(2, ice);
    app.server.decideRedemption(decided, fulfill: false);
    await show(tester);

    expect(find.text('Anfragen entscheiden'), findsOneWidget);
    expect(find.byType(Card), findsNWidgets(2));
    expect(find.textContaining('Ben · 50 Punkte'), findsOneWidget);
    expect(find.text('„Neuer Film“'), findsOneWidget);
    expect(find.text('Danach 30 Punkte'), findsOneWidget);
    expect(app.server.requests, contains('GET /rewards/redemptions'));
  });

  testWidgets('fulfils one and rejects another without asking', (tester) async {
    final film = app.server.addRedemption(2, cinema);
    final cone = app.server.addRedemption(2, ice);
    await show(tester);

    await tapIn(tester, 'Kinoabend', 'Erfüllen');
    expect(app.server.redemptions[film]!['status'], 'fulfilled');
    expect(find.text('„Kinoabend“ für Ben erfüllt.'), findsOneWidget);
    expect(card('Kinoabend'), findsNothing);
    expect(app.syncs, 1);
    expect(await app.db.readMeta(rewardsDueKey), '1');

    await tapIn(tester, 'Eis essen', 'Ablehnen');
    expect(app.server.redemptions[cone]!['status'], 'rejected');
    expect(find.text('„Eis essen“ für Ben abgelehnt.'), findsOneWidget);
    expect(find.text('Im Haushalt ist gerade keine Anfrage offen.'), findsOne);
  });

  testWidgets('sold out: the server rejects, and the page says so', (
    tester,
  ) async {
    final bens = app.server.addRedemption(2, ice);
    final adas = app.server.addRedemption(1, ice);
    await show(tester);
    // Another admin gives the last unit to Ben meanwhile.
    app.server.decideRedemption(bens, fulfill: true);

    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.textContaining('Ada · 10 Punkte'),
          matching: find.byType(Card),
        ),
        matching: find.text('Erfüllen'),
      ),
    );
    await app.settle(tester);

    expect(app.server.redemptions[adas]!['status'], 'rejected');
    expect(
      find.text(
        '„Eis essen“ ist vergriffen: Der Server hat die Anfrage abgelehnt, '
        'die Punkte sind zurück.',
      ),
      findsOneWidget,
    );
    // Read again: nothing is open any more.
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('decided meanwhile: says so and reads again', (tester) async {
    final film = app.server.addRedemption(2, cinema);
    await show(tester);
    app.server.decideRedemption(film, fulfill: false);

    await tapIn(tester, 'Kinoabend', 'Erfüllen');

    expect(find.text('Die Anfrage war schon entschieden.'), findsOneWidget);
    expect(card('Kinoabend'), findsNothing);
    expect(app.server.redemptions[film]!['status'], 'rejected');
  });

  testWidgets('gone meanwhile: says so and reads again', (tester) async {
    final film = app.server.addRedemption(2, cinema);
    await show(tester);
    app.server.redemptions.remove(film);

    await tapIn(tester, 'Kinoabend', 'Ablehnen');

    expect(find.text('Die Anfrage gibt es nicht mehr.'), findsOneWidget);
    expect(card('Kinoabend'), findsNothing);
  });

  testWidgets('with the administration open the system asks before each '
      'decision; who gives up decides nothing', (tester) async {
    final film = app.server.addRedemption(2, cinema);
    await show(tester);
    app.vault.prompts.clear();
    app.vault.fault = VaultFault.canceled;

    await tapIn(tester, 'Kinoabend', 'Erfüllen');
    expect(app.server.redemptions[film]!['status'], 'pending');
    expect(
      find.text('Nicht bestätigt, es wurde nichts geändert.'),
      findsOneWidget,
    );
    expect(card('Kinoabend'), findsOneWidget);

    await tapIn(tester, 'Kinoabend', 'Ablehnen');
    expect(app.server.redemptions[film]!['status'], 'rejected');
    expect(
      [for (final prompt in app.vault.prompts) prompt.title],
      ['Buchung bestätigen', 'Buchung bestätigen'],
    );
  });

  testWidgets('locked meanwhile, deciding asks the system first', (
    tester,
  ) async {
    final film = app.server.addRedemption(2, cinema);
    await show(tester);
    await app.unlock.lock();
    expect(app.admin.stage, AdminStage.locked);

    await tapIn(tester, 'Kinoabend', 'Erfüllen');

    expect(app.vault.prompts.single.title, 'Verwaltung entsperren');
    expect(app.server.redemptions[film]!['status'], 'fulfilled');
  });

  testWidgets('opened while locked: the system asks, then the requests '
      'show', (tester) async {
    app.server.addRedemption(2, cinema);
    await show(tester);
    await tester.tap(find.byType(BackButton));
    await app.settle(tester);
    await app.unlock.lock();
    expect(app.admin.stage, AdminStage.locked);

    await tester.tap(find.text('open'));
    await app.settle(tester);

    expect(app.vault.prompts.single.title, 'Verwaltung entsperren');
    expect(card('Kinoabend'), findsOneWidget);
  });

  testWidgets('without a connection it says so', (tester) async {
    app.server.addRedemption(2, cinema);
    app.server.dropped.add((method: 'GET', path: '/rewards/redemptions'));
    await show(tester);

    expect(card('Kinoabend'), findsNothing);
    expect(find.text('Erneut versuchen'), findsOneWidget);

    await tester.tap(find.text('Erneut versuchen'));
    await app.settle(tester);
    expect(card('Kinoabend'), findsOneWidget);
  });

  testWidgets('without the administration it says where it opens', (
    tester,
  ) async {
    app.server.addRedemption(2, cinema);
    await show(tester);
    await app.unlock.forget();
    expect(app.admin.stage, AdminStage.none);

    // A quarter of the page down reads again.
    await tester.drag(find.byType(Card).first, const Offset(0, 600));
    await app.settle(tester);

    expect(
      find.text(
        'Zum Entscheiden melde zuerst die Verwaltung an (Mehr → Verwaltung).',
      ),
      findsOneWidget,
    );
  });

  group('pocket money', () {
    setUp(() {
      app.server
        ..openMoneyAccount(2)
        ..bookMoney(2, 1000);
    });

    Finder moneyCard(String kind) => find.ancestor(
      of: find.textContaining(kind),
      matching: find.byType(Card),
    );

    Future<void> tapMoney(
      WidgetTester tester,
      String kind,
      String button,
    ) async {
      await tester.tap(
        find.descendant(of: moneyCard(kind), matching: find.text(button)),
      );
      await app.settle(tester);
    }

    testWidgets('shows a request for money with amount, note and balance', (
      tester,
    ) async {
      app.server.addMoneyRequest(2, 'withdrawal', 350, note: 'Kino');
      app.server.addMoneyRequest(2, 'deposit', 200);
      await show(tester);

      expect(moneyCard('Auszahlung · 3,50'), findsOneWidget);
      expect(moneyCard('Einzahlung · 2,00'), findsOneWidget);
      expect(find.text('„Kino“'), findsOneWidget);
      expect(find.textContaining('Taschengeld jetzt: 10,00'), findsNWidgets(2));
      expect(find.text('Annehmen'), findsNWidgets(2));
    });

    testWidgets('accepting a withdrawal books it', (tester) async {
      final out = app.server.addMoneyRequest(2, 'withdrawal', 350);
      await show(tester);

      await tapMoney(tester, 'Auszahlung', 'Annehmen');

      expect(app.server.redemptions[out]!['status'], 'fulfilled');
      expect(app.server.moneyBalanceOf(2), 650);
      expect(find.textContaining('Auszahlung von 3,50'), findsOneWidget);
      expect(moneyCard('Auszahlung'), findsNothing);
    });

    testWidgets('a withdrawal the balance no longer covers stays open', (
      tester,
    ) async {
      final out = app.server.addMoneyRequest(2, 'withdrawal', 350);
      await show(tester);
      app.server.bookMoney(2, -800);

      await tapMoney(tester, 'Auszahlung', 'Annehmen');

      expect(app.server.redemptions[out]!['status'], 'pending');
      expect(
        find.text(
          'Das Guthaben reicht für diese Auszahlung nicht mehr. '
          'Die Anfrage bleibt offen.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Taschengeld jetzt: 2,00'), findsOneWidget);
    });

    testWidgets('a deactivated account: the request is withdrawn', (
      tester,
    ) async {
      final out = app.server.addMoneyRequest(2, 'deposit', 200);
      app.server.deactivatedMoney.add(2);
      await show(tester);

      await tapMoney(tester, 'Einzahlung', 'Annehmen');

      expect(app.server.redemptions[out]!['status'], 'cancelled');
      expect(
        find.text(
          'Dieses Konto ist deaktiviert und wird nur noch ausgezahlt. '
          'Die Anfrage wurde zurückgezogen.',
        ),
        findsOneWidget,
      );
      expect(moneyCard('Einzahlung'), findsNothing);
    });

    testWidgets('undo takes an accepted withdrawal back', (tester) async {
      final out = app.server.addMoneyRequest(2, 'withdrawal', 350);
      await show(tester);

      await tapMoney(tester, 'Auszahlung', 'Annehmen');
      await tester.tap(find.text('Rückgängig'));
      await app.settle(tester);

      expect(app.server.redemptions[out]!['status'], 'pending');
      expect(app.server.moneyBalanceOf(2), 1000);
      expect(
        find.text(
          'Die Entscheidung ist zurückgenommen, die Anfrage wieder '
          'offen.',
        ),
        findsOneWidget,
      );
      expect(moneyCard('Auszahlung'), findsOneWidget);
    });

    testWidgets('undo refused when the deposit is spent', (tester) async {
      final into = app.server.addMoneyRequest(2, 'deposit', 200);
      await show(tester);

      await tapMoney(tester, 'Einzahlung', 'Annehmen');
      app.server.bookMoney(2, -1100);
      await tester.tap(find.text('Rückgängig'));
      await app.settle(tester);

      expect(app.server.redemptions[into]!['status'], 'fulfilled');
      expect(
        find.text('Das Guthaben lässt das Zurücknehmen nicht mehr zu.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('undo takes a rejection back and holds the points again', (
    tester,
  ) async {
    final film = app.server.addRedemption(2, cinema);
    await show(tester);
    expect(app.server.balanceOf(2), 30);

    await tapIn(tester, 'Kinoabend', 'Ablehnen');
    expect(app.server.balanceOf(2), 80);
    await tester.tap(find.text('Rückgängig'));
    await app.settle(tester);

    expect(app.server.redemptions[film]!['status'], 'pending');
    expect(app.server.balanceOf(2), 30);
    expect(card('Kinoabend'), findsOneWidget);
  });

  testWidgets('after ten minutes the server keeps the decision', (
    tester,
  ) async {
    final film = app.server.addRedemption(2, cinema);
    await show(tester);

    await tapIn(tester, 'Kinoabend', 'Erfüllen');
    final later = DateTime.now().add(const Duration(minutes: 11));
    app.server.clock = () => later;
    await tester.tap(find.text('Rückgängig'));
    await app.settle(tester);

    expect(app.server.redemptions[film]!['status'], 'fulfilled');
    expect(
      find.text(
        'Zurücknehmen geht nur in den ersten 10 Minuten nach der Entscheidung.',
      ),
      findsOneWidget,
    );
  });

  group('reading', () {
    // No page is shown here, so nothing else closes the database.
    tearDown(() => app.db.close());

    test('reads a request for money', () {
      final request = HouseholdRequest.fromJson({
        'id': 5,
        'user_id': 2,
        'user_name': 'Ben',
        'reward_name': 'withdrawal',
        'kind': 'withdrawal',
        'currency': 'CHF',
        'minor_unit': 2,
        'cost': 350,
        'user_balance': 1000,
        'status': 'pending',
      });
      expect(request.money, isTrue);
      expect(request.withdrawal, isTrue);
      expect(request.currency, 'CHF');
      expect(request.balance, 1000);
    });

    test('reads only what is open', () {
      final request = HouseholdRequest.fromJson({
        'id': 4,
        'user_id': 2,
        'user_name': 'Ben',
        'user_color': '#0A84FF',
        'reward_name': 'Kinoabend',
        'cost': 50,
        'note': '  ',
        'user_balance': 30,
        'created_at': '2026-12-11T12:00:00Z',
        'status': 'pending',
      });
      expect(request.note, isNull);
      expect(request.balance, 30);
      expect(request.person, 'Ben');
    });
  });
}
