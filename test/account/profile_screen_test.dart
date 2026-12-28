import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/admin/admin_vault.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/widgets/square_photo_flow.dart';
import 'package:yuvomi_mobile/features/admin/profile_screen.dart';

import 'account_pages.dart';

/// What the page of the own profile shows and does.
void main() {
  late AccountPages app;

  setUpAll(initializeDateFormatting);

  setUp(() => app = AccountPages());

  Finder field(String label) => find.widgetWithText(TextField, label);
  Finder save() => find.widgetWithText(FilledButton, 'Speichern');
  bool canSave(WidgetTester tester) =>
      tester.widget<FilledButton>(save()).onPressed != null;

  Future<void> tapSave(WidgetTester tester) async {
    await tester.ensureVisible(save());
    await tester.tap(save());
    await app.settle(tester);
  }

  const patch = 'PATCH /auth/me/profile';
  const fetch = 'POST /auth/me/avatar/gravatar';
  const png =
      'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAIAAAAmkwkpAAAAE'
      'ElEQVR4nGM4oaEBRwzEcQDRQxGBSNLB6wAAAABJRU5ErkJggg==';
  const jpeg = 'data:image/jpeg;base64,/9j/4AAQSkZJRg==';

  /// Where the page asked for a picture from, and what it is given.
  late List<PhotoFrom> asked;
  String? picked;
  ProfileScreen page() => ProfileScreen(
    pickPicture: (_, from) async {
      asked.add(from);
      return picked;
    },
  );
  setUp(() {
    asked = [];
    picked = null;
  });

  Finder picture() => find.descendant(
    of: find.byKey(const Key('profile-picture')),
    matching: find.byType(Image),
  );
  Finder button(String label) => find.widgetWithText(TextButton, label);
  bool canTap(WidgetTester tester, String label) =>
      tester.widget<TextButton>(button(label)).onPressed != null;

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(button(label));
    await app.settle(tester);
  }

  testWidgets('shows what the server holds of the account', (tester) async {
    app.server
      ..ownPhone = '+49 221 1'
      ..ownEmail = 'ada@example.org'
      ..ownBirthDate = '1990-12-10';

    await app.show(tester, const ProfileScreen());

    expect(find.text('Mein Profil'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Ada'), findsOneWidget);
    expect(find.textContaining('@ada'), findsOneWidget);
    expect(find.textContaining('Lässt sich nicht ändern.'), findsOneWidget);
    expect(find.widgetWithText(TextField, '+49 221 1'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'ada@example.org'), findsOneWidget);
    expect(find.text('10. Dezember 1990'), findsOneWidget);
    // Nothing changed, nothing to save.
    expect(canSave(tester), isFalse);
  });

  testWidgets('a new name reaches the server and the app at once', (
    tester,
  ) async {
    await app.show(tester, const ProfileScreen());

    await tester.enterText(field('Name'), 'Ada L.');
    await tester.pump();
    expect(canSave(tester), isTrue);
    await tapSave(tester);

    expect(app.server.bodies[patch], {'display_name': 'Ada L.'});
    expect(app.server.members.first['display_name'], 'Ada L.');
    expect(app.left, isTrue);
    expect(find.text('Profil gespeichert.'), findsOneWidget);
    expect(
      app.container.read(authProvider).value!.account.user.displayName,
      'Ada L.',
    );
    expect(app.syncs, 1);
  });

  testWidgets('only what changed is sent', (tester) async {
    app.server.ownEmail = 'ada@example.org';
    await app.show(tester, const ProfileScreen());

    await tester.enterText(field('Telefon'), '0221 1');
    await tester.pump();
    await tapSave(tester);

    expect(app.server.bodies[patch], {'phone': '0221 1'});
    expect(app.server.ownEmail, 'ada@example.org');
  });

  testWidgets('an empty name is said at the field and nothing is sent', (
    tester,
  ) async {
    await app.show(tester, const ProfileScreen());

    await tester.enterText(field('Name'), '  ');
    await tester.pump();
    await tapSave(tester);

    expect(find.text('Gib einen Namen ein.'), findsOneWidget);
    expect(app.server.requests, isNot(contains(patch)));
    expect(app.left, isFalse);
  });

  testWidgets('a colour is chosen from those of the web app', (tester) async {
    await app.show(tester, const ProfileScreen());

    // The ten of the app and the one the account came with.
    expect(find.bySemanticsLabel(RegExp(r'^Farbe \d+$')), findsNWidgets(11));
    await tester.tap(find.bySemanticsLabel('Farbe 2'));
    await tester.pump();
    await tapSave(tester);

    expect(app.server.bodies[patch], {'avatar_color': '#3B82F6'});
  });

  testWidgets('a birthday is picked, kept without its year, and taken '
      'away', (tester) async {
    await app.show(tester, const ProfileScreen());

    expect(find.text('Nicht angegeben'), findsOneWidget);
    await tester.ensureVisible(find.text('Geburtstag'));
    await tester.tap(find.text('Geburtstag'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    final year = DateTime.now().year - 30;
    expect(find.text('1. Januar $year'), findsOneWidget);

    await tester.ensureVisible(find.text('Jahr unbekannt'));
    await tester.tap(find.text('Jahr unbekannt'));
    await tester.pump();
    expect(find.text('1. Januar'), findsOneWidget);
    await tapSave(tester);

    expect(app.server.bodies[patch], {
      'birth_date': '$year-01-01',
      'birth_year_unknown': true,
    });
    expect(app.server.ownBirthDate, '2000-01-01');

    await tester.tap(find.text('open'));
    await app.settle(tester);
    expect(find.text('1. Januar'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Geburtstag entfernen'));
    await tester.tap(find.byTooltip('Geburtstag entfernen'));
    await tester.pump();
    await tapSave(tester);

    expect(app.server.bodies[patch], {'birth_date': null});
    expect(app.server.ownBirthDate, isNull);
  });

  testWidgets('an address of another account is said in words and the '
      'entries stay', (tester) async {
    app.server
      ..role = 'member'
      ..takenEmails.add('ben@example.org');
    await app.show(tester, const ProfileScreen());

    await tester.enterText(field('E-Mail'), 'ben@example.org');
    await tester.pump();
    await tapSave(tester);

    expect(
      find.text('Diese E-Mail-Adresse gehört bereits zu einem anderen Konto.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextField, 'ben@example.org'), findsOneWidget);
    expect(app.left, isFalse);
  });

  testWidgets('without a connection it says so and the entries stay', (
    tester,
  ) async {
    await app.show(tester, const ProfileScreen());

    await tester.enterText(field('Telefon'), '0221 1');
    await tester.pump();
    app.server.offline = true;
    await tapSave(tester);

    expect(
      find.text('Das geht nur mit Verbindung zum Server.'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextField, '0221 1'), findsOneWidget);

    app.server.offline = false;
    await tapSave(tester);

    expect(app.server.ownPhone, '0221 1');
    expect(app.left, isTrue);
  });

  testWidgets('locked meanwhile, saving asks the system first', (tester) async {
    await app.show(tester, const ProfileScreen());

    await tester.enterText(field('Telefon'), '0221 1');
    await tester.pump();
    await app.unlock.lock();
    await tapSave(tester);

    expect(app.vault.prompts.single.title, 'Verwaltung entsperren');
    expect(app.vault.prompts.single.subtitle, 'Ada');
    expect(app.server.ownPhone, '0221 1');
    expect(app.left, isTrue);
  });

  testWidgets('who gives up at the system sends nothing and keeps the '
      'entries', (tester) async {
    await app.show(tester, const ProfileScreen());

    await tester.enterText(field('Telefon'), '0221 1');
    await tester.pump();
    await app.unlock.lock();
    app.vault.fault = VaultFault.canceled;
    await tapSave(tester);

    expect(find.text('Die Verwaltung ist gesperrt.'), findsOneWidget);
    expect(app.server.requests, isNot(contains(patch)));
    expect(find.widgetWithText(TextField, '0221 1'), findsOneWidget);
    expect(app.admin.stage, AdminStage.locked);
  });

  testWidgets('a sign-in the server ended is said in words', (tester) async {
    await app.show(tester, const ProfileScreen());

    await tester.enterText(field('Telefon'), '0221 1');
    await tester.pump();
    app.server.browserSessions.clear();
    await tapSave(tester);

    expect(
      find.textContaining('Der Server hat die Anmeldung der Verwaltung'),
      findsOneWidget,
    );
    expect(app.admin.stage, AdminStage.none);
    expect(app.server.ownPhone, isNull);

    // From here on the administration is signed out.
    await tapSave(tester);

    expect(
      find.textContaining('Die Verwaltung ist nicht mehr angemeldet.'),
      findsOneWidget,
    );
  });

  testWidgets('a profile that cannot be read says why and can be tried '
      'again', (tester) async {
    app.server.failures.add((method: 'GET', path: '/auth/me', status: 503));

    await app.show(tester, const ProfileScreen());

    expect(
      find.text('Das geht nur mit Verbindung zum Server.'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Erneut versuchen'));
    await app.settle(tester);

    expect(find.widgetWithText(TextField, 'Ada'), findsOneWidget);
  });

  testWidgets('leaving with entries asks first', (tester) async {
    await app.show(tester, const ProfileScreen());

    await tester.enterText(field('Telefon'), '0221 1');
    await tester.pump();
    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();

    expect(find.text('Eingaben verwerfen?'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(app.left, isFalse);

    await tester.tap(find.byTooltip('Zurück'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verwerfen'));
    await tester.pumpAndSettle();

    expect(app.left, isTrue);
    expect(app.server.requests, isNot(contains(patch)));
  });

  group('the picture', () {
    testWidgets('is chosen, shown and sent with saving', (tester) async {
      picked = png;
      await app.show(tester, page());

      expect(picture(), findsNothing);
      expect(button('Bild entfernen'), findsNothing);
      await tap(tester, 'Bild wählen');

      expect(asked, [PhotoFrom.gallery]);
      expect(picture(), findsOneWidget);
      expect(button('Bild entfernen'), findsOneWidget);
      expect(app.server.requests, isNot(contains(patch)));
      expect(canSave(tester), isTrue);
      await tapSave(tester);

      expect(app.server.bodies[patch], {'avatar_data': png});
      expect(app.server.ownAvatarData, png);
      expect(app.left, isTrue);
    });

    testWidgets('comes from the camera, and giving up changes nothing', (
      tester,
    ) async {
      app.server.ownAvatarData = jpeg;
      await app.show(tester, page());

      expect(picture(), findsOneWidget);
      await tap(tester, 'Foto aufnehmen');

      expect(asked, [PhotoFrom.camera]);
      expect(picture(), findsOneWidget);
      expect(canSave(tester), isFalse);
    });

    testWidgets('is removed with saving', (tester) async {
      app.server.ownAvatarData = jpeg;
      await app.show(tester, page());

      await tap(tester, 'Bild entfernen');

      expect(picture(), findsNothing);
      expect(button('Bild entfernen'), findsNothing);
      await tapSave(tester);

      expect(app.server.bodies[patch], {'avatar_data': null});
      expect(app.server.ownAvatarData, isNull);
    });

    testWidgets('stays without a connection', (tester) async {
      picked = png;
      await app.show(tester, page());

      await tap(tester, 'Bild wählen');
      app.server.offline = true;
      await tapSave(tester);

      expect(
        find.text('Das geht nur mit Verbindung zum Server.'),
        findsOneWidget,
      );
      expect(picture(), findsOneWidget);
      expect(app.left, isFalse);
    });

    testWidgets('chosen and left, asks first', (tester) async {
      picked = png;
      await app.show(tester, page());

      await tap(tester, 'Bild wählen');
      await tester.tap(find.byTooltip('Zurück'));
      await tester.pumpAndSettle();

      expect(find.text('Eingaben verwerfen?'), findsOneWidget);
    });
  });

  group('the Gravatar', () {
    testWidgets('is not offered where the server does not', (tester) async {
      app.server.ownEmail = 'ada@example.org';
      await app.show(tester, page());

      expect(button('Gravatar übernehmen'), findsNothing);
      expect(find.textContaining('Hash der Adresse'), findsNothing);
    });

    testWidgets('needs a saved address', (tester) async {
      app.server.gravatarAvailable = true;
      await app.show(tester, page());

      expect(canTap(tester, 'Gravatar übernehmen'), isFalse);
      expect(
        find.text(
          'Speichere zuerst deine E-Mail-Adresse, dann lässt sich dein '
          'Gravatar holen.',
        ),
        findsOneWidget,
      );
      // An address that is only typed is not saved yet.
      await tester.enterText(field('E-Mail'), 'ada@example.org');
      await tester.pump();
      expect(canTap(tester, 'Gravatar übernehmen'), isFalse);
    });

    testWidgets('is fetched at once, and the other entries stay', (
      tester,
    ) async {
      app.server
        ..gravatarAvailable = true
        ..gravatarHost = 'gravatar.com'
        ..ownEmail = 'ada@example.org'
        ..gravatarPicture = png;
      await app.show(tester, page());

      expect(
        find.textContaining(
          'Holt einmalig das Bild, das gravatar.com zu ada@example.org kennt',
        ),
        findsOneWidget,
      );
      await tester.enterText(field('Telefon'), '0221 1');
      await tester.pump();
      await tap(tester, 'Gravatar übernehmen');

      expect(app.server.bodies[fetch], {'email': 'ada@example.org'});
      expect(app.server.ownAvatarData, png);
      expect(find.text('Gravatar übernommen.'), findsOneWidget);
      expect(picture(), findsOneWidget);
      expect(find.widgetWithText(TextField, '0221 1'), findsOneWidget);
      expect(app.left, isFalse);
      // The picture is saved; the phone number still waits.
      await tapSave(tester);
      expect(app.server.bodies[patch], {'phone': '0221 1'});
    });

    testWidgets('names the service where it has nothing, and too many', (
      tester,
    ) async {
      app.server
        ..gravatarAvailable = true
        ..gravatarHost = 'gravatar.com'
        ..ownEmail = 'ada@example.org';
      await app.show(tester, page());

      await tap(tester, 'Gravatar übernehmen');
      expect(
        find.text('gravatar.com hat kein Bild zu deiner Adresse.'),
        findsOneWidget,
      );
      expect(picture(), findsNothing);

      app.server.failures.add((
        method: 'POST',
        path: fetch.substring(5),
        status: 429,
      ));
      await tap(tester, 'Gravatar übernehmen');
      expect(
        find.text(
          'Zu viele Abrufe. Bitte in ein paar Minuten noch einmal versuchen.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('gravatar.com hat kein Bild zu deiner Adresse.'),
        findsNothing,
      );
    });
  });

  testWidgets('in English', (tester) async {
    app.server
      ..ownBirthDate = '1990-12-10'
      ..gravatarAvailable = true;

    await app.show(tester, page(), locale: 'en');

    expect(button('Take a photo'), findsOneWidget);
    expect(button('Choose a picture'), findsOneWidget);
    expect(button('Use my Gravatar'), findsOneWidget);
    expect(
      find.text(
        'Save your email address first, then your Gravatar can be fetched.',
      ),
      findsOneWidget,
    );

    expect(find.text('My profile'), findsOneWidget);
    expect(find.text('Username'), findsOneWidget);
    expect(find.textContaining('Cannot be changed.'), findsOneWidget);
    expect(find.text('Colour'), findsOneWidget);
    expect(find.text('December 10, 1990'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
  });
}
