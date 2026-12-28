import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/housekeeping/housekeeping.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/features/housekeeping/housekeeping_screen.dart';

import '../account/account_pages.dart';

/// The report of a paid visit for an admin: taking the payment back,
/// changing and deleting it, with the administration.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  final now = DateTime.now();
  final eight = DateTime(now.year, now.month, now.day, 8, 15);
  final noon = DateTime(now.year, now.month, now.day, 12, 30);
  String money(num amount) =>
      '${NumberFormat.decimalPatternDigits(locale: 'de', decimalDigits: 2).format(amount)}\u00a0€';
  final day = numericDate(eight);

  late AccountPages app;

  void paidVisit({String role = 'admin'}) {
    app = AccountPages(modules: const {'housekeeping': 'write'}, role: role);
    final maria = app.server.addHousekeeper('Maria');
    app.server.addHousekeepingVisit(maria, eight, checkOut: noon, paidAt: noon);
  }

  Map<String, dynamic> row() => app.server.housekeepingVisits.single;

  Future<void> show(WidgetTester tester) async {
    // What the last sync read.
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
    await app.show(tester, const HousekeepingScreen());
    // Runs before the tear-down of the pages, which closes the database:
    // the watches of the page end first.
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  Future<void> report(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('housekeeping visit 1')));
    await app.settle(tester);
    expect(find.text('Besuchsbericht'), findsOneWidget);
  }

  Finder key(String name) => find.byKey(ValueKey('housekeeping $name'));

  Finder inside(String name, Finder matching) =>
      find.descendant(of: key(name), matching: matching);

  testWidgets('an admin takes the payment back', (tester) async {
    paidVisit();
    await show(tester);
    await report(tester);

    expect(
      find.text('Ändern oder löschen nur durch einen Admin'),
      findsNothing,
    );
    expect(key('pay'), findsNothing);
    expect(key('unpay'), findsOneWidget);
    expect(key('edit'), findsOneWidget);
    expect(key('delete'), findsOneWidget);

    await tester.tap(key('unpay'));
    await app.settle(tester);
    expect(find.text('Zahlung zurücknehmen?'), findsOneWidget);
    expect(
      find.text(
        'Der Besuch gilt wieder als ausstehend. Eine zugehörige '
        'Zahlungsaufgabe wird wieder geöffnet.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Abbrechen'));
    await app.settle(tester);
    expect(row()['paid_at'], isNotNull);

    await report(tester);
    await tester.tap(key('unpay'));
    await app.settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Zahlung zurücknehmen'));
    await app.settle(tester);

    expect(
      find.text('Zahlung für den Besuch vom $day zurückgenommen.'),
      findsOneWidget,
    );
    expect(row()['paid_at'], isNull);
    expect(inside('visit 1', find.text('Ausstehend')), findsOneWidget);
    expect(app.vault.prompts, isEmpty);
  });

  testWidgets('an admin changes a paid visit, and it stays paid', (
    tester,
  ) async {
    paidVisit();
    await show(tester);
    await report(tester);

    await tester.tap(key('edit'));
    await app.settle(tester);
    await tester.enterText(key('visit amount'), '90');
    await tester.enterText(key('visit extras'), '5');
    await tester.tap(key('visit save'));
    await app.settle(tester);

    expect(find.text('Besuch aktualisiert.'), findsOneWidget);
    expect(row()['daily_rate'], 90);
    expect(row()['paid_at'], isNotNull);
    expect(inside('visit 1', find.text('Bezahlt')), findsOneWidget);
    expect(inside('visit 1', find.textContaining(money(95))), findsOneWidget);
  });

  testWidgets('an admin deletes a paid visit, with "Rückgängig"', (
    tester,
  ) async {
    paidVisit();
    await show(tester);
    await report(tester);

    await tester.tap(key('delete'));
    await app.settle(tester);
    expect(find.text('Besuch vom $day gelöscht.'), findsOneWidget);
    expect(key('visit 1'), findsNothing);
    expect(app.server.housekeepingVisits, hasLength(1));

    await tester.pump(housekeepingUndoTime);
    await app.settle(tester);
    expect(app.server.housekeepingVisits, isEmpty);
  });

  testWidgets('without the administration it says where it opens', (
    tester,
  ) async {
    paidVisit();
    await show(tester);
    await app.unlock.forget();
    expect(app.admin.stage, AdminStage.none);
    await report(tester);

    await tester.tap(key('unpay'));
    await app.settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Zahlung zurücknehmen'));
    await app.settle(tester);

    expect(
      find.text('Dazu melde zuerst die Verwaltung an (Mehr → Verwaltung).'),
      findsOneWidget,
    );
    expect(row()['paid_at'], isNotNull);
    expect(inside('visit 1', find.text('Bezahlt')), findsOneWidget);
  });

  testWidgets('a deleted paid visit comes back where the administration '
      'is closed', (tester) async {
    paidVisit();
    await show(tester);
    await app.unlock.forget();
    await report(tester);

    await tester.tap(key('delete'));
    await app.settle(tester);
    await tester.pump(housekeepingUndoTime);
    await app.settle(tester);

    expect(
      find.text('Dazu melde zuerst die Verwaltung an (Mehr → Verwaltung).'),
      findsOneWidget,
    );
    expect(key('visit 1'), findsOneWidget);
    expect(app.server.housekeepingVisits, hasLength(1));
  });

  testWidgets('a member is told that only an admin may', (tester) async {
    paidVisit(role: 'member');
    await show(tester);
    await report(tester);

    expect(
      find.text('Ändern oder löschen nur durch einen Admin'),
      findsOneWidget,
    );
    expect(key('unpay'), findsNothing);
    expect(key('edit'), findsNothing);
    expect(key('delete'), findsNothing);
  });

  testWidgets('an open visit of an admin stays with the device', (
    tester,
  ) async {
    app = AccountPages(modules: const {'housekeeping': 'write'});
    final maria = app.server.addHousekeeper('Maria');
    app.server.addHousekeepingVisit(maria, eight, checkOut: noon);
    await show(tester);
    await report(tester);

    expect(key('unpay'), findsNothing);
    expect(key('pay'), findsOneWidget);
    await tester.tap(key('edit'));
    await app.settle(tester);
    await tester.enterText(key('visit amount'), '70');
    await tester.tap(key('visit save'));
    await app.settle(tester);

    expect(find.text('Besuch aktualisiert.'), findsOneWidget);
    expect(row()['daily_rate'], 70);
    // Sent by the device, not by the administration.
    expect(
      app.server.headers['PUT /housekeeping/visits/1']?['Authorization'],
      startsWith('Bearer '),
    );
  });
}
