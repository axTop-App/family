import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_failure.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_categories_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The page of the categories of the inventory.
void main() {
  const tools = InventoryCategory(key: 'werkzeug', name: 'Werkzeug');
  const categories = [
    InventoryCategory(key: 'electronics', builtIn: true),
    InventoryCategory(key: 'vehicles', builtIn: true, tracksOdometer: true),
    // A built-in one the household gave a name of its own.
    InventoryCategory(key: 'household', name: 'Haus und Hof'),
    InventoryCategory(key: 'other', builtIn: true),
    tools,
  ];

  Future<void> show(
    WidgetTester tester, {
    bool canWrite = true,
    List<InventoryCategory>? opened,
    List<List<String>>? orders,
    InventoryFailure? answer,
    String locale = 'de',
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: InventoryCategoriesView(
            categories: categories,
            canWrite: canWrite,
            onOpen: (category) => opened?.add(category),
            onReorder: (order) async {
              orders?.add(order);
              return answer;
            },
          ),
        ),
      ),
    );
    await tester.pump();
  }

  double top(WidgetTester tester, String name) =>
      tester.getTopLeft(find.text(name)).dy;

  /// Drags the last category by its handle up over the first.
  Future<void> dragLastUp(WidgetTester tester) async {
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
  }

  testWidgets('names the categories in the order of the household, the '
      'built-in ones in the language of the app, and opens one at a '
      'tap', (tester) async {
    final opened = <InventoryCategory>[];
    await show(tester, opened: opened);

    final names = [
      'Elektronik',
      'Fahrzeuge',
      'Haus und Hof',
      'Sonstiges',
      'Werkzeug',
    ];
    for (final name in names) {
      expect(find.text(name), findsOneWidget);
    }
    for (var i = 1; i < names.length; i++) {
      expect(top(tester, names[i - 1]), lessThan(top(tester, names[i])));
    }
    expect(
      find.textContaining('fallen auf „Sonstiges“ zurück'),
      findsOneWidget,
    );

    await tester.tap(find.text('Werkzeug'));
    expect(opened.single, tools);
  });

  testWidgets('dragging a category up sends the keys of all in the new '
      'order', (tester) async {
    final orders = <List<String>>[];
    await show(tester, orders: orders);

    await dragLastUp(tester);

    expect(orders.single, [
      'werkzeug',
      'electronics',
      'vehicles',
      'household',
      'other',
    ]);
  });

  testWidgets('an order the server did not take is said and the old one '
      'is back', (tester) async {
    await show(tester, answer: InventoryFailure.offline);

    await dragLastUp(tester);

    expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
    expect(top(tester, 'Elektronik'), lessThan(top(tester, 'Werkzeug')));
  });

  testWidgets('an order that names a category somebody deleted says that '
      'the categories have changed', (tester) async {
    await show(tester, answer: InventoryFailure.categoryGone);

    await dragLastUp(tester);

    expect(
      find.text(
        'Die Kategorien haben sich inzwischen geändert. Sie werden neu '
        'geladen.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('an account that may only read can neither open nor drag', (
    tester,
  ) async {
    final opened = <InventoryCategory>[];
    await show(tester, canWrite: false, opened: opened);

    expect(find.byIcon(Icons.drag_handle), findsNothing);
    expect(find.textContaining('Am Griff ziehen'), findsNothing);
    await tester.tap(find.text('Werkzeug'));
    expect(opened, isEmpty);
  });

  testWidgets('speaks English', (tester) async {
    await show(tester, locale: 'en');

    expect(find.text('Electronics'), findsOneWidget);
    expect(find.text('Other'), findsOneWidget);
    expect(find.text('Haus und Hof'), findsOneWidget);
    expect(find.textContaining('fall back to “Other”'), findsOneWidget);
  });
}
