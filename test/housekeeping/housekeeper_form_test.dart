import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/housekeeping/housekeeping.dart';
import 'package:yuvomi_mobile/features/housekeeping/housekeeper_form_screen.dart';
import 'package:yuvomi_mobile/features/housekeeping/housekeeping_screen.dart';

import '../account/account_pages.dart';

/// "Haushaltshilfe hinzufügen" and "Haushaltshilfe bearbeiten" for an
/// admin, with the administration.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  late AccountPages app;

  Future<void> fill(WidgetTester tester) async {
    await tester.runAsync(() async {
      final api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: app.server.credential,
        httpClient: app.server.client,
      );
      await AreaStore(app.db).replace(
        housekeepingArea,
        await readHousekeepingRows(api),
        idOf: housekeepingRowId,
      );
      await app.db.writeMeta(
        AreaStore.readAtKey(housekeepingArea),
        DateTime.now().toUtc().toIso8601String(),
      );
    });
  }

  Future<void> show(WidgetTester tester, Widget page) async {
    await fill(tester);
    await app.show(tester, page);
    // Runs before the tear-down of the pages, which closes the database:
    // the watches of the page end first.
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  Finder key(String name) => find.byKey(Key(name));
  final addButton = find.byKey(const ValueKey('housekeeping add worker'));
  Map<String, dynamic> sent() => app.server.housekeeperBodies.last;

  Future<void> save(WidgetTester tester) async {
    await tester.tap(key('housekeeper save'));
    await app.settle(tester);
  }

  testWidgets('an admin sets up a help from the tab "Besuche"', (tester) async {
    app = AccountPages(modules: const {'housekeeping': 'write'});
    await show(tester, const HousekeepingScreen());
    expect(find.text('Noch keine Haushaltshilfe'), findsOneWidget);
    expect(
      find.text(
        'Profil anlegen, um Kontakte, Tagessatz und Zahlungsrhythmus '
        'festzulegen.',
      ),
      findsOneWidget,
    );
    expect(addButton, findsOneWidget);

    await tester.tap(addButton);
    await app.settle(tester);
    expect(find.text('Haushaltshilfe hinzufügen'), findsWidgets);
    await tester.enterText(key('housekeeper name'), 'Jonas');
    await tester.enterText(key('housekeeper rate'), '62,50');
    await save(tester);

    expect(find.text('Profil der Haushaltshilfe gespeichert.'), findsOneWidget);
    expect(find.byKey(const ValueKey('housekeeper 1')), findsOneWidget);
    expect(sent()['display_name'], 'Jonas');
    expect(sent()['daily_rate'], 62.5);
    expect(sent()['rate_type'], 'daily');
    expect(sent()['username'], isNull);
    expect(sent()['calendar_color'], '#0891B2');
    expect(sent(), isNot(contains('id')));
    expect(app.syncs, 1);
  });

  testWidgets('"Haushaltshilfe hinzufügen" stands on "Besuche" only', (
    tester,
  ) async {
    app = AccountPages(modules: const {'housekeeping': 'write'});
    app.server.addHousekeeper('Maria');
    await show(tester, const HousekeepingScreen());
    expect(addButton, findsOneWidget);

    await tester.tap(find.text('Arbeiten'));
    await app.settle(tester);
    expect(addButton, findsNothing);
    await tester.tap(find.text('Besuche'));
    await app.settle(tester);
    expect(addButton, findsOneWidget);
  });

  testWidgets('what does not fit is named at the field', (tester) async {
    app = AccountPages(modules: const {'housekeeping': 'write'});
    await show(tester, const HousekeeperFormScreen());

    await tester.enterText(key('housekeeper username'), 'jo');
    await tester.enterText(key('housekeeper rate'), '-3');
    await save(tester);

    expect(find.text('Gib einen Namen ein.'), findsOneWidget);
    expect(find.textContaining('3 bis 64 Zeichen'), findsOneWidget);
    expect(
      find.text('Bitte einen Betrag von 0 oder mehr eingeben.'),
      findsOneWidget,
    );
    expect(app.server.housekeeperBodies, isEmpty);
  });

  testWidgets('a name of the account that is taken is said at the field', (
    tester,
  ) async {
    app = AccountPages(modules: const {'housekeeping': 'write'});
    await show(tester, const HousekeeperFormScreen());

    await tester.enterText(key('housekeeper name'), 'Jonas');
    await tester.enterText(key('housekeeper username'), 'ben');
    await save(tester);

    expect(
      find.text('Diesen Benutzernamen hat schon ein anderes Konto.'),
      findsOneWidget,
    );
    expect(app.left, isFalse);
    expect(app.server.housekeepers, isEmpty);
  });

  testWidgets('an admin changes a help from its profile', (tester) async {
    app = AccountPages(modules: const {'housekeeping': 'write'});
    final maria = app.server.addHousekeeper(
      'Maria',
      phone: '0221 123',
      notes: 'Schlüssel',
    );
    await show(tester, const HousekeepingScreen());

    await tester.tap(find.text('Maria'));
    await app.settle(tester);
    await tester.tap(find.byKey(const ValueKey('housekeeper edit')));
    await app.settle(tester);
    expect(find.text('Haushaltshilfe bearbeiten'), findsOneWidget);
    // What is behind "Weitere Angaben" is open, it holds something.
    expect(find.text('0221 123'), findsOneWidget);

    await tester.tap(find.text('Stundensatz').first);
    await app.settle(tester);
    await tester.enterText(key('housekeeper rate'), '15');
    await save(tester);

    expect(find.text('Profil der Haushaltshilfe gespeichert.'), findsOneWidget);
    expect(sent()['id'], maria);
    expect(sent()['rate_type'], 'hourly');
    expect(sent()['hourly_rate'], 15);
    // The other rate goes as it was saved.
    expect(sent()['daily_rate'], 80);
    expect(sent()['phone'], '0221 123');
    expect(sent()['notes'], 'Schlüssel');
    expect(sent()['username'], 'housekeeper_101');
    expect(
      find.descendant(
        of: find.byKey(ValueKey('housekeeper $maria')),
        matching: find.textContaining('15,00'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a birthday without its year and a picture go along', (
    tester,
  ) async {
    app = AccountPages(modules: const {'housekeeping': 'write'});
    await show(
      tester,
      HousekeeperFormScreen(
        pickPicture: (_, _) async => 'data:image/jpeg;base64,AAAA',
      ),
    );

    await tester.enterText(key('housekeeper name'), 'Jonas');
    await tester.tap(find.text('Bild wählen'));
    await app.settle(tester);
    await tester.tap(find.text('Weitere Angaben'));
    await app.settle(tester);
    await tester.tap(key('housekeeper birthday'));
    await app.settle(tester);
    await tester.tap(find.byIcon(Icons.edit_outlined).last);
    await app.settle(tester);
    await tester.enterText(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.byType(TextField),
      ),
      '04.05.1987',
    );
    await tester.tap(find.text('OK'));
    await app.settle(tester);
    await tester.tap(key('housekeeper year unknown'));
    await app.settle(tester);
    await save(tester);

    expect(sent()['avatar_data'], 'data:image/jpeg;base64,AAAA');
    expect(sent()['birth_date'], '2000-05-04');
    expect(sent()['birth_year_unknown'], true);
  });

  testWidgets('without the administration the entries stay', (tester) async {
    app = AccountPages(modules: const {'housekeeping': 'write'});
    await show(tester, const HousekeeperFormScreen());
    await app.unlock.forget();

    await tester.enterText(key('housekeeper name'), 'Jonas');
    await save(tester);

    expect(
      find.text('Dazu melde zuerst die Verwaltung an (Mehr → Verwaltung).'),
      findsOneWidget,
    );
    expect(app.left, isFalse);
    expect(find.text('Jonas'), findsOneWidget);
    expect(app.server.housekeeperBodies, isEmpty);
  });

  testWidgets('leaving with changes asks first', (tester) async {
    app = AccountPages(modules: const {'housekeeping': 'write'});
    await show(tester, const HousekeeperFormScreen());

    await tester.enterText(key('housekeeper name'), 'Jonas');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await app.settle(tester);

    expect(find.text('Eingaben verwerfen?'), findsOneWidget);
    expect(app.left, isFalse);
  });

  testWidgets('a member gets neither button', (tester) async {
    app = AccountPages(
      modules: const {'housekeeping': 'write'},
      role: 'member',
    );
    app.server.addHousekeeper('Maria');
    await show(tester, const HousekeepingScreen());

    expect(addButton, findsNothing);
    await tester.tap(find.text('Maria'));
    await app.settle(tester);
    expect(find.byKey(const ValueKey('housekeeper profile')), findsOneWidget);
    expect(find.byKey(const ValueKey('housekeeper edit')), findsNothing);
  });

  testWidgets('an admin who may only read gets neither button', (tester) async {
    app = AccountPages(modules: const {'housekeeping': 'read'});
    await show(tester, const HousekeepingScreen());

    expect(addButton, findsNothing);
    expect(
      find.text(
        'Ein Admin legt das Profil an, mit Kontakten, Tagessatz und '
        'Zahlungsrhythmus.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('without the rates the profile is not changed', (tester) async {
    app = AccountPages(modules: const {'housekeeping': 'write'});
    app.server
      ..addHousekeeper('Maria')
      ..housekeepingAmounts = false;
    await show(tester, const HousekeepingScreen());

    await tester.tap(find.text('Maria'));
    await app.settle(tester);
    expect(find.byKey(const ValueKey('housekeeper edit')), findsNothing);
  });
}
