import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/areas/area_providers.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart';
import 'package:yuvomi_mobile/features/contacts/contacts_providers.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/features/share/share_providers.dart';
import 'package:yuvomi_mobile/features/share/share_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

Widget app(Widget child) => MaterialApp(
  locale: const Locale('de'),
  localizationsDelegates: const [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

const lists = [(id: 1, name: 'Wocheneinkauf'), (id: 2, name: 'Baumarkt')];

/// The page for something shared, with its data handed in.
void main() {
  group('text', () {
    (ShareTarget, ShareList?, String)? saved;

    Widget form({
      String text = 'Dinkelmehl https://laden.example/mehl',
      String subject = '',
      List<ShareTarget> targets = ShareTarget.values,
      List<ShareList> lists = lists,
      ShareTarget? start = ShareTarget.shopping,
      int? startList,
      String? failure,
    }) {
      saved = null;
      return app(
        ShareTextForm(
          text: text,
          subject: subject,
          targets: targets,
          lists: lists,
          startTarget: start,
          startList: startList,
          failure: failure,
          onSave: (target, list, text) => saved = (target, list, text),
        ),
      );
    }

    testWidgets('shows the text, the targets and what becomes of it', (
      tester,
    ) async {
      await tester.pumpWidget(form());

      expect(
        find.text('Dinkelmehl https://laden.example/mehl'),
        findsOneWidget,
      );
      expect(find.text('Einkauf'), findsOneWidget);
      expect(find.text('Aufgabe'), findsOneWidget);
      expect(find.text('Notiz'), findsOneWidget);
      expect(
        find.text(
          'Wird der Artikel „Dinkelmehl“. '
          'Der Link wird am Artikel hinterlegt.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('saves to the list chosen last time', (tester) async {
      await tester.pumpWidget(form(startList: 2));

      expect(find.text('Baumarkt'), findsOneWidget);
      await tester.tap(find.text('Speichern'));

      expect(saved!.$1, ShareTarget.shopping);
      expect(saved!.$2!.id, 2);
    });

    testWidgets('one list needs no choice', (tester) async {
      await tester.pumpWidget(form(lists: [lists.first]));

      expect(find.text('Liste'), findsNothing);
      await tester.tap(find.text('Speichern'));

      expect(saved!.$2!.id, 1);
    });

    testWidgets('another target says what becomes of the text there', (
      tester,
    ) async {
      await tester.pumpWidget(form(text: 'Steuer abgeben\nbis Freitag'));

      await tester.tap(find.text('Aufgabe'));
      await tester.pump();

      expect(
        find.text(
          'Wird die Aufgabe „Steuer abgeben“. '
          'Der ganze Text steht in der Beschreibung.',
        ),
        findsOneWidget,
      );
      expect(find.text('Liste'), findsNothing);
      await tester.tap(find.text('Speichern'));
      expect(saved!.$1, ShareTarget.task);
      expect(saved!.$2, isNull);
    });

    testWidgets('only the targets on offer are shown', (tester) async {
      await tester.pumpWidget(
        form(targets: [ShareTarget.task], start: ShareTarget.task),
      );

      expect(find.text('Einkauf'), findsNothing);
      expect(find.text('Notiz'), findsNothing);
    });

    testWidgets('says when the text is cut', (tester) async {
      await tester.pumpWidget(
        form(text: 'n' * 6000, start: ShareTarget.note, subject: 'Betreff'),
      );

      expect(
        find.text('Wird die Notiz „Betreff“ mit dem ganzen Text.'),
        findsOneWidget,
      );
      expect(
        find.text('Der Text ist zu lang und wird nach 5000 Zeichen gekürzt.'),
        findsOneWidget,
      );
    });

    testWidgets('empty text cannot be saved', (tester) async {
      await tester.pumpWidget(form());

      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      await tester.tap(find.text('Speichern'));

      expect(saved, isNull);
    });

    testWidgets('a failure stands above the text, which stays', (tester) async {
      await tester.pumpWidget(form(failure: 'Das geht nur mit Verbindung.'));

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(
        find.text('Dinkelmehl https://laden.example/mehl'),
        findsOneWidget,
      );
    });

    testWidgets('says so where the account may write nowhere', (tester) async {
      await tester.pumpWidget(form(targets: const [], start: null));

      expect(
        find.text('Mit diesem Konto lässt sich Text nirgends ablegen.'),
        findsOneWidget,
      );
      expect(find.text('Speichern'), findsNothing);
    });
  });

  group('a file', () {
    const file = SharedFile(
      path: '/cache/share/a.bin',
      name: 'Rechnung-11.pdf',
      size: 2048,
      mime: 'application/pdf',
    );
    String? uploaded;

    Widget form({
      SharedFile? file = file,
      bool mayUpload = true,
      String? failure,
    }) {
      uploaded = null;
      return app(
        ShareFileForm(
          file: file,
          mayUpload: mayUpload,
          failure: failure,
          onUpload: (file, name) => uploaded = name,
        ),
      );
    }

    testWidgets('shows the file and starts with its name', (tester) async {
      await tester.pumpWidget(form());

      expect(find.text('Rechnung-11.pdf'), findsOneWidget);
      expect(find.text('2,0 kB'), findsOneWidget);
      expect(find.text('Rechnung-11'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Rechnung November');
      await tester.tap(find.text('Hochladen'));

      expect(uploaded, 'Rechnung November');
    });

    testWidgets('a name is needed', (tester) async {
      await tester.pumpWidget(form());

      await tester.enterText(find.byType(TextField), ' ');
      await tester.pump();
      await tester.tap(find.text('Hochladen'));

      expect(uploaded, isNull);
    });

    testWidgets('an account that may not write documents is told', (
      tester,
    ) async {
      await tester.pumpWidget(form(mayUpload: false));

      expect(
        find.text('Mit diesem Konto lassen sich keine Dokumente hochladen.'),
        findsOneWidget,
      );
      expect(find.text('Hochladen'), findsNothing);
    });

    testWidgets('a file too large for the app is told', (tester) async {
      await tester.pumpWidget(form(file: null));

      expect(
        find.text('Die Datei ist zu groß, um sie an axTop Family zu teilen.'),
        findsOneWidget,
      );
    });

    testWidgets('a failure stands above the file, which stays', (tester) async {
      await tester.pumpWidget(
        form(failure: 'Der Server nimmt diese Art von Datei nicht an.'),
      );

      expect(
        find.text('Der Server nimmt diese Art von Datei nicht an.'),
        findsOneWidget,
      );
      expect(find.text('Hochladen'), findsOneWidget);
    });
  });

  group('a vCard', () {
    const text =
        'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Petra Özdemir\r\n'
        'TEL:+49 221 1234567\r\nEND:VCARD\r\n'
        'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Grundschule\r\nEND:VCARD';

    Widget shared({required bool mayFile}) => ProviderScope(
      overrides: [
        areaRowsProvider(contactsArea).overrideWith(
          (ref) => Stream.value([
            {'key': 'misc', 'name': null},
            {'id': 6, 'name': 'Grundschule', 'category': 'misc'},
          ]),
        ),
        contactWriterProvider.overrideWithValue(null),
      ],
      child: app(
        ShareCard(mayFile: mayFile, read: () async => text, onDone: (_) {}),
      ),
    );

    testWidgets('shows the contacts in it to choose from, instead of the '
        'upload', (tester) async {
      await tester.pumpWidget(shared(mayFile: true));
      await tester.pump();
      await tester.pump();

      expect(find.text('Petra Özdemir'), findsOneWidget);
      expect(find.text('+49 221 1234567'), findsOneWidget);
      expect(find.text('schon vorhanden'), findsOneWidget);
      expect(find.text('1 Kontakt anlegen'), findsOneWidget);
      expect(find.text('Hochladen'), findsNothing);
    });

    testWidgets('an account that may not file contacts is told', (
      tester,
    ) async {
      await tester.pumpWidget(shared(mayFile: false));
      await tester.pump();

      expect(
        find.text('Mit diesem Konto lassen sich keine Kontakte anlegen.'),
        findsOneWidget,
      );
      expect(find.text('Petra Özdemir'), findsNothing);
    });
  });
}
