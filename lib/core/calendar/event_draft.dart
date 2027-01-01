import 'package:collection/collection.dart';

import '../db/database.dart';
import '../quick_add/quick_add.dart' show QuickDateTime;
import '../time/household_time.dart';
import 'event_icons.dart';
import 'event_people.dart';
import 'event_scope.dart';
import 'event_time.dart';
import 'repeat.dart';
import 'sync_targets.dart';

// What the form of an appointment holds, and what of it goes to the server.
//
// The form works with the day and the time the clock of the device shows,
// like the rest of the calendar. The server keeps wall-clock time of the
// household. Days and times are passed around here as moments marked UTC
// that only carry their fields, so that sums with them know no clock change.

/// The moment at which the clock of the device shows a day and a time.
typedef DeviceInstant = DateTime Function(DateTime wall);

DateTime instantOnThisDevice(DateTime wall) =>
    DateTime(wall.year, wall.month, wall.day, wall.hour, wall.minute).toUtc();

/// Where the device stands in time: what its clock shows at a moment, and
/// the moment at which it shows a time. The app uses the device's own zone;
/// a test puts the device somewhere else.
class Device {
  const Device({this.clock = onThisDevice, this.instant = instantOnThisDevice});

  final DeviceClock clock;
  final DeviceInstant instant;

  /// Day and time on the device at [moment], to the minute.
  DateTime wallAt(DateTime moment) {
    final shown = clock(moment);
    return DateTime.utc(
      shown.year,
      shown.month,
      shown.day,
      shown.hour,
      shown.minute,
    );
  }
}

DateTime _dayOnly(DateTime wall) =>
    DateTime.utc(wall.year, wall.month, wall.day);

/// `YYYY-MM-DD` as a day without a time; `null` when it is none.
DateTime? wallDay(String? day) {
  final parts = wholeNumbers(day, '-', 3);
  if (parts == null) return null;
  return DateTime.utc(parts[0], parts[1], parts[2]);
}

/// The appointment as the form shows it.
class EventDraft {
  const EventDraft({
    required this.title,
    required this.start,
    this.end,
    this.endDayOnly = false,
    this.allDay = false,
    this.repeat = const NoRepeat(),
    this.location = '',
    this.description = '',
    this.assignees = const [],
    this.visibility = 'all',
    this.calendarId,
    this.target = const LocalTarget(),
    this.color,
    this.icon = defaultEventIcon,
    this.countdown = false,
    this.marker = false,
  });

  final String title;

  /// Whole days: [start] is the first day and [end] the last one, itself
  /// included, or `null` for a single day.
  final bool allDay;

  /// What the clock of the device shows when the appointment starts and
  /// ends. Without an [end] it only has a start.
  final DateTime start;
  final DateTime? end;

  /// Whether the end of an appointment with a time is a day without one;
  /// [end] is then that day.
  final bool endDayOnly;
  final Repeat repeat;
  final String location;
  final String description;

  /// The assigned members, the primary one first.
  final List<int> assignees;

  /// `all`, `assignees` or `private`.
  final String visibility;

  /// The household's own calendar it is filed in; `null` where the form
  /// does not know or does not ask.
  final int? calendarId;

  /// The calendar of a connected account a new appointment is written to
  /// as well; only sent when it is created.
  final SyncTarget target;

  /// Its own colour as `#RRGGBB`; `null` borrows that of the person, then
  /// that of the calendar.
  final String? color;

  /// The icon's name as the server keeps it, also one the app does not
  /// know; [defaultEventIcon] is none of its own.
  final String icon;

  /// Whether the overview counts down to it.
  final bool countdown;

  /// Whether the calendar draws it as a thin band instead of an entry.
  final bool marker;

  static const _same = Object();

