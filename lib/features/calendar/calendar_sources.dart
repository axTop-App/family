import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/database.dart';
import '../../core/providers.dart';

/// Where the device keeps the calendars an account has hidden; the id of
/// the account follows, as the web app keeps them per user.
const calendarHiddenSourcesKey = 'calendar_hidden_sources';

/// The key under which the account [user] keeps its hidden calendars;
/// `null` while nobody is signed in, and nothing is kept then.
String? hiddenSourcesKeyOf(int? user) =>
    user == null ? null : '$calendarHiddenSourcesKey:$user';

/// One calendar appointments come from: one of the household's own
/// (`local:<id>`), a connected one (`cal:<id>`) or a subscription
/// (`sub:<id>`), with the name and colour its appointments carry.
class CalendarSource {
  const CalendarSource({required this.key, this.name = '', this.color});

  final String key;

  /// Empty where no appointment named it.
  final String name;
  final String? color;

  @override
  bool operator ==(Object other) =>
      other is CalendarSource &&
      other.key == key &&
      other.name == name &&
      other.color == color;

  @override
  int get hashCode => Object.hash(key, name, color);

  @override
  String toString() => 'CalendarSource($key, $name, $color)';
}

/// The calendar [event] comes from, with what the event says of it;
/// `null` for an event without one.
CalendarSource? sourceOf(CalendarEventRow event) {
  final key = event.sourceKey;
  if (key == null) return null;
  return CalendarSource(
    key: key,
    name: event.sourceName ?? event.localCalendarName ?? '',
    color: event.sourceColor ?? event.localCalendarColor,
  );
}

final _sourceKey = RegExp(r'^(?:cal|sub|local):\d+$');
final _color = RegExp(r'^#[0-9a-f]{3,8}$', caseSensitive: false);

/// The calendars of the filter sheet, as the web app's `calendarSources`:
/// what the appointments [held] on the device name, and every [hidden]
/// one, also without an appointment, so it can be brought back. Sorted by
/// name.
List<CalendarSource> calendarSources(
  Iterable<CalendarSource> held,
  Map<String, CalendarSource> hidden,
) {
  final sources = <String, CalendarSource>{};
  void add(CalendarSource source) {
    final known = sources[source.key];
    sources[source.key] = known == null
        ? source
        : CalendarSource(
            key: source.key,
            name: known.name.isEmpty ? source.name : known.name,
            color: known.color ?? source.color,
          );
  }

  held.forEach(add);
  hidden.values.forEach(add);
  return sources.values.toList()..sort((a, b) {
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return byName != 0 ? byName : a.key.compareTo(b.key);
  });
}

/// What the device keeps of the [hidden] calendars: key, name and colour,
/// as the web app does, so a calendar that is gone still has a name.
String encodeHiddenSources(Map<String, CalendarSource> hidden) => jsonEncode([
  for (final source in hidden.values)
    {'key': source.key, 'name': source.name, 'color': source.color},
]);

/// The hidden calendars kept as [stored]; only what is a key and a colour
/// is read.
Map<String, CalendarSource> decodeHiddenSources(String? stored) {
  if (stored == null) return const {};
  Object? data;
  try {
    data = jsonDecode(stored);
  } on FormatException {
    return const {};
  }
  if (data is! List) return const {};
  final hidden = <String, CalendarSource>{};
  for (final entry in data) {
    if (entry is! Map<String, dynamic>) continue;
    final key = entry['key'];
    if (key is! String || !_sourceKey.hasMatch(key)) continue;
    final name = entry['name'];
    final color = entry['color'];
    hidden[key] = CalendarSource(
      key: key,
      name: name is String ? name : '',
      color: color is String && _color.hasMatch(color) ? color : null,
    );
  }
  return hidden;
}

/// The calendars the appointments on the device come from, each with what
/// one of its appointments says of it.
final calendarSourceRowsProvider =
    StreamProvider.autoDispose<List<CalendarSource>>((ref) {
      final db = ref.watch(databaseProvider);
      final e = db.calendarEvents;
      final query = db.selectOnly(e, distinct: true)
        ..addColumns([
          e.sourceKey,
          e.sourceName,
          e.sourceColor,
          e.localCalendarName,
          e.localCalendarColor,
        ])
        ..where(e.sourceKey.isNotNull());
      return query.watch().map(
        (rows) => [
          for (final row in rows)
            CalendarSource(
              key: row.read(e.sourceKey)!,
              name:
                  row.read(e.sourceName) ?? row.read(e.localCalendarName) ?? '',
              color: row.read(e.sourceColor) ?? row.read(e.localCalendarColor),
            ),
        ],
      );
    });
