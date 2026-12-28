import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/waste/waste_pickups.dart';
import 'package:yuvomi_mobile/core/waste/waste_schedules.dart';

/// The rhythms as the device reads them, and what the sheet of one sends.
void main() {
  DateTime day(int year, int month, int dayOfMonth) =>
      DateTime.utc(year, month, dayOfMonth);

  Map<String, dynamic> row({
    int id = 1,
    String kind = 'weekly',
    String anchor = '2026-12-16',
    int interval = 1,
    Object? weekdays,
    Object? monthDay,
    String? until,
    Object? active = 1,
  }) => {
    'id': id,
    'type_id': 3,
    'recurrence_kind': kind,
    'anchor_date': anchor,
    'interval': interval,
    'weekdays': weekdays,
    'month_day': monthDay,
    'valid_until': until,
    'active': active,
  };

  group('a row of the server', () {
    test('of a weekly rhythm names its days, distance and end', () {
      final schedule = WasteSchedule.fromRow(
        row(interval: 2, weekdays: 'MO,TH', until: '2027-06-30'),
      )!;

      expect(schedule.kind, WasteRecurrence.weekly);
      expect(schedule.typeId, 3);
      expect(schedule.anchor, day(2026, 12, 16));
      expect(schedule.interval, 2);
      expect(schedule.weekdays, {1, 4});
      expect(schedule.monthDay, isNull);
      expect(schedule.validUntil, day(2027, 6, 30));
      expect(schedule.active, isTrue);
      expect(wasteRowId(row(id: 7)), 'schedule:7');
    });

    test('of a monthly rhythm names the day or which weekday', () {
      final fixed = WasteSchedule.fromRow(
        row(kind: 'monthly_fixed_day', anchor: '2026-12-31', monthDay: -1),
      )!;
      expect(fixed.kind, WasteRecurrence.monthDay);
      expect(fixed.monthDay, -1);

      final nth = WasteSchedule.fromRow(
        row(
          kind: 'monthly_ordinal_weekday',
          anchor: '2026-12-08',
          weekdays: 'TU',
          monthDay: 2,
          active: 0,
        ),
      )!;
      expect(nth.kind, WasteRecurrence.monthWeekday);
      expect(nth.weekdays, {2});
      expect(nth.monthDay, 2);
      expect(nth.active, isFalse);
    });

    test('that the app cannot read is left out, and the rhythms come '
        'oldest first', () {
      final schedules = wasteSchedulesOf([
        row(id: 5, weekdays: 'FR'),
        row(id: 2, weekdays: 'MO'),
        row(id: 8, kind: 'daily'),
        row(id: 9, anchor: 'soon'),
        // A kind of waste and a collection.
        {'id': 3, 'name': 'Glas', 'sort_order': 0},
        {'key': '3:2026-12-18', 'date_key': '2026-12-18', 'type_id': 3},
      ]);

      expect([for (final schedule in schedules) schedule.id], [2, 5]);
    });
  });

  group('a draft', () {
    test('of a new rhythm is every week on the weekday of today', () {
      // A Wednesday.
      final draft = WasteScheduleDraft.starting(day(2026, 12, 9));

      expect(draft.fields, {
        'recurrence_kind': 'weekly',
        'anchor_date': '2026-12-09',
        'interval': 1,
        'weekdays': ['WE'],
        'month_day': null,
        'valid_until': null,
        'active': true,
      });
    });

    test('of a weekly rhythm writes its days Monday first', () {
      final draft = WasteScheduleDraft(
        kind: WasteRecurrence.weekly,
        anchor: day(2026, 12, 16),
        interval: 2,
        weekdays: const {4, 1},
        validUntil: day(2027, 6, 30),
      );

      expect(draft.fields['weekdays'], ['MO', 'TH']);
      expect(draft.fields['valid_until'], '2027-06-30');
      expect(draft.weekdaysMissing, isFalse);
      expect(
        WasteScheduleDraft(
          kind: WasteRecurrence.weekly,
          anchor: day(2026, 12, 16),
        ).weekdaysMissing,
        isTrue,
      );
    });

    test('of a rhythm by day of the month takes the day of the first '
        'collection, or the last day where that is chosen and true', () {
      WasteScheduleDraft on(DateTime anchor, {bool last = false}) =>
          WasteScheduleDraft(
            kind: WasteRecurrence.monthDay,
            anchor: anchor,
            last: last,
          );

      expect(on(day(2027, 1, 15)).fields['month_day'], 15);
      expect(on(day(2027, 1, 15)).fields['weekdays'], isNull);
      expect(on(day(2027, 1, 15)).lastOffered, isFalse);
      // Chosen, but the 15th is no last day.
      expect(on(day(2027, 1, 15), last: true).fields['month_day'], 15);
      expect(on(day(2027, 2, 28)).lastOffered, isTrue);
      expect(on(day(2027, 2, 28)).fields['month_day'], 28);
      expect(on(day(2027, 2, 28), last: true).fields['month_day'], -1);
    });

    test('of a rhythm by weekday of the month takes weekday and place of '
        'the first collection; a fifth one is the last', () {
      WasteScheduleDraft on(DateTime anchor, {bool last = false}) =>
          WasteScheduleDraft(
            kind: WasteRecurrence.monthWeekday,
            anchor: anchor,
            last: last,
          );

      // The second Tuesday of January 2027.
      final second = on(day(2027, 1, 12));
      expect(second.fields['weekdays'], ['TU']);
      expect(second.fields['month_day'], 2);
      expect(second.lastOffered, isFalse);
      // The fourth and last Tuesday of February 2027.
      final fourth = on(day(2027, 2, 23));
      expect(fourth.lastOffered, isTrue);
      expect(fourth.fields['month_day'], 4);
      expect(on(day(2027, 2, 23), last: true).fields['month_day'], -1);
      // The fifth Tuesday of March 2027.
      final fifth = on(day(2027, 3, 30));
      expect(fifth.ordinal, 5);
      expect(fifth.lastOffered, isFalse);
      expect(fifth.fields['month_day'], -1);
    });

    test('opened from a rhythm of the server sends nothing unless '
        'something changes', () {
      for (final held in [
        row(interval: 2, weekdays: 'MO,TH', until: '2027-06-30'),
        row(kind: 'monthly_fixed_day', anchor: '2026-12-31', monthDay: -1),
        row(kind: 'monthly_fixed_day', anchor: '2026-12-31', monthDay: 31),
        row(
          kind: 'monthly_ordinal_weekday',
          anchor: '2026-12-29',
          weekdays: 'TU',
          monthDay: -1,
        ),
        row(
          kind: 'monthly_ordinal_weekday',
          anchor: '2027-02-23',
          weekdays: 'TU',
          monthDay: 4,
          active: 0,
        ),
      ]) {
        final schedule = WasteSchedule.fromRow(held)!;
        final draft = WasteScheduleDraft.of(schedule);

        expect(draft.changesOver(WasteScheduleDraft.of(schedule)), isEmpty);
        expect(draft.fields['month_day'], held['month_day']);
        expect(draft.fields['active'], held['active'] == 1);
      }
    });

    test('names only what changed', () {
      final before = WasteScheduleDraft(
        kind: WasteRecurrence.weekly,
        anchor: day(2026, 12, 16),
        interval: 2,
        weekdays: const {3},
        validUntil: day(2027, 6, 30),
      );

      expect(before.copyWith(interval: 4).changesOver(before), {'interval': 4});
      expect(before.copyWith(validUntil: () => null).changesOver(before), {
        'valid_until': null,
      });
      expect(before.copyWith(active: false).changesOver(before), {
        'active': false,
      });
      expect(
        before
            .withKind(WasteRecurrence.monthWeekday)
            .copyWith(anchor: day(2027, 1, 12))
            .changesOver(before),
        {
          'recurrence_kind': 'monthly_ordinal_weekday',
          'anchor_date': '2027-01-12',
          'weekdays': ['TU'],
          'month_day': 2,
        },
      );
    });

    test('keeps the distance within what the way of repeating allows and '
        'gives a weekly rhythm a day', () {
      final weekly = WasteScheduleDraft(
        kind: WasteRecurrence.weekly,
        anchor: day(2026, 12, 16),
        interval: 40,
        weekdays: const {3},
      );
      final monthly = weekly.withKind(WasteRecurrence.monthDay);

      expect(monthly.interval, 24);
      expect(monthly.fields['month_day'], 16);
      expect(
        WasteScheduleDraft(
          kind: WasteRecurrence.monthDay,
          anchor: day(2026, 12, 16),
        ).withKind(WasteRecurrence.weekly).weekdays,
        {3},
      );
    });

    test('with another first collection is no longer "always on the '
        'last"; an end before it is a fault', () {
      final last = WasteScheduleDraft(
        kind: WasteRecurrence.monthDay,
        anchor: day(2027, 2, 28),
        last: true,
        validUntil: day(2027, 12, 31),
      );

      expect(last.copyWith(anchor: day(2027, 3, 31)).last, isFalse);
      expect(last.copyWith(interval: 2).last, isTrue);
      expect(last.endsBeforeStart, isFalse);
      expect(last.copyWith(anchor: day(2028, 1, 31)).endsBeforeStart, isTrue);
    });
  });
}
