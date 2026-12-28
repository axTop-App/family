import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/two_factor_household_screen.dart';

import 'account_pages.dart';

/// An admin sees who has a second factor and makes it required for all.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester) =>
      app.show(tester, const TwoFactorHouseholdScreen());

  bool switchOn(WidgetTester tester) => tester
      .widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, 'Für alle verpflichtend'),
      )
      .value;

  Future<void> flip(WidgetTester tester) async {
    await tester.tap(find.text('Für alle verpflichtend'));
    await app.settle(tester);
  }

  testWidgets('lists who has a second factor', (tester) async {
    // The own factor would ask the administration's sign-in for a code.
    app.server.factorAccounts.add(2);
    await show(tester);

    expect(find.text('Zwei-Faktor-Anmeldung'), findsOneWidget);
    final names = app.server.accounts.map((a) => '${a['display_name']}');
    for (final name in names) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('eingerichtet'), findsOneWidget);
    expect(find.text('nicht eingerichtet'), findsNWidgets(names.length - 1));
    expect(switchOn(tester), isFalse);
  });

  testWidgets('the switch requires it at once and lifts it again', (
    tester,
  ) async {
    await show(tester);

    await flip(tester);
    expect(app.server.twoFactorRequired, isTrue);
    expect(switchOn(tester), isTrue);

    await flip(tester);
    expect(app.server.twoFactorRequired, isFalse);
    expect(switchOn(tester), isFalse);
    expect(app.server.requireChanges, 2);
  });

  testWidgets('without a connection the switch stays and the page says so', (
    tester,
  ) async {
    await show(tester);
    app.server.offline = true;

    await flip(tester);

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(switchOn(tester), isFalse);
    expect(app.server.twoFactorRequired, isFalse);
  });

  testWidgets('without a connection the page offers to try again', (
    tester,
  ) async {
    await show(tester);
    app.server.offline = true;
    await tester.tap(find.byTooltip('Zurück'));
    await app.settle(tester);
    await tester.tap(find.text('open'));
    await app.settle(tester);

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    app.server.offline = false;
    await tester.tap(find.text('Erneut versuchen'));
    await app.settle(tester);
    expect(find.text('Für alle verpflichtend'), findsOneWidget);
  });

  testWidgets('without the administration it says where it opens', (
    tester,
  ) async {
    await show(tester);
    await app.unlock.forget();

    await flip(tester);

    expect(
      find.text(
        'Die Zwei-Faktor-Anmeldung des Haushalts verwaltet ein Admin mit '
        'angemeldeter Verwaltung (Mehr → Verwaltung).',
      ),
      findsOneWidget,
    );
    expect(app.server.twoFactorRequired, isFalse);
  });
}
