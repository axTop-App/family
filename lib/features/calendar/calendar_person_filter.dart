import 'dart:convert';

import '../../core/calendar/event_people.dart';
import '../../core/calendar/event_time.dart';
import '../../core/db/database.dart';
import 'calendar_sources.dart';

/// Where the device keeps the calendar's filter, in the household's meta.
const calendarPersonFilterKey = 'calendar_person_filter';

/// Whose appointments the calendar shows, as the web app's filter sheet:
/// "assigned to me", and a choice of the household's people with
/// "unassigned" for appointments of nobody. No choice means everybody.
/// With it the calendars somebody has [hidden]: the two are kept apart on
/// the device, but narrow the same appointments.
class CalendarPersonFilter {
  const CalendarPersonFilter({
    this.mine = false,
    this.people = const {},
    this.unassigned = false,
    this.hidden = const {},
  });

  final bool mine;
  final Set<int> people;
  final bool unassigned;

  /// The calendars and subscriptions whose appointments are left out, by
  /// their key, each with the name and colour it had when it was hidden.
  final Map<String, CalendarSource> hidden;

  /// Whether a choice of people is made.
  bool get choosing => people.isNotEmpty || unassigned;

  /// How many of the axes narrow the calendar, as the web app counts:
  /// "assigned to me", a choice of people, hidden calendars.
  int get active =>
      (mine ? 1 : 0) + (choosing ? 1 : 0) + (hidden.isEmpty ? 0 : 1);

  /// Whether [event] stays, as the web app's `passesSourceFilter` and
  /// `passesPersonFilters`: not one of a hidden calendar; a birthday that
  /// names nobody whoever is chosen, as it concerns everybody.
  bool matches(CalendarEventRow event, {required int? me}) {
    if (hidden.containsKey(event.sourceKey)) return false;
    final people = peopleOf(event).toList();
    if (isYearlyDay(event) && people.isEmpty) return true;
    return matchesPeople(people, me: me);
  }

  /// Whether something [assigned] to these people stays; a shift is
  /// assigned to the one whose it is, as the web app's
  /// `scheduleAsAssignable`.
  bool matchesPeople(List<int> assigned, {required int? me}) {
    if (mine && me != null && !assigned.contains(me)) return false;
    if (!choosing) return true;
    if (assigned.isEmpty) return unassigned;
    return assigned.any(people.contains);
  }

  /// Whether the week by person has a column for the person with [id], or
  /// for what is assigned to nobody (`null`), as the web app's
  /// `showsPerson`: the people chosen are the columns, and "assigned to me"
  /// only narrows what stands in them; alone it leaves the own column.
  bool showsColumn(int? id, {required int? me}) {
    if (choosing && !(id == null ? unassigned : people.contains(id))) {
      return false;
    }
    if (!mine || me == null) return true;
    return choosing ? id != null : id == me;
  }

  List<PlacedEvent> apply(Iterable<PlacedEvent> events, {required int? me}) => [
    for (final e in events)
      if (matches(e.event, me: me)) e,
  ];

  CalendarPersonFilter copyWith({
    bool? mine,
    Map<String, CalendarSource>? hidden,
  }) => CalendarPersonFilter(
    mine: mine ?? this.mine,
    people: people,
    unassigned: unassigned,
    hidden: hidden ?? this.hidden,
  );

  /// Shows the appointments of [source] or leaves them out.
  CalendarPersonFilter withSource(
    CalendarSource source, {
    required bool shown,
  }) {
    final hidden = {...this.hidden};
    if (shown) {
      hidden.remove(source.key);
    } else {
      hidden[source.key] = source;
    }
    return copyWith(hidden: hidden);
  }

  /// Chooses the person with [id], or "unassigned" for `null`, or takes the
  /// choice back. Choosing all of [known] and "unassigned" is no filter.
  CalendarPersonFilter toggle(int? id, {required Set<int> known}) {
    var people = {...this.people};
    var unassigned = this.unassigned;
    if (id == null) {
      unassigned = !unassigned;
    } else if (!people.remove(id)) {
      people.add(id);
    }
    if (unassigned && known.isNotEmpty && people.containsAll(known)) {
      people = {};
      unassigned = false;
    }
    return CalendarPersonFilter(
      mine: mine,
      people: people,
      unassigned: unassigned,
      hidden: hidden,
    );
  }

  /// The people of the filter; the hidden calendars are kept per account
  /// (`encodeHiddenSources`).
  String encode() => jsonEncode({
    'mine': mine,
    'people': (people.toList()..sort()),
    'unassigned': unassigned,
  });

  /// The filter kept as [stored], without people the household no longer
  /// has ([known]); a choice of everybody is none.
  static CalendarPersonFilter decode(String? stored, Set<int> known) {
    if (stored == null) return const CalendarPersonFilter();
    Object? data;
    try {
      data = jsonDecode(stored);
    } on FormatException {
      return const CalendarPersonFilter();
    }
    if (data is! Map<String, dynamic>) return const CalendarPersonFilter();
    final people = {
      for (final id in data['people'] is List ? data['people'] as List : [])
        if (id is int && known.contains(id)) id,
    };
    final unassigned = data['unassigned'] == true;
    final all = unassigned && known.isNotEmpty && people.containsAll(known);
    return CalendarPersonFilter(
      mine: data['mine'] == true,
      people: all ? const {} : people,
      unassigned: !all && unassigned,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CalendarPersonFilter &&
      other.mine == mine &&
      other.unassigned == unassigned &&
      other.people.length == people.length &&
      other.people.containsAll(people) &&
      other.hidden.length == hidden.length &&
      other.hidden.keys.every(hidden.containsKey);

  @override
  int get hashCode => Object.hash(
    mine,
    unassigned,
    Object.hashAllUnordered(people),
    Object.hashAllUnordered(hidden.keys),
  );
}
