// The public holidays and the school holidays the household has chosen to
// show, as `/calendar/holidays` names them.

import 'dart:convert';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/day_keys.dart';

/// What the ids of the rows of holidays start with, among the other rows
/// of an area.
const holidayRowPrefix = 'holiday:';

/// Whether [id] is the id of a row of a holiday.
bool isHolidayRowId(String id) => id.startsWith(holidayRowPrefix);

/// What tells one holiday apart, or `null` where [row] is none. The
/// number the server gives is none: it changes whenever the server fetches
/// its holidays anew.
String? holidayRowId(Map<String, dynamic> row) {
  final type = row['type'];
  final start = row['start_date'];
  final end = row['end_date'];
  if (type is! String || start is! String || end is! String) return null;
  return '$holidayRowPrefix$type|$start|$end|${row['name']}';
}

/// A holiday as the device keeps it: without the number of the server, so
/// one that did not change is not written again.
Map<String, dynamic> holidayRow(Map<String, dynamic> row) =>
    {...row}..remove('id');

/// A public holiday, or school holidays that may last for weeks.
class Holiday {
  const Holiday({
    required this.name,
    required this.first,
    required this.last,
    this.school = false,
    this.color,
  });

  final String name;

  /// The first and the last day, as UTC midnight.
  final DateTime first;
  final DateTime last;

  /// School holidays; a public holiday where `false`.
  final bool school;

  /// `#RRGGBB`, what the household chose for holidays of this kind.
  final String? color;

  /// A row of `/calendar/holidays`, or `null` for one the app cannot read.
  static Holiday? fromRow(Map<String, dynamic> row) {
    if (holidayRowId(row) == null) return null;
    final first = parseDayKey(row['start_date']);
    final last = parseDayKey(row['end_date']);
    final name = row['name'];
    if (first == null || last == null || last.isBefore(first)) return null;
    if (name is! String || name.trim().isEmpty) return null;
    final color = row['color'];
    return Holiday(
      name: name.trim(),
      first: first,
      last: last,
      school: row['type'] == 'school',
      color: color is String ? color : null,
    );
  }

  /// Whether [day] is one of its days.
  bool covers(DateTime day) => !day.isBefore(first) && !day.isAfter(last);
}

/// The holidays among [rows], as the server ordered them.
List<Holiday> holidaysOf(List<Map<String, dynamic>> rows) => [
  for (final row in rows) ?Holiday.fromRow(row),
];

/// What of [all] falls on [day]: the public holidays before the school
/// holidays, each kind as the server ordered it.
List<Holiday> holidaysOn(List<Holiday> all, DateTime day) {
  final key = DateTime.utc(day.year, day.month, day.day);
  return [
    for (final holiday in all)
      if (!holiday.school && holiday.covers(key)) holiday,
    for (final holiday in all)
      if (holiday.school && holiday.covers(key)) holiday,
  ];
}

/// Reads the holidays that reach into the days from [from] to [to]
/// (`YYYY-MM-DD`), each without the number of the server. They belong to
/// the calendar: an account without it is told none. `null` where they
/// could not be read, so what the device holds of them is to stay.
Future<List<Map<String, dynamic>>?> readHolidayRows(
  ApiClient api,
  String from,
  String to,
) async {
  try {
    final answer = await api.get(
      '/calendar/holidays',
      query: {'from': from, 'to': to},
    );
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! List) return null;
    return [
      for (final row in data.whereType<Map<String, dynamic>>()) holidayRow(row),
    ];
  } on ApiException catch (error) {
    if (error.kind == ApiErrorKind.unauthorized) rethrow;
    return error.kind == ApiErrorKind.forbidden ? const [] : null;
  }
}

/// The holidays the device keeps for the calendar, from what
/// [readHolidayRows] gave as JSON; none where nothing is kept.
List<Holiday> holidaysOfStored(String? json) {
  if (json == null) return const [];
  try {
    final rows = jsonDecode(json);
    if (rows is! List) return const [];
    return holidaysOf(rows.whereType<Map<String, dynamic>>().toList());
  } on FormatException {
    return const [];
  }
}
