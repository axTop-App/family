import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/rewards/reward_setup.dart';
import 'package:yuvomi_mobile/core/rewards/rewards_reader.dart';
import 'package:yuvomi_mobile/features/rewards/reward_setup_screen.dart';

import 'account_pages.dart';

/// Who takes part and how points are given, set with the administration.
void main() {
  late AccountPages app;

  setUp(() {
    app = AccountPages();
    app.server
      ..setParticipant(2, true)
      ..addBonus(2, 12)
      ..defaultPoints = 5;
  });

  Future<void> show(WidgetTester tester) async {
    await app.show(tester, const RewardSetupScreen());
    // Runs before the helper closes the database, which the member
    // pictures watch.
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  SwitchListTile toggle(WidgetTester tester, String title) =>
      tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, title));

  Future<void> flip(WidgetTester tester, String title) async {
    await tester.tap(find.widgetWithText(SwitchListTile, title));
    await app.settle(tester);
  }

  Future<void> savePoints(WidgetTester tester, String points) async {
    await tester.enterText(
      find.widgetWithText(TextField, 'Punkte für neue Aufgaben'),
      points,
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
    await app.settle(tester);
  }

  int task(String title, int points, {String status = 'open'}) {
    final id = app.server.addTask(title, status: status);
    app.server.tasks[id]!['points'] = points;
    return id;
  }

  testWidgets('shows who takes part and how points are given', (tester) async {
    await show(tester);

    expect(toggle(tester, 'Ada').value, isFalse);
    expect(toggle(tester, 'Ben').value, isTrue);
    expect(find.text('12 Punkte'), findsOneWidget);
    expect(toggle(tester, 'Freigabe durch Eltern erforderlich').value, isTrue);
    expect(toggle(tester, 'Punkteverfall bei Verspätung').value, isFalse);
    expect(find.widgetWithText(TextField, '5'), findsOneWidget);
  });

  testWidgets('a switch saves at once', (tester) async {
    await show(tester);

    await flip(tester, 'Ada');
    expect(app.server.participants, contains(1));
    expect(toggle(tester, 'Ada').value, isTrue);
    expect(await app.db.readMeta(rewardsDueKey), '1');

    await flip(tester, 'Freigabe durch Eltern erforderlich');
    expect(app.server.requireApproval, isFalse);
    expect(find.text('Belohnungs-Einstellung gespeichert.'), findsOneWidget);

    await flip(tester, 'Punkteverfall bei Verspätung');
    expect(app.server.lateDecay, isTrue);
  });

  testWidgets('a switch that fails springs back and says why', (tester) async {
    await show(tester);
    app.server.dropped.add((method: 'PUT', path: '/preferences'));

    await flip(tester, 'Freigabe durch Eltern erforderlich');

    expect(toggle(tester, 'Freigabe durch Eltern erforderlich').value, isTrue);
    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(app.server.requireApproval, isTrue);
  });

  testWidgets('new default points, and the open tasks on the old one move '
      'after asking', (tester) async {
    final a = task('Müll', 5);
    final b = task('Spülen', 5);
    final done = task('Fenster', 5, status: 'done');
    final own = task('Garten', 7);
    await show(tester);

    await savePoints(tester, '8');

    expect(app.server.defaultPoints, 8);
    expect(find.text('2 Aufgaben von 5 auf 8 Punkte umstellen?'), findsOne);
    await tester.tap(find.text('Aufgaben umstellen'));
    await app.settle(tester);

    expect(app.server.tasks[a]!['points'], 8);
    expect(app.server.tasks[b]!['points'], 8);
    expect(app.server.tasks[done]!['points'], 5);
    expect(app.server.tasks[own]!['points'], 7);
    expect(find.text('2 Aufgaben aktualisiert.'), findsOneWidget);
  });

  testWidgets('without a default before, nothing is offered to move', (
    tester,
  ) async {
    app.server.defaultPoints = 0;
    task('Müll', 0);
    await show(tester);

    await savePoints(tester, '3');

    expect(app.server.defaultPoints, 3);
    expect(find.textContaining('umstellen?'), findsNothing);
    expect(find.text('Standard-Punkte gespeichert.'), findsOneWidget);
  });

  testWidgets('more than 10,000 is not taken', (tester) async {
    await show(tester);

    await savePoints(tester, '10001');

    expect(
      find.text('Bitte eine ganze Zahl zwischen 0 und 10.000 eingeben.'),
      findsOneWidget,
    );
    expect(app.server.defaultPoints, 5);
  });

  testWidgets('without the administration it says where it opens', (
    tester,
  ) async {
    await show(tester);
    await app.unlock.forget();
    expect(app.admin.stage, AdminStage.none);

    await tester.drag(find.text('Teilnehmende'), const Offset(0, 600));
    await app.settle(tester);

    expect(
      find.text(
        'Zum Einrichten melde zuerst die Verwaltung an (Mehr → Verwaltung).',
      ),
      findsOneWidget,
    );
  });

  test('settings as the web app reads them', () {
    final none = RewardSettings.fromPreferences(const {});
    expect(none.requireApproval, isTrue);
    expect(none.lateDecay, isFalse);
    expect(none.defaultPoints, 0);
  });
}
