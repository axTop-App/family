// The schedule as the device shows it. The server works out who has which
// shift on which day from patterns, exceptions and extra shifts; the device
// reads the days and the members and tells past from coming.

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/day_keys.dart';
import '../calendar/holidays.dart';

/// The name of the area, on the server and in the rows on the device.
const scheduleArea = 'schedule';

/// How many days ahead the device reads.
const scheduleWindowDays = 92;

/// How many days back the app reads, to show and to correct what was.
const schedulePastDays = 92;

/// The longest span of days the server fills with exceptions or extra
/// shifts in one go.
const scheduleFillMaxDays = 100;

/// The longest note at an exception or an extra shift.
const scheduleNoteMax = 5000;

/// The longest value of an extra field.
const scheduleValueMax = 500;

/// The longest name of a kind of shift, its longest short code, and the
/// longest name of an extra field.
const shiftTypeNameMax = 200;
const shiftTypeCodeMax = 12;
const customFieldNameMax = 100;

/// The colour a kind of shift gets where none is chosen, and the colours
/// to choose from: the one palette of the web app.
const shiftTypeColorDefault = '#0891B2';
const shiftTypeColors = [
  '#78808C',
  '#3B82F6',
  '#16A34A',
  '#D97706',
  '#059669',
  '#D946EF',
  '#EF4444',
  '#0891B2',
  '#EA580C',
  '#EC4899',
];

/// What tells one row of the area apart: a member, a kind of shift, an
/// extra field of the household, a pattern, a holiday, or one entry of a
/// day. The server names no key for an entry, so it is put together from
/// whose day it is, where it comes from and the row behind it.
String? scheduleRowId(Map<String, dynamic> row) {
  // No other row of the area names a first and a last day.
  if (holidayRowId(row) case final holiday?) return holiday;
  final day = row['date_key'];
  if (day is String) {
    final user = row['user_id'];
    final source = row['source'];
    if (user is! int || source is! String) return null;
    final behind =
        row['extra_id'] ??
        row['override_id'] ??
        row['pattern_day_id'] ??
        'p${row['position']}';
    return '$user|$day|$source|$behind';
  }
  // What the account has set for its schedule, such as the lead time of
  // its reminders.
  if (row.containsKey('reminderOffsetMinutes')) return 'preferences';
  final id = row['id'];
  if (id is! int) return null;
  // A pattern says how long its cycle is.
  if (row.containsKey('cycle_length')) return 'pattern:$id';
  if (row['display_name'] is String) return 'member:$id';
  if (row['name'] is! String) return null;
  // A kind of shift names its extra fields, a member has none.
  if (row['fields'] is List) return 'type:$id';
  // An extra field of the household names who filed it and nothing else.
  return row.containsKey('created_by') ? 'field:$id' : null;
}

/// How many patterns' days a sync asks for at the same time.
const schedulePatternsAtOnce = 4;

