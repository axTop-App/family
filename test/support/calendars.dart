/// A calendar file with one all-day entry per record, and whatever else
/// [more] holds as whole `VEVENT` blocks.
String calendarOf(
  List<(String day, String summary)> entries, {
  List<String> more = const [],
}) => [
  'BEGIN:VCALENDAR',
  'VERSION:2.0',
  for (final (index, (day, summary)) in entries.indexed) ...[
    'BEGIN:VEVENT',
    'UID:e$index',
    'DTSTART;VALUE=DATE:${day.replaceAll('-', '')}',
    'SUMMARY:$summary',
    'END:VEVENT',
  ],
  ...more,
  'END:VCALENDAR',
  '',
].join('\r\n');

/// An entry that repeats without an end: the server cannot read it in.
String endlessEntry(String uid, String day, String summary) => [
  'BEGIN:VEVENT',
  'UID:$uid',
  'DTSTART;VALUE=DATE:${day.replaceAll('-', '')}',
  'SUMMARY:$summary',
  'RRULE:FREQ=WEEKLY',
  'END:VEVENT',
].join('\r\n');

/// An entry that was called off.
String cancelledEntry(String uid, String day, String summary) => [
  'BEGIN:VEVENT',
  'UID:$uid',
  'DTSTART;VALUE=DATE:${day.replaceAll('-', '')}',
  'SUMMARY:$summary',
  'STATUS:CANCELLED',
  'END:VEVENT',
].join('\r\n');
