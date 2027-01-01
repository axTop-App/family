import 'package:drift/drift.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/server_version.dart';
import '../db/database.dart';
import '../reminders/server_reminder.dart';
import 'calendar_reader.dart';
import 'calendar_window.dart';
import 'event_people.dart';
import 'event_reminders.dart';
import 'event_draft.dart' show SeriesHead;
import 'event_scope.dart';
import 'sync_targets.dart';

// What the form of an appointment reads when it opens. Saving needs a
// connection anyway, so the form asks the server for what is current: the
// appointment itself, the people and the calendars to choose from, and the
// person's own reminders. Each of these has something to fall back on when
// the server cannot be asked, and the form opens either way.

/// One of the household's own calendars.
class LocalCalendar {
  const LocalCalendar({
    required this.id,
    required this.name,
    this.color,
    this.isDefault = false,
    this.people = const [],
    this.visibility = 'all',
  });

  final int id;
  final String name;
  final String? color;
  final bool isDefault;

  /// What a new appointment in it starts with: its people and who sees it.
  final List<int> people;
  final String visibility;

  /// Whether it says anything about new appointments.
  bool get presets => people.isNotEmpty || visibility != 'all';
}

/// What the form takes over from the appointment it copies.
class EventCopy {
  const EventCopy({
    required this.row,
    this.primaryAssignee,
    this.calendarId,
    this.private = false,
    this.target,
    this.leads = const [],
  });

  /// The original: as the server has it now, otherwise as the device does.
  final CalendarEventRow row;

  final int? primaryAssignee;
  final int? calendarId;

  /// Whether only the person themself sees the original for a reason the
  /// copy does not have.
  final bool private;

  /// Where it is written to; `null` follows the rule for new ones.
  final SyncTarget? target;

  /// The lead times of the reminders, in minutes before the start.
  final List<int> leads;
}

/// What the device knows of the person's reminders of the appointment.
class LoadedReminders {
  const LoadedReminders({
    required this.stored,
    this.anchor,
    this.seriesLeads = const [],
    this.inherited = false,
  });

  /// Could not be read: the form shows that and does not let them be
  /// changed, instead of showing "none".
  const LoadedReminders.unreadable()
    : stored = null,
      anchor = null,
      seriesLeads = const [],
      inherited = false;

  /// A new appointment has none, and that is known.
  const LoadedReminders.none()
    : stored = const [],
      anchor = null,
      seriesLeads = const [],
      inherited = false;

  /// The moments the server keeps under the id this scope writes to;
  /// `null` when they could not be read.
  final List<DateTime>? stored;

  /// The moment the lead times of [stored] count from.
  final DateTime? anchor;

  /// For one occurrence and for "this and all following": the lead times of
  /// the series, in minutes.
  final List<int> seriesLeads;

  /// One occurrence that has no reminders of its own. Those of its series
  /// remind before the first appointment of the series, not before this
  /// one.
  final bool inherited;

  bool get readable => stored != null;
}

class EventFormData {
  const EventFormData({
    this.row,
    this.fresh = false,
    this.gone = false,
    this.primaryAssignee,
    this.calendarId,
    this.series,
    this.members = const [],
    this.calendars = const [],
    this.reminders = const LoadedReminders.none(),
    this.targets = const [],
    this.ownCalendar = true,
    this.currentTarget = const LocalTarget(),
    this.retargetable = false,
    this.copy,
    this.offersMarker = false,
    this.offersMonthWeekday = false,
    this.rightsStale = false,
    this.signedOut = false,
  });

  /// The appointment: as the server has it now where it could be asked,
  /// otherwise as the device holds it. `null` for a new one.
  final CalendarEventRow? row;

  /// Whether [row] came from the server just now.
  final bool fresh;

  /// The server no longer has the appointment the device asked about: it
  /// was deleted, or its series was changed so that this is no occurrence
  /// of it any more.
  final bool gone;

  /// Named by the server's answer only.
  final int? primaryAssignee;
  final int? calendarId;

  /// For "all occurrences": the series as the server wrote it. `null` when
  /// it could not be read.
  final SeriesHead? series;

  String? get seriesStart => series?.start;

  /// The people to choose from: the household where the server could be
  /// asked, otherwise who the device knows.
  final List<MemberRow> members;

  /// The household's own calendars. Empty when they could not be read; the
  /// form then does not ask.
  final List<LocalCalendar> calendars;
  final LoadedReminders reminders;

  /// The calendars of connected accounts the appointment may be written
  /// to; empty where none could be read.
  final List<SyncTargetChoice> targets;

  /// Where an appointment that exists is written to now, as the server
  /// answered; [LocalTarget] for a new one or where it could not be asked.
  final SyncTarget currentTarget;

