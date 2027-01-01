import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/icons/lucide.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/contacts/contact_categories_screen.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_categories_screen.dart';
import 'package:yuvomi_mobile/features/pantry/pantry_locations_screen.dart';
import 'package:yuvomi_mobile/features/shopping/shopping_categories_screen.dart';

import '../account/account_pages.dart';

/// The icon of a category: of shopping, of the pantry's places, of the
/// contacts and of the inventory.
void main() {
  late AccountPages pages;

  setUp(
    () => pages = AccountPages(
      modules: const {
        'shopping': 'write',
        'contacts': 'write',
        'inventory': 'write',
        'pantry': 'write',
      },
    ),
  );

  Future<void> show(WidgetTester tester, Widget page) async {
    await tester.runAsync(
      () =>
          (SyncEngine(
                  db: pages.db,
                  queue: OutboxQueue(pages.db),
                  api: ApiClient(
                    server: Uri.parse('https://yuvomi.test'),
                    credential: pages.server.credential,
                    httpClient: pages.server.client,
                  ),
                )
                ..readableModules = const {
                  'shopping',
                  'contacts',
                  'inventory',
                  'pantry',
                })
              .run(),
    );
    await pages.show(tester, page, signedOut: true);
  }

  Finder icon(String name) =>
      find.byWidgetPredicate((w) => w is LucideIcon && w.name == name);

  /// Searches the open picker for [name] and takes it.
  Future<void> pick(WidgetTester tester, String name) async {
    await tester.enterText(find.byType(TextField).last, name);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(name).first);
    await pages.settle(tester);
  }

  /// What was last sent there.
  Map<String, dynamic>? sent(String method, String path) =>
      pages.server.bodies['$method $path'];

  group('shopping', () {
    testWidgets('a category gets another icon, its name does not go '
        'along', (tester) async {
      await show(tester, const ShoppingCategoriesScreen());
      expect(icon('apple'), findsOneWidget);

      await tester.tap(find.byTooltip('Symbol für Obst & Gemüse wählen'));
      await tester.pumpAndSettle();
      await pick(tester, 'carrot');

      expect(sent('PUT', '/shopping/categories/1'), {'icon': 'carrot'});
      expect(icon('carrot'), findsOneWidget);
      expect(icon('apple'), findsNothing);
      expect(find.text('Symbol geändert'), findsOneWidget);
    });

    testWidgets('"Kein Symbol" goes back to the label', (tester) async {
      await show(tester, const ShoppingCategoriesScreen());

      await tester.tap(find.byTooltip('Symbol für Obst & Gemüse wählen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kein Symbol'));
      await pages.settle(tester);

      expect(sent('PUT', '/shopping/categories/1'), {'icon': 'tag'});
    });

    testWidgets('a new one takes the icon chosen before, the next one '
        'not', (tester) async {
      await show(tester, const ShoppingCategoriesScreen());

      await tester.tap(find.byTooltip('Symbol für den neuen Eintrag wählen'));
      await tester.pumpAndSettle();
      await pick(tester, 'paw-print');
      for (final name in ['Tierbedarf', 'Garten']) {
        await tester.enterText(find.byType(TextField), name);
        await tester.tap(find.text('Hinzufügen'));
        await pages.settle(tester);
        expect(sent('POST', '/shopping/categories'), {
          'name': name,
          if (name == 'Tierbedarf') 'icon': 'paw-print',
        });
      }

      expect(icon('paw-print'), findsOneWidget);
    });

    testWidgets('an older server: the icons are shown, not chosen', (
      tester,
    ) async {
      pages.server.version = '2.95.0';
      await show(tester, const ShoppingCategoriesScreen());

      expect(icon('apple'), findsOneWidget);
      expect(find.byTooltip('Symbol für Obst & Gemüse wählen'), findsNothing);
      expect(
        find.byTooltip('Symbol für den neuen Eintrag wählen'),
        findsNothing,
      );
    });
  });

  group('the places of the pantry', () {
    testWidgets('a place gets another icon, a new one one of its own', (
      tester,
    ) async {
      final place = pages.server.pantryLocations.first;
      await show(tester, const PantryLocationsScreen());

      await tester.tap(
        find.byKey(ValueKey('pantry location icon ${place['id']}')),
      );
      await tester.pumpAndSettle();
      await pick(tester, 'box');
      expect(sent('PUT', '/pantry/locations/${place['id']}'), {'icon': 'box'});
      expect(icon('box'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('pantry location new icon')));
      await tester.pumpAndSettle();
      await pick(tester, 'wine');
      await tester.enterText(find.byType(TextField), 'Weinregal');
      await tester.tap(find.byKey(const ValueKey('pantry location add')));
      await pages.settle(tester);
      expect(sent('POST', '/pantry/locations'), {
        'name': 'Weinregal',
        'icon': 'wine',
      });
    });

    testWidgets('an older server: no choice', (tester) async {
      pages.server.version = '2.95.0';
      await show(tester, const PantryLocationsScreen());

      expect(
        find.byKey(const ValueKey('pantry location new icon')),
        findsNothing,
      );
      expect(find.byTooltip('Symbol für Kühlschrank wählen'), findsNothing);
    });
  });

  testWidgets('contacts: the icon alone, and a built-in category keeps its '
      'translated name', (tester) async {
    await show(tester, const ContactCategoriesScreen());
    final category = pages.server.contactCategories.firstWhere(
      (c) => c['key'] == 'school',
    );

    await tester.tap(find.text('Schule'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category icon')));
    await tester.pumpAndSettle();
    await pick(tester, 'backpack');
    await tester.tap(find.text('Speichern'));
    await pages.settle(tester);

    expect(sent('PUT', '/contacts/categories/school'), {'icon': 'backpack'});
    expect(category['name'], isNull);
    expect(icon('backpack'), findsOneWidget);
    expect(find.text('Schule'), findsOneWidget);
  });

  testWidgets('contacts: a new category with its icon', (tester) async {
    await show(tester, const ContactCategoriesScreen());

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Verein');
    await tester.tap(find.byKey(const ValueKey('category icon')));
    await tester.pumpAndSettle();
    await pick(tester, 'trophy');
    await tester.tap(find.text('Speichern'));
    await pages.settle(tester);

    expect(sent('POST', '/contacts/categories'), {
      'name': 'Verein',
      'icon': 'trophy',
    });
  });

  testWidgets('inventory: the icon alone, both at once, and a new one', (
    tester,
  ) async {
    await show(tester, const InventoryCategoriesScreen());

    Future<void> choose(String name) async {
      await tester.tap(find.byKey(const ValueKey('category icon')));
      await tester.pumpAndSettle();
      await pick(tester, name);
    }

    Future<void> save() async {
      await tester.tap(find.text('Speichern'));
      await pages.settle(tester);
    }

    await tester.tap(find.text('Fahrzeuge'));
    await tester.pumpAndSettle();
    await choose('bike');
    await save();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Werkzeug');
    await choose('hammer');
    await save();
    await tester.tap(find.text('Werkzeug'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Geräte');
    await choose('drill');
    await save();

    expect(sent('PUT', '/inventory/categories/vehicles'), {'icon': 'bike'});
    expect(sent('POST', '/inventory/categories'), {
      'name': 'Werkzeug',
      'icon': 'hammer',
    });
    expect(sent('PUT', '/inventory/categories/werkzeug'), {
      'name': 'Geräte',
      'icon': 'drill',
    });
    expect(find.text('Fahrzeuge'), findsOneWidget);
    for (final name in ['bike', 'drill']) {
      expect(icon(name), findsOneWidget);
    }
  });

  for (final (area, screen, name) in const [
    ('contacts', ContactCategoriesScreen(), 'Schule'),
    ('inventory', InventoryCategoriesScreen(), 'Fahrzeuge'),
  ]) {
    testWidgets('$area on an older server: no icon to choose', (tester) async {
      pages.server.version = '2.95.0';
      await show(tester, screen);
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();

      expect(find.text('Speichern'), findsOneWidget);
      expect(find.byKey(const ValueKey('category icon')), findsNothing);
    });
  }
}
