// The rhythms a kind of waste is collected in: as the server keeps them,
// and as the sheet of one holds it.

import 'dart:convert';

import '../areas/day_keys.dart';

/// The weekdays as the server writes them, Monday first.
const wasteWeekdayCodes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

/// How a rhythm repeats.
enum WasteRecurrence {
  /// Every so many weeks, on the weekdays chosen.
  weekly('weekly', 52),

  /// Every so many months, on one day of the month.
  monthDay('monthly_fixed_day', 24),

  /// Every so many months, on the n-th weekday of the month.
  monthWeekday('monthly_ordinal_weekday', 24);

  const WasteRecurrence(this.code, this.intervalMax);

  /// What the server calls it.
  final String code;

  /// The longest distance the server takes, in weeks or months.
  final int intervalMax;

  static WasteRecurrence? of(Object? code) {
    for (final kind in values) {
      if (kind.code == code) return kind;
    }
    return null;
  }
}

Set<int> _weekdaysOf(Object? value) {
  final codes = switch (value) {
    final String text => text.split(','),
    final List<Object?> list => list.whereType<String>().toList(),
    _ => const <String>[],
  };
  return {
    for (final code in codes)
      if (wasteWeekdayCodes.indexOf(code.trim()) case final index
          when index >= 0)
        index + 1,
  };
}

/// One rhythm as the server keeps it.
class WasteSchedule {
  const WasteSchedule({
    required this.id,
    required this.typeId,
    required this.kind,
    required this.anchor,
    this.interval = 1,
    this.weekdays = const {},
    this.monthDay,
    this.validUntil,
    this.active = true,
  });

  final int id;
  final int typeId;
  final WasteRecurrence kind;

  /// The first collection, from whose week or month the distance counts;
  /// UTC midnight.
  final DateTime anchor;

  /// Every how many weeks or months.
  final int interval;

  /// 1 for Monday to 7 for Sunday: the days of a weekly rhythm, the one
  /// day of [WasteRecurrence.monthWeekday].
  final Set<int> weekdays;

  /// The day of the month, or -1 for its last, in a
  /// [WasteRecurrence.monthDay]; which of its weekdays in the month, 1 to
  /// 4 or -1 for the last, in a [WasteRecurrence.monthWeekday].
  final int? monthDay;

  /// The last day a collection may fall on; `null` for no end.
  final DateTime? validUntil;

  /// Paused where `false`: it stands and brings no collections.
  final bool active;

  /// A row of `/waste/schedules`, or `null` for one the app cannot read.
  static WasteSchedule? fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final typeId = row['type_id'];
    final kind = WasteRecurrence.of(row['recurrence_kind']);
    final anchor = parseDayKey(row['anchor_date']);
    if (id is! int || typeId is! int || kind == null || anchor == null) {
      return null;
    }
    final interval = row['interval'];
    final monthDay = row['month_day'];
    final active = row['active'];
    return WasteSchedule(
      id: id,
      typeId: typeId,
      kind: kind,
      anchor: anchor,
      interval: interval is int && interval > 0 ? interval : 1,
      weekdays: _weekdaysOf(row['weekdays']),
      monthDay: monthDay is int ? monthDay : null,
      validUntil: parseDayKey(row['valid_until']),
      active: active == 1 || active == true,
    );
  }
}

/// All rhythms among [rows], the oldest first.
List<WasteSchedule> wasteSchedulesOf(List<Map<String, dynamic>> rows) =>
    [for (final row in rows) ?WasteSchedule.fromRow(row)]
      ..sort((a, b) => a.id.compareTo(b.id));

/// A rhythm as its sheet holds it. The day of the month and the weekday of
/// a monthly rhythm are not entered: they are those of the first
/// collection, which the server wants to be one of the rhythm's own days.
class WasteScheduleDraft {
  const WasteScheduleDraft({
    required this.kind,
    required this.anchor,
    this.interval = 1,
    this.weekdays = const {},
    this.last = false,
    this.validUntil,
    this.active = true,
  });

