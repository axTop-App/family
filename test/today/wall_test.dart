import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/time/household_time.dart';
import 'package:yuvomi_mobile/core/today/day_notes.dart';
import 'package:yuvomi_mobile/core/today/wall_mode.dart';
import 'package:yuvomi_mobile/features/today/wall.dart';

import '../support/events.dart';
import '../support/zones.dart';

var _nextTaskId = 1;

TaskRow _task(
  String title, {
  String? due,
  String status = 'open',
  List<int> assignees = const [],
  String visibility = 'all',
  int? parent,
}) => TaskRow(
  id: _nextTaskId++,
  parentId: parent,
  title: title,
  category: 'misc',
  priority: 'none',
  status: status,
  dueDate: due,
  assigneeIds: jsonEncode(assignees),
  isRecurring: false,
  recurrenceFromCompletion: false,
  rotationPool: '[]',
  points: 0,
  visibility: visibility,
  locked: false,
  countdown: false,
  isRoutine: false,
  tags: '[]',
  externalSource: 'local',
  pendingDelete: false,
);

MemberRow _member(int id, String name) =>
    MemberRow(id: id, displayName: name, avatarColor: '#0A84FF');

final _household = [
  _member(1, 'Ada Lovelace'),
  _member(2, 'Ben'),
  _member(6, 'Clara'),
];

({int id, String name, String color}) _as(int id) =>
    (id: id, name: 'P$id', color: '#000000');