  /// Whether the form may move an appointment that exists to another
  /// target: one of Yuvomi, or one that has a target. One mirrored from a
  /// connected calendar has no target the app could name, and where the
  /// server could not be asked nothing is moved.
  final bool retargetable;

  /// Whether the appointment lies in one of the household's own calendars.
  /// One of a connected calendar or a subscription, or one written into a
  /// Google or CalDAV calendar, does not: the server takes no own calendar
  /// for it.
  final bool ownCalendar;

  /// The appointment a new one is a copy of.
  final EventCopy? copy;

  /// Whether the server draws thin bands and repeats on a weekday of the
  /// month (both since v2.104.0).
  final bool offersMarker;
  final bool offersMonthWeekday;

  /// A read was refused: what the account may do has to be read again.
  final bool rightsStale;

  /// The server no longer accepts the sign-in.
  final bool signedOut;
}

class EventFormLoader {
  EventFormLoader({required this.api, required this.db});

  final ApiClient api;
  final AppDatabase db;

  bool _rightsStale = false;
  bool _signedOut = false;

  /// Asks and falls back to [otherwise] when the server cannot be asked or
  /// refuses. A missing appointment is the caller's to tell apart.
  Future<T> _ask<T>(Future<T> Function() read, T otherwise) async {
    try {
      return await read();
    } on ApiException catch (error) {
      if (error.kind == ApiErrorKind.notFound) rethrow;
      if (error.kind == ApiErrorKind.forbidden) _rightsStale = true;
      if (error.kind == ApiErrorKind.unauthorized) _signedOut = true;
      return otherwise;
    }
  }

  /// Everything the form needs. [held] is the appointment as the device
  /// knows it, `null` for a new one, which may be a copy of [copyOf];
  /// [scope] says how far the change is to
  /// reach, because the reminders are kept in different places for each.
  Future<EventFormData> load({
    CalendarEventRow? held,
    CalendarEventRow? copyOf,
    required EventScope scope,
    String? zone,
  }) async {
    _rightsStale = false;
    _signedOut = false;
    final members = _members(held);
    final calendars = _ask(_calendars, const <LocalCalendar>[]);
    final targets = _targets();
    final since104 = serverAtLeast(api, 2, 104);
    if (held == null) {
      final choices = await targets;
      return EventFormData(
        members: await members,
        calendars: await calendars,
        targets: choices,
        copy: copyOf == null ? null : await _copy(copyOf, choices, zone),
        offersMarker: await since104,
        offersMonthWeekday: await since104,
        rightsStale: _rightsStale,
        signedOut: _signedOut,
      );
    }

    Map<String, dynamic>? json;
    var gone = false;
    try {
      json = await _ask<Map<String, dynamic>?>(() => _current(held), null);
    } on ApiException {
      gone = true;
    }
    final row = json == null ? null : eventFromJson(json);
    final fresh = row != null;
    final target = EventTarget.of(row ?? held);

    final series = scope == EventScope.all && !gone
        ? _ask(() => readSeries(target), null)
        : Future<SeriesHead?>.value();
    final reminders = fresh
        ? _ask(
            () => _reminders(row, json!, scope, zone),
            const LoadedReminders.unreadable(),
          )
        : Future.value(const LoadedReminders.unreadable());

    final loadedReminders = await _notFoundIsUnreadable(reminders);
    final current = SyncTarget.ofEvent(json);
    return EventFormData(
      row: row ?? held,
      fresh: fresh,
      gone: gone,
      primaryAssignee: _int(json?['assigned_to']),
      calendarId: _int(json?['local_calendar_id']),
      ownCalendar: json == null
          ? held.externalSource == 'local' && held.syncTarget != true
          : (json['external_source'] ?? 'local') == 'local' &&
                json['target_google_calendar_id'] == null &&
                json['target_caldav_account_id'] == null,
      targets: await targets,
      currentTarget: current,
      retargetable:
          json != null &&
          ((json['external_source'] ?? 'local') == 'local' ||
              current.leavesOwnCalendar),
      series: await _notFoundIsNull(series),
      members: await members,
      calendars: await calendars,
      reminders: loadedReminders,
      offersMarker: await since104,
      offersMonthWeekday: await since104,
      rightsStale: _rightsStale,
      signedOut: _signedOut,
    );
  }

