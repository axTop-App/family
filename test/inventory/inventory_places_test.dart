import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_failure.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_places_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The page of the places of the inventory: two levels, each to tap and
/// to drag among the places beside it.
void main() {
  const cellar = InventoryLocation(id: 1, name: 'Keller');
  const shelf = InventoryLocation(id: 2, name: 'Regal 2', parentId: 1);
  const shelf3 = InventoryLocation(id: 5, name: 'Regal 3', parentId: 1);
  const garage = InventoryLocation(id: 3, name: 'Garage');
  const attic = InventoryLocation(id: 4, name: 'Dachboden');
  const crate = InventoryLocation(id: 6, name: 'Kiste', parentId: 4);
  // The place it lies in is not on the device: it stands for itself.
  const orphan = InventoryLocation(id: 9, name: 'Verwaist', parentId: 77);
  const tree = <InventoryPlaceGroup>[
    (place: cellar, inside: [shelf, shelf3]),
    (place: garage, inside: []),
    (place: attic, inside: [crate]),
    (place: orphan, inside: []),
  ];

  Future<void> show(
    WidgetTester tester, {
    List<InventoryPlaceGroup> places = tree,
    bool canWrite = true,
    List<(InventoryLocation, bool)>? opened,
    List<InventoryLocation>? added,
    List<(List<int>, int?)>? orders,
    Future<InventoryFailure?> Function()? answer,
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: InventoryPlacesView(
            tree: places,
            canWrite: canWrite,
            onOpen: (place, {required hasInside}) =>
                opened?.add((place, hasInside)),
            onAddInside: (parent) => added?.add(parent),
            onReorder: (order, parent) async {
              orders?.add((order, parent?.id));
              return answer?.call();
            },
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder handleOf(String name) => find.descendant(
    of: find.widgetWithText(ListTile, name),
    matching: find.byIcon(Icons.drag_handle),
  );

  double top(WidgetTester tester, String name) =>
      tester.getTopLeft(find.text(name)).dy;

  /// Drags the place [name] by its handle to just past the place [to].
  Future<void> drag(WidgetTester tester, String name, String to) async {
    final from = tester.getCenter(handleOf(name));
    final target = tester.getCenter(handleOf(to));
    final past = target.dy < from.dy ? -20 : 20;
    final gesture = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 1; i <= 10; i++) {
      await gesture.moveTo(
        Offset(from.dx, from.dy + (target.dy - from.dy + past) * i / 10),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets('shows the places in the order of the household, each with '
      'the ones inside it beneath it and set in', (tester) async {
    await show(tester);

    final names = [
      'Keller',
      'Regal 2',
      'Regal 3',
      'Garage',
      'Dachboden',
      'Kiste',
      'Verwaist',
    ];
    for (final name in names) {
      expect(find.text(name), findsOneWidget);
    }
    for (var i = 1; i < names.length; i++) {
      expect(top(tester, names[i - 1]), lessThan(top(tester, names[i])));
    }
    final left = tester.getTopLeft(find.text('Keller')).dx;
    expect(tester.getTopLeft(find.text('Regal 2')).dx, greaterThan(left));
    expect(tester.getTopLeft(find.text('Garage')).dx, left);
    expect(find.textContaining('Am Griff ziehen'), findsOneWidget);
  });

  testWidgets('a tap opens the place and says whether places lie in it', (
    tester,
  ) async {
    final opened = <(InventoryLocation, bool)>[];
    await show(tester, opened: opened);

    await tester.tap(find.text('Keller'));
    await tester.tap(find.text('Regal 3'));
    await tester.tap(find.text('Garage'));

    expect(opened, [(cellar, true), (shelf3, false), (garage, false)]);
  });

  testWidgets('a place of the upper level offers to file one inside it; a '
      'place inside another does not', (tester) async {
    final added = <InventoryLocation>[];
    await show(tester, added: added);

    await tester.tap(find.byTooltip('Unterort in „Garage“ hinzufügen'));

    expect(added.single, garage);
    expect(find.byTooltip('Unterort in „Regal 2“ hinzufügen'), findsNothing);
    expect(find.byTooltip('Unterort in „Verwaist“ hinzufügen'), findsNothing);
  });

  testWidgets('dragging a place of the upper level sends the numbers of '
      'all of that level in the new order', (tester) async {
    final orders = <(List<int>, int?)>[];
    await show(tester, orders: orders);

    await drag(tester, 'Garage', 'Keller');

    expect(orders.single.$1, [3, 1, 4, 9]);
    expect(orders.single.$2, isNull);
  });

  testWidgets('dragging a place inside another sends the numbers of the '
      'ones beside it, with the place they lie in', (tester) async {
    final orders = <(List<int>, int?)>[];
    await show(tester, orders: orders);

    await drag(tester, 'Regal 3', 'Regal 2');

    expect(orders.single.$1, [5, 2]);
    expect(orders.single.$2, 1);
  });

  testWidgets('a place inside another does not leave the place it lies '
      'in, however far it is dragged', (tester) async {
    final orders = <(List<int>, int?)>[];
    await show(tester, orders: orders);

    await drag(tester, 'Regal 2', 'Verwaist');

    expect(orders.single.$1, [5, 2]);
    expect(orders.single.$2, 1);
  });

  testWidgets('the dragged order stands until the server answered; one it '
      'did not take is said and the old order is back', (tester) async {
    final orders = <(List<int>, int?)>[];
    final answer = Completer<InventoryFailure?>();
    await show(tester, orders: orders, answer: () => answer.future);

    await drag(tester, 'Garage', 'Keller');
    expect(top(tester, 'Garage'), lessThan(top(tester, 'Keller')));

    // A second one waits its turn.
    await drag(tester, 'Dachboden', 'Garage');
    expect(orders, hasLength(1));

    answer.complete(InventoryFailure.offline);
    await tester.pumpAndSettle();
    expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
    expect(top(tester, 'Keller'), lessThan(top(tester, 'Garage')));
  });

  testWidgets('an account that may only read can neither open, file nor '
      'drag', (tester) async {
    final opened = <(InventoryLocation, bool)>[];
    await show(tester, canWrite: false, opened: opened);

    expect(find.byIcon(Icons.drag_handle), findsNothing);
    expect(find.byIcon(Icons.add), findsNothing);
    expect(find.textContaining('Am Griff ziehen'), findsNothing);
    await tester.tap(find.text('Keller'));
    await tester.tap(find.text('Regal 2'));
    expect(opened, isEmpty);
  });

  testWidgets('says that there are no places, and how to file the first '
      'to who may', (tester) async {
    await show(tester, places: const []);
    expect(find.text('Noch keine Lagerorte'), findsOneWidget);
    expect(find.text('Leg mit „Neuer Ort“ den ersten an.'), findsOneWidget);

    await show(tester, places: const [], canWrite: false);
    expect(find.text('Noch keine Lagerorte'), findsOneWidget);
    expect(find.text('Leg mit „Neuer Ort“ den ersten an.'), findsNothing);
  });

  testWidgets('speaks English', (tester) async {
    await show(tester, locale: 'en');

    expect(find.byTooltip('Add a location inside “Keller”'), findsOneWidget);
    expect(find.textContaining('Drag the handle to reorder'), findsOneWidget);
  });
}
