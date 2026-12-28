import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/throttle.dart';
import 'package:yuvomi_mobile/core/areas/area_providers.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/contacts/contact_failure.dart';
import 'package:yuvomi_mobile/core/contacts/contact_writer.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart';
import 'package:yuvomi_mobile/core/contacts/vcard.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/features/contacts/contact_import_screen.dart';
import 'package:yuvomi_mobile/features/contacts/contacts_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

String card(List<String> lines) =>
    ['BEGIN:VCARD', 'VERSION:3.0', ...lines, 'END:VCARD'].join('\r\n');

final threeCards = [
  card(['N:Lovelace;Ada;;Lady;', 'TEL;TYPE=CELL:111', 'BDAY:1815-12-10']),
  card(['FN:Alan Turing', 'EMAIL:alan@example.org']),
  card(['FN:Grace Hopper']),
].join('\r\n');

/// A writer that files nothing and keeps what it was asked to file.
class RecordingWriter extends ContactWriter {
  RecordingWriter(AppDatabase db)
    : super(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: 'secret',
        ),
        store: AreaStore(db),
        refresh: () async {},
        refreshRights: () async {},
        sessionEnded: () async {},
      );

  final calls = <List<ContactToFile>>[];
  final answers = <ContactsCreated Function(int count)>[];

  @override
  Future<ContactsCreated> createAll(
    List<ContactToFile> entries, {
    void Function(int step, int total)? onProgress,
    bool Function() cancelled = neverCancelled,
    ThrottleWait wait = waitUnlessCancelled,
  }) async {
    calls.add(entries);
    return answers.removeAt(0)(entries.length);
  }
}

ContactsCreated all(int count) =>
    ContactsCreated()..filed.addAll([for (var i = 0; i < count; i++) i]);

