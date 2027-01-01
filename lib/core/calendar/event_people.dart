import 'dart:convert';

import '../db/database.dart';

// Who an appointment is assigned to. The rows the device keeps carry the
// people with their names, because the member list comes with the tasks,
// which not every account may read.

/// A person an appointment is assigned to.
class EventPerson {
  const EventPerson({required this.id, required this.name, this.color});

  final int id;
  final String name;

  /// Avatar colour as `#RRGGBB`.
  final String? color;
}

/// Whether [event] is a birthday or another yearly day of the household, or
/// a changed occurrence of one that came in from a connected calendar.
bool isYearlyDay(CalendarEventRow event) =>
    event.birthdayName != null || event.birthdayPeople != null;

/// The people the filter counts [event] to: who it is assigned to and, for
/// a yearly day that came in, whom it names.
Set<int> peopleOf(CalendarEventRow event) {
  final named = event.birthdayPeople;
  return {
    for (final person in assigneesOf(event)) person.id,
    if (named != null) ...(jsonDecode(named) as List<dynamic>).cast<int>(),
  };
}

/// The people [event] is assigned to, the primary one first.
List<EventPerson> assigneesOf(CalendarEventRow event) {
  final Object? decoded;
  try {
    decoded = jsonDecode(event.assignees);
  } on FormatException {
    return const [];
  }
  if (decoded is! List) return const [];
  return [
    for (final entry in decoded)
      if (entry is Map<String, dynamic> && entry['id'] is int)
        EventPerson(
          id: entry['id'] as int,
          name: entry['name'] is String ? entry['name'] as String : '',
          color: entry['color'] is String ? entry['color'] as String : null,
        ),
  ];
}
