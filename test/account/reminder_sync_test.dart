import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/reminder_sync_screen.dart';

import 'account_pages.dart';

/// An admin picks the reminder lists of the CalDAV accounts, where their
/// entries go and who new tasks from them are assigned to.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, const ReminderSyncScreen(), locale: locale);

  Future<void> tapText(WidgetTester tester, String text, [int n = -1]) async {
    final found = n < 0 ? find.text(text).last : find.text(text).at(n);
    await tester.ensureVisible(found);
    await tester.tap(found);
    await app.settle(tester);
  }

  /// An account with "Erledigen" (writable) and "Geteilt" (read only), as
  /// the server keeps them.
  void connected({String url = 'https://dav.example/'}) {
    app.server.caldavAccounts.add({
      'id': 4,
      'name': 'Radicale',
      'caldavUrl': url,
      'username': 'anna',
      'createdAt': '2026-12-12T08:00:00Z',
      'lastSync': '2026-12-12T08:05:00Z',
      'eventCount': 0,
    });
    app.server.caldavCalendars[4] = [];
    app.server.caldavReminders[4] = [
      {
        'listUrl': 'https://dav.example/anna/erledigen/',
        'listName': 'Erledigen',
        'targetModule': 'tasks',
        'enabled': false,
        'defaultAssigneeUserIds': <int>[],
        'writable': true,
      },
      {
        'listUrl': 'https://dav.example/anna/geteilt/',
        'listName': 'Geteilt',
        'targetModule': 'shopping',
        'enabled': true,
        'defaultAssigneeUserIds': <int>[],
        'writable': false,
        'waitingUploads': 2,
      },
    ];
  }

  Finder tick(String list) => find.widgetWithText(CheckboxListTile, list);

  bool ticked(WidgetTester tester, String list) =>
      tester.widget<CheckboxListTile>(tick(list)).value!;

  Set<String> target(WidgetTester tester, int n) => tester
      .widget<SegmentedButton<String>>(
        find.byType(SegmentedButton<String>).at(n),
      )
      .selected;

  testWidgets('without an account the page leads to calendar sync', (
    tester,
  ) async {
    await show(tester);

    expect(find.text('Erinnerungs-Synchronisation'), findsOneWidget);
    expect(
      find.text(
        'Noch keine CalDAV-Konten verbunden. Ein Konto verbindest du unter '
        '„Kalender-Synchronisation“.',
      ),
      findsOneWidget,
    );
    expect(find.text('Kalender-Synchronisation'), findsOneWidget);
    expect(find.text('Erinnerungen synchronisieren'), findsNothing);
    expect(app.server.requests, ['GET /calendar/caldav/accounts']);
  });

  testWidgets('an account shows its lists, targets and people', (tester) async {
    connected();
    await show(tester);

    expect(find.text('Radicale'), findsOneWidget);
    expect(
      find.textContaining('Verbunden\nLetzte Synchronisation:'),
      findsOneWidget,
    );
    expect(find.textContaining('1 Erinnerungsliste aktiviert'), findsOne);
    expect(ticked(tester, 'Erledigen'), isFalse);
    expect(ticked(tester, 'Geteilt'), isTrue);
    expect(target(tester, 0), {'tasks'});
    expect(target(tester, 1), {'shopping'});
    // Only a list that goes to tasks has people.
    expect(find.text('Standard-Zuweisung'), findsOneWidget);
    expect(find.text('Keine'), findsOneWidget);
    expect(
      find.text(
        'Nur lesbar: 2 Einträge, die hierher hochgeladen werden sollen, '
        'kommen nicht an',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Apple Erinnerungen'), findsNothing);
    expect(app.server.requests, [
      'GET /calendar/caldav/accounts',
      'GET /family/members',
      'GET /calendar/caldav/reminders/status',
      'GET /calendar/caldav/accounts/4/reminder-lists',
    ]);
  });

  testWidgets('an iCloud account carries the note about Apple', (tester) async {
    connected(url: 'https://caldav.icloud.com/');
    await show(tester);

    expect(find.textContaining('Apple Erinnerungen: Seit iOS 13'), findsOne);
  });

  testWidgets('an account without lists says so', (tester) async {
    connected();
    app.server.caldavReminders[4] = [];
    await show(tester);

    expect(
      find.text(
        'Dieser Server bietet keine Erinnerungslisten an. Lege eine auf dem '
        'Server an und aktualisiere die Suche.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('0 Erinnerungslisten aktiviert'), findsOne);
  });

  testWidgets('a tick holds at once', (tester) async {
    connected();
    await show(tester);
    await tester.tap(tick('Erledigen'));
    await app.settle(tester);

    expect(app.server.caldavChanges, ['PATCH 4 Erledigen enabled=true']);
    expect(find.text('Erinnerungsliste aktiviert'), findsOneWidget);
    expect(ticked(tester, 'Erledigen'), isTrue);
    expect(find.textContaining('2 Erinnerungslisten aktiviert'), findsOne);

    await tester.tap(tick('Geteilt'));
    await app.settle(tester);
    expect(app.server.caldavChanges.last, 'PATCH 4 Geteilt enabled=false');
    expect(find.text('Erinnerungsliste deaktiviert'), findsOneWidget);
    expect(ticked(tester, 'Geteilt'), isFalse);
  });

  testWidgets('a list sent to shopping loses its people', (tester) async {
    connected();
    await show(tester);
    await tapText(tester, 'Einkauf', 0);

    expect(app.server.caldavChanges, ['PATCH 4 Erledigen target=shopping']);
    expect(find.text('Zuordnung aktualisiert'), findsOneWidget);
    expect(target(tester, 0), {'shopping'});
    expect(find.text('Standard-Zuweisung'), findsNothing);

    await tapText(tester, 'Aufgaben', 0);
    expect(app.server.caldavChanges.last, 'PATCH 4 Erledigen target=tasks');
    expect(find.text('Standard-Zuweisung'), findsOneWidget);
  });

  testWidgets('the people of a list are chosen and saved together', (
    tester,
  ) async {
    connected();
    await show(tester);
    await tapText(tester, 'Standard-Zuweisung');

    expect(
      find.text(
        'Neu eingelesene Aufgaben werden automatisch diesen Personen '
        'zugewiesen.',
      ),
      findsOneWidget,
    );
    await tapText(tester, 'Ben');
    await tapText(tester, 'Ada');
    expect(app.server.caldavChanges, isEmpty);
    await tapText(tester, 'Speichern');

    expect(app.server.caldavChanges, ['PATCH 4 Erledigen assignees=2,1']);
    expect(find.text('Zuordnung aktualisiert'), findsOneWidget);
    expect(find.text('Ben, Ada'), findsOneWidget);
  });

  testWidgets('the people dialog sends nothing when left unchanged', (
    tester,
  ) async {
    connected();
    await show(tester);
    await tapText(tester, 'Standard-Zuweisung');
    await tapText(tester, 'Ben');
    await tapText(tester, 'Abbrechen');
    await tapText(tester, 'Standard-Zuweisung');
    await tapText(tester, 'Speichern');

    expect(app.server.caldavChanges, isEmpty);
    expect(find.text('Keine'), findsOneWidget);
  });

  testWidgets('a person gone meanwhile is refused and nothing changes', (
    tester,
  ) async {
    connected();
    await show(tester);
    app.server.members.removeWhere((member) => member['id'] == 2);
    await tapText(tester, 'Standard-Zuweisung');
    await tapText(tester, 'Ben');
    await tapText(tester, 'Speichern');

    expect(
      find.text('Diese Person gibt es nicht mehr. Lade die Seite neu.'),
      findsOneWidget,
    );
    expect(find.text('Keine'), findsOneWidget);
  });

  testWidgets('sync lets the server sync, then tasks and shopping follow', (
    tester,
  ) async {
    connected();
    await show(tester);
    await tapText(tester, 'Erinnerungen synchronisieren');

    expect(app.server.caldavChanges, ['POST reminders sync']);
    expect(find.text('Erinnerungen synchronisiert'), findsOneWidget);
    expect(app.server.requests, contains('GET /tasks'));
  });

  testWidgets('a run with errors says so, and the account names its own', (
    tester,
  ) async {
    connected();
    app.server.caldavRunErrors[4] = {'reason': 'remote_auth_failed'};
    await show(tester);
    // How the calendars ended is not told here.
    expect(find.textContaining('Zuletzt mit Fehlern'), findsNothing);

    app.server.caldavReminderErrors[4] = {
      'reason': 'remote_http_status',
      'params': {'status': 507},
    };
    await tapText(tester, 'Erinnerungen synchronisieren');

    expect(
      find.text('Erinnerungssynchronisation fehlgeschlagen'),
      findsOneWidget,
    );
    expect(find.textContaining('Zuletzt mit Fehlern'), findsOneWidget);
    expect(
      find.text('Der Server hat mit Status 507 geantwortet.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.sync_problem), findsOneWidget);
  });

  testWidgets('where the state cannot be read it is unknown', (tester) async {
    connected();
    app.server.failures.add((
      method: 'GET',
      path: '/calendar/caldav/reminders/status',
      status: 500,
    ));
    await show(tester);
    expect(find.textContaining('Unbekannt'), findsOneWidget);
    expect(
      find.text(
        'Wie der letzte Abgleich ausging, konnte nicht geladen werden.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a server before 2.104 shows the account as before', (
    tester,
  ) async {
    app.server.version = '2.95.0';
    connected();
    await show(tester);
    expect(find.textContaining('Verbunden'), findsOneWidget);
    expect(find.textContaining('Unbekannt'), findsNothing);
  });

  testWidgets('entries left behind by a list that changes its area are '
      'named', (tester) async {
    connected();
    app.server.caldavReleases = 3;
    await show(tester);
    await tapText(tester, 'Einkauf', 0);
    expect(
      find.text(
        'Zuordnung aktualisiert. Die bisherigen Einträge bleiben hier, '
        'werden aber nicht mehr abgeglichen.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('refresh asks the foreign server for its lists anew', (
    tester,
  ) async {
    connected();
    await show(tester);
    await tapText(tester, 'Erinnerungslisten aktualisieren');

    expect(app.server.caldavChanges, ['GET 4 reminders refresh']);
    expect(find.text('Erinnerungslisten aktualisiert'), findsOneWidget);

    app.server.caldavRemote = (reason: 'remote_unreachable', detail: 'timeout');
    await tapText(tester, 'Erinnerungslisten aktualisieren');
    expect(find.text('Verbindung fehlgeschlagen: timeout'), findsOneWidget);
    expect(find.text('Radicale'), findsOneWidget);
  });

  testWidgets('without network a tick stays as it was', (tester) async {
    connected();
    await show(tester);
    app.server.offline = true;
    await tester.tap(tick('Erledigen'));
    await app.settle(tester);

    expect(
      find.text('Das geht nur mit Verbindung zum Server.'),
      findsOneWidget,
    );
    expect(ticked(tester, 'Erledigen'), isFalse);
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
    connected();
    await show(tester);
    app.server.caldavAccounts.clear();
    app.server.caldavReminders.clear();
    await tester.tap(tick('Erledigen'));
    await app.settle(tester);

    expect(find.text('Dieses Konto gibt es nicht mehr.'), findsOneWidget);
    expect(find.text('Radicale'), findsNothing);
  });

  testWidgets('a list the account no longer has says so and goes', (
    tester,
  ) async {
    connected();
    await show(tester);
    app.server.caldavReminders[4]!.removeWhere(
      (list) => list['listName'] == 'Erledigen',
    );
    await tester.tap(tick('Erledigen'));
    await app.settle(tester);

    expect(find.text('Diese Liste gibt es nicht mehr.'), findsOneWidget);
    expect(tick('Erledigen'), findsNothing);
    expect(ticked(tester, 'Geteilt'), isTrue);
  });

  testWidgets('in English', (tester) async {
    connected();
    await show(tester, locale: 'en');

    expect(find.text('Reminder sync'), findsOneWidget);
    expect(find.textContaining('1 reminder list enabled'), findsOne);
    expect(find.text('Sync reminders'), findsOneWidget);
    expect(find.text('Default assignees'), findsOneWidget);
  });
}