/// Reads what the device holds of the schedule: who it plans for, what
/// everybody has on the coming days, what the account has set, the kinds
/// of shift and the extra fields of the household, and the patterns of
/// everybody with the days of their cycles. All or nothing: the days name
/// people and kinds only by their number.
Future<List<Map<String, dynamic>>> readScheduleRows(
  ApiClient api,
  DateTime now,
) async {
  List<Map<String, dynamic>> rows(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! List) throw const ApiException(ApiErrorKind.protocol);
    return data.whereType<Map<String, dynamic>>().toList();
  }

  final window = scheduleWindow(now);
  final members = rows(await api.get('/schedule/household-members'));
  final answer = await api.get(
    '/schedule/entries',
    query: {'from': window.from, 'to': window.to},
  );
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  final entries = data is Map<String, dynamic> ? data['entries'] : null;
  if (entries is! List) throw const ApiException(ApiErrorKind.protocol);
  final preferences = await api.get('/schedule/preferences');
  final own = preferences is Map<String, dynamic> ? preferences['data'] : null;
  final types = rows(await api.get('/schedule/shift-types'));
  final fields = rows(await api.get('/schedule/custom-fields'));
  // The server has no way to give the days of all patterns at once, and
  // nothing on a pattern says that its days changed: one request each it
  // stays, a few of them at a time.
  final listed = rows(await api.get('/schedule/patterns'));
  Future<Map<String, dynamic>?> withDays(Map<String, dynamic> pattern) async {
    try {
      final days = rows(
        await api.get('/schedule/patterns/${pattern['id']}/days'),
      );
      return {...pattern, 'days': days};
    } on ApiException catch (error) {
      // Deleted since the list was read: it is simply not there.
      if (error.kind != ApiErrorKind.notFound) rethrow;
      return null;
    }
  }

  final patterns = <Map<String, dynamic>>[];
  for (var at = 0; at < listed.length; at += schedulePatternsAtOnce) {
    patterns.addAll(
      (await Future.wait(
        listed.skip(at).take(schedulePatternsAtOnce).map(withDays),
      )).nonNulls,
    );
  }
  return [
    for (final member in members) scheduleMemberRow(member),
    ...entries.whereType<Map<String, dynamic>>(),
    // What the account has set, such as the lead time of its reminders.
    if (own is Map<String, dynamic>) own,
    ...types,
    ...fields,
    ...patterns,
  ];
}

/// Reads the public and school holidays of the days the schedule reads.
/// They belong to the calendar: an account without it is told none.
/// `null` where they could not be read, so what the device holds of them
/// is to stay.
Future<List<Map<String, dynamic>>?> readScheduleHolidays(
  ApiClient api,
  DateTime now,
) {
  final window = scheduleWindow(now);
  return readHolidayRows(api, window.from, window.to);
}

/// A member as the device keeps it: without the picture, which the lists
/// do not show.
Map<String, dynamic> scheduleMemberRow(Map<String, dynamic> row) =>
    {...row}..remove('avatar_data');

/// Somebody of the household the schedule plans for.
class ScheduleMember {
  const ScheduleMember({required this.id, required this.name, this.color});

  final int id;
  final String name;
  final String? color;

  static ScheduleMember? fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final name = row['display_name'];
    if (row.containsKey('date_key') || id is! int || name is! String) {
      return null;
    }
    final color = row['avatar_color'];
    return ScheduleMember(
      id: id,
      name: name,
      color: color is String ? color : null,
    );
  }
}

/// A field a kind of shift asks for besides its times, such as the ward.
class ShiftField {
  const ShiftField({
    required this.id,
    required this.name,
    this.overlay = false,
  });

  final int id;
  final String name;

  /// Whether the overview of the web app shows what a shift holds for it.
  final bool overlay;

  static ShiftField? fromRow(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final name = _text(row['name']);
    if (id is! int || name == null) return null;
    final overlay = row['show_in_overlay'];
    return ShiftField(
      id: id,
      name: name,
      overlay: overlay == true || overlay == 1,
    );
  }
}

/// An extra field of the household, to be attached to kinds of shift.
class CustomField {
  const CustomField({required this.id, required this.name, this.createdBy});

  final int id;
  final String name;

  /// Who filed it; `null` where that account is gone.
  final int? createdBy;

  static CustomField? fromRow(Map<String, dynamic> row) {
    if (scheduleRowId(row) != 'field:${row['id']}') return null;
    final name = _text(row['name']);
    final by = row['created_by'];
    return name == null
        ? null
        : CustomField(
            id: row['id'] as int,
            name: name,
            createdBy: by is int ? by : null,
          );
  }
}

/// The extra fields of the household among [rows], as the server ordered
/// them.
List<CustomField> customFieldsOf(List<Map<String, dynamic>> rows) => [
  for (final row in rows) ?CustomField.fromRow(row),
];

