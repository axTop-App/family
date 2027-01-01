import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/members/member_admin.dart';
import 'package:yuvomi_mobile/core/widgets/square_photo_flow.dart';
import 'package:yuvomi_mobile/features/admin/members_screen.dart';

import 'account_pages.dart';

/// An admin files, changes and removes the accounts of the household.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester) =>
      app.show(tester, const MembersScreen());

  /// Types [text] into the field labelled [label].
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

  /// The member circles read a stream of the database: the page goes
  /// before the test ends.
  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Speichern'));
    await app.settle(tester);
  }

  testWidgets('lists the accounts, the own one with "Ich"', (tester) async {
    await show(tester);

    expect(find.text('Mitglieder'), findsOneWidget);
    expect(find.text('Ada · Ich'), findsOneWidget);
    expect(find.text('ada · Familienmitglied · Admin'), findsOneWidget);
    expect(find.text('ben · Familienmitglied'), findsOneWidget);
    await done(tester);
  });

  testWidgets('a new member is filed with the administration and the '
      'device reads the members anew', (tester) async {
    await show(tester);

    await tapText(tester, 'Mitglied hinzufügen');
    expect(find.text('Neues Mitglied'), findsOneWidget);
    await type(tester, 'Anzeigename', 'Cleo');
    await type(tester, 'Benutzername', 'cleo');
    await type(tester, 'Passwort', 'cleo-passwort-1');
    await tapText(tester, 'Familienmitglied');
    await tapText(tester, 'Kind');
    await save(tester);

    expect(app.server.accountChanges, ['POST cleo']);
    final cleo = app.server.accounts.last;
    expect(cleo['family_role'], 'child');
    expect(cleo['role'], 'member');
    expect(find.text('Cleo hinzugefügt.'), findsOneWidget);
    expect(find.text('cleo · Kind'), findsOneWidget);
    expect(app.server.requests, contains('GET /family/members'));
    await done(tester);
  });

  testWidgets('what does not fit is said at the field before sending', (
    tester,
  ) async {
    await show(tester);
    await tapText(tester, 'Mitglied hinzufügen');

    await type(tester, 'Benutzername', 'cl');
    await type(tester, 'Passwort', 'kurz');
    await save(tester);

    expect(find.text('Gib einen Namen ein.'), findsOneWidget);
    expect(find.textContaining('braucht 3 bis 64 Zeichen'), findsOneWidget);
    expect(
      find.text('Das Passwort braucht mindestens 8 Zeichen.'),
      findsOneWidget,
    );
    expect(app.server.accountChanges, isEmpty);
    await done(tester);
  });

  testWidgets('a user name another account has is said at the field', (
    tester,
  ) async {
    await show(tester);
    await tapText(tester, 'Mitglied hinzufügen');

    await type(tester, 'Anzeigename', 'Ben Zwei');
    await type(tester, 'Benutzername', 'ben');
    await type(tester, 'Passwort', 'ben-passwort-2');
    await save(tester);

    expect(
      find.text('Diesen Benutzernamen hat schon ein anderes Konto.'),
      findsOneWidget,
    );
    expect(find.text('Neues Mitglied'), findsOneWidget);
    expect(find.text('Ben Zwei'), findsOneWidget);
    await done(tester);
  });

  testWidgets('a change sends only what changed', (tester) async {
    await show(tester);

    await tapText(tester, 'Ben');
    expect(find.text('Mitglied ändern'), findsOneWidget);
    await type(tester, 'Anzeigename', 'Benjamin');
    await tapText(tester, 'Admin');
    await save(tester);

    expect(app.server.accountChanges, ['PATCH 2 [display_name, system_admin]']);
    expect(find.text('Benjamin aktualisiert.'), findsOneWidget);
    expect(find.text('ben · Familienmitglied · Admin'), findsOneWidget);
    await done(tester);
  });

  testWidgets('a new password for someone else', (tester) async {
    await show(tester);

    await tapText(tester, 'Ben');
    await type(tester, 'Neues Passwort (optional)', 'ben-neu-12345');
    await save(tester);

    expect(app.server.passwordsSet, {2: 'ben-neu-12345'});
    await done(tester);
  });

  testWidgets('a new password for the own account: the server ends this '
      'device with it, and it signs in anew', (tester) async {
    await show(tester);

    await tapText(tester, 'Ada · Ich');
    await type(tester, 'Neues Passwort (optional)', 'ada-neu-12345');
    await save(tester);

    expect(app.server.passwordsSet, {1: 'ada-neu-12345'});
    expect(app.server.requests, contains('POST /auth/devices'));
    expect(app.server.credential, startsWith('device-credential-'));
    expect(
      app.container.read(authProvider).value?.credential,
      app.server.credential,
    );
    expect(find.text('Ada aktualisiert.'), findsOneWidget);
    await done(tester);
  });

  testWidgets('where this device could not sign in anew, the form says that '
      'the change is saved and leads to the sign-in', (tester) async {
    await show(tester);
    app.server.dropped.add((method: 'POST', path: '/auth/devices'));

    await tapText(tester, 'Ada · Ich');
    await type(tester, 'Neues Passwort (optional)', 'ada-neu-12345');
    await save(tester);

    expect(app.server.passwordsSet, {1: 'ada-neu-12345'});
    expect(find.text('Gespeichert'), findsOneWidget);
    expect(
      find.textContaining('konnte sich nicht neu anmelden'),
      findsOneWidget,
    );
    // Until the person has read it, the device stays as it is.
    expect(app.container.read(authProvider).value, isNotNull);

    await tester.tap(find.text('Zur Anmeldung'));
    await app.settle(tester);
    expect(app.container.read(authProvider).value, isNull);
    await done(tester);
  });

  testWidgets('the own account cannot go', (tester) async {
    await show(tester);

    await tapText(tester, 'Ada · Ich');

    expect(find.byTooltip('Entfernen'), findsNothing);
    expect(find.text('Auf allen Geräten abmelden'), findsNothing);
    expect(
      find.text(
        'Gibst du die Rolle ab, kann sie dir nur ein anderer Admin '
        'zurückgeben.',
      ),
      findsOneWidget,
    );
    await done(tester);
  });

  group('the own admin role', () {
    Map<String, dynamic> own() =>
        app.server.accounts.firstWhere((a) => a['id'] == app.server.userId);

    /// Opens the own account and switches "Admin" off.
    Future<void> switchOff(WidgetTester tester) async {
      await show(tester);
      await tapText(tester, 'Ada · Ich');
      final admin = find.widgetWithText(SwitchListTile, 'Admin');
      await tester.ensureVisible(admin);
      await tester.tap(admin);
      await tester.pump();
    }

    testWidgets('is given up after a question: the administration stays '
        'open without admin rights, and the page closes', (tester) async {
      app.server.accounts[1]['role'] = 'admin';
      await switchOff(tester);

      await save(tester);

      expect(find.text('Eigene Admin-Rolle abgeben?'), findsOneWidget);
      expect(
        find.textContaining('nur ein anderer Admin'),
        findsAtLeastNWidgets(1),
      );
      expect(app.server.accountChanges, isEmpty);

      await tapText(tester, 'Rolle abgeben');

      expect(app.server.accountChanges, ['PATCH 1 [system_admin]']);
      expect(own()['role'], 'member');
      // The sign-in of the administration stays, for the own account.
      expect(app.admin.stage, AdminStage.open);
      expect(app.admin.admin, isFalse);
      expect(app.admin.account?.user.role, 'member');
      // The device knows as well.
      expect(
        app.container.read(authProvider).value?.account.user.role,
        'member',
      );
      expect(find.byType(MembersScreen), findsNothing);
      expect(find.text('Du bist kein Admin mehr.'), findsOneWidget);
      await done(tester);
    });

    testWidgets('stays where the person says no', (tester) async {
      app.server.accounts[1]['role'] = 'admin';
      await switchOff(tester);
      await save(tester);

      await tapText(tester, 'Abbrechen');

      expect(app.server.accountChanges, isEmpty);
      expect(own()['role'], 'admin');
      expect(app.admin.admin, isTrue);
      // The form is still open, with what was chosen.
      expect(find.text('Mitglied ändern'), findsOneWidget);
      expect(
        tester
            .widget<SwitchListTile>(
              find.widgetWithText(SwitchListTile, 'Admin'),
            )
            .value,
        isFalse,
      );
      await done(tester);
    });

    testWidgets('stays with the last admin', (tester) async {
      await switchOff(tester);
      await save(tester);
      await tapText(tester, 'Rolle abgeben');

      expect(find.text('Mindestens ein Admin muss bleiben.'), findsOneWidget);
      expect(own()['role'], 'admin');
      expect(app.admin.admin, isTrue);
      expect(find.text('Mitglied ändern'), findsOneWidget);
      await done(tester);
    });

    testWidgets('stays with the last admin linked to SSO', (tester) async {
      app.server
        ..accounts[1]['role'] = 'admin'
        ..lastSsoAdmin = true;
      await switchOff(tester);
      await save(tester);
      await tapText(tester, 'Rolle abgeben');

      expect(
        find.text(
          'Das ist der letzte Administrator mit SSO-Verknüpfung. Verknüpfe '
          'zuerst einen weiteren Administrator.',
        ),
        findsOneWidget,
      );
      expect(own()['role'], 'admin');
      expect(app.admin.admin, isTrue);
      await done(tester);
    });

    testWidgets('who may enter the own health data goes out first, while '
        'the account still may set it', (tester) async {
      app.server.accounts[1]['role'] = 'admin';
      await show(tester);
      await tapText(tester, 'Ada · Ich');
      final ben = find.descendant(
        of: find.byKey(const Key('member-caregivers')),
        matching: find.widgetWithText(FilterChip, 'Ben'),
      );
      await tester.ensureVisible(ben);
      await tester.tap(ben);
      await app.settle(tester);
      final admin = find.widgetWithText(SwitchListTile, 'Admin');
      await tester.ensureVisible(admin);
      await tester.tap(admin);
      await tester.pump();

      await save(tester);
      await tapText(tester, 'Rolle abgeben');

      expect(app.server.caregiverChanges, ['PUT 1 [2]']);
      expect(own()['role'], 'member');
      expect(find.text('Du bist kein Admin mehr.'), findsOneWidget);
      await done(tester);
    });

    testWidgets('another change of the own account asks nothing', (
      tester,
    ) async {
      await show(tester);
      await tapText(tester, 'Ada · Ich');
      await type(tester, 'Telefonnummer (optional)', '0221 123');

      await save(tester);

      expect(find.text('Eigene Admin-Rolle abgeben?'), findsNothing);
      expect(app.server.accountChanges, ['PATCH 1 [phone]']);
      expect(app.admin.admin, isTrue);
      expect(find.byType(MembersScreen), findsOneWidget);
      await done(tester);
    });

    testWidgets('taking the role from somebody else asks nothing and '
        'leaves the page open', (tester) async {
      app.server.accounts[1]['role'] = 'admin';
      await show(tester);
      await tapText(tester, '${app.server.accounts[1]['display_name']}');
      final admin = find.widgetWithText(SwitchListTile, 'Admin');
      await tester.ensureVisible(admin);
      await tester.tap(admin);
      await tester.pump();

      await save(tester);

      expect(find.text('Eigene Admin-Rolle abgeben?'), findsNothing);
      expect(app.server.accounts[1]['role'], 'member');
      expect(app.admin.admin, isTrue);
      expect(find.byType(MembersScreen), findsOneWidget);
      await done(tester);
    });
  });

  testWidgets('another member is signed out on all devices after a '
      'question, and what was typed stays', (tester) async {
    await show(tester);
    await tapText(tester, 'Ben');
    await type(tester, 'Anzeigename', 'Benjamin');

    await tapText(tester, 'Auf allen Geräten abmelden');
    expect(find.text('Ben auf allen Geräten abmelden?'), findsOneWidget);
    await tapText(tester, 'Auf allen Geräten abmelden');

    expect(app.server.signedOutEverywhere, [2]);
    expect(find.text('Ben ist auf allen Geräten abgemeldet.'), findsOneWidget);
    expect(find.text('Benjamin'), findsOneWidget);
    expect(app.server.accountChanges, isEmpty);
    await done(tester);
  });

  testWidgets('where passkeys are set up, signing out and a new password '
      'say that the member\'s passkeys go along', (tester) async {
    app.server
      ..passkeys = []
      ..passkeysEnabled = true;
    await show(tester);
    await tapText(tester, 'Ben');
    expect(
      find.text(
        'Leer lassen, damit das Passwort bleibt. Ein neues Passwort entfernt '
        'die Passkeys des Mitglieds.',
      ),
      findsOneWidget,
    );

    await tapText(tester, 'Auf allen Geräten abmelden');
    expect(
      find.textContaining(
        'Auch die Passkeys von Ben werden entfernt und müssen danach neu '
        'eingerichtet werden.',
      ),
      findsOneWidget,
    );
    await tapText(tester, 'Abbrechen');
    await done(tester);
  });

  for (final known in [true, false]) {
    testWidgets('${known ? 'passkeys not set up' : 'a server before passkeys'}'
        ': the sentences as before', (tester) async {
      app.server
        ..passkeys = known ? [] : null
        ..passkeysEnabled = false;
      await show(tester);
      await tapText(tester, 'Ben');
      expect(
        find.text('Leer lassen, damit das Passwort bleibt.'),
        findsOneWidget,
      );
      await tapText(tester, 'Auf allen Geräten abmelden');
      expect(find.textContaining('Passkeys'), findsNothing);
      await tapText(tester, 'Abbrechen');
      await done(tester);
    });
  }

  testWidgets('signing out without a connection says so', (tester) async {
    await show(tester);
    await tapText(tester, 'Ben');
    app.server.offline = true;

    await tapText(tester, 'Auf allen Geräten abmelden');
    await tapText(tester, 'Auf allen Geräten abmelden');

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(app.server.signedOutEverywhere, isEmpty);
    await done(tester);
  });

  testWidgets('removing an account without traces deletes it', (tester) async {
    await show(tester);

    await tapText(tester, 'Ben');
    await tester.tap(find.byTooltip('Entfernen'));
    await app.settle(tester);
    expect(find.text('Ben entfernen?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Entfernen'));
    await app.settle(tester);

    expect(find.text('Ben gelöscht.'), findsOneWidget);
    expect(find.text('Ben'), findsNothing);
    expect(app.server.members.map((m) => m['id']), [1]);
    await done(tester);
  });

  testWidgets('removing an account entries point to deactivates it', (
    tester,
  ) async {
    app.server.tracedAccounts.add(2);
    app.server.openTasksLeft = 3;
    await show(tester);

    await tapText(tester, 'Ben');
    await tester.tap(find.byTooltip('Entfernen'));
    await app.settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Entfernen'));
    await app.settle(tester);

    expect(
      find.text(
        'Ben deaktiviert. Die Einträge bleiben erhalten. '
        'Noch zugewiesene offene Aufgaben: 3.',
      ),
      findsOneWidget,
    );
    await app.settle(tester);
    expect(find.text('ben · Familienmitglied · Ehemalig'), findsOneWidget);
    await done(tester);
  });

  group('a former account', () {
    setUp(() {
      app.server.accounts.last['deactivated_at'] = '2026-12-11T19:38:53Z';
      app.server.members.removeWhere((m) => m['id'] == 2);
    });

    testWidgets('comes back with the administration', (tester) async {
      await show(tester);
      await tapText(tester, 'Ben');
      await tapText(tester, 'Reaktivieren');
      expect(find.text('Ben reaktivieren?'), findsOneWidget);
      expect(
        find.textContaining('kann sich wieder als normales Mitglied'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Reaktivieren'));
      await app.settle(tester);

      expect(app.server.accountChanges, ['POST 2 reactivate']);
      expect(find.text('Ben reaktiviert.'), findsOneWidget);
      expect(find.text('ben · Familienmitglied'), findsOneWidget);
      expect(app.server.members.map((m) => m['id']), contains(2));
      expect(app.server.requests, contains('GET /family/members'));
      await done(tester);
    });

    testWidgets('of the household help is not told of a sign-in', (
      tester,
    ) async {
      app.server.accounts.last['is_worker'] = true;
      await show(tester);
      await tapText(tester, 'Ben');
      await tapText(tester, 'Reaktivieren');
      expect(find.text('Ben reaktivieren?'), findsOneWidget);
      expect(find.textContaining('anmelden'), findsNothing);
      await done(tester);
    });

    testWidgets('somebody else brought back is said, and the list follows', (
      tester,
    ) async {
      await show(tester);
      app.server.accounts.last['deactivated_at'] = null;
      await tapText(tester, 'Ben');
      await tapText(tester, 'Reaktivieren');
      await tester.tap(find.widgetWithText(FilledButton, 'Reaktivieren'));
      await app.settle(tester);

      expect(find.text('Dieses Konto ist bereits aktiv.'), findsOneWidget);
      expect(find.text('ben · Familienmitglied'), findsOneWidget);
      await done(tester);
    });

    testWidgets('still goes for good', (tester) async {
      await show(tester);
      await tapText(tester, 'Ben');
      await tapText(tester, 'Entfernen');
      await tester.tap(find.widgetWithText(FilledButton, 'Entfernen'));
      await app.settle(tester);
      expect(app.server.accountChanges, ['DELETE 2']);
      await done(tester);
    });

    testWidgets('at an older server can only go', (tester) async {
      app.server.version = '2.95.0';
      await show(tester);
      await tapText(tester, 'Ben');
      expect(find.text('Reaktivieren'), findsNothing);
      expect(find.text('Ben entfernen?'), findsOneWidget);
      await done(tester);
    });
  });

  group('the arrangement of a member', () {
    Future<void> reset(WidgetTester tester) async {
      await tapText(tester, 'Layout zurücksetzen');
      await tester.tap(
        find.widgetWithText(FilledButton, 'Layout zurücksetzen'),
      );
      await app.settle(tester);
    }

    testWidgets('goes back to the household\'s', (tester) async {
      await show(tester);
      await tapText(tester, 'Ben');
      await reset(tester);

      expect(app.server.accountChanges, ['POST 2 reset-layout']);
      expect(
        find.text('Das Layout von Ben wurde zurückgesetzt.'),
        findsOneWidget,
      );
      await done(tester);
    });

    testWidgets('also the own one', (tester) async {
      app.server.hiddenModules = ['notes'];
      await show(tester);
      await tapText(tester, 'Ada · Ich');
      app.server.requests.clear();
      await reset(tester);
      expect(app.server.accountChanges, ['POST 1 reset-layout']);
      expect(app.server.hiddenModules, isEmpty);
      // The device reads what it has now.
      expect(app.server.requests, contains('GET /preferences'));
      await done(tester);
    });

    testWidgets('is not offered by an older server, nor for a new '
        'account', (tester) async {
      app.server.version = '2.95.0';
      await show(tester);
      await tapText(tester, 'Ben');
      expect(find.text('Layout zurücksetzen'), findsNothing);
      await done(tester);
    });
  });

  testWidgets('without a connection the form says so and keeps what was '
      'entered', (tester) async {
    await show(tester);
    await tapText(tester, 'Ben');
    await type(tester, 'Anzeigename', 'Benjamin');
    app.server.offline = true;

    await save(tester);

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(find.text('Benjamin'), findsOneWidget);
    expect(app.server.accountChanges, isEmpty);
    await done(tester);
  });

  group('picture', () {
    const png =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAIAAAAmkwkpAAAAE'
        'ElEQVR4nGM4oaEBRwzEcQDRQxGBSNLB6wAAAABJRU5ErkJggg==';
    late List<PhotoFrom> asked;
    String? picked;
    setUp(() {
      asked = [];
      picked = png;
    });

    Future<void> showPicking(WidgetTester tester) => app.show(
      tester,
      MembersScreen(
        pickPicture: (_, from) async {
          asked.add(from);
          return picked;
        },
      ),
    );

    Finder picture() => find.descendant(
      of: find.byKey(const Key('member-picture')),
      matching: find.byType(Image),
    );

    testWidgets('a chosen picture goes with "Speichern"', (tester) async {
      await showPicking(tester);
      await tapText(tester, 'Ben');
      expect(picture(), findsNothing);

      await tapText(tester, 'Bild wählen');
      expect(asked, [PhotoFrom.gallery]);
      expect(picture(), findsOneWidget);
      expect(app.server.accountChanges, isEmpty);
      await save(tester);

      expect(app.server.accountChanges, ['PATCH 2 [avatar_data]']);
      expect(app.server.accounts[1]['avatar_data'], png);
      expect(app.server.requests, contains('GET /family/members'));
      await done(tester);
    });

    testWidgets('the camera is asked, and giving up keeps what was there', (
      tester,
    ) async {
      picked = null;
      await showPicking(tester);
      await tapText(tester, 'Ben');

      await tapText(tester, 'Foto aufnehmen');

      expect(asked, [PhotoFrom.camera]);
      expect(picture(), findsNothing);
      expect(find.text('Bild entfernen'), findsNothing);
      await done(tester);
    });

    testWidgets('a picture is removed with "Speichern"', (tester) async {
      app.server.accounts[1]['avatar_data'] = png;
      await showPicking(tester);
      await tapText(tester, 'Ben');
      expect(picture(), findsOneWidget);

      await tapText(tester, 'Bild entfernen');
      expect(picture(), findsNothing);
      await save(tester);

      expect(app.server.accountChanges, ['PATCH 2 [avatar_data]']);
      expect(app.server.accounts[1]['avatar_data'], isNull);
      await done(tester);
    });

    testWidgets('a new member gets the picture with the rest', (tester) async {
      await showPicking(tester);
      await tapText(tester, 'Mitglied hinzufügen');
      await type(tester, 'Anzeigename', 'Cleo');
      await type(tester, 'Benutzername', 'cleo');
      await type(tester, 'Passwort', 'cleo-passwort-1');
      await tapText(tester, 'Bild wählen');
      await save(tester);

      expect(app.server.accountChanges, ['POST cleo']);
      expect(app.server.accounts.last['avatar_data'], png);
      await done(tester);
    });
  });

  group('caregivers', () {
    void cleo() => app.server.accounts.add({
      ...app.server.accounts[1],
      'id': 3,
      'username': 'cleo',
      'display_name': 'Cleo',
    });

    Finder chip(String name) => find.descendant(
      of: find.byKey(const Key('member-caregivers')),
      matching: find.widgetWithText(FilterChip, name),
    );

    bool chosen(WidgetTester tester, String name) =>
        tester.widget<FilterChip>(chip(name)).selected;

    testWidgets('who may enter health data is chosen and goes with '
        '"Speichern"', (tester) async {
      cleo();
      app.server.caregivers[2] = [3];
      await show(tester);
      await tapText(tester, 'Ben');

      expect(find.text('Darf Gesundheitsdaten eintragen'), findsOneWidget);
      expect(chosen(tester, 'Ada'), isFalse);
      expect(chosen(tester, 'Cleo'), isTrue);
      expect(chip('Ben'), findsNothing);

      await tester.ensureVisible(chip('Ada'));
      await tester.tap(chip('Ada'));
      await app.settle(tester);
      await save(tester);

      expect(app.server.caregiverChanges, ['PUT 2 [1, 3]']);
      // Nothing else changed: the account itself is not sent.
      expect(app.server.accountChanges, isEmpty);
      expect(find.text('Ben aktualisiert.'), findsOneWidget);
      await done(tester);
    });

    testWidgets('unchanged it is not sent', (tester) async {
      cleo();
      await show(tester);
      await tapText(tester, 'Ben');
      await type(tester, 'Anzeigename', 'Benjamin');
      await save(tester);

      expect(app.server.accountChanges, ['PATCH 2 [display_name]']);
      expect(app.server.caregiverChanges, isEmpty);
      await done(tester);
    });

    testWidgets('a changed choice asks before leaving', (tester) async {
      cleo();
      await show(tester);
      await tapText(tester, 'Ben');
      await tester.ensureVisible(chip('Cleo'));
      await tester.tap(chip('Cleo'));
      await app.settle(tester);

      await tester.tap(find.byTooltip('Zurück'));
      await app.settle(tester);

      expect(find.text('Eingaben verwerfen?'), findsOneWidget);
      await done(tester);
    });

    testWidgets('not loaded, it offers to try again and saving leaves it '
        'alone', (tester) async {
      cleo();
      app.server.caregivers[2] = [3];
      await show(tester);
      app.server.offline = true;
      await tapText(tester, 'Ben');

      expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
      expect(chip('Cleo'), findsNothing);
      app.server.offline = false;
      await type(tester, 'Anzeigename', 'Benjamin');
      await save(tester);
      expect(app.server.accountChanges, ['PATCH 2 [display_name]']);
      expect(app.server.caregiverChanges, isEmpty);
      expect(app.server.caregivers[2], [3]);
      await done(tester);
    });

    testWidgets('"Erneut versuchen" loads it', (tester) async {
      cleo();
      app.server.caregivers[2] = [3];
      await show(tester);
      app.server.offline = true;
      await tapText(tester, 'Ben');
      app.server.offline = false;

      await tapText(tester, 'Erneut versuchen');

      expect(chosen(tester, 'Cleo'), isTrue);
      await done(tester);
    });

    testWidgets('a new member has no such choice', (tester) async {
      cleo();
      await show(tester);
      await tapText(tester, 'Mitglied hinzufügen');

      expect(find.text('Darf Gesundheitsdaten eintragen'), findsNothing);
      expect(app.server.requests, isNot(contains('GET /health/caregivers')));
      await done(tester);
    });
  });

  group('Home Assistant', () {
    const id = '0123456789abcdef0123456789abcdef';
    const hint =
        'Änderst oder entfernst du die ID, meldet der Server Ben auf allen '
        'Geräten und in allen Browsern ab.';
    final field = find.byKey(const ValueKey('member ha user'));

    String typed(WidgetTester tester) =>
        tester.widget<TextField>(field).controller!.text;

    Future<void> typeId(WidgetTester tester, String text) async {
      await tester.ensureVisible(field);
      await tester.enterText(field, text);
      await tester.pump();
    }

    test('the draft sends an ID as the server keeps it, and only where it '
        'differs', () {
      const ben = MemberAccount(id: 2, username: 'ben', displayName: 'Ben');
      final draft = MemberDraft.of(ben);
      expect(draft.homeAssistantFits, isTrue);
      expect(draft.changes(ben, bound: ''), isEmpty);

      final typed = draft.copyWith(homeAssistantUser: ' ${id.toUpperCase()} ');
      expect(typed.homeAssistantFits, isTrue);
      expect(typed.changes(ben, bound: ''), {'homeassistant_user_id': id});
      expect(typed.changes(ben, bound: id), isEmpty);
      // Without a field in the form nothing is said of it.
      expect(typed.changes(ben), isEmpty);
      expect(draft.changes(ben, bound: id), {'homeassistant_user_id': null});

      expect(draft.copyWith(homeAssistantUser: 'abc').homeAssistantFits, false);
      expect(
        draft.copyWith(homeAssistantUser: '${id}0').homeAssistantFits,
        false,
      );
      expect(
        draft
            .copyWith(homeAssistantUser: 'g${id.substring(1)}')
            .homeAssistantFits,
        false,
      );

      expect(draft.body.containsKey('homeassistant_user_id'), isFalse);
      expect(typed.body['homeassistant_user_id'], id);
    });

    for (final source in [null, 'oidc']) {
      testWidgets('a server ${source == null ? 'that names no source' : 'with '
                    'another source'} has no such field, and saving says '
          'nothing of it', (tester) async {
        app.server.sso = source;
        await show(tester);
        await tapText(tester, 'Ben');

        expect(field, findsNothing);
        await type(tester, 'Anzeigename', 'Benjamin');
        await save(tester);
        expect(app.server.accountChanges, ['PATCH 2 [display_name]']);
        await done(tester);
      });
    }

    testWidgets('an account bound to nobody has the field empty; an ID goes '
        'in small letters and alone', (tester) async {
      app.server.sso = 'homeassistant';
      await show(tester);
      await tapText(tester, 'Ben');

      expect(field, findsOneWidget);
      expect(typed(tester), '');
      expect(find.text('Home-Assistant-Benutzer-ID'), findsOneWidget);
      expect(find.textContaining('Bindet dieses Konto'), findsOneWidget);
      expect(find.text(hint), findsNothing);

      await typeId(tester, id.toUpperCase());
      await save(tester);

      expect(app.server.accountChanges, ['PATCH 2 [homeassistant_user_id]']);
      expect(app.server.homeAssistantUsers, {2: id});
      expect(app.server.bindingsEnded, isEmpty);
      expect(find.text('Ben aktualisiert.'), findsOneWidget);
      await done(tester);
    });

    testWidgets('what is no ID is said at the field before anything is sent', (
      tester,
    ) async {
      app.server.sso = 'homeassistant';
      await show(tester);
      await tapText(tester, 'Ben');

      await typeId(tester, 'abc123');
      await save(tester);

      expect(
        find.text(
          'Eine Home-Assistant-Benutzer-ID hat genau 32 Zeichen: Ziffern und '
          'die Buchstaben a bis f.',
        ),
        findsOneWidget,
      );
      expect(app.server.accountChanges, isEmpty);
      expect(find.text('Mitglied ändern'), findsOneWidget);
      await done(tester);
    });

    testWidgets('an ID another member is bound to is said at the field', (
      tester,
    ) async {
      app.server
        ..sso = 'homeassistant'
        ..homeAssistantUsers[1] = id;
      await show(tester);
      await tapText(tester, 'Ben');

      await typeId(tester, id);
      await save(tester);

      expect(
        find.text(
          'Dieser Home-Assistant-Benutzer ist bereits mit einem anderen '
          'Mitglied verknüpft.',
        ),
        findsOneWidget,
      );
      expect(find.text('Mitglied ändern'), findsOneWidget);
      expect(app.server.homeAssistantUsers, {1: id});
      await done(tester);
    });

    testWidgets('a bound account shows its ID and what changing it does; '
        'left alone it is not sent, emptied the binding is undone', (
      tester,
    ) async {
      app.server
        ..sso = 'homeassistant'
        ..homeAssistantUsers[2] = id;
      await show(tester);
      await tapText(tester, 'Ben');

      expect(typed(tester), id);
      expect(find.text(hint), findsOneWidget);
      await type(tester, 'Telefonnummer (optional)', '0151 2345');
      await save(tester);
      expect(app.server.accountChanges, ['PATCH 2 [phone]']);
      expect(app.server.bindingsEnded, isEmpty);

      await tapText(tester, 'Ben');
      expect(typed(tester), id);
      await typeId(tester, '');
      await save(tester);

      final sent = app.server.bodies['PATCH /auth/users/2']!;
      expect(sent, {'homeassistant_user_id': null});
      expect(app.server.homeAssistantUsers, isEmpty);
      // The server ends the sign-ins that came through the binding.
      expect(app.server.bindingsEnded, [2]);
      await done(tester);
    });

    testWidgets('the own account bound: the form says what goes, and this '
        'device signs in anew with the administration', (tester) async {
      app.server
        ..sso = 'homeassistant'
        ..homeAssistantUsers[1] = id;
      await show(tester);
      await tapText(tester, 'Ada · Ich');

      expect(typed(tester), id);
      expect(
        find.text(
          'Änderst oder entfernst du die ID, meldet der Server dich auf '
          'deinen anderen Geräten und in allen Browsern ab. Diese App meldet '
          'sich gleich neu an.',
        ),
        findsOneWidget,
      );
      await typeId(tester, '');
      await save(tester);

      expect(app.server.homeAssistantUsers, isEmpty);
      expect(app.server.bindingsEnded, [1]);
      // The credential the server ended is replaced by a new one.
      expect(app.server.requests, contains('POST /auth/devices'));
      expect(app.server.credential, startsWith('device-credential-'));
      expect(
        app.container.read(authProvider).value?.credential,
        app.server.credential,
      );
      expect(find.text('Ada aktualisiert.'), findsOneWidget);
      await done(tester);
    });

    testWidgets('a first binding of the own account ends no device and '
        'signs nothing in anew', (tester) async {
      app.server.sso = 'homeassistant';
      await show(tester);
      await tapText(tester, 'Ada · Ich');

      await typeId(tester, id);
      await save(tester);

      expect(app.server.homeAssistantUsers, {1: id});
      expect(app.server.requests, isNot(contains('POST /auth/devices')));
      expect(app.server.credential, 'device-credential');
      await done(tester);
    });

    testWidgets('without the administration the form has no such field and '
        'saving says nothing of it', (tester) async {
      app.server
        ..sso = 'homeassistant'
        ..homeAssistantUsers[2] = id;
      await show(tester);
      await app.unlock.forget();
      await tapText(tester, 'Ben');

      expect(field, findsNothing);
      expect(app.server.homeAssistantUsers, {2: id});
      await done(tester);
    });

    testWidgets('an account without a password keeps its binding, and the '
        'field says why', (tester) async {
      app.server
        ..sso = 'homeassistant'
        ..homeAssistantUsers[2] = id
        ..passwordless.add(2);
      await show(tester);
      await tapText(tester, 'Ben');

      await typeId(tester, '');
      await save(tester);

      expect(
        find.text(
          'Dieses Konto hat kein Passwort, deshalb kann sein '
          'Home-Assistant-Benutzer nicht entfernt werden. Lege zuerst ein '
          'Passwort fest.',
        ),
        findsOneWidget,
      );
      expect(app.server.homeAssistantUsers, {2: id});
      expect(find.text('Mitglied ändern'), findsOneWidget);
      await done(tester);
    });

    testWidgets('a new member is bound with the rest, or not at all', (
      tester,
    ) async {
      app.server.sso = 'homeassistant';
      await show(tester);
      await tapText(tester, 'Mitglied hinzufügen');

      expect(field, findsOneWidget);
      expect(find.text(hint), findsNothing);
      await type(tester, 'Anzeigename', 'Cleo');
      await type(tester, 'Benutzername', 'cleo');
      await type(tester, 'Passwort', 'cleo-passwort-1');
      await typeId(tester, id);
      await save(tester);

      expect(
        app.server.bodies['POST /auth/users']!['homeassistant_user_id'],
        id,
      );
      final cleo = app.server.accounts.last['id'] as int;
      expect(app.server.homeAssistantUsers, {cleo: id});

      await tapText(tester, 'Mitglied hinzufügen');
      await type(tester, 'Anzeigename', 'Dana');
      await type(tester, 'Benutzername', 'dana');
      await type(tester, 'Passwort', 'dana-passwort-1');
      await save(tester);
      expect(
        app.server.bodies['POST /auth/users']!.containsKey(
          'homeassistant_user_id',
        ),
        isFalse,
      );
      await done(tester);
    });
  });

  group('SSO only', () {
    final option = find.byKey(const ValueKey('member sso only'));

    Future<void> flip(WidgetTester tester) async {
      await tester.ensureVisible(option);
      await tester.tap(option);
      await app.settle(tester);
    }

    testWidgets('a server without SSO has no such switch', (tester) async {
      await show(tester);
      await tapText(tester, 'Ben');
      expect(option, findsNothing);
      await done(tester);
    });

    testWidgets('switched on, the account loses its password', (tester) async {
      app.server
        ..sso = 'oidc'
        ..accounts[1]['email'] = 'ben@haus.test';
      await show(tester);
      await tapText(tester, 'Ben');
      await type(tester, 'Neues Passwort (optional)', 'wird-verworfen');
      await flip(tester);
      expect(find.text('Neues Passwort (optional)'), findsNothing);
      await save(tester);

      expect(app.server.bodies['PATCH /auth/users/2'], {'sso_only': true});
      expect(app.server.passwordless, {2});
      expect(find.text('Ben aktualisiert.'), findsOneWidget);
      await done(tester);
    });

    testWidgets('switched off, it needs a new password', (tester) async {
      app.server
        ..sso = 'oidc'
        ..passwordless.add(2);
      await show(tester);
      await tapText(tester, 'Ben');
      expect(tester.widget<SwitchListTile>(option).value, isTrue);
      await flip(tester);
      await save(tester);
      expect(find.textContaining('Setze ein neues Passwort'), findsOneWidget);
      expect(app.server.accountChanges, isEmpty);

      await type(tester, 'Neues Passwort (optional)', 'ben-wieder-1');
      await save(tester);
      expect(app.server.bodies['PATCH /auth/users/2'], {
        'password': 'ben-wieder-1',
        'sso_only': false,
      });
      expect(app.server.passwordless, isEmpty);
      await done(tester);
    });

    testWidgets('an account without a password keeps it when something else '
        'changes', (tester) async {
      app.server
        ..sso = 'oidc'
        ..passwordless.add(2);
      await show(tester);
      await tapText(tester, 'Ben');
      await type(tester, 'Anzeigename', 'Benni');
      await save(tester);
      expect(app.server.bodies['PATCH /auth/users/2'], {
        'display_name': 'Benni',
      });
      expect(app.server.passwordless, {2});
      await done(tester);
    });

    testWidgets('what the server refuses is said at the address', (
      tester,
    ) async {
      app.server.sso = 'oidc';
      app.server.accounts[1]['email'] = null;
      await show(tester);
      await tapText(tester, 'Ben');
      await flip(tester);
      await save(tester);
      expect(find.textContaining('braucht eine E-Mail-Adresse'), findsWidgets);
      expect(app.server.passwordless, isEmpty);
      await done(tester);
    });

    testWidgets('a new account goes without a password, and needs an '
        'address or a binding', (tester) async {
      app.server.sso = 'oidc';
      await show(tester);
      await tapText(tester, 'Mitglied hinzufügen');
      await type(tester, 'Anzeigename', 'Cleo');
      await type(tester, 'Benutzername', 'cleo');
      await flip(tester);
      await save(tester);
      expect(app.server.accountChanges, isEmpty);
      await type(tester, 'E-Mail (optional)', 'cleo@haus.test');
      await save(tester);

      final sent = app.server.bodies['POST /auth/users']!;
      expect(sent['sso_only'], isTrue);
      expect(sent.containsKey('password'), isFalse);
      await done(tester);
    });

    testWidgets('the own account asks first, and this device signs in anew', (
      tester,
    ) async {
      app.server
        ..sso = 'oidc'
        ..accounts[0]['email'] = 'ada@haus.test';
      await show(tester);
      await tapText(tester, 'Ada · Ich');
      await flip(tester);
      await save(tester);
      expect(find.text('Eigenes Passwort entfernen?'), findsOneWidget);
      expect(app.server.passwordless, isEmpty);
      await tapText(tester, 'Passwort entfernen');

      expect(app.server.passwordless, {1});
      expect(
        app.container.read(authProvider).value?.credential,
        app.server.credential,
      );
      await done(tester);
    });
  });

  testWidgets('without the administration it says where it opens', (
    tester,
  ) async {
    await show(tester);
    await app.unlock.forget();
    expect(app.admin.stage, AdminStage.none);
    await tapText(tester, 'Ben');
    await type(tester, 'Anzeigename', 'Benjamin');

    await save(tester);

    // Once in the message, once where the caregivers would be.
    expect(
      find.text(
        'Mitglieder verwaltet ein Admin mit angemeldeter Verwaltung '
        '(Mehr → Verwaltung).',
      ),
      findsNWidgets(2),
    );
    expect(find.text('Benjamin'), findsOneWidget);
    await done(tester);
  });
}
