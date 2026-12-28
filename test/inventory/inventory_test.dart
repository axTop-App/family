import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';

/// Reading the rows of the inventory, their order, the search, the end of a
/// warranty, what is pressing and what the account may do.
void main() {
  final today = DateTime.utc(2026, 11, 28);

  Map<String, dynamic> category(String key, {String? name, bool km = false}) =>
      {
        'id': key.length,
        'key': key,
        'name': name,
        'label_key': name == null ? 'inventory.category' : null,
        'tracks_odometer': km ? 1 : 0,
      };

  Map<String, dynamic> thing(
    int id,
    String name, {
    String category = 'other',
    String? bought,
    int? months,
    List<(String, String, int?)> dates = const [],
    Map<String, dynamic> more = const {},
  }) => {
    'id': id,
    'name': name,
    'category': category,
    'purchase_date': bought,
    'warranty_months': months,
    'status': 'active',
    'created_by': 1,
    'tracked_dates': [
      for (final (index, (label, day, every)) in dates.indexed)
        {
          'id': id * 10 + index,
          'label': label,
          'date': day,
          'interval_months': every,
        },
    ],
    ...more,
  };

  InventoryItem item(Map<String, dynamic> row) => InventoryItem.fromRow(row)!;

  group('rows', () {
    test('a category and a thing are told apart, also where their numbers '
        'are the same', () {
      expect(inventoryRowId(category('vehicles')), 'category:vehicles');
      expect(inventoryRowId(thing(8, 'Auto')), '8');
      expect(InventoryItem.fromRow(category('vehicles')), isNull);
      expect(InventoryCategory.fromRow(thing(8, 'Auto')), isNull);
    });

    test('a place is told apart from a thing of the same number, and is '
        'neither a thing nor a category', () {
      final place = {
        'id': 8,
        'name': 'Keller',
        'parent_id': null,
        'icon': 'box',
        'sort_order': 0,
      };

      expect(inventoryRowId(place), 'location:8');
      expect(inventoryRowId(thing(8, 'Auto')), '8');
      expect(InventoryItem.fromRow(place), isNull);
      expect(InventoryCategory.fromRow(place), isNull);
      expect(InventoryLocation.fromRow(thing(8, 'Auto')), isNull);
      expect(InventoryLocation.fromRow(category('vehicles')), isNull);
      final read = InventoryLocation.fromRow(place)!;
      expect(
        (read.id, read.name, read.parentId, read.sortOrder),
        (8, 'Keller', null, 0),
      );
    });

    test('the places of the server are kept each for itself', () {
      final rows = inventoryLocationRows([
        {
          'id': 1,
          'name': 'Keller',
          'parent_id': null,
          'sort_order': 0,
          'subcategories': [
            {'id': 2, 'name': 'Regal 2', 'parent_id': 1, 'sort_order': 0},
          ],
        },
        {
          'id': 3,
          'name': 'Garage',
          'parent_id': null,
          'sort_order': 1,
          'subcategories': <Object?>[],
        },
      ]);

      expect(rows.map(inventoryRowId), [
        'location:1',
        'location:2',
        'location:3',
      ]);
      expect(rows.any((row) => row.containsKey('subcategories')), isFalse);
    });

    test('the places stand as a tree of two levels, each level in the '
        'order of the household', () {
      Map<String, dynamic> place(
        int id,
        String name,
        int order, [
        int? inside,
      ]) => {'id': id, 'name': name, 'parent_id': inside, 'sort_order': order};

      final tree = inventoryPlaceTreeOf([
        thing(1, 'Auto'),
        place(5, 'Kiste B', 1, 4),
        place(1, 'Keller', 1),
        place(4, 'Speicher', 0),
        place(6, 'Kiste A', 0, 4),
        // The place it lies in is not on the device: it stands for itself.
        place(9, 'Verwaist', 5, 77),
        category('vehicles'),
      ]);

      expect(
        [
          for (final (:place, :inside) in tree)
            '${place.name}: ${[for (final child in inside) child.name].join(', ')}',
        ],
        ['Speicher: Kiste A, Kiste B', 'Keller: ', 'Verwaist: '],
      );
      expect(tree.last.place.parentId, 77);
    });

    test('the places are offered in the order of the household, each '
        'followed by the ones inside it, named with it', () {
      Map<String, dynamic> place(
        int id,
        String name,
        int order, [
        int? inside,
      ]) => {'id': id, 'name': name, 'parent_id': inside, 'sort_order': order};

      final places = inventoryPlacesOf([
        thing(1, 'Auto'),
        place(5, 'Kiste B', 1, 4),
        place(1, 'Keller', 1),
        place(4, 'Speicher', 0),
        place(6, 'Kiste A', 0, 4),
        place(2, 'Regal 2', 0, 1),
        // Same place in the order: by name.
        place(3, 'garage', 1),
        // The place it lies in is not on the device.
        place(9, 'Verwaist', 5, 77),
        category('vehicles'),
      ]);

      expect(places.map((p) => (p.id, p.path)), [
        (4, 'Speicher'),
        (6, 'Speicher · Kiste A'),
        (5, 'Speicher · Kiste B'),
        (3, 'garage'),
        (1, 'Keller'),
        (2, 'Keller · Regal 2'),
        (9, 'Verwaist'),
      ]);
    });

    test('the device keeps a thing without its photo, with its receipts '
        'and bookings', () {
      final kept = inventoryItemRow({
        ...thing(1, 'Laptop'),
        'photo_data': 'data:image/png;base64,AAAA',
        'attachments': <Object>[],
        'linked_entries': <Object>[],
        'linked_entries_total': 0,
        'category_icon': 'cpu',
      });

      expect(kept.keys, isNot(contains('photo_data')));
      expect(kept.keys, containsAll(['attachments', 'linked_entries']));
      expect(kept['name'], 'Laptop');
    });

    test('a thing names its receipts by the name of the document, else of '
        'its file, and its bookings as the budget holds them', () {
      final car = item(
        thing(
          2,
          'Auto',
          more: {
            'attachments': [
              {'id': 1, 'document_id': 7, 'name': 'KFZ Schein'},
              {'id': 2, 'document_id': 8, 'name': '', 'original_name': 'x.pdf'},
              {'id': 3, 'name': 'ohne Nummer'},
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
              {'id': 3, 'entry_id': 13, 'title': 'Kauf', 'amount': -9000.5},
              {'id': 4, 'entry_id': 14, 'title': 'ohne Betrag'},
            ],
          },
        ),
      );

      expect(
        [for (final r in car.receipts!) (r.documentId, r.name)],
        [(7, 'KFZ Schein'), (8, 'x.pdf')],
      );
      expect(
        [
          for (final b in car.bookings)
            '${b.entryId} ${b.title} ${b.amount} '
                '${b.role} ${b.day}',
        ],
        [
          '12 Dachbox -30 accessory 2026-12-05 00:00:00.000Z',
          '13 Kauf -9000.5 purchase null',
        ],
      );
    });

    test('an account that may not read documents has no receipts to show, '
        'which is not the same as none', () {
      expect(item({...thing(1, 'A'), 'attachments': null}).receipts, isNull);
      expect(item(thing(1, 'A')).receipts, isNull);
      expect(item({...thing(1, 'A'), 'attachments': <Object>[]}).receipts, []);
      expect(item(thing(1, 'A')).bookings, isEmpty);
    });

    test('a thing is read with what it carries; a price that is missing is '
        'none', () {
      final car = item(
        thing(
          2,
          'Auto',
          category: 'vehicles',
          dates: [('TÜV', '2026-12-10', 24), ('Ölwechsel', '2026-11-20', null)],
          more: {
            'brand': ' Skoda ',
            'serial_number': '',
            'location_path': 'Garage',
            'odometer': 84500,
            'odometer_unit': 'km',
            'odometer_on': '2026-11-01',
          },
        ),
      );

      expect(car.brand, 'Skoda');
      expect(car.serialNumber, isNull);
      expect(car.purchasePrice, isNull);
      expect(car.odometer, 84500);
      expect(car.odometerOn, DateTime.utc(2026, 11, 1));
      // By day.
      expect([for (final d in car.dates) d.label], ['Ölwechsel', 'TÜV']);
      expect(car.dates.last.intervalMonths, 24);
      expect(car.dates.first.intervalMonths, isNull);
    });

    test('a built-in category is known by its label key, and whether its '
        'things have a reading', () {
      final cars = InventoryCategory.fromRow(category('vehicles', km: true))!;
      final tools = InventoryCategory.fromRow(
        category('tools', name: 'Werkzeug'),
      )!;

      expect(cars.builtIn, isTrue);
      expect(cars.tracksOdometer, isTrue);
      expect(tools.builtIn, isFalse);
      expect(tools.name, 'Werkzeug');
    });
  });

  group('order and search', () {
    final rows = [
      category('electronics'),
      category('vehicles'),
      category('household'),
      thing(1, 'waschmaschine', category: 'household'),
      thing(2, 'Auto', category: 'vehicles'),
      thing(3, 'Laptop', category: 'electronics', more: {'brand': 'Lenovo'}),
      thing(4, 'Fernseher', category: 'electronics'),
      thing(5, 'Zelt', category: 'camping'),
      thing(
        6,
        'Trockner',
        category: 'household',
        more: {'serial_number': 'M-4711-22', 'model': 'TWD'},
      ),
    ];
    final items = inventoryItemsOf(rows);
    final categories = inventoryCategoriesOf(rows);

    test('the things come by name, whatever the case', () {
      expect(
        [for (final i in items) i.name],
        ['Auto', 'Fernseher', 'Laptop', 'Trockner', 'waschmaschine', 'Zelt'],
      );
    });

    test('the groups follow the order of the household, each with its '
        'things by name; an unknown category comes last', () {
      final groups = inventoryGroups(items, categories);

      expect(
        [for (final g in groups) g.category?.key],
        ['electronics', 'vehicles', 'household', null],
      );
      expect(
        [for (final i in groups.first.items) i.name],
        ['Fernseher', 'Laptop'],
      );
      expect(groups.last.items.single.name, 'Zelt');
    });

    test('a category without things is left out', () {
      final groups = inventoryGroups([items.first], categories);

      expect(groups.single.category?.key, 'vehicles');
    });

    test('the search looks at name, brand, model and serial number', () {
      String names(String query) =>
          searchInventory(items, query).map((i) => i.name).join(',');

      expect(names('4711'), 'Trockner');
      expect(names('lenovo'), 'Laptop');
      expect(names('twd'), 'Trockner');
      expect(names(' AUTO '), 'Auto');
      expect(names('nichts'), '');
      expect(searchInventory(items, ' '), items);
    });
  });

  group('warranty', () {
    test('ends on the day of the purchase so many months on', () {
      expect(
        warrantyEnd(item(thing(1, 'L', bought: '2024-12-15', months: 24))),
        DateTime.utc(2026, 12, 15),
      );
    });

    test('ends on the last day of the month that has no such day', () {
      expect(
        warrantyEnd(item(thing(1, 'L', bought: '2026-08-31', months: 6))),
        DateTime.utc(2027, 2, 28),
      );
      expect(
        warrantyEnd(item(thing(1, 'L', bought: '2023-08-31', months: 6))),
        DateTime.utc(2024, 2, 29),
      );
    });

    test('there is none without the day of the purchase or the months', () {
      expect(warrantyEnd(item(thing(1, 'L', bought: '2024-12-15'))), isNull);
      expect(warrantyEnd(item(thing(1, 'L', months: 24))), isNull);
    });
  });

  group('what is pressing', () {
    test('a day is overdue before today, soon for thirty days, then '
        'later', () {
      expect(dueState(DateTime.utc(2026, 11, 27), today), DueState.overdue);
      expect(dueState(today, today), DueState.soon);
      expect(dueState(DateTime.utc(2026, 12, 28), today), DueState.soon);
      expect(dueState(DateTime.utc(2026, 12, 29), today), DueState.later);
    });

    test('a date due in twelve days', () {
      final deadline = deadlineOf(
        item(thing(1, 'Auto', dates: [('TÜV', '2026-12-10', 24)])),
        today,
      )!;

      expect(deadline.label, 'TÜV');
      expect(deadline.days, 12);
      expect(deadline.state, DueState.soon);
    });

    test('an overdue date comes before one that is due sooner than the '
        'warranty', () {
      final deadline = deadlineOf(
        item(
          thing(
            1,
            'Auto',
            bought: '2024-12-01',
            months: 24,
            dates: [
              ('TÜV', '2026-11-30', 24),
              ('Ölwechsel', '2026-11-20', null),
            ],
          ),
        ),
        today,
      )!;

      expect(deadline.label, 'Ölwechsel');
      expect(deadline.state, DueState.overdue);
    });

    test('of what is due soon the earliest counts, warranty or date', () {
      final deadline = deadlineOf(
        item(
          thing(
            1,
            'Auto',
            bought: '2024-12-01',
            months: 24,
            dates: [('TÜV', '2026-12-10', 24)],
          ),
        ),
        today,
      )!;

      expect(deadline.isWarranty, isTrue);
      expect(deadline.day, DateTime.utc(2026, 12, 1));
    });

    test('a warranty that runs out within thirty days', () {
      final deadline = deadlineOf(
        item(thing(1, 'Laptop', bought: '2024-12-15', months: 24)),
        today,
      )!;

      expect(deadline.isWarranty, isTrue);
      expect(deadline.day, DateTime.utc(2026, 12, 15));
      expect(deadline.state, DueState.soon);
    });

    test('a warranty that ended shows for thirty days and comes after a '
        'date that is due soon', () {
      final ended = thing(1, 'Laptop', bought: '2024-11-01', months: 24);

      expect(deadlineOf(item(ended), today)!.state, DueState.overdue);
      expect(
        deadlineOf(
          item({
            ...ended,
            ...thing(1, 'Laptop', dates: [('Akku', '2026-12-20', null)])
              ..remove('purchase_date')
              ..remove('warranty_months'),
          }),
          today,
        )!.label,
        'Akku',
      );
      expect(
        deadlineOf(
          item(thing(1, 'Laptop', bought: '2024-10-01', months: 24)),
          today,
        ),
        isNull,
      );
    });

    test('nothing where the warranty runs on and no date is near', () {
      expect(
        deadlineOf(
          item(
            thing(
              1,
              'Waschmaschine',
              bought: '2025-01-10',
              months: 24,
              dates: [('Wartung', '2027-06-01', 12)],
            ),
          ),
          today,
        ),
        isNull,
      );
    });
  });

  group('rights', () {
    final own = item(thing(1, 'Auto'));
    final theirs = item({...thing(2, 'Kopfhörer'), 'created_by': 4});
    bool may(InventoryItem item, String access, bool others) =>
        canChangeItem(item, userId: 1, access: access, editOthers: others);

    test('who may write marks dates of its own things as done', () {
      expect(may(own, 'write', false), isTrue);
    });

    test('of things of others only with the right to change them', () {
      expect(may(theirs, 'write', false), isFalse);
      expect(may(theirs, 'write', true), isTrue);
    });

    test('who may only read, or not at all, marks nothing', () {
      expect(may(own, 'read', true), isFalse);
      expect(may(own, 'none', true), isFalse);
    });
  });

  group('the history of a thing', () {
    Map<String, dynamic> log(int id, String day, {int? km}) => {
      'type': 'service_log',
      'id': id,
      'date': day,
      'label': 'Eintrag $id',
      'odometer': km,
      'vendor': null,
      'note': null,
    };
    Map<String, dynamic> booking(int id, String day, num amount) => {
      'type': 'budget_entry',
      'id': id,
      'date': day,
      'label': 'Buchung $id',
      'role': 'maintenance',
      'amount': amount,
    };
    Map<String, dynamic> document(int id, String day) => {
      'type': 'document',
      'id': id,
      'date': day,
      'label': 'Beleg $id',
    };
    String order(List<Map<String, dynamic>> timeline) => [
      for (final row in timeline) '${(row['type'] as String)[0]}${row['id']}',
    ].join(' ');

    test('lies under a name of its own among the rows and is neither a '
        'thing, a place nor a category', () {
      final row = inventoryHistoryRow(8, {
        'timeline': [log(3, '2026-12-05'), 'kein Eintrag'],
        'total': -30,
      })!;

      expect(inventoryRowId(row), 'history:8');
      expect(inventoryHistoryItem('history:8'), 8);
      expect(inventoryHistoryItem('8'), isNull);
      expect(inventoryHistoryItem('location:8'), isNull);
      expect(row['timeline'], hasLength(1));
      expect(InventoryItem.fromRow(row), isNull);
      expect(InventoryCategory.fromRow(row), isNull);
      expect(InventoryLocation.fromRow(row), isNull);
      expect(inventoryItemsOf([row, thing(8, 'Auto')]), hasLength(1));
    });

    test('an answer the app cannot read is no history', () {
      expect(inventoryHistoryRow(8, null), isNull);
      expect(inventoryHistoryRow(8, {'total': 0}), isNull);
      expect(inventoryHistoryRow(8, {'timeline': <Object>[]})!['total'], 0);
    });

    test('is read as the server sent it: the service log, bookings and '
        'documents, and what they cost', () {
      final rows = [
        thing(8, 'Auto'),
        inventoryHistoryRow(8, {
          'timeline': [
            {
              ...log(3, '2026-12-06', km: 1500),
              'label': 'Reifen',
              'vendor': 'Werkstatt',
              'note': 'vorn',
            },
            booking(2, '2026-12-05', -30),
            document(7, '2026-12-01'),
            {'type': 'unbekannt', 'id': 1, 'date': '2026-12-01'},
            {'type': 'budget_entry', 'id': 4, 'label': 'ohne Betrag'},
          ],
          'total': -30,
        })!,
        inventoryHistoryRow(9, {'timeline': <Object>[], 'total': 0})!,
      ];

      final history = inventoryHistoryOf(rows, 8)!;
      expect(history.total, -30);
      expect(history.entries, hasLength(3));
      final first = history.entries[0] as HistoryLog;
      expect(
        '${first.id} ${first.label} ${first.day} ${first.odometer} '
            '${first.vendor} ${first.note}',
        '3 Reifen 2026-12-06 00:00:00.000Z 1500 Werkstatt vorn',
      );
      final second = history.entries[1] as HistoryBooking;
      expect(
        '${second.id} ${second.amount} ${second.role}',
        '2 -30 maintenance',
      );
      expect(history.entries[2], isA<HistoryDocument>());
      expect(inventoryHistoryOf(rows, 9)!.entries, isEmpty);
      expect(inventoryHistoryOf(rows, 10), isNull);
    });

    test('a new entry stands where its day puts it: on one day the service '
        'log first, the highest number on top, then bookings, then '
        'documents', () {
      final timeline = [
        log(5, '2026-12-07'),
        log(2, '2026-12-05'),
        booking(1, '2026-12-05', -30),
        document(7, '2026-12-05'),
        document(6, '2026-12-05'),
        log(1, '2026-11-01'),
      ];
      Map<String, dynamic> answer(int id, String day) => {
        'id': id,
        'item_id': 8,
        'label': 'Neu',
        'performed_on': day,
        'odometer': 900,
        'vendor': 'W',
        'note': 'n',
      };

      expect(
        order(historyWithLog(timeline, answer(9, '2026-12-05'))),
        's5 s9 s2 b1 d7 d6 s1',
      );
      expect(
        order(historyWithLog(timeline, answer(9, '2030-01-01'))),
        's9 s5 s2 b1 d7 d6 s1',
      );
      expect(
        order(historyWithLog(timeline, answer(9, '2026-10-01'))),
        's5 s2 b1 d7 d6 s1 s9',
      );
      final added = historyWithLog(timeline, answer(9, '2026-12-05'))[1];
      expect(added, {
        'type': 'service_log',
        'id': 9,
        'date': '2026-12-05',
        'label': 'Neu',
        'odometer': 900,
        'vendor': 'W',
        'note': 'n',
      });
    });

    test('a changed entry takes the place of the old one and moves with '
        'its day; a deleted one goes, a booking of its number stays', () {
      final timeline = [
        log(5, '2026-12-07'),
        booking(5, '2026-12-06', -10),
        log(2, '2026-12-05'),
      ];

      expect(
        order(
          historyWithLog(timeline, {
            'id': 5,
            'label': 'Später',
            'performed_on': '2026-12-01',
          }),
        ),
        'b5 s2 s5',
      );
      expect(order(historyWithoutLog(timeline, 5)), 'b5 s2');
      expect(order(historyWithoutLog(timeline, 99)), 's5 b5 s2');
    });
  });

  group('what was done', () {
    test('is sent with what was filled in', () {
      final draft = CompletionDraft(
        performedOn: DateTime.utc(2026, 11, 27),
        odometer: ' 85000 ',
        vendor: ' Werkstatt ',
        note: '',
      );

      expect(draft.fault, isNull);
      expect(draft.toBody(), {
        'performed_on': '2026-11-27',
        'odometer': 85000,
        'vendor': 'Werkstatt',
      });
    });

    test('a reading that is no whole number, a vendor or a note too long '
        'are faults', () {
      CompletionDraft draft({
        String km = '',
        String vendor = '',
        String n = '',
      }) => CompletionDraft(
        performedOn: today,
        odometer: km,
        vendor: vendor,
        note: n,
      );

      expect(draft(km: '12,5').fault, CompletionFault.odometer);
      expect(draft(km: '-3').fault, CompletionFault.odometer);
      expect(draft(vendor: 'x' * 101).fault, CompletionFault.vendorTooLong);
      expect(draft(n: 'x' * 5001).fault, CompletionFault.noteTooLong);
      expect(draft(vendor: 'x' * 100, n: 'x' * 5000).fault, isNull);
    });

    test('an entry of the service log names what was done: missing or too '
        'long it is not sent; a date that was done names nothing', () {
      CompletionDraft entry(String label) =>
          CompletionDraft(performedOn: today, label: label);

      expect(entry('  ').fault, CompletionFault.labelMissing);
      expect(entry('x' * 101).fault, CompletionFault.labelTooLong);
      expect(entry(' ${'x' * 100} ').fault, isNull);
      expect(entry(' Inspektion ').toBody(), {
        'label': 'Inspektion',
        'performed_on': '2026-11-28',
      });
      expect(
        CompletionDraft(performedOn: today).toBody().keys,
        isNot(contains('label')),
      );
    });

    test('an entry that is opened is what the server holds of it', () {
      final draft = CompletionDraft.ofLog(
        HistoryLog(
          id: 3,
          label: 'Reifen',
          day: DateTime.utc(2026, 12, 6),
          odometer: 1500,
          vendor: 'Werkstatt',
        ),
        today: today,
      );

      expect(draft.toBody(), {
        'label': 'Reifen',
        'performed_on': '2026-12-06',
        'odometer': 1500,
        'vendor': 'Werkstatt',
      });
      expect(
        CompletionDraft.ofLog(
          const HistoryLog(id: 4, label: 'Ohne Tag'),
          today: today,
        ).performedOn,
        today,
      );
    });
  });
}
