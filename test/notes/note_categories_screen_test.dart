import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/notes/note_failure.dart';
import 'package:yuvomi_mobile/core/notes/notes.dart';
import 'package:yuvomi_mobile/features/notes/note_categories_screen.dart';
import 'package:yuvomi_mobile/features/notes/note_category_picker.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The page of the categories of the notes, the sheet of one category and
/// the sheet that sorts a note.
void main() {
  const home = NoteCategory(id: 1, name: 'Haushalt', household: true);
  const trip = NoteCategory(
    id: 3,
    name: 'Urlaub',
    household: true,
    sortOrder: 1,
  );
  const own = NoteCategory(id: 2, name: 'Privat');
  const work = NoteCategory(id: 4, name: 'Arbeit', sortOrder: 1);
  const ideas = NoteCategory(id: 5, name: 'Ideen', sortOrder: 2);
  const categories = [home, trip, own, work, ideas];

  Future<void> pump(WidgetTester tester, Widget home, String locale) =>
      tester.pumpWidget(
        MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      );

  /// Drags the handle [from] onto the place of the handle [to].
  Future<void> drag(WidgetTester tester, int from, int to) async {
    final handles = find.byIcon(Icons.drag_handle);
    final start = tester.getCenter(handles.at(from));
    final end = tester.getCenter(handles.at(to));
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 1; i <= 10; i++) {
      await gesture.moveTo(
        Offset(start.dx, start.dy + (end.dy - start.dy - 20) * i / 10),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  group('the page', () {
    Future<void> show(
      WidgetTester tester, {
      List<NoteCategory> shown = categories,
      bool canWrite = true,
      bool canManageHousehold = false,
      List<NoteCategory>? opened,
      List<List<int>>? orders,
      NoteFailure? answer,
      String locale = 'de',
    }) async {
      await pump(
        tester,
        Scaffold(
          body: NoteCategoriesView(
            categories: shown,
            canWrite: canWrite,
            canManageHousehold: canManageHousehold,
            onOpen: (category) => opened?.add(category),
            onReorder: (order) async {
              orders?.add(order);
              return answer;
            },
          ),
        ),
        locale,
      );
      await tester.pump();
    }

    testWidgets('names those of the household and the personal ones apart, '
        'each with its sign', (tester) async {
      await show(tester);

      expect(find.text('Haushalt'), findsNWidgets(2));
      expect(find.text('Persönlich'), findsOneWidget);
      expect(find.byIcon(Icons.home_outlined), findsNWidgets(2));
      expect(find.byIcon(Icons.person_outline), findsNWidgets(3));
      expect(
        tester.getTopLeft(find.text('Urlaub')).dy,
        lessThan(tester.getTopLeft(find.text('Persönlich')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Privat')).dy,
        lessThan(tester.getTopLeft(find.text('Arbeit')).dy),
      );
      expect(find.bySemanticsLabel('Urlaub (Haushalt)'), findsOneWidget);
      expect(find.bySemanticsLabel('Privat (Persönlich)'), findsOneWidget);
    });

    testWidgets('without the right for those of the household only the '
        'personal ones open and move, and the page says so', (tester) async {
      final opened = <NoteCategory>[];
      await show(tester, opened: opened);

      expect(find.textContaining('aber nicht verwalten'), findsOneWidget);
      expect(find.byIcon(Icons.drag_handle), findsNWidgets(3));
      await tester.tap(find.text('Urlaub'));
      expect(opened, isEmpty);
      await tester.tap(find.text('Arbeit'));
      expect(opened.single, work);
    });

    testWidgets('with the right every category opens and moves', (
      tester,
    ) async {
      final opened = <NoteCategory>[];
      await show(tester, canManageHousehold: true, opened: opened);

      expect(find.textContaining('aber nicht verwalten'), findsNothing);
      expect(find.textContaining('Am Griff ziehen'), findsOneWidget);
      expect(find.byIcon(Icons.drag_handle), findsNWidgets(5));
      await tester.tap(find.text('Urlaub'));
      expect(opened.single, trip);
    });

    testWidgets('dragging a personal one up sends the numbers of all '
        'personal ones in the new order', (tester) async {
      final orders = <List<int>>[];
      await show(tester, orders: orders);

      await drag(tester, 2, 0);

      expect(orders.single, [5, 2, 4]);
    });

    testWidgets('dragging one of the household sends those of the '
        'household only', (tester) async {
      final orders = <List<int>>[];
      await show(tester, canManageHousehold: true, orders: orders);

      await drag(tester, 1, 0);

      expect(orders.single, [3, 1]);
    });

    testWidgets('an order the server did not take is said and the old one '
        'stays', (tester) async {
      await show(tester, answer: NoteFailure.offline);

      await drag(tester, 2, 0);

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Privat')).dy,
        lessThan(tester.getTopLeft(find.text('Ideen')).dy),
      );
    });

    testWidgets('an account that may only read can neither open nor '
        'drag', (tester) async {
      final opened = <NoteCategory>[];
      await show(
        tester,
        canWrite: false,
        canManageHousehold: true,
        opened: opened,
      );

      expect(find.byIcon(Icons.drag_handle), findsNothing);
      expect(find.textContaining('verwalte'), findsNothing);
      await tester.tap(find.text('Privat'));
      expect(opened, isEmpty);
    });

    testWidgets('says that there are none', (tester) async {
      await show(tester, shown: const []);

      expect(find.text('Noch keine Kategorien.'), findsOneWidget);
    });

    testWidgets('says the same in English', (tester) async {
      await show(tester, locale: 'en');

      expect(find.text('Household'), findsOneWidget);
      expect(find.text('Personal'), findsOneWidget);
      expect(find.textContaining('may not manage them'), findsOneWidget);
      expect(find.bySemanticsLabel('Privat (Personal)'), findsOneWidget);
    });
  });

  group('the sheet of a category', () {
    Future<void> open(
      WidgetTester tester, {
      NoteCategory? category,
      bool canChooseHousehold = false,
      List<(String, bool)>? saved,
      NoteFailure? answer,
      NoteFailure? deleteAnswer,
      List<int>? deleted,
    }) async {
      await pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (context) => NoteCategorySheet(
                  category: category,
                  canChooseHousehold: canChooseHousehold,
                  onSave: (name, household) async {
                    saved?.add((name, household));
                    return answer;
                  },
                  onDelete: category == null
                      ? null
                      : () async {
                          deleted?.add(category.id);
                          return deleteAnswer;
                        },
                ),
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
        'de',
      );
      await tester.tap(find.text('öffnen'));
      await tester.pumpAndSettle();
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
    }

    testWidgets('files a new personal category with its name and does not '
        'ask whose it is where there is no choice', (tester) async {
      final saved = <(String, bool)>[];
      await open(tester, saved: saved);

      expect(find.text('Neue Kategorie'), findsOneWidget);
      expect(find.text('Kategorietyp'), findsNothing);
      expect(find.text('Löschen'), findsNothing);
      await tester.enterText(find.byType(TextField), '  Ideen ');
      await save(tester);

      expect(saved.single, ('Ideen', false));
      expect(find.text('Neue Kategorie'), findsNothing);
    });

    testWidgets('with the right a new one can be the household\'s, and the '
        'sheet says what that means', (tester) async {
      final saved = <(String, bool)>[];
      await open(tester, canChooseHousehold: true, saved: saved);

      expect(find.text('Kategorietyp'), findsOneWidget);
      expect(
        find.textContaining('Persönliche Kategorien siehst'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'Garten');
      await tester.tap(find.text('Haushalt'));
      await tester.pump();
      await save(tester);

      expect(saved.single, ('Garten', true));
    });

    testWidgets('an empty name is not sent and said to be '
        'missing', (tester) async {
      final saved = <(String, bool)>[];
      await open(tester, saved: saved);

      await tester.enterText(find.byType(TextField), '   ');
      await save(tester);

      expect(saved, isEmpty);
      expect(find.text('Der Name fehlt.'), findsOneWidget);
    });

    testWidgets('renames a category, whose it is stays', (tester) async {
      final saved = <(String, bool)>[];
      await open(
        tester,
        category: trip,
        canChooseHousehold: true,
        saved: saved,
      );

      expect(find.text('Kategorie ändern'), findsOneWidget);
      expect(find.text('Kategorietyp'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Reisen');
      await save(tester);

      expect(saved.single, ('Reisen', true));
    });

    testWidgets('a name that stays sends nothing', (tester) async {
      final saved = <(String, bool)>[];
      await open(tester, category: own, saved: saved);

      await save(tester);

      expect(saved, isEmpty);
      expect(find.text('Kategorie ändern'), findsNothing);
    });

    testWidgets('a name that is taken is said at the name and the sheet '
        'stays', (tester) async {
      await open(tester, category: own, answer: NoteFailure.nameTaken);

      await tester.enterText(find.byType(TextField), 'Arbeit');
      await save(tester);

      expect(
        find.text('Eine Kategorie mit diesem Namen gibt es schon.'),
        findsOneWidget,
      );
      expect(find.text('Kategorie ändern'), findsOneWidget);
    });

    testWidgets('a refusal for those of the household is said and the '
        'sheet stays', (tester) async {
      await open(tester, category: home, answer: NoteFailure.householdRefused);

      await tester.enterText(find.byType(TextField), 'Zuhause');
      await save(tester);

      expect(
        find.text('Du darfst die Kategorien des Haushalts nicht verwalten.'),
        findsOneWidget,
      );
      expect(find.text('Kategorie ändern'), findsOneWidget);
    });

    testWidgets('asks before it deletes and says what happens to the '
        'notes', (tester) async {
      final deleted = <int>[];
      await open(tester, category: own, deleted: deleted);

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Kategorie „Privat“ löschen?'), findsOneWidget);
      expect(
        find.textContaining('Die Notizen selbst bleiben unverändert.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(deleted, isEmpty);
      expect(find.text('Kategorie ändern'), findsOneWidget);

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(deleted, [2]);
      expect(find.text('Kategorie ändern'), findsNothing);
    });

    testWidgets('a category somebody else deleted closes the sheet and is '
        'said', (tester) async {
      await open(tester, category: own, answer: NoteFailure.categoryGone);

      await tester.enterText(find.byType(TextField), 'Meins');
      await save(tester);

      expect(find.text('Kategorie ändern'), findsNothing);
      expect(find.text('Die Kategorie gibt es nicht mehr.'), findsOneWidget);
    });
  });

  group('the sheet that sorts a note', () {
    Future<void> open(
      WidgetTester tester, {
      Set<int> initial = const {1},
      List<Set<int>>? sent,
      NoteFailure? answer,
      NoteCategory? filed,
    }) async {
      await pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (context) => NoteCategoriesChoice(
                  categories: [...categories, ?filed],
                  initial: initial,
                  onSave: (chosen) async {
                    sent?.add(chosen);
                    return answer;
                  },
                  onNew: filed == null ? null : () async => filed,
                ),
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
        'de',
      );
      await tester.tap(find.text('öffnen'));
      await tester.pumpAndSettle();
    }

    bool chosen(WidgetTester tester, String name) => tester
        .widget<FilterChip>(find.widgetWithText(FilterChip, name))
        .selected;

    testWidgets('shows what the note carries and sends the whole '
        'choice', (tester) async {
      final sent = <Set<int>>[];
      await open(tester, sent: sent);

      expect(chosen(tester, 'Haushalt'), isTrue);
      expect(chosen(tester, 'Privat'), isFalse);
      await tester.tap(find.text('Privat'));
      await tester.pump();
      await tester.tap(find.text('Haushalt'));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(sent.single, {2});
      expect(find.text('Kategorien'), findsNothing);
    });

    testWidgets('a choice that stays sends nothing', (tester) async {
      final sent = <Set<int>>[];
      await open(tester, sent: sent);

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(sent, isEmpty);
      expect(find.text('Kategorien'), findsNothing);
    });

    testWidgets('a new category is chosen at once', (tester) async {
      const garden = NoteCategory(id: 9, name: 'Garten');
      final sent = <Set<int>>[];
      await open(tester, sent: sent, filed: garden);

      await tester.tap(find.text('Neue Kategorie'));
      await tester.pump();
      expect(chosen(tester, 'Garten'), isTrue);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(sent.single, {1, 9});
    });

    testWidgets('a refusal is said and the sheet stays with the '
        'choice', (tester) async {
      await open(tester, answer: NoteFailure.locked);

      await tester.tap(find.text('Privat'));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(find.text('Kategorien'), findsOneWidget);
      expect(chosen(tester, 'Privat'), isTrue);
      expect(find.byType(FilledButton), findsOneWidget);
    });
  });
}