  /// What a copy of [original] starts with. Where the server cannot be
  /// asked, what the device holds has to do; it cannot tell a shared
  /// subscription from one only its owner sees.
  Future<EventCopy> _copy(
    CalendarEventRow original,
    List<SyncTargetChoice> choices,
    String? zone,
  ) async {
    Map<String, dynamic>? json;
    try {
      json = await _ask<Map<String, dynamic>?>(() => _current(original), null);
    } on ApiException {
      json = null;
    }
    final row = json == null ? null : eventFromJson(json);
    if (json == null || row == null) {
      return EventCopy(
        row: original,
        private: original.externalSource == 'ics',
        target: const LocalTarget(),
      );
    }
    final reminders = await _notFoundIsUnreadable(
      _ask(
        () => _reminders(row, json!, EventScope.thisOnly, zone),
        const LoadedReminders.unreadable(),
      ),
    );
    final anchor = reminders.anchor;
    return EventCopy(
      row: row,
      primaryAssignee: _int(json['assigned_to']),
      calendarId: (json['external_source'] ?? 'local') == 'local'
          ? _int(json['local_calendar_id'])
          : null,
      private: ofUnsharedSubscription(json),
      target: copiedTarget(choices, json),
      leads: [
        for (final minutes
            in reminders.inherited
                ? reminders.seriesLeads
                : anchor == null
                ? const <int>[]
                : reminderLeadMinutes(
                    reminderChoices(reminders.stored ?? const [], anchor),
                    anchor,
                  ))
          // What lies after the start has no lead time.
          if (minutes >= 0) minutes,
      ],
    );
  }

