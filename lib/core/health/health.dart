// Medications and measurements of the health area as the device shows
// them: rows of the server read into medications with their plan and their
// doses, what is to be taken on a day, measurements by kind, and what the
// account may do.
//
// Every time in here is wall-clock time of the household, as the server
// keeps it: a `DateTime` marked as UTC that carries what the clock shows.

import '../areas/day_keys.dart';

/// The name of the area, on the server and in the rows on the device.
const healthArea = 'health';

/// How many days of doses the device holds: more than the longest time the
/// server lets a medication ask for between two doses taken when needed
/// (28 days), so that the wait still shows.
const healthDoseDays = 29;

/// How many days of measurements the device holds.
const healthVitalDays = 90;

const vitalNoteMax = 5000;

/// The id of the row that names whom the account cares for.
const _careRowId = 'care';

/// What tells one row of the area apart: whom the account cares for, a
/// measurement or a medication.
String? healthRowId(Map<String, dynamic> row) {
  if (row['care'] is List) return _careRowId;
  final id = row['id'];
  if (id is! int) return null;
  if (row.containsKey('measured_at')) return 'vital:$id';
  return row.containsKey('name') ? 'medication:$id' : null;
}

String medicationRowId(int id) => 'medication:$id';
String vitalRowId(int id) => 'vital:$id';

/// The row that keeps whom the account cares for, from the ids the server
/// lists.
Map<String, dynamic> careRow(Object? ids) => {
  'care': [if (ids is List) ...ids.whereType<int>()],
};

/// The persons the account cares for, by their ids.
Set<int> caredFor(List<Map<String, dynamic>> rows) => {
  for (final row in rows)
    if (row['care'] case final List ids) ...ids.whereType<int>(),
};

/// A time as the server writes it (`2026-11-28T08:00`, with or without
/// seconds, or only a day), as the wall clock shows it; `null` for none.
DateTime? parseWallTime(Object? text) {
  if (text is! String) return null;
  final match = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2}))?)?',
  ).firstMatch(text);
  if (match == null) return null;
  int part(int group) => int.parse(match[group] ?? '0');
  return DateTime.utc(part(1), part(2), part(3), part(4), part(5), part(6));
}

/// [time] as the server wants it written, to the minute.
String wallTimeText(DateTime time) =>
    '${dayKey(time)}T${_two(time.hour)}:${_two(time.minute)}';

String _two(int value) => value.toString().padLeft(2, '0');

DateTime _dayOf(DateTime time) => DateTime.utc(time.year, time.month, time.day);

