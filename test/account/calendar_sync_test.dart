import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/calendar_sync_screen.dart';

import 'account_pages.dart';

/// An admin connects CalDAV accounts and picks their calendars.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, const CalendarSyncScreen(), locale: locale);

  Future<void> tapText(WidgetTester tester, String text, [int n = -1]) async {
    final found = n < 0 ? find.text(text).last : find.text(text).at(n);
    await tester.ensureVisible(found);
    await tester.tap(found);
    await app.settle(tester);
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    final field = find.widgetWithText(TextField, label);
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.pump();
  }

  Future<void> fillForm(WidgetTester tester) async {
    await tapText(tester, 'CalDAV-Konto hinzufügen');
    await type(tester, 'Kontoname', 'Radicale');
    await type(tester, 'CalDAV Server-URL', ' https://dav.example/ ');
    await type(tester, 'Benutzername', 'anna');
    await type(tester, 'Passwort', ' geheim');
  }

  /// An account with "Familie" ticked and one event brought in.
  void connected({int events = 1}) {
    app.server.caldavAccounts.add({
      'id': 4,
      'name': 'Radicale',
      'caldavUrl': 'https://dav.example/',
      'username': 'anna',
      'createdAt': '2026-12-12T08:00:00Z',
      'lastSync': '2026-12-12T08:05:00Z',
      'eventCount': events,
    });
    app.server.caldavCalendars[4] = [
      {
        'calendarUrl': 'https://dav.example/anna/familie/',
        'calendarName': 'Familie',
        'calendarColor': '#E67E22',
        'enabled': true,
        'writable': true,
        'eventCount': events,
        'waitingUploads': 0,
      },
      {
        'calendarUrl': 'https://dav.example/anna/arbeit/',
        'calendarName': 'Arbeit',
        'calendarColor': '#2E86C1',
        'enabled': false,
        'writable': false,
        'eventCount': 0,
        'waitingUploads': 2,
      },
    ];
  }

  Finder tick(String calendar) =>
      find.widgetWithText(CheckboxListTile, calendar);

  bool ticked(WidgetTester tester, String calendar) =>
      tester.widget<CheckboxListTile>(tick(calendar)).value!;

  testWidgets('an empty page says so; it is read with the administration', (
    tester,
  ) async {
    await show(tester);

    expect(find.text('Kalender-Synchronisation'), findsOneWidget);
    expect(find.text('CalDAV Kalender'), findsOneWidget);
    expect(
      find.text(
        'Noch keine CalDAV-Konten verbunden. Füge dein erstes Konto hinzu, '
        'um zu starten.',
      ),
      findsOneWidget,
    );
    expect(app.server.requests, [
      'GET /calendar/caldav/accounts',
      'GET /calendar/apple/status',
      'GET /calendar/google/status',
      'GET /calendar/outlook/status',
    ]);
  });

  testWidgets('an account shows its state and its calendars', (tester) async {
    connected();
    await show(tester);

    expect(find.text('Radicale'), findsOneWidget);
    expect(find.textContaining('Verbunden\nLetzte Synchronisation:'), findsOne);
    expect(find.textContaining('https://dav.example/'), findsOneWidget);
    expect(find.text('1 von 2 Kalendern aktiv'), findsOneWidget);
    expect(ticked(tester, 'Familie'), isTrue);
    expect(ticked(tester, 'Arbeit'), isFalse);
    expect(
      find.text(
        'Nur lesbar: 2 Termine, die hierher hochgeladen werden sollen, '
        'kommen nicht an',
      ),
      findsOneWidget,
    );
    expect(app.server.requests, [
      'GET /calendar/caldav/accounts',
      'GET /calendar/apple/status',
      'GET /calendar/google/status',
      'GET /calendar/outlook/status',
      'GET /family/members',
      'GET /calendar/caldav/accounts/4/calendars',
    ]);
  });

  testWidgets('a new account comes with its calendars unticked', (
    tester,
  ) async {
    await show(tester);
    await fillForm(tester);
    await tapText(tester, 'Hinzufügen');

    // The fields are trimmed, the password goes as typed.
    expect(app.server.bodies['POST /calendar/caldav/accounts'], {
      'name': 'Radicale',
      'caldavUrl': 'https://dav.example/',
      'username': 'anna',
      'password': ' geheim',
    });
    expect(find.text('CalDAV-Konto erfolgreich hinzugefügt'), findsOneWidget);
    expect(find.text('0 von 2 Kalendern aktiv'), findsOneWidget);
    expect(
      find.text(
        'Noch ist kein Kalender aktiv. Wähle aus, welche in diesen Haushalt '
        'kommen sollen.',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Nicht verbunden\nNoch nie synchronisiert'),
      findsOneWidget,
    );
    // The server offers "Arbeit" read-only.
    expect(
      find.text('Nur lesbar: neue Termine lassen sich hier nicht speichern'),
      findsOneWidget,
    );
  });

  testWidgets('a form with a missing field is not sent', (tester) async {
    await show(tester);
    await tapText(tester, 'CalDAV-Konto hinzufügen');
    await type(tester, 'Kontoname', 'Radicale');
    await tapText(tester, 'Hinzufügen');

    expect(find.text('Bitte alle Pflichtfelder ausfüllen.'), findsOneWidget);
    expect(app.server.caldavChanges, isEmpty);
  });

  testWidgets('a refusal of the foreign server names its class', (
    tester,
  ) async {
    await show(tester);
    await fillForm(tester);
    app.server.caldavRemote = (
      reason: 'remote_auth_failed',
      detail: 'HTTP 401',
    );
    await tapText(tester, 'Hinzufügen');

    expect(find.text('Verbindung fehlgeschlagen: HTTP 401'), findsOneWidget);
    expect(find.text('CalDAV-Konto hinzufügen'), findsOneWidget);

    app.server.caldavRemote = (reason: 'remote_failed', detail: null);
    await tapText(tester, 'Hinzufügen');
    expect(
      find.text('Verbindung zum CalDAV-Server fehlgeschlagen'),
      findsOneWidget,
    );
    expect(app.server.caldavAccounts, isEmpty);
  });

  testWidgets('the cases the server knows say their own sentence', (
    tester,
  ) async {
    connected();
    await show(tester);
    await fillForm(tester);
    await type(tester, 'Passwort', 'anders');
    app.server
      ..caldavOffered = []
      // Lists of tasks count as calendars there.
      ..caldavReminderOffered = [];
    await type(tester, 'Benutzername', 'bert');
    await tapText(tester, 'Hinzufügen');
    expect(
      find.text('Verbunden, aber dieses Konto hat keine Kalender.'),
      findsOneWidget,
    );

    await type(tester, 'Benutzername', 'anna');
    await tapText(tester, 'Hinzufügen');
    expect(
      find.text(
        'Ein Konto mit dieser Adresse und diesem Benutzernamen ist schon '
        'verbunden.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a tick holds at once', (tester) async {
    connected();
    await show(tester);
    app.server.requests.clear();
    await tester.tap(tick('Arbeit'));
    await app.settle(tester);

    expect(app.server.caldavChanges, ['PATCH 4 Arbeit true false']);
    expect(find.text('Kalender aktiviert'), findsOneWidget);
    expect(ticked(tester, 'Arbeit'), isTrue);
    expect(find.text('2 von 2 Kalendern aktiv'), findsOneWidget);
    expect(app.server.requests, isNot(contains('GET /tasks')));
  });

  testWidgets('a calendar the account no longer has says so and goes', (
    tester,
  ) async {
    connected();
    await show(tester);

    app.server.caldavCalendars[4]!.removeLast();
    await tester.tap(tick('Arbeit'));
    await app.settle(tester);

    expect(
      find.text('Diesen Kalender gibt es in dem Konto nicht mehr.'),
      findsOneWidget,
    );
    expect(tick('Arbeit'), findsNothing);
    expect(ticked(tester, 'Familie'), isTrue);
  });

  testWidgets('unticking asks after the events; keeping is the default', (
    tester,
  ) async {
    connected();
    await show(tester);
    await tester.tap(tick('Familie'));
    await app.settle(tester);

    expect(find.text('1 synchronisierten Termin löschen?'), findsOneWidget);
    await tapText(tester, 'Behalten');

    expect(app.server.caldavChanges, ['PATCH 4 Familie false false']);
    expect(find.text('Kalender deaktiviert'), findsOneWidget);
    expect(ticked(tester, 'Familie'), isFalse);
  });

  testWidgets('unticking can delete the events; the device follows', (
    tester,
  ) async {
    connected();
    await show(tester);
    await tester.tap(tick('Familie'));
    await app.settle(tester);
    await tapText(tester, 'Löschen');

    expect(app.server.caldavChanges, ['PATCH 4 Familie false true']);
    expect(find.text('1 Termin entfernt.'), findsOneWidget);
    // A sync of the device ran (the test account has no calendar).
    expect(app.server.requests, contains('GET /tasks'));
  });

  testWidgets('a calendar without events is unticked without a question', (
    tester,
  ) async {
    connected(events: 0);
    await show(tester);
    await tester.tap(tick('Familie'));
    await app.settle(tester);

    expect(find.byType(AlertDialog), findsNothing);
    expect(app.server.caldavChanges, ['PATCH 4 Familie false false']);
  });

  testWidgets('sync now lets the server sync, then the device', (tester) async {
    connected(events: 0);
    await show(tester);
    await tapText(tester, 'Jetzt synchronisieren');

    expect(app.server.caldavChanges, ['POST sync']);
    expect(find.text('CalDAV-Synchronisation erfolgreich'), findsOneWidget);
    // A sync of the device ran (the test account has no calendar).
    expect(app.server.requests, contains('GET /tasks'));
  });

  testWidgets('an account whose run failed says why, each in its words', (
    tester,
  ) async {
    connected();
    await show(tester);
    for (final (reason, status, text) in [
      ('remote_auth_failed', null, 'Der Server hat die Anmeldung abgelehnt.'),
      ('remote_http_status', 503, 'Der Server hat mit Status 503'),
      ('remote_unreachable', null, 'Der Server ist nicht erreichbar.'),
      ('remote_redirect_refused', null, 'unverschlüsselte Adresse'),
      ('remote_failed', null, 'Die Anfrage an den Server ist gescheitert.'),
      ('caldav_sync_calendar_unreadable', null, 'ließ sich nicht lesen'),
      ('caldav_sync_nothing_listed', null, 'keine Kalender oder Listen'),
      ('caldav_sync_failed', null, 'CalDAV-Synchronisation fehlgeschlagen'),
      ('something_new', null, 'CalDAV-Synchronisation fehlgeschlagen'),
    ]) {
      app.server.caldavRunErrors[4] = {
        'reason': reason,
        if (status != null) 'params': {'status': status},
      };
      await tapText(tester, 'Jetzt synchronisieren');
      // In the message and under the account.
      expect(find.textContaining(text), findsNWidgets(2), reason: reason);
      expect(find.textContaining('Zuletzt mit Fehlern'), findsOneWidget);
    }
    app.server.caldavRunErrors.clear();
    await tapText(tester, 'Jetzt synchronisieren');
    expect(find.textContaining('Zuletzt mit Fehlern'), findsNothing);
    expect(find.text('CalDAV-Synchronisation erfolgreich'), findsOneWidget);
  });

  testWidgets('refreshing reads the calendars anew at the foreign server', (
    tester,
  ) async {
    connected();
    await show(tester);
    app.server.requests.clear();
    await tapText(tester, 'Kalender aktualisieren');

    expect(app.server.caldavChanges, ['GET 4 refresh']);
    expect(find.text('Kalender aktualisiert'), findsOneWidget);
    // The short answer has no counts: the page reads again as usual.
    expect(ticked(tester, 'Familie'), isTrue);
    expect(
      app.server.requests.where((r) => r.endsWith('/calendars')).length,
      greaterThanOrEqualTo(2),
    );

    app.server.caldavRemote = (reason: 'remote_unreachable', detail: 'timeout');
    await tapText(tester, 'Kalender aktualisieren');
    expect(find.text('Verbindung fehlgeschlagen: timeout'), findsOneWidget);
  });

  testWidgets('disconnecting asks twice; the events can stay', (tester) async {
    connected();
    await show(tester);
    await tapText(tester, 'Trennen');

    expect(find.text('„Radicale“ trennen?'), findsOneWidget);
    await tapText(tester, 'Trennen');
    expect(find.text('Konto trennen und 1 Termin löschen?'), findsOneWidget);
    await tapText(tester, 'Behalten');

    expect(app.server.caldavChanges, ['DELETE 4 false']);
    expect(find.text('CalDAV-Konto entfernt'), findsOneWidget);
    expect(find.text('Radicale'), findsNothing);
    // A sync of the device ran (the test account has no calendar).
    expect(app.server.requests, contains('GET /tasks'));
  });

  testWidgets('disconnecting can delete the events', (tester) async {
    connected();
    await show(tester);
    await tapText(tester, 'Trennen');
    await tapText(tester, 'Trennen');
    await tapText(tester, 'Löschen');

    expect(app.server.caldavChanges, ['DELETE 4 true']);
    expect(find.text('1 Termin entfernt.'), findsOneWidget);
  });

  testWidgets('cancelling the first question changes nothing', (tester) async {
    connected();
    await show(tester);
    await tapText(tester, 'Trennen');
    await tapText(tester, 'Abbrechen');

    expect(app.server.caldavChanges, isEmpty);
    expect(find.text('Radicale'), findsOneWidget);
  });

  testWidgets('without network a tick stays as it was', (tester) async {
    connected();
    await show(tester);
    app.server.offline = true;
    await tester.tap(tick('Arbeit'));
    await app.settle(tester);

    expect(
      find.text('Das geht nur mit Verbindung zum Server.'),
      findsOneWidget,
    );
    expect(ticked(tester, 'Arbeit'), isFalse);
    expect(find.text('Radicale'), findsOneWidget);
  });

  testWidgets('without network the page offers to try again', (tester) async {
    connected();
    await show(tester);
    app.server.offline = true;
    await tester.tap(find.byTooltip('Zurück'));
    await app.settle(tester);
    await tester.tap(find.text('open'));
    await app.settle(tester);

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    app.server.offline = false;
    await tapText(tester, 'Erneut versuchen');
    expect(find.text('Radicale'), findsOneWidget);
  });

  testWidgets('an account removed meanwhile is said and the page reads anew', (
    tester,
  ) async {
    connected(events: 0);
    await show(tester);
    app.server.caldavAccounts.clear();
    app.server.caldavCalendars.clear();
    await tester.tap(tick('Arbeit'));
    await app.settle(tester);

    expect(find.text('Dieses Konto gibt es nicht mehr.'), findsOneWidget);
    expect(find.text('Radicale'), findsNothing);
  });

  testWidgets('in English', (tester) async {
    connected();
    await show(tester, locale: 'en');

    expect(find.text('Calendar sync'), findsOneWidget);
    expect(find.text('1 of 2 calendars active'), findsOneWidget);
    expect(find.text('Sync now'), findsOneWidget);
  });

  group('changing an account', () {
    Future<void> open(WidgetTester tester) async {
      connected();
      app.server.caldavAccounts.add({
        'id': 5,
        'name': 'Otto',
        'caldavUrl': 'https://dav.example/',
        'username': 'otto',
        'createdAt': '2026-12-12T08:00:00Z',
        'lastSync': null,
        'eventCount': 0,
      });
      app.server.caldavCalendars[5] = [];
      await show(tester);
      await tapText(tester, 'Bearbeiten', 0);
    }

    testWidgets('shows what is kept; a new name alone keeps the password', (
      tester,
    ) async {
      await open(tester);

      expect(find.text('CalDAV-Konto bearbeiten'), findsOneWidget);
      expect(find.text('https://dav.example/'), findsOneWidget);
      expect(find.text('anna'), findsOneWidget);
      expect(
        find.text('Leer lassen, um das gespeicherte Passwort zu behalten.'),
        findsOneWidget,
      );
      await type(tester, 'Kontoname', 'Familie Radicale');
      await tapText(tester, 'Speichern');

      expect(app.server.caldavChanges, [
        'PUT 4 Familie Radicale https://dav.example/ anna kept',
      ]);
      expect(find.text('Konto aktualisiert'), findsOneWidget);
      expect(find.text('Familie Radicale'), findsOneWidget);
      expect(ticked(tester, 'Familie'), isTrue);
    });

    testWidgets('another username asks for the password again', (tester) async {
      await open(tester);
      await type(tester, 'Benutzername', 'berta');
      await tapText(tester, 'Speichern');

      expect(
        find.text(
          'Für einen anderen Server oder Benutzernamen gib das Passwort '
          'erneut ein.',
        ),
        findsOneWidget,
      );
      expect(app.server.caldavChanges, isEmpty);

      await type(tester, 'Passwort', ' neu');
      await tapText(tester, 'Speichern');
      expect(app.server.caldavChanges, [
        'PUT 4 Radicale https://dav.example/ berta  neu',
      ]);
    });

    testWidgets('an account that is there already, a change elsewhere and a '
        'refused password each say so', (tester) async {
      await open(tester);
      await type(tester, 'Benutzername', 'otto');
      await type(tester, 'Passwort', 'x');
      await tapText(tester, 'Speichern');
      expect(
        find.text(
          'Ein Konto mit dieser Adresse und diesem Benutzernamen ist schon '
          'verbunden.',
        ),
        findsOneWidget,
      );

      app.server.caldavChanging = true;
      await tapText(tester, 'Speichern');
      expect(
        find.text(
          'Das Konto wurde gerade an anderer Stelle geändert. Bitte erneut '
          'speichern.',
        ),
        findsOneWidget,
      );

      app.server.caldavRemote = (
        reason: 'remote_auth_failed',
        detail: 'HTTP 401',
      );
      await tapText(tester, 'Speichern');
      expect(find.text('Verbindung fehlgeschlagen: HTTP 401'), findsOneWidget);
      expect(app.server.caldavChanges, isEmpty);
    });

    testWidgets('an empty name is not sent; leaving asks only after a change', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byType(BackButton));
      await app.settle(tester);
      expect(find.text('Kalender-Synchronisation'), findsOneWidget);

      await tapText(tester, 'Bearbeiten', 0);
      await type(tester, 'Kontoname', ' ');
      await tapText(tester, 'Speichern');
      expect(find.text('Bitte alle Pflichtfelder ausfüllen.'), findsOneWidget);
      expect(app.server.caldavChanges, isEmpty);
      await tester.tap(find.byType(BackButton));
      await app.settle(tester);
      expect(find.text('Eingaben verwerfen?'), findsOneWidget);
    });
  });

  testWidgets('a refused sign-in stands at the top; without the access of '
      'the server it says what is missing instead', (tester) async {
    app.server
      ..googleMissing = []
      ..googleConnected = true
      ..googleReauth = true
      ..connectOutlook(reauth: true);
    await show(tester);

    final google = find.byKey(const ValueKey('reauth Google Calendar'));
    expect(google, findsOneWidget);
    expect(find.byKey(const ValueKey('reauth Outlook')), findsOneWidget);
    expect(
      tester.getTopLeft(google).dy,
      lessThan(tester.getTopLeft(find.text('CalDAV Kalender')).dy),
    );
    await tester.tap(
      find.descendant(of: google, matching: find.text('Neu verbinden')),
    );
    await app.settle(tester);
    expect(app.opened.single.path, '/settings/modules/calendar-sync');
  });

  testWidgets('without the access of the server the notice offers no way', (
    tester,
  ) async {
    app.server
      ..googleMissing = ['GOOGLE_CLIENT_ID']
      ..googleConnected = true
      ..googleReauth = true;
    await show(tester);

    final google = find.byKey(const ValueKey('reauth Google Calendar'));
    expect(
      find.descendant(of: google, matching: find.text('Neu verbinden')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: google,
        matching: find.text('Nicht konfiguriert (fehlende .env-Variablen)'),
      ),
      findsOneWidget,
    );
  });
}
