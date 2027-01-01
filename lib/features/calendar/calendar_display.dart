import 'dart:convert';

/// Where the device keeps how the calendar shows what it shows.
const calendarDisplayKey = 'calendar_display';

/// The forms of the week: the hours with the appointments in their time, a
/// block for each day, or the days with a column for each person, as the
/// web app's views "week", "blocks" and "people".
enum WeekForm { hours, blocks, people }

/// How the calendar shows things, apart from what it shows: these take
/// nothing away and are no filter, as the web app's group "Darstellung".
class CalendarDisplay {
  const CalendarDisplay({
    this.scheduleBlocks = true,
    this.monthTitles = false,
    this.weekForm = WeekForm.hours,
  });

  /// Whether a shift with times stands in the hours of the week and the
  /// day instead of among the whole days. On until somebody chose the
  /// chips, as in the web app.
  final bool scheduleBlocks;

  /// Whether the fields of the month name their appointments instead of
  /// marking them. Off until somebody asked for it, as in the web app.
  final bool monthTitles;

  /// Which form the week was last shown in.
  final WeekForm weekForm;

  CalendarDisplay copyWith({
    bool? scheduleBlocks,
    bool? monthTitles,
    WeekForm? weekForm,
  }) => CalendarDisplay(
    scheduleBlocks: scheduleBlocks ?? this.scheduleBlocks,
    monthTitles: monthTitles ?? this.monthTitles,
    weekForm: weekForm ?? this.weekForm,
  );

  String encode() => jsonEncode({
    'schedule_blocks': scheduleBlocks,
    'month_titles': monthTitles,
    'week_form': weekForm.name,
  });

  /// What was kept as [stored]; what it does not name keeps its default.
  static CalendarDisplay decode(String? stored) {
    if (stored == null) return const CalendarDisplay();
    Object? data;
    try {
      data = jsonDecode(stored);
    } on FormatException {
      return const CalendarDisplay();
    }
    if (data is! Map<String, dynamic>) return const CalendarDisplay();
    final map = data;
    bool? flag(String key) => map[key] is bool ? map[key] as bool : null;
    return const CalendarDisplay().copyWith(
      scheduleBlocks: flag('schedule_blocks'),
      monthTitles: flag('month_titles'),
      weekForm: WeekForm.values
          .where((form) => form.name == map['week_form'])
          .firstOrNull,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CalendarDisplay &&
      other.scheduleBlocks == scheduleBlocks &&
      other.monthTitles == monthTitles &&
      other.weekForm == weekForm;

  @override
  int get hashCode => Object.hash(scheduleBlocks, monthTitles, weekForm);
}
