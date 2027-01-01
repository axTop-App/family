/// Where a new appointment is written besides Yuvomi: a calendar of a
/// connected account. The server lists what may be chosen; the form and the
/// own default name one in the form of the web app (`google:<id>`,
/// `caldav:<account>|<url>`, `outlook:<account>|<id>`, empty for none).
sealed class SyncTarget {
  const SyncTarget();

  /// Reads [value] as the web app writes it; `null` where it is broken.
  static SyncTarget? parse(String? value) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return const LocalTarget();
    if (raw.startsWith('google:')) {
      final id = raw.substring('google:'.length);
      return id.isEmpty ? null : GoogleTarget(id);
    }
    (int, String)? pair(String rest) {
      final at = rest.indexOf('|');
      if (at < 1) return null;
      final account = int.tryParse(rest.substring(0, at));
      final second = rest.substring(at + 1);
      if (account == null || account < 1 || second.isEmpty) return null;
      return (account, second);
    }

    if (raw.startsWith('caldav:')) {
      if (pair(raw.substring('caldav:'.length)) case (final a, final url)) {
        return CaldavTarget(a, url);
      }
      return null;
    }
    if (raw.startsWith('outlook:')) {
      if (pair(raw.substring('outlook:'.length)) case (final a, final id)) {
        return OutlookTarget(a, id);
      }
      return null;
    }
    return null;
  }

  /// The target an appointment has, as the server answers it; without one
  /// [LocalTarget]. A Google or CalDAV calendar comes first: Outlook is only
  /// written beside Yuvomi.
  static SyncTarget ofEvent(Map<String, dynamic>? json) {
    final google = json?['target_google_calendar_id'];
    if (google is String && google.isNotEmpty) return GoogleTarget(google);
    final account = json?['target_caldav_account_id'];
    final url = json?['target_caldav_calendar_url'];
    if (account is int && url is String && url.isNotEmpty) {
      return CaldavTarget(account, url);
    }
    final outlook = json?['target_outlook_account_id'];
    final calendar = json?['target_outlook_calendar_id'];
    if (outlook is int && calendar is String && calendar.isNotEmpty) {
      return OutlookTarget(outlook, calendar);
    }
    return const LocalTarget();
  }

  /// As the web app writes it.
  String get value;

  /// What a new appointment sends for it.
  Map<String, Object> get fields;

  /// What a change sends for it, as the web app does: every target field,
  /// those of the other kinds empty.
  Map<String, Object?> get changeFields => {
    'target_google_calendar_id': null,
    'target_caldav_account_id': null,
    'target_caldav_calendar_url': null,
    'target_outlook_account_id': null,
    'target_outlook_calendar_id': null,
    ...fields,
  };

  /// Whether the appointment then cannot be filed in an own calendar of
  /// the household; the server refuses both together.
  bool get leavesOwnCalendar => false;

  @override
  bool operator ==(Object other) => other is SyncTarget && other.value == value;

  @override
  int get hashCode => value.hashCode;
}

/// Only in Yuvomi.
final class LocalTarget extends SyncTarget {
  const LocalTarget();

  @override
  String get value => '';

  @override
  Map<String, Object> get fields => const {};
}

final class GoogleTarget extends SyncTarget {
  const GoogleTarget(this.id);

  final String id;

  @override
  String get value => 'google:$id';

  @override
  Map<String, Object> get fields => {'target_google_calendar_id': id};

  @override
  bool get leavesOwnCalendar => true;
}

final class CaldavTarget extends SyncTarget {
  const CaldavTarget(this.account, this.url);

  final int account;
  final String url;

  @override
  String get value => 'caldav:$account|$url';

  @override
  Map<String, Object> get fields => {
    'target_caldav_account_id': account,
    'target_caldav_calendar_url': url,
  };

  @override
  bool get leavesOwnCalendar => true;
}

/// Written one way: Yuvomi stays in charge, changes in Outlook are
/// overwritten.
final class OutlookTarget extends SyncTarget {
  const OutlookTarget(this.account, this.calendar);

  final int account;
  final String calendar;

  @override
  String get value => 'outlook:$account|$calendar';

  @override
  Map<String, Object> get fields => {
    'target_outlook_account_id': account,
    'target_outlook_calendar_id': calendar,
  };
}

enum SyncTargetKind { google, caldav, outlook }

/// A calendar that may be chosen, with the group it is listed under.
class SyncTargetChoice {
  const SyncTargetChoice({
    required this.target,
    required this.name,
    required this.kind,
    this.account,
    this.assignees = const [],
    this.calendarRef,
  });

  final SyncTarget target;
  final String name;
  final SyncTargetKind kind;

  /// The name of the account, for CalDAV and Outlook.
  final String? account;

  /// The people its new events get; Outlook names none.
  final List<int> assignees;

  /// The id an appointment that came in from this calendar names as its
  /// source (`source_calendar_ref_id`); `null` where the server does not
  /// say or nothing came in yet.
  final int? calendarRef;
}

