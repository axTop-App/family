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