  /// What the sheet of [schedule] opens with.
  WasteScheduleDraft.of(WasteSchedule schedule)
    : kind = schedule.kind,
      anchor = schedule.anchor,
      interval = schedule.interval,
      weekdays = schedule.kind == WasteRecurrence.weekly
          ? schedule.weekdays
          : const {},
      last = schedule.kind != WasteRecurrence.weekly && schedule.monthDay == -1,
      validUntil = schedule.validUntil,
      active = schedule.active;

  /// What the sheet of a new rhythm opens with: every week, on the
  /// weekday of [today], from [today] on.
  WasteScheduleDraft.starting(DateTime today)
    : kind = WasteRecurrence.weekly,
      anchor = today,
      interval = 1,
      weekdays = {today.weekday},
      last = false,
      validUntil = null,
      active = true;

  final WasteRecurrence kind;

  /// The first collection; UTC midnight.
  final DateTime anchor;
  final int interval;

  /// The days of a weekly rhythm, 1 for Monday to 7.
  final Set<int> weekdays;

  /// Always on the last day, or the last such weekday, of the month;
  /// holds only where the first collection is on one.
  final bool last;
  final DateTime? validUntil;
  final bool active;

  int get _daysInMonth => DateTime.utc(anchor.year, anchor.month + 1, 0).day;

  /// Which of its weekdays in the month the first collection is: 1 to 5.
  int get ordinal => (anchor.day - 1) ~/ 7 + 1;

  /// The first collection is on the last day of its month.
  bool get onLastDay => anchor.day == _daysInMonth;

  /// The first collection is the last of its weekday in its month.
  bool get onLastWeekday => anchor.day + 7 > _daysInMonth;

  /// Whether "always on the last" is the person's to choose: a fifth
  /// weekday is the last whatever they choose.
  bool get lastOffered => switch (kind) {
    WasteRecurrence.weekly => false,
    WasteRecurrence.monthDay => onLastDay,
    WasteRecurrence.monthWeekday => onLastWeekday && ordinal <= 4,
  };

  /// What the server keeps as `month_day`.
  int? get monthDayValue => switch (kind) {
    WasteRecurrence.weekly => null,
    WasteRecurrence.monthDay => last && onLastDay ? -1 : anchor.day,
    WasteRecurrence.monthWeekday =>
      ordinal > 4 || (last && onLastWeekday) ? -1 : ordinal,
  };

  /// The weekdays the rhythm falls on.
  Set<int> get days => switch (kind) {
    WasteRecurrence.weekly => weekdays,
    WasteRecurrence.monthDay => const {},
    WasteRecurrence.monthWeekday => {anchor.weekday},
  };

  bool get weekdaysMissing =>
      kind == WasteRecurrence.weekly && weekdays.isEmpty;

  /// A day of the month some months do not have: the server collects on
  /// their last day then, earlier than the day chosen.
  bool get movesUpInShortMonths =>
      kind == WasteRecurrence.monthDay &&
      monthDayValue != -1 &&
      anchor.day > 28;

