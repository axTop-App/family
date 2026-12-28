import 'dart:convert';

/// Where the device keeps how the calendar shows what it shows.
const calendarDisplayKey = 'calendar_display';

/// How the calendar shows things, apart from what it shows: these take
/// nothing away and are no filter, as the web app's group "Darstellung".
class CalendarDisplay {
  const CalendarDisplay({this.scheduleBlocks = true, this.monthTitles = false});

  /// Whether a shift with times stands in the hours of the week and the
  /// day instead of among the whole days. On until somebody chose the
  /// chips, as in the web app.
  final bool scheduleBlocks;

  /// Whether the fields of the month name their appointments instead of
  /// marking them. Off until somebody asked for it, as in the web app.
  final bool monthTitles;

  CalendarDisplay copyWith({bool? scheduleBlocks, bool? monthTitles}) =>
      CalendarDisplay(
        scheduleBlocks: scheduleBlocks ?? this.scheduleBlocks,
        monthTitles: monthTitles ?? this.monthTitles,
      );

  String encode() => jsonEncode({
    'schedule_blocks': scheduleBlocks,
    'month_titles': monthTitles,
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
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CalendarDisplay &&
      other.scheduleBlocks == scheduleBlocks &&
      other.monthTitles == monthTitles;

  @override
  int get hashCode => Object.hash(scheduleBlocks, monthTitles);
}