/// What `GET /calendar/sync-targets` offers, Google first as in the web app.
List<SyncTargetChoice> syncTargetsOf(Object? answer) {
  final data = answer is Map ? answer['data'] : null;
  if (data is! Map) return const [];
  List<Map> rows(String key) => [
    for (final row in data[key] is List ? data[key] as List : const [])
      if (row is Map) row,
  ];
  String text(Object? value, Object? fallback) =>
      value is String && value.trim().isNotEmpty ? value : '$fallback';
  List<int> people(Map row) {
    final ids = row['defaultAssigneeUserIds'];
    if (ids is List) {
      return [
        for (final id in ids)
          if (id is int && id > 0) id,
      ];
    }
    final one = row['defaultAssigneeUserId'];
    return one is int && one > 0 ? [one] : const [];
  }

  int? ref(Map row) => switch (row['calendarRefId']) {
    final int id => id,
    _ => null,
  };

  return [
    for (final row in rows('google'))
      if (row['id'] case final String id when id.isNotEmpty)
        SyncTargetChoice(
          target: GoogleTarget(id),
          name: text(row['summary'], id),
          kind: SyncTargetKind.google,
          assignees: people(row),
          calendarRef: ref(row),
        ),
    for (final row in rows('caldav'))
      if ((row['accountId'], row['calendarUrl'])
          case (final int account, final String url) when url.isNotEmpty)
        SyncTargetChoice(
          target: CaldavTarget(account, url),
          name: text(row['calendarName'], url),
          kind: SyncTargetKind.caldav,
          account: text(row['accountName'], account),
          assignees: people(row),
          calendarRef: ref(row),
        ),
    for (final row in rows('outlook'))
      if ((row['accountId'], row['calendarId'])
          case (final int account, final String id) when id.isNotEmpty)
        SyncTargetChoice(
          target: OutlookTarget(account, id),
          name: text(row['calendarName'], id),
          kind: SyncTargetKind.outlook,
          account: text(row['accountName'], account),
        ),
  ];
}

/// What `GET /tasks/sync-targets` offers: the reminder lists of connected
/// CalDAV accounts that take tasks, by account and name.
List<SyncTargetChoice> taskSyncTargetsOf(Object? answer) {
  final data = answer is Map ? answer['data'] : null;
  final rows = data is Map && data['caldav'] is List
      ? data['caldav'] as List
      : const [];
  String text(Object? value, Object? fallback) =>
      value is String && value.trim().isNotEmpty ? value : '$fallback';
  return [
    for (final row in rows)
      if (row is Map)
        if ((row['accountId'], row['listUrl'])
            case (final int account, final String url) when url.isNotEmpty)
          SyncTargetChoice(
            target: CaldavTarget(account, url),
            name: text(row['listName'], url),
            kind: SyncTargetKind.caldav,
            account: text(row['accountName'], account),
          ),
  ];
}

/// What the assigned [people] choose (#1060): the one Google or CalDAV
/// calendar whose default people are exactly they. [ambiguous] where several
/// are; [severalPeople] where more than one person is assigned, none fits
/// exactly, but some calendar names one of them.
({SyncTarget? target, bool ambiguous, bool severalPeople}) assigneeTarget(
  List<SyncTargetChoice> choices,
  List<int> people,
) {
  final wanted = {...people.where((id) => id > 0)};
  if (wanted.isEmpty) {
    return (target: null, ambiguous: false, severalPeople: false);
  }
  final routed = choices.where((c) => c.kind != SyncTargetKind.outlook);
  final hits = [
    for (final choice in routed)
      if (choice.assignees.toSet().length == wanted.length &&
          choice.assignees.every(wanted.contains))
        choice.target,
  ];
  if (hits.length == 1) {
    return (target: hits.single, ambiguous: false, severalPeople: false);
  }
  if (hits.length > 1) {
    return (target: null, ambiguous: true, severalPeople: false);
  }
  return (
    target: null,
    ambiguous: false,
    severalPeople:
        wanted.length > 1 &&
        routed.any((c) => c.assignees.any(wanted.contains)),
  );
}

/// Whether [event], as the server answers it, comes from a subscription
/// only its owner sees. Its visibility does not say so; where the server
/// does not say either, it counts as one, so that a copy never reaches
/// further than the original.
bool ofUnsharedSubscription(Map<String, dynamic> event) =>
    event['external_source'] == 'ics' && event['subscription_shared'] != 1;

/// Where a copy of [event] is written to at first: the calendar of the
/// original where it may be chosen, otherwise only in Yuvomi, whatever the
/// own default says. `null` leaves it to the rule for new appointments,
/// only for one of a shared subscription.
SyncTarget? copiedTarget(
  List<SyncTargetChoice> choices,
  Map<String, dynamic> event,
) {
  final source = event['external_source'];
  if (ofUnsharedSubscription(event) || source == 'apple') {
    return const LocalTarget();
  }
  if (event['source_calendar_ref_id'] case final int ref) {
    final here = choices.where((c) => c.calendarRef == ref);
    final google = here.where((c) => c.kind == SyncTargetKind.google);
    if (google.firstOrNull case final choice?) return choice.target;
    // Two accounts may share the address of a calendar: the account of the
    // appointment decides, and without it nothing is guessed.
    final caldav = here.where((c) => c.kind == SyncTargetKind.caldav).toList();
    final own =
        caldav.where((c) {
          final target = c.target;
          return target is CaldavTarget &&
              target.account == event['caldav_account_id'];
        }).firstOrNull ??
        (caldav.length == 1 ? caldav.single : null);
    if (own != null) return own.target;
    if (source == 'google' || source == 'caldav') return const LocalTarget();
  }
  final target = SyncTarget.ofEvent(event);
  if (target is! LocalTarget && choices.any((c) => c.target == target)) {
    return target;
  }
  return source == 'ics' ? null : const LocalTarget();
}