/// Whether [code] says something [name] does not, by the web app's rule:
/// "F" before "Frühschicht" does, "24" before "24-Stunden-Schicht" and "1"
/// before "1. Stunde" do not, as there the code ends at a word of the name.
bool shortCodeAddsToName(String? code, String? name) {
  final c = (code ?? '').trim();
  final n = (name ?? '').trim();
  if (c.isEmpty) return false;
  if (n.isEmpty) return true;
  if (c.toLowerCase() == n.toLowerCase()) return false;
  if (!n.toLowerCase().startsWith(c.toLowerCase())) return true;
  if (c.length >= n.length) return false;
  return RegExp(r'\p{L}', unicode: true).hasMatch(n[c.length]);
}

/// A kind of shift as the web app names it beside its icon: the short code
/// in front where it adds something.
String shiftKindLabel(String name, String? code) =>
    shortCodeAddsToName(code, name) ? '${code!.trim()} · $name' : name;

/// A kind of shift of the household.
class ShiftType {
  const ShiftType({
    required this.id,
    required this.name,
    this.shortCode,
    this.start,
    this.end,
    this.color,
    this.icon,
    this.createdBy,
    this.fields = const [],
  });

  final int id;
  final String name;
  final String? shortCode;

  /// `#RRGGBB`.
  final String? color;

  /// The name of a Lucide icon, as the web app's picker chose it.
  final String? icon;

  /// Who filed the kind; `null` where that account is gone.
  final int? createdBy;

  /// `HH:MM`, where the kind keeps times.
  final String? start;
  final String? end;

  /// What the kind asks for at each of its shifts, in its own order.
  final List<ShiftField> fields;

  static ShiftType? fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final name = _text(row['name']);
    final fields = row['fields'];
    if (id is! int || name == null || fields is! List) return null;
    if (row.containsKey('date_key') || row.containsKey('display_name')) {
      return null;
    }
    return ShiftType(
      id: id,
      name: name,
      shortCode: _text(row['short_code']),
      start: _clock(row['start_time']),
      end: _clock(row['end_time']),
      color: _text(row['color']),
      icon: _text(row['icon']),
      createdBy: row['created_by'] is int ? row['created_by'] as int : null,
      fields: [for (final field in fields) ?ShiftField.fromRow(field)],
    );
  }
}

/// The kinds of shift among [rows], as the server ordered them.
List<ShiftType> shiftTypesOf(List<Map<String, dynamic>> rows) => [
  for (final row in rows) ?ShiftType.fromRow(row),
];

/// What a shift holds for one of the fields of its kind.
typedef ShiftValue = ({int id, String name, String value});

/// Where an entry of a day comes from.
enum ShiftSource { pattern, override, extra }

/// What one person has on one day: a shift or a day off.
class ShiftDay {
  const ShiftDay({
    required this.userId,
    required this.day,
    required this.source,
    this.name,
    this.shortCode,
    this.start,
    this.end,
    this.color,
    this.icon,
    this.note,
    this.crossesMidnight = false,
    this.typeId,
    this.overrideId,
    this.extraId,
    this.ownLead,
    this.values = const [],
  });

  final int userId;

  /// The day, as the household's calendar shows it; UTC midnight.
  final DateTime day;
  final ShiftSource source;

  /// The kind of shift; `null` on a day off.
  final String? name;
  final String? shortCode;

  /// `HH:MM`, where the schedule keeps times for this kind of shift.
  final String? start;
  final String? end;
  final String? color;

  /// The Lucide icon of the kind of shift.
  final String? icon;
  final String? note;

  /// The shift ends on the day after [day].
  final bool crossesMidnight;

  /// The number of the kind of shift; `null` on a day off.
  final int? typeId;

  /// The number of the exception behind the day, where it is one.
  final int? overrideId;

  /// The number of the extra shift, where it is one.
  final int? extraId;

  /// How many minutes before it an extra shift reminds, where it has a
  /// lead of its own; `null` where the lead for all shifts holds.
  final int? ownLead;

  /// What the shift holds for the fields of its kind, in their order.
  final List<ShiftValue> values;

  bool get isFree => name == null;