/// The wall of "Today": the night hours of the web app, and what the wall
/// shows, as `renderWallSurface` puts it together.
void main() {
  group('night hours', () {
    DateTime at(int hour, [int minute = 0]) =>
        DateTime(2026, 12, 20, hour, minute);

    test('over midnight: from the start or until the end', () {
      const hours = (from: 22, until: 6);
      expect(isNightHour(at(22), hours), isTrue);
      expect(isNightHour(at(23, 59), hours), isTrue);
      expect(isNightHour(at(5, 59), hours), isTrue);
      expect(isNightHour(at(6), hours), isFalse);
      expect(isNightHour(at(21, 59), hours), isFalse);
    });

    test('within a day: from the start and until the end; no length, '
        'never', () {
      expect(isNightHour(at(3), (from: 1, until: 5)), isTrue);
      expect(isNightHour(at(0), (from: 1, until: 5)), isFalse);
      expect(isNightHour(at(5), (from: 1, until: 5)), isFalse);
      expect(isNightHour(at(7), (from: 7, until: 7)), isFalse);
    });

    test('kept as from-until; anything else is none', () {
      expect(parseNightHours('22-6'), (from: 22, until: 6));
      expect(nightHoursText((from: 21, until: 7)), '21-7');
      for (final bad in [null, '', '22', '24-6', 'a-b', '22-6-1', '-1-6']) {
        expect(parseNightHours(bad), isNull, reason: '$bad');
      }
    });
  });

  group('what the wall shows', () {
    const berlin = 'Europe/Berlin';
    const today = '2026-12-20';
    final inBerlin = deviceIn(berlin);
    // 15:30 in Berlin.
    final now = wallTimeInstant(
      2026,
      12,
      20,
      hour: 15,
      minute: 30,
      zone: berlin,
    );

    WallModel wall({
      List<CalendarEventRow> events = const [],
      List<TaskRow> tasks = const [],
      List<int> open = const [],
      List<MemberRow>? members,
      DayNotes notes = const DayNotes(),
      List<String> expiring = const [],
      int expiringMore = 0,
      List<({String? name, DateTime? since})> helpers = const [],
    }) => composeWall(
      expiring: expiring,
      expiringMore: expiringMore,
      helpers: helpers,
      today: today,
      now: now,
      events: placeEvents(events, zone: berlin, clock: inBerlin),
      tasks: tasks,
      openPerList: open,
      notes: notes,
      members: members ?? _household,
      canReadCalendar: true,
      canReadTasks: true,
      canReadShopping: true,
    );

    String titleOf(WallRow row) => switch (row) {
      WallEvent(:final placed) => placed.event.title,
      WallTask(:final task) => task.title,
      WallPickup(:final pickup) => pickup.name,
      WallPantry(:final names) => names.join(', '),
      WallHelp(:final name) => name ?? 'help',
    };

    test('what runs out today is one row and still to do; the household '
        'help in the house is a row and nothing to do', () {
      final model = wall(
        expiring: ['Milch', 'Quark'],
        expiringMore: 2,
        helpers: [(name: 'Erna', since: DateTime(2026, 12, 20, 8, 30))],
      );
      expect(model.rows.map(titleOf), ['Milch, Quark', 'Erna']);
      expect((model.rows.first as WallPantry).more, 2);
      expect(model.coda, isFalse);

      final alone = wall(helpers: [(name: null, since: null)]);
      expect(alone.rows.single, isA<WallHelp>());
    });

    test('what the overview names for a wall is kept with its day', () {
      final wallNotes = WallNotes.fromOverview({
        'pantryExpiring': {
          'todayItems': [
            {'name': 'Milch'},
            {'name': 'Quark'},
          ],
          'todayCount': 4,
        },
        'housekeeping': {
          'present': true,
          'presentSince': '2026-12-20T07:30:00Z',
          'workerName': 'Erna',
        },
      }, today);
      final kept = DayNotes.decode(DayNotes(wall: wallNotes).encode()).wall!;
      expect(kept.day, today);
      expect(kept.expiring, ['Milch', 'Quark']);
      expect(kept.expiringCount, 4);
      expect(kept.helpPresent, isTrue);
      expect(kept.helpSince, '2026-12-20T07:30:00Z');
      expect(kept.helpName, 'Erna');

      // Nobody in the house, nothing running out, and an answer without
      // the slices at all.
      final none = WallNotes.fromOverview({
        'pantryExpiring': null,
        'housekeeping': {'present': false, 'workerName': 'Erna'},
      }, today);
      expect(none.expiring, isEmpty);
      expect(none.helpPresent, isFalse);
      expect(none.helpName, isNull);
      expect(const DayNotes().wall, isNull);
    });

    test('four rows under the lid: whole days, then by time, then what is '
        'due; the rest is counted', () {
      final model = wall(
        events: [
          event('Kino', '2026-12-20T19:00', end: '2026-12-20T21:00'),
          event('Weihnachtsmarkt', '2026-12-20T16:00', end: '2026-12-20T19:00'),
          event('Ferien', '2026-12-20', allDay: true),
          event('Frühstück', '2026-12-20T08:00', end: '2026-12-20T09:00'),
        ],
        tasks: [
          _task('Geschenk kaufen', due: today),
          _task('Rechnung prüfen', due: '2026-12-17'),
          _task('Steuer', due: '2027-01-10'),
        ],
      );
      expect(
        [for (final r in model.rows) titleOf(r)],
        ['Ferien', 'Weihnachtsmarkt', 'Kino', 'Rechnung prüfen'],
      );
      // Breakfast is over; the gift is what the lid left out.
      expect(model.more, 1);
      expect((model.rows[3] as WallTask).overdue, isTrue);
      expect(model.coda, isFalse);
    });

    test('a routine whose day has passed waits behind what is overdue and is '
        'not called so', () {
      final model = wall(
        tasks: [
          _task('Filter', due: '2026-12-01').copyWith(isRoutine: true),
          _task('Rechnung prüfen', due: '2026-12-17'),
        ],
      );
      expect(
        [for (final r in model.rows) titleOf(r)],
        ['Rechnung prüfen', 'Filter'],
      );
      expect((model.rows.last as WallTask).overdue, isFalse);
    });

    test('a timer on the wall takes a row', () {
      final model = composeWall(
        today: today,
        now: now,
        events: const [],
        tasks: [for (var i = 0; i < 5; i++) _task('T$i', due: today)],
        openPerList: const [],
        notes: const DayNotes(),
        members: _household,
        canReadCalendar: true,
        canReadTasks: true,
        canReadShopping: true,
        cap: wallRowCap - 1,
      );
      expect(model.rows, hasLength(3));
      expect(model.more, 2);
    });

    test('an appointment under way says so', () {
      final model = wall(
        events: [
          event('Lauftreff', '2026-12-20T15:00', end: '2026-12-20T16:00'),
          event('Kino', '2026-12-20T19:00', end: '2026-12-20T21:00'),
        ],
      );
      expect(
        [for (final r in model.rows) (r as WallEvent).running],
        [true, false],
      );
    });

    test('only what the whole household sees', () {
      final model = wall(
        tasks: [
          _task('Für alle', due: today, assignees: [2]),
          _task('Für Zugewiesene', due: today, visibility: 'assignees'),
          _task('Privat', due: today, visibility: 'private', assignees: [2]),
        ],
      );
      expect([for (final r in model.rows) titleOf(r)], ['Für alle']);
      expect(model.people.single.open, ['Für alle']);
    });

    test('nothing left: all done when something was done today, otherwise '
        'free', () {
      expect(wall().allDone, isFalse);
      expect(wall().rows, isEmpty);
      final done = wall(
        tasks: [_task('Müll', due: today, status: 'done')],
      );
      expect(done.rows, isEmpty);
      expect(done.allDone, isTrue);
    });

    test('only appointments ahead: nothing else today, with tomorrow\'s '
        'task', () {
      final model = wall(
        events: [event('Kino', '2026-12-20T19:00', end: '2026-12-20T21:00')],
        tasks: [_task('Geschenk kaufen', due: '2026-12-21')],
      );
      expect(model.coda, isTrue);
      expect(model.tomorrowTask, 'Geschenk kaufen');
      // An open task on the program leaves the line out.
      expect(wall(tasks: [_task('Müll', due: today)]).coda, isFalse);
    });

    test('pickups of today and what is left to buy', () {
      final model = wall(
        notes: const DayNotes(
          pickups: [
            WastePickup(day: today, name: 'Gelbe Tonne'),
            WastePickup(day: '2026-12-21', name: 'Papier'),
          ],
        ),
        open: [0, 3, 2],
      );
      expect([for (final r in model.rows) titleOf(r)], ['Gelbe Tonne']);
      expect(model.shopping, (items: 5, lists: 2));
    });

    test('who has what: the most open first, with what they did', () {
      final model = wall(
        events: [
          event(
            'Zahnarzt',
            '2026-12-20T17:00',
            end: '2026-12-20T18:00',
            assignees: [_as(6)],
          ),
        ],
        tasks: [
          _task('Rechnung prüfen', due: '2026-12-17', assignees: [2]),
          _task('Geschenk kaufen', due: today, assignees: [2]),
          _task('Müll', due: today, status: 'done', assignees: [2]),
          _task('Blumen', due: today, status: 'done', assignees: [2]),
          _task('Fenster', due: today, status: 'done', assignees: [2]),
          _task('Später', due: '2026-12-22', assignees: [1]),
        ],
      );
      expect(model.showPeople, isTrue);
      expect([for (final p in model.people) p.member.id], [2, 6]);
      final ben = model.people.first;
      expect(ben.entries, 2);
      expect(ben.open, ['Rechnung prüfen', 'Geschenk kaufen']);
      expect(ben.done, ['Müll', 'Blumen']);
      expect(ben.doneCount, 3);
      expect(model.people.last.entries, 1);
    });

    test('at most six people; a household of one shows nobody', () {
      final many = [for (var i = 1; i <= 8; i++) _member(i, 'P$i')];
      final model = wall(
        members: many,
        tasks: [
          for (var i = 1; i <= 8; i++) _task('T$i', due: today, assignees: [i]),
        ],
      );
      expect(model.people, hasLength(wallWhoCap));
      expect(model.morePeople, 2);
      // Ties keep the household's order.
      expect(model.people.first.member.id, 1);

      final alone = wall(
        members: [_member(1, 'Ada')],
        tasks: [
          _task('T', due: today, assignees: [1]),
        ],
      );
      expect(alone.showPeople, isFalse);
      expect(alone.people, isEmpty);
    });
  });
}
