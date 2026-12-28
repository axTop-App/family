import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_draft.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_failure.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_form_screen.dart';
import 'package:yuvomi_mobile/core/widgets/square_photo_flow.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The form of a thing and the sheet of one of its dates.
const onePixel =
    'data:image/png;base64,'
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

void main() {
  setUpAll(initializeDateFormatting);

  final today = DateTime.utc(2026, 11, 28);
  const categories = [
    InventoryCategory(key: 'electronics', builtIn: true),
    InventoryCategory(key: 'vehicles', builtIn: true, tracksOdometer: true),
    InventoryCategory(key: 'tools', name: 'Werkzeug'),
    InventoryCategory(key: 'other', builtIn: true),
  ];
  const places = <InventoryPlace>[
    (id: 1, path: 'Keller'),
    (id: 2, path: 'Keller · Regal 2'),
    (id: 3, path: 'Garage'),
  ];

  /// The car as the server answers it.
  Map<String, dynamic> car({int dates = 1}) => {
    'id': 2,
    'name': 'Auto',
    'brand': 'Skoda',
    'model': 'Octavia',
    'serial_number': null,
    'category': 'vehicles',
    'location_id': 3,
    'purchase_date': '2024-03-01',
    'purchase_price': 12500.5,
    'currency': 'USD',
    'vendor': null,
    'warranty_months': 24,
    'condition': 'good',
    'status': 'active',
    'notes': null,
    'created_by': 1,
    'photo_data': 'data:image/jpeg;base64,AAAA',
    'account_username': null,
    'odometer': 84500,
    'odometer_unit': 'km',
    'odometer_on': '2026-11-01',
    'category_name': 'vehicles',
    'location_path': 'Garage',
    'tracked_dates': [
      for (var i = 0; i < dates; i++)
        {
          'id': 11 + i,
          'label': i == 0 ? 'TÜV' : 'Frist $i',
          'date': '2026-12-${10 + i}',
          'reminder_offset_days': 30,
          'interval_months': i == 0 ? 24 : null,
          'interval_distance': null,
        },
    ],
  };

  late List<Map<String, dynamic>> sent;
  late List<InventoryFormResult?> closed;
  InventoryFailure? answer;
  Completer<void>? sending;

  /// Where a photo was asked from, what comes of it, and what holds the
  /// answer back.
  late List<PhotoFrom> asked;
  InventoryDraft? kept;
  String? picked;
  Completer<void>? picking;

  setUp(() {
    sent = [];
    closed = [];
    answer = null;
    sending = null;
    asked = [];
    picked = null;
    picking = null;
  });

  Future<void> show(
    WidgetTester tester, {
    Map<String, dynamic>? read,
    bool prices = true,
    String locale = 'de',
    List<InventoryCategory> known = categories,
    List<InventoryPlace> where = places,
    bool photos = true,
    InventoryDraft? restored,
    String? waiting,
  }) async {
    // Tall enough for the whole form: a list builds only what is in sight.
    tester.view.physicalSize = const Size(800, 3200);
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
        home: InventoryForm(
          title: 'Gegenstand',
          read: read,
          categories: known,
          places: where,
          prices: prices,
          today: today,
          onSave: (body) async {
            sent.add(body);
            final wait = sending;
            if (wait != null) await wait.future;
            return answer;
          },
          onClose: closed.add,
          restored: restored,
          waitingPhoto: waiting == null ? null : (_) async => waiting,
          pickPhoto: !photos
              ? null
              : (context, from, held) async {
                  asked.add(from);
                  kept = held;
                  final wait = picking;
                  if (wait != null) await wait.future;
                  return picked;
                },
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('what the form held when Android closed it is back, with the '
      'photo taken for it', (tester) async {
    const held = InventoryDraft(
      name: 'Bohrmaschine',
      price: '1.099,50',
      notes: 'Im Keller',
      dates: [TrackedDateDraft(label: 'Kohlen', months: '12')],
    );
    final stash = jsonDecode(jsonEncode(held.toStash()));
    final restored = InventoryDraft.stashed(stash as Map<String, dynamic>);
    expect(jsonEncode(restored.toStash()), jsonEncode(held.toStash()));

    await show(tester, restored: restored, waiting: onePixel);
    await tester.pumpAndSettle();
    expect(find.text('Bohrmaschine'), findsOneWidget);
    expect(find.text('1.099,50'), findsOneWidget);
    expect(find.text('Im Keller'), findsOneWidget);
    expect(find.textContaining('Kohlen'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });

  /// The round place of the photo at the top of the form.
  final photo = find.byKey(const Key('inventory-photo'));
  Finder shownPhoto() =>
      find.descendant(of: photo, matching: find.byType(Image));

  Finder field(String label) => find.widgetWithText(TextField, label);

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.enterText(field(label), text);
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  /// Picks [option] in the list that now shows [shown].
  Future<void> choose(WidgetTester tester, String shown, String option) async {
    await tap(tester, find.text(shown));
    await tap(tester, find.text(option).last);
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Speichern'));
    await tester.pump();
    await tester.pump();
  }

  group('a new thing', () {
    testWidgets('starts in "other", there and in good shape, without a '
        'reading', (tester) async {
      await show(tester);

      expect(find.text('Sonstiges'), findsOneWidget);
      expect(find.text('Kein Ort'), findsOneWidget);
      expect(find.text('Vorhanden'), findsOneWidget);
      expect(find.text('Gut'), findsOneWidget);
      expect(field('Kaufpreis'), findsOneWidget);
      expect(field('Zählerstand'), findsNothing);
      expect(find.text('Frist hinzufügen'), findsOneWidget);
    });

    testWidgets('with only a name is sent as such and closes', (tester) async {
      await show(tester);
      await type(tester, 'Name', ' Bohrmaschine ');

      await save(tester);

      expect(sent.single, {
        'name': 'Bohrmaschine',
        'category': 'other',
        'location_id': null,
        'status': 'active',
        'condition': 'good',
        'brand': null,
        'model': null,
        'serial_number': null,
        'account_username': null,
        'vendor': null,
        'purchase_date': null,
        'purchase_price': null,
        'warranty_months': null,
        'notes': null,
        'tracked_dates': <Object?>[],
      });
      expect(closed, [InventoryFormResult.saved]);
    });

    testWidgets('is sent with what was chosen and entered', (tester) async {
      await show(tester);
      await type(tester, 'Name', 'Roller');
      await choose(tester, 'Sonstiges', 'Fahrzeuge');
      await choose(tester, 'Kein Ort', 'Keller · Regal 2');
      await choose(tester, 'Vorhanden', 'Verkauft');
      await choose(tester, 'Gut', 'Abgenutzt');
      await type(tester, 'Marke', 'Vespa');
      await type(tester, 'Kaufpreis', '1250,50');
      await type(tester, 'Garantie (Monate)', '12');
      await type(tester, 'Zählerstand', '1200');
      await choose(tester, 'km', 'mi');
      await tap(tester, find.text('Kaufdatum'));
      await tap(tester, find.text('OK'));
      await tap(tester, find.text('Abgelesen am'));
      await tap(tester, find.text('OK'));
      await type(tester, 'Notizen', 'Zweitschlüssel fehlt');

      await save(tester);

      final body = sent.single;
      expect(body['category'], 'vehicles');
      expect(body['location_id'], 2);
      expect(body['status'], 'sold');
      expect(body['condition'], 'poor');
      expect(body['brand'], 'Vespa');
      expect(body['purchase_price'], 1250.5);
      expect(body['warranty_months'], 12);
      expect(body['purchase_date'], '2026-11-28');
      expect(body['odometer'], 1200);
      expect(body['odometer_unit'], 'mi');
      expect(body['odometer_on'], '2026-11-28');
      expect(body['notes'], 'Zweitschlüssel fehlt');
    });

    testWidgets('asks for a reading only in a category that has '
        'one', (tester) async {
      await show(tester);
      expect(field('Zählerstand'), findsNothing);

      await choose(tester, 'Sonstiges', 'Fahrzeuge');
      expect(field('Zählerstand'), findsOneWidget);
      expect(find.text('Abgelesen am'), findsOneWidget);

      await choose(tester, 'Fahrzeuge', 'Werkzeug');
      expect(field('Zählerstand'), findsNothing);
    });

    testWidgets('has no price for an account that sees none', (tester) async {
      await show(tester, prices: false);
      await type(tester, 'Name', 'Ding');

      await save(tester);

      expect(field('Kaufpreis'), findsNothing);
      expect(sent.single.containsKey('purchase_price'), isFalse);
    });

    testWidgets('without a name says so and sends nothing', (tester) async {
      await show(tester);
      expect(find.text('Der Name fehlt.'), findsNothing);

      await save(tester);

      expect(find.text('Der Name fehlt.'), findsOneWidget);
      expect(sent, isEmpty);
      expect(closed, isEmpty);

      await type(tester, 'Name', 'Ding');
      expect(find.text('Der Name fehlt.'), findsNothing);
    });

    testWidgets('names a price and a warranty the server would not '
        'take', (tester) async {
      await show(tester);
      await type(tester, 'Name', 'Ding');
      await type(tester, 'Kaufpreis', '1.200,50');
      await type(tester, 'Garantie (Monate)', '601');

      await save(tester);

      expect(find.text('Der Preis muss eine Zahl ab 0 sein.'), findsOneWidget);
      expect(
        find.text('Die Garantie muss zwischen 0 und 600 Monaten liegen.'),
        findsOneWidget,
      );
      expect(sent, isEmpty);

      await type(tester, 'Kaufpreis', '1200,50');
      await type(tester, 'Garantie (Monate)', '600');
      await save(tester);

      expect(sent.single['purchase_price'], 1200.5);
      expect(sent.single['warranty_months'], 600);
    });

    testWidgets('a refusal stands on the page and keeps what was '
        'entered', (tester) async {
      await show(tester);
      await type(tester, 'Name', 'Bohrmaschine');
      answer = InventoryFailure.offline;

      await save(tester);

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('Bohrmaschine'), findsOneWidget);
      expect(closed, isEmpty);

      answer = null;
      await save(tester);

      expect(sent.length, 2);
      expect(sent.last, sent.first);
      expect(closed, [InventoryFormResult.saved]);
    });

    testWidgets('a place that is gone is said at the place and is no '
        'longer on offer', (tester) async {
      await show(tester);
      await type(tester, 'Name', 'Ding');
      await choose(tester, 'Kein Ort', 'Garage');
      answer = InventoryFailure.locationGone;

      await save(tester);

      expect(
        find.text('Den gewählten Ort gibt es nicht mehr. Wähle einen anderen.'),
        findsOneWidget,
      );
      expect(closed, isEmpty);
      expect(find.text('Garage'), findsNothing);
      await tap(tester, find.text('Kein Ort'));
      expect(find.text('Garage'), findsNothing);
      await tap(tester, find.text('Keller').last);
      expect(
        find.text('Den gewählten Ort gibt es nicht mehr. Wähle einen anderen.'),
        findsNothing,
      );

      answer = null;
      await save(tester);

      expect(sent.last['location_id'], 1);
    });

    testWidgets('stays and takes nothing while it is sent', (tester) async {
      await show(tester);
      await type(tester, 'Name', 'Ding');
      sending = Completer<void>();
      await save(tester);

      expect(find.text('Speichern'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Sonstiges'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Fahrzeuge'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Eingaben verwerfen?'), findsNothing);
      expect(closed, isEmpty);

      sending!.complete();
      await tester.pump();
      await tester.pump();

      expect(closed, [InventoryFormResult.saved]);
    });

    testWidgets('asks before what was entered goes', (tester) async {
      await show(tester);

      // Nothing entered: nothing to ask.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Eingaben verwerfen?'), findsNothing);

      await type(tester, 'Name', 'Ding');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Eingaben verwerfen?'), findsOneWidget);
      await tap(tester, find.text('Abbrechen'));
      expect(closed, isEmpty);
      expect(find.text('Ding'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(tester, find.text('Verwerfen'));

      expect(closed, [null]);
      expect(sent, isEmpty);
    });

    testWidgets('shows a price with a point in English', (tester) async {
      await show(tester, read: car(), locale: 'en');

      expect(find.text('12500.50'), findsOneWidget);
    });

    testWidgets('reads in English', (tester) async {
      await show(tester, locale: 'en');

      expect(find.text('Other'), findsOneWidget);
      expect(find.text('No place'), findsOneWidget);
      expect(field('Purchase price'), findsOneWidget);
      expect(find.text('Add date'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.pump();

      expect(find.text('The name is missing.'), findsOneWidget);
    });
  });

  group('a thing that exists', () {
    testWidgets('shows what the server holds', (tester) async {
      await show(tester, read: car());

      expect(find.text('Auto'), findsOneWidget);
      expect(find.text('Fahrzeuge'), findsOneWidget);
      expect(find.text('Garage'), findsOneWidget);
      expect(find.text('Skoda'), findsOneWidget);
      expect(find.text('1. März 2024'), findsOneWidget);
      // The currency is not to be changed here; the label names it.
      expect(field('Kaufpreis (USD)'), findsOneWidget);
      // With a comma, as people write it here.
      expect(find.text('12500,50'), findsOneWidget);
      expect(find.text('84500'), findsOneWidget);
      expect(find.text('1. Nov. 2026'), findsOneWidget);
      expect(find.text('TÜV'), findsOneWidget);
      expect(
        find.text('10. Dez. 2026 · 30 Tage vorher · alle 24 Monate'),
        findsOneWidget,
      );
    });

    testWidgets('sends back what the form does not offer, and its dates '
        'only where they changed', (tester) async {
      await show(tester, read: car());
      await type(tester, 'Name', 'Auto neu');

      await save(tester);

      final body = sent.single;
      expect(body['name'], 'Auto neu');
      expect(body['photo_data'], 'data:image/jpeg;base64,AAAA');
      expect(body['currency'], 'USD');
      expect(body['purchase_price'], 12500.5);
      expect(body['odometer'], 84500);
      expect(body.containsKey('tracked_dates'), isFalse);
      expect(body.containsKey('id'), isFalse);
      expect(closed, [InventoryFormResult.saved]);
    });

    testWidgets('without a change closes and sends nothing', (tester) async {
      await show(tester, read: car());

      await save(tester);

      expect(sent, isEmpty);
      expect(closed, [null]);
    });

    testWidgets('a day can be taken away', (tester) async {
      await show(tester, read: car());

      await tap(tester, find.byTooltip('Datum entfernen').first);
      await save(tester);

      expect(sent.single['purchase_date'], isNull);
      expect(sent.single['odometer_on'], '2026-11-01');
    });

    testWidgets('that is deleted meanwhile closes the form', (tester) async {
      await show(tester, read: car());
      await type(tester, 'Name', 'Auto neu');
      answer = InventoryFailure.itemGone;

      await save(tester);

      expect(closed, [InventoryFormResult.gone]);
    });

    testWidgets('keeps a category and a place the device does not know, '
        'under the names the server gave', (tester) async {
      final read = car()
        ..['category'] = 'boats'
        ..['category_name'] = 'Boote'
        ..['location_id'] = 9
        ..['location_path'] = 'Hafen · Steg 3'
        ..['status'] = 'lent';
      await show(tester, read: read);

      expect(find.text('Boote'), findsOneWidget);
      expect(find.text('Hafen · Steg 3'), findsOneWidget);
      // A status of a newer server stands as it is named.
      expect(find.text('lent'), findsOneWidget);
      // The device knows of no reading for it and leaves it alone.
      expect(field('Zählerstand'), findsNothing);

      await type(tester, 'Name', 'Boot');
      await save(tester);

      final body = sent.single;
      expect(body['category'], 'boats');
      expect(body['location_id'], 9);
      expect(body['status'], 'lent');
      expect(
        (body['odometer'], body['odometer_unit'], body['odometer_on']),
        (84500, 'km', '2026-11-01'),
      );
    });
  });

  group('the photo of a thing', () {
    // A picture of one pixel, so that there is something to show.
    final pixel =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJ'
        'AAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';
    const taken = 'data:image/jpeg;base64,/9j/4AAQ';

    testWidgets('a new thing has none: a place for it, and nothing to '
        'remove', (tester) async {
      await show(tester);

      expect(photo, findsOneWidget);
      expect(shownPhoto(), findsNothing);
      expect(find.text('Foto aufnehmen'), findsOneWidget);
      expect(find.text('Bild wählen'), findsOneWidget);
      expect(find.text('Foto entfernen'), findsNothing);
    });

    testWidgets('the one the server holds stands there and can be '
        'removed', (tester) async {
      await show(tester, read: car()..['photo_data'] = pixel);

      expect(shownPhoto(), findsOneWidget);
      expect(
        (tester.widget<Image>(shownPhoto()).image as ResizeImage).imageProvider,
        isA<MemoryImage>().having(
          (image) => image.bytes,
          'bytes',
          base64Decode(pixel.split(',').last),
        ),
      );
      expect(find.text('Foto entfernen'), findsOneWidget);
    });

    testWidgets('one is taken with the camera and goes along when the '
        'thing is saved', (tester) async {
      picked = taken;
      await show(tester);
      await type(tester, 'Name', 'Lampe');

      await tap(tester, find.text('Foto aufnehmen'));

      expect(asked, [PhotoFrom.camera]);
      // What the form held is kept while the camera is open.
      expect(kept?.name, 'Lampe');
      expect(shownPhoto(), findsOneWidget);
      expect(find.text('Foto entfernen'), findsOneWidget);
      await save(tester);
      expect(sent.single['photo_data'], taken);
      expect(closed, [InventoryFormResult.saved]);
    });

    testWidgets('a picture is chosen and takes the place of the one that '
        'was there', (tester) async {
      picked = taken;
      await show(tester, read: car());

      await tap(tester, find.text('Bild wählen'));

      expect(asked, [PhotoFrom.gallery]);
      await save(tester);
      final body = sent.single;
      expect(body['photo_data'], taken);
      // Only the photo changed.
      expect(body['name'], 'Auto');
      expect(body['currency'], 'USD');
      expect(body.containsKey('tracked_dates'), isFalse);
    });

    testWidgets('a new thing without a photo names none', (tester) async {
      await show(tester);
      await type(tester, 'Name', 'Lampe');

      await save(tester);

      expect(sent.single.containsKey('photo_data'), isFalse);
    });

    testWidgets('given up or failed, the photo that was there '
        'stays', (tester) async {
      picked = null;
      await show(tester, read: car()..['photo_data'] = pixel);

      await tap(tester, find.text('Foto aufnehmen'));
      await tap(tester, find.text('Bild wählen'));

      expect(asked, [PhotoFrom.camera, PhotoFrom.gallery]);
      expect(shownPhoto(), findsOneWidget);
      // Nothing changed: saving closes and sends nothing.
      await save(tester);
      expect(sent, isEmpty);
      expect(closed, [null]);
    });

    testWidgets('one is removed, and the thing is sent without '
        'it', (tester) async {
      await show(tester, read: car());

      await tap(tester, find.text('Foto entfernen'));

      expect(shownPhoto(), findsNothing);
      expect(find.text('Foto entfernen'), findsNothing);
      await save(tester);
      final body = sent.single;
      expect(body.containsKey('photo_data'), isTrue);
      expect(body['photo_data'], isNull);
      expect(body['name'], 'Auto');
    });

    testWidgets('one that was taken and removed again is no '
        'change', (tester) async {
      picked = taken;
      await show(tester);

      await tap(tester, find.text('Bild wählen'));
      await tap(tester, find.text('Foto entfernen'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // Nothing to lose: the form goes without asking.
      expect(find.text('Verwerfen'), findsNothing);
    });

    testWidgets('a new photo is asked about before it goes', (tester) async {
      picked = taken;
      await show(tester, read: car());
      await tap(tester, find.text('Foto aufnehmen'));

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Verwerfen'), findsOneWidget);
      expect(closed, isEmpty);
    });

    testWidgets('while one is being taken, no second one is asked '
        'for', (tester) async {
      picked = taken;
      picking = Completer<void>();
      await show(tester, read: car());

      await tester.tap(find.text('Foto aufnehmen'));
      await tester.pump();
      await tester.tap(find.text('Bild wählen'));
      await tester.tap(find.text('Foto entfernen'));
      await tester.pump();

      expect(asked, [PhotoFrom.camera]);
      expect(find.text('Foto entfernen'), findsOneWidget);

      picking!.complete();
      await tester.pumpAndSettle();
      await save(tester);
      expect(sent.single['photo_data'], taken);
    });

    testWidgets('where none can be taken or chosen, the one that is there '
        'can still be removed', (tester) async {
      await show(tester, read: car(), photos: false);

      expect(find.text('Foto aufnehmen'), findsNothing);
      expect(find.text('Bild wählen'), findsNothing);

      await tap(tester, find.text('Foto entfernen'));
      await save(tester);

      expect(sent.single['photo_data'], isNull);
    });

    testWidgets('nothing of it can be touched while the thing is '
        'sent', (tester) async {
      picked = taken;
      sending = Completer<void>();
      await show(tester, read: car());
      await type(tester, 'Name', 'Auto neu');
      await save(tester);

      await tester.tap(find.text('Foto aufnehmen'), warnIfMissed: false);
      await tester.tap(find.text('Foto entfernen'), warnIfMissed: false);
      await tester.pump();

      expect(asked, isEmpty);
      expect(find.text('Foto entfernen'), findsOneWidget);
      sending!.complete();
      await tester.pumpAndSettle();
      expect(sent.single['photo_data'], 'data:image/jpeg;base64,AAAA');
    });

    testWidgets('reads in English', (tester) async {
      await show(tester, read: car(), locale: 'en');

      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.text('Choose a picture'), findsOneWidget);
      expect(find.text('Remove photo'), findsOneWidget);
    });
  });

  group('the dates of a thing', () {
    Future<void> fill(
      WidgetTester tester, {
      String? label,
      bool day = false,
      String? offset,
      String? months,
    }) async {
      if (label != null) await type(tester, 'Bezeichnung', label);
      if (day) {
        await tap(tester, find.text('Datum'));
        await tap(tester, find.text('OK'));
      }
      if (offset != null) {
        await type(tester, 'Erinnern (Tage vorher)', offset);
      }
      if (months != null) {
        await type(tester, 'Wiederholen alle (Monate)', months);
      }
    }

    testWidgets('one is added with its day, its lead and how it comes '
        'again', (tester) async {
      await show(tester, read: car());

      await tap(tester, find.text('Frist hinzufügen'));
      expect(find.text('Neue Frist'), findsOneWidget);
      // Thirty days ahead unless said otherwise.
      expect(find.text('30'), findsOneWidget);
      await fill(
        tester,
        label: 'Inspektion',
        day: true,
        offset: '14',
        months: '12',
      );
      await tap(tester, find.text('Übernehmen'));

      expect(find.text('Inspektion'), findsOneWidget);
      expect(
        find.text('28. Nov. 2026 · 14 Tage vorher · alle 12 Monate'),
        findsOneWidget,
      );

      await save(tester);

      // By day, as the server lists them.
      expect(sent.single['tracked_dates'], [
        {
          'label': 'Inspektion',
          'date': '2026-11-28',
          'reminder_offset_days': 14,
          'interval_months': 12,
          'interval_distance': null,
        },
        {
          'label': 'TÜV',
          'date': '2026-12-10',
          'reminder_offset_days': 30,
          'interval_months': 24,
          'interval_distance': null,
        },
      ]);
    });

    testWidgets('one is changed', (tester) async {
      await show(tester, read: car());

      await tap(tester, find.text('TÜV'));
      expect(find.text('Frist bearbeiten'), findsOneWidget);
      await fill(tester, label: 'Hauptuntersuchung', offset: '0', months: '');
      await tap(tester, find.text('Übernehmen'));

      expect(find.text('10. Dez. 2026 · am Tag selbst'), findsOneWidget);

      await save(tester);

      expect(sent.single['tracked_dates'], [
        {
          'label': 'Hauptuntersuchung',
          'date': '2026-12-10',
          'reminder_offset_days': 0,
          'interval_months': null,
          'interval_distance': null,
        },
      ]);
    });

    testWidgets('a sheet that is closed changes nothing', (tester) async {
      await show(tester, read: car());

      await tap(tester, find.text('TÜV'));
      await fill(tester, label: 'Anders');
      await tap(tester, find.text('Abbrechen'));
      await save(tester);

      expect(find.text('TÜV'), findsOneWidget);
      expect(sent, isEmpty);
      expect(closed, [null]);
    });

    testWidgets('one is taken away', (tester) async {
      await show(tester, read: car(dates: 2));

      await tap(tester, find.byTooltip('Frist entfernen').first);
      await save(tester);

      expect(find.text('TÜV'), findsNothing);
      expect((sent.single['tracked_dates'] as List).single['label'], 'Frist 1');
    });

    testWidgets('there are ten at most', (tester) async {
      await show(tester, read: car(dates: 10));

      expect(
        find.text('Mehr als zehn Fristen nimmt der Server nicht an.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Frist hinzufügen'));
      expect(find.text('Neue Frist'), findsNothing);

      await tap(tester, find.byTooltip('Frist entfernen').first);
      await tap(tester, find.text('Frist hinzufügen'));
      expect(find.text('Neue Frist'), findsOneWidget);
    });

    testWidgets('the sheet names what is missing or does not fit and '
        'stays', (tester) async {
      await show(tester, read: car());
      await tap(tester, find.text('Frist hinzufügen'));

      await tap(tester, find.text('Übernehmen'));

      expect(find.text('Die Bezeichnung fehlt.'), findsOneWidget);
      expect(find.text('Das Datum fehlt.'), findsOneWidget);

      await fill(
        tester,
        label: 'Inspektion',
        day: true,
        offset: '400',
        months: '0',
      );
      await type(tester, 'Wiederholen nach Strecke (km)', '0');
      await tap(tester, find.text('Übernehmen'));

      expect(find.text('Die Bezeichnung fehlt.'), findsNothing);
      expect(find.text('Zwischen 0 und 365 Tagen.'), findsOneWidget);
      expect(find.text('Zwischen 1 und 600 Monaten.'), findsOneWidget);
      expect(find.text('Eine ganze Zahl über 0.'), findsOneWidget);
      expect(find.text('Neue Frist'), findsOneWidget);

      await fill(tester, offset: '365', months: '600');
      await type(tester, 'Wiederholen nach Strecke (km)', '15000');
      await tap(tester, find.text('Übernehmen'));

      expect(find.text('Neue Frist'), findsNothing);
      expect(
        find.text(
          '28. Nov. 2026 · 365 Tage vorher · alle 600 Monate · '
          'alle 15000 km',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a distance is asked for only where the category has a '
        'reading', (tester) async {
      await show(tester);

      await tap(tester, find.text('Frist hinzufügen'));
      expect(field('Wiederholen nach Strecke (km)'), findsNothing);
      await tap(tester, find.text('Abbrechen'));

      await choose(tester, 'Sonstiges', 'Fahrzeuge');
      await tap(tester, find.text('Frist hinzufügen'));
      expect(field('Wiederholen nach Strecke (km)'), findsOneWidget);
    });

    testWidgets('the sheet reads in English', (tester) async {
      await show(tester, locale: 'en');

      await tap(tester, find.text('Add date'));
      await tap(tester, find.text('Apply'));

      expect(find.text('New date'), findsOneWidget);
      expect(find.text('The label is missing.'), findsOneWidget);
      expect(find.text('The date is missing.'), findsOneWidget);
      expect(field('Remind (days before)'), findsOneWidget);
    });
  });
}