  /// A row of `entries` of `/schedule/entries`, or `null` for one the app
  /// cannot read.
  static ShiftDay? fromRow(Map<String, dynamic> row) {
    final day = parseDayKey(row['date_key']);
    final userId = row['user_id'];
    final source = switch (row['source']) {
      'pattern' => ShiftSource.pattern,
      'override' => ShiftSource.override,
      'extra' => ShiftSource.extra,
      _ => null,
    };
    if (day == null || userId is! int || source == null) return null;
    final type = row['shift_type'];
    final name = type is Map ? _text(type['name']) : null;
    // Neither a shift nor a day off: nothing the lists could say.
    if (name == null && row['is_free'] != true) return null;
    final typeId = row['shift_type_id'];
    final overrideId = row['override_id'];
    final extraId = row['extra_id'];
    final lead = row['reminder_offset_minutes'];
    final held = row['field_values'];
    return ShiftDay(
      userId: userId,
      day: day,
      source: source,
      name: name,
      shortCode: type is Map ? _text(type['short_code']) : null,
      start: type is Map ? _clock(type['start_time']) : null,
      end: type is Map ? _clock(type['end_time']) : null,
      color: type is Map ? _text(type['color']) : null,
      icon: type is Map ? _text(type['icon']) : null,
      note: _text(row['note']),
      crossesMidnight: name != null && row['crosses_midnight'] == true,
      typeId: name != null && typeId is int ? typeId : null,
      overrideId: overrideId is int ? overrideId : null,
      extraId: extraId is int ? extraId : null,
      ownLead: lead is int ? lead : null,
      values: [
        if (type is Map && held is Map)
          for (final field in type['fields'] is List ? type['fields'] : [])
            if (ShiftField.fromRow(field) case final known?)
              if (_text(held['${known.id}']) case final value?)
                (id: known.id, name: known.name, value: value),
      ],
    );
  }

  /// Whole days from [today] to this one.
  int daysFrom(DateTime today) => daysBetween(today, day);
}

