import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/calendar_sync_screen.dart';

import 'account_pages.dart';

/// An admin sets up the Outlook accounts Yuvomi pushes events to;
/// connecting happens in the web app.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, const CalendarSyncScreen(), locale: locale);

  /// [finder] within the card of Outlook.
  Finder inOutlook(Finder finder) => find.descendant(
    of: find.ancestor(of: find.text('Outlook'), matching: find.byType(Card)),
    matching: finder,
  );

  Future<void> tapText(WidgetTester tester, String text) async {
    final found = find.text(text).last;
    await tester.ensureVisible(found);
    await tester.tap(found);
    await app.settle(tester);
  }

  Finder tick(String name) => find.widgetWithText(CheckboxListTile, name);

  bool? ticked(WidgetTester tester, String name) =>
      tester.widget<CheckboxListTile>(tick(name)).value;

  testWidgets('not set up, the card says so and offers nothing', (
    tester,
  ) async {
    await show(tester);

    expect(
      inOutlook(find.text('Nicht konfiguriert (fehlende .env-Variablen)')),
      findsOneWidget,
    );
    expect(inOutlook(find.text('Anbieterspezifisch')), findsOneWidget);
    expect(find.textContaining('einseitig nach Outlook'), findsOneWidget);
    expect(find.text('Microsoft-Konto verbinden'), findsNothing);
    expect(app.server.requests, contains('GET /calendar/outlook/status'));
  });

  testWidgets('not connected, connecting opens the web app', (tester) async {
    app.server.outlookConfigured = true;
    await show(tester);

    expect(inOutlook(find.text('Nicht verbunden')), findsOneWidget);
    expect(find.textContaining('Die Anmeldung bei Microsoft'), findsOne);
    await tapText(tester, 'Microsoft-Konto verbinden');

    expect(app.opened.single.path, '/settings/modules/calendar-sync');
  });

  testWidgets('coming back from the browser shows the new account', (
    tester,
  ) async {
    app.server.outlookConfigured = true;
    await show(tester);
    await tapText(tester, 'Microsoft-Konto verbinden');
    app.server.connectOutlook();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await app.settle(tester);

    expect(find.text('Büro'), findsOneWidget);
  });

  testWidgets('an account shows its state, choices and calendars', (
    tester,
  ) async {
    app.server.connectOutlook();
    await show(tester);

    expect(find.text('Büro'), findsOneWidget);
    expect(find.text('Verbunden\nanna@example.org'), findsOneWidget);
    expect(find.text('Auto-Sync-Zielkalender'), findsOneWidget);
    expect(find.text('Aus - Ziel pro Termin wählen'), findsOneWidget);
    expect(find.text('Konto gehört zu'), findsOneWidget);
    expect(find.text('- Person wählen -'), findsOneWidget);
    expect(find.text('0 von 2 Kalendern aktiv'), findsOneWidget);
    expect(ticked(tester, 'Arbeit'), isFalse);
    expect(ticked(tester, 'Feiertage'), isFalse);
    expect(find.textContaining('Nur lesbar:'), findsOneWidget);
    expect(find.text('Jetzt synchronisieren'), findsOneWidget);
    // What the server keeps; Microsoft is not asked.
    expect(
      app.server.requests,
      contains('GET /calendar/outlook/accounts/1/calendars'),
    );
    expect(app.server.requests.where((r) => r.contains('refresh')), isEmpty);
  });

  testWidgets('a tick makes the calendar a target of new events', (
    tester,
  ) async {
    app.server.connectOutlook();
    await show(tester);
    await tester.ensureVisible(tick('Arbeit'));
    await tester.tap(tick('Arbeit'));
    await app.settle(tester);

    expect(app.server.caldavChanges, ['outlook Arbeit enabled=true']);
    expect(find.text('Kalender aktiviert'), findsOneWidget);
    expect(ticked(tester, 'Arbeit'), isTrue);
    expect(find.text('1 von 2 Kalendern aktiv'), findsOneWidget);
  });

  testWidgets('a series with linked changes keeps the tick off', (
    tester,
  ) async {
    app.server
      ..connectOutlook()
      ..outlookOverrides = true;
    await show(tester);
    await tester.ensureVisible(tick('Arbeit'));
    await tester.tap(tick('Arbeit'));
    await app.settle(tester);

    expect(
      find.textContaining('Outlook kann Serien mit verknüpften'),
      findsOneWidget,
    );
    expect(ticked(tester, 'Arbeit'), isFalse);
  });

  testWidgets('the auto-sync calendar offers only writable ones', (
    tester,
  ) async {
    app.server.connectOutlook();
    await show(tester);
    await tapText(tester, 'Aus - Ziel pro Termin wählen');

    // "Feiertage" only as its tick, not in the menu.
    expect(find.text('Feiertage'), findsOneWidget);
    await tapText(tester, 'Arbeit');

    expect(app.server.caldavChanges, ['outlook target AAMk-arbeit']);
    expect(find.text('Gespeichert.'), findsOneWidget);
    expect(ticked(tester, 'Arbeit'), isTrue);

    // The field first, the tick of the calendar after it.
    await tester.tap(find.text('Arbeit').first);
    await app.settle(tester);
    await tapText(tester, 'Aus - Ziel pro Termin wählen');
    expect(app.server.caldavChanges.last, 'outlook target null');
  });

  testWidgets('the person of the account is a member', (tester) async {
    app.server.connectOutlook();
    await show(tester);
    await tapText(tester, '- Person wählen -');
    await tapText(tester, 'Ben');

    expect(app.server.caldavChanges, ['outlook owner 2']);
    expect(find.text('Ben'), findsOneWidget);
  });

  testWidgets('without network a choice goes back', (tester) async {
    app.server.connectOutlook();
    await show(tester);
    app.server.offline = true;
    await tapText(tester, 'Aus - Ziel pro Termin wählen');
    await tapText(tester, 'Arbeit');

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(find.text('Aus - Ziel pro Termin wählen'), findsOneWidget);
    expect(app.server.caldavChanges, isEmpty);
  });

  testWidgets('refreshing asks Microsoft; a refusal shows the last run', (
    tester,
  ) async {
    app.server.connectOutlook();
    await show(tester);
    await tapText(tester, 'Kalender aktualisieren');
    expect(app.server.caldavChanges, ['outlook refresh Büro']);
    expect(find.text('Kalender aktualisiert'), findsOneWidget);

    app.server.outlookRemote = (
      reason: 'remote_unreachable',
      detail: 'ECONNREFUSED',
    );
    await tapText(tester, 'Kalender aktualisieren');

    expect(find.text('Verbindung fehlgeschlagen: ECONNREFUSED'), findsOne);
    expect(find.text('Letzter Lauf: fetch failed'), findsOneWidget);
  });

  testWidgets('an expired sign-in offers to connect anew', (tester) async {
    app.server.connectOutlook(reauth: true);
    await show(tester);

    expect(
      find.text('Anmeldung abgelaufen - bitte neu verbinden\nanna@example.org'),
      findsOneWidget,
    );
    await tapText(tester, 'Neu verbinden');
    expect(app.opened.single.path, '/settings/modules/calendar-sync');

    await tapText(tester, 'Jetzt synchronisieren');
    expect(
      find.text('Anmeldung abgelaufen - bitte neu verbinden'),
      findsOneWidget,
    );
  });

  testWidgets('syncing pushes every account', (tester) async {
    app.server.connectOutlook();
    await show(tester);
    await tapText(tester, 'Jetzt synchronisieren');

    expect(app.server.caldavChanges, ['outlook sync']);
    expect(find.text('Outlook synchronisiert.'), findsOneWidget);
    expect(find.textContaining('Verbunden · Zuletzt:'), findsOneWidget);
  });

  testWidgets('disconnecting asks, and the device reads its events anew', (
    tester,
  ) async {
    app.server.connectOutlook();
    await show(tester);
    await tapText(tester, 'Verbindung trennen');

    expect(find.text('„Büro“ trennen?'), findsOneWidget);
    expect(
      find.textContaining('Bereits übertragene Termine bleiben in Outlook'),
      findsOneWidget,
    );
    await tapText(tester, 'Verbindung trennen');

    expect(app.server.caldavChanges, ['outlook disconnect Büro']);
    expect(find.text('Outlook getrennt.'), findsOneWidget);
    expect(find.text('Büro'), findsNothing);
    expect(inOutlook(find.text('Nicht verbunden')), findsOneWidget);
    expect(app.server.requests, contains('GET /tasks'));
  });

  testWidgets('in English', (tester) async {
    app.server.connectOutlook();
    await show(tester, locale: 'en');

    expect(find.text('Auto-sync target calendar'), findsOneWidget);
    expect(find.text('Off - pick a target per event'), findsOneWidget);
    expect(find.text('Account belongs to'), findsOneWidget);
    expect(find.text('Connect Microsoft account'), findsOneWidget);
  });
}
