import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/calendar_sync_screen.dart';

import 'account_pages.dart';

/// An admin chooses who the events of each calendar belong to and fills
/// that in on the events already brought in.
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

  /// An account with "Familie" (Ben, Ada) and "Arbeit" (no one); the server
  /// lists them by name.
  void connected() {
    app.server.caldavAccounts.add({
      'id': 4,
      'name': 'Radicale',
      'caldavUrl': 'https://dav.example/',
      'username': 'anna',
      'createdAt': '2026-12-12T08:00:00Z',
      'lastSync': '2026-12-12T08:05:00Z',
      'eventCount': 2,
    });
    app.server.caldavCalendars[4] = [
      {
        'calendarUrl': 'https://dav.example/anna/familie/',
        'calendarName': 'Familie',
        'enabled': true,
        'eventCount': 1,
        'default_assignee_user_ids': [2, 1],
      },
      {
        'calendarUrl': 'https://dav.example/anna/arbeit/',
        'calendarName': 'Arbeit',
        'enabled': true,
        'eventCount': 1,
        'default_assignee_user_ids': <int>[],
      },
    ];
  }

  Map<String, dynamic> moved(
    int id,
    String title,
    String calendar,
    List<int> from,
    List<String> fromNames,
    List<int> to,
    List<String> toNames,
  ) => {
    'event_id': id,
    'title': title,
    'start_datetime': '2026-12-15T17:00:00Z',
    'all_day': 0,
    'calendar_name': calendar,
    'from_user_ids': from,
    'from_names': fromNames,
    'to_user_ids': to,
    'to_names': toNames,
  };

  void twoMoved() => app.server.backfillMoved.addAll([
    moved(5, 'Elterncafe', 'Familie', [2], ['Ben'], [1], ['Ada']),
    moved(6, 'Teammeeting', 'Arbeit', [1], ['Ada'], [2], ['Ben']),
  ]);

  const apply = 'Auf bestehende Termine anwenden';

  testWidgets('each calendar names its people', (tester) async {
    connected();
    await show(tester);

    expect(find.text('Standard-Zuweisung'), findsNWidgets(2));
    expect(find.text('Ben, Ada'), findsOneWidget);
    expect(find.text('Keine'), findsOneWidget);
    expect(find.text('Zuweisung nachtragen'), findsOneWidget);
  });

  testWidgets('people are chosen in order and saved together', (tester) async {
    connected();
    await show(tester);
    await tapText(tester, 'Standard-Zuweisung', 0);

    expect(
      find.text(
        'Neu synchronisierte Termine werden automatisch diesen Personen '
        'zugewiesen. Die erste bestimmt die Farbe.',
      ),
      findsOneWidget,
    );
    await tapText(tester, 'Ada');
    await tapText(tester, 'Ben');
    await tapText(tester, 'Speichern');

    expect(app.server.caldavChanges, ['PATCH people Arbeit 1,2']);
    expect(find.text('Zuordnung aktualisiert'), findsOneWidget);
    expect(find.text('Ada, Ben'), findsOneWidget);
  });

  testWidgets('the same people in the same order send nothing', (tester) async {
    connected();
    await show(tester);
    await tapText(tester, 'Standard-Zuweisung', 1);
    await tapText(tester, 'Speichern');

    expect(app.server.caldavChanges, isEmpty);
    expect(find.text('Ben, Ada'), findsOneWidget);
  });

  testWidgets('nothing to fill in is said', (tester) async {
    connected();
    await show(tester);
    await tapText(tester, apply);

    expect(
      find.text(
        'Es gibt keine Termine, auf die eine Standard-Zuweisung anzuwenden '
        'ist.',
      ),
      findsOneWidget,
    );
    expect(app.server.caldavChanges, ['GET backfill']);
  });

  testWidgets('events without anyone are filled in after asking', (
    tester,
  ) async {
    connected();
    app.server.backfillCount = 2;
    await show(tester);
    await tapText(tester, apply);

    expect(find.text('2 Termine ohne Zuweisung zuweisen?'), findsOneWidget);
    expect(
      find.textContaining('Zurücknehmen lässt es sich nur Termin für Termin.'),
      findsOneWidget,
    );
    await tapText(tester, 'Zuweisen');

    expect(app.server.caldavChanges, ['GET backfill', 'POST backfill 2']);
    expect(find.text('2 Termine zugewiesen.'), findsOneWidget);
    expect(app.server.requests, contains('GET /tasks'));
  });

  testWidgets('cancelling the question writes nothing', (tester) async {
    connected();
    app.server.backfillCount = 1;
    await show(tester);
    await tapText(tester, apply);
    expect(find.text('1 Termin ohne Zuweisung zuweisen?'), findsOneWidget);
    await tapText(tester, 'Abbrechen');

    expect(app.server.caldavChanges, ['GET backfill']);
  });

  testWidgets('moved events are listed and only the chosen ones move', (
    tester,
  ) async {
    connected();
    app.server.backfillCount = 1;
    twoMoved();
    await show(tester);
    await tapText(tester, apply);

    expect(find.text('1 Termin ohne Zuweisung'), findsOneWidget);
    expect(
      find.text('Termine mit der Standard-Zuweisung eines anderen Kalenders'),
      findsOneWidget,
    );
    expect(find.textContaining('Von Ben zu Ada'), findsOneWidget);
    expect(find.textContaining('Von Ada zu Ben'), findsOneWidget);
    expect(find.textContaining('Termine 1 bis'), findsNothing);
    await tapText(tester, 'Teammeeting');
    await tapText(tester, 'Zuweisen');

    expect(app.server.caldavChanges.last, 'POST backfill 1 5');
    expect(find.text('2 Termine zugewiesen.'), findsOneWidget);
    expect(app.server.backfillMoved.single['title'], 'Teammeeting');
  });

  testWidgets('with nothing chosen and nothing to fill, assign is off', (
    tester,
  ) async {
    connected();
    twoMoved();
    await show(tester);
    await tapText(tester, apply);
    await tapText(tester, 'Alle auswählen');

    final assign = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Zuweisen'),
    );
    expect(assign.onPressed, isNull);
    await tapText(tester, 'Alle auswählen');
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Zuweisen'))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('a long list comes a page at a time', (tester) async {
    connected();
    twoMoved();
    app.server.backfillPageSize = 1;
    await show(tester);
    await tapText(tester, apply);

    expect(find.textContaining('Termine 1 bis 1 von 2.'), findsOneWidget);
    expect(find.text('Elterncafe'), findsOneWidget);
    await tapText(tester, 'Nächste anzeigen');

    expect(app.server.caldavChanges, ['GET backfill', 'GET backfill after-1']);
    expect(find.textContaining('Termine 2 bis 2 von 2.'), findsOneWidget);
    expect(find.text('Teammeeting'), findsOneWidget);
    await tapText(tester, 'Zuweisen');

    expect(app.server.caldavChanges.last, 'POST backfill 0 6');
    expect(find.text('1 Termin zugewiesen.'), findsOneWidget);
  });

  testWidgets('events changed since counting are said, nothing is written', (
    tester,
  ) async {
    connected();
    app.server.backfillCount = 2;
    await show(tester);
    await tapText(tester, apply);
    app.server.backfillVersion++;
    await tapText(tester, 'Zuweisen');

    expect(
      find.text(
        'Seit der Zählung haben sich Termine geändert. Bitte noch einmal '
        'anwenden.',
      ),
      findsOneWidget,
    );
    expect(app.server.backfillCount, 2);
  });

  testWidgets('without network filling in says so', (tester) async {
    connected();
    app.server.backfillCount = 2;
    await show(tester);
    app.server.offline = true;
    await tapText(tester, apply);

    expect(
      find.text('Das geht nur mit Verbindung zum Server.'),
      findsOneWidget,
    );
    expect(find.text('2 Termine ohne Zuweisung zuweisen?'), findsNothing);
  });

  testWidgets('in English', (tester) async {
    connected();
    await show(tester, locale: 'en');

    expect(find.text('Default assignees'), findsNWidgets(2));
    expect(find.text('Fill in assignments'), findsOneWidget);
    expect(find.text('Apply to existing appointments'), findsOneWidget);
  });
}
