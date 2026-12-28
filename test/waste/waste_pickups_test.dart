import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/waste/waste_pickups.dart';

/// Which collections the app shows, and how far away they are.
void main() {
  Map<String, dynamic> row(
    String day,
    int type,
    String name, {
    String? movedFrom,
  }) => {
    'key': '$type:$day',
    'date_key': day,
    'type_id': type,
    'type_name': name,
    'type_color': '#22C55E',
    'moved': movedFrom != null,
    'origins': [
      {
        'kind': 'schedule',
        'original_date': movedFrom,
        'moved': movedFrom != null,
      },
    ],
  };

  final today = DateTime.utc(2026, 11, 28, 17, 30);

  test('the next collection of every kind, the soonest first', () {
    final coming = comingPickups([
      row('2026-11-29', 1, 'Gelbe Tonne'),
      row('2026-12-01', 1, 'Gelbe Tonne'),
      row('2026-12-01', 2, 'Papier'),
    ], today);

    final next = nextPerType(coming);

    expect(
      [for (final p in next) (p.name, p.daysFrom(today))],
      [('Gelbe Tonne', 1), ('Papier', 3)],
    );
  });

  test('a collection that was moved names the day it was planned for', () {
    final pickup = WastePickupDay.fromRow(
      row('2026-12-16', 1, 'Gelbe Tonne', movedFrom: '2026-12-15'),
    )!;

    expect(pickup.day, DateTime.utc(2026, 12, 16));
    expect(pickup.movedFrom, DateTime.utc(2026, 12, 15));
    expect(
      WastePickupDay.fromRow(row('2026-12-01', 1, 'Gelbe Tonne'))!.movedFrom,
      isNull,
    );
  });

  test('days gone by are left out, today stays', () {
    final coming = comingPickups([
      row('2026-11-27', 1, 'Gelbe Tonne'),
      row('2026-11-28', 2, 'Papier'),
    ], today);

    expect(
      [for (final p in coming) (p.name, p.daysFrom(today))],
      [('Papier', 0)],
    );
  });

  test('a row the app cannot read is left out', () {
    final coming = comingPickups([
      {'key': 'x', 'date_key': 'bald', 'type_id': 1, 'type_name': 'Rest'},
      {'key': 'y', 'date_key': '2026-02-31', 'type_id': 1, 'type_name': 'Rest'},
      {'key': 'z', 'date_key': '2026-12-01', 'type_name': 'Rest'},
      row('2026-12-01', 2, 'Papier'),
    ], today);

    expect([for (final p in coming) p.name], ['Papier']);
  });

  test('the device asks from yesterday to half a year ahead', () {
    final window = wasteWindow(DateTime.utc(2026, 11, 28, 23, 30));
    expect(window.from, '2026-11-27');
    expect(window.to, '2027-05-30');
    expect(wasteRowId(row('2026-12-01', 2, 'Papier')), '2:2026-12-01');
    expect(wasteRowId({'key': ''}), isNull);
  });

  group('where a collection comes from', () {
    Map<String, dynamic> row(List<Object?> origins, {bool moved = false}) => {
      'key': '1:2026-12-23',
      'date_key': '2026-12-23',
      'type_id': 1,
      'type_name': 'Papier',
      'moved': moved,
      'origins': origins,
    };

    test('a rhythm: the day it asks for is the day of the collection, '
        'unless it was moved', () {
      final plain = WastePickupDay.fromRow(
        row([
          {
            'kind': 'schedule',
            'schedule_id': 7,
            'original_date': null,
            'moved': false,
          },
        ]),
      )!;
      final origin = plain.origins.single;
      expect(origin.kind, WasteOriginKind.schedule);
      expect(origin.scheduleId, 7);
      expect(origin.originalDay, DateTime.utc(2026, 12, 23));
      expect(origin.moved, isFalse);

      final moved = WastePickupDay.fromRow(
        row([
          {
            'kind': 'schedule',
            'schedule_id': 7,
            'original_date': '2026-12-21',
            'moved': true,
          },
        ], moved: true),
      )!;
      expect(moved.origins.single.originalDay, DateTime.utc(2026, 12, 21));
      expect(moved.origins.single.moved, isTrue);
      expect(moved.movedFrom, DateTime.utc(2026, 12, 21));
    });

    test('entered for one day, read in from a calendar, and both at '
        'once', () {
      final both = WastePickupDay.fromRow(
        row([
          {'kind': 'schedule', 'schedule_id': 7, 'moved': false},
          {'kind': 'one_off', 'one_off_id': 4},
          {'kind': 'import', 'source_id': 2, 'source_name': 'AWB'},
        ]),
      )!;
      expect(
        [for (final origin in both.origins) origin.kind],
        [
          WasteOriginKind.schedule,
          WasteOriginKind.oneOff,
          WasteOriginKind.import,
        ],
      );
      expect(both.origins[1].pickupId, 4);
    });

    test('what the app cannot read is left out', () {
      final pickup = WastePickupDay.fromRow(
        row([
          {'kind': 'schedule'},
          {'kind': 'one_off', 'one_off_id': 'vier'},
          {'kind': 'etwas Neues'},
          'kein Eintrag',
        ]),
      )!;
      expect(pickup.origins, isEmpty);
      expect(WastePickupDay.fromRow(row(const []))!.origins, isEmpty);
    });

    test('the kinds a collection can be entered for are those with a '
        'reminder setting', () {
      expect(
        wasteTypesOf([
          row(const []),
          {
            'type_id': 2,
            'type_name': 'Gelbe Tonne',
            'enabled': false,
            'offset_days': 1,
            'delivery_time': '08:00',
          },
          {'type_id': 1, 'type_name': 'Papier', 'enabled': true},
        ]),
        [(id: 2, name: 'Gelbe Tonne'), (id: 1, name: 'Papier')],
      );
    });
  });
}