  EventDraft _with({
    String? title,
    bool? allDay,
    DateTime? start,
    Object? end = _same,
    bool? endDayOnly,
    Repeat? repeat,
    String? location,
    String? description,
    List<int>? assignees,
    String? visibility,
    Object? calendarId = _same,
    SyncTarget? target,
    Object? color = _same,
    String? icon,
    bool? countdown,
    bool? marker,
  }) => EventDraft(
    title: title ?? this.title,
    allDay: allDay ?? this.allDay,
    start: start ?? this.start,
    end: identical(end, _same) ? this.end : end as DateTime?,
    endDayOnly: endDayOnly ?? this.endDayOnly,
    repeat: repeat ?? this.repeat,
    location: location ?? this.location,
    description: description ?? this.description,
    assignees: assignees ?? this.assignees,
    visibility: visibility ?? this.visibility,
    calendarId: identical(calendarId, _same)
        ? this.calendarId
        : calendarId as int?,
    target: target ?? this.target,
    color: identical(color, _same) ? this.color : color as String?,
    icon: icon ?? this.icon,
    countdown: countdown ?? this.countdown,
    marker: marker ?? this.marker,
  );

  EventDraft copyWith({
    String? title,
    bool? allDay,
    DateTime? start,
    Repeat? repeat,
    String? location,
    String? description,
    List<int>? assignees,
    String? visibility,
    String? icon,
    bool? countdown,
    bool? marker,
  }) => _with(
    title: title,
    allDay: allDay,
    start: start,
    repeat: repeat,
    location: location,
    description: description,
    assignees: assignees,
    visibility: visibility,
    icon: icon,
    countdown: countdown,
    marker: marker,
  );

  EventDraft withEnd(DateTime? end) => _with(end: end, endDayOnly: false);

  /// Ending with [day], without a time.
  EventDraft withEndDay(DateTime day) =>
      _with(end: _dayOnly(day), endDayOnly: true);

  EventDraft withTarget(SyncTarget target) => _with(target: target);

  EventDraft withCalendar(int? calendarId) => _with(calendarId: calendarId);

  /// With its own [color], or with none for `null`.
  EventDraft withColor(String? color) => _with(color: color);

  /// Whether day, time or "all day" differ from [other].
  bool sameTimeAs(EventDraft other) =>
      other.allDay == allDay &&
      other.start == start &&
      other.end == end &&
      other.endDayOnly == endDayOnly;

  @override
  bool operator ==(Object other) =>
      other is EventDraft &&
      other.title == title &&
      sameTimeAs(other) &&
      other.repeat == repeat &&
      other.location == location &&
      other.description == description &&
      const ListEquality<int>().equals(other.assignees, assignees) &&
      other.visibility == visibility &&
      other.calendarId == calendarId &&
      other.target == target &&
      other.color == color &&
      other.icon == icon &&
      other.countdown == countdown &&
      other.marker == marker;

  @override
  int get hashCode => Object.hash(
    title,
    allDay,
    start,
    end,
    endDayOnly,
    repeat,
    location,
    description,
    Object.hashAll(assignees),
    visibility,
    calendarId,
    target,
    color,
    icon,
    countdown,
    marker,
  );
}

/// What the form proposes for a new appointment on [day] (`YYYY-MM-DD`):
/// the next full hour where that day is today, nine in the morning on any
/// other day, and an hour's length. [now] is what the device's clock shows.
EventDraft newEventDraft({
  required String day,
  required DateTime now,
  Duration length = const Duration(hours: 1),
}) {
  final chosen = wallDay(day) ?? _dayOnly(now);
  final start = chosen == _dayOnly(now)
      ? DateTime.utc(now.year, now.month, now.day, now.hour + 1)
      : chosen.add(const Duration(hours: 9));
  return EventDraft(title: '', start: start, end: start.add(length));
}

/// [draft] starting at [start]. The end moves along, so the appointment
/// keeps its length.
EventDraft withStart(EventDraft draft, DateTime start) {
  final end = draft.end;
  final begin = draft.allDay ? _dayOnly(start) : start;
  if (end != null && draft.endDayOnly) {
    return draft
        .copyWith(start: begin)
        .withEndDay(end.add(_dayOnly(begin).difference(_dayOnly(draft.start))));
  }
  return draft
      .copyWith(start: begin)
      .withEnd(end?.add(begin.difference(draft.start)));
}