String? _text(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

String? _clock(Object? value) {
  final text = _text(value);
  return text != null && text.length >= 5 ? text.substring(0, 5) : null;
}

/// The members among [rows], in the order of the household.
List<ScheduleMember> scheduleMembers(List<Map<String, dynamic>> rows) => [
  for (final row in rows) ?ScheduleMember.fromRow(row),
];

/// The extra shifts that belong with [of]: the days in a row around it
/// on which the same person has an extra shift of the same kind with the
/// same note, as filed over several days. By date; [of] alone where it
/// stands alone.
List<ShiftDay> extraRunOf(Iterable<ShiftDay> days, ShiftDay of) {
  final like = <DateTime, ShiftDay>{
    for (final day in days)
      if (day.source == ShiftSource.extra &&
          day.extraId != null &&
          day.userId == of.userId &&
          day.typeId == of.typeId &&
          (day.note ?? '') == (of.note ?? ''))
        day.day: day,
  };
  final run = [of];
  for (
    var day = of.day.subtract(const Duration(days: 1));
    like[day] != null;
    day = day.subtract(const Duration(days: 1))
  ) {
    run.insert(0, like[day]!);
  }
  for (
    var day = of.day.add(const Duration(days: 1));
    like[day] != null;
    day = day.add(const Duration(days: 1))
  ) {
    run.add(like[day]!);
  }
  return run;
}

/// Every entry among [rows], whatever its day.
List<ShiftDay> allShiftDays(List<Map<String, dynamic>> rows) => [
  for (final row in rows)
    if (row.containsKey('date_key')) ?ShiftDay.fromRow(row),
];

/// The entries from [today] on, as the server ordered them. Rows the app
/// cannot read are left out.
List<ShiftDay> comingShiftDays(
  List<Map<String, dynamic>> rows,
  DateTime today,
) => [
  for (final row in rows)
    if (row.containsKey('date_key'))
      if (ShiftDay.fromRow(row) case final entry?)
        if (entry.daysFrom(today) >= 0) entry,
];

int _extraLast(ShiftDay a, ShiftDay b) =>
    (a.source == ShiftSource.extra ? 1 : 0) -
    (b.source == ShiftSource.extra ? 1 : 0);

/// The days of [userId] by date, an extra shift after what the day has
/// anyway.
List<ShiftDay> ownShiftDays(List<ShiftDay> coming, int userId) {
  final own = [
    for (final (index, entry) in coming.indexed)
      if (entry.userId == userId) (index, entry),
  ];
  own.sort((a, b) {
    final byDay = a.$2.day.compareTo(b.$2.day);
    if (byDay != 0) return byDay;
    final byKind = _extraLast(a.$2, b.$2);
    return byKind != 0 ? byKind : a.$1.compareTo(b.$1);
  });
  return _shiftsSay([for (final (_, entry) in own) entry]);
}

/// Leaves out the day off of a pattern where an extra shift stands on the
/// same day: the person works then. A day off somebody entered stays, it is
/// undone there.
List<ShiftDay> _shiftsSay(List<ShiftDay> own) {
  final worked = {
    for (final entry in own)
      if (entry.source == ShiftSource.extra) entry.day,
  };
  return [
    for (final entry in own)
      if (!entry.isFree ||
          entry.source != ShiftSource.pattern ||
          !worked.contains(entry.day))
        entry,
  ];
}

/// The next shift of [userId]; days off are none.
ShiftDay? nextOwnShift(List<ShiftDay> coming, int userId) {
  for (final entry in ownShiftDays(coming, userId)) {
    if (!entry.isFree) return entry;
  }
  return null;
}

/// Every shift of the [members] by date, within a day in the order of the
/// household. Days off are left out, and so is who the household does not
/// plan for.
List<ShiftDay> householdShifts(
  List<ShiftDay> coming,
  List<ScheduleMember> members,
) {
  final place = {for (final (index, m) in members.indexed) m.id: index};
  final shifts = [
    for (final (index, entry) in coming.indexed)
      if (!entry.isFree && place.containsKey(entry.userId)) (index, entry),
  ];
  shifts.sort((a, b) {
    final byDay = a.$2.day.compareTo(b.$2.day);
    if (byDay != 0) return byDay;
    final byMember = place[a.$2.userId]!.compareTo(place[b.$2.userId]!);
    if (byMember != 0) return byMember;
    final byKind = _extraLast(a.$2, b.$2);
    return byKind != 0 ? byKind : a.$1.compareTo(b.$1);
  });
  return [for (final (_, entry) in shifts) entry];
}

/// The first and last day to ask the server for: as far back as ahead.
({String from, String to}) scheduleWindow(DateTime now) {
  final ahead = readWindow(now, scheduleWindowDays);
  final first = parseDayKey(ahead.from)!
      .subtract(const Duration(days: schedulePastDays));
  return (from: dayKey(first), to: ahead.to);
}

/// The earliest day the app shows of the schedule.
DateTime scheduleEarliestDay(DateTime today) =>
    DateTime.utc(today.year, today.month, today.day - schedulePastDays);

/// The entries of [userId] before [today], the latest day first, within a
/// day an extra shift after what the day has anyway. Rows the app cannot
/// read are left out.
List<ShiftDay> pastOwnShiftDays(
  List<Map<String, dynamic>> rows,
  DateTime today,
  int userId,
) {
  final own = [
    for (final (index, row) in rows.indexed)
      if (row.containsKey('date_key'))
        if (ShiftDay.fromRow(row) case final entry?)
          if (entry.userId == userId &&
              entry.daysFrom(today) < 0 &&
              entry.daysFrom(today) >= -schedulePastDays)
            (index, entry),
  ];
  own.sort((a, b) {
    final byDay = b.$2.day.compareTo(a.$2.day);
    if (byDay != 0) return byDay;
    final byKind = _extraLast(a.$2, b.$2);
    return byKind != 0 ? byKind : a.$1.compareTo(b.$1);
  });
  return _shiftsSay([for (final (_, entry) in own) entry]);
}
