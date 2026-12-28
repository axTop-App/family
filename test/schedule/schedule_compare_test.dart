import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_compare.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';

/// An entry of `/schedule/entries` as the device reads it.
ShiftDay _row(
  String day,
  int user, {
  String source = 'pattern',
  String? name,
  String? start,
  String? end,
  String? note,
}) => ShiftDay.fromRow({
  'date_key': day,
  'user_id': user,
  'source': source,
  'is_free': name == null,
  'shift_type': name == null
      ? null
      : {'name': name, 'start_time': start, 'end_time': end},
  'note': ?note,
})!;

ShiftDay _early(String day, int user, {String source = 'pattern'}) => _row(
  day,
  user,
  source: source,
  name: 'Frühschicht',
  start: '06:00',
  end: '14:00',
);

ShiftDay _night(
  String day,
  int user, {
  String source = 'pattern',
  String? note,
}) => _row(
  day,
  user,
  source: source,
  name: 'Nachtschicht',
  start: '22:00',
  end: '06:00',
  note: note,
);

ShiftDay _leave(String day, int user) =>
    _row(day, user, source: 'override', name: 'Urlaub');

String _say(CompareEntry block) =>
    '${block.continuation ? '…' : ''}${block.entry.name ?? 'frei'}';

/// The week measured on 19.12.2026 at the throwaway server, as read.
final _measured = [
  _row('2026-12-20', 1),
  _early('2026-12-21', 1),
  _early('2026-12-22', 1),
  _night('2026-12-23', 1),
  _row('2026-12-24', 1),
  _early('2026-12-25', 1),
  _early('2026-12-26', 1),
  _night('2026-12-27', 1),
  _early('2026-12-23', 1, source: 'extra'),
  _night('2026-12-24', 2, source: 'override', note: 'Tausch mit Ada'),
  _early('2026-12-22', 2, source: 'extra'),
  _leave('2026-12-23', 6),
  _leave('2026-12-24', 6),
  _leave('2026-12-25', 6),
];

void main() {
  test('the measured week: a lane for each person, even empty, a night '
      'shift goes on the next morning and takes the day off', () {
    final week = compareLanes(
      _measured,
      ['2026-12-23', '2026-12-24', '2026-12-25'],
      [1, 2, 6],
    );
    List<String> lane(int day, int person) => [
      for (final block in week[day].lanes[person].entries) _say(block),
    ];
    expect(
      [for (final d in week) d.day],
      ['2026-12-23', '2026-12-24', '2026-12-25'],
    );
    expect([for (final l in week[0].lanes) l.userId], [1, 2, 6]);
    // Sorted by start: the extra early shift before the night.
    expect(lane(0, 0), ['Frühschicht', 'Nachtschicht']);
    expect(lane(0, 1), isEmpty);
    expect(lane(0, 2), ['Urlaub']);
    // Ada's day off on the 24th gives way to the rest of her night.
    expect(lane(1, 0), ['…Nachtschicht']);
    expect(lane(1, 1), ['Nachtschicht']);
    expect(lane(2, 0), ['Frühschicht']);
    expect(lane(2, 1), ['…Nachtschicht']);
    expect(week[2].lanes[1].entries.single.entry.note, 'Tausch mit Ada');
  });

  test('the lanes follow the order asked for, not the order read', () {
    final day = compareLanes(_measured, ['2026-12-22'], [2, 1]).single;
    expect([for (final l in day.lanes) l.userId], [2, 1]);
    expect(_say(day.lanes[0].entries.single), 'Frühschicht');
  });

  test('where a block stands: to midnight on the first day, from '
      'midnight on the next, at least half an hour', () {
    final night = _night('2026-12-23', 1);
    expect(compareSlot(CompareEntry(night)), (start: 22 * 60, end: 24 * 60));
    expect(compareSlot(CompareEntry(night, continuation: true)), (
      start: 0,
      end: 6 * 60,
    ));
    expect(compareSlot(CompareEntry(_early('2026-12-21', 1))), (
      start: 6 * 60,
      end: 14 * 60,
    ));
    final short = _row(
      '2026-12-21',
      1,
      name: 'Übergabe',
      start: '23:50',
      end: '23:55',
    );
    expect(compareSlot(CompareEntry(short)), (
      start: 23 * 60 + 50,
      end: 24 * 60,
    ));
    expect(CompareEntry(_leave('2026-12-23', 6)).timed, isFalse);
    expect(CompareEntry(_row('2026-12-20', 1)).timed, isFalse);
  });

  test('the choice: the own person until somebody chooses, in the order '
      'of the household, kept on the device', () {
    const members = [
      ScheduleMember(id: 1, name: 'Ada'),
      ScheduleMember(id: 2, name: 'Ben'),
      ScheduleMember(id: 6, name: 'Clara'),
    ];
    const none = CompareChoice();
    expect(none.lanes(members, 2), [2]);
    // Tapped Clara, then Ada: the lanes stand as the household.
    final chosen = none.toggle(6, [2]).toggle(1, [2, 6]);
    expect(chosen.lanes(members, 2), [1, 2, 6]);
    expect(chosen.toggle(2, [1, 2, 6]).lanes(members, 2), [1, 6]);
    // Somebody who left the schedule drops out.
    final kept = CompareChoice.decode(
      const CompareChoice(people: {1, 9}, byDay: true).encode(),
    );
    expect(kept.byDay, isTrue);
    expect(kept.lanes(members, 2), [1]);
    // Nobody chosen stays nobody, it does not fall back to the own.
    expect(
      CompareChoice.decode(const CompareChoice(people: {}).encode())
          .lanes(members, 2),
      isEmpty,
    );
    expect(CompareChoice.decode('kaputt').lanes(members, 2), [2]);
    expect(CompareChoice.decode(null).byDay, isFalse);
  });
}