/// [draft] as whole days or with times again. Whole days keep the days the
/// appointment touched; going back to times proposes nine to ten.
EventDraft withAllDay(EventDraft draft, bool allDay) {
  if (allDay == draft.allDay) return draft;
  final first = _dayOnly(draft.start);
  final end = draft.end;
  final last = end == null ? first : _dayOnly(end);
  if (allDay) {
    return draft
        .copyWith(allDay: true, start: first)
        .withEnd(last.isAfter(first) ? last : null);
  }
  return draft
      .copyWith(allDay: false, start: first.add(const Duration(hours: 9)))
      .withEnd(
        (last.isAfter(first) ? last : first).add(const Duration(hours: 10)),
      );
}

/// [draft] with what [found] in its title says. A time makes an appointment
/// of whole days one with times; the end moves along.
EventDraft withQuickTitle(EventDraft draft, QuickDateTime found) {
  var next = draft.copyWith(title: found.title);
  if (found.date case final date?) {
    final day = DateTime.parse(date);
    next = withStart(
      next,
      DateTime.utc(
        day.year,
        day.month,
        day.day,
        next.start.hour,
        next.start.minute,
      ),
    );
  }
  if (found.time case final time?) {
    next = withAllDay(next, false);
    final [hour, minute] = [
      for (final part in time.split(':')) int.parse(part),
    ];
    next = withStart(
      next,
      DateTime.utc(
        next.start.year,
        next.start.month,
        next.start.day,
        hour,
        minute,
      ),
    );
  }
  return next;
}

/// What keeps a draft from being saved.
enum DraftProblem {
  /// No title, or nothing but blanks.
  titleMissing,

  /// The end lies before the start. The server would take it.
  endBeforeStart,

  /// The series would end before its first day.
  repeatEndsBeforeStart,
}

Set<DraftProblem> problemsOf(EventDraft draft) {
  final end = draft.end;
  return {
    if (draft.title.trim().isEmpty) DraftProblem.titleMissing,
    if (end != null &&
        end.isBefore(draft.endDayOnly ? _dayOnly(draft.start) : draft.start))
      DraftProblem.endBeforeStart,
    if (endsBeforeStart(draft.repeat, dayOfClock(draft.start)))
      DraftProblem.repeatEndsBeforeStart,
  };
}

/// The draft of an appointment the device holds or just read.
///
/// [primaryAssignee] and [calendarId] come from the server's own answer,
/// which names them; the rows the device keeps do not.
EventDraft? draftOf(
  CalendarEventRow row, {
  String? zone,
  Device device = const Device(),
  int? primaryAssignee,
  int? calendarId,
}) {
  final span = eventSpan(
    start: row.startsAt,
    end: row.endsAt,
    allDay: row.allDay,
    zone: zone,
    clock: device.clock,
  );
  if (span == null) return null;
  final DateTime start;
  final DateTime? end;
  if (span.allDay) {
    start = wallDay(span.firstDay)!;
    end = span.severalDays ? wallDay(span.lastDay) : null;
  } else {
    start = device.wallAt(span.start!);
    end = switch (span) {
      EventSpan(:final endDay?) => wallDay(endDay),
      EventSpan(:final end?) => device.wallAt(end),
      _ => null,
    };
  }
  final people = assigneeIdsOf(row);
  return EventDraft(
    title: row.title,
    allDay: span.allDay,
    start: start,
    end: end,
    endDayOnly: span.endDay != null,
    repeat: repeatOf(row.recurrenceRule),
    location: row.location ?? '',
    description: row.description ?? '',
    assignees: [
      if (people.contains(primaryAssignee)) primaryAssignee!,
      for (final id in people)
        if (id != primaryAssignee) id,
    ],
    visibility: row.visibility,
    calendarId: calendarId,
    color: _orNull(row.color ?? ''),
    icon: _orNull(row.icon ?? '') ?? defaultEventIcon,
    countdown: row.countdown,
    marker: row.isMarker,
  );
}

