// Searching the appointments as the web app does: the server looks through
// titles, descriptions and places, also for parts of words, without a date.

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../db/database.dart';
import 'calendar_reader.dart';

/// The web app asks from this many characters on.
const calendarSearchMin = 2;

/// What a search found: the appointments in the order of the server, a
/// series at its next occurrence from today, and how many there are in all.
class FoundEvents {
  const FoundEvents(this.rows, this.total);

  final List<CalendarEventRow> rows;

  /// More than [rows] where the server stopped at its limit.
  final int total;

  bool get capped => total > rows.length;
}

/// Asks `GET /calendar/search` for [term].
Future<FoundEvents> searchEvents(ApiClient api, String term) async {
  final answer = await api.get('/calendar/search', query: {'q': term});
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! List) throw const ApiException(ApiErrorKind.protocol);
  final rows = [
    for (final json in data.whereType<Map<String, dynamic>>())
      ?eventFromJson(json),
  ];
  final total = answer is Map<String, dynamic> ? answer['total'] : null;
  return FoundEvents(
    rows,
    total is int && total > rows.length ? total : rows.length,
  );
}
