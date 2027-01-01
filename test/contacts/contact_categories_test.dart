import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/contacts/contact_failure.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart';
import 'package:yuvomi_mobile/features/contacts/contact_categories_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The page of the categories of the contacts and the sheet of one.
void main() {
  const school = ContactCategory(key: 'school', color: 'var(--color-warning)');
  const categories = [
    ContactCategory(key: 'doctor', name: 'Arzt'),
    school,
    ContactCategory(key: 'misc'),
    ContactCategory(key: 'nachbarn', name: 'Nachbarn'),
  ];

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

  group('the list', () {
    Future<void> show(
      WidgetTester tester, {
      bool canWrite = true,
      List<ContactCategory>? opened,
      List<List<String>>? orders,
      ContactFailure? answer,
      String locale = 'de',
    }) async {
      await pump(
        tester,
        Scaffold(
          body: ContactCategoriesView(
            categories: categories,
            canWrite: canWrite,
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

    testWidgets('names the categories in the order of the household and '
        'opens one at a tap', (tester) async {
      final opened = <ContactCategory>[];
      await show(tester, opened: opened);

      final names = ['Arzt', 'Schule', 'Sonstiges', 'Nachbarn'];
      for (final name in names) {
        expect(find.text(name), findsOneWidget);
      }
      expect(
        tester.getTopLeft(find.text('Schule')).dy,
        lessThan(tester.getTopLeft(find.text('Sonstiges')).dy),
      );
      await tester.tap(find.text('Schule'));
      expect(opened.single.key, 'school');
    });

    testWidgets('dragging a category up sends the keys of all in the new '
        'order', (tester) async {
      final orders = <List<String>>[];
      await show(tester, orders: orders);

      final from = tester.getCenter(find.byIcon(Icons.drag_handle).last);
      final to = tester.getCenter(find.byIcon(Icons.drag_handle).first);
      final gesture = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 1; i <= 10; i++) {
        await gesture.moveTo(
          Offset(from.dx, from.dy + (to.dy - from.dy - 20) * i / 10),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(orders.single, ['nachbarn', 'doctor', 'school', 'misc']);
    });

    testWidgets('an order the server did not take is said', (tester) async {
      await show(
        tester,
        answer: const ContactFailure(ContactFailureKind.offline),
      );

      final from = tester.getCenter(find.byIcon(Icons.drag_handle).last);
      final gesture = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 1; i <= 10; i++) {
        await gesture.moveTo(Offset(from.dx, from.dy - 30.0 * i));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Sonstiges')).dy,
        lessThan(tester.getTopLeft(find.text('Nachbarn')).dy),
      );
    });

    testWidgets('an account that may only read can neither open nor '
        'drag', (tester) async {
      final opened = <ContactCategory>[];
      await show(tester, canWrite: false, opened: opened);

      expect(find.byIcon(Icons.drag_handle), findsNothing);
      await tester.tap(find.text('Schule'));
      expect(opened, isEmpty);
    });
  });

  group('the sheet', () {
    Future<void> open(
      WidgetTester tester, {
      ContactCategory? category,
      String label = '',
      List<(String?, String?)>? saved,
      ContactFailure? answer,
      ContactFailure? deleteAnswer,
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
                builder: (context) => ContactCategorySheet(
                  category: category,
                  label: label,
                  onSave: (name, color, _) async {
                    saved?.add((name, color));
                    return answer;
                  },
                  onDelete: category == null
                      ? null
                      : () async {
                          deleted?.add(1);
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

    testWidgets('files a new category with its name and tone', (tester) async {
      final saved = <(String?, String?)>[];
      await open(tester, saved: saved);
      expect(find.text('Neue Kategorie'), findsOneWidget);
      expect(find.text('Löschen'), findsNothing);

      await save(tester);
      expect(find.text('Der Name fehlt.'), findsOneWidget);
      expect(saved, isEmpty);

      await tester.enterText(find.byType(TextField), ' Vereine ');
      await tester.tap(find.bySemanticsLabel('Farbe 6'));
      await save(tester);

      expect(saved.single, ('Vereine', 'var(--color-danger)'));
      expect(find.text('Neue Kategorie'), findsNothing);
    });

    testWidgets('another tone alone does not touch the name of a built-in '
        'category and asks nothing', (tester) async {
      final saved = <(String?, String?)>[];
      await open(tester, category: school, label: 'Schule', saved: saved);

      await tester.tap(find.bySemanticsLabel('Keine Farbe'));
      await save(tester);

      expect(saved.single, (null, null));
    });

    testWidgets('asks before it gives a built-in category a name of its '
        'own', (tester) async {
      final saved = <(String?, String?)>[];
      await open(tester, category: school, label: 'Schule', saved: saved);

      await tester.enterText(find.byType(TextField), 'Schulen');
      await save(tester);
      expect(find.text('Eingebaute Kategorie umbenennen?'), findsOneWidget);
      expect(find.textContaining('in jeder Sprache gleich'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(saved, isEmpty);

      await save(tester);
      await tester.tap(find.text('Umbenennen'));
      await tester.pumpAndSettle();
      expect(saved.single, ('Schulen', 'var(--color-warning)'));
    });

    testWidgets('renames a category of the household without asking', (
      tester,
    ) async {
      final saved = <(String?, String?)>[];
      await open(
        tester,
        category: categories.last,
        label: 'Nachbarn',
        saved: saved,
      );

      await tester.enterText(find.byType(TextField), 'Nachbarschaft');
      await save(tester);

      expect(find.text('Eingebaute Kategorie umbenennen?'), findsNothing);
      expect(saved.single, ('Nachbarschaft', null));
    });

    testWidgets('a name that is taken is said at the name and the sheet '
        'stays', (tester) async {
      await open(
        tester,
        answer: const ContactFailure(ContactFailureKind.nameTaken),
      );

      await tester.enterText(find.byType(TextField), 'Arzt');
      await save(tester);

      expect(
        find.text('Eine Kategorie mit diesem Namen gibt es schon.'),
        findsOneWidget,
      );
      expect(find.text('Neue Kategorie'), findsOneWidget);
    });

    testWidgets('a category that still has contacts stays, with their '
        'number', (tester) async {
      final deleted = <int>[];
      await open(
        tester,
        category: categories.last,
        label: 'Nachbarn',
        deleted: deleted,
        deleteAnswer: const ContactFailure(ContactFailureKind.inUse, count: 3),
      );

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Kategorie „Nachbarn“ löschen?'), findsOneWidget);
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();

      expect(deleted, hasLength(1));
      expect(
        find.text('3 Kontakte benutzen diese Kategorie noch.'),
        findsOneWidget,
      );
      expect(find.text('Kategorie ändern'), findsOneWidget);
    });

    testWidgets('a deleted category closes the sheet', (tester) async {
      await open(tester, category: categories.last, label: 'Nachbarn');

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();

      expect(find.text('Kategorie ändern'), findsNothing);
    });
  });
}