/// The ids of the people [row] is assigned to.
List<int> assigneeIdsOf(CalendarEventRow row) => [
  for (final person in assigneesOf(row)) person.id,
];

String _two(int n) => n.toString().padLeft(2, '0');

String _wallStamp(DateTime wall) =>
    '${dayOfClock(wall)}T${_two(wall.hour)}:${_two(wall.minute)}';

/// What a clock in the household shows when the device's shows [wall]. As
/// long as the app does not know the household's zone, the device's counts.
DateTime householdWall(
  DateTime wall, {
  String? zone,
  Device device = const Device(),
}) => zoneNamed(zone) == null
    ? wall
    : wallClockAt(device.instant(wall), zone: zone);

/// Start and end of [draft] the way the server takes them: whole days as
/// days, the last one included, and times as wall-clock time of the
/// household.
({String start, String? end}) wireTimes(
  EventDraft draft, {
  String? zone,
  Device device = const Device(),
}) {
  final end = draft.end;
  if (draft.allDay) {
    return (
      start: dayOfClock(draft.start),
      end: end != null && end.isAfter(draft.start) ? dayOfClock(end) : null,
    );
  }
  String stamp(DateTime wall) =>
      _wallStamp(householdWall(wall, zone: zone, device: device));
  return (
    start: stamp(draft.start),
    end: end == null
        ? null
        : draft.endDayOnly
        ? dayOfClock(end)
        : stamp(end),
  );
}

/// A series as the server wrote it: when it starts and ends, and the zone
/// it is counted in where it has one of its own.
typedef SeriesHead = ({String start, String? end, String? zone});

final _ownZone = RegExp(r'T.*(Z|[+-]\d{2}:?\d{2})$');