String? _text(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

bool _flag(Object? value) => value == true || value == 1;
num? _number(Object? value) => value is num ? value : null;

/// One entry of the plan of a medication: a time of day, on some days.
class DoseSchedule {
  const DoseSchedule({
    required this.id,
    required this.hour,
    required this.minute,
    this.daysMask,
    this.doseQty,
    this.startDate,
    this.endDate,
    this.active = true,
  });

  final int id;
  final int hour;
  final int minute;

  /// The days of the week it holds on, Monday as bit 0; `null` for every
  /// day.
  final int? daysMask;
  final num? doseQty;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool active;

  /// Whether a dose is due on [day].
  bool holdsOn(DateTime day) {
    if (!active) return false;
    final mask = daysMask;
    if (mask != null && (mask >> (day.weekday - 1)) & 1 == 0) return false;
    final start = startDate;
    final end = endDate;
    if (start != null && day.isBefore(start)) return false;
    return end == null || !day.isAfter(end);
  }

  static DoseSchedule? _of(Object? entry) {
    if (entry is! Map) return null;
    final id = entry['id'];
    final time = RegExp(r'^(\d{1,2}):(\d{2})')
        .firstMatch('${entry['time_of_day']}');
    if (id is! int || time == null) return null;
    final mask = entry['days_mask'];
    return DoseSchedule(
      id: id,
      hour: int.parse(time[1]!),
      minute: int.parse(time[2]!),
      daysMask: mask is int ? mask : null,
      doseQty: _number(entry['dose_qty']),
      startDate: parseDayKey(entry['start_date']),
      endDate: parseDayKey(entry['end_date']),
      active: entry['active'] == null || _flag(entry['active']),
    );
  }
}

/// What the server holds of one dose: taken, skipped or still open.
class DoseLog {
  const DoseLog({
    required this.id,
    required this.status,
    this.scheduleId,
    this.scheduledAt,
    this.takenAt,
    this.filedAt,
    this.doseQty,
    this.note,
  });

  final int id;

  /// `taken`, `skipped` or `pending`.
  final String status;

  /// `null` for a dose outside the plan.
  final int? scheduleId;
  final DateTime? scheduledAt;
  final DateTime? takenAt;

  /// When the server filed the entry. Unlike the other times this one is
  /// an instant, not what the clock of the household showed.
  final DateTime? filedAt;
  final num? doseQty;
  final String? note;

  bool get taken => status == 'taken';
  bool get skipped => status == 'skipped';

  /// Where the entry stands in time: when the dose was taken, else when
  /// it was due, else when it was filed.
  DateTime? get at => takenAt ?? scheduledAt ?? filedAt;

  static DoseLog? _of(Object? entry) {
    if (entry is! Map) return null;
    final id = entry['id'];
    if (id is! int) return null;
    final schedule = entry['schedule_id'];
    return DoseLog(
      id: id,
      status: _text(entry['status']) ?? 'pending',
      scheduleId: schedule is int ? schedule : null,
      scheduledAt: parseWallTime(entry['scheduled_at']),
      takenAt: parseWallTime(entry['taken_at']),
      filedAt: parseWallTime(entry['created_at']),
      doseQty: _number(entry['dose_qty']),
      note: _text(entry['note']),
    );
  }
}

class Medication {
  const Medication({
    required this.id,
    required this.name,
    this.userId,
    this.active = true,
    this.dosageText,
    this.form,
    this.visibility,
    this.prn = false,
    this.stockQty,
    this.stockUnit,
    this.refillThreshold,
    this.note,
    this.minIntervalHours,
    this.prnDoseQty,
    this.endDate,
    this.schedules = const [],
    this.logs = const [],
  });

  final int id;

  /// Whose it is.
  final int? userId;
  final String name;

  /// Whether it is taken at present. One that is not stands among all
  /// medications and nowhere else.
  final bool active;

  /// How much one dose is, in words: "400 mg".
  final String? dosageText;

  /// What it comes as: "Tablette".
  final String? form;

  /// Who sees it: `private` or `family`.
  final String? visibility;

  /// Taken when needed, without a plan.
  final bool prn;
  final num? stockQty;
  final String? stockUnit;

  /// At how much stock it is time to buy more.
  final num? refillThreshold;
  final String? note;

  /// How long to wait between two doses taken when needed.
  final num? minIntervalHours;
  final num? prnDoseQty;

  /// The last day it is taken; `null` without an end, and from a server
  /// that knows none.
  final DateTime? endDate;
  final List<DoseSchedule> schedules;

  /// What the server holds of the doses of the last days.
  final List<DoseLog> logs;

  /// Whether its last day lies before the day of [at]. Independent of
  /// [active], which stays what the person set.
  bool endedOn(DateTime at) {
    final end = endDate;
    return end != null && _dayOf(at).isAfter(end);
  }

  /// Whether it is taken on the day of [at]: asked wherever something is
  /// offered for that day.
  bool currentOn(DateTime at) => active && !endedOn(at);

  /// Whether [schedule], one of its own, asks for a dose on [day]. The
  /// earlier of the two ends counts.
  bool plannedOn(DoseSchedule schedule, DateTime day) =>
      currentOn(day) && schedule.holdsOn(day);

  /// Whether it is time to buy more.
  bool get stockLow {
    final stock = stockQty;
    final threshold = refillThreshold;
    return stock != null && threshold != null && stock <= threshold;
  }

  /// A row of `/health/medications`, or `null` for one the app cannot read.
  static Medication? fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final name = _text(row['name']);
    if (id is! int || name == null || row.containsKey('measured_at')) {
      return null;
    }
    final user = row['user_id'];
    final schedules = row['schedules'];
    final logs = row['logs'];
    return Medication(
      id: id,
      userId: user is int ? user : null,
      name: name,
      active: row['active'] == null || _flag(row['active']),
      dosageText: _text(row['dosage_text']),
      form: _text(row['form']),
      visibility: _text(row['visibility']),
      prn: _flag(row['prn']),
      stockQty: _number(row['stock_qty']),
      stockUnit: _text(row['stock_unit']),
      refillThreshold: _number(row['refill_threshold']),
      note: _text(row['note']),
      minIntervalHours: _number(row['min_interval_hours']),
      prnDoseQty: _number(row['prn_dose_qty']),
      endDate: parseDayKey(row['end_date']),
      schedules: [
        if (schedules is List)
          for (final entry in schedules) ?DoseSchedule._of(entry),
      ]..sort((a, b) => (a.hour * 60 + a.minute) - (b.hour * 60 + b.minute)),
      logs: [
        if (logs is List)
          for (final entry in logs) ?DoseLog._of(entry),
      ],
    );
  }
}

