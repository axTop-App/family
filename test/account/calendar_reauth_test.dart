import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_screen.dart';

import 'account_pages.dart';

/// An admin learns in the calendar that a sign-in outside has run out.
void main() {
  setUpAll(initializeDateFormatting);

  final notice = find.byKey(const ValueKey('calendar reauth'));

  AccountPages pages({String role = 'admin'}) {
    final app = AccountPages(modules: {'calendar': 'write'}, role: role);
    app.server
      ..googleMissing = []
      ..googleConnected = true
      ..googleReauth = true;
    return app;
  }

  Future<void> show(WidgetTester tester, AccountPages app) => app.show(
    tester,
    const CalendarScreen(),
    signedOut: true,
    routes: {
      '/more/admin/calendar-sync': (_, _) =>
          Scaffold(appBar: AppBar(), body: const Text('Synchronisation')),
    },
  );

  testWidgets('names who refuses and leads to the page; renewed, it goes', (
    tester,
  ) async {
    final app = pages()..server.connectOutlook(reauth: true);
    await show(tester, app);

    expect(notice, findsOneWidget);
    expect(
      find.text(
        'Google Calendar, Outlook: Anmeldung abgelaufen. Bis zum neuen '
        'Verbinden wird nicht synchronisiert.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Neu verbinden'));
    await app.settle(tester);
    expect(find.text('Synchronisation'), findsOneWidget);

    app.server
      ..googleReauth = false
      ..outlookAccounts.single['needsReauth'] = false;
    await tester.tap(find.byType(BackButton));
    await app.settle(tester);
    expect(notice, findsNothing);
  });

  testWidgets('"later" puts it away', (tester) async {
    final app = pages();
    await show(tester, app);
    await tester.tap(find.text('Später'));
    await app.settle(tester);
    expect(notice, findsNothing);
  });

  testWidgets('a member is neither told nor is anything asked', (tester) async {
    final app = pages(role: 'member');
    await show(tester, app);
    expect(notice, findsNothing);
    expect(app.server.requests.where((r) => r.contains('status')), isEmpty);
  });

  testWidgets('a valid sign-in, one taken away and no connection say nothing', (
    tester,
  ) async {
    final app = pages()..server.googleReauth = false;
    await show(tester, app);
    expect(notice, findsNothing);

    app.server
      ..googleReauth = true
      ..googleConnected = false;
    await tester.tap(find.byType(BackButton));
    await app.settle(tester);
    await tester.tap(find.text('open'));
    await app.settle(tester);
    expect(notice, findsNothing);

    app.server
      ..googleConnected = true
      ..offline = true;
    await tester.tap(find.byType(BackButton));
    await app.settle(tester);
    await tester.tap(find.text('open'));
    await app.settle(tester);
    expect(notice, findsNothing);
  });
}
