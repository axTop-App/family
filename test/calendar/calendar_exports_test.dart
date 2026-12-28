import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_exports_screen.dart';
import 'package:yuvomi_mobile/features/calendar/own_calendars_screen.dart';
import 'package:yuvomi_mobile/features/more/feed_links_screen.dart';

import '../account/account_pages.dart';

/// An admin exports the household's own calendars as links, with the
/// administration, as the web app does in "Kalender verwalten".
void main() {
  late AccountPages app;
  late List<String> copied;
  late List<Uri> subscribed;

  setUp(() {
    app = AccountPages();
    copied = [];
    subscribed = [];
    app.server.localCalendars.add({
      'id': 2,
      'name': 'Familie',
      'color': '#EA580C',
      'is_default': false,
      'sort_order': 1,
    });
  });

  Future<void> show(WidgetTester tester, [Widget? page]) => app.show(
    tester,
    page ?? const CalendarExportsScreen(),
    overrides: [
      feedCopierProvider.overrideWithValue((url) async => copied.add(url)),
      feedSubscriberProvider.overrideWithValue((uri) async {
        subscribed.add(uri);
        return true;
      }),
    ],
  );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await app.settle(tester);
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Finder byKey(String key) => find.byKey(ValueKey(key));

  bool switchOf(WidgetTester tester, int id) =>
      tester.widget<SwitchListTile>(byKey('export switch $id')).value;

  testWidgets('"Kalender verwalten" leads to the exports', (tester) async {
    await show(tester, const OwnCalendarsScreen());

    await tap(tester, byKey('calendar exports'));

    expect(find.text('Kalender exportieren'), findsOneWidget);
    expect(find.text('Familie'), findsOneWidget);
    expect(app.server.requests, contains('GET /calendar/calendars'));
    await done(tester);
  });

  testWidgets('an export switched on shows its link to copy and subscribe', (
    tester,
  ) async {
    await show(tester);
    expect(switchOf(tester, 2), isFalse);
    expect(byKey('export url 2'), findsNothing);

    await tap(tester, byKey('export switch 2'));

    expect(app.server.calendarFeedChanges, ['POST 2']);
    expect(switchOf(tester, 2), isTrue);
    expect(switchOf(tester, 1), isFalse);
    expect(byKey('export url 2'), findsOneWidget);

    await tap(tester, find.text('Exportlink kopieren'));
    expect(copied, ['https://yuvomi.test/feed/calendar/feed1.ics']);
    expect(find.text('Exportlink kopiert'), findsOneWidget);

    await tap(tester, find.text('In Kalender-App abonnieren'));
    expect(subscribed, [
      Uri.parse('webcal://yuvomi.test/feed/calendar/feed1.ics'),
    ]);
    await done(tester);
  });

  testWidgets('an export that is on shows when the page opens', (tester) async {
    app.server.calendarFeedTokens[1] = 'old';
    await show(tester);

    expect(switchOf(tester, 1), isTrue);
    expect(switchOf(tester, 2), isFalse);
    await done(tester);
  });

  testWidgets('switching off asks first', (tester) async {
    app.server.calendarFeedTokens[2] = 'old';
    await show(tester);

    await tap(tester, byKey('export switch 2'));
    expect(
      find.text(
        'Feed deaktivieren? Bestehende Abos erhalten keine Updates '
        'mehr.',
      ),
      findsOneWidget,
    );
    await tap(tester, find.text('Abbrechen'));
    expect(app.server.calendarFeedChanges, isEmpty);
    expect(switchOf(tester, 2), isTrue);

    await tap(tester, byKey('export switch 2'));
    await tap(tester, find.text('Feed deaktivieren'));
    expect(app.server.calendarFeedChanges, ['DELETE 2']);
    expect(switchOf(tester, 2), isFalse);
    expect(byKey('export url 2'), findsNothing);
    await done(tester);
  });

  testWidgets('a new link replaces the old one after asking', (tester) async {
    app.server.calendarFeedTokens[2] = 'old';
    await show(tester);
    await tap(tester, find.text('Exportlink kopieren'));
    expect(copied.single, 'https://yuvomi.test/feed/calendar/old.ics');

    await tap(tester, find.text('Neuen Link erzeugen'));
    await tap(tester, find.text('Neuen Link erzeugen').last);

    expect(app.server.calendarFeedChanges, ['POST 2']);
    expect(find.text('Neuer Link erzeugt'), findsOneWidget);
    await tap(tester, find.text('Exportlink kopieren'));
    expect(copied.last, 'https://yuvomi.test/feed/calendar/feed1.ics');
    await done(tester);
  });

  testWidgets('a calendar deleted meanwhile is said and the list read again', (
    tester,
  ) async {
    await show(tester);
    app.server.localCalendars.removeWhere((c) => c['id'] == 2);

    await tap(tester, byKey('export switch 2'));

    expect(find.text('Diesen Kalender gibt es nicht mehr.'), findsOneWidget);
    expect(find.text('Familie'), findsNothing);
    await done(tester);
  });

  testWidgets('without a connection the switch stays and says why', (
    tester,
  ) async {
    await show(tester);
    app.server.offline = true;
    await tap(tester, byKey('export switch 2'));
    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(switchOf(tester, 2), isFalse);

    app.server.offline = false;
    await tap(tester, byKey('export switch 2'));
    expect(switchOf(tester, 2), isTrue);
    await done(tester);
  });

  testWidgets('a member\'s administration gets no exports', (tester) async {
    app.server.role = 'member';
    await show(tester);

    expect(
      find.text(
        'Kalender exportieren kann nur ein Admin. Deine Verwaltung hat keine '
        'Admin-Rechte.',
      ),
      findsOneWidget,
    );
    expect(byKey('export switch 2'), findsNothing);
    expect(app.server.calendarFeedChanges, isEmpty);
    await done(tester);
  });

  testWidgets('"Kalender verwalten" offers no exports to a member\'s open '
      'administration', (tester) async {
    app.server.role = 'member';
    await show(tester, const OwnCalendarsScreen());

    expect(app.admin.stage, AdminStage.open);
    expect(app.admin.admin, isFalse);
    expect(byKey('calendar exports'), findsNothing);
    await done(tester);
  });
}
