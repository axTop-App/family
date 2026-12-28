import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/share/page_out.dart';
import 'package:yuvomi_mobile/features/admin/invites_screen.dart';
import 'package:yuvomi_mobile/features/admin/members_screen.dart';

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

/// An admin issues invitations by link and revokes them.
void main() {
  late AccountPages app;
  late _Out out;
  String? clipboard;

  setUp(() {
    app = AccountPages();
    out = _Out();
    clipboard = null;
  });

  Future<void> show(WidgetTester tester, [Widget? page]) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    return app.show(tester, page ?? const InvitesScreen(), out: out);
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    final field = find.widgetWithText(TextField, label);
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.pump();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.tap(find.text(text).last);
    await app.settle(tester);
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Map<String, dynamic> invite(int id, {String? name}) => {
    'id': id,
    'display_name': name,
    'username': null,
    'email': null,
    'role': 'member',
    'family_role': 'other',
    'expires_at': DateTime.utc(2026, 12, 18, 12).millisecondsSinceEpoch,
  };

  testWidgets('"Mitglieder" leads to the invitations', (tester) async {
    await show(tester, const MembersScreen());

    await tapText(tester, 'Einladungen');

    expect(find.text('Es ist keine Einladung offen.'), findsOneWidget);
    expect(app.server.requests, contains('GET /auth/invites'));
    await done(tester);
  });

  testWidgets('lists the open invitations with their end', (tester) async {
    app.server.invites.addAll([invite(2, name: 'Gina'), invite(1)]);
    await show(tester);

    expect(find.text('Gina'), findsOneWidget);
    expect(find.text('Offene Einladung'), findsOneWidget);
    expect(
      find.text('Familienmitglied\nGültig bis 18.12.2026'),
      findsNWidgets(2),
    );
    await done(tester);
  });

  testWidgets('a new invitation shows its link to share and copy', (
    tester,
  ) async {
    app.server.inviteExpires = DateTime.utc(
      2026,
      12,
      18,
      12,
    ).millisecondsSinceEpoch;
    await show(tester);

    await tapText(tester, 'Einladung erstellen');
    await type(tester, 'Anzeigename', 'Cleo');
    await tapText(tester, 'Familienmitglied');
    await tapText(tester, 'Kind');
    await tapText(tester, 'Erstellen');

    expect(app.server.inviteChanges, ['POST Cleo restricted']);
    expect(app.server.invites.single['family_role'], 'child');
    expect(find.text('https://yuvomi.test/join?token=token1'), findsOneWidget);

    await tapText(tester, 'Teilen');
    expect(out.shared.single, (
      'https://yuvomi.test/join?token=token1',
      'Einladung zu Yuvomi',
    ));
    await tapText(tester, 'Kopieren');
    expect(clipboard, 'https://yuvomi.test/join?token=token1');
    expect(find.text('Link kopiert.'), findsOneWidget);

    await tapText(tester, 'Fertig');
    expect(find.text('Cleo'), findsOneWidget);
    expect(find.text('Kind\nGültig bis 18.12.2026'), findsOneWidget);
    await done(tester);
  });

  testWidgets('starting rights, admin and email go along, and the page says '
      'when no mail went out', (tester) async {
    await show(tester);

    await tapText(tester, 'Einladung erstellen');
    await tapText(tester, 'Ohne persönliche Bereiche');
    await tapText(tester, 'Wie das Rollenprofil');
    await type(tester, 'E-Mail (optional)', 'gina@example.org');
    await tapText(tester, 'Einladung per E-Mail senden');
    await tapText(tester, 'Admin');
    await tapText(tester, 'Erstellen');

    final made = app.server.invites.single;
    expect(app.server.inviteChanges, ['POST - role']);
    expect(made['email'], 'gina@example.org');
    expect(made['role'], 'admin');
    expect(
      find.text(
        'Es ist kein E-Mail-Versand eingerichtet. Gib den Link selbst weiter.',
      ),
      findsOneWidget,
    );
    await done(tester);
  });

  testWidgets('a user name that does not fit or is taken is said at the '
      'field', (tester) async {
    await show(tester);
    await tapText(tester, 'Einladung erstellen');

    await type(tester, 'Benutzername', 'b');
    await tapText(tester, 'Erstellen');
    expect(app.server.inviteChanges, isEmpty);
    expect(find.textContaining('3 bis 64 Zeichen'), findsWidgets);

    await type(tester, 'Benutzername', 'ben');
    await tapText(tester, 'Erstellen');
    expect(
      find.text('Diesen Benutzernamen hat schon ein anderes Konto.'),
      findsOneWidget,
    );
    expect(find.text('Einladungslink'), findsNothing);
    await done(tester);
  });

  testWidgets('revoking asks first and takes the invitation away', (
    tester,
  ) async {
    app.server.invites.add(invite(4, name: 'Gina'));
    await show(tester);

    await tester.tap(find.byTooltip('Widerrufen'));
    await app.settle(tester);
    expect(find.text('Diese Einladung widerrufen?'), findsOneWidget);
    await tapText(tester, 'Widerrufen');

    expect(app.server.inviteChanges, ['DELETE 4']);
    expect(find.text('Gina'), findsNothing);
    expect(find.text('Die Einladung wurde widerrufen.'), findsOneWidget);
    await done(tester);
  });

  testWidgets('without a connection the page offers to try again', (
    tester,
  ) async {
    app.server.invites.add(invite(1, name: 'Gina'));
    await show(tester, const MembersScreen());
    app.server.offline = true;
    await tapText(tester, 'Einladungen');

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    app.server.offline = false;
    await tapText(tester, 'Erneut versuchen');
    expect(find.text('Gina'), findsOneWidget);
    await done(tester);
  });

  testWidgets('without a connection the form keeps what was entered', (
    tester,
  ) async {
    await show(tester);
    await tapText(tester, 'Einladung erstellen');
    await type(tester, 'Anzeigename', 'Cleo');
    app.server.offline = true;

    await tapText(tester, 'Erstellen');

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(find.text('Cleo'), findsOneWidget);
    expect(app.server.invites, isEmpty);
    await done(tester);
  });
}