  /// The series of [target] itself, for a change of all its occurrences.
  /// Throws an [ApiException] when it cannot be read.
  Future<SeriesHead?> readSeries(EventTarget target) async {
    final series = target.seriesId;
    if (series == null) return null;
    final answer = await api.get('/calendar/$series');
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! Map<String, dynamic>) return null;
    final start = data['start_datetime'];
    final end = data['end_datetime'];
    final zone = data['tzid'];
    if (start is! String) return null;
    return (
      start: start,
      end: end is String ? end : null,
      zone: zone is String ? zone : null,
    );
  }

  /// For a save that moves an appointment whose reminders the form could
  /// not read when it opened: they are read now, so they can move along.
  /// Only a single appointment and a whole series send their reminders as
  /// a list. Throws an [ApiException] when they still cannot be read.
  Future<LoadedReminders> readForSave(
    CalendarEventRow row,
    EventScope scope, {
    String? seriesStart,
    String? zone,
  }) async {
    final target = EventTarget.of(row);
    final ofSeries = scope == EventScope.all && target.seriesId != null;
    final start = ofSeries ? seriesStart ?? row.startsAt : row.startsAt;
    return LoadedReminders(
      stored: await _remindersOf(ofSeries ? target.seriesId! : target.eventId),
      anchor: reminderAnchor(start: start, allDay: row.allDay, zone: zone),
    );
  }

  Future<SeriesHead?> _notFoundIsNull(Future<SeriesHead?> read) async {
    try {
      return await read;
    } on ApiException {
      return null;
    }
  }

  Future<LoadedReminders> _notFoundIsUnreadable(
    Future<LoadedReminders> read,
  ) async {
    try {
      return await read;
    } on ApiException {
      return const LoadedReminders.unreadable();
    }
  }

  int? _int(Object? value) => value is int ? value : null;

  /// The appointment as the server has it now, `null` where the answer
  /// does not name it. An appointment of its own and a changed occurrence
  /// are read by their id; an occurrence nobody changed has no address of
  /// its own and is looked for among the appointments of its day.
  Future<Map<String, dynamic>?> _current(CalendarEventRow held) async {
    final target = EventTarget.of(held);
    if (!target.inSeries || target.eventId != target.seriesId) {
      final answer = await api.get('/calendar/${target.eventId}');
      final data = answer is Map<String, dynamic> ? answer['data'] : null;
      return data is Map<String, dynamic> ? data : null;
    }
    final day = held.startsAt.substring(0, 10);
    final answer = await api.get(
      '/calendar',
      query: {'from': shiftDay(day, -1), 'to': shiftDay(day, 1)},
    );
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! List) return null;
    for (final json in data) {
      if (json is Map<String, dynamic> &&
          json['id'] == target.eventId &&
          json['recurrence_id'] == target.occurrence) {
        return json;
      }
    }
    // The series no longer has an occurrence by this name.
    throw const ApiException(ApiErrorKind.notFound);
  }

  /// The start of the series itself. An occurrence that takes its reminders
  /// from the series already names it.
  Future<String?> _seriesStart(
    EventTarget target,
    Map<String, dynamic>? json,
  ) async {
    final series = target.seriesId;
    if (series == null) return null;
    final named = json?['reminder_anchor_start'];
    if (json?['reminder_owner_id'] == series && named is String) return named;
    return (await readSeries(target))?.start;
  }

  Future<List<DateTime>> _remindersOf(int owner) async {
    final answer = await api.get(
      '/reminders/all',
      query: {'entity_type': 'event', 'entity_id': owner},
    );
    return [for (final r in parseReminders(answer)) r.firesAt];
  }

  /// The person's own reminders, read where [scope] writes them: at the
  /// appointment, at the series, or at the occurrence when it has its own.
  Future<LoadedReminders> _reminders(
    CalendarEventRow row,
    Map<String, dynamic> json,
    EventScope scope,
    String? zone,
  ) async {
    final target = EventTarget.of(row);
    DateTime? anchorAt(String? start) => start == null
        ? null
        : reminderAnchor(start: start, allDay: row.allDay, zone: zone);

    if (scope == EventScope.single || !target.inSeries) {
      return LoadedReminders(
        stored: await _remindersOf(target.eventId),
        anchor: anchorAt(row.startsAt),
      );
    }

    final series = target.seriesId!;
    final seriesAnchor = anchorAt(await _seriesStart(target, json));
    final ofSeries = await _remindersOf(series);
    if (scope == EventScope.all) {
      return LoadedReminders(stored: ofSeries, anchor: seriesAnchor);
    }
    final leads = seriesAnchor == null
        ? const <int>[]
        : [
            for (final minutes in reminderLeadMinutes(
              reminderChoices(ofSeries, seriesAnchor),
              seriesAnchor,
            ))
              // What lies after the first start has no lead time.
              if (minutes >= 0) minutes,
          ];
    final here = anchorAt(row.startsAt);
    if (scope == EventScope.following) {
      // The server hands the lead times of the series on to the new one.
      return LoadedReminders(
        stored: [
          if (here != null)
            for (final minutes in leads)
              here.subtract(Duration(minutes: minutes)),
        ],
        anchor: here,
        seriesLeads: leads,
      );
    }
    final own =
        json['reminder_owner_id'] == target.eventId && series != target.eventId;
    return LoadedReminders(
      stored: own ? await _remindersOf(target.eventId) : const [],
      anchor: here,
      seriesLeads: leads,
      inherited: !own,
    );
  }

  /// What a new appointment may be written to besides Yuvomi. Whatever
  /// keeps the list away means none: the form then does not ask.
  Future<List<SyncTargetChoice>> _targets() async {
    try {
      return syncTargetsOf(await api.get('/calendar/sync-targets'));
    } on ApiException {
      return const [];
    }
  }

  Future<List<LocalCalendar>> _calendars() async {
    final answer = await api.get('/calendar/calendars');
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return [
      if (data is List)
        for (final json in data)
          if (json is Map<String, dynamic> &&
              json['id'] is int &&
              json['name'] is String)
            LocalCalendar(
              id: json['id'] as int,
              name: json['name'] as String,
              color: json['color'] is String ? json['color'] as String : null,
              isDefault: json['is_default'] == true,
              people: switch (json['default_assignee_user_ids']) {
                final List<dynamic> ids => ids.whereType<int>().toList(),
                _ => const [],
              },
              visibility: switch (json['default_visibility']) {
                final String visibility => visibility,
                _ => 'all',
              },
            ),
    ];
  }

  /// The household where the server answers; otherwise the people the
  /// device knows: those who came with the tasks and those the appointment
  /// is assigned to.
  Future<List<MemberRow>> _members(CalendarEventRow? held) async {
    final asked = await _ask<List<MemberRow>?>(() async {
      final answer = await api.get('/family/members');
      final data = answer is Map<String, dynamic> ? answer['data'] : null;
      if (data is! List) return null;
      return [
        for (final json in data)
          if (json is Map<String, dynamic> && json['id'] is int)
            MemberRow(
              id: json['id'] as int,
              displayName: json['display_name'] is String
                  ? json['display_name'] as String
                  : '',
              avatarColor: json['avatar_color'] is String
                  ? json['avatar_color'] as String
                  : '',
              sortOrder: json['sort_order'] is int
                  ? json['sort_order'] as int
                  : null,
            ),
      ];
    }, null);
    if (asked != null) return asked;

    final known =
        await (db.select(db.members)..orderBy([
              (m) => OrderingTerm.asc(m.sortOrder),
              (m) => OrderingTerm.asc(m.displayName),
            ]))
            .get();
    final ids = {for (final member in known) member.id};
    return [
      ...known,
      if (held != null)
        for (final person in assigneesOfRow(held))
          if (ids.add(person.id)) person,
    ];
  }
}

/// The people [row] is assigned to, as far as the row names them.
List<MemberRow> assigneesOfRow(CalendarEventRow row) => [
  for (final person in assigneesOf(row))
    MemberRow(
      id: person.id,
      displayName: person.name,
      avatarColor: person.color ?? '',
    ),
];