/// The medications among [rows], those switched on first, by name.
List<Medication> medicationsOf(List<Map<String, dynamic>> rows) =>
    [for (final row in rows) ?Medication.fromRow(row)]..sort((a, b) {
      if (a.active != b.active) return a.active ? -1 : 1;
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });

/// [medications] with those taken on the day of [now] first, otherwise in
/// their order: one that has ended stands with the ones switched off.
List<Medication> currentFirst(List<Medication> medications, DateTime now) => [
  for (final medication in medications)
    if (medication.currentOn(now)) medication,
  for (final medication in medications)
    if (!medication.currentOn(now)) medication,
];

enum DoseState { open, overdue, taken, skipped }

/// One dose of the plan on one day.
class Dose {
  const Dose({
    required this.medication,
    required this.schedule,
    required this.at,
    required this.state,
    this.log,
  });

  final Medication medication;
  final DoseSchedule schedule;

  /// When it is due.
  final DateTime at;
  final DoseState state;

  /// What the server holds of it; `null` where it holds nothing yet.
  final DoseLog? log;
}

/// The doses the plans of [medications] ask for on the day of [now], by
/// time and then by name, each with how it stands at [now]. A medication
/// taken when needed has doses as well where it carries a plan: the server
/// files and reminds of them like of any other. One that is not taken at
/// present, or has ended, has none.
List<Dose> dosesOn(List<Medication> medications, DateTime now) {
  final day = _dayOf(now);
  final doses = <Dose>[];
  for (final medication in medications) {
    for (final schedule in medication.schedules) {
      if (!medication.plannedOn(schedule, day)) continue;
      final at = DateTime.utc(
        day.year,
        day.month,
        day.day,
        schedule.hour,
        schedule.minute,
      );
      DoseLog? log;
      for (final held in medication.logs) {
        if (held.scheduleId == schedule.id && held.scheduledAt == at) {
          log = held;
        }
      }
      doses.add(
        Dose(
          medication: medication,
          schedule: schedule,
          at: at,
          log: log,
          state: log != null && log.taken
              ? DoseState.taken
              : log != null && log.skipped
              ? DoseState.skipped
              : at.isBefore(now)
              ? DoseState.overdue
              : DoseState.open,
        ),
      );
    }
  }
  return doses..sort((a, b) {
    final byTime = a.at.compareTo(b.at);
    if (byTime != 0) return byTime;
    return a.medication.name.toLowerCase().compareTo(
      b.medication.name.toLowerCase(),
    );
  });
}

/// How much of [medication] is usually taken at once, where that is plain:
/// the amount of a dose taken when needed, else the one amount all times
/// of its plan share.
num? usualDoseOf(Medication medication) {
  if (medication.prn && medication.prnDoseQty != null) {
    return medication.prnDoseQty;
  }
  final amounts = {
    for (final schedule in medication.schedules)
      if (schedule.active) schedule.doseQty,
  };
  return amounts.length == 1 ? amounts.single : null;
}

