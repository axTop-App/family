import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart'
    show householdCurrencyKey, householdTimezoneKey;
import 'package:yuvomi_mobile/features/admin/household_region_screen.dart';

import 'account_pages.dart';

/// An admin sets language, currency and time zone of the household.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester) =>
      app.show(tester, const HouseholdRegionScreen());

  /// Opens the menu that shows [shown] and picks [item], which stands
  /// further down in it, or further [up].
  Future<void> pick(
    WidgetTester tester,
    String shown,
    String item, {
    bool up = false,
  }) async {
    await tester.tap(find.text(shown));
    await app.settle(tester);
    await tester.scrollUntilVisible(
      find.text(item),
      up ? -200 : 200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text(item).last);
    await app.settle(tester);
    await tester.tap(find.text(item).last);
    await app.settle(tester);
  }

  Future<String?> meta(WidgetTester tester, String key) =>
      tester.runAsync<String?>(() => app.db.readMeta(key));

  testWidgets('shows what the household has set', (tester) async {
    await show(tester);

    expect(find.text('Region und Sprache'), findsOneWidget);
    expect(find.text('Automatisch (English)'), findsOneWidget);
    expect(find.text('EUR €'), findsOneWidget);
    expect(find.text('Europe/Berlin'), findsOneWidget);
  });

  testWidgets('a currency is saved at once with the administration and '
      'the device counts in it', (tester) async {
    await show(tester);

    await pick(tester, 'EUR €', 'GBP £');

    expect(app.server.currency, 'GBP');
    expect(find.text('Gespeichert.'), findsOneWidget);
    expect(await meta(tester, householdCurrencyKey), 'GBP');
  });

  testWidgets('the language of stored entries, and back to automatic', (
    tester,
  ) async {
    await show(tester);

    await pick(tester, 'Automatisch (English)', 'Deutsch');
    expect(app.server.dataLanguage, 'de');
    await pick(tester, 'Deutsch', 'Automatisch (English)');
    expect(app.server.dataLanguage, isNull);
    expect(app.server.regionChanges, 2);
  });

  testWidgets('a zone is found by name, and automatic names the server '
      'zone', (tester) async {
    app.server.serverTimezone = 'Europe/London';
    await show(tester);

    await tester.tap(find.text('Zeitzone'));
    await app.settle(tester);
    expect(find.text('Automatisch'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'new york');
    await app.settle(tester);
    await tester.tap(find.text('America/New York'));
    await app.settle(tester);

    expect(app.server.timezone, 'America/New_York');
    expect(find.text('America/New York'), findsOneWidget);
    expect(await meta(tester, householdTimezoneKey), 'America/New_York');

    await tester.tap(find.text('Zeitzone'));
    await app.settle(tester);
    await tester.tap(find.text('Automatisch'));
    await app.settle(tester);

    expect(app.server.timezoneAutomatic, isTrue);
    expect(find.text('Automatisch (Europe/London)'), findsOneWidget);
    expect(await meta(tester, householdTimezoneKey), 'Europe/London');
  });

  testWidgets('without a connection it says so and tries again', (
    tester,
  ) async {
    await show(tester);
    app.server.offline = true;
    await tester.tap(find.byType(BackButton));
    await app.settle(tester);
    await tester.tap(find.text('open'));
    await app.settle(tester);

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    app.server.offline = false;
    await tester.tap(find.text('Erneut versuchen'));
    await app.settle(tester);
    expect(find.text('EUR €'), findsOneWidget);
  });

  testWidgets('without the administration it says where it opens and '
      'shows what the server keeps', (tester) async {
    await show(tester);
    await app.unlock.forget();
    expect(app.admin.stage, AdminStage.none);

    await pick(tester, 'EUR €', 'GBP £');

    expect(
      find.text(
        'Region, Sprache, Währung und Zeitzone stellt ein Admin mit '
        'angemeldeter Verwaltung ein (Mehr → Verwaltung).',
      ),
      findsOneWidget,
    );
    expect(find.text('EUR €'), findsOneWidget);
    expect(app.server.currency, 'EUR');
  });

  group('the region', () {
    tearDown(() => householdFormats = const HouseholdFormats());

    testWidgets('shows the first region that sets what the household has, '
        'while it kept none', (tester) async {
      await show(tester);

      expect(find.text('Region'), findsOneWidget);
      expect(find.text('Deutschland'), findsOneWidget);
      expect(find.text('Benutzerdefiniert'), findsNothing);
    });

    testWidgets('shows the kept one among those that set the same, with '
        'its full name where the list has a short one', (tester) async {
      app.server
        ..householdRegion = 'de-CH'
        ..currency = 'CHF';
      await show(tester);

      expect(find.text('Schweiz (DE)'), findsOneWidget);
      expect(
        find.textContaining('Zurzeit: Schweiz (Deutsch). Setzt Währung'),
        findsOneWidget,
      );

      app.server
        ..householdRegion = 'de-AT'
        ..currency = 'EUR';
      await tester.tap(find.byType(BackButton));
      await app.settle(tester);
      await tester.tap(find.text('open'));
      await app.settle(tester);
      expect(find.text('Österreich'), findsOneWidget);
    });

    testWidgets('choosing one sends currency, formats and the region at '
        'once, and the device holds them', (tester) async {
      await show(tester);

      await pick(tester, 'Deutschland', 'Schweiz (DE)');

      expect(app.server.regionBodies.single, {
        'currency': 'CHF',
        'date_format': 'dmy',
        'time_format': '24h',
        'region': 'de-CH',
      });
      expect(app.server.householdRegion, 'de-CH');
      expect(app.server.currency, 'CHF');
      expect(find.text('Region gespeichert.'), findsOneWidget);
      expect(find.text('Schweiz (DE)'), findsOneWidget);
      // The currency below follows.
      expect(find.text('CHF'), findsOneWidget);
      expect(await meta(tester, householdRegionKey), 'de-CH');
      expect(await meta(tester, householdCurrencyKey), 'CHF');
      expect(await meta(tester, dateFormatKey), 'dmy');
      expect(await meta(tester, timeFormatKey), '24h');
    });

    testWidgets('a region with other formats changes those of the device', (
      tester,
    ) async {
      await show(tester);

      await pick(tester, 'Deutschland', 'Vereinigte Staaten');

      expect(app.server.dateFormat, 'mdy');
      expect(app.server.timeFormat, '12h');
      expect(app.server.currency, 'USD');
      expect(await meta(tester, dateFormatKey), 'mdy');
      expect(await meta(tester, timeFormatKey), '12h');
      expect(await meta(tester, householdRegionKey), 'en-US');
    });

    testWidgets('"Benutzerdefiniert" stands while nothing matches, and '
        'goes once a region is chosen', (tester) async {
      app.server.dateFormat = 'mdy';
      await show(tester);

      expect(find.text('Benutzerdefiniert'), findsOneWidget);

      await pick(tester, 'Benutzerdefiniert', 'Deutschland', up: true);

      expect(app.server.householdRegion, 'de-DE');
      expect(app.server.dateFormat, 'dmy');
      expect(find.text('Deutschland'), findsOneWidget);
      expect(find.text('Benutzerdefiniert'), findsNothing);
    });

    testWidgets('another currency leaves the region kept, and the choice '
        'shows what the values say now', (tester) async {
      app.server.householdRegion = 'de-AT';
      await show(tester);
      expect(find.text('Österreich'), findsOneWidget);

      await pick(tester, 'EUR €', 'CHF', up: true);

      expect(app.server.regionBodies, isEmpty);
      expect(app.server.householdRegion, 'de-AT');
      expect(find.text('Schweiz (DE)'), findsOneWidget);
    });

    testWidgets('without the administration it says where it opens and '
        'shows the region of the server', (tester) async {
      await show(tester);
      await app.unlock.forget();

      await pick(tester, 'Deutschland', 'Schweiz (DE)');

      expect(
        find.text(
          'Region, Sprache, Währung und Zeitzone stellt ein Admin mit '
          'angemeldeter Verwaltung ein (Mehr → Verwaltung).',
        ),
        findsOneWidget,
      );
      expect(find.text('Deutschland'), findsOneWidget);
      expect(app.server.householdRegion, isNull);
      expect(app.server.currency, 'EUR');
      expect(await meta(tester, householdRegionKey), isNot('de-CH'));
    });
  });
}
