import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/rewards/rewards_reader.dart';
import 'package:yuvomi_mobile/features/rewards/redeem_sheet.dart';
import 'package:yuvomi_mobile/features/rewards/rewards_catalog.dart';

import '../account/account_pages.dart';

/// "Redeem this?" when an admin chooses for whom, as in the web app.
void main() {
  late AccountPages app;
  late int keys;
  late int cinema;

  /// Who takes part on the server and on the device, with their points.
  Future<void> standings(List<(int, String, int)> people) async {
    for (final (index, (id, name, balance)) in people.indexed) {
      app.server
        ..setParticipant(id, true)
        ..addBonus(id, balance);
      await app.db
          .into(app.db.rewardStandings)
          .insert(
            RewardStandingRow(
              userId: id,
              name: name,
              color: '#0A84FF',
              balance: balance,
              position: index,
            ),
          );
    }
  }

  RewardItemRow item() =>
      RewardItemRow(id: cinema, name: 'Kinoabend', cost: 20, position: 0);

  Future<void> show(WidgetTester tester) async {
    await app.show(
      tester,
      Scaffold(
        body: RedeemSheet(item: item(), newKey: () => 'key-${++keys}'),
      ),
    );
    // Runs before the helper closes the database, which the sheet watches.
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  Future<void> choose(WidgetTester tester, String entry) async {
    await tester.tap(find.byType(DropdownMenu<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(entry).last);
    await tester.pumpAndSettle();
  }

  Finder redeemButton() => find.widgetWithText(FilledButton, 'Einlösen');

  Future<void> confirm(WidgetTester tester) async {
    await tester.pump();
    await tester.tap(redeemButton());
    await app.settle(tester);
  }

  /// The requests the server filed, the newest last.
  List<Map<String, dynamic>> filed() => app.server.redemptions.values.toList();

  setUp(() {
    app = AccountPages(modules: const {'rewards': 'write'});
    keys = 0;
    cinema = app.server.addReward('Kinoabend', 20);
  });

  testWidgets('an admin who takes part is chosen first; for herself it goes '
      'through the device', (tester) async {
    await standings([(1, 'Ada', 30), (2, 'Ben', 45)]);
    await show(tester);

    expect(find.text('Ada · 30 Punkte'), findsOneWidget);
    expect(find.text('Punktestand danach'), findsOneWidget);
    expect(find.text('10 Punkte'), findsOneWidget);
    await confirm(tester);

    expect(filed().single['user_id'], 1);
    expect(app.server.redeemedByAdmin, 0);
    expect(app.left, isTrue);
    expect(
      find.text('Anfrage gestellt. Ein Admin muss noch zustimmen.'),
      findsOneWidget,
    );
  });

  testWidgets('for Ben with the administration; the request waits for '
      'approval', (tester) async {
    await standings([(1, 'Ada', 30), (2, 'Ben', 45)]);
    await show(tester);

    await choose(tester, 'Ben · 45 Punkte');
    expect(find.text('25 Punkte'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, ' am Samstag ');
    await confirm(tester);

    final row = filed().single;
    expect(row['user_id'], 2);
    expect(row['requested_by'], 1);
    expect(row['note'], 'am Samstag');
    expect(row['status'], 'pending');
    expect(app.server.redeemedByAdmin, 1);
    expect(app.left, isTrue);
    expect(
      find.text('Anfrage für Ben gestellt. Sie wartet auf Zustimmung.'),
      findsOneWidget,
    );
    expect(await app.db.readMeta(rewardsDueKey), '1');
  });

  testWidgets('for Ben the system asks first; who gives up files '
      'nothing', (tester) async {
    await standings([(1, 'Ada', 30), (2, 'Ben', 45)]);
    await show(tester);
    app.vault.prompts.clear();
    app.vault.fault = VaultFault.canceled;

    await choose(tester, 'Ben · 45 Punkte');
    await confirm(tester);
    expect(filed(), isEmpty);
    expect(app.left, isFalse);
    expect(
      find.text('Nicht bestätigt, es wurde nichts geändert.'),
      findsOneWidget,
    );

    await confirm(tester);
    expect(filed().single['user_id'], 2);
    expect(
      [for (final prompt in app.vault.prompts) prompt.title],
      ['Buchung bestätigen', 'Buchung bestätigen'],
    );
  });

  testWidgets('for herself nothing is asked: it is her own request', (
    tester,
  ) async {
    await standings([(1, 'Ada', 30), (2, 'Ben', 45)]);
    await show(tester);
    app.vault.prompts.clear();

    await confirm(tester);

    expect(filed().single['user_id'], 1);
    expect(app.vault.prompts, isEmpty);
  });

  testWidgets('where nobody has to agree it says it is redeemed', (
    tester,
  ) async {
    app.server.requireApproval = false;
    await standings([(2, 'Ben', 45)]);
    await show(tester);

    await confirm(tester);

    expect(filed().single['status'], 'fulfilled');
    expect(find.text('„Kinoabend“ für Ben eingelöst.'), findsOneWidget);
  });

  testWidgets('an admin who does not take part: the first is chosen', (
    tester,
  ) async {
    await standings([(2, 'Ben', 45), (3, 'Cleo', 5)]);
    await show(tester);

    expect(find.text('Ben · 45 Punkte'), findsOneWidget);
  });

  testWidgets('the chosen person has too few points: they are named and '
      '"redeem" is locked', (tester) async {
    await standings([(2, 'Ben', 45), (3, 'Cleo', 15)]);
    await show(tester);

    await choose(tester, 'Cleo · 15 Punkte');

    expect(find.text('Es fehlen 5 Punkte'), findsOneWidget);
    expect(find.text('Punktestand danach'), findsNothing);
    expect(tester.widget<FilledButton>(redeemButton()).onPressed, isNull);
  });

  testWidgets('without the administration it says where it opens and '
      'keeps the entries', (tester) async {
    await standings([(2, 'Ben', 45)]);
    await show(tester);
    await app.unlock.forget();
    expect(app.admin.stage, AdminStage.none);

    await tester.enterText(find.byType(TextField).last, 'am Samstag');
    await confirm(tester);

    expect(
      find.text(
        'Zum Einlösen für andere melde zuerst die Verwaltung an '
        '(Mehr → Verwaltung).',
      ),
      findsOneWidget,
    );
    expect(filed(), isEmpty);
    expect(app.left, isFalse);
    expect(find.text('am Samstag'), findsOneWidget);
  });

  testWidgets('without a connection it says so; the same entries go again '
      'under the same key, changed ones under a new one', (tester) async {
    await standings([(2, 'Ben', 45)]);
    await show(tester);
    app.server.dropped.add((method: 'POST', path: '/rewards/redemptions'));

    await confirm(tester);
    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(filed(), isEmpty);
    expect(app.left, isFalse);

    await confirm(tester);
    expect(filed(), hasLength(1));
    expect(keys, 1);
  });

  testWidgets('a changed note goes under a new key', (tester) async {
    await standings([(2, 'Ben', 45)]);
    await show(tester);
    app.server.dropped.add((method: 'POST', path: '/rewards/redemptions'));
    await confirm(tester);

    await tester.enterText(find.byType(TextField).last, 'doch Sonntag');
    await confirm(tester);

    expect(filed().single['note'], 'doch Sonntag');
    expect(keys, 2);
  });

  testWidgets('Ben no longer takes part: nothing redeemed', (tester) async {
    await standings([(2, 'Ben', 45)]);
    await show(tester);
    app.server.setParticipant(2, false);

    await confirm(tester);

    expect(
      find.text('Ben nimmt nicht an den Belohnungen teil; nichts eingelöst.'),
      findsOneWidget,
    );
    expect(app.left, isFalse);
    expect(filed(), isEmpty);
  });

  testWidgets('a member chooses nobody: it is the own points as before', (
    tester,
  ) async {
    await app.db.close();
    app = AccountPages(modules: const {'rewards': 'write'}, role: 'member');
    cinema = app.server.addReward('Kinoabend', 20);
    await standings([(1, 'Ada', 30), (2, 'Ben', 45)]);
    await show(tester);

    expect(find.byType(DropdownMenu<int>), findsNothing);
    await confirm(tester);

    expect(filed().single['user_id'], 1);
    expect(app.server.redeemedByAdmin, 0);
  });

  group('catalog', () {
    Future<void> catalog(WidgetTester tester) async {
      await app.db.into(app.db.rewardItems).insert(item());
      await app.show(
        tester,
        Consumer(
          builder: (context, ref, _) {
            final session = ref.watch(authProvider).value;
            return Scaffold(
              body: session == null
                  ? const SizedBox()
                  : RewardsCatalog(
                      session: session,
                      state: (
                        loaded: true,
                        householdPending: 0,
                        requireApproval: true,
                        unsettled: null,
                      ),
                      onRefresh: () async {},
                    ),
            );
          },
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }

    testWidgets('an admin who does not take part is offered "redeem", '
        'without points named as missing', (tester) async {
      await standings([(2, 'Ben', 45)]);
      await catalog(tester);

      expect(redeemButton(), findsOneWidget);
      expect(find.textContaining('Es fehl'), findsNothing);

      await tester.tap(redeemButton());
      await tester.pumpAndSettle();
      expect(find.text('Ben · 45 Punkte'), findsOneWidget);
    });

    testWidgets('a member who does not take part is not', (tester) async {
      await app.db.close();
      app = AccountPages(modules: const {'rewards': 'write'}, role: 'member');
      cinema = app.server.addReward('Kinoabend', 20);
      await standings([(2, 'Ben', 45)]);
      await catalog(tester);

      expect(find.text('Kinoabend'), findsOneWidget);
      expect(redeemButton(), findsNothing);
    });
  });
}
