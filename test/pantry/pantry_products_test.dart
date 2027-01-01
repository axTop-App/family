import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/pantry/pantry.dart';
import 'package:yuvomi_mobile/core/pantry/pantry_search.dart';
import 'package:yuvomi_mobile/features/pantry/pantry_screen.dart';
import 'package:yuvomi_mobile/core/areas/day_keys.dart' show dayKey;

import '../account/account_pages.dart';

/// The pantry of Yuvomi 2.104.0: products as a whole, the day something was
/// bought, similar names, places and categories from the form.
void main() {
  setUpAll(initializeDateFormatting);

  final now = DateTime.now();
  String day(int offset) =>
      dayKey(DateTime(now.year, now.month, now.day + offset));

  PantryStock stockOf(List<(String, String?, String?)> rows) => PantryStock.of([
    for (final (i, (name, notes, place)) in rows.indexed)
      {
        'row': 'item',
        'id': i + 1,
        'name': name,
        'notes': notes,
        'location_name': place,
      },
  ]);

  group('looking things up', () {
    test('close is within a word, or a short form of words', () {
      for (final (query, text, close) in [
        ('mlch', 'Milch', true),
        ('mlch', 'Hafermilch', true),
        ('MLCH', 'milch', true),
        ('bntm', 'Bunte Tomaten', true),
        // The letters are there, but scattered over the words.
        ('reis', 'Kartoffelpüree Instant', false),
        ('milch', 'Mlch', false),
        ('', 'Milch', false),
        // More left out than typed.
        ('mh', 'Mandelstrudelteigh', false),
      ]) {
        expect(isCloseMatch(query, text), close, reason: '$query in $text');
      }
    });

    test('joined letters and starts of words count for a name', () {
      expect(fuzzyScore('mlch', 'Milch'), greaterThan(0));
      expect(
        fuzzyScore('mlch', 'Milch'),
        greaterThan(fuzzyScore('mlch', 'Hafermilch')),
      );
      expect(
        fuzzyScore('milc', 'Milch'),
        greaterThan(fuzzyScore('milc', 'Mixlicht')),
      );
      // Joined inside a word beats the starts of two words.
      expect(
        fuzzyScore('br', 'Abrieb'),
        greaterThan(fuzzyScore('br', 'Bio Reis')),
      );
      expect(fuzzyScore('xyz', 'Milch'), 0);
      expect(fuzzyScore('x', null), 0);
    });

    test(
      'similar names only where the whole pantry holds nothing as typed',
      () {
        final stock = stockOf([
          ('Hafermilch', null, null),
          ('Milch', null, 'Keller'),
          ('Eier', 'zum Mlcheis', null),
        ]);
        PantrySearch search(PantryStock stock, String query) =>
            PantrySearch(stock, query);
        // A note holds it: nothing similar.
        expect(search(stock, 'mlch').similar, isFalse);
        expect(search(stock, 'mlch').name('Milch'), isFalse);

        final without = stockOf([
          ('Hafermilch', null, null),
          ('Milch', 'mlxch', 'Keller'),
          ('Eier', null, null),
        ]);
        final close = search(without, ' Mlch ');
        expect(close.similar, isTrue);
        expect(close.name('Milch'), isTrue);
        expect(close.name('Eier'), isFalse);
        expect(
          [for (final p in close.closestFirst(without.products)) p.name]
              .take(2),
          ['Milch', 'Hafermilch'],
        );
        // Two characters say nothing.
        expect(search(without, 'mh').similar, isFalse);
        // A place counts by the name the person sees.
        expect(
          PantrySearch(without, 'cellar', placeName: (_) => 'Cellar').similar,
          isFalse,
        );
      },
    );

    test('rows for a shopping item: a word in common, the same name first', () {
      final stock = stockOf([
        ('Frische Milch', null, null),
        ('Milch', null, null),
        ('Brot', null, null),
        ('Olivenöl', null, null),
      ]);
      List<String> names(String item, [String query = '']) => [
        for (final row in pantryRowsFor(stock, item, query: query)) row.name,
      ];
      expect(names('milch'), ['Milch', 'Frische Milch']);
      // The single "l" finds nothing.
      expect(names('Milch 1 l'), ['Frische Milch', 'Milch']);
      expect(names('Seife'), isEmpty);
      // A search goes over everything and wants every word.
      expect(names('Seife', 'bro'), ['Brot']);
      expect(names('Milch', 'milch frisch'), ['Frische Milch']);
    });
  });

  group('the page', () {
    late AccountPages pages;

    setUp(() {
      pages = AccountPages(
        role: 'member',
        modules: const {
          'pantry': 'write',
          'shopping': 'write',
          'recipes': 'write',
        },
      );
    });

    Finder byKey(String key) => find.byKey(ValueKey(key));
    Finder inside(String key, Finder matching) =>
        find.descendant(of: byKey(key), matching: matching);

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      await pages.settle(tester);
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder.first);
      await tester.tap(finder.first);
      await settle(tester);
    }

    Future<void> type(WidgetTester tester, String key, String text) async {
      await tester.enterText(byKey(key), text);
      await settle(tester);
    }

    Future<void> choose(WidgetTester tester, String key, String text) async {
      await tap(tester, byKey(key));
      await tap(tester, find.text(text).last);
    }

    Future<void> show(WidgetTester tester) async {
      // What the last sync read.
      await tester.runAsync(() async {
        final api = ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: pages.server.credential,
          httpClient: pages.server.client,
        );
        await AreaStore(pages.db)
            .replace(pantryArea, await readPantryRows(api), idOf: pantryRowId);
        await pages.db.writeMeta(
          AreaStore.readAtKey(pantryArea),
          DateTime.now().toUtc().toIso8601String(),
        );
      });
      await pages.show(
        tester,
        const PantryScreen(),
        signedOut: true,
        routes: {'/more/pantry': (_, _) => const SizedBox()},
      );
      await settle(tester);
      pages.server.requests.clear();
    }

    /// Flour in two places, and rye flour in one.
    ({int flour, int rye, int cellar}) seed() {
      final server = pages.server;
      server.addPantryItem(
        'Mehl',
        quantity: 2,
        unit: 'kg',
        location: 1,
        purchasedOn: day(-1),
      );
      final cellar = server.addPantryItem('Mehl', unit: 'kg', location: 4);
      final flour = server.pantryProducts.last['id'] as int;
      server.addPantryItem('Roggenmehl', unit: 'kg');
      return (
        flour: flour,
        rye: server.pantryProducts.last['id'] as int,
        cellar: cellar,
      );
    }

    testWidgets('a product is edited for all its batches; only what changed '
        'goes along', (tester) async {
      final ids = seed();
      await show(tester);
      await tap(tester, byKey('pantry product menu ${ids.flour}'));
      await tap(tester, byKey('pantry product edit ${ids.flour}'));
      expect(find.text('Produkt bearbeiten'), findsOneWidget);
      await type(tester, 'pantry product name', ' ');
      await tap(tester, byKey('pantry product save'));
      expect(find.text('Name ist erforderlich'), findsOneWidget);

      await type(tester, 'pantry product name', 'Weizenmehl');
      for (final none in ['viel', '-1']) {
        await type(tester, 'pantry product min', none);
        await tap(tester, byKey('pantry product save'));
        expect(
          find.text('Bitte eine Menge ab 0 eingeben.'),
          findsOneWidget,
          reason: none,
        );
        expect(pages.server.requests, isEmpty, reason: none);
      }
      await type(tester, 'pantry product min', '2,5');
      await tap(tester, byKey('pantry product save'));
      expect(pages.server.bodies['PATCH /pantry/products/${ids.flour}'], {
        'name': 'Weizenmehl',
        'min_quantity': 2.5,
      });
      expect(find.text('Produkt aktualisiert.'), findsOneWidget);
      expect(
        inside('pantry product ${ids.flour}', find.text('Weizenmehl')),
        findsOneWidget,
      );
      expect(
        pages.server.pantryItems.where((i) => i['name'] == 'Weizenmehl'),
        hasLength(2),
      );
    });

    testWidgets('nothing changed, nothing sent; a change is asked about '
        'before it is left', (tester) async {
      final ids = seed();
      await show(tester);
      await tap(tester, byKey('pantry product menu ${ids.flour}'));
      await tap(tester, byKey('pantry product edit ${ids.flour}'));
      await tap(tester, byKey('pantry product save'));
      expect(find.text('Produkt bearbeiten'), findsNothing);
      expect(pages.server.requests, isEmpty);

      await tap(tester, byKey('pantry product menu ${ids.flour}'));
      await tap(tester, byKey('pantry product edit ${ids.flour}'));
      await choose(tester, 'pantry product unit', 'g');
      await tap(tester, find.byType(BackButton));
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('a name another product has: the two become one, when the '
        'person says so', (tester) async {
      final ids = seed();
      pages.server.householdLinks['mehl'] = ids.flour;
      await show(tester);
      await tap(tester, byKey('pantry product menu ${ids.flour}'));
      await tap(tester, byKey('pantry product edit ${ids.flour}'));
      await type(tester, 'pantry product name', 'roggenmehl');
      await tap(tester, byKey('pantry product save'));
      expect(
        find.text(
          'Roggenmehl gibt es in dieser Einheit schon. Mehl damit '
          'zusammenführen?',
        ),
        findsOneWidget,
      );
      await tap(tester, find.text('Abbrechen'));
      expect(pages.server.requests, isNot(contains(contains('merge'))));
      expect(find.text('roggenmehl'), findsOneWidget);

      await tap(tester, byKey('pantry product save'));
      await tap(tester, find.widgetWithText(FilledButton, 'Zusammenführen'));
      expect(pages.server.bodies['POST /pantry/products/${ids.flour}/merge'], {
        'into': ids.rye,
      });
      expect(find.text('Mehl mit Roggenmehl zusammengeführt.'), findsOneWidget);
      expect(byKey('pantry product ${ids.flour}'), findsNothing);
      expect(pages.server.householdLinks['mehl'], ids.rye);
      // The links of the recipes moved along.
      expect(pages.server.requests, contains('GET /recipes'));
    });

    testWidgets('a taken name in another unit is no merge', (tester) async {
      final ids = seed();
      pages.server.addPantryItem('Mehl', unit: 'g');
      await show(tester);
      await tap(tester, byKey('pantry product menu ${ids.flour}'));
      await tap(tester, byKey('pantry product edit ${ids.flour}'));
      await choose(tester, 'pantry product unit', 'g');
      await tap(tester, byKey('pantry product save'));
      expect(
        find.text(
          'Ein anderes Produkt hat schon diesen Namen und diese '
          'Einheit.',
        ),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('a taken name together with another unit is no merge with the '
        'product of that name in the old one', (tester) async {
      final ids = seed();
      pages.server.addPantryItem('Roggenmehl', unit: 'g');
      await show(tester);
      await tap(tester, byKey('pantry product menu ${ids.flour}'));
      await tap(tester, byKey('pantry product edit ${ids.flour}'));
      await type(tester, 'pantry product name', 'Roggenmehl');
      await choose(tester, 'pantry product unit', 'g');
      await tap(tester, byKey('pantry product save'));
      expect(
        pages.server.requests,
        contains('PATCH /pantry/products/${ids.flour}'),
      );
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('merging offers only products in the same unit', (
      tester,
    ) async {
      final ids = seed();
      pages.server
        ..addPantryItem('Reis', unit: 'g')
        ..addPantryItem('Zucker', unit: 'kg');
      final empty = pages.server.addPantryProduct('Öl', unit: 'l', min: 1);
      await show(tester);
      await tap(tester, byKey('pantry product menu $empty'));
      expect(byKey('pantry product merge $empty'), findsNothing);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);

      await tap(tester, byKey('pantry product menu ${ids.flour}'));
      await tap(tester, byKey('pantry product merge ${ids.flour}'));
      await tap(tester, byKey('pantry merge target'));
      expect(find.text('Reis'), findsOneWidget);
      await tap(tester, find.text('Zucker').last);
      await tap(tester, byKey('pantry merge submit'));
      expect(find.text('Mehl mit Zucker zusammengeführt.'), findsOneWidget);
      expect(
        pages.server.pantryItems.where((i) => i['name'] == 'Zucker'),
        hasLength(3),
      );
    });

    testWidgets('a product goes with its batches after a question, and can be '
        'taken back', (tester) async {
      final ids = seed();
      await show(tester);
      Future<void> delete() async {
        await tap(tester, byKey('pantry product menu ${ids.flour}'));
        await tap(tester, byKey('pantry product delete ${ids.flour}'));
      }

      await delete();
      expect(find.text('Mehl mit seinen 2 Chargen löschen?'), findsOneWidget);
      await tap(tester, find.text('Abbrechen'));
      expect(byKey('pantry product ${ids.flour}'), findsOneWidget);

      await delete();
      await tap(tester, find.widgetWithText(FilledButton, 'Löschen'));
      expect(
        find.text('Produkt Mehl gelöscht, samt seinen 2 Chargen.'),
        findsOneWidget,
      );
      expect(byKey('pantry product ${ids.flour}'), findsNothing);
      await tap(tester, find.text('Rückgängig'));
      expect(byKey('pantry product ${ids.flour}'), findsOneWidget);

      await delete();
      await tap(tester, find.widgetWithText(FilledButton, 'Löschen'));
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(pages.server.queries['DELETE /pantry/products/${ids.flour}'], {
        'batches': '2',
      });
      expect(pages.server.pantryItems, hasLength(1));
    });

    testWidgets('batches that came on meanwhile stay, and the page says so', (
      tester,
    ) async {
      final ids = seed();
      await show(tester);
      pages.server.addPantryItem('Mehl', unit: 'kg', location: 2);
      await tap(tester, byKey('pantry product menu ${ids.flour}'));
      await tap(tester, byKey('pantry product delete ${ids.flour}'));
      await tap(tester, find.widgetWithText(FilledButton, 'Löschen'));
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(
        find.text(
          'Die Chargen dieses Produkts haben sich inzwischen geändert, '
          'deshalb wurde es nicht gelöscht.',
        ),
        findsOneWidget,
      );
      expect(byKey('pantry product ${ids.flour}'), findsOneWidget);
      expect(pages.server.pantryItems, hasLength(4));
    });

    testWidgets('an older server: no menu at a product with batches, no '
        'purchase date in the form', (tester) async {
      pages.server.version = '2.95.0';
      final ids = seed();
      final empty = pages.server.addPantryProduct('Hefe');
      await show(tester);
      expect(byKey('pantry product menu ${ids.flour}'), findsNothing);
      // One without batches can only be deleted.
      await tap(tester, byKey('pantry product menu $empty'));
      expect(byKey('pantry product delete $empty'), findsOneWidget);
      expect(byKey('pantry product edit $empty'), findsNothing);
      expect(byKey('pantry product merge $empty'), findsNothing);
      await tester.tapAt(Offset.zero);
      await settle(tester);
      await tap(tester, byKey('pantry add'));
      expect(byKey('pantry purchased'), findsNothing);
      await type(tester, 'pantry name', 'Salz');
      await tap(tester, byKey('pantry save'));
      expect(
        pages.server.bodies['POST /pantry']!.containsKey('purchased_on'),
        isFalse,
      );
    });

    testWidgets('only to look at: no menu at the product', (tester) async {
      pages = AccountPages(role: 'member', modules: const {'pantry': 'read'});
      pages.server.areaAccess['pantry'] = 'read';
      final ids = seed();
      await show(tester);
      expect(byKey('pantry product menu ${ids.flour}'), findsNothing);
      // The batch that says it names the day it was bought.
      await tap(tester, find.text('Mehl'));
      await tap(tester, find.textContaining('Vorratsschrank').last);
      expect(find.text('Kaufdatum'), findsOneWidget);
    });

    testWidgets('the day it was bought: shown in the row, chosen in the form, '
        'taken off again', (tester) async {
      final server = pages.server;
      final milk = server.addPantryItem('Milch', purchasedOn: day(-3));
      server
        ..addPantryItem('Brot', purchasedOn: day(0))
        ..addPantryItem('Käse', purchasedOn: day(-1))
        ..addPantryItem('Eier');
      await show(tester);
      expect(find.text('Vor 3 Tagen gekauft'), findsOneWidget);
      expect(find.text('Heute gekauft'), findsOneWidget);
      expect(find.text('Gestern gekauft'), findsOneWidget);

      // A change that leaves the day alone does not send it.
      await tap(tester, find.text('Milch'));
      await type(tester, 'pantry quantity', '2');
      await tap(tester, byKey('pantry save'));
      expect(
        server.bodies['PUT /pantry/$milk']!.containsKey('purchased_on'),
        isFalse,
      );
      expect(server.pantryItems.first['purchased_on'], day(-3));

      await tap(tester, find.text('Milch'));
      await tap(tester, byKey('pantry purchased clear'));
      await tap(tester, byKey('pantry save'));
      expect(server.bodies['PUT /pantry/$milk']!['purchased_on'], isNull);
      expect(server.pantryItems.first['purchased_on'], isNull);

      // Nothing after today is offered.
      await tap(tester, find.text('Milch'));
      await tap(tester, byKey('pantry purchased'));
      final picker = tester.widget<CalendarDatePicker>(
        find.byType(CalendarDatePicker),
      );
      expect(dayKey(picker.lastDate), day(0));
      await tap(tester, find.text('OK'));
      await tap(tester, byKey('pantry save'));
      expect(server.bodies['PUT /pantry/$milk']!['purchased_on'], day(0));
    });

    testWidgets('a query nothing holds shows similar names and says so', (
      tester,
    ) async {
      pages.server
        ..addPantryItem('Hafermilch')
        ..addPantryItem('Milch')
        ..addPantryItem('Brot');
      await show(tester);
      await type(tester, 'pantry search', 'mlch');
      expect(byKey('pantry similar'), findsOneWidget);
      expect(find.text('Brot'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Milch')).dy,
        lessThan(tester.getTopLeft(find.text('Hafermilch')).dy),
      );
      await type(tester, 'pantry search', 'milch');
      expect(byKey('pantry similar'), findsNothing);
      await type(tester, 'pantry search', 'xyzq');
      expect(find.text('Kein Artikel gefunden.'), findsOneWidget);
      expect(byKey('pantry similar'), findsNothing);
    });

    testWidgets('a batch found by its place: the product stays whole, only '
        'the found batch shows', (tester) async {
      final ids = seed();
      pages.server.addPantryItem('Mehl', unit: 'kg', location: 4);
      await show(tester);
      await type(tester, 'pantry search', 'Keller');
      expect(
        inside('pantry product ${ids.flour}', find.text('4 kg insgesamt')),
        findsOneWidget,
      );
      await tap(tester, find.text('Mehl'));
      expect(byKey('pantry item ${ids.cellar}'), findsOneWidget);
      expect(find.text('Ohne MHD'), findsNothing);
      expect(
        inside('pantry product ${ids.flour}', find.text('Vorratsschrank')),
        findsNothing,
      );
    });

    testWidgets('a new place and a new category from the form; what was typed '
        'stays', (tester) async {
      await show(tester);
      await tap(tester, byKey('pantry add'));
      await type(tester, 'pantry name', 'Wein');
      await tap(tester, byKey('pantry new location'));
      expect(find.text('Neuer Lagerort'), findsOneWidget);
      await type(tester, 'pantry new name', ' Weinregal ');
      await tap(tester, byKey('pantry new save'));
      expect(pages.server.bodies['POST /pantry/locations'], {
        'name': 'Weinregal',
      });
      expect(inside('pantry location', find.text('Weinregal')), findsOneWidget);

      await tap(tester, byKey('pantry new category'));
      expect(
        find.text('Neue Kategorie (gilt auch im Einkauf)'),
        findsOneWidget,
      );
      await type(tester, 'pantry new name', 'Keltereien');
      await tap(tester, byKey('pantry new save'));
      expect(
        inside('pantry category', find.text('Keltereien')),
        findsOneWidget,
      );
      expect(find.text('Wein'), findsOneWidget);
      await tap(tester, byKey('pantry save'));
      final body = pages.server.bodies['POST /pantry']!;
      expect(body['category'], 'Keltereien');
      expect(body['location_id'], pages.server.pantryLocations.last['id']);
    });

    testWidgets('a name that is there already is chosen, not made twice', (
      tester,
    ) async {
      await show(tester);
      await tap(tester, byKey('pantry add'));
      await tap(tester, byKey('pantry new location'));
      await type(tester, 'pantry new name', 'keller');
      await tap(tester, byKey('pantry new save'));
      expect(inside('pantry location', find.text('Keller')), findsOneWidget);
      await tap(tester, byKey('pantry new category'));
      await type(tester, 'pantry new name', 'backwaren');
      await tap(tester, byKey('pantry new save'));
      expect(inside('pantry category', find.text('Backwaren')), findsOneWidget);
      expect(pages.server.requests.where((r) => r.startsWith('POST')), isEmpty);

      // One somebody else added since the page was read.
      pages.server.pantryLocations.add({
        'id': 77,
        'name': 'Garage',
        'icon': 'package',
        'sort_order': 9,
      });
      await tap(tester, byKey('pantry new location'));
      await type(tester, 'pantry new name', 'Garage');
      await tap(tester, byKey('pantry new save'));
      expect(inside('pantry location', find.text('Garage')), findsOneWidget);
      expect(byKey('pantry failure'), findsNothing);

      pages.server.offline = true;
      await tap(tester, byKey('pantry new location'));
      await type(tester, 'pantry new name', 'Dachboden');
      await tap(tester, byKey('pantry new save'));
      expect(byKey('pantry failure'), findsOneWidget);
      expect(inside('pantry location', find.text('Garage')), findsOneWidget);
    });

    testWidgets('without the shopping no new category', (tester) async {
      pages = AccountPages(
        role: 'member',
        modules: const {'pantry': 'write', 'shopping': 'read'},
      );
      pages.server.areaAccess['shopping'] = 'read';
      await show(tester);
      await tap(tester, byKey('pantry add'));
      expect(byKey('pantry new location'), findsOneWidget);
      expect(byKey('pantry new category'), findsNothing);
    });
  });
}