/// One entry of what was taken, skipped or is still open, with the
/// medication it belongs to.
typedef FiledDose = ({Medication medication, DoseLog log});

/// What the device holds of the doses of [medications], the latest first.
List<FiledDose> doseHistory(List<Medication> medications) =>
    [
      for (final medication in medications)
        for (final log in medication.logs) (medication: medication, log: log),
    ]..sort((a, b) {
      final first = a.log.at;
      final second = b.log.at;
      if (first != null && second != null) {
        final byTime = second.compareTo(first);
        if (byTime != 0) return byTime;
      } else if (first != second) {
        // What stands nowhere in time comes last.
        return first == null ? 1 : -1;
      }
      return b.log.id.compareTo(a.log.id);
    });

/// How a medication taken when needed stands: what was taken today, the
/// latest last, and from when the next dose is possible (`null` where it is
/// now, or no interval is set).
({List<DoseLog> today, DateTime? nextFrom}) prnState(
  Medication medication,
  DateTime now,
) {
  final day = _dayOf(now);
  final taken = [
    for (final log in medication.logs)
      if (log.scheduleId == null && log.taken && log.takenAt != null) log,
  ]..sort((a, b) => a.takenAt!.compareTo(b.takenAt!));
  final hours = medication.minIntervalHours;
  DateTime? next;
  if (hours != null && taken.isNotEmpty) {
    final from = taken.last.takenAt!.add(
      Duration(minutes: (hours * 60).round()),
    );
    if (from.isAfter(now)) next = from;
  }
  return (
    today: [
      for (final log in taken)
        if (_dayOf(log.takenAt!) == day) log,
    ],
    nextFrom: next,
  );
}

/// The plan of a medication in parts: the times that share the same days.
/// `daysMask` is `null` for every day.
List<({int? daysMask, List<DoseSchedule> times})> planOf(
  Medication medication,
) {
  final byDays = <int?, List<DoseSchedule>>{};
  for (final schedule in medication.schedules) {
    if (!schedule.active) continue;
    final mask = schedule.daysMask == 127 ? null : schedule.daysMask;
    byDays.putIfAbsent(mask, () => []).add(schedule);
  }
  return [
    for (final entry in byDays.entries)
      (daysMask: entry.key, times: entry.value),
  ];
}

class Vital {
  const Vital({
    required this.id,
    required this.type,
    required this.measuredAt,
    this.userId,
    this.value,
    this.value2,
    this.value3,
    this.unit,
    this.note,
    this.visibility = 'private',
  });

  final int id;

  /// Whose it is.
  final int? userId;

  /// Who may see it: `private` or `family`.
  final String visibility;

  /// What was measured: `bp`, `weight`, `temp` and so on.
  final String type;
  final DateTime measuredAt;
  final num? value;

  /// Blood pressure: the diastolic value.
  final num? value2;

  /// Blood pressure: the pulse.
  final num? value3;
  final String? unit;
  final String? note;

  /// A row of `/health/vitals`, or `null` for one the app cannot read.
  static Vital? fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final type = _text(row['type']);
    final at = parseWallTime(row['measured_at']);
    if (id is! int || type == null || at == null) return null;
    final user = row['user_id'];
    return Vital(
      id: id,
      userId: user is int ? user : null,
      type: type,
      measuredAt: at,
      value: _number(row['value_num']),
      value2: _number(row['value_num2']),
      value3: _number(row['value_num3']),
      unit: _text(row['unit']),
      note: _text(row['note']),
      visibility: row['visibility'] == 'family' ? 'family' : 'private',
    );
  }
}

/// The kinds of measurement the app knows, in the order it shows them.
const vitalTypes = [
  'bp',
  'weight',
  'temp',
  'glucose',
  'spo2',
  'height',
  'head_circumference',
  'sleep',
  'mood',
];

