import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/features/admin/household_areas_screen.dart';

import 'account_pages.dart';

/// An admin switches areas of the household off and on.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Set<String> held() => app.container.read(authProvider).value!.disabledModules;

  SwitchListTile switchOf(WidgetTester tester, String label) =>
      tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, label));

  Future<void> flip(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await app.settle(tester);
  }

  testWidgets('every area of the web app by the sections of its '
      'navigation, as the household has them', (tester) async {
    app.server.disabledModules = ['budget'];
    await app.show(tester, const HouseholdAreasScreen());
    await app.container.read(authProvider.notifier).updateDisabledModules({
      'budget',
    });
    await app.settle(tester);

    expect(find.text('Bereiche des Haushalts'), findsOneWidget);
    expect(find.textContaining('verschwindet für alle'), findsOneWidget);
    for (final section in ['Planen', 'Haushalt', 'Menschen', 'Finanzen']) {
      expect(find.text(section), findsOneWidget);
    }
    expect(find.byType(SwitchListTile), findsNWidgets(17));
    expect(switchOf(tester, 'Budget').value, isFalse);
    expect(switchOf(tester, 'Kalender').value, isTrue);
    expect(switchOf(tester, 'Rezepte').value, isTrue);
  });

  testWidgets('a switch goes to the server with the administration and the '
      'device follows at once', (tester) async {
    await app.show(tester, const HouseholdAreasScreen());

    await flip(tester, 'Schichtplan');
    expect(app.server.disabledModules, ['schedule']);
    expect(held(), {'schedule'});
    expect(switchOf(tester, 'Schichtplan').value, isFalse);
    expect(app.server.requests, contains('PUT /preferences'));

    await flip(tester, 'Schichtplan');
    expect(app.server.disabledModules, isEmpty);
    expect(held(), isEmpty);
    expect(switchOf(tester, 'Schichtplan').value, isTrue);
  });

  testWidgets('names the server keeps besides stay', (tester) async {
    app.server.disabledModules = ['third-party-fotos'];
    await app.show(tester, const HouseholdAreasScreen());
    await app.container.read(authProvider.notifier).updateDisabledModules({
      'third-party-fotos',
    });
    await app.settle(tester);

    await flip(tester, 'Budget');
    expect(app.server.disabledModules.toSet(), {'third-party-fotos', 'budget'});
  });

  testWidgets('without a connection the switch stays as it was', (
    tester,
  ) async {
    await app.show(tester, const HouseholdAreasScreen());
    app.server.offline = true;

    await flip(tester, 'Budget');
    expect(find.byType(SnackBar), findsOneWidget);
    expect(switchOf(tester, 'Budget').value, isTrue);
    expect(held(), isEmpty);
    expect(app.server.disabledModules, isEmpty);
  });

  testWidgets('without the administration it says where it opens', (
    tester,
  ) async {
    await app.show(tester, const HouseholdAreasScreen());
    await app.unlock.forget();
    expect(app.admin.stage, AdminStage.none);

    await flip(tester, 'Budget');
    expect(
      find.text(
        'Die Bereiche des Haushalts schaltet ein Admin mit angemeldeter '
        'Verwaltung (Mehr → Verwaltung).',
      ),
      findsOneWidget,
    );
    expect(switchOf(tester, 'Budget').value, isTrue);
    expect(app.server.disabledModules, isEmpty);
  });
}
