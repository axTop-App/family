import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_failure.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_history.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_item_screen.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_log_sheet.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The receipts, the bookings and the history at a thing, and the sheet
/// for an entry of its service log.
void main() {
  final today = DateTime.utc(2026, 12, 10);

  setUpAll(initializeDateFormatting);

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(1080, 4000);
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
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  const vehicles = InventoryCategory(
    key: 'vehicles',
    builtIn: true,
    tracksOdometer: true,
  );
  final car = InventoryItem.fromRow({
    'id': 2,
    'name': 'Auto',
    'category': 'vehicles',
    'status': 'active',
    'created_by': 1,
    'odometer': 84500,
    'odometer_unit': 'km',
    'odometer_on': '2026-11-01',
    'tracked_dates': <Object>[],
    'attachments': [
      {'id': 1, 'document_id': 7, 'name': 'KFZ Schein'},
      {'id': 2, 'document_id': 8, 'name': 'Rechnung Reifen'},
    ],
    'linked_entries': [
      {
        'id': 2,
        'entry_id': 12,
        'role': 'accessory',
        'title': 'Dachbox',
        'amount': -30,
        'date': '2026-12-05',
      },
      {
        'id': 3,
        'entry_id': 13,
        'role': 'purchase',
        'title': 'Autohaus',
        'amount': -9000,
        'date': '2026-11-15',
      },
    ],
  })!;
  final bare = InventoryItem.fromRow({
    'id': 3,
    'name': 'Laptop',
    'category': 'electronics',
    'status': 'active',
    'created_by': 1,
    'tracked_dates': <Object>[],
    'attachments': null,
    'linked_entries': <Object>[],
  })!;

  final inspection = HistoryLog(
    id: 1,
    label: 'Inspektion',
    day: DateTime.utc(2026, 12, 5),
    odometer: 85200,
    vendor: 'Werkstatt Süd',
    note: 'Bremsen geprüft',
  );
  final history = InventoryHistory(
    entries: [
      inspection,
      HistoryBooking(
        id: 12,
        label: 'Dachbox',
        amount: -30,
        role: 'accessory',
        day: DateTime.utc(2026, 12, 5),
      ),
      HistoryDocument(
        id: 7,
        label: 'KFZ Schein',
        day: DateTime.utc(2026, 12, 5),
      ),
      HistoryBooking(
        id: 11,
        label: 'Wartung',
        amount: -120.5,
        day: DateTime.utc(2026, 12, 3),
      ),
      HistoryLog(id: 2, label: 'Reifen', day: DateTime.utc(2026, 11, 1)),
    ],
    total: -150.5,
  );

  // The amounts carry a non-breaking space before the sign of the currency.
  Finder amount(String text) => find.text(text.replaceAll(' ', ' '));

  group('receipts and bookings', () {
    testWidgets('a thing names its receipts; one the device holds opens, '
        'another stands by its name alone', (tester) async {
      final opened = <int>[];
      await show(
        tester,
        InventoryItemView(
          item: car,
          category: vehicles,
          today: today,
          heldDocuments: const {7},
          onOpenDocument: opened.add,
        ),
      );

      expect(find.text('Belege'), findsOneWidget);
      await tester.tap(find.text('Rechnung Reifen'));
      await tester.tap(find.text('KFZ Schein'));

      expect(opened, [7]);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    });

    testWidgets('a thing names its bookings with what they are to it, '
        'their day and their amount in the currency of the '
        'household', (tester) async {
      await show(
        tester,
        InventoryItemView(
          item: car,
          category: vehicles,
          today: today,
          currency: 'CHF',
        ),
      );

      expect(find.text('Verknüpfte Buchungen'), findsOneWidget);
      expect(find.text('Zubehör · 5. Dez. 2026'), findsOneWidget);
      expect(find.text('Kauf · 15. Nov. 2026'), findsOneWidget);
      expect(amount('-30,00 CHF'), findsOneWidget);
      expect(amount('-9.000,00 CHF'), findsOneWidget);
    });

    testWidgets('bookings open, are taken off and linked where the account '
        'may', (tester) async {
      final opened = <int>[];
      final unlinked = <int>[];
      var added = 0;
      await show(
        tester,
        InventoryBookings(
          bookings: car.bookings,
          onOpen: (booking) => opened.add(booking.entryId),
          onUnlink: (booking) => unlinked.add(booking.entryId),
          onAdd: () => added++,
        ),
      );
      await tester.tap(find.text('Dachbox'));
      await tester.tap(find.byTooltip('Verknüpfung lösen').last);
      await tester.tap(find.text('Buchung hinzufügen'));
      expect(opened, [12]);
      expect(unlinked, [13]);
      expect(added, 1);
    });

    testWidgets('without bookings, who may link sees the section and says '
        'there is none yet', (tester) async {
      await show(
        tester,
        InventoryItemView(item: bare, today: today, onLinkBooking: () {}),
      );
      expect(find.text('Verknüpfte Buchungen'), findsOneWidget);
      expect(find.text('Noch keine Buchung verknüpft.'), findsOneWidget);
      expect(find.text('Buchung hinzufügen'), findsOneWidget);
    });

    testWidgets('without a currency read yet, amounts stand in '
        'euros', (tester) async {
      await show(tester, InventoryBookings(bookings: car.bookings));

      expect(amount('-30,00 €'), findsOneWidget);
    });

    testWidgets('a thing without them, or of an account that may not read '
        'documents, has neither section', (tester) async {
      await show(tester, InventoryItemView(item: bare, today: today));

      expect(find.text('Belege'), findsNothing);
      expect(find.text('Verknüpfte Buchungen'), findsNothing);
      expect(find.text('Verlauf'), findsNothing);
    });

    testWidgets('read in English', (tester) async {
      await show(
        tester,
        InventoryItemView(item: car, category: vehicles, today: today),
        locale: 'en',
      );

      expect(find.text('Receipts'), findsOneWidget);
      expect(find.text('Linked bookings'), findsOneWidget);
      expect(find.text('Accessory · Dec 5, 2026'), findsOneWidget);
    });
  });

  group('the course of the readings', () {
    final car = InventoryHistory(
      entries: [
        HistoryLog(
          id: 4,
          label: 'Scheibenwischer',
          day: DateTime.utc(2026, 11, 2),
        ),
        HistoryLog(
          id: 3,
          label: 'Ölwechsel',
          day: DateTime.utc(2026, 9, 30),
          odometer: 46020,
        ),
        HistoryBooking(
          id: 9,
          label: 'Reifen',
          amount: -400,
          role: 'maintenance',
          day: DateTime.utc(2026, 6, 20),
        ),
        HistoryLog(
          id: 2,
          label: 'Reifenwechsel',
          day: DateTime.utc(2026, 6, 20),
          odometer: 43150,
        ),
        HistoryLog(
          id: 1,
          label: 'Inspektion',
          day: DateTime.utc(2026, 3, 14),
          odometer: 39800,
        ),
      ],
    );

    test('every entry with a reading, and the thing\'s own where no entry '
        'lies on its day, the oldest first', () {
      String text(List<({DateTime day, int value})> points) => [
        for (final point in points)
          '${point.day.month}/${point.day.day} ${point.value}',
      ].join(', ');
      expect(
        text(
          odometerPoints(
            car,
            odometer: 48200,
            odometerOn: DateTime.utc(2026, 12, 10),
          ),
        ),
        '3/14 39800, 6/20 43150, 9/30 46020, 12/10 48200',
      );
      expect(
        text(
          odometerPoints(
            car,
            odometer: 46100,
            odometerOn: DateTime.utc(2026, 9, 30),
          ),
        ),
        '3/14 39800, 6/20 43150, 9/30 46020',
      );
      expect(odometerPoints(car, odometer: 48200), hasLength(3));
      expect(odometerPoints(null, odometer: 1, odometerOn: DateTime(2026)), [
        (day: DateTime(2026), value: 1),
      ]);
    });

    testWidgets('stands before the entries from two readings on, and tells '
        'a screen reader every point', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(
        tester,
        InventoryHistoryView(
          history: car,
          unit: 'km',
          odometer: 48200,
          odometerOn: DateTime.utc(2026, 12, 10),
        ),
      );
      final chart = find.byKey(const ValueKey('inventory odometer chart'));
      expect(chart, findsOneWidget);
      expect(find.text('Kilometerstand über die Zeit'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          'Kilometerstand über die Zeit, 14. März 2026: 39.800 km, '
          '20. Juni 2026: 43.150 km, 30. Sept. 2026: 46.020 km, '
          '10. Dez. 2026: 48.200 km',
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.text('Verlauf')).dy,
        lessThan(tester.getTopLeft(chart).dy),
      );
      expect(
        tester.getTopLeft(chart).dy,
        lessThan(tester.getTopLeft(find.text('Scheibenwischer')).dy),
      );
      semantics.dispose();

      // One reading is no course.
      await show(
        tester,
        InventoryHistoryView(
          history: InventoryHistory(entries: [car.entries[1]]),
          unit: 'km',
        ),
      );
      expect(chart, findsNothing);
      expect(find.text('Kilometerstand über die Zeit'), findsNothing);
    });
  });

  group('the history', () {
    testWidgets('names each line with its day and what its kind has to '
        'say, and what was booked in sum', (tester) async {
      await show(
        tester,
        InventoryHistoryView(history: history, currency: 'EUR', unit: 'km'),
      );

      expect(find.text('Verlauf'), findsOneWidget);
      expect(
        find.text('5. Dez. 2026 · Werkstatt Süd · 85.200 km · Bremsen geprüft'),
        findsOneWidget,
      );
      expect(find.text('5. Dez. 2026 · Zubehör'), findsOneWidget);
      expect(find.text('3. Dez. 2026 · Reparatur/Wartung'), findsOneWidget);
      expect(find.text('5. Dez. 2026'), findsOneWidget);
      expect(find.text('1. Nov. 2026'), findsOneWidget);
      expect(amount('-120,50 €'), findsOneWidget);
      expect(find.text('Gesamtkosten'), findsOneWidget);
      expect(amount('-150,50 €'), findsOneWidget);
      // In the order of the server.
      final labels = [
        'Inspektion',
        'Dachbox',
        'KFZ Schein',
        'Wartung',
        'Reifen',
      ];
      final tops = [
        for (final label in labels) tester.getTopLeft(find.text(label)).dy,
      ];
      expect(tops, [...tops]..sort());
      expect(find.text('Eintrag hinzufügen'), findsNothing);
    });

    testWidgets('without costs names no sum', (tester) async {
      await show(
        tester,
        InventoryHistoryView(history: InventoryHistory(entries: [inspection])),
      );

      expect(find.text('Gesamtkosten'), findsNothing);
    });

    testWidgets('that is empty is left out for an account that may not '
        'change the thing, and says so to one that may', (tester) async {
      await show(
        tester,
        const InventoryHistoryView(history: InventoryHistory()),
      );
      expect(find.text('Verlauf'), findsNothing);

      await show(
        tester,
        InventoryHistoryView(history: const InventoryHistory(), onAdd: () {}),
      );
      expect(find.text('Verlauf'), findsOneWidget);
      expect(find.text('Noch nichts eingetragen.'), findsOneWidget);
      expect(find.text('Eintrag hinzufügen'), findsOneWidget);
    });

    testWidgets('that was never read shows that it is being read, and '
        'after a read that failed says so and offers another '
        'try', (tester) async {
      var tries = 0;
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('de'),
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: InventoryHistoryView(history: null, loading: true),
          ),
        ),
      );
      // The bar never comes to rest: one frame for the texts is enough.
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      await show(
        tester,
        InventoryHistoryView(
          history: null,
          failed: true,
          onRetry: () => tries++,
        ),
      );
      expect(
        find.text('Der Verlauf ist auf diesem Gerät noch nicht geladen.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Erneut versuchen'));
      expect(tries, 1);
    });

    testWidgets('that was read stands also while it is read again or '
        'after a read that failed', (tester) async {
      await show(
        tester,
        InventoryHistoryView(history: history, loading: true, failed: true),
      );

      expect(find.text('Inspektion'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('Erneut versuchen'), findsNothing);
    });

    testWidgets('only an entry of the service log opens, and only for an '
        'account that may change the thing', (tester) async {
      final opened = <int>[];
      await show(
        tester,
        InventoryHistoryView(
          history: history,
          onOpen: (entry) => opened.add(entry.id),
        ),
      );
      for (final label in ['Dachbox', 'KFZ Schein', 'Wartung', 'Reifen']) {
        await tester.tap(find.text(label));
      }
      expect(opened, [2]);

      await show(tester, InventoryHistoryView(history: history));
      await tester.tap(find.text('Reifen'));
      expect(opened, [2]);
    });

    testWidgets('reads in English', (tester) async {
      await show(
        tester,
        InventoryHistoryView(history: history, unit: 'mi', onAdd: () {}),
        locale: 'en',
      );

      expect(find.text('History'), findsOneWidget);
      expect(find.text('Dec 3, 2026 · Repair/maintenance'), findsOneWidget);
      expect(find.text('Total cost'), findsOneWidget);
      expect(find.text('Add entry'), findsOneWidget);
      expect(find.textContaining('85,200 mi'), findsOneWidget);
    });
  });

  group('the service log at a thing', () {
    Future<void> page(
      WidgetTester tester, {
      List<String>? sent,
      InventoryFailure? answer,
      InventoryItem? item,
      InventoryCategory? category = vehicles,
      bool mayWrite = true,
    }) => show(
      tester,
      InventoryItemView(
        item: item ?? car,
        category: category,
        today: today,
        history: history,
        log: mayWrite
            ? (
                add: (draft, key) async {
                  sent?.add('add ${draft.toBody()}');
                  return answer;
                },
                change: (entry, draft) async {
                  sent?.add('change ${entry.id} ${draft.toBody()}');
                  return answer;
                },
                delete: (entry) async {
                  sent?.add('delete ${entry.id}');
                  return answer;
                },
              )
            : null,
      ),
    );

    testWidgets('a new entry asks what was done, when, by whom and at '
        'what reading, and is filed', (tester) async {
      final sent = <String>[];
      await page(tester, sent: sent);

      await tester.tap(find.text('Eintrag hinzufügen'));
      await tester.pumpAndSettle();
      expect(find.text('Neuer Eintrag im Wartungsbuch'), findsOneWidget);
      expect(find.text('10. Dez. 2026'), findsOneWidget);
      expect(find.text('Löschen'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextField, 'Bezeichnung'),
        ' Ölwechsel ',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Zählerstand (km)'),
        '85300',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Werkstatt oder Händler'),
        'Werkstatt Süd',
      );
      await tester.enterText(find.widgetWithText(TextField, 'Notiz'), '5W-30');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(sent, [
        'add {label: Ölwechsel, performed_on: 2026-12-10, odometer: 85300, '
            'vendor: Werkstatt Süd, note: 5W-30}',
      ]);
      expect(find.byType(ServiceLogSheet), findsNothing);
    });

    testWidgets('without what was done nothing is sent', (tester) async {
      final sent = <String>[];
      await page(tester, sent: sent);

      await tester.tap(find.text('Eintrag hinzufügen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(find.text('Die Bezeichnung fehlt.'), findsOneWidget);
      expect(sent, isEmpty);
      expect(find.byType(ServiceLogSheet), findsOneWidget);
    });

    testWidgets('a thing of a category without readings is asked for '
        'none', (tester) async {
      await page(tester, item: bare, category: null);

      await tester.tap(find.text('Eintrag hinzufügen'));
      await tester.pumpAndSettle();

      expect(find.text('Bezeichnung'), findsOneWidget);
      expect(find.textContaining('Zählerstand'), findsNothing);
    });

    testWidgets('an entry opens with what it holds; changed, all of it is '
        'sent', (tester) async {
      final sent = <String>[];
      await page(tester, sent: sent);

      await tester.tap(find.text('Inspektion'));
      await tester.pumpAndSettle();
      expect(find.text('Eintrag ändern'), findsOneWidget);
      expect(find.text('5. Dez. 2026'), findsWidgets);
      expect(find.widgetWithText(TextField, '85200'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Werkstatt Süd'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Bremsen geprüft'),
        '',
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(sent, [
        'change 1 {label: Inspektion, performed_on: 2026-12-05, '
            'odometer: 85200, vendor: Werkstatt Süd}',
      ]);
      expect(find.byType(ServiceLogSheet), findsNothing);
    });

    testWidgets('an entry saved as it was closes the sheet and sends '
        'nothing', (tester) async {
      final sent = <String>[];
      await page(tester, sent: sent);

      await tester.tap(find.text('Inspektion'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(sent, isEmpty);
      expect(find.byType(ServiceLogSheet), findsNothing);
    });

    testWidgets('a reading an entry carries is shown and sent also where '
        'the category has none', (tester) async {
      final sent = <String>[];
      await page(tester, sent: sent, item: bare, category: null);

      await tester.tap(find.text('Inspektion'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '85200'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Inspektion'),
        'HU',
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(sent.single, contains('label: HU'));
      expect(sent.single, contains('odometer: 85200'));
    });

    testWidgets('an entry is deleted after the app has asked', (tester) async {
      final sent = <String>[];
      await page(tester, sent: sent);

      await tester.tap(find.text('Reifen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Eintrag „Reifen“ löschen?'), findsOneWidget);
      await tester.tap(find.text('Abbrechen').last);
      await tester.pumpAndSettle();
      expect(sent, isEmpty);
      expect(find.byType(ServiceLogSheet), findsOneWidget);

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();

      expect(sent, ['delete 2']);
      expect(find.byType(ServiceLogSheet), findsNothing);
    });

    testWidgets('what the server refuses is said, and what was entered '
        'stays', (tester) async {
      await page(tester, answer: InventoryFailure.odometerTooLow);

      await tester.tap(find.text('Eintrag hinzufügen'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Bezeichnung'),
        'Ölwechsel',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Zählerstand (km)'),
        '100',
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(
        find.text('Der Zählerstand liegt unter dem zuletzt eingetragenen.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextField, 'Ölwechsel'), findsOneWidget);
      expect(find.widgetWithText(TextField, '100'), findsOneWidget);
    });

    testWidgets('an entry that is gone is said to be gone', (tester) async {
      await page(tester, answer: InventoryFailure.logGone);

      await tester.tap(find.text('Reifen'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Reifen'), 'Räder');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Den Eintrag gibt es nicht mehr. Der Verlauf wird neu geladen.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an account that may not change the thing sees the history '
        'and can neither add nor open', (tester) async {
      await page(tester, mayWrite: false);

      expect(find.text('Inspektion'), findsOneWidget);
      expect(find.text('Eintrag hinzufügen'), findsNothing);
      await tester.tap(find.text('Inspektion'));
      await tester.pumpAndSettle();
      expect(find.byType(ServiceLogSheet), findsNothing);
    });
  });

  group('the sheet of an entry', () {
    Future<void> open(
      WidgetTester tester, {
      required Future<InventoryFailure?> Function(CompletionDraft, String) save,
      String locale = 'de',
    }) async {
      await show(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<bool>(
              context: context,
              isScrollControlled: true,
              builder: (context) => ServiceLogSheet(
                title: 'Neuer Eintrag',
                today: today,
                odometerUnit: 'km',
                withLabel: true,
                save: save,
              ),
            ),
            child: const Text('öffnen'),
          ),
        ),
        locale: locale,
      );
      await tester.tap(find.text('öffnen'));
      await tester.pumpAndSettle();
    }

    testWidgets('a new entry that got no answer stays as it was sent and '
        'goes again under the same key', (tester) async {
      final keys = <String>[];
      var answers = <InventoryFailure?>[InventoryFailure.unanswered, null];
      await open(
        tester,
        save: (draft, key) async {
          keys.add(key);
          final answer = answers.first;
          answers = answers.sublist(1);
          return answer;
        },
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Bezeichnung'),
        'Ölwechsel',
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Ölwechsel'),
      );
      expect(field.enabled, isFalse);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(keys, hasLength(2));
      expect(keys[0], keys[1]);
      expect(find.byType(ServiceLogSheet), findsNothing);
    });

    testWidgets('a changed entry after a refusal goes under a new '
        'key', (tester) async {
      final keys = <String>[];
      await open(
        tester,
        save: (draft, key) async {
          keys.add(key);
          return keys.length == 1 ? InventoryFailure.offline : null;
        },
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Bezeichnung'),
        'Ölwechsel',
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Ölwechsel'),
        'Ölwechsel und Filter',
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(keys, hasLength(2));
      expect(keys[0], isNot(keys[1]));
    });

    testWidgets('reads in English', (tester) async {
      await open(tester, save: (draft, key) async => null, locale: 'en');

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.textContaining('label'), findsWidgets);
    });
  });
}
