import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/calendar_sync_screen.dart';

import 'account_pages.dart';

/// An admin picks, syncs and disconnects the Google calendar; signing in
/// happens in the web app.
void main() {
  /// [finder] within the card of the Google calendar; Outlook has the
  /// same badge and the same sentence when not set up.
  Finder inGoogle(Finder finder) => find.descendant(
    of: find.ancestor(
      of: find.text('Google Calendar'),
      matching: find.byType(Card),
    ),
    matching: finder,
  );

  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, const CalendarSyncScreen(), locale: locale);

  Future<void> tapText(WidgetTester tester, String text) async {
    final found = find.text(text).last;
    await tester.ensureVisible(found);
    await tester.tap(found);
    await app.settle(tester);
  }

  void configured() => app.server.googleMissing = [];

  void connected({int events = 1}) {
    configured();
    app.server
      ..googleConnected = true
      ..googleLastSync = '2026-12-12T08:05:00Z'
      ..googleMirrored = events;
  }

  Finder tick(String calendar) =>
      find.widgetWithText(CheckboxListTile, calendar);

  bool ticked(WidgetTester tester, String calendar) =>
      tester.widget<CheckboxListTile>(tick(calendar)).value!;

  testWidgets('not set up, the card names what the server lacks', (
    tester,
  ) async {
    await show(tester);

    expect(find.text('Google Calendar'), findsOneWidget);
    expect(inGoogle(find.text('Anbieterspezifisch')), findsOneWidget);
    expect(
      inGoogle(find.text('Nicht konfiguriert (fehlende .env-Variablen)')),
      findsOneWidget,
    );
    expect(
      find.text('GOOGLE_CLIENT_ID\nGOOGLE_CLIENT_SECRET\nGOOGLE_REDIRECT_URI'),
      findsOneWidget,
    );
    await tapText(tester, 'Anleitung in der Web-App');
    expect(app.opened, [
      Uri.parse('https://yuvomi.test/settings/modules/calendar-sync'),
    ]);
    expect(
      app.server.requests,
      isNot(contains('GET /calendar/google/calendars')),
    );
  });

  testWidgets('not connected, connecting opens the web app', (tester) async {
    configured();
    await show(tester);

    expect(find.text('Nicht verbunden'), findsNWidgets(2));
    expect(find.textContaining('Die Anmeldung bei Google'), findsOneWidget);
    await tapText(tester, 'Mit Google verbinden');

    expect(app.opened.single.path, '/settings/modules/calendar-sync');
    expect(find.text('Synchronisierte Kalender'), findsNothing);
  });

  testWidgets('coming back from the browser reads the page anew', (
    tester,
  ) async {
    configured();
    await show(tester);
    await tapText(tester, 'Mit Google verbinden');
    app.server
      ..googleConnected = true
      ..requests.clear();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await app.settle(tester);

    expect(app.server.requests, contains('GET /calendar/google/calendars'));
    expect(find.text('Synchronisierte Kalender'), findsOneWidget);
  });

  testWidgets('connected, the calendars show with their people', (
    tester,
  ) async {
    connected();
    await show(tester);

    expect(find.textContaining('Verbunden · Zuletzt:'), findsOneWidget);
    expect(ticked(tester, 'Ada'), isTrue);
    expect(ticked(tester, 'Feiertage'), isFalse);
    expect(find.textContaining('Nur lesbar:'), findsOneWidget);
    expect(find.text('Standard-Zuweisung'), findsNWidgets(2));
    expect(find.text('Keine'), findsOneWidget);
    expect(find.text('Nur lesen'), findsOneWidget);
    expect(find.text('Jetzt synchronisieren'), findsOneWidget);
  });

  testWidgets('a tick syncs at once and the device follows', (tester) async {
    connected();
    await show(tester);
    await tester.ensureVisible(tick('Feiertage'));
    await tester.tap(tick('Feiertage'));
    await app.settle(tester);

    expect(app.server.caldavChanges, ['google Feiertage enabled=true']);
    expect(find.text('Kalender aktiviert'), findsOneWidget);
    expect(ticked(tester, 'Feiertage'), isTrue);
    // The device reads anew, also what it read a moment ago.
    expect(app.server.requests, contains('GET /tasks'));
  });

  testWidgets('a tick Google then refuses stays, and says why', (tester) async {
    connected();
    await show(tester);
    app.server.googleRemote = (
      reason: 'remote_unreachable',
      detail: 'ECONNREFUSED',
    );
    await tester.ensureVisible(tick('Feiertage'));
    await tester.tap(tick('Feiertage'));
    await app.settle(tester);

    expect(
      find.text(
        'Die Auswahl ist gespeichert, der Abgleich danach scheiterte: '
        'Verbindung fehlgeschlagen: ECONNREFUSED',
      ),
      findsOneWidget,
    );
    expect(ticked(tester, 'Feiertage'), isTrue);
    expect(find.textContaining('Letzter Lauf: request to'), findsOneWidget);
  });

  testWidgets('the people of a calendar go with the source google', (
    tester,
  ) async {
    connected();
    await show(tester);
    await tapText(tester, 'Keine');
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Ben').last);
    await tester.pump();
    await tapText(tester, 'Speichern');

    expect(app.server.bodies['PATCH /calendar/external-calendars'], {
      'source': 'google',
      'external_id': 'feiertage@group.v.calendar.google.com',
      'default_assignee_user_ids': [2],
    });
    expect(find.text('Zuordnung aktualisiert'), findsOneWidget);
  });

  testWidgets('read only is switched at once', (tester) async {
    connected();
    await show(tester);
    await tapText(tester, 'Nur lesen');

    expect(app.server.caldavChanges, ['google readonly true']);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
  });

  testWidgets('syncing says so; a refusal shows the last run', (tester) async {
    connected();
    app.server.googleLastSync = null;
    await show(tester);
    await tapText(tester, 'Jetzt synchronisieren');
    expect(find.text('Google Calendar synchronisiert.'), findsOneWidget);
    expect(find.textContaining('Verbunden · Zuletzt:'), findsOneWidget);

    app.server.googleRemote = (
      reason: 'remote_auth_failed',
      detail: 'HTTP 401',
    );
    await tapText(tester, 'Jetzt synchronisieren');
    expect(find.text('Verbindung fehlgeschlagen: HTTP 401'), findsOneWidget);
    expect(find.textContaining('Letzter Lauf:'), findsOneWidget);
  });

  testWidgets('an expired sign-in offers to connect anew', (tester) async {
    connected();
    app.server.googleReauth = true;
    await show(tester);

    expect(
      find.text('Anmeldung abgelaufen - bitte neu verbinden'),
      findsOneWidget,
    );
    expect(find.text('Synchronisierte Kalender'), findsNothing);
    expect(
      app.server.requests,
      isNot(contains('GET /calendar/google/calendars')),
    );
    await tapText(tester, 'Neu verbinden');
    expect(app.opened, hasLength(1));
    expect(find.text('Verbindung trennen'), findsOneWidget);
  });

  testWidgets('an expiry Google reports only when asked turns the card', (
    tester,
  ) async {
    connected();
    await show(tester);
    app.server.googleReauth = true;
    await tapText(tester, 'Jetzt synchronisieren');

    expect(
      find.text('Anmeldung abgelaufen - bitte neu verbinden'),
      findsNWidgets(2),
    );
    // The card and the notice at the top of the page.
    expect(find.text('Neu verbinden'), findsNWidgets(2));
    expect(find.byKey(const ValueKey('reauth Google Calendar')), findsOne);
  });

  testWidgets('disconnecting keeps the events; removing them asks', (
    tester,
  ) async {
    connected(events: 2);
    await show(tester);
    await tapText(tester, 'Verbindung trennen');
    expect(find.text('Google Calendar-Verbindung trennen?'), findsOneWidget);
    await tapText(tester, 'Verbindung trennen');
    await tapText(tester, 'Behalten');

    expect(app.server.caldavChanges, ['google disconnect false']);
    expect(find.text('Google Calendar getrennt.'), findsOneWidget);
    expect(
      find.text(
        '2 übernommene Termine dieser Verbindung liegen noch in Yuvomi.',
      ),
      findsOneWidget,
    );
    await tapText(tester, 'Übernommene Termine entfernen');
    await tapText(tester, 'Löschen');

    expect(app.server.caldavChanges.last, 'google remove 2');
    expect(find.text('2 Termine entfernt.'), findsOneWidget);
  });

  testWidgets('disconnecting can take the events along', (tester) async {
    connected();
    await show(tester);
    await tapText(tester, 'Verbindung trennen');
    await tapText(tester, 'Verbindung trennen');
    await tapText(tester, 'Löschen');

    expect(app.server.caldavChanges, ['google disconnect true']);
    expect(find.text('Übernommene Termine entfernen'), findsNothing);
  });

  testWidgets('loading the calendars can fail on its own', (tester) async {
    connected();
    app.server.googleRemote = (
      reason: 'remote_unreachable',
      detail: 'ECONNREFUSED',
    );
    await show(tester);

    expect(find.text('Verbindung fehlgeschlagen: ECONNREFUSED'), findsOne);
    expect(find.text('Nur lesen'), findsOneWidget);
    await tapText(tester, 'Erneut versuchen');
    expect(find.text('Feiertage'), findsOneWidget);
  });

  testWidgets('without network a tick goes back', (tester) async {
    connected();
    await show(tester);
    app.server.offline = true;
    await tester.ensureVisible(tick('Feiertage'));
    await tester.tap(tick('Feiertage'));
    await app.settle(tester);

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(ticked(tester, 'Feiertage'), isFalse);
    expect(app.server.caldavChanges, isEmpty);
  });

  testWidgets('in English', (tester) async {
    connected();
    await show(tester, locale: 'en');

    expect(inGoogle(find.text('Provider specific')), findsOneWidget);
    expect(find.text('Synced calendars'), findsOneWidget);
    expect(find.text('Read-only'), findsOneWidget);
  });
}