/// Start and end of a series after the person moved one of its occurrences
/// from [before] to [after] and meant all of them.
///
/// The series moves as far as the occurrence did. The sums are done in
/// wall-clock time of the zone the series is counted in, so an occurrence
/// in winter does not shift a series that began in summer by an hour; the
/// answer is in the household's time.
({String start, String? end}) shiftedSeries({
  required SeriesHead series,
  required EventDraft before,
  required EventDraft after,
  String? zone,
  Device device = const Device(),
}) {
  // As long as the app does not know a zone, the device's counts.
  DateTime wallIn(String? zone, DateTime moment) {
    if (zoneNamed(zone) == null) return device.wallAt(moment);
    final wall = wallClockAt(moment, zone: zone);
    return wall.subtract(Duration(seconds: wall.second));
  }

  DateTime momentOf(String? zone, DateTime wall) => zoneNamed(zone) == null
      ? device.instant(wall)
      : wallTimeInstant(
          wall.year,
          wall.month,
          wall.day,
          hour: wall.hour,
          minute: wall.minute,
          zone: zone,
        );

  /// What [stamp] shows in the household.
  DateTime? shown(String? stamp) {
    if (stamp == null || stamp.length <= 10) return wallDay(stamp);
    final read = DateTime.tryParse(
      _ownZone.hasMatch(stamp) ? stamp : '${stamp}Z',
    );
    if (read == null) return null;
    if (_ownZone.hasMatch(stamp)) return wallIn(zone, read.toUtc());
    return DateTime.utc(
      read.year,
      read.month,
      read.day,
      read.hour,
      read.minute,
    );
  }

  DateTime inHousehold(EventDraft draft, DateTime wall) =>
      draft.allDay ? wall : householdWall(wall, zone: zone, device: device);

  final was = inHousehold(before, before.start);
  final now = inHousehold(after, after.start);
  final first = shown(series.start) ?? was;
  final end = after.end;

  if (after.allDay) {
    final began = _dayOnly(first);
    final firstDay =
        _monthlyStart(began, _dayOnly(was), _dayOnly(now), before, after) ??
        began.add(_dayOnly(now).difference(_dayOnly(was)));
    final length = end == null ? Duration.zero : end.difference(after.start);
    return (
      start: dayOfClock(firstDay),
      end: length > Duration.zero ? dayOfClock(firstDay.add(length)) : null,
    );
  }

  // Whole days stand on their dates in every zone.
  final own = before.allDay || zoneNamed(series.zone) == null
      ? zone
      : series.zone;
  DateTime counted(DateTime wall) =>
      own == zone ? wall : wallIn(own, momentOf(zone, wall));
  final began = counted(first);
  final from = counted(was);
  final to = counted(now);
  var moved = began.add(to.difference(from));
  if (_monthlyStart(
        _dayOnly(began),
        _dayOnly(from),
        _dayOnly(to),
        before,
        after,
      )
      case final day?) {
    moved = day.add(moved.difference(_dayOnly(moved)));
  }
  final start = moved == began
      ? first
      : own == zone
      ? moved
      : wallIn(zone, momentOf(own, moved));

  DateTime? lastOf() {
    if (end == null) return null;
    final edited = inHousehold(after, end);
    final asShown = start.add(edited.difference(now));
    final last = (series.end?.length ?? 0) > 10 ? shown(series.end) : null;
    // A length nobody changed is that of the series, not that of the one
    // night shown, which a change of the clocks can make longer or shorter.
    final untouched =
        last != null &&
        before.end != null &&
        !before.allDay &&
        !before.endDayOnly &&
        inHousehold(before, before.end!).difference(was) ==
            edited.difference(now);
    if (untouched && start == first) return last;
    final sum = untouched ? start.add(last.difference(first)) : asShown;
    // A series without a zone keeps its length on the clock in every night.
    if (series.zone == null &&
        !_ownZone.hasMatch(series.start) &&
        !_ownZone.hasMatch(series.end ?? '')) {
      return sum;
    }
    Duration passes(DateTime a, DateTime b) =>
        momentOf(zone, b).difference(momentOf(zone, a));
    bool overClockChange(DateTime a, DateTime b) =>
        passes(a, b) != b.difference(a);
    if (!overClockChange(start, sum) &&
        (last == null || !overClockChange(first, last))) {
      return sum;
    }
    final passed = wallIn(
      zone,
      momentOf(
        zone,
        start,
      ).add(device.instant(end).difference(device.instant(after.start))),
    );
    // In the hour the clock repeats a later end can read as an earlier one.
    return passed.isBefore(start) ? asShown : passed;
  }

  return (
    start: _wallStamp(start),
    end: end != null && after.endDayOnly
        ? dayOfClock(
            _dayOnly(start)
                .add(_dayOnly(end).difference(_dayOnly(after.start))),
          )
        : switch (lastOf()) {
            final last? => _wallStamp(last),
            null => null,
          },
  );
}

/// Where a series starts that falls on a weekday of the month: there the
/// month counts and not the days between, which would move every month of a
/// series that skips some. The series stays in the month of its first
/// occurrence, plus the months the occurrence itself moved, and takes the
/// day of its rule there. `null` for every other series.
DateTime? _monthlyStart(
  DateTime began,
  DateTime was,
  DateTime now,
  EventDraft before,
  EventDraft after,
) {
  final rule = after.repeat;
  final old = before.repeat;
  if (rule is! RuleRepeat || rule.nth == null) return null;
  // Only a monthly rule has a month to keep.
  if (old is! RuleRepeat || old.freq != RepeatFreq.monthly) return null;
  final chosen = rule.nth!;
  final held = old.nth;
  final first = held == null
      ? began
      : wallDay(firstMonthWeekday(dayOfClock(began), held, old.interval)) ??
            began;
  if (was == now) {
    final same =
        held == null || (held == chosen && old.interval == rule.interval);
    return same ? began : first;
  }
  final months = (now.year - was.year) * 12 + now.month - was.month;
  return wallDay(monthWeekdayIn(first.year, first.month + months, chosen));
}

/// Whether a change of the repetition alone moves the start of its series:
/// another weekday of the month goes on from the first occurrence.
bool movesSeriesStart(EventDraft? before, EventDraft after) =>
    before != null &&
    switch ((before.repeat, after.repeat)) {
      (
        RuleRepeat(nth: final was?, interval: final every),
        RuleRepeat(nth: final now?, interval: final next),
      ) =>
        was != now || every != next,
      _ => false,
    };

