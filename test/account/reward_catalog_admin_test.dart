import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/rewards/reward_catalog_admin.dart';
import 'package:yuvomi_mobile/core/rewards/rewards_reader.dart';
import 'package:yuvomi_mobile/features/rewards/reward_catalog_admin_screen.dart';
import 'package:yuvomi_mobile/features/rewards/reward_form_screen.dart';

import 'account_pages.dart';

/// Keeping the household's rewards with the administration.
void main() {
  late AccountPages app;
  late int keys;

  void start() {
    app = AccountPages();
    keys = 0;
  }

  AdminReward held(int id) => AdminReward.fromJson({
    ...app.server.catalog[id]!,
    'remaining': app.server.catalog[id]!['quantity'],
  })!;

  Future<void> showForm(WidgetTester tester, [AdminReward? reward]) => app.show(
    tester,
    RewardFormScreen(reward: reward, newKey: () => 'key-${++keys}'),
  );

  Finder field(String label) => find.widgetWithText(TextField, label);

  Future<void> tap(WidgetTester tester, String label) async {
    // The button follows what was typed with the next frame.
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, label));
    await app.settle(tester);
  }

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(field('Symbol'), '🎬');
    await tester.enterText(field('Name'), 'Kinoabend');
    await tester.enterText(field('Kosten (Punkte)'), '50');
    await tester.enterText(field('Stückzahl'), '2');
    await tester.enterText(field('Beschreibung'), 'Ein Film nach Wahl');
  }

  group('form', () {
    setUp(start);

    testWidgets('adds a reward', (tester) async {
      await showForm(tester);

      await fill(tester);
      await tap(tester, 'Hinzufügen');

      final made = app.server.catalog.values.single;
      expect(made['name'], 'Kinoabend');
      expect(made['cost'], 50);
      expect(made['quantity'], 2);
      expect(made['icon'], '🎬');
      expect(made['description'], 'Ein Film nach Wahl');
      expect(app.left, isTrue);
      expect(find.text('„Kinoabend“ angelegt.'), findsOneWidget);
      expect(await app.db.readMeta(rewardsDueKey), '1');
      expect(app.syncs, 1);
    });

    testWidgets('says what is missing and sends nothing', (tester) async {
      await showForm(tester);

      await tester.enterText(field('Symbol'), '🎬🍦');
      await tester.enterText(field('Stückzahl'), '0');
      await tap(tester, 'Hinzufügen');

      expect(find.text('Nur ein Symbol'), findsOneWidget);
      expect(find.text('Bitte einen Namen eingeben.'), findsOneWidget);
      expect(
        find.text('Bitte Kosten von 1 bis 1.000.000 Punkten eingeben.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Bitte eine Stückzahl von 1 bis 1.000.000'),
        findsOneWidget,
      );
      expect(app.server.catalog, isEmpty);
      expect(app.left, isFalse);
    });

    testWidgets('a lost answer: the same entries go under the same key', (
      tester,
    ) async {
      app.server.dropped.add((method: 'POST', path: '/rewards/catalog'));
      await showForm(tester);

      await fill(tester);
      await tap(tester, 'Hinzufügen');
      expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
      expect(app.left, isFalse);

      await tap(tester, 'Hinzufügen');
      expect(app.server.catalog, hasLength(1));
      expect(keys, 1);
    });

    testWidgets('hides a reward and lifts its limit', (tester) async {
      final id = app.server.addReward('Eis essen', 10, quantity: 2);
      await showForm(tester, held(id));

      expect(find.text('Prämie bearbeiten'), findsOneWidget);
      await tester.enterText(field('Stückzahl'), '');
      await tester.tap(find.text('Im Katalog sichtbar'));
      await tap(tester, 'Speichern');

      expect(app.server.catalog[id]!['is_active'], 0);
      expect(app.server.catalog[id]!['quantity'], isNull);
      expect(find.text('„Eis essen“ gespeichert.'), findsOneWidget);
    });

    testWidgets('gone meanwhile: says so and closes', (tester) async {
      final id = app.server.addReward('Eis essen', 10);
      await showForm(tester, held(id));
      app.server.catalog.remove(id);

      await tester.enterText(field('Kosten (Punkte)'), '12');
      await tap(tester, 'Speichern');

      expect(find.text('Die Prämie gibt es nicht mehr.'), findsOneWidget);
      expect(app.left, isTrue);
    });

    testWidgets('deletes after asking', (tester) async {
      final id = app.server.addReward('Eis essen', 10);
      await showForm(tester, held(id));

      await tester.tap(find.byTooltip('Löschen'));
      await app.settle(tester);
      expect(find.text('„Eis essen“ wirklich löschen?'), findsOneWidget);
      await tester.tap(find.text('Löschen').last);
      await app.settle(tester);

      expect(app.server.catalog, isEmpty);
      expect(find.text('„Eis essen“ gelöscht.'), findsOneWidget);
    });

    testWidgets('leaving with changes asks first', (tester) async {
      final id = app.server.addReward('Eis essen', 10);
      await showForm(tester, held(id));

      await tester.enterText(field('Name'), 'Eis');
      await tester.pump();
      await tester.tap(find.byType(BackButton));
      await app.settle(tester);

      expect(find.text('Eingaben verwerfen?'), findsOneWidget);
    });

    testWidgets('without the administration it says where it opens', (
      tester,
    ) async {
      await showForm(tester);
      await app.unlock.forget();
      expect(app.admin.stage, AdminStage.none);

      await fill(tester);
      await tap(tester, 'Hinzufügen');

      expect(
        find.text(
          'Zum Verwalten melde zuerst die Verwaltung an (Mehr → Verwaltung).',
        ),
        findsOneWidget,
      );
      expect(app.server.catalog, isEmpty);
    });
  });

  group('page', () {
    setUp(start);

    testWidgets('lists every reward, the hidden ones too', (tester) async {
      app.server.setParticipant(2, true);
      app.server.addBonus(2, 100);
      final cinema = app.server.addReward('Kinoabend', 50, quantity: 2);
      app.server.addReward('Eis essen', 10, active: false);
      final request = app.server.addRedemption(2, cinema);
      app.server.decideRedemption(request, fulfill: true);

      await app.show(tester, const RewardCatalogAdminScreen());

      expect(find.text('50 Punkte · 2 Stück, noch 1'), findsOneWidget);
      expect(
        find.text('10 Punkte · unbegrenzt · Ausgeblendet'),
        findsOneWidget,
      );
      expect(find.text('Prämie hinzufügen'), findsOneWidget);
    });

    testWidgets('without the administration it says where it opens', (
      tester,
    ) async {
      app.server.addReward('Kinoabend', 50);
      await app.show(tester, const RewardCatalogAdminScreen());
      await app.unlock.forget();

      // A quarter of the page down reads again.
      await tester.drag(find.text('Kinoabend'), const Offset(0, 600));
      await app.settle(tester);

      expect(
        find.text(
          'Zum Verwalten melde zuerst die Verwaltung an (Mehr → Verwaltung).',
        ),
        findsOneWidget,
      );
      expect(find.text('Prämie hinzufügen'), findsNothing);
    });
  });

  group('words', () {
    test('a hidden reward without a limit', () {
      final reward = AdminReward.fromJson({
        'id': 3,
        'name': 'Eis',
        'cost': 10,
        'icon': '',
        'description': '  ',
        'is_active': 0,
        'quantity': null,
        'remaining': null,
      })!;
      expect(reward.active, isFalse);
      expect(reward.icon, isNull);
      expect(reward.description, isNull);
      expect(reward.quantity, isNull);
    });

    test('a draft empties what is blank', () {
      const draft = RewardDraft(
        name: ' Eis ',
        cost: 10,
        icon: ' ',
        description: '',
        active: false,
      );
      expect(draft.toJson(withActive: true), {
        'name': 'Eis',
        'cost': 10,
        'quantity': null,
        'icon': null,
        'description': null,
        'is_active': false,
      });
      expect(draft.toJson(withActive: false), isNot(contains('is_active')));
    });
  });
}
