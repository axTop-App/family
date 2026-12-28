import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/features/admin/holiday_setup_screen.dart';

import 'account_pages.dart';

/// An admin sets up which holidays the household sees.
void main() {
  late AccountPages app;

  setUpAll(initializeDateFormatting);
  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester) =>
      app.show(tester, const HolidaySetupScreen());

  /// Opens the menu labelled [field] and picks [item].
  Future<void> pick(WidgetTester tester, String field, String item) async {
    await tester.ensureVisible(find.text(field));
    await tester.tap(find.text(field));
    await app.settle(tester);
    await tester.tap(find.text(item).last);
    await app.settle(tester);
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Speichern'));
    await app.settle(tester);
  }

  SwitchListTile switchOf(WidgetTester tester, String label) =>
      tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, label));

  testWidgets('shows what the household has set', (tester) async {
    app.server
      ..holidayCountry = 'DE'
      ..holidaySubdivision = 'DE-NW'
      ..holidayShowPublic = true;
    await show(tester);

    expect(find.text('Feiertage und Ferien'), findsOneWidget);
    expect(find.text('Germany'), findsOneWidget);
    // Regions come in the language of the app.
    expect(find.text('Nordrhein-Westfalen'), findsOneWidget);
    expect(switchOf(tester, 'Gesetzliche Feiertage zeigen').value, isTrue);
    expect(switchOf(tester, 'Schulferien zeigen').value, isFalse);
    // One row of colours, with the server's red as a colour of its own.
    expect(find.bySemanticsLabel(RegExp(r'^Farbe \d+$')), findsNWidgets(11));
    expect(find.text('Noch nie abgerufen.'), findsOneWidget);
    expect(find.text('Ferien-Gruppe'), findsNothing);
  });

  testWidgets('choosing and saving sends everything with the '
      'administration and lets the server fetch', (tester) async {
    app.server.clock = () => DateTime.utc(2026, 12, 11, 18, 55, 18);
    await show(tester);
    expect(find.text('Keine Feiertage'), findsOneWidget);
    expect(find.text('Region'), findsNothing);

    await pick(tester, 'Keine Feiertage', 'Germany');
    await pick(tester, 'Ganzes Land', 'Bayern');
    await tester.tap(find.text('Gesetzliche Feiertage zeigen'));
    await app.settle(tester);
    await tester.tap(find.bySemanticsLabel('Farbe 2'));
    await app.settle(tester);
    await save(tester);

    expect(app.server.holidayCountry, 'DE');
    expect(app.server.holidaySubdivision, 'DE-BY');
    expect(app.server.holidayGroup, isNull);
    expect(app.server.holidayShowPublic, isTrue);
    expect(app.server.holidayShowSchool, isFalse);
    expect(app.server.holidayPublicColor, '#3B82F6');
    expect(app.server.holidaySyncs, 1);
    expect(
      find.text('Gespeichert. Die Feiertage sind abgerufen.'),
      findsOneWidget,
    );
    expect(find.textContaining('Zuletzt abgerufen: 11.12.2026'), findsOne);
  });

  testWidgets('a country with school-holiday groups offers them', (
    tester,
  ) async {
    await show(tester);

    await pick(tester, 'Keine Feiertage', 'Belgium');
    expect(find.text('Region'), findsNothing);
    await pick(tester, 'Keine Gruppe', 'French community');
    await save(tester);

    expect(app.server.holidayCountry, 'BE');
    expect(app.server.holidayGroup, 'BE-FR');
  });

  testWidgets('a country without school holidays says so', (tester) async {
    app.server.holidayShowSchool = true;
    await show(tester);

    await pick(tester, 'Keine Feiertage', 'Australia');

    expect(
      find.text('Für dieses Land kennt der Server keine Schulferien.'),
      findsOneWidget,
    );
    expect(switchOf(tester, 'Schulferien zeigen').value, isFalse);
    expect(switchOf(tester, 'Schulferien zeigen').onChanged, isNull);
  });

  testWidgets('no country fetches nothing', (tester) async {
    app.server.holidayCountry = 'DE';
    await show(tester);

    await pick(tester, 'Germany', 'Keine Feiertage');
    await save(tester);

    expect(app.server.holidayCountry, isNull);
    expect(app.server.holidaySyncs, 0);
    expect(find.text('Gespeichert.'), findsOneWidget);
  });

  testWidgets('without a connection it says so and tries again', (
    tester,
  ) async {
    await show(tester);
    // Opened anew without a connection.
    app.server.offline = true;
    await tester.tap(find.byType(BackButton));
    await app.settle(tester);
    await tester.tap(find.text('open'));
    await app.settle(tester);

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    app.server.offline = false;
    await tester.tap(find.text('Erneut versuchen'));
    await app.settle(tester);
    expect(find.text('Keine Feiertage'), findsOneWidget);
  });

  testWidgets('without the administration it says where it opens and '
      'keeps the choice', (tester) async {
    await show(tester);
    await app.unlock.forget();
    expect(app.admin.stage, AdminStage.none);

    await pick(tester, 'Keine Feiertage', 'Germany');
    await save(tester);

    expect(
      find.text(
        'Feiertage und Ferien richtet ein Admin mit angemeldeter '
        'Verwaltung ein (Mehr → Verwaltung).',
      ),
      findsOneWidget,
    );
    expect(find.text('Germany'), findsOneWidget);
    expect(app.server.holidayCountry, isNull);
  });
}
