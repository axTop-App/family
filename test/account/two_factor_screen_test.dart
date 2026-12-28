import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/share/page_out.dart';
import 'package:yuvomi_mobile/core/widgets/svg_squares.dart';
import 'package:yuvomi_mobile/features/admin/two_factor_screen.dart';

import 'account_pages.dart';

class _Out implements PageOut {
  final shared = <(String, String)>[];

  @override
  Future<OutOutcome> shareText(String text, {String subject = ''}) async {
    shared.add((text, subject));
    return OutOutcome.done;
  }

  @override
  Future<OutOutcome> printHtml(String html, {required String name}) async =>
      OutOutcome.done;
}

/// What the page of the second factor shows and does.
void main() {
  late AccountPages app;
  late List<Uri> opened;
  late bool appThere;
  late _Out out;
  String? clipboard;

  setUp(() {
    app = AccountPages();
    opened = [];
    appThere = true;
    out = _Out();
    clipboard = null;
  });

  TwoFactorScreen page() => TwoFactorScreen(
    openAuthenticator: (link) async {
      opened.add(link);
      return appThere;
    },
  );

  Future<void> show(WidgetTester tester, {String locale = 'de'}) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    await app.show(tester, page(), locale: locale, out: out);
  }

  Finder button(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
  );

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label).last);
    await tester.tap(find.text(label).last);
    await app.settle(tester);
  }

  /// The second factor switched on at the server after the administration
  /// signed in, and the page opened anew.
  Future<void> showOn(WidgetTester tester) async {
    await show(tester);
    app.server
      ..secondFactor = true
      ..recoveryCodes = ['OLD-1', 'OLD-2', 'OLD-3'];
    await tester.tap(find.byTooltip('Zurück'));
    await app.settle(tester);
    await tester.tap(find.text('open'));
    await app.settle(tester);
  }

  Future<void> setUpWith(WidgetTester tester) async {
    await show(tester);
    await tap(tester, 'Einrichten');
  }

  Future<void> enterCode(WidgetTester tester, String code) async {
    await tester.enterText(find.widgetWithText(TextField, 'Code'), code);
    await tester.pump();
    await tap(tester, 'Einschalten');
  }

  testWidgets('off, it explains and offers the setup', (tester) async {
    await show(tester);

    expect(find.text('Zweiter Faktor'), findsOneWidget);
    expect(find.textContaining('Authenticator-App'), findsOneWidget);
    expect(button('Einrichten'), findsOneWidget);
    expect(find.textContaining('verlangt'), findsNothing);
  });

  testWidgets('off while the household requires it, it says so', (
    tester,
  ) async {
    app.server.twoFactorRequired = true;
    await show(tester);

    expect(
      find.text(
        'Dieser Haushalt verlangt die Zwei-Faktor-Anmeldung. Richte sie ein.',
      ),
      findsOneWidget,
    );
    expect(button('Einrichten'), findsOneWidget);
  });

  testWidgets('the setup offers the link, the QR code and the key', (
    tester,
  ) async {
    await setUpWith(tester);

    expect(app.server.twoFactorPending, isTrue);
    expect(find.byType(SvgSquaresView), findsOneWidget);
    expect(
      find.text('JBSW Y3DP EHPK 3PXP JBSW Y3DP EHPK 3PXP'),
      findsOneWidget,
    );

    await tap(tester, 'In Authenticator-App öffnen');
    expect(opened.single.scheme, 'otpauth');
    expect(find.textContaining('Keine App auf diesem Gerät'), findsNothing);

    appThere = false;
    await tap(tester, 'In Authenticator-App öffnen');
    expect(find.textContaining('Keine App auf diesem Gerät'), findsOneWidget);

    await tester.tap(find.byTooltip('Schlüssel kopieren'));
    await app.settle(tester);
    expect(clipboard, 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP');
  });

  testWidgets('a missing or wrong code is said at the field', (tester) async {
    await setUpWith(tester);

    await enterCode(tester, '');
    expect(find.text('Gib den Code ein.'), findsOneWidget);
    expect(app.server.requests, isNot(contains('POST /auth/2fa/enable')));

    await enterCode(tester, '000000');
    expect(find.text('Der Code stimmt nicht.'), findsOneWidget);
    expect(app.server.secondFactor, isFalse);
  });

  testWidgets('switched on, it shows the codes once and the device stays '
      'signed in', (tester) async {
    await setUpWith(tester);
    final old = app.server.credential;

    await enterCode(tester, '123456');

    expect(app.server.secondFactor, isTrue);
    expect(find.text('Der zweite Faktor ist eingeschaltet.'), findsOneWidget);
    for (final code in app.server.recoveryCodes) {
      expect(find.text(code), findsOneWidget);
    }
    expect(app.server.credential, isNot(old));
    expect(
      app.container.read(authProvider).value!.credential,
      app.server.credential,
    );

    await tap(tester, 'Kopieren');
    expect(clipboard, app.server.recoveryCodes.join('\n'));
    await tap(tester, 'Teilen');
    expect(out.shared.single.$1, app.server.recoveryCodes.join('\n'));
    expect(out.shared.single.$2, 'Yuvomi: Wiederherstellungscodes');

    // Leaving asks first.
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    expect(find.text('Codes gesichert?'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(find.text('Der zweite Faktor ist eingeschaltet.'), findsOneWidget);

    await tap(tester, 'Fertig');
    expect(find.text('Eingeschaltet'), findsOneWidget);
    expect(find.text('Noch 10 Wiederherstellungscodes'), findsOneWidget);
    expect(app.left, isFalse);
  });

  testWidgets('where the device could not sign in anew, the codes come '
      'first, then the sign-in', (tester) async {
    await setUpWith(tester);
    app.server.dropped.add((method: 'POST', path: '/auth/devices'));

    await enterCode(tester, '123456');

    expect(find.text(app.server.recoveryCodes.first), findsOneWidget);
    await tap(tester, 'Fertig');
    expect(find.textContaining('konnte sich nicht neu anmelden'), findsOne);
    await tap(tester, 'Zur Anmeldung');

    expect(app.container.read(authProvider).value, isNull);
  });

  testWidgets('on, it gets new codes and switches off with a code', (
    tester,
  ) async {
    await showOn(tester);

    expect(find.text('Eingeschaltet'), findsOneWidget);
    expect(find.text('Noch 3 Wiederherstellungscodes'), findsOneWidget);

    await tap(tester, 'Neue Wiederherstellungscodes');
    await tester.enterText(find.byType(TextField), 'OLD-1');
    await tap(tester, 'Erneuern');

    expect(app.server.bodies['POST /auth/2fa/recovery-codes'], {
      'code': 'OLD-1',
    });
    expect(find.text('Neue Wiederherstellungscodes'), findsOneWidget);
    expect(find.text(app.server.recoveryCodes.last), findsOneWidget);
    await tap(tester, 'Fertig');

    await tap(tester, 'Abschalten');
    await tester.enterText(find.byType(TextField), 'falsch');
    await tap(tester, 'Abschalten');
    expect(find.text('Der Code stimmt nicht.'), findsOneWidget);
    expect(app.server.secondFactor, isTrue);

    await tap(tester, 'Abschalten');
    await tester.enterText(find.byType(TextField), '123456');
    await tap(tester, 'Abschalten');

    expect(app.server.secondFactor, isFalse);
    expect(find.text('Zweiter Faktor abgeschaltet.'), findsOneWidget);
    expect(button('Einrichten'), findsOneWidget);
  });

  testWidgets('a code dialog given up sends nothing', (tester) async {
    await showOn(tester);

    await tap(tester, 'Abschalten');
    await tap(tester, 'Abbrechen');

    expect(app.server.requests, isNot(contains('POST /auth/2fa/disable')));
    expect(app.server.secondFactor, isTrue);
  });

  testWidgets('where the household wants it, it cannot be switched off', (
    tester,
  ) async {
    app.server.twoFactorRequired = true;
    await showOn(tester);

    final off = tester.widget<TextButton>(button('Abschalten'));
    expect(off.onPressed, isNull);
    expect(find.textContaining('Der Haushalt verlangt'), findsOneWidget);
  });

  testWidgets('too many tries are said as such', (tester) async {
    await showOn(tester);
    app.server.failures.add((
      method: 'POST',
      path: '/auth/2fa/disable',
      status: 429,
    ));

    await tap(tester, 'Abschalten');
    await tester.enterText(find.byType(TextField), '123456');
    await tap(tester, 'Abschalten');

    expect(
      find.text('Zu viele Versuche. Bitte warte eine Minute.'),
      findsOneWidget,
    );
  });

  testWidgets('a stand that changed is read again', (tester) async {
    await setUpWith(tester);
    // Switched on elsewhere meanwhile.
    app.server
      ..twoFactorPending = false
      ..secondFactor = true;

    await enterCode(tester, '123456');

    expect(find.textContaining('hat sich inzwischen geändert'), findsOne);
    expect(find.text('Eingeschaltet'), findsOneWidget);
  });

  testWidgets('without a connection it says so', (tester) async {
    await show(tester);
    app.server.offline = true;

    await tap(tester, 'Einrichten');

    expect(
      find.text('Das geht nur mit Verbindung zum Server.'),
      findsOneWidget,
    );
    expect(button('Einrichten'), findsOneWidget);
  });

  testWidgets('in English', (tester) async {
    await show(tester, locale: 'en');

    expect(find.text('Second factor'), findsOneWidget);
    await tap(tester, 'Set up');
    expect(find.text('Open in authenticator app'), findsOneWidget);
    expect(find.text('Switch on'), findsOneWidget);
  });
}