String? _orNull(String text) => text.trim().isEmpty ? null : text.trim();

/// What a save sends for the appointment itself.
///
/// A new one ([before] is `null`) goes with its title, its time and
/// whatever differs from what the server would choose. For an existing one
/// only what the person changed goes: a field left alone stays as the
/// server has it, also when the device's copy is out of date. Start and end
/// go together and only when day, time or "all day" changed, so an imported
/// appointment keeps the instant it came with.
///
/// The repetition is never sent for a single occurrence, and a rule of the
/// web app never at all. The calendar belongs to a series as a whole.
/// [series] is needed where [scope] is [EventScope.all] and the time
/// changed.
Map<String, dynamic> eventBody({
  required EventDraft? before,
  required EventDraft after,
  required EventScope scope,
  String? zone,
  Device device = const Device(),
  SeriesHead? series,
}) {
  final mayRepeat =
      scope != EventScope.thisOnly && after.repeat is! ForeignRepeat;
  final mayFile = scope == EventScope.single || scope == EventScope.all;

  if (before == null) {
    final times = wireTimes(after, zone: zone, device: device);
    return {
      'title': after.title.trim(),
      'start_datetime': times.start,
      'end_datetime': ?times.end,
      'all_day': after.allDay,
      'location': ?_orNull(after.location),
      'description': ?_orNull(after.description),
      if (after.assignees.isNotEmpty) 'assigned_to': after.assignees,
      if (after.visibility != 'all') 'visibility': after.visibility,
      if (!after.target.leavesOwnCalendar)
        'local_calendar_id': ?after.calendarId,
      'recurrence_rule': ?ruleOf(after.repeat),
      'color': ?after.color,
      if (after.icon != defaultEventIcon) 'icon': after.icon,
      if (after.countdown) 'countdown': true,
      if (after.marker) 'is_marker': true,
      ...after.target.fields,
    };
  }

  final body = <String, dynamic>{};
  if (after.title.trim() != before.title.trim()) {
    body['title'] = after.title.trim();
  }
  final moved = !after.sameTimeAs(before);
  if (moved ||
      (scope == EventScope.all &&
          series != null &&
          movesSeriesStart(before, after))) {
    final ({String start, String? end}) times;
    if (scope == EventScope.all) {
      if (series == null) {
        throw ArgumentError('the start of the series is needed to move it');
      }
      times = shiftedSeries(
        series: series,
        before: before,
        after: after,
        zone: zone,
        device: device,
      );
    } else {
      times = wireTimes(after, zone: zone, device: device);
    }
    if (after.allDay != before.allDay) body['all_day'] = after.allDay;
    body['start_datetime'] = times.start;
    body['end_datetime'] = times.end;
  }
  if (_orNull(after.location) != _orNull(before.location)) {
    body['location'] = _orNull(after.location);
  }
  if (_orNull(after.description) != _orNull(before.description)) {
    body['description'] = _orNull(after.description);
  }
  if (!const ListEquality<int>().equals(after.assignees, before.assignees)) {
    body['assigned_to'] = after.assignees.isEmpty ? null : after.assignees;
  }
  if (after.visibility != before.visibility) {
    body['visibility'] = after.visibility;
  }
  if (mayFile &&
      !after.target.leavesOwnCalendar &&
      after.calendarId != null &&
      after.calendarId != before.calendarId) {
    body['local_calendar_id'] = after.calendarId;
  }
  if (mayFile && after.target != before.target) {
    body.addAll(after.target.changeFields);
  }
  if (mayRepeat && after.repeat != before.repeat) {
    body['recurrence_rule'] = ruleOf(after.repeat);
  }
  if (after.color != before.color) body['color'] = after.color;
  if (after.icon != before.icon) body['icon'] = after.icon;
  if (after.countdown != before.countdown) {
    body['countdown'] = after.countdown;
  }
  if (after.marker != before.marker) body['is_marker'] = after.marker;
  return body;
}