/// The kinds the app lets a person enter, in the order the sheet offers
/// them.
const enteredVitalTypes = [
  'weight',
  'bp',
  'temp',
  'glucose',
  'spo2',
  'height',
  'head_circumference',
  'sleep',
  'mood',
];

/// The measurements among [rows], the latest first.
List<Vital> vitalsOf(List<Map<String, dynamic>> rows) =>
    [for (final row in rows) ?Vital.fromRow(row)]..sort((a, b) {
      final byTime = b.measuredAt.compareTo(a.measuredAt);
      return byTime != 0 ? byTime : b.id.compareTo(a.id);
    });

/// [vitals] by kind, the known kinds first in their order, each with the
/// latest measurement first.
List<({String type, List<Vital> vitals})> vitalGroups(List<Vital> vitals) {
  final byType = <String, List<Vital>>{};
  for (final vital in vitals) {
    byType.putIfAbsent(vital.type, () => []).add(vital);
  }
  final unknown = byType.keys.where((t) => !vitalTypes.contains(t)).toList()
    ..sort();
  return [
    for (final type in [...vitalTypes, ...unknown])
      if (byType[type] case final own?) (type: type, vitals: own),
  ];
}

/// The units the app offers for a kind, the usual one first, each with the
/// range of what can be. Where the server draws a line it is the server's;
/// for length and sleep, which it does not check, it is "more than
/// nothing".
const _ranges = <String, Map<String, (num, num)>>{
  'weight': {'kg': (0.2, 700), 'lb': (0.4, 1550)},
  'temp': {'°C': (10, 46), '°F': (50, 115)},
  'glucose': {'mg/dL': (10, 2000), 'mmol/L': (0.5, 111)},
  'spo2': {'%': (1, 100)},
  'bp': {'mmHg': (40, 300)},
  'height': {
    'cm': (_aboveNothing, double.infinity),
    'in': (_aboveNothing, double.infinity),
  },
  'head_circumference': {
    'cm': (_aboveNothing, double.infinity),
    'in': (_aboveNothing, double.infinity),
  },
  'sleep': {'h': (_aboveNothing, 24)},
};

/// The smallest amount that counts as more than nothing: half a minute of
/// sleep, a hundredth of a centimetre.
const _aboveNothing = 0.008;

const _diastolic = (20, 200);
const _pulse = (20, 300);

/// What the web app calls usual, per kind and unit (`VITAL_SOFT_RANGES`):
/// a value outside can be, and is saved, but is worth a second look.
const _usual = <String, Map<String, (num, num)>>{
  'weight': {'kg': (2, 250), 'lb': (4.5, 550)},
  'temp': {'°C': (35, 41), '°F': (95, 105.8)},
  'glucose': {'mg/dL': (50, 350), 'mmol/L': (2.8, 19.4)},
  'spo2': {'%': (88, 100)},
  'bp': {'mmHg': (70, 220)},
};
const _usualDiastolic = (40, 130);
const _usualPulse = (40, 180);

/// The steps the mood is told in, the worst first.
const moodLevels = [1, 2, 3, 4, 5];

/// The units a person can choose from for [type]; none for a kind that is
/// told without one.
List<String> vitalUnits(String type) =>
    _ranges[type]?.keys.toList() ?? const <String>[];

/// [unit] as one of [units] writes it: whatever its case, and `lbs`, as
/// other apps write pounds, as `lb`. `null` where it is none of them.
String? knownVitalUnit(List<String> units, String? unit) {
  final text = unit?.trim().toLowerCase();
  if (text == null || text.isEmpty) return null;
  final wanted = text == 'lbs' ? 'lb' : text;
  for (final known in units) {
    if (known.toLowerCase() == wanted) return known;
  }
  return null;
}

