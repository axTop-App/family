import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_failure.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_item_screen.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// What the list of the inventory, one thing and the sheet for a date that
/// was done show.
void main() {
  setUpAll(initializeDateFormatting);

  final today = DateTime.utc(2026, 11, 28);
  const categories = [
    InventoryCategory(key: 'electronics', builtIn: true),
    InventoryCategory(key: 'vehicles', builtIn: true, tracksOdometer: true),
    InventoryCategory(key: 'household', builtIn: true),
    InventoryCategory(key: 'tools', name: 'Werkzeug'),
  ];
  final car = InventoryItem(
    id: 2,
    name: 'Auto',
    category: 'vehicles',
    brand: 'Skoda',
    model: 'Octavia',
    locationPath: 'Garage',
    createdBy: 1,
    odometer: 84500,
    odometerUnit: 'km',
    odometerOn: DateTime.utc(2026, 11, 1),
    condition: 'good',
    dates: [
      TrackedDate(id: 2, label: 'Ölwechsel', day: DateTime.utc(2026, 11, 20)),
      TrackedDate(
        id: 1,
        label: 'TÜV',
        day: DateTime.utc(2026, 12, 10),
        intervalMonths: 24,
      ),
      TrackedDate(
        id: 3,
        label: 'Versicherung',
        day: DateTime.utc(2027, 6, 1),
        intervalMonths: 1,
      ),
    ],
  );
  final washer = InventoryItem(
    id: 1,
    name: 'Waschmaschine',
    category: 'household',
    brand: 'Miele',
    serialNumber: 'M-4711-22',
    locationPath: 'Keller · Regal 2',
    purchaseDate: DateTime.utc(2025, 1, 10),
    purchasePrice: 899,
    currency: 'EUR',
    vendor: 'Elektro Ärmel',
    warrantyMonths: 24,
    condition: 'good',
    notes: 'Flusensieb reinigen.',
  );
  final laptop = InventoryItem(
    id: 3,
    name: 'Laptop',
    category: 'electronics',
    purchaseDate: DateTime.utc(2024, 12, 15),
    warrantyMonths: 24,
    condition: 'fair',
  );
  const bike = InventoryItem(
    id: 4,
    name: 'Altes Fahrrad',
    category: 'camping',
    status: 'sold',
  );
  final household = [bike, car, laptop, washer];

  Future<void> show(
    WidgetTester tester,
    Widget child, {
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
        home: Scaffold(body: child),
      ),
    );
    await tester.pump();
  }

  group('the list', () {
    Widget list(List<InventoryItem> items, {List<InventoryItem>? opened}) =>
        InventoryList(
          items: items,
          categories: categories,
          today: today,
          onOpen: (item) => opened?.add(item),
        );

    testWidgets('shows the things under their category in the order of the '
        'household, with place, status and what is pressing', (tester) async {
      final opened = <InventoryItem>[];
      await show(tester, list(household, opened: opened));

      final headers = ['Elektronik', 'Fahrzeuge', 'Haushalt'];
      final tops = [
        for (final header in headers) tester.getTopLeft(find.text(header)).dy,
      ];
      expect(tops, [...tops]..sort());
      expect(
        tester.getTopLeft(find.text('Ohne bekannte Kategorie')).dy,
        greaterThan(tops.last),
      );
      expect(find.text('Garage'), findsOneWidget);
      expect(find.text('Keller · Regal 2'), findsOneWidget);
      expect(find.text('Verkauft'), findsOneWidget);
      // The overdue date, not the one that is due soon.
      expect(find.text('Ölwechsel überfällig'), findsOneWidget);
      expect(find.textContaining('TÜV'), findsNothing);
      expect(find.text('Garantie bis 15. Dez. 2026'), findsOneWidget);

      await tester.tap(find.text('Auto'));
      expect(opened.single.id, 2);
    });

    testWidgets('searches by serial number and says where nothing is '
        'found', (tester) async {
      await show(tester, list(household));

      await tester.enterText(find.byType(TextField), '4711');
      await tester.pump();
      expect(find.text('Waschmaschine'), findsOneWidget);
      expect(find.text('Auto'), findsNothing);

      await tester.enterText(find.byType(TextField), 'gibtsnicht');
      await tester.pump();
      expect(find.text('Nichts gefunden'), findsOneWidget);
    });

    testWidgets('the filter counts what needs attention and shows only '
        'that', (tester) async {
      await show(tester, list(household));

      await tester.tap(find.text('Braucht Aufmerksamkeit (2)'));
      await tester.pump();

      expect(find.text('Auto'), findsOneWidget);
      expect(find.text('Laptop'), findsOneWidget);
      expect(find.text('Waschmaschine'), findsNothing);
      expect(find.text('Altes Fahrrad'), findsNothing);
    });

    testWidgets('the line above counts every thing and, with the right to '
        'see prices, adds up those in the household\'s currency, whatever '
        'the search', (tester) async {
      // As measured at the throwaway server on 19.12.2026.
      const measured = [
        InventoryItem(id: 1, name: 'Toaster', category: 'household'),
        InventoryItem(
          id: 2,
          name: 'Waschmaschine',
          category: 'household',
          purchasePrice: 649.99,
          currency: 'EUR',
        ),
        InventoryItem(
          id: 3,
          name: 'Fahrrad',
          category: 'vehicles',
          purchasePrice: 1200,
          currency: 'EUR',
        ),
        InventoryItem(
          id: 4,
          name: 'Kamera aus den USA',
          category: 'electronics',
          purchasePrice: 499,
          currency: 'USD',
        ),
      ];
      await show(
        tester,
        InventoryList(
          items: measured,
          categories: categories,
          today: today,
          currency: 'EUR',
          prices: true,
          onOpen: (_) {},
        ),
      );
      final line = find.byKey(const ValueKey('inventory metrics'));
      expect(
        tester.getSemantics(line),
        isSemantics(label: 'Gegenstände 4\nGesamtwert 1.849,99\u00a0€'),
      );
      await tester.enterText(find.byType(TextField), 'Toaster');
      await tester.pump();
      expect(
        tester.getSemantics(line),
        isSemantics(label: 'Gegenstände 4\nGesamtwert 1.849,99\u00a0€'),
      );

      // Without the right the server sends no prices, and there is no total.
      await show(
        tester,
        InventoryList(
          items: measured,
          categories: categories,
          today: today,
          onOpen: (_) {},
        ),
      );
      expect(tester.getSemantics(line), isSemantics(label: 'Gegenstände 4'));
      expect(find.textContaining('Gesamtwert'), findsNothing);
    });

    test('the total leaves out other currencies and things without a '
        'price, and comes out exact', () {
      const items = [
        InventoryItem(
          id: 1,
          name: 'A',
          category: 'x',
          purchasePrice: 0.1,
          currency: 'EUR',
        ),
        InventoryItem(
          id: 2,
          name: 'B',
          category: 'x',
          purchasePrice: 0.2,
          currency: 'EUR',
        ),
        InventoryItem(
          id: 3,
          name: 'C',
          category: 'x',
          purchasePrice: 5,
          currency: 'USD',
        ),
        InventoryItem(id: 4, name: 'D', category: 'x'),
      ];
      expect(inventoryTotal(items, 'EUR'), 0.3);
      expect(inventoryTotal(items, 'USD'), 5);
      expect(inventoryTotal(const [], 'EUR'), 0);
    });

    testWidgets('there is no filter where nothing is pressing', (tester) async {
      await show(tester, list([washer, bike]));

      expect(find.byType(FilterChip), findsNothing);
    });

    testWidgets('a date in twelve days reads as such', (tester) async {
      await show(
        tester,
        list([
          InventoryItem(
            id: 9,
            name: 'Roller',
            category: 'vehicles',
            dates: [
              TrackedDate(id: 1, label: 'TÜV', day: DateTime.utc(2026, 12, 10)),
            ],
          ),
        ]),
      );

      expect(find.text('TÜV in 12 Tagen'), findsOneWidget);
    });

    testWidgets('says that there is no inventory', (tester) async {
      await show(tester, list(const []));

      expect(find.text('Noch kein Inventar'), findsOneWidget);
      expect(
        find.text(
          'Hier steht, was der Haushalt besitzt, sobald jemand etwas '
          'eingetragen hat.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('tells who may write how to file the first thing', (
      tester,
    ) async {
      await show(
        tester,
        InventoryList(
          items: const [],
          categories: categories,
          today: today,
          canAdd: true,
          onOpen: (_) {},
        ),
      );

      expect(
        find.text('Leg mit „Gegenstand hinzufügen“ den ersten an.'),
        findsOneWidget,
      );
    });

    testWidgets('names categories and what is pressing in '
        'English', (tester) async {
      await show(tester, list(household), locale: 'en');

      expect(find.text('Vehicles'), findsOneWidget);
      expect(find.text('Werkzeug'), findsNothing);
      expect(find.text('Ölwechsel overdue'), findsOneWidget);
      expect(find.text('Warranty until Dec 15, 2026'), findsOneWidget);
      expect(find.text('Sold'), findsOneWidget);
      expect(find.text('Needs attention (2)'), findsOneWidget);
    });
  });

  group('one thing', () {
    testWidgets('shows what the device holds and leaves out what is '
        'empty', (tester) async {
      await show(
        tester,
        InventoryItemView(item: washer, category: categories[2], today: today),
      );

      expect(find.text('Waschmaschine'), findsOneWidget);
      expect(find.text('Haushalt'), findsOneWidget);
      expect(find.text('Keller · Regal 2'), findsOneWidget);
      expect(find.text('Miele'), findsOneWidget);
      expect(find.text('M-4711-22'), findsOneWidget);
      expect(find.text('Gut'), findsOneWidget);
      expect(find.text('Vorhanden'), findsOneWidget);
      expect(find.text('Modell'), findsNothing);
      expect(find.text('Zählerstand'), findsNothing);
      expect(find.text('Fristen'), findsNothing);

      await tester.scrollUntilVisible(find.text('Flusensieb reinigen.'), 200);
      expect(find.text('10. Jan. 2025'), findsOneWidget);
      expect(find.textContaining('899,00'), findsOneWidget);
      expect(find.text('Elektro Ärmel'), findsOneWidget);
      expect(find.text('10. Jan. 2027'), findsOneWidget);
    });

    testWidgets('shows its photo where the device holds it, and no place '
        'for one where it does not', (tester) async {
      final photo = find.byKey(const Key('inventory-photo'));
      await show(tester, InventoryItemView(item: laptop, today: today));
      expect(photo, findsNothing);

      final file = File('${Directory.systemTemp.path}/kein-foto-3_a-b');
      await show(
        tester,
        InventoryItemView(item: laptop, today: today, photo: file),
      );

      expect(photo, findsOneWidget);
      final image = tester.widget<Image>(photo);
      expect(image.semanticLabel, 'Foto');
      expect(
        (image.image as ResizeImage).imageProvider,
        isA<FileImage>().having((i) => i.file.path, 'path', file.path),
      );
      expect(tester.getSize(photo), const Size(144, 144));
      // The photo stands above the name.
      expect(
        tester.getTopLeft(photo).dy,
        lessThan(tester.getTopLeft(find.text('Laptop')).dy),
      );
    });

    testWidgets('shows no price where the account sees none', (tester) async {
      await show(tester, InventoryItemView(item: laptop, today: today));

      expect(find.text('Preis'), findsNothing);
      expect(find.text('15. Dez. 2026'), findsOneWidget);
    });

    testWidgets('shows every date with its day, how it stands and how '
        'often it comes again', (tester) async {
      await show(
        tester,
        InventoryItemView(
          item: car,
          category: categories[1],
          today: today,
          complete: (date, draft, key) async => null,
        ),
      );

      expect(find.text('20. Nov. 2026'), findsOneWidget);
      expect(find.text('überfällig'), findsOneWidget);
      expect(find.text('10. Dez. 2026 · alle 24 Monate'), findsOneWidget);
      expect(find.text('in 12 Tagen'), findsOneWidget);
      expect(find.text('1. Juni 2027 · jeden Monat'), findsOneWidget);
      expect(find.text('Erledigt'), findsNWidgets(3));

      await tester.scrollUntilVisible(
        find.text('84.500 km (am 1. Nov. 2026)'),
        200,
      );
    });

    testWidgets('offers nothing to an account that may not mark dates as '
        'done', (tester) async {
      await show(
        tester,
        InventoryItemView(item: car, category: categories[1], today: today),
      );

      expect(find.text('TÜV'), findsOneWidget);
      expect(find.text('Erledigt'), findsNothing);
    });
  });

  group('a date that was done', () {
    Future<void> open(
      WidgetTester tester,
      CompleteDate complete, {
      InventoryItem? item,
      InventoryCategory? category,
    }) async {
      await show(
        tester,
        InventoryItemView(
          item: item ?? car,
          category: category ?? categories[1],
          today: today,
          complete: complete,
        ),
      );
      await tester.tap(find.text('Erledigt').at(1));
      await tester.pumpAndSettle();
    }

    testWidgets('is filed with today, the reading, who did it and a '
        'note', (tester) async {
      final sent = <(TrackedDate, Map<String, dynamic>)>[];
      await open(tester, (date, draft, key) async {
        sent.add((date, draft.toBody()));
        return null;
      });

      expect(find.text('TÜV: erledigt'), findsOneWidget);
      expect(find.text('28. Nov. 2026'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), '85000');
      await tester.enterText(find.byType(TextField).at(1), 'Werkstatt Müller');
      await tester.enterText(find.byType(TextField).at(2), 'ohne Mängel');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(sent.single.$1.label, 'TÜV');
      expect(sent.single.$2, {
        'performed_on': '2026-11-28',
        'odometer': 85000,
        'vendor': 'Werkstatt Müller',
        'note': 'ohne Mängel',
      });
      expect(find.text('TÜV: erledigt'), findsNothing);
      expect(find.text('Als erledigt eingetragen.'), findsOneWidget);
    });

    testWidgets('asks for a reading only where the category has '
        'one', (tester) async {
      await open(
        tester,
        (date, draft, key) async => null,
        category: categories[2],
      );

      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.textContaining('Zählerstand'), findsNothing);
    });

    testWidgets('a refusal stands in the sheet and keeps what was entered; '
        'the same entry is sent again under the same key, a changed one '
        'under a new one', (tester) async {
      final keys = <String>[];
      var answer = InventoryFailure.temporary;
      await open(tester, (date, draft, key) async {
        keys.add(key);
        return answer;
      });
      await tester.enterText(find.byType(TextField).at(0), '80000');

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.textContaining('kann gerade nicht'), findsOneWidget);
      expect(find.text('80000'), findsOneWidget);

      answer = InventoryFailure.odometerTooLow;
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text('Der Zählerstand liegt unter dem zuletzt eingetragenen.'),
        findsOneWidget,
      );
      expect(keys[1], keys[0]);

      await tester.enterText(find.byType(TextField).at(0), '85000');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(keys[2], isNot(keys[0]));
      expect(find.text('TÜV: erledigt'), findsOneWidget);
    });

    testWidgets('while it is open whether the server took the entry, it '
        'cannot be changed and goes again under the same key', (tester) async {
      final keys = <String>[];
      await open(tester, (date, draft, key) async {
        keys.add(key);
        return InventoryFailure.unanswered;
      });
      await tester.enterText(find.byType(TextField).at(0), '85000');

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Es kam keine Antwort'), findsOneWidget);
      for (final field in tester.widgetList<TextField>(
        find.byType(TextField),
      )) {
        expect(field.enabled, isFalse);
      }

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(keys[1], keys[0]);
    });

    testWidgets('says in English that it needs a connection', (tester) async {
      await show(
        tester,
        InventoryItemView(
          item: car,
          category: categories[1],
          today: today,
          complete: (date, draft, key) async => InventoryFailure.offline,
        ),
        locale: 'en',
      );
      await tester.tap(find.text('Done').first);
      await tester.pumpAndSettle();
      expect(find.text('Ölwechsel: done'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.textContaining('connection'), findsOneWidget);
    });
  });
}
