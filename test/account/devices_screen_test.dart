import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/widgets/svg_squares.dart';
import 'package:yuvomi_mobile/features/more/devices_screen.dart';

import 'account_pages.dart';

/// What the page of the signed-in devices shows and does.
void main() {
  late AccountPages app;
  late DateTime now;

  setUp(() {
    app = AccountPages();
    now = DateTime(2026, 12, 11, 8);
  });

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, DevicesScreen(now: () => now), locale: locale);

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label).last);
    await tester.tap(find.text(label).last);
    await app.settle(tester);
  }

  /// Lets [seconds] pass for the page and the server's answers.
  Future<void> pass(WidgetTester tester, int seconds) async {
    now = now.add(Duration(seconds: seconds));
    await tester.pump(Duration(seconds: seconds));
    await app.settle(tester);
  }

  testWidgets('lists the devices, this one marked', (tester) async {
    await show(tester);

    expect(find.text('Angemeldete Geräte'), findsOneWidget);
    expect(find.text('Pixel'), findsOneWidget);
    expect(find.textContaining('Dieses Gerät · Android'), findsOneWidget);
    expect(find.text('Tablet'), findsOneWidget);
    expect(find.textContaining('Zuletzt benutzt: '), findsNWidgets(2));
    // Only the other one has a button; this one signs out on "Mehr".
    expect(find.text('Abmelden'), findsOneWidget);
  });

  testWidgets('a device never used says so', (tester) async {
    app.server.otherDevices.first.remove('last_used_at');
    await show(tester);

    expect(find.textContaining('Noch nicht benutzt'), findsOneWidget);
  });

  testWidgets('signs another device out after asking', (tester) async {
    await show(tester);

    await tap(tester, 'Abmelden');
    expect(find.text('„Tablet“ abmelden?'), findsOneWidget);
    await tap(tester, 'Abbrechen');
    expect(app.server.otherDevices, hasLength(1));

    await tap(tester, 'Abmelden');
    await tap(tester, 'Abmelden');

    expect(app.server.otherDevices, isEmpty);
    expect(find.text('Tablet'), findsNothing);
    expect(find.text('„Tablet“ ist abgemeldet.'), findsOneWidget);
  });

  testWidgets('without a connection it says so and tries again', (
    tester,
  ) async {
    app.server.failures.add((
      method: 'GET',
      path: '/auth/devices',
      status: 503,
    ));
    await show(tester);

    expect(
      find.text('Das geht nur mit Verbindung zum Server.'),
      findsOneWidget,
    );
    await tap(tester, 'Erneut versuchen');
    expect(find.text('Tablet'), findsOneWidget);
  });

  testWidgets('a pairing code shows QR, code and how long it holds', (
    tester,
  ) async {
    await show(tester);

    await tap(tester, 'Gerät koppeln');

    expect(app.server.bodies['POST /auth/devices/pair'], {
      'server': 'https://yuvomi.test',
    });
    expect(find.byType(SvgSquaresView), findsOneWidget);
    expect(find.text('PAIR1 XXXXX'), findsOneWidget);
    expect(find.text('Gilt bis 08:05, nur einmal.'), findsOneWidget);
    expect(find.textContaining('Zeige ihn niemandem'), findsOneWidget);
    expect(find.text('Neuer Code'), findsOneWidget);
  });

  testWidgets('names a device that joins while the code holds', (tester) async {
    await show(tester);
    await tap(tester, 'Gerät koppeln');

    app.server.otherDevices.add({
      'id': 12,
      'name': 'iPhone von Ada',
      'platform': 'ios',
      'last_used_at': null,
    });
    await pass(tester, 4);

    expect(
      find.textContaining('„iPhone von Ada“ (iOS) hat sich gerade angemeldet'),
      findsOneWidget,
    );
    expect(find.text('iPhone von Ada'), findsOneWidget);
    expect(find.text('PAIR1 XXXXX'), findsOneWidget);
  });

  testWidgets('a failed reload is said above the list until a read works', (
    tester,
  ) async {
    await show(tester);
    await tap(tester, 'Gerät koppeln');
    app.server.failures.add((
      method: 'GET',
      path: '/auth/devices',
      status: 503,
    ));

    await tester.fling(find.byType(ListView), const Offset(0, 500), 1000);
    await app.settle(tester);
    expect(
      find.text('Das geht nur mit Verbindung zum Server.'),
      findsOneWidget,
    );
    expect(find.text('Tablet'), findsOneWidget);

    await pass(tester, 4);
    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsNothing);
  });

  testWidgets('a failed look while the code holds stays silent', (
    tester,
  ) async {
    await show(tester);
    await tap(tester, 'Gerät koppeln');
    app.server.failures.add((
      method: 'GET',
      path: '/auth/devices',
      status: 503,
    ));

    await pass(tester, 4);

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsNothing);
    expect(find.text('PAIR1 XXXXX'), findsOneWidget);
  });

  testWidgets('the code runs out after five minutes', (tester) async {
    await show(tester);
    await tap(tester, 'Gerät koppeln');

    for (var i = 0; i < 75; i++) {
      await pass(tester, 4);
    }

    expect(find.text('PAIR1 XXXXX'), findsNothing);
    expect(find.textContaining('Der Code ist abgelaufen'), findsOneWidget);
    final looks = app.server.requests
        .where((r) => r == 'GET /auth/devices')
        .length;
    await pass(tester, 20);
    expect(
      app.server.requests.where((r) => r == 'GET /auth/devices').length,
      looks,
    );

    await tap(tester, 'Neuer Code');
    expect(find.text('PAIR2 XXXXX'), findsOneWidget);
    expect(find.textContaining('Der Code ist abgelaufen'), findsNothing);
  });

  testWidgets('pairing needs the administration signed in', (tester) async {
    await show(tester);
    await app.unlock.forget();
    await app.settle(tester);

    expect(find.textContaining('melde zuerst die Verwaltung an'), findsOne);
    final pair = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Gerät koppeln').last,
        matching: find.byType(FilledButton),
      ),
    );
    expect(pair.onPressed, isNull);
  });

  testWidgets('only a member of the household may pair', (tester) async {
    app.server.notMember = true;
    await show(tester);

    await tap(tester, 'Gerät koppeln');

    expect(
      find.text('Nur Haushaltsmitglieder können ein Gerät anmelden.'),
      findsOneWidget,
    );
  });

  testWidgets('a device the server no longer knows goes to the sign-in', (
    tester,
  ) async {
    app.server.credential = 'ended-elsewhere';
    await show(tester);

    expect(app.container.read(authProvider).value, isNull);
  });

  testWidgets('in English', (tester) async {
    await show(tester, locale: 'en');

    expect(find.text('Signed-in devices'), findsOneWidget);
    expect(find.textContaining('This device · Android'), findsOneWidget);
    await tap(tester, 'Pair a device');
    expect(find.text('Valid until 08:05, once only.'), findsOneWidget);
  });
}
