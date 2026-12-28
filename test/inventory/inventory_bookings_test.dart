import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_bookings.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Choosing a booking for a thing, and opening one it is linked with.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late int tyres;

  setUpAll(initializeDateFormatting);

  setUp(() {
    chosenAppLanguage = 'de';
    server = FakeServer()..clock = () => DateTime(2026, 12, 12, 12);
    db = AppDatabase(NativeDatabase.memory());
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    tyres = server.addBudgetEntry('Reifen', -480, '2026-11-20')!;
    final series = server.addBudgetEntry('Leasing', -300, '2026-10-01')!;
    server
      ..addBudgetEntry('Leasing', -300, '2026-11-01', parent: series)
      ..addBudgetEntry('Strom', -80, '2026-11-25', pending: true)
      ..addBudgetEntry('Brot', -3.5, '2026-12-12');
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
          budgetReaderProvider.overrideWithValue(BudgetReader(api)),
        ],
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: child),
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
    await tester.pumpAndSettle();
  }

  testWidgets('the choice shows what is booked and of its own, month by '
      'month, and answers the one tapped', (tester) async {
    BudgetEntry? chosen;
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async =>
              chosen = await pickInventoryBooking(context, month: '2026-11'),
          child: const Text('wählen'),
        ),
      ),
    );
    await tester.tap(find.text('wählen'));
    await tester.pumpAndSettle();
    expect(find.text('Buchung auswählen'), findsOne);
    expect(find.text('November 2026'), findsOne);
    expect(find.text('Reifen'), findsOne);
    // An occurrence of a series and an expected entry cannot be linked.
    expect(find.text('Leasing'), findsNothing);
    expect(find.text('Strom'), findsNothing);

    await tester.tap(find.byTooltip('Vorheriger Monat'));
    await tester.pumpAndSettle();
    expect(find.text('Leasing'), findsOne);
    await tester.tap(find.byTooltip('Nächster Monat'));
    await tester.tap(find.byTooltip('Nächster Monat'));
    await tester.pumpAndSettle();
    expect(find.text('Dezember 2026'), findsOne);
    await tester.tap(find.text('Brot'));
    await tester.pumpAndSettle();
    expect(chosen?.title, 'Brot');
  });

  testWidgets('without network the choice says so and tries again', (
    tester,
  ) async {
    server.offline = true;
    await pump(tester, const InventoryBookingPicker(month: '2026-11'));
    expect(
      find.text('Buchungen verknüpfen geht nur mit Verbindung zum Server.'),
      findsOne,
    );
    server.offline = false;
    await tester.tap(find.text('Erneut versuchen'));
    await tester.pumpAndSettle();
    expect(find.text('Reifen'), findsOne);
  });

  testWidgets('a linked booking opens as the budget shows it; one that is '
      'gone says so', (tester) async {
    InventoryBooking booking(int id) => InventoryBooking(
      entryId: id,
      title: 'Reifen',
      amount: -480,
      day: DateTime(2026, 11, 20),
    );
    await pump(
      tester,
      Consumer(
        builder: (context, ref, _) => Column(
          children: [
            TextButton(
              onPressed: () =>
                  openInventoryBooking(context, ref, booking(tyres)),
              child: const Text('öffnen'),
            ),
            TextButton(
              onPressed: () => openInventoryBooking(context, ref, booking(999)),
              child: const Text('weg'),
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('öffnen'));
    await tester.pumpAndSettle();
    expect(find.text('Datum'), findsOne);
    expect(find.text('20.11.2026'), findsOne);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.text('weg'));
    await tester.pumpAndSettle();
    expect(find.text('Die Buchung gibt es nicht mehr.'), findsOne);
  });
}