/// The unit a new measurement of [type] takes: the one of the person's
/// latest of that kind where the app knows it, else the usual one. [own]
/// are the person's measurements, the latest first.
String vitalUnitFor(String type, List<Vital> own) {
  final units = vitalUnits(type);
  for (final vital in own) {
    if (vital.type != type) continue;
    if (knownVitalUnit(units, vital.unit) case final unit?) return unit;
  }
  return units.isEmpty ? '' : units.first;
}

/// The step of the mood a measurement stands for: the nearest of the five.
int moodLevel(num value) {
  final step = value.round();
  return step < moodLevels.first
      ? moodLevels.first
      : (step > moodLevels.last ? moodLevels.last : step);
}

/// Sleep in whole hours and minutes.
({int hours, int minutes}) sleepParts(num hours) {
  final minutes = (hours * 60).round();
  return (hours: minutes ~/ 60, minutes: minutes % 60);
}

enum VitalFault { missing, notANumber, outOfRange, bpOrder, noteTooLong }

/// What is unusual about a measurement that can be.
enum VitalUnusual { low, high }

/// What the sheet holds of a measurement, a new one or one that is
/// changed.
class VitalDraft {
  const VitalDraft({
    required this.type,
    required this.unit,
    required this.measuredAt,
    this.value = '',
    this.value2 = '',
    this.value3 = '',
    this.note = '',
    this.userId,
    this.visibility,
  });

  /// What the sheet shows of [vital].
  factory VitalDraft.of(Vital vital) {
    String text(num? number) {
      if (number == null) return '';
      return number == number.roundToDouble()
          ? number.round().toString()
          : number.toString();
    }

    final first = vital.value;
    final sleep = vital.type == 'sleep' && first != null
        ? sleepParts(first)
        : null;
    return VitalDraft(
      type: vital.type,
      unit: vital.unit ?? '',
      measuredAt: vital.measuredAt,
      value: sleep != null
          ? '${sleep.hours}'
          : vital.type == 'mood' && first != null
          ? '${moodLevel(first)}'
          : text(first),
      value2: sleep != null
          ? (sleep.minutes == 0 ? '' : '${sleep.minutes}')
          : text(vital.value2),
      value3: text(vital.value3),
      note: vital.note ?? '',
      visibility: vital.visibility,
    );
  }

  final String type;

  /// Empty for a kind that is told without one.
  final String unit;
  final DateTime measuredAt;

  /// As typed, with a comma or a point. Sleep: the hours. Mood: its step.
  final String value;

  /// Blood pressure: the diastolic value. Sleep: the minutes, which may
  /// stay empty.
  final String value2;

  /// Blood pressure: the pulse; may stay empty.
  final String value3;
  final String note;

  /// Whose a new measurement is; `null` for the person who is signed in.
  final int? userId;

  /// Who may see it: `private` or `family`. `null` leaves it to the server:
  /// a new measurement takes what its owner set for the kind, one that is
  /// changed stays as it is.
  final String? visibility;

  static num? _parse(String text) =>
      num.tryParse(text.trim().replaceAll(',', '.'));

  bool get _isBp => type == 'bp';
  bool get _isSleep => type == 'sleep';
  bool get _isMood => type == 'mood';

  /// Sleep in hours, from the hours and minutes that were typed.
  num? get _sleep {
    final hours = _parse(value);
    final minutes = value2.trim().isEmpty ? 0 : _parse(value2);
    if (hours == null || minutes == null) return null;
    return ((hours + minutes / 60) * 10000).round() / 10000;
  }