/// The contacts of a vCard file to choose from, and the run that files
/// them.
void main() {
  Widget app(Widget child, {String locale = 'de'}) => MaterialApp(
    locale: Locale(locale),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );

  List<bool?> ticks(WidgetTester tester) => [
    for (final tile in tester.widgetList<CheckboxListTile>(
      find.byType(CheckboxListTile),
    ))
      tile.value,
  ];
  List<bool> locked(WidgetTester tester) => [
    for (final tile in tester.widgetList<CheckboxListTile>(
      find.byType(CheckboxListTile),
    ))
      tile.onChanged == null,
  ];
  bool buttonOff(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed == null;

  group('the choice', () {
    final runs = <List<int>>[];
    final done = <int>[];
    late List<
      Future<ContactsCreated> Function(
        List<int> places,
        void Function(int step, int total) onProgress,
        bool Function() cancelled,
      )
    >
    answers;

    Future<void> show(
      WidgetTester tester,
      String text, {
      Set<int> known = const {},
      String locale = 'de',
      int max = contactImportMax,
    }) async {
      tester.view.physicalSize = const Size(1080, 3000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      runs.clear();
      done.clear();
      await tester.pumpWidget(
        app(
          ContactImport(
            file: readVCards(text, max: max),
            known: known,
            run: (places, {required onProgress, required cancelled}) {
              runs.add(places);
              return answers.removeAt(0)(places, onProgress, cancelled);
            },
            onDone: done.add,
          ),
          locale: locale,
        ),
      );
      await tester.pump();
    }

    setUp(() => answers = []);

    testWidgets('shows every contact with its first number or address, '
        'ticked', (tester) async {
      await show(tester, threeCards);

      expect(
        find.text('Wähle, welche Kontakte aus der Datei angelegt werden.'),
        findsOneWidget,
      );
      expect(find.text('Lady Ada Lovelace'), findsOneWidget);
      expect(find.text('111'), findsOneWidget);
      expect(find.text('Alan Turing'), findsOneWidget);
      expect(find.text('alan@example.org'), findsOneWidget);
      expect(find.text('Grace Hopper'), findsOneWidget);
      expect(find.byIcon(Icons.cake_outlined), findsOneWidget);
      expect(ticks(tester), [true, true, true]);
      expect(find.text('3 Kontakte anlegen'), findsOneWidget);
      expect(find.text('Alle abwählen'), findsOneWidget);
      expect(find.textContaining('ausgelassen'), findsNothing);
    });

    testWidgets('a contact that is there already says so and stands '
        'unticked; it can be ticked all the same', (tester) async {
      await show(tester, threeCards, known: {1});

      expect(ticks(tester), [true, false, true]);
      expect(find.text('schon vorhanden'), findsOneWidget);
      expect(find.text('2 Kontakte anlegen'), findsOneWidget);
      expect(find.text('Alle auswählen'), findsOneWidget);

      await tester.tap(find.text('Alan Turing'));
      await tester.pump();
      expect(ticks(tester), [true, true, true]);
      expect(find.text('3 Kontakte anlegen'), findsOneWidget);
    });

    testWidgets('all can be unticked and ticked at once; without a choice '
        'the button does nothing', (tester) async {
      await show(tester, threeCards, known: {1});

      await tester.tap(find.text('Alle auswählen'));
      await tester.pump();
      expect(ticks(tester), [true, true, true]);

      await tester.tap(find.text('Alle abwählen'));
      await tester.pump();
      expect(ticks(tester), [false, false, false]);
      expect(find.text('Kontakte anlegen'), findsOneWidget);
      expect(buttonOff(tester), isTrue);

      await tester.tap(find.text('Grace Hopper'));
      await tester.pump();
      expect(find.text('1 Kontakt anlegen'), findsOneWidget);
      expect(buttonOff(tester), isFalse);
    });

    testWidgets('says what was cut, how many cards have no name and that '
        'more were in the file', (tester) async {
      await show(
        tester,
        [
          card(['FN:Lang', 'NOTE:${'n' * 6000}']),
          card(['FN:Zwei']),
          card(['TEL:1']),
          card(['FN:Drei']),
        ].join('\r\n'),
        max: 2,
      );

      expect(ticks(tester), [true, true]);
      expect(find.text('gekürzt'), findsOneWidget);
      expect(find.text('1 Karte ohne Namen ist ausgelassen.'), findsOneWidget);
      expect(
        find.text(
          'In der Datei stehen mehr als 500 Kontakte. Die übrigen sind '
          'ausgelassen.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a file without a contact that has a name says so', (
      tester,
    ) async {
      await show(tester, '${card(['TEL:1'])}\r\n${card(['TEL:2'])}');

      expect(
        find.text('In der Datei steht kein Kontakt mit Namen.'),
        findsOneWidget,
      );
      expect(
        find.text('2 Karten ohne Namen sind ausgelassen.'),
        findsOneWidget,
      );
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('files those chosen, in their order, and says how many '
        'when all went through', (tester) async {
      answers.add((places, _, _) async => all(places.length));
      await show(tester, threeCards);
      await tester.tap(find.text('Alan Turing'));
      await tester.pump();

      await tester.tap(find.text('2 Kontakte anlegen'));
      await tester.pump();
      await tester.pump();

      expect(runs.single, [0, 2]);
      expect(done.single, 2);
    });

    testWidgets('shows how far it is and lets the person end it', (
      tester,
    ) async {
      final answer = Completer<ContactsCreated>();
      late bool Function() asked;
      answers.add((places, onProgress, cancelled) {
        asked = cancelled;
        onProgress(2, 3);
        return answer.future;
      });
      await show(tester, threeCards);

      await tester.tap(find.text('3 Kontakte anlegen'));
      await tester.pump();

      expect(find.text('2 von 3 …'), findsOneWidget);
      expect(locked(tester), [true, true, true]);
      expect(asked(), isFalse);
      await tester.tap(find.text('Abbrechen'));
      await tester.pump();
      expect(asked(), isTrue);

      answer.complete(
        ContactsCreated()
          ..filed.add(0)
          ..cancelled = true,
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('1 von 3 angelegt. Abgebrochen.'), findsOneWidget);
      expect(find.text('angelegt'), findsOneWidget);
      expect(ticks(tester), [true, true, true]);
      expect(locked(tester), [true, false, false]);
      expect(find.text('2 Kontakte anlegen'), findsOneWidget);
      expect(done, isEmpty);
    });

    testWidgets('what is wrong with one contact stands at it, what ended '
        'the run above; another try sends only the rest', (tester) async {
      answers
        ..add(
          (places, _, _) async => ContactsCreated()
            ..filed.add(0)
            ..failed[1] = const ContactFailure(ContactFailureKind.invalid)
            ..stopped = const ContactFailure(ContactFailureKind.offline),
        )
        ..add((places, _, _) async => all(places.length));
      await show(tester, threeCards);

      await tester.tap(find.text('3 Kontakte anlegen'));
      await tester.pump();
      await tester.pump();

      expect(
        find.text('1 von 3 angelegt. Das geht nur mit Verbindung.'),
        findsOneWidget,
      );
      expect(
        find.text('Der Server nimmt die Eingaben so nicht an.'),
        findsOneWidget,
      );
      expect(done, isEmpty);

      await tester.tap(find.text('2 Kontakte anlegen'));
      await tester.pump();
      await tester.pump();

      expect(runs, [
        [0, 1, 2],
        [1, 2],
      ]);
      expect(done.single, 2);
    });

    testWidgets('speaks English', (tester) async {
      answers.add(
        (places, _, _) async => ContactsCreated()
          ..filed.add(0)
          ..cancelled = true,
      );
      await show(
        tester,
        '$threeCards\r\n${card(['TEL:1'])}',
        known: {1},
        locale: 'en',
      );

      expect(
        find.text('Choose which contacts from the file are added.'),
        findsOneWidget,
      );
      expect(find.text('already there'), findsOneWidget);
      expect(find.text('Select all'), findsOneWidget);
      expect(find.text('1 card without a name is left out.'), findsOneWidget);
      await tester.tap(find.text('Add 2 contacts'));
      await tester.pump();
      await tester.pump();
      expect(find.text('1 of 2 added. Cancelled.'), findsOneWidget);
      expect(find.text('added'), findsOneWidget);
      expect(find.text('Add 1 contact'), findsOneWidget);
    });
  });

  group('read against what the device holds', () {
    late AppDatabase db;
    late RecordingWriter writer;
    final done = <int>[];

    final rows = <Map<String, dynamic>>[
      {'key': 'doctor', 'name': null},
      {'key': 'nachbarn', 'name': 'Nachbarn'},
      {'key': 'misc', 'name': null},
      {'id': 5, 'name': 'Turing, Alan', 'category': 'misc'},
      {
        'id': 6,
        'name': 'Grace Brewster Hopper',
        'first_name': 'Grace',
        'last_name': 'Hopper',
        'category': 'misc',
      },
    ];

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      writer = RecordingWriter(db);
      done.clear();
    });
    tearDown(() => db.close());

    Future<void> show(
      WidgetTester tester,
      Future<String?> Function() read,
    ) async {
      tester.view.physicalSize = const Size(1080, 3000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            areaRowsProvider(contactsArea)
                .overrideWith((ref) => Stream.value(rows)),
            contactWriterProvider.overrideWithValue(writer),
          ],
          child: app(ContactImportLoader(read: read, onDone: done.add)),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();
    }

    testWidgets('who is there already by name is unticked; the category '
        'is known by its name in the language of the app', (tester) async {
      writer.answers.add(all);
      await show(
        tester,
        () async => [
          card(['N:Lovelace;Ada;;;', 'CATEGORIES:Arzt']),
          card(['FN:Alan Turing']),
          card(['N:Hopper;Grace;;;']),
          card(['FN:Neu Nachbar', 'CATEGORIES:nachbarn,Freunde']),
        ].join('\r\n'),
      );

      expect(ticks(tester), [true, false, false, true]);
      expect(find.text('schon vorhanden'), findsNWidgets(2));

      await tester.tap(find.text('2 Kontakte anlegen'));
      await tester.pump();
      await tester.pump();

      final sent = writer.calls.single;
      expect(sent.map((entry) => entry.draft.name), [
        'Ada Lovelace',
        'Neu Nachbar',
      ]);
      expect(sent.map((entry) => entry.draft.category), ['doctor', 'nachbarn']);
      expect(sent.map((entry) => entry.key).toSet(), hasLength(2));
      expect(done.single, 2);
    });

    testWidgets('a contact keeps its key from one try to the next', (
      tester,
    ) async {
      writer.answers
        ..add(
          (count) => ContactsCreated()
            ..filed.add(0)
            ..stopped = const ContactFailure(ContactFailureKind.unanswered),
        )
        ..add(all);
      await show(tester, () async => threeCards);
      // Two of the three are there already; the person wants them anyway.
      expect(ticks(tester), [true, false, false]);
      await tester.tap(find.text('Alle auswählen'));
      await tester.pump();

      await tester.tap(find.text('3 Kontakte anlegen'));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('1 von 3 angelegt.'), findsOneWidget);
      expect(find.textContaining('Es kam keine Antwort.'), findsOneWidget);

      await tester.tap(find.text('2 Kontakte anlegen'));
      await tester.pump();
      await tester.pump();

      final first = writer.calls.first;
      final second = writer.calls.last;
      expect(second.map((entry) => entry.draft.name), [
        'Alan Turing',
        'Grace Hopper',
      ]);
      expect(second.map((entry) => entry.key), [first[1].key, first[2].key]);
      expect(done.single, 2);
    });

    testWidgets('a file that cannot be read says so', (tester) async {
      await show(tester, () async => null);

      expect(find.text('Die Datei ließ sich nicht lesen.'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });
  });
}