  /// The next [count] collections on or after [from], as the server
  /// reckons them: weeks count from the week of the first collection,
  /// months from its month, a day a month lacks is its last. Fewer where
  /// the rhythm ends before, none where it is switched off or incomplete.
  List<DateTime> upcoming(DateTime from, {int count = 3}) {
    if (!active || weekdaysMissing || interval < 1) return const [];
    final start = from.isBefore(anchor) ? anchor : from;
    final end = validUntil;
    final found = <DateTime>[];
    bool take(DateTime day) {
      if (end != null && day.isAfter(end)) return false;
      if (!day.isBefore(start)) found.add(day);
      return found.length < count;
    }

    switch (kind) {
      case WasteRecurrence.weekly:
        final monday = anchor.subtract(Duration(days: anchor.weekday - 1));
        // Far enough for [count] days of the widest interval, and no
        // further: a rhythm of long ago starts at the week of [start].
        final skipped =
            start.difference(monday).inDays ~/ (7 * interval) * interval;
        final days = weekdays.toList()..sort();
        for (
          var week = skipped;
          week < skipped + interval * (count + 2);
          week += interval
        ) {
          for (final weekday in days) {
            final day = DateTime.utc(
              monday.year,
              monday.month,
              monday.day + week * 7 + weekday - 1,
            );
            if (day.isBefore(anchor)) continue;
            if (!take(day)) return found;
          }
        }
      case WasteRecurrence.monthDay || WasteRecurrence.monthWeekday:
        final value = monthDayValue;
        final gone =
            (start.year - anchor.year) * 12 + start.month - anchor.month;
        final skipped = gone <= 0 ? 0 : gone ~/ interval * interval;
        for (
          var month = skipped;
          month < skipped + interval * (count + 2);
          month += interval
        ) {
          final last = DateTime.utc(anchor.year, anchor.month + month + 1, 0);
          final DateTime day;
          if (kind == WasteRecurrence.monthDay) {
            day = value == -1 || anchor.day > last.day
                ? last
                : DateTime.utc(last.year, last.month, anchor.day);
          } else if (value == -1) {
            day = last.subtract(
              Duration(days: (last.weekday - anchor.weekday) % 7),
            );
          } else {
            final first = DateTime.utc(last.year, last.month);
            final offset = (anchor.weekday - first.weekday) % 7;
            day = DateTime.utc(
              last.year,
              last.month,
              1 + offset + ((value ?? 1) - 1) * 7,
            );
          }
          if (!take(day)) return found;
        }
    }
    return found;
  }

  bool get endsBeforeStart => validUntil?.isBefore(anchor) ?? false;

  /// All the server keeps of the rhythm besides its kind of waste.
  Map<String, dynamic> get fields {
    final codes = [
      for (final day in days.toList()..sort()) wasteWeekdayCodes[day - 1],
    ];
    return {
      'recurrence_kind': kind.code,
      'anchor_date': dayKey(anchor),
      'interval': interval,
      'weekdays': kind == WasteRecurrence.monthDay ? null : codes,
      'month_day': monthDayValue,
      'valid_until': validUntil == null ? null : dayKey(validUntil!),
      'active': active,
    };
  }

  /// The fields that differ from those of [before], the draft the sheet
  /// opened with.
  Map<String, dynamic> changesOver(WasteScheduleDraft before) {
    final held = before.fields;
    return {
      for (final field in fields.entries)
        if (jsonEncode(field.value) != jsonEncode(held[field.key]))
          field.key: field.value,
    };
  }

  /// Tells two contents apart: the same one sent again is the same try.
  String get print => jsonEncode(fields);

  /// The draft with another way of repeating: the distance stays within
  /// what that way allows, and a weekly rhythm without a day takes the
  /// weekday of the first collection.
  WasteScheduleDraft withKind(WasteRecurrence kind) => WasteScheduleDraft(
    kind: kind,
    anchor: anchor,
    interval: interval > kind.intervalMax ? kind.intervalMax : interval,
    weekdays: kind == WasteRecurrence.weekly && weekdays.isEmpty
        ? {anchor.weekday}
        : weekdays,
    validUntil: validUntil,
    active: active,
  );

  WasteScheduleDraft copyWith({
    DateTime? anchor,
    int? interval,
    Set<int>? weekdays,
    bool? last,
    DateTime? Function()? validUntil,
    bool? active,
  }) => WasteScheduleDraft(
    kind: kind,
    anchor: anchor ?? this.anchor,
    interval: interval ?? this.interval,
    weekdays: weekdays ?? this.weekdays,
    // Another first collection may be on no last day.
    last: last ?? (anchor == null && this.last),
    validUntil: validUntil == null ? this.validUntil : validUntil(),
    active: active ?? this.active,
  );
}