  /// Why the draft cannot be sent, or `null`. The limits are the server's
  /// where it has some.
  VitalFault? get fault {
    final typed = [value, if (_isBp) value2];
    if (typed.any((text) => text.trim().isEmpty)) return VitalFault.missing;
    final first = _parse(value);
    final second = value2.trim().isEmpty ? null : _parse(value2);
    final third = value3.trim().isEmpty ? null : _parse(value3);
    if (first == null ||
        (value2.trim().isNotEmpty && second == null && (_isBp || _isSleep)) ||
        (_isBp && value3.trim().isNotEmpty && third == null)) {
      return VitalFault.notANumber;
    }
    bool within(num value, (num, num) range) =>
        value >= range.$1 && value <= range.$2;
    if (_isMood) {
      if (first != first.roundToDouble() ||
          !within(first, (moodLevels.first, moodLevels.last))) {
        return VitalFault.outOfRange;
      }
    } else if (_isSleep) {
      // Hours and minutes as a clock tells them.
      if (first < 0 || (second != null && !within(second, (0, 59)))) {
        return VitalFault.outOfRange;
      }
      final range = _ranges[type]?[unit];
      if (range != null && !within(_sleep!, range)) {
        return VitalFault.outOfRange;
      }
    } else {
      final range = _ranges[type]?[unit];
      if (range != null && !within(first, range)) {
        return VitalFault.outOfRange;
      }
    }
    if (_isBp) {
      if (!within(second!, _diastolic)) return VitalFault.outOfRange;
      if (third != null && !within(third, _pulse)) {
        return VitalFault.outOfRange;
      }
      if (first <= second) return VitalFault.bpOrder;
    }
    if (note.trim().length > vitalNoteMax) return VitalFault.noteTooLong;
    return null;
  }

  /// What is unusual about the measurement though it can be: the first of
  /// its values outside what the web app calls usual, in its order (blood
  /// pressure: systolic, diastolic, pulse). `null` where nothing is, and
  /// for as long as the draft cannot be sent.
  VitalUnusual? get unusual {
    if (fault != null) return null;
    VitalUnusual? of(num? value, (num, num)? range) =>
        value == null || range == null
        ? null
        : value < range.$1
        ? VitalUnusual.low
        : (value > range.$2 ? VitalUnusual.high : null);
    final range = _usual[type]?[unit];
    final first = of(_parse(value), range);
    if (!_isBp) return first;
    return first ??
        of(_parse(value2), range == null ? null : _usualDiastolic) ??
        of(value3.trim().isEmpty ? null : _parse(value3), _usualPulse);
  }

  /// Whether this draft tells the same measurement as [other]: kind, unit
  /// and values, whatever the time, the note and who may see it.
  bool measuresLike(VitalDraft other) {
    final now = _fields;
    final was = other._fields;
    return type == other.type &&
        const [
          'value_num',
          'value_num2',
          'value_num3',
          'unit',
        ].every((key) => now[key] == was[key]);
  }

  /// What a measurement holds as this draft says it: every field, `null`
  /// for what it does not have.
  Map<String, dynamic> get _fields => {
    'measured_at': wallTimeText(measuredAt),
    'value_num': _isSleep ? _sleep : _parse(value),
    'value_num2': _isBp ? _parse(value2) : null,
    'value_num3': _isBp && value3.trim().isNotEmpty ? _parse(value3) : null,
    'unit': unit.isEmpty || _isMood ? null : unit,
    'note': note.trim().isEmpty ? null : note.trim(),
    'visibility': visibility,
  };

  /// What the server is sent for a new measurement.
  Map<String, dynamic> toBody() => {
    'type': type,
    for (final MapEntry(:key, :value) in _fields.entries) key: ?value,
    'user_id': ?userId,
  };
}

/// What the server gets for a measurement the sheet showed as [before] and
/// now holds as [draft]: only what the person changed. A pulse that was
/// emptied goes as `null`, a note as an empty text; who may see it is only
/// sent where it was chosen.
Map<String, dynamic> vitalPatchBody(VitalDraft draft, VitalDraft before) {
  final now = draft._fields;
  final was = before._fields;
  return {
    for (final MapEntry(:key, :value) in now.entries)
      if (value != was[key] && !(key == 'visibility' && value == null))
        key: key == 'note' ? value ?? '' : value,
  };
}

/// Whether the account may write what belongs to the person [owner]: its
/// own and that of persons it cares for. The server decides; this only
/// says what is worth offering.
bool mayWriteHealthOf(
  int? owner, {
  required int? userId,
  required String access,
  required Set<int> cared,
}) =>
    access == 'write' &&
    owner != null &&
    (owner == userId || cared.contains(owner));
