import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/notes/note_failure.dart';
import 'package:yuvomi_mobile/core/notes/notes.dart';
import 'package:yuvomi_mobile/features/notes/note_markdown_view.dart';
import 'package:yuvomi_mobile/features/notes/note_form_screen.dart';
import 'package:yuvomi_mobile/features/notes/note_screen.dart';
import 'package:yuvomi_mobile/features/notes/notes_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/core/members/member_pictures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the list of the notes, one note and the form show.
void main() {
  setUpAll(initializeDateFormatting);

  // Those of the household, then the personal one.
  const catalogue = [
    NoteCategory(id: 1, name: 'Haushalt', household: true),
    NoteCategory(id: 3, name: 'Urlaub', household: true, sortOrder: 1),
    NoteCategory(id: 2, name: 'Privat'),
  ];

  Note note(
    int id,
    String content, {
    String? title,
    bool pinned = false,
    bool private = false,
    bool locked = false,
    int by = 1,
    int minute = 0,
    List<String> categories = const [],
  }) => Note(
    id: id,
    title: title,
    content: content,
    color: '#CAD8E4',
    pinned: pinned,
    private: private,
    locked: locked,
    createdBy: by,
    creatorName: by == 1 ? 'Dev Admin' : 'Kind',
    updatedAt: DateTime.utc(2026, 11, 28, 11, minute),
    categories: [
      for (final name in categories)
        catalogue.firstWhere((c) => c.name == name),
    ],
  );

  final household = [
    note(
      1,
      'Name: Gast\nPasswort: sommer2026',
      title: 'WLAN Gäste',
      pinned: true,
      categories: ['Haushalt'],
    ),
    note(5, '- [ ] Lego\n- [x] Buch', title: 'Wunschzettel', by: 4, minute: 9),
    note(4, '1. Schuhe aus', title: 'Hausregeln', locked: true, minute: 8),
    note(3, 'Geschenkidee Fahrrad', private: true, minute: 7),
  ];

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    String locale = 'de',
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [memberPicturesProvider.overrideWithValue(const {})],
        child: MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: child,
        ),
      ),
    );
    await tester.pump();
  }

  group('the list', () {
    Widget list(
      List<Note> notes, {
      bool canWrite = true,
      List<Note>? opened,
      List<NoteCategory> categories = const [],
    }) => Scaffold(
      body: NotesList(
        notes: notes,
        categories: categories,
        userId: 1,
        canWrite: canWrite,
        onOpen: (note) => opened?.add(note),
      ),
    );

    // The chips of the categories: those that carry a house or a person.
    final categoryChips = find.ancestor(
      of: find.byWidgetPredicate(
        (w) =>
            w is Icon &&
            (w.icon == Icons.home_outlined || w.icon == Icons.person_outline),
      ),
      matching: find.byType(FilterChip),
    );

    testWidgets('offers the writers where there are two, each with initials, '
        'and shows the notes of the one chosen', (tester) async {
      await show(tester, list(household));
      FilterChip chip(String name) =>
          tester.widget(find.widgetWithText(FilterChip, name));

      expect(find.bySemanticsLabel('Erstellt von'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'Dev Admin'), findsOneWidget);
      expect(find.widgetWithText(CircleAvatar, 'DA'), findsOneWidget);
      expect(find.widgetWithText(CircleAvatar, 'K'), findsOneWidget);
      expect(
        tester.getTopLeft(find.widgetWithText(FilterChip, 'Dev Admin')).dx,
        lessThan(tester.getTopLeft(find.widgetWithText(FilterChip, 'Kind')).dx),
      );

      await tester.tap(find.widgetWithText(FilterChip, 'Kind'));
      await tester.pump();
      expect(chip('Kind').selected, isTrue);
      expect(find.text('Wunschzettel'), findsOneWidget);
      expect(find.text('WLAN Gäste'), findsNothing);

      await tester.tap(find.widgetWithText(FilterChip, 'Dev Admin'));
      await tester.pump();
      expect(chip('Kind').selected, isFalse);
      expect(chip('Dev Admin').selected, isTrue);
      expect(find.text('Wunschzettel'), findsNothing);
      expect(find.text('WLAN Gäste'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'Dev Admin'));
      await tester.pump();
      expect(chip('Dev Admin').selected, isFalse);
      expect(find.text('Wunschzettel'), findsOneWidget);
      expect(find.text('WLAN Gäste'), findsOneWidget);
    });

    testWidgets('with one writer there is no such filter, and the group is '
        'named in English', (tester) async {
      await show(
        tester,
        list([
          for (final n in household)
            if (n.createdBy == 1) n,
        ]),
      );
      expect(find.bySemanticsLabel('Erstellt von'), findsNothing);
      expect(find.widgetWithText(FilterChip, 'Dev Admin'), findsNothing);

      await show(tester, const SizedBox());
      await show(tester, list(household), locale: 'en');
      expect(find.bySemanticsLabel('Created by'), findsOneWidget);
    });

    testWidgets('the writer, a category and the search hold together', (
      tester,
    ) async {
      final notes = [
        ...household,
        note(6, 'Koffer', title: 'Reise', by: 4, categories: ['Haushalt']),
      ];
      await show(tester, list(notes, categories: catalogue));

      await tester.tap(find.widgetWithText(FilterChip, 'Kind'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilterChip, 'Haushalt'));
      await tester.pump();
      expect(find.text('Reise'), findsOneWidget);
      expect(find.text('Wunschzettel'), findsNothing);
      expect(find.text('WLAN Gäste'), findsNothing);
      // The categories on offer do not depend on who is chosen.
      expect(categoryChips, findsOneWidget);

      await tester.enterText(find.byType(TextField), 'lego');
      await tester.pump();
      expect(find.text('Nichts gefunden'), findsOneWidget);
    });

    testWidgets('a writer who has no note left no longer filters', (
      tester,
    ) async {
      await show(tester, list(household));
      await tester.tap(find.widgetWithText(FilterChip, 'Kind'));
      await tester.pump();
      expect(find.text('WLAN Gäste'), findsNothing);

      await show(
        tester,
        list([
          for (final n in household)
            if (n.createdBy == 1) n,
        ]),
      );

      expect(find.text('WLAN Gäste'), findsOneWidget);
      expect(find.byType(FilterChip), findsNothing);
    });

    testWidgets('shows the notes with their signs, the name on those of '
        'others and an entry of a checklist with its box', (tester) async {
      final opened = <Note>[];
      await show(tester, list(household, opened: opened));

      expect(find.text('WLAN Gäste'), findsOneWidget);
      expect(find.text('Haushalt'), findsOneWidget);
      expect(find.text('☐ Lego\n☑ Buch'), findsOneWidget);
      expect(find.text('von Kind'), findsOneWidget);
      expect(find.textContaining('von Dev Admin'), findsNothing);
      expect(find.byIcon(Icons.push_pin), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      expect(find.byIcon(Icons.visibility_off), findsOneWidget);

      await tester.tap(find.text('Wunschzettel'));
      expect(opened.single.id, 5);
    });

    testWidgets('offers the categories a note carries and shows the notes '
        'that carry every one chosen', (tester) async {
      final notes = [
        ...household,
        note(6, 'Koffer', title: 'Reise', categories: ['Haushalt', 'Privat']),
      ];
      await show(tester, list(notes, categories: catalogue));
      FilterChip chip(String name) =>
          tester.widget(find.widgetWithText(FilterChip, name));

      expect(categoryChips, findsNWidgets(2));
      expect(find.widgetWithText(FilterChip, 'Urlaub'), findsNothing);
      expect(find.bySemanticsLabel('Nach Kategorien filtern'), findsOneWidget);
      expect(find.bySemanticsLabel('Privat (Persönlich)'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'Haushalt'));
      await tester.pump();
      expect(chip('Haushalt').selected, isTrue);
      expect(find.text('WLAN Gäste'), findsOneWidget);
      expect(find.text('Reise'), findsOneWidget);
      expect(find.text('Wunschzettel'), findsNothing);

      await tester.tap(find.widgetWithText(FilterChip, 'Privat'));
      await tester.pump();
      expect(find.text('WLAN Gäste'), findsNothing);
      expect(find.text('Reise'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'Privat'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilterChip, 'Haushalt'));
      await tester.pump();
      expect(find.text('Wunschzettel'), findsOneWidget);
    });

    testWidgets('the filter and the search hold together', (tester) async {
      final notes = [
        ...household,
        note(6, 'Koffer', title: 'Reise', categories: ['Haushalt']),
      ];
      await show(tester, list(notes, categories: catalogue));

      await tester.tap(find.widgetWithText(FilterChip, 'Haushalt'));
      await tester.enterText(find.byType(TextField), 'koffer');
      await tester.pump();

      expect(find.text('Reise'), findsOneWidget);
      expect(find.text('WLAN Gäste'), findsNothing);
    });

    testWidgets('nothing is offered where no note carries a category, and a '
        'chosen one stays to be let go', (tester) async {
      await show(tester, list([note(7, 'Ohne')], categories: catalogue));
      expect(find.byType(FilterChip), findsNothing);

      await show(tester, list(household, categories: catalogue));
      await tester.tap(find.widgetWithText(FilterChip, 'Haushalt'));
      await tester.pump();
      await show(tester, list([note(7, 'Ohne')], categories: catalogue));

      expect(find.widgetWithText(FilterChip, 'Haushalt'), findsOneWidget);
      expect(find.text('Nichts gefunden'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilterChip, 'Haushalt'));
      await tester.pump();
      expect(find.text('Ohne'), findsOneWidget);
      expect(find.byType(FilterChip), findsNothing);
    });

    testWidgets('a category that is gone no longer filters', (tester) async {
      await show(tester, list(household, categories: catalogue));
      await tester.tap(find.widgetWithText(FilterChip, 'Haushalt'));
      await tester.pump();
      expect(find.text('Wunschzettel'), findsNothing);

      await show(
        tester,
        list([
          for (final n in household)
            note(n.id, n.content, title: n.title, by: n.createdBy ?? 1),
        ], categories: const []),
      );

      expect(find.text('Wunschzettel'), findsOneWidget);
      expect(categoryChips, findsNothing);
    });

    testWidgets('searches title and text and says where nothing is '
        'found', (tester) async {
      await show(tester, list(household));

      await tester.enterText(find.byType(TextField), 'pass');
      await tester.pump();
      expect(find.text('WLAN Gäste'), findsOneWidget);
      expect(find.text('Wunschzettel'), findsNothing);

      await tester.enterText(find.byType(TextField), 'gibt es nicht');
      await tester.pump();
      expect(find.text('Nichts gefunden'), findsOneWidget);
    });

    testWidgets('says that there are none, with the way to the first one '
        'only for who may write', (tester) async {
      await show(tester, list(const []));
      expect(find.text('Noch keine Notizen'), findsOneWidget);
      expect(find.textContaining('Neue Notiz'), findsOneWidget);

      await show(tester, list(const [], canWrite: false));
      expect(find.text('Noch keine Notizen'), findsOneWidget);
      expect(find.textContaining('Neue Notiz'), findsNothing);
    });

    testWidgets('says the same in English', (tester) async {
      await show(tester, list(household), locale: 'en');
      expect(find.text('by Kind'), findsOneWidget);
      expect(find.text('Search notes'), findsOneWidget);
    });
  });

  test('a card shows the beginning of the text without its marks: an entry '
      'of a list with its dot or number, one of a checklist with its box, no '
      'line across', () {
    expect(
      notePreview(
        '# Urlaub\n\n- **Pässe**\n- [x] Tickets\n---\n1. *Koffer*\n'
        '> Zitat\nZeile `a`\nZeile sieben',
      ),
      'Urlaub\n• Pässe\n☑ Tickets\n1. Koffer\nZitat\nZeile a',
    );
    expect(
      notePreview('[Rezept](https://example.org) und <u>mehr</u>'),
      'Rezept und mehr',
    );
  });

  test('a card sets in what stands inside another list and shows code as it '
      'is written', () {
    expect(
      notePreview(
        '- Obst\n  - Äpfel\n    1. Boskoop\n      - [x] da\n```\na **b**\n```',
      ),
      '• Obst\n\u2003• Äpfel\n\u2003\u20031. Boskoop\n'
      '\u2003\u2003\u2003☑ da\na **b**',
    );
  });

  group('one note', () {
    final packing = note(
      2,
      'Für den Urlaub:\n- [ ] Pässe\n- [x] Sonnencreme\n\nBlumen gießen.',
      title: 'Packliste Urlaub',
      categories: ['Haushalt'],
    );

    Widget view(
      Note note, {
      bool canCheck = true,
      bool canCheckDeep = true,
      bool foreign = false,
      List<(int, bool)>? ticked,
      Future<bool> Function(Uri uri)? open,
    }) => Scaffold(
      body: NoteView(
        note: note,
        foreign: foreign,
        canCheck: canCheck,
        canCheckDeep: canCheckDeep,
        onCheck: (line, checked) => ticked?.add((line.index, checked)),
        open: open ?? (uri) async => true,
      ),
    );

    /// The stretches of the text that reads [whole].
    List<TextSpan> stretches(WidgetTester tester, String whole) {
      final shown = tester.widget<Text>(find.text(whole));
      return (shown.textSpan! as TextSpan).children!.cast<TextSpan>();
    }

    /// How the stretch [part] of the text that reads [whole] is shown.
    TextStyle styleOf(WidgetTester tester, String whole, String part) =>
        stretches(tester, whole).firstWhere((span) => span.text == part).style!;

    testWidgets('shows its text, the entries of the checklist as boxes, who '
        'wrote it and its categories', (tester) async {
      final ticked = <(int, bool)>[];
      await show(tester, view(packing, ticked: ticked));

      expect(find.text('Packliste Urlaub'), findsOneWidget);
      expect(find.text('Für den Urlaub:'), findsOneWidget);
      expect(find.text('Blumen gießen.'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNWidgets(2));
      expect(
        find.textContaining('von Dev Admin · Geändert am'),
        findsOneWidget,
      );
      expect(find.text('Haushalt'), findsOneWidget);

      await tester.tap(find.text('Pässe'));
      await tester.tap(find.text('Sonnencreme'));
      expect(ticked, [(1, true), (2, false)]);
    });

    testWidgets('a list inside a list stands further in, and code keeps its '
        'signs', (tester) async {
      await show(
        tester,
        view(
          note(
            9,
            '- Obst\n  - Apfel\n- [ ] Koffer\n  - [ ] Hemd\n'
            '```\na **b**\n```',
          ),
        ),
      );

      double left(String text) => tester.getTopLeft(find.text(text)).dx;
      expect(left('Apfel') - left('Obst'), 24);
      expect(left('Hemd') - left('Koffer'), 24);
      expect(
        tester.widget<Text>(find.text('a **b**')).style?.fontFamily,
        'monospace',
      );
    });

    testWidgets('an entry far in takes a tap only where the server ticks '
        'it', (tester) async {
      final far = note(9, '- [ ] Koffer\n    - [ ] Hemd');
      final ticked = <(int, bool)>[];
      await show(tester, view(far, ticked: ticked, canCheckDeep: false));
      await tester.tap(find.text('Koffer'));
      await tester.tap(find.text('Hemd'));
      expect(ticked, [(0, true)]);

      await show(tester, view(far, ticked: ticked));
      await tester.tap(find.text('Hemd'));
      expect(ticked, [(0, true), (1, true)]);
    });

    testWidgets('names its categories with whose they are', (tester) async {
      await show(
        tester,
        view(note(8, 'Koffer', categories: ['Haushalt', 'Privat'])),
      );

      expect(find.byIcon(Icons.home_outlined), findsOneWidget);
      expect(find.byIcon(Icons.person_outline), findsOneWidget);
      expect(find.bySemanticsLabel('Haushalt (Haushalt)'), findsOneWidget);
      expect(find.bySemanticsLabel('Privat (Persönlich)'), findsOneWidget);
    });

    testWidgets('a note somebody else locked says so and its boxes do not '
        'take a tap', (tester) async {
      final ticked = <(int, bool)>[];
      await show(
        tester,
        view(
          note(6, '- [ ] Zimmer aufräumen', locked: true, by: 4),
          canCheck: false,
          foreign: true,
          ticked: ticked,
        ),
      );

      expect(find.text('Gesperrt'), findsOneWidget);
      expect(
        find.textContaining('Nur wer sie geschrieben hat'),
        findsOneWidget,
      );
      await tester.tap(find.text('Zimmer aufräumen'));
      expect(ticked, isEmpty);
    });

    testWidgets('an own locked note says nothing about who may change '
        'it', (tester) async {
      await show(tester, view(note(4, 'Schuhe aus', locked: true)));
      expect(find.textContaining('Nur wer sie geschrieben hat'), findsNothing);
    });

    testWidgets('a heading and what is bold stand without their '
        'signs', (tester) async {
      await show(
        tester,
        view(note(7, '## Einkauf\nBis **Freitag** erledigen')),
      );

      expect(find.text('Einkauf'), findsOneWidget);
      expect(find.text('Bis Freitag erledigen'), findsOneWidget);
      expect(
        styleOf(tester, 'Bis Freitag erledigen', 'Freitag').fontWeight,
        FontWeight.bold,
      );
      expect(
        styleOf(tester, 'Bis Freitag erledigen', 'Bis ').fontWeight,
        isNull,
      );
      expect(find.textContaining('#'), findsNothing);
      expect(find.textContaining('*'), findsNothing);
    });

    testWidgets('italic, struck and underlined text is shown so', (
      tester,
    ) async {
      const whole = 'kursiv weg unten';
      await show(tester, view(note(7, '*kursiv* ~~weg~~ <u>unten</u>')));

      expect(styleOf(tester, whole, 'kursiv').fontStyle, FontStyle.italic);
      expect(
        styleOf(tester, whole, 'weg').decoration,
        TextDecoration.lineThrough,
      );
      expect(
        styleOf(tester, whole, 'unten').decoration,
        TextDecoration.underline,
      );
    });

    testWidgets('entries of a list stand with a dot, numbered ones count '
        'from 1', (tester) async {
      await show(
        tester,
        view(note(7, '- Milch\n- Brot\n\n1. Erstens\n5. Zweitens')),
      );

      expect(find.text('•'), findsNWidgets(2));
      expect(find.text('Milch'), findsOneWidget);
      expect(find.text('Brot'), findsOneWidget);
      expect(find.text('1.'), findsOneWidget);
      expect(find.text('2.'), findsOneWidget);
      expect(find.text('Zweitens'), findsOneWidget);
      expect(find.text('5.'), findsNothing);
    });

    testWidgets('an entry of a checklist carries its marks and takes a '
        'tap', (tester) async {
      final ticked = <(int, bool)>[];
      await show(
        tester,
        view(note(7, 'Einkauf:\n- [ ] *Bio*-Eier'), ticked: ticked),
      );

      expect(find.byType(CheckboxListTile), findsOneWidget);
      expect(styleOf(tester, 'Bio-Eier', 'Bio').fontStyle, FontStyle.italic);

      await tester.tap(find.text('Bio-Eier'));
      expect(ticked, [(1, true)]);
    });

    testWidgets('a quote stands apart and a line across is a line', (
      tester,
    ) async {
      await show(tester, view(note(7, '> Nicht vergessen\n---\nEnde')));

      expect(find.text('Nicht vergessen'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(NoteMarkdown),
          matching: find.byType(Divider),
        ),
        findsOneWidget,
      );
      expect(find.text('Ende'), findsOneWidget);
      expect(find.textContaining('---'), findsNothing);
      expect(find.textContaining('>'), findsNothing);
    });

    testWidgets('code keeps its signs', (tester) async {
      await show(tester, view(note(7, 'Tippe `**kein** Fett`')));

      expect(
        styleOf(tester, 'Tippe **kein** Fett', '**kein** Fett').fontFamily,
        'monospace',
      );
    });

    testWidgets('a tap on a link hands its address to another app', (
      tester,
    ) async {
      final opened = <Uri>[];
      await show(
        tester,
        view(
          note(7, 'Siehe [Rezept](https://example.org/r) dort'),
          open: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      );

      expect(find.text('Siehe Rezept dort'), findsOneWidget);
      await tester.tapOnText(find.textRange.ofSubstring('Rezept'));
      await tester.pump();

      expect(opened, [Uri.parse('https://example.org/r')]);
      expect(find.byType(SnackBar), findsNothing);

      await tester.tapOnText(find.textRange.ofSubstring('Siehe'));
      await tester.pump();
      expect(opened, hasLength(1));
    });

    testWidgets('says so where nothing on the device opens the link', (
      tester,
    ) async {
      var answers = 0;
      await show(
        tester,
        view(
          note(7, '[Mail](mailto:a@example.org)'),
          open: (uri) async {
            if (answers++ == 0) return false;
            throw StateError('no app');
          },
        ),
      );

      for (var tries = 0; tries < 2; tries++) {
        await tester.tapOnText(find.textRange.ofSubstring('Mail'));
        await tester.pump();
        expect(
          find.text('Auf diesem Gerät kann nichts diesen Link öffnen.'),
          findsOneWidget,
        );
      }
      expect(answers, 2);
    });

    testWidgets('a link to anything but a web or a mail address stays as '
        'it is written and takes no tap', (tester) async {
      const written = '[Klick](javascript:alert(1))';
      final opened = <Uri>[];
      await show(
        tester,
        view(
          note(7, written),
          open: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      );

      expect(find.text(written), findsOneWidget);
      expect(
        stretches(tester, written).every((span) => span.recognizer == null),
        isTrue,
      );
      await tester.tapOnText(find.textRange.ofSubstring('Klick'));
      await tester.pump();
      expect(opened, isEmpty);
    });

    testWidgets('the text can be marked across the whole note', (tester) async {
      await show(tester, view(note(7, '# Kopf\nText')));
      expect(find.byType(SelectionArea), findsOneWidget);
    });
  });

  group('the form', () {
    Widget form({
      NoteDraft initial = const NoteDraft(color: '#EFE3BE'),
      bool canSetPrivate = true,
      bool canSetLock = true,
      List<NoteDraft>? sent,
      NoteFailure? answer,
      VoidCallback? onSaved,
      List<NoteCategory> categories = const [],
      Future<NoteCategory?> Function()? onNewCategory,
    }) => NoteForm(
      title: 'Neue Notiz',
      initial: initial,
      canSetPrivate: canSetPrivate,
      canSetLock: canSetLock,
      categories: categories,
      onNewCategory: onNewCategory,
      onSave: (draft) async {
        sent?.add(draft);
        return answer;
      },
      onSaved: onSaved ?? () {},
    );

    testWidgets('does not send an empty text and says that it is '
        'missing', (tester) async {
      final sent = <NoteDraft>[];
      await show(tester, form(sent: sent));

      await tester.tap(find.text('Speichern'));
      await tester.pump();

      expect(sent, isEmpty);
      expect(find.text('Der Text fehlt.'), findsOneWidget);
    });

    testWidgets('sends title, text, the colour chosen and who sees '
        'it', (tester) async {
      final sent = <NoteDraft>[];
      var saved = 0;
      await show(tester, form(sent: sent, onSaved: () => saved++));

      await tester.enterText(find.byType(TextField).first, 'Einkauf');
      await tester.enterText(find.byType(TextField).last, '- [ ] Milch');
      await tester.tap(find.bySemanticsLabel('Farbe 3'));
      await tester.tap(find.text('Nur für mich'));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pump();

      final draft = sent.single;
      expect(
        (draft.title, draft.content, draft.color, draft.private),
        ('Einkauf', '- [ ] Milch', noteColors[2], true),
      );
      expect(saved, 1);
    });

    testWidgets('offers the categories with whose they are and sends those '
        'chosen', (tester) async {
      final sent = <NoteDraft>[];
      await show(tester, form(sent: sent, categories: catalogue));

      expect(find.byType(FilterChip), findsNWidgets(3));
      expect(find.bySemanticsLabel('Urlaub (Haushalt)'), findsOneWidget);
      expect(find.text('Neue Kategorie'), findsNothing);
      await tester.enterText(find.byType(TextField).last, 'Koffer');
      await tester.tap(find.widgetWithText(FilterChip, 'Urlaub'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilterChip, 'Privat'));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pump();

      expect(sent.single.categoryIds, {3, 2});
    });

    testWidgets('shows what the note carries and lets a category '
        'go', (tester) async {
      final sent = <NoteDraft>[];
      await show(
        tester,
        form(
          initial: const NoteDraft(content: 'Koffer', categoryIds: {1, 2}),
          sent: sent,
          categories: catalogue,
        ),
      );
      FilterChip chip(String name) =>
          tester.widget(find.widgetWithText(FilterChip, name));

      expect(chip('Haushalt').selected, isTrue);
      expect(chip('Privat').selected, isTrue);
      expect(chip('Urlaub').selected, isFalse);
      await tester.tap(find.widgetWithText(FilterChip, 'Haushalt'));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pump();

      expect(sent.single.categoryIds, {2});
    });

    testWidgets('a new category is chosen at once, and without categories '
        'the form says so', (tester) async {
      const garden = NoteCategory(id: 9, name: 'Garten');
      final sent = <NoteDraft>[];
      var asked = 0;
      await show(
        tester,
        form(
          sent: sent,
          onNewCategory: () async {
            asked++;
            return garden;
          },
        ),
      );

      expect(find.text('Noch keine Kategorien.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Beet');
      await tester.tap(find.text('Neue Kategorie'));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pump();

      expect(asked, 1);
      expect(sent.single.categoryIds, {9});
    });

    group('the bar for the marks', () {
      TextField field(WidgetTester tester) =>
          tester.widget(find.byType(TextField).last);

      /// Writes [text] into the field and marks it from [from] to [to].
      Future<void> write(
        WidgetTester tester,
        String text, {
        required int from,
        required int to,
      }) async {
        await tester.tap(find.byType(TextField).last);
        await tester.pump();
        await tester.enterText(find.byType(TextField).last, text);
        field(tester).controller!.selection = TextSelection(
          baseOffset: from,
          extentOffset: to,
        );
        await tester.pump();
      }

      testWidgets('stands below the fields as long as the cursor is in the '
          'text', (tester) async {
        await show(tester, form());
        expect(find.byTooltip('Fett'), findsNothing);

        await tester.tap(find.byType(TextField).last);
        await tester.pump();
        for (final name in const [
          'Fett',
          'Kursiv',
          'Unterstrichen',
          'Durchgestrichen',
          'Überschrift',
          'Aufzählung',
          'Nummerierte Liste',
          'Checkliste',
          'Link',
          'Code',
          'Zitat',
          'Trennlinie',
        ]) {
          expect(find.byTooltip(name), findsOneWidget, reason: name);
        }
        expect(find.bySemanticsLabel('Textformatierung'), findsOneWidget);

        expect(
          tester.getTopLeft(find.byTooltip('Fett')).dy,
          greaterThan(tester.getBottomLeft(find.byType(ListView)).dy - 1),
        );

        await tester.tap(find.byType(TextField).first);
        await tester.pump();
        expect(find.byTooltip('Fett'), findsNothing);
      });

      testWidgets('the field keeps the focus and what is typed when the bar '
          'comes', (tester) async {
        await show(tester, form());

        await tester.enterText(find.byType(TextField).last, 'Milch');
        await tester.pump();

        expect(find.byTooltip('Fett'), findsOneWidget);
        expect(field(tester).controller!.text, 'Milch');
        expect(field(tester).focusNode!.hasFocus, isTrue);
        tester.testTextInput.enterText('Milch und Brot');
        await tester.pump();
        expect(field(tester).controller!.text, 'Milch und Brot');
      });

      testWidgets('a button puts its marks around what is marked, which '
          'stays marked, and the field keeps the focus', (tester) async {
        await show(tester, form());
        await write(tester, 'sehr wichtig', from: 5, to: 12);

        await tester.tap(find.byTooltip('Fett'));
        await tester.pump();

        final shown = field(tester);
        expect(shown.controller!.text, 'sehr **wichtig**');
        expect(
          (shown.controller!.selection.start, shown.controller!.selection.end),
          (7, 14),
        );
        expect(shown.focusNode!.hasFocus, isTrue);
      });

      testWidgets('without marked text a word to type over stands there, '
          'in the language of the app', (tester) async {
        await show(tester, form());
        await write(tester, '', from: 0, to: 0);
        await tester.tap(find.byTooltip('Link'));
        await tester.pump();
        expect(field(tester).controller!.text, '[Linktext](url)');
        expect(
          field(tester).controller!.selection.textInside('[Linktext](url)'),
          'Linktext',
        );

        await show(tester, const SizedBox());
        await show(tester, form(), locale: 'en');
        await write(tester, '', from: 0, to: 0);
        await tester.tap(find.byTooltip('Link'));
        await tester.pump();
        expect(field(tester).controller!.text, '[Link text](url)');
        expect(find.byTooltip('Bullet list'), findsOneWidget);
        expect(find.bySemanticsLabel('Text formatting'), findsOneWidget);
      });

      testWidgets('what the bar wrote is what is sent', (tester) async {
        final sent = <NoteDraft>[];
        await show(tester, form(sent: sent));
        await write(tester, 'Milch\nBrot', from: 0, to: 10);

        await tester.tap(find.byTooltip('Checkliste'));
        await tester.pump();
        await tester.tap(find.text('Speichern'));
        await tester.pump();

        expect(sent.single.content, '- [ ] Milch\n- [ ] Brot');
      });

      testWidgets('the heading goes one level down with every tap', (
        tester,
      ) async {
        await show(tester, form());
        await write(tester, 'Einkauf', from: 3, to: 3);

        await tester.tap(find.byTooltip('Überschrift'));
        await tester.pump();
        expect(field(tester).controller!.text, '## Einkauf');
        await tester.tap(find.byTooltip('Überschrift'));
        await tester.pump();
        expect(field(tester).controller!.text, '### Einkauf');
        await tester.tap(find.byTooltip('Überschrift'));
        await tester.pump();
        expect(field(tester).controller!.text, 'Einkauf');
      });

      testWidgets('with a keyboard Ctrl+B, Ctrl+I and Ctrl+U do the same as '
          'the first three buttons', (tester) async {
        await show(tester, form());
        await write(tester, 'a', from: 0, to: 1);

        for (final key in const [
          LogicalKeyboardKey.keyB,
          LogicalKeyboardKey.keyI,
          LogicalKeyboardKey.keyU,
        ]) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
          await tester.sendKeyEvent(key);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
          await tester.pump();
        }

        expect(field(tester).controller!.text, '***<u>a</u>***');
      });
    });

    testWidgets('a failure is said and leaves the form as it '
        'is', (tester) async {
      var saved = 0;
      await show(
        tester,
        form(answer: NoteFailure.offline, onSaved: () => saved++),
      );

      await tester.enterText(find.byType(TextField).last, 'Bleibt stehen');
      await tester.tap(find.text('Speichern'));
      await tester.pump();

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('Bleibt stehen'), findsOneWidget);
      expect(saved, 0);
      // The cursor stays where the person was writing, and so does the bar.
      final field = tester.widget<TextField>(find.byType(TextField).last);
      expect(field.focusNode!.hasFocus, isTrue);
      expect(find.byTooltip('Fett'), findsOneWidget);
    });

    testWidgets('who sees the note cannot be changed on a note of somebody '
        'else, and its own colour stays on offer', (tester) async {
      final sent = <NoteDraft>[];
      await show(
        tester,
        form(
          initial: const NoteDraft(
            title: 'Wunschzettel',
            content: '- [ ] Lego',
            color: '#FFEB3B',
          ),
          canSetPrivate: false,
          sent: sent,
        ),
      );

      expect(find.bySemanticsLabel('Farbe 9'), findsOneWidget);
      await tester.tap(find.text('Nur für mich'));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pump();

      expect(sent.single.private, isFalse);
      expect(sent.single.color, '#FFEB3B');
    });

    SwitchListTile lock(WidgetTester tester) => tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Bearbeiten sperren'),
    );

    testWidgets('offers to lock the note, says what that means and sends '
        'it', (tester) async {
      final sent = <NoteDraft>[];
      await show(tester, form(sent: sent));

      expect(
        find.textContaining('Nur du und Administratoren können'),
        findsOneWidget,
      );
      expect(lock(tester).value, isFalse);

      await tester.enterText(find.byType(TextField).last, 'Hausregeln');
      await tester.ensureVisible(find.text('Bearbeiten sperren'));
      await tester.tap(find.text('Bearbeiten sperren'));
      await tester.pump();
      expect(lock(tester).value, isTrue);
      await tester.tap(find.text('Speichern'));
      await tester.pump();

      expect(sent.single.locked, isTrue);
    });

    testWidgets('shows the lock of an own note and lifts it', (tester) async {
      final sent = <NoteDraft>[];
      await show(
        tester,
        form(
          initial: const NoteDraft(content: 'Hausregeln', locked: true),
          sent: sent,
        ),
      );

      expect(lock(tester).value, isTrue);
      await tester.ensureVisible(find.text('Bearbeiten sperren'));
      await tester.tap(find.text('Bearbeiten sperren'));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pump();

      expect(sent.single.locked, isFalse);
    });

    testWidgets('the lock cannot be changed on a note of somebody '
        'else', (tester) async {
      final sent = <NoteDraft>[];
      await show(
        tester,
        form(
          initial: const NoteDraft(content: '- [ ] Lego'),
          canSetPrivate: false,
          canSetLock: false,
          sent: sent,
        ),
      );

      expect(lock(tester).onChanged, isNull);
      await tester.ensureVisible(find.text('Bearbeiten sperren'));
      await tester.tap(find.text('Bearbeiten sperren'));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pump();

      expect(sent.single.locked, isFalse);
    });

    testWidgets('a note somebody else locked in the meantime is said and '
        'the form stays as it is', (tester) async {
      var saved = 0;
      await show(
        tester,
        form(
          initial: const NoteDraft(content: '- [ ] Lego'),
          canSetPrivate: false,
          canSetLock: false,
          answer: NoteFailure.locked,
          onSaved: () => saved++,
        ),
      );

      await tester.enterText(find.byType(TextField).last, '- [ ] Lego Technic');
      await tester.tap(find.text('Speichern'));
      await tester.pump();

      expect(find.textContaining('gesperrt'), findsOneWidget);
      expect(find.text('- [ ] Lego Technic'), findsOneWidget);
      expect(saved, 0);
    });

    testWidgets('says the lock in English', (tester) async {
      await show(tester, form(), locale: 'en');

      expect(find.text('Lock editing'), findsOneWidget);
      expect(
        find.textContaining('Only you and administrators can change'),
        findsOneWidget,
      );
    });
  });
}
