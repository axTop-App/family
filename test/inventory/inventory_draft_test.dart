import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_draft.dart';

/// A thing as its form holds it: read from the server, checked, and turned
/// into what the server gets.
void main() {
  /// The car as `GET /inventory/items/:id` answers it.
  Map<String, dynamic> car() => {
    'id': 2,
    'name': 'Auto',
    'brand': 'Marke',
    'model': null,
    'serial_number': 'WVW-1',
    'category': 'vehicles',
    'location_id': 3,
    'purchase_date': '2024-03-01',
    'purchase_price': 12500.5,
    'currency': 'USD',
    'vendor': 'Autohaus',
    'warranty_months': 24,
    'condition': 'fair',
    'status': 'active',
    'notes': 'Winterreifen im Keller',
    'created_by': 1,
    'created_at': '2026-11-28T12:00:00Z',
    'updated_at': '2026-11-28T12:00:00Z',
    'photo_data': 'data:image/jpeg;base64,AAAA',
    'account_username': 'konto@example.org',
    'odometer': 84500,
    'odometer_unit': 'mi',
    'odometer_on': '2026-11-01',
    'category_name': 'vehicles',
    'category_icon': 'car',
    'category_label_key': 'inventory.categoryVehicles',
    'location_path': 'Garage',
    'attachments': [
      {'id': 4},
    ],
    'linked_entries': <Object?>[],
    'linked_entries_total': 0,
    'tracked_dates': [
      {
        'id': 11,
        'item_id': 2,
        'label': 'TÜV',
        'date': '2026-12-10',
        'reminder_offset_days': 30,
        'interval_months': 24,
        'interval_distance': null,
      },
      {
        'id': 12,
        'item_id': 2,
        'label': 'Ölwechsel',
        'date': '2027-02-01',
        'reminder_offset_days': 0,
        'interval_months': null,
        'interval_distance': 15000,
      },
    ],
    // Of a server newer than the app.
    'insured_value': 9000,
  };

  group('a date', () {
    test('is read with what the server names', () {
      final date = TrackedDateDraft.of((car()['tracked_dates'] as List).last)!;

      expect(date.label, 'Ölwechsel');
      expect(date.day, DateTime.utc(2027, 2, 1));
      expect(date.offset, '0');
      expect(date.months, '');
      expect(date.distance, '15000');
      expect(TrackedDateDraft.of('nonsense'), isNull);
    });

    test('starts with thirty days ahead and once', () {
      const date = TrackedDateDraft();
      expect(date.offset, '30');
      expect(date.months, '');
      expect(date.fault, TrackedDateFault.labelMissing);
    });

    test('says what is missing or does not fit', () {
      final day = DateTime.utc(2027, 3, 1);
      TrackedDateFault? fault({
        String label = 'Inspektion',
        DateTime? on,
        bool noDay = false,
        String offset = '14',
        String months = '',
        String distance = '',
      }) => TrackedDateDraft(
        label: label,
        day: noDay ? null : on ?? day,
        offset: offset,
        months: months,
        distance: distance,
      ).fault;

      expect(fault(), isNull);
      expect(fault(label: '  '), TrackedDateFault.labelMissing);
      expect(fault(label: 'x' * 101), TrackedDateFault.labelTooLong);
      expect(fault(label: 'x' * 100), isNull);
      expect(fault(noDay: true), TrackedDateFault.dayMissing);
      // A day that is past is taken.
      expect(fault(on: DateTime.utc(2020)), isNull);
      expect(fault(offset: '366'), TrackedDateFault.offset);
      expect(fault(offset: '-1'), TrackedDateFault.offset);
      expect(fault(offset: 'bald'), TrackedDateFault.offset);
      expect(fault(offset: '0'), isNull);
      expect(fault(offset: '365'), isNull);
      // Nothing typed is the default.
      expect(fault(offset: ''), isNull);
      expect(fault(months: '0'), TrackedDateFault.months);
      expect(fault(months: '601'), TrackedDateFault.months);
      expect(fault(months: '1.5'), TrackedDateFault.months);
      expect(fault(months: '600'), isNull);
      expect(fault(distance: '0'), TrackedDateFault.distance);
      expect(fault(distance: 'weit'), TrackedDateFault.distance);
      expect(fault(distance: '15000'), isNull);
    });

    test('goes to the server as it takes it', () {
      final date = TrackedDateDraft(
        label: ' Inspektion ',
        day: DateTime.utc(2027, 3, 1),
        offset: '14',
        months: '12',
        distance: '15000',
      );

      expect(date.toBody(), {
        'label': 'Inspektion',
        'date': '2027-03-01',
        'reminder_offset_days': 14,
        'interval_months': 12,
        'interval_distance': 15000,
      });
      expect(
        TrackedDateDraft(
          label: 'Einmal',
          day: DateTime.utc(2027, 5, 1),
          offset: '',
        ).toBody(),
        {
          'label': 'Einmal',
          'date': '2027-05-01',
          'reminder_offset_days': 30,
          'interval_months': null,
          'interval_distance': null,
        },
      );
    });
  });

  group('a thing', () {
    test('is read with what the server names', () {
      final draft = InventoryDraft.of(car());

      expect(draft.name, 'Auto');
      expect(draft.category, 'vehicles');
      expect(draft.locationId, 3);
      expect(draft.status, 'active');
      expect(draft.condition, 'fair');
      expect(draft.brand, 'Marke');
      expect(draft.model, '');
      expect(draft.serial, 'WVW-1');
      expect(draft.account, 'konto@example.org');
      expect(draft.vendor, 'Autohaus');
      expect(draft.purchaseDate, DateTime.utc(2024, 3));
      expect(draft.price, '12500.50');
      expect(draft.warranty, '24');
      expect(draft.odometer, '84500');
      expect(draft.odometerUnit, 'mi');
      expect(draft.odometerOn, DateTime.utc(2026, 11));
      expect(draft.notes, 'Winterreifen im Keller');
      expect(draft.dates.map((d) => d.label), ['TÜV', 'Ölwechsel']);
    });

    test('that is new starts in "other", there and in good shape', () {
      const draft = InventoryDraft();

      expect(draft.category, 'other');
      expect(draft.status, 'active');
      expect(draft.condition, 'good');
      expect(
        draft.fault(prices: true, tracksOdometer: false),
        InventoryDraftFault.nameMissing,
      );
    });

    test('read from a row with holes still stands', () {
      final draft = InventoryDraft.of({'id': 9, 'name': 'Ding'});

      expect(draft.category, 'other');
      expect(draft.status, 'active');
      expect(draft.condition, 'good');
      expect(draft.price, '');
      expect(draft.dates, isEmpty);
      // A whole price shows without digits it does not need, another one
      // with the two digits of money.
      expect(InventoryDraft.of({'purchase_price': 899.0}).price, '899');
      expect(InventoryDraft.of({'purchase_price': 0.5}).price, '0.50');
      expect(InventoryDraft.of({'purchase_price': 1.999}).price, '1.999');
    });

    test('says what is missing or does not fit', () {
      InventoryDraftFault? fault(
        InventoryDraft draft, {
        bool prices = true,
        bool km = true,
      }) => draft.fault(prices: prices, tracksOdometer: km);
      const ok = InventoryDraft(name: 'Auto');

      expect(fault(ok), isNull);
      expect(fault(ok.copyWith(name: ' ')), InventoryDraftFault.nameMissing);
      expect(
        fault(ok.copyWith(name: 'n' * 201)),
        InventoryDraftFault.nameTooLong,
      );
      expect(fault(ok.copyWith(name: 'n' * 200)), isNull);
      for (final long in [
        ok.copyWith(brand: 'b' * 101),
        ok.copyWith(model: 'b' * 101),
        ok.copyWith(serial: 'b' * 101),
        ok.copyWith(account: 'b' * 101),
        ok.copyWith(vendor: 'b' * 101),
      ]) {
        expect(fault(long), InventoryDraftFault.textTooLong);
      }
      expect(fault(ok.copyWith(brand: 'b' * 100)), isNull);
      expect(
        fault(ok.copyWith(notes: 'n' * 5001)),
        InventoryDraftFault.notesTooLong,
      );
      expect(fault(ok.copyWith(price: '-1')), InventoryDraftFault.price);
      expect(fault(ok.copyWith(price: 'viel')), InventoryDraftFault.price);
      expect(fault(ok.copyWith(price: '1.200,50')), InventoryDraftFault.price);
      expect(fault(ok.copyWith(price: '12,50')), isNull);
      expect(fault(ok.copyWith(price: '0')), isNull);
      // What the form does not show is not checked.
      expect(fault(ok.copyWith(price: 'viel'), prices: false), isNull);
      expect(fault(ok.copyWith(warranty: '601')), InventoryDraftFault.warranty);
      expect(fault(ok.copyWith(warranty: '-1')), InventoryDraftFault.warranty);
      expect(fault(ok.copyWith(warranty: '1,5')), InventoryDraftFault.warranty);
      expect(fault(ok.copyWith(warranty: '0')), isNull);
      expect(fault(ok.copyWith(warranty: '600')), isNull);
      expect(fault(ok.copyWith(odometer: '-5')), InventoryDraftFault.odometer);
      expect(fault(ok.copyWith(odometer: '1,5')), InventoryDraftFault.odometer);
      expect(fault(ok.copyWith(odometer: '0')), isNull);
      expect(fault(ok.copyWith(odometer: 'x'), km: false), isNull);
      expect(
        fault(
          ok.copyWith(
            dates: [for (var i = 0; i < 11; i++) const TrackedDateDraft()],
          ),
        ),
        InventoryDraftFault.tooManyDates,
      );
    });

    test('that is new goes to the server with its fields and its dates', () {
      final draft = InventoryDraft(
        name: ' Bohrmaschine ',
        category: 'household',
        locationId: 2,
        status: 'active',
        condition: 'new',
        brand: 'Marke',
        serial: ' S-1 ',
        purchaseDate: DateTime.utc(2026, 12, 1),
        price: '89,90',
        warranty: '24',
        notes: '  ',
        dates: [
          TrackedDateDraft(label: 'Akku prüfen', day: DateTime.utc(2027, 6)),
        ],
      );

      expect(draft.body(prices: true, tracksOdometer: false), {
        'name': 'Bohrmaschine',
        'category': 'household',
        'location_id': 2,
        'status': 'active',
        'condition': 'new',
        'brand': 'Marke',
        'model': null,
        'serial_number': 'S-1',
        'account_username': null,
        'vendor': null,
        'purchase_date': '2026-12-01',
        'purchase_price': 89.9,
        'warranty_months': 24,
        'notes': null,
        'tracked_dates': [
          {
            'label': 'Akku prüfen',
            'date': '2027-06-01',
            'reminder_offset_days': 30,
            'interval_months': null,
            'interval_distance': null,
          },
        ],
      });
    });

    test('of an account that sees no prices names none', () {
      const draft = InventoryDraft(name: 'Ding', price: '5');

      expect(
        draft
            .body(prices: false, tracksOdometer: false)
            .containsKey('purchase_price'),
        isFalse,
      );
    });

    test('has a reading only in a category that tracks one, and unit and '
        'day only with a reading', () {
      final draft = InventoryDraft(
        name: 'Auto',
        category: 'vehicles',
        odometer: '1200',
        odometerUnit: 'mi',
        odometerOn: DateTime.utc(2026, 12, 1),
      );

      final tracked = draft.body(prices: true, tracksOdometer: true);
      expect(
        (tracked['odometer'], tracked['odometer_unit'], tracked['odometer_on']),
        (1200, 'mi', '2026-12-01'),
      );
      // In a category without a reading the form says nothing of one.
      final other = draft.body(prices: true, tracksOdometer: false);
      for (final key in ['odometer', 'odometer_unit', 'odometer_on']) {
        expect(other.containsKey(key), isFalse, reason: key);
      }
      final empty = draft
          .copyWith(odometer: '')
          .body(prices: true, tracksOdometer: true);
      expect(
        (empty['odometer'], empty['odometer_unit'], empty['odometer_on']),
        (null, null, null),
      );
    });

    test('is read with its photo, and a new one has none', () {
      expect(InventoryDraft.of(car()).photo, 'data:image/jpeg;base64,AAAA');
      expect(InventoryDraft.of(car()..['photo_data'] = null).photo, isNull);
      expect(InventoryDraft.of(car()..['photo_data'] = '').photo, isNull);
      expect(InventoryDraft.of(car()..remove('photo_data')).photo, isNull);
      expect(const InventoryDraft().photo, isNull);
    });

    test('that is new names a photo only where it has one', () {
      const draft = InventoryDraft(name: 'Lampe');

      expect(
        draft
            .body(prices: true, tracksOdometer: false)
            .containsKey('photo_data'),
        isFalse,
      );
      expect(
        draft
            .copyWith(photo: () => 'data:image/jpeg;base64,BBBB')
            .body(prices: true, tracksOdometer: false)['photo_data'],
        'data:image/jpeg;base64,BBBB',
      );
    });

    test('that is changed always names its photo: the one it had, a new '
        'one, or none', () {
      final read = car();
      final draft = InventoryDraft.of(read);
      Map<String, dynamic> body(InventoryDraft d) =>
          d.body(read: read, prices: true, tracksOdometer: true);

      expect(body(draft)['photo_data'], 'data:image/jpeg;base64,AAAA');
      expect(
        body(
          draft.copyWith(photo: () => 'data:image/jpeg;base64,BBBB'),
        )['photo_data'],
        'data:image/jpeg;base64,BBBB',
      );
      final without = body(draft.copyWith(photo: () => null));
      // Named and empty: left out, the server would remove it as well, but
      // the app says what it means.
      expect(without.containsKey('photo_data'), isTrue);
      expect(without['photo_data'], isNull);
      // Nothing else moves with the photo.
      expect(without.containsKey('tracked_dates'), isFalse);
      expect(without['name'], 'Auto');
    });

    test('that is changed gives back what the form does not offer: the '
        'currency and what the app does not know, and its photo', () {
      final read = car();
      final body = InventoryDraft.of(read)
          .copyWith(name: 'Auto neu')
          .body(read: read, prices: true, tracksOdometer: true);

      expect(body['name'], 'Auto neu');
      expect(body['photo_data'], 'data:image/jpeg;base64,AAAA');
      expect(body['currency'], 'USD');
      expect(body['insured_value'], 9000);
      expect(body['purchase_price'], 12500.5);
      expect(body['odometer'], 84500);
      expect(body['odometer_unit'], 'mi');
      expect(body['odometer_on'], '2026-11-01');
      // What the server works out or keeps apart stays out.
      for (final key in [
        'id',
        'created_by',
        'created_at',
        'updated_at',
        'category_name',
        'category_icon',
        'category_label_key',
        'location_path',
        'attachments',
        'linked_entries',
        'linked_entries_total',
      ]) {
        expect(body.containsKey(key), isFalse, reason: key);
      }
    });

    test('whose category the device takes to have no reading gives the '
        'reading back as it came: the server decides', () {
      final read = car();
      final body = InventoryDraft.of(read)
          .copyWith(name: 'Auto neu')
          .body(read: read, prices: true, tracksOdometer: false);

      expect(
        (body['odometer'], body['odometer_unit'], body['odometer_on']),
        (84500, 'mi', '2026-11-01'),
      );
    });

    test('sends its dates only where they changed', () {
      final read = car();
      final draft = InventoryDraft.of(read);

      expect(
        draft
            .copyWith(notes: 'neu')
            .body(read: read, prices: true, tracksOdometer: true)
            .containsKey('tracked_dates'),
        isFalse,
      );

      final fewer = draft
          .copyWith(dates: [draft.dates.first])
          .body(read: read, prices: true, tracksOdometer: true);
      expect(fewer['tracked_dates'], [
        {
          'label': 'TÜV',
          'date': '2026-12-10',
          'reminder_offset_days': 30,
          'interval_months': 24,
          'interval_distance': null,
        },
      ]);

      final moved = draft
          .copyWith(
            dates: [
              TrackedDateDraft(
                label: 'TÜV',
                day: DateTime.utc(2026, 12, 11),
                months: '24',
              ),
              draft.dates.last,
            ],
          )
          .body(read: read, prices: true, tracksOdometer: true);
      expect((moved['tracked_dates'] as List).length, 2);
    });

    test('of an account that sees no prices sends none back, and none is '
        'read', () {
      final read = car()
        ..remove('purchase_price')
        ..remove('currency');
      final body = InventoryDraft.of(read)
          .body(read: read, prices: false, tracksOdometer: true);

      expect(body.containsKey('purchase_price'), isFalse);
      expect(body.containsKey('currency'), isFalse);
    });

    test('knows whether something changed', () {
      final read = car();
      final draft = InventoryDraft.of(read);
      String print(InventoryDraft d) =>
          d.print(prices: true, tracksOdometer: true);

      expect(print(InventoryDraft.of(car())), print(draft));
      expect(print(draft.copyWith(name: 'Auto ')), print(draft));
      expect(print(draft.copyWith(name: 'Auto 2')), isNot(print(draft)));
      expect(
        print(draft.copyWith(locationId: () => null)),
        isNot(print(draft)),
      );
      expect(
        print(draft.copyWith(purchaseDate: () => null)),
        isNot(print(draft)),
      );
      expect(print(draft.copyWith(dates: const [])), isNot(print(draft)));
      // Typed and not sendable is a change as well.
      expect(print(draft.copyWith(warranty: 'x')), isNot(print(draft)));
      // The same price written another way is none.
      expect(print(draft.copyWith(price: '12500,5')), print(draft));
      // Another photo is a change, none as well; the same one is none.
      expect(
        print(draft.copyWith(photo: () => 'data:image/jpeg;base64,BBBB')),
        isNot(print(draft)),
      );
      expect(print(draft.copyWith(photo: () => null)), isNot(print(draft)));
      expect(
        print(draft.copyWith(photo: () => 'data:image/jpeg;base64,AAAA')),
        print(draft),
      );
    });

    test('is told from another by what names its photo, not by the photo '
        'itself', () {
      final large = 'data:image/jpeg;base64,${'A' * 40000}';
      final draft = InventoryDraft(name: 'Lampe', photo: large);

      final print = draft.print(prices: true, tracksOdometer: false);

      expect(print.length, lessThan(1000));
      expect(print, contains(photoKeyOf(large)));
    });
  });
}
