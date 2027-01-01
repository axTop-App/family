import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/time/household_time.dart';
import 'package:yuvomi_mobile/core/today/day_notes.dart';
import 'package:yuvomi_mobile/features/today/family_day.dart';

import '../support/events.dart';
import '../support/zones.dart';

var _nextTaskId = 1;

TaskRow _task(
  String title, {
  String? due,
  String? start,
  String status = 'open',
  List<int> assignees = const [],
  int? parent,
}) => TaskRow(
  id: _nextTaskId++,
  parentId: parent,
  title: title,
  category: 'misc',
  priority: 'none',
  status: status,
  dueDate: due,
  startDate: start,
  assigneeIds: jsonEncode(assignees),
  isRecurring: false,
  recurrenceFromCompletion: false,
  rotationPool: '[]',
  points: 0,
  visibility: 'all',
  locked: false,
  countdown: false,
  isRoutine: false,
  tags: '[]',
  externalSource: 'local',
  pendingDelete: false,
);

MemberRow _member(int id, String name) =>
    MemberRow(id: id, displayName: name, avatarColor: '#0A84FF');

/// The household of the throwaway server, as measured on 19.12.2026.
final _household = [
  _member(1, 'Ada'),
  _member(2, 'Ben'),
  _member(6, 'Clara'),
  _member(7, 'Dora'),
  _member(8, 'Emil'),
];

({int id, String name, String color}) _as(int id) =>
    (id: id, name: 'P$id', color: '#000000');

void main() {
  const berlin = 'Europe/Berlin';
  const today = '2026-12-19';
  final inBerlin = deviceIn(berlin);
  // 20:30 in Berlin.
  final now = wallTimeInstant(2026, 12, 19, hour: 20, minute: 30, zone: berlin);

  FamilyDay day({
    List<MemberRow>? members,
    List<CalendarEventRow> events = const [],
    List<TaskRow> tasks = const [],
    int? me = 2,
    List<Shift> shifts = const [],
  }) => familyDay(
    members: members ?? _household,
    events: placeEvents(events, zone: berlin, clock: inBerlin),
    tasks: tasks,
    today: today,
    now: now,
    me: me,
    myShifts: shifts,
  );

  FamilyMemberDay row(FamilyDay d, int id) =>
      d.rows.firstWhere((r) => r.member.id == id);

  test('as measured: a task each for Ada and Ben, the parents\' evening '
      'together on Tuesday, Ben\'s dentist on Wednesday', () {
    final d = day(
      events: [
        event(
          'Elternabend',
          '2026-12-22T19:00',
          end: '2026-12-22T21:00',
          assignees: [_as(1), _as(2)],
        ),
        event(
          'Zahnarzt Ben',
          '2026-12-23T09:00',
          end: '2026-12-23T10:00',
          assignees: [_as(2)],
        ),
      ],
      tasks: [
        _task('Rechnung prüfen', due: '2026-12-17', assignees: [2]),
        _task('Fenster putzen', due: today, assignees: [1]),
        _task('Später', due: '2026-12-20', assignees: [6]),
        _task('Ohne Datum', assignees: [7]),
      ],
    );
    expect(d.shared?.placed.event.title, 'Elternabend');
    expect(d.shared?.people, {1, 2});
    expect(row(d, 1).openTasks, 1);
    expect(row(d, 2).openTasks, 1);
    // The shared one is not Ben's own: his next own is the dentist.
    expect(row(d, 2).nextLater?.placed.event.title, 'Zahnarzt Ben');
    expect(row(d, 1).nextLater, isNull);
    expect(row(d, 6).openTasks, 0);
    expect(d.openToday, 2);
    expect(d.doneToday, 0);
    expect(d.more, 0);
  });

  test('today: the next one ahead, one carried over, one over, only '
      'shared, and the shift of the person signed in', () {
    final d = day(
      events: [
        // Clara: over at 18:00, the next at 21:00.
        event(
          'Training',
          '2026-12-19T17:00',
          end: '2026-12-19T18:00',
          assignees: [_as(6)],
        ),
        event('Telefonat', '2026-12-19T21:00', assignees: [_as(6)]),
        // Dora: only one that is over.
        event(
          'Arzt',
          '2026-12-19T08:00',
          end: '2026-12-19T09:00',
          assignees: [_as(7)],
        ),
        // Emil: began yesterday, ends tonight.
        event(
          'Nachtschicht',
          '2026-12-18T22:00',
          end: '2026-12-19T22:00',
          assignees: [_as(8)],
        ),
        // Ada and Ben: later today, together.
        event(
          'Kino',
          '2026-12-19T22:00',
          end: '2026-12-19T23:30',
          assignees: [_as(1), _as(2)],
        ),
      ],
      shifts: const [
        Shift(day: '2026-12-19', name: 'Spätschicht'),
        Shift(day: '2026-12-20', name: 'Frühschicht'),
      ],
    );
    expect(row(d, 6).nextToday?.placed.event.title, 'Telefonat');
    expect(row(d, 6).nextToday?.time, isA<AtTime>());
    expect(row(d, 7).nextToday, isNull);
    expect(row(d, 7).hadToday, isTrue);
    expect(row(d, 8).nextToday?.time, isA<UntilTime>());
    expect(row(d, 1).nextToday, isNull);
    expect(row(d, 1).sharedToday, isTrue);
    expect(d.shared?.placed.event.title, 'Kino');
    // Only Ben is signed in; the device knows no one else's shifts.
    expect(row(d, 2).shift?.name, 'Spätschicht');
    expect(row(d, 1).shift, isNull);
  });

  test('with a time before whole days; whole days are never over', () {
    final d = day(
      events: [
        event('Urlaub', '2026-12-19', allDay: true, assignees: [_as(6)]),
        event('Frisör', '2026-12-19T21:00', assignees: [_as(6)]),
        event('Feiertag', '2026-12-19', allDay: true, assignees: [_as(7)]),
      ],
    );
    expect(row(d, 6).nextToday?.placed.event.title, 'Frisör');
    expect(row(d, 7).nextToday?.wholeDay, isTrue);
  });

  test('tasks count as the server counts them', () {
    final d = day(
      tasks: [
        _task('Für zwei', due: today, assignees: [1, 2]),
        _task(
          'Noch nicht begonnen',
          due: today,
          start: '2026-12-20',
          assignees: [1],
        ),
        _task('Unteraufgabe', due: today, parent: 1, assignees: [1]),
        _task('Erledigt heute', due: today, status: 'done', assignees: [6]),
        _task('Erledigt gestern', due: '2026-12-18', status: 'done'),
      ],
    );
    expect(row(d, 1).openTasks, 1);
    expect(row(d, 2).openTasks, 1);
    // One task for two counts in both rows, as the web app adds them up.
    expect(d.openToday, 2);
    expect(d.doneToday, 1);
  });

  test('six members at most; the shared one is among them', () {
    final many = [for (var i = 1; i <= 8; i++) _member(i, 'M$i')];
    final d = day(
      members: many,
      events: [
        event(
          'Ausflug',
          '2026-12-20',
          allDay: true,
          assignees: [_as(1), _as(8)],
        ),
      ],
    );
    expect(d.rows, hasLength(6));
    expect(d.more, 2);
    // Member 8 is not shown: for those shown it is Ada's own.
    expect(d.shared, isNull);
    expect(row(d, 1).nextLater?.placed.event.title, 'Ausflug');
  });
}
