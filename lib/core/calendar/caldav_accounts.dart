import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../sync/sync_controller.dart';

/// Why the last run of an account, or a part of it, did not go through, as
/// the server names it.
class CaldavRunFailure {
  const CaldavRunFailure(this.reason, [this.status]);

  /// `null` for a run that went through, and for a server that does not say.
  static CaldavRunFailure? of(Object? reason, Object? params) {
    if (reason is! String || reason.isEmpty) return null;
    final status = params is Map ? params['status'] : null;
    return CaldavRunFailure(reason, status is int ? status : null);
  }

  /// The accounts a run that answered 200 names as failed, by their number.
  static Map<int, CaldavRunFailure> ofRun(Object? answer) {
    final data = answer is Map ? answer['data'] : null;
    final failed = data is Map ? data['failedAccounts'] : null;
    return {
      if (failed is List)
        for (final row in failed.whereType<Map>())
          if (row['id'] case final int id)
            id:
                of(row['reason'], row['params']) ??
                const CaldavRunFailure('caldav_sync_failed'),
    };
  }

  final String reason;

  /// The status the other server answered with (`remote_http_status`).
  final int? status;
}

/// A CalDAV account of the household, as `GET /calendar/caldav/accounts`
/// lists it.
class CaldavAccount {
  const CaldavAccount({
    required this.id,
    required this.name,
    required this.url,
    required this.username,
    this.lastSync,
    this.eventCount = 0,
    this.failure,
  });

  static CaldavAccount? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final name = row['name'];
    if (id is! int || name is! String) return null;
    final last = row['lastSync'];
    final count = row['eventCount'];
    return CaldavAccount(
      id: id,
      name: name,
      url: row['caldavUrl'] is String ? row['caldavUrl'] as String : '',
      username: row['username'] is String ? row['username'] as String : '',
      lastSync: last is String ? DateTime.tryParse(last) : null,
      eventCount: count is int ? count : 0,
      failure: CaldavRunFailure.of(
        row['lastErrorReason'],
        row['lastErrorParams'],
      ),
    );
  }

  final int id;
  final String name;
  final String url;
  final String username;

  /// When the server last synced the account; `null` for never.
  final DateTime? lastSync;

  /// How many events the account brought in.
  final int eventCount;

  /// Why its last run with the calendars had errors.
  final CaldavRunFailure? failure;
}

/// A calendar of a [CaldavAccount] and whether it comes into the household.
class CaldavCalendar {
  const CaldavCalendar({
    required this.url,
    required this.name,
    this.color,
    this.enabled = false,
    this.writable = true,
    this.eventCount = 0,
    this.waitingUploads = 0,
    this.assignees = const [],
  });

  static CaldavCalendar? of(Object? row) {
    if (row is! Map) return null;
    final url = row['calendarUrl'];
    if (url is! String || url.isEmpty) return null;
    final name = row['calendarName'];
    final color = row['calendarColor'];
    final count = row['eventCount'];
    final waiting = row['waitingUploads'];
    return CaldavCalendar(
      url: url,
      name: name is String && name.isNotEmpty ? name : url,
      color: color is String && color.isNotEmpty ? color : null,
      enabled: row['enabled'] == true,
      // The server leaves it out where the calendar names no rights: it
      // counts as writable then.
      writable: row['writable'] != false,
      eventCount: count is int ? count : 0,
      waitingUploads: waiting is int ? waiting : 0,
      assignees: _ids(row['default_assignee_user_ids']),
    );
  }

  final String url;
  final String name;

  /// Who new events from it are assigned to; the first sets the colour.
  final List<int> assignees;

  /// `#rrggbb`, or `null` where the server has none.
  final String? color;
  final bool enabled;

  /// Whether new events may be saved into it.
  final bool writable;

  /// How many events it brought in.
  final int eventCount;

  /// Events waiting to be uploaded into it.
  final int waitingUploads;
}

List<int> _ids(Object? list) => [
  if (list is List)
    for (final id in list)
      if (id is int) id,
];

List<String> _names(Object? list) => [
  if (list is List)
    for (final name in list) name is String ? name : '?',
];

/// An event brought in that still carries the default people of another
/// calendar of its account, and whom filling in would give it.
class MovedEvent {
  const MovedEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.allDay,
    required this.calendar,
    required this.from,
    required this.fromNames,
    required this.to,
    required this.toNames,
  });

  static MovedEvent? of(Object? row) {
    if (row is! Map) return null;
    final id = row['event_id'];
    if (id is! int) return null;
    final title = row['title'];
    final start = row['start_datetime'];
    final calendar = row['calendar_name'];
    final allDay = row['all_day'];
    return MovedEvent(
      id: id,
      title: title is String ? title : '',
      start: start is String ? start : '',
      allDay: allDay == true || allDay == 1,
      calendar: calendar is String ? calendar : '',
      from: _ids(row['from_user_ids']),
      fromNames: _names(row['from_names']),
      to: _ids(row['to_user_ids']),
      toNames: _names(row['to_names']),
    );
  }

  final int id;
  final String title;

  /// As the server keeps it: a day or a moment in UTC.
  final String start;
  final bool allDay;
  final String calendar;
  final List<int> from;
  final List<String> fromNames;
  final List<int> to;
  final List<String> toNames;
}

/// What filling in the default people would do: [count] events without
/// anyone get them, and [moved] lists, a page at a time, events that carry
/// another calendar's people.
class BackfillPage {
  const BackfillPage({
    required this.count,
    this.token,
    this.moved = const [],
    this.total = 0,
    this.offset = 0,
    this.next,
  });

  static BackfillPage of(Object? answer) {
    final data = answer is Map ? answer['data'] : null;
    final row = data is Map ? data : const {};
    final count = row['count'];
    final token = row['token'];
    final moved = [
      if (row['moved'] case final List list)
        for (final entry in list) ?MovedEvent.of(entry),
    ];
    final total = row['moved_total'];
    final offset = row['moved_offset'];
    final next = row['moved_next'];
    return BackfillPage(
      count: count is int ? count : 0,
      token: token is String ? token : null,
      moved: moved,
      total: total is int ? total : moved.length,
      offset: offset is int ? offset : 0,
      next: next is String ? next : null,
    );
  }

  final int count;

  /// The fingerprint of the events counted; filling in sends it back.
  final String? token;
  final List<MovedEvent> moved;

  /// All moved events, of which this page shows [moved] from [offset].
  final int total;
  final int offset;

  /// Where the next page of moved events starts, if there is one.
  final String? next;

  bool get empty => count == 0 && moved.isEmpty;
}

/// A reminder list (VTODO) of a [CaldavAccount], and where its entries go.
class CaldavReminderList {
  const CaldavReminderList({
    required this.url,
    required this.name,
    this.target = 'tasks',
    this.enabled = false,
    this.assignees = const [],
    this.writable = true,
    this.waitingUploads = 0,
  });

  static CaldavReminderList? of(Object? row) {
    if (row is! Map) return null;
    final url = row['listUrl'];
    if (url is! String || url.isEmpty) return null;
    final name = row['listName'];
    final ids = row['defaultAssigneeUserIds'];
    final waiting = row['waitingUploads'];
    return CaldavReminderList(
      url: url,
      name: name is String && name.isNotEmpty ? name : url,
      target: row['targetModule'] == 'shopping' ? 'shopping' : 'tasks',
      enabled: row['enabled'] == true,
      assignees: _ids(ids),
      writable: row['writable'] != false,
      waitingUploads: waiting is int ? waiting : 0,
    );
  }

  final String url;
  final String name;

  /// `tasks` or `shopping`.
  final String target;
  final bool enabled;

  /// Who a task read in from the list is assigned to.
  final List<int> assignees;

  /// Whether new entries may be saved into it.
  final bool writable;

  /// Entries waiting to be uploaded into it.
  final int waitingUploads;
}

/// A member of the household, as the people of a list are chosen.
typedef HouseholdMember = ({int id, String name});

/// What the form for a new account holds.
class CaldavDraft {
  const CaldavDraft({
    required this.name,
    required this.url,
    required this.username,
    required this.password,
  });

  final String name;
  final String url;
  final String username;

  /// Sent as typed: a password may begin or end with a space.
  final String password;

  /// Whether every field is filled.
  bool get complete =>
      name.trim().isNotEmpty &&
      url.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      password.isNotEmpty;

  Map<String, Object?> get body => {
    'name': name.trim(),
    'caldavUrl': url.trim(),
    'username': username.trim(),
    'password': password,
  };

  /// Whether an account that is connected already can be changed to this: an
  /// empty password keeps the one the server has.
  bool get completeForChange =>
      name.trim().isNotEmpty &&
      url.trim().isNotEmpty &&
      username.trim().isNotEmpty;

  /// What a change sends; no password where it stays.
  Map<String, Object?> get changeBody =>
      password.isEmpty ? ({...body}..remove('password')) : body;

  /// Whether every field the Apple calendar needs is filled; it has no name.
  bool get completeForApple =>
      url.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      password.isNotEmpty;

  /// What `/calendar/apple/connect` takes. The server looks at the address
  /// before it trims it, so it goes trimmed.
  Map<String, Object?> get appleBody => {
    'url': url.trim(),
    'username': username.trim(),
    'password': password,
  };
}

/// Where the Google calendar of the household stands.
class GoogleStatus {
  const GoogleStatus({
    this.configured = false,
    this.connected = false,
    this.lastSync,
    this.missing = const [],
    this.reauth = false,
    this.readonly = false,
    this.mirroredEvents = 0,
    this.lastError,
  });

  /// The server answers without the usual `data`.
  static GoogleStatus of(Object? answer) {
    final row = answer is Map ? answer : const {};
    final apple = AppleStatus.of(row);
    final missing = row['missingEnv'];
    return GoogleStatus(
      configured: apple.configured,
      connected: apple.connected,
      lastSync: apple.lastSync,
      missing: missing is List ? missing.whereType<String>().toList() : [],
      reauth: row['needsReauth'] == true,
      readonly: row['readonly'] == true,
      mirroredEvents: apple.mirroredEvents,
      lastError: apple.lastError,
    );
  }

  /// Whether the server has its access at Google (`.env`).
  final bool configured;

  /// Whether a Google account is signed in.
  final bool connected;
  final DateTime? lastSync;

  /// What the server's `.env` still lacks.
  final List<String> missing;

  /// Signed in, but Google no longer takes it.
  final bool reauth;

  /// Whether Yuvomi only reads and writes nothing back.
  final bool readonly;

  /// Events it brought in, also after disconnecting.
  final int mirroredEvents;
  final String? lastError;

  /// Whether its calendars can be asked for.
  bool get usable => connected && !reauth;
}

/// A calendar of the signed-in Google account.
class GoogleCalendar {
  const GoogleCalendar({
    required this.id,
    required this.name,
    this.color,
    this.primary = false,
    this.enabled = false,
    this.writable = false,
    this.assignees = const [],
  });

  static GoogleCalendar? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    if (id is! String || id.isEmpty) return null;
    final summary = row['summary'];
    final color = row['backgroundColor'];
    return GoogleCalendar(
      id: id,
      name: summary is String && summary.trim().isNotEmpty ? summary : id,
      color: color is String && color.isNotEmpty ? color : null,
      primary: row['primary'] == true,
      enabled: row['enabled'] == true,
      writable: row['writable'] == true,
      assignees: _ids(row['default_assignee_user_ids']),
    );
  }

  final String id;
  final String name;

  /// `#rrggbb`, as Google gives it.
  final String? color;
  final bool primary;
  final bool enabled;
  final bool writable;

  /// The people its new events get, in order.
  final List<int> assignees;

  GoogleCalendar copyWith({bool? enabled, List<int>? assignees}) =>
      GoogleCalendar(
        id: id,
        name: name,
        color: color,
        primary: primary,
        enabled: enabled ?? this.enabled,
        writable: writable,
        assignees: assignees ?? this.assignees,
      );
}

/// Where Outlook stands: whether the server may reach Microsoft, and the
/// connected accounts Yuvomi pushes events to.
class OutlookStatus {
  const OutlookStatus({this.configured = false, this.accounts = const []});

  static OutlookStatus of(Object? answer) {
    final data = answer is Map ? answer['data'] : null;
    final row = data is Map ? data : const {};
    final accounts = row['accounts'];
    return OutlookStatus(
      configured: row['configured'] == true,
      accounts: [
        for (final account in accounts is List ? accounts : const [])
          ?OutlookAccount.of(account),
      ],
    );
  }

  /// Whether the server has its access at Microsoft (`.env`).
  final bool configured;
  final List<OutlookAccount> accounts;
}

/// A Microsoft account Yuvomi pushes events to, one way.
class OutlookAccount {
  const OutlookAccount({
    required this.id,
    required this.name,
    this.email,
    this.reauth = false,
    this.lastSync,
    this.lastError,
    this.autoSyncCalendar,
    this.owner,
  });

  static OutlookAccount? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    if (id is! int) return null;
    final name = row['name'];
    final email = row['email'];
    final last = row['lastSync'];
    final error = row['lastError'];
    final calendar = row['autoSyncCalendarId'];
    final owner = row['ownerUserId'];
    return OutlookAccount(
      id: id,
      name: name is String && name.trim().isNotEmpty ? name : 'Outlook',
      email: email is String && email.isNotEmpty ? email : null,
      reauth: row['needsReauth'] == true,
      lastSync: last is String ? DateTime.tryParse(last) : null,
      lastError: error is String && error.trim().isNotEmpty
          ? error.trim()
          : null,
      autoSyncCalendar: calendar is String && calendar.isNotEmpty
          ? calendar
          : null,
      owner: owner is int ? owner : null,
    );
  }

  final int id;
  final String name;
  final String? email;

  /// Microsoft no longer takes the sign-in.
  final bool reauth;
  final DateTime? lastSync;
  final String? lastError;

  /// The calendar the events of [owner] go to; with both set, Yuvomi
  /// pushes on its own.
  final String? autoSyncCalendar;
  final int? owner;
}

/// A calendar of an Outlook account, as the server last read it.
class OutlookCalendar {
  const OutlookCalendar({
    required this.id,
    required this.name,
    this.color,
    this.writable = true,
    this.enabled = false,
  });

  static OutlookCalendar? of(Object? row) {
    if (row is! Map) return null;
    final id = row['calendarId'];
    if (id is! String || id.isEmpty) return null;
    final name = row['calendarName'];
    final color = row['calendarColor'];
    return OutlookCalendar(
      id: id,
      name: name is String && name.trim().isNotEmpty ? name : id,
      color: color is String && color.isNotEmpty ? color : null,
      writable: row['canEdit'] != false,
      enabled: row['enabled'] == true,
    );
  }

  final String id;
  final String name;
  final String? color;
  final bool writable;

  /// Whether new events may name it as their target.
  final bool enabled;

  OutlookCalendar copyWith({bool? enabled}) => OutlookCalendar(
    id: id,
    name: name,
    color: color,
    writable: writable,
    enabled: enabled ?? this.enabled,
  );
}

/// Where the Apple calendar of the household stands.
class AppleStatus {
  const AppleStatus({
    this.configured = false,
    this.connected = false,
    this.lastSync,
    this.mirroredEvents = 0,
    this.lastError,
  });

  /// The server answers without the usual `data`.
  static AppleStatus of(Object? answer) {
    final row = answer is Map ? answer : const {};
    final last = row['lastSync'];
    final count = row['mirroredEvents'];
    final error = row['lastError'];
    return AppleStatus(
      configured: row['configured'] == true,
      connected: row['connected'] == true,
      lastSync: last is String ? DateTime.tryParse(last) : null,
      mirroredEvents: count is int ? count : 0,
      lastError: error is String && error.trim().isNotEmpty
          ? error.trim()
          : null,
    );
  }

  /// Whether it syncs: set up here or in the server's `.env`.
  final bool configured;

  /// Whether it was set up here, and can be disconnected here.
  final bool connected;
  final DateTime? lastSync;

  /// Events it brought in, also after disconnecting.
  final int mirroredEvents;

  /// What the foreign server said when the last run failed.
  final String? lastError;
}

/// Why the household's CalDAV server did not do what was asked, where the
/// server names the case itself.
enum CaldavFailure {
  /// An account with this address and username is connected already.
  duplicate,

  /// Another server or username needs the password typed again; the server
  /// never sends the one it keeps anywhere else.
  passwordRequired,

  /// Somebody else changed the account while the server tried the
  /// connection; nothing is saved.
  accountChanged,

  /// The account answered, but has no calendars.
  noCalendars,

  /// The account was removed meanwhile.
  gone,

  /// The account no longer has the calendar.
  calendarGone,

  /// The account no longer has the reminder list.
  listGone,

  /// A person chosen for a list is no longer in the household.
  assigneeUnknown,

  /// People were chosen for a list whose entries go to shopping.
  assigneeNotTasks,

  /// The events changed between counting and filling in.
  changed,

  /// The address does not start with `http`.
  urlInvalid,

  /// No Apple or Google calendar is connected (any more).
  notConnected,

  /// Google or Microsoft no longer takes the sign-in; it has to be
  /// connected anew.
  reauth,

  /// Outlook cannot take a series with linked single changes;
  /// [CaldavException.detail] is how many.
  overrides,

  /// The foreign server refused or could not be reached;
  /// [CaldavException.detail] names its class where the server gives one.
  remote,
}

class CaldavException implements Exception {
  const CaldavException(this.failure, [this.detail]);

  final CaldavFailure failure;

  /// For [CaldavFailure.remote]: `HTTP 401`, `ECONNREFUSED`, `timeout` …
  final String? detail;

  @override
  String toString() => 'CaldavException(${failure.name}, $detail)';
}

/// The CalDAV accounts of the household, read and changed with the
/// administration (measured: a device gets 403 `device_credential`, a
/// member 403 `admin_required`). Refusals of the administration are
/// [AccountException], the cases of CalDAV [CaldavException].
class CaldavAccounts {
  CaldavAccounts(this._ref);

  final Ref _ref;

  Future<T> _run<T>(Future<T> Function(ApiClient api) action) =>
      _ref.read(ownAccountProvider).administered((api) async {
        try {
          return await action(api);
        } on ApiException catch (e) {
          final failure = _failureOf(e);
          if (failure != null) throw CaldavException(failure, e.detail);
          rethrow;
        }
      });

  /// The cases the page names itself. A refusal of the foreign server comes
  /// as 502 and would otherwise read as this server being away.
  static CaldavFailure? _failureOf(ApiException e) {
    final reason = e.reason;
    if (reason == 'caldav_account_exists') return CaldavFailure.duplicate;
    if (e.errorCode == 'password_required') {
      return CaldavFailure.passwordRequired;
    }
    if (reason == 'caldav_account_changed') return CaldavFailure.accountChanged;
    if (reason == 'caldav_no_calendars' || reason == 'apple_no_calendars') {
      return CaldavFailure.noCalendars;
    }
    if (reason == 'apple_url_invalid') return CaldavFailure.urlInvalid;
    if (reason == 'apple_not_configured' ||
        reason == 'google_not_configured' ||
        reason == 'outlook_not_configured') {
      return CaldavFailure.notConnected;
    }
    if (reason == 'google_reauth_required' ||
        reason == 'outlook_reauth_required') {
      return CaldavFailure.reauth;
    }
    if (reason == 'outlook_auto_sync_overrides') return CaldavFailure.overrides;
    if (reason == 'caldav_account_not_found' ||
        reason == 'outlook_account_not_found') {
      return CaldavFailure.gone;
    }
    if (reason == 'caldav_calendar_not_found') {
      return CaldavFailure.calendarGone;
    }
    if (reason == 'caldav_reminder_list_not_found') {
      return CaldavFailure.listGone;
    }
    if (reason == 'calendar_assignee_unknown') {
      return CaldavFailure.assigneeUnknown;
    }
    if (reason == 'reminder_list_assignee_not_tasks') {
      return CaldavFailure.assigneeNotTasks;
    }
    if (reason != null && reason.startsWith('remote_')) {
      return CaldavFailure.remote;
    }
    return null;
  }

  Future<List<CaldavAccount>> accounts() => _run((api) async {
    final answer = await api.get('/calendar/caldav/accounts');
    final data = answer is Map ? answer['data'] : null;
    return [
      if (data is List)
        for (final row in data) ?CaldavAccount.of(row),
    ];
  });

  /// The calendars of [account]. With [refresh] the server asks the foreign
  /// server anew first; its short answer is then read again as usual, for
  /// the counts it leaves out.
  Future<List<CaldavCalendar>> calendars(
    CaldavAccount account, {
    bool refresh = false,
  }) => _run((api) async {
    final path = '/calendar/caldav/accounts/${account.id}/calendars';
    if (refresh) await api.get(path, query: {'refresh': 'true'});
    final answer = await api.get(path);
    final data = answer is Map ? answer['data'] : null;
    return [
      if (data is List)
        for (final row in data) ?CaldavCalendar.of(row),
    ];
  });

  /// Connects the account [draft] names; its calendars come unticked.
  Future<void> connect(CaldavDraft draft) =>
      _run((api) => api.post('/calendar/caldav/accounts', body: draft.body));

  /// Changes name, address or sign-in of [account] to [draft]; its calendars
  /// keep their ticks and its events stay. The server tries a new sign-in
  /// before it saves anything.
  Future<void> change(CaldavAccount account, CaldavDraft draft) => _run(
    (api) => api.put(
      '/calendar/caldav/accounts/${account.id}',
      body: draft.changeBody,
    ),
  );

  /// Ticks or unticks [calendar]; with [deleteEvents] the events it brought
  /// in go. Answers how many went.
  Future<int> select(
    CaldavAccount account,
    CaldavCalendar calendar, {
    required bool enabled,
    bool deleteEvents = false,
  }) async {
    final removed = await _run(
      (api) => api.patch(
        '/calendar/caldav/accounts/${account.id}/calendars',
        body: {
          'calendarUrl': calendar.url,
          'enabled': enabled,
          'deleteEvents': deleteEvents,
        },
      ),
    ).then(_removed);
    if (removed > 0) _syncDevice();
    return removed;
  }

  /// Lets the server sync every account now; the device follows. Answers
  /// the accounts that failed: the run goes on without them.
  Future<Map<int, CaldavRunFailure>> syncNow() async {
    final answer = await _run((api) => api.post('/calendar/caldav/sync'));
    _syncDevice();
    return CaldavRunFailure.ofRun(answer);
  }

  /// Removes [account]; with [deleteEvents] the events it brought in go
  /// too. Answers how many went. One removed meanwhile counts as done.
  Future<int> disconnect(
    CaldavAccount account, {
    required bool deleteEvents,
  }) async {
    final int removed;
    try {
      removed = await _run(
        (api) => api.delete(
          '/calendar/caldav/accounts/${account.id}',
          query: {'deleteEvents': '$deleteEvents'},
        ),
      ).then(_removed);
    } on CaldavException catch (e) {
      if (e.failure == CaldavFailure.gone) return 0;
      rethrow;
    }
    _syncDevice();
    return removed;
  }

  /// The reminder lists of [account]. With [refresh] the server asks the
  /// foreign server anew.
  Future<List<CaldavReminderList>> reminderLists(
    CaldavAccount account, {
    bool refresh = false,
  }) => _run((api) async {
    final answer = await api.get(
      '/calendar/caldav/accounts/${account.id}/reminder-lists',
      query: refresh ? {'refresh': 'true'} : null,
    );
    final data = answer is Map ? answer['data'] : null;
    return [
      if (data is List)
        for (final row in data) ?CaldavReminderList.of(row),
    ];
  });

  /// Changes one thing of [list]: whether it is synced, where its entries
  /// go (`tasks` or `shopping`), or who new tasks from it are assigned to.
  /// Answers how many entries stay where they were and are no longer synced.
  Future<int> setReminderList(
    CaldavAccount account,
    CaldavReminderList list, {
    bool? enabled,
    String? target,
    List<int>? assignees,
  }) => _run((api) async {
    final answer = await api.patch(
      '/calendar/caldav/accounts/${account.id}/reminder-lists',
      body: {
        'listUrl': list.url,
        'enabled': ?enabled,
        'targetModule': ?target,
        'defaultAssigneeUserIds': ?assignees,
      },
    );
    final data = answer is Map ? answer['data'] : null;
    final released = data is Map ? data['released'] : null;
    return released is int ? released : 0;
  });

  /// Lets the server sync the reminder lists of every account now; tasks
  /// and shopping on the device follow. Answers the accounts that failed.
  Future<Map<int, CaldavRunFailure>> syncReminders() async {
    final answer = await _run(
      (api) => api.post('/calendar/caldav/reminders/sync'),
    );
    _syncDevice();
    return CaldavRunFailure.ofRun(answer);
  }

  /// Why the last run with the reminder lists had errors, by account; an
  /// account that is not named had none. A server before 2.104 does not
  /// tell, which counts as none.
  Future<Map<int, CaldavRunFailure>> reminderFailures() => _run((api) async {
    final Object? answer;
    try {
      answer = await api.get('/calendar/caldav/reminders/status');
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.notFound) return const {};
      rethrow;
    }
    final data = answer is Map ? answer['data'] : null;
    final accounts = data is Map ? data['accounts'] : null;
    return {
      if (accounts is List)
        for (final row in accounts.whereType<Map>())
          if (row['id'] case final int id)
            id: ?CaldavRunFailure.of(
              row['lastErrorReason'],
              row['lastErrorParams'],
            ),
    };
  });

  /// Sets who new events from [calendar] are assigned to, the first one
  /// setting the colour.
  Future<void> setCalendarAssignees(
    CaldavCalendar calendar,
    List<int> assignees,
  ) => setDefaultAssignees('caldav', calendar.url, assignees);

  /// The people new events of a calendar of [source] (`caldav`, `google`)
  /// get, in order; the server keeps one row per calendar for all sources.
  Future<void> setDefaultAssignees(
    String source,
    String externalId,
    List<int> assignees,
  ) => _run(
    (api) => api.patch(
      '/calendar/external-calendars',
      body: {
        'source': source,
        'external_id': externalId,
        'default_assignee_user_ids': assignees,
      },
    ),
  );

  /// Counts what filling in the default people would do; [after] asks for
  /// the next page of moved events.
  Future<BackfillPage> backfillPreview({String? after}) => _run(
    (api) async => BackfillPage.of(
      await api.get(
        '/calendar/external-calendars/default-assignee-backfill',
        query: after == null ? null : {'moved_after': after},
      ),
    ),
  );

  /// Fills in the default people of every calendar on the events of
  /// [page] and moves the [moves] chosen; answers how many events got
  /// someone. Where the events changed since [page] was counted, nothing
  /// is written ([CaldavFailure.changed]).
  Future<int> backfill(BackfillPage page, List<MovedEvent> moves) async {
    final assigned = await _run((api) async {
      try {
        final answer = await api.post(
          '/calendar/external-calendars/default-assignee-backfill',
          body: {
            'expected_count': page.count,
            'expected_token': page.token,
            'moves': [
              for (final move in moves)
                {
                  'event_id': move.id,
                  'from_user_ids': move.from,
                  'to_user_ids': move.to,
                },
            ],
          },
        );
        final data = answer is Map ? answer['data'] : null;
        final assigned = data is Map ? data['assigned'] : null;
        return assigned is int ? assigned : 0;
      } on ApiException catch (e) {
        if (e.statusCode == 409 && e.reason == null) {
          throw const CaldavException(CaldavFailure.changed);
        }
        rethrow;
      }
    });
    if (assigned > 0) _syncDevice();
    return assigned;
  }

  Future<AppleStatus> appleStatus() => _run(
    (api) async => AppleStatus.of(await api.get('/calendar/apple/status')),
  );

  /// Connects the Apple calendar; the server tries it first and forgets
  /// what was sent where that fails.
  Future<void> connectApple(CaldavDraft draft) =>
      _run((api) => api.post('/calendar/apple/connect', body: draft.appleBody));

  /// Lets the server sync the Apple calendar now; the device follows.
  Future<void> syncApple() async {
    await _run((api) => api.post('/calendar/apple/sync', body: const {}));
    _syncDevice();
  }

  /// Disconnects the Apple calendar; with [deleteEvents] its events go.
  Future<void> disconnectApple({required bool deleteEvents}) async {
    await _run(
      (api) => api.delete(
        '/calendar/apple/disconnect',
        query: {'deleteEvents': '$deleteEvents'},
      ),
    );
    if (deleteEvents) _syncDevice();
  }

  /// Removes the events the Apple calendar brought in; answers how many.
  Future<int> removeAppleEvents() async {
    final removed = await _run(
      (api) => api.delete('/calendar/apple/mirrored-events'),
    ).then(_removed);
    if (removed > 0) _syncDevice();
    return removed;
  }

  Future<GoogleStatus> googleStatus() => _run(
    (api) async => GoogleStatus.of(await api.get('/calendar/google/status')),
  );

  /// The calendars of the signed-in Google account; Google is asked.
  Future<List<GoogleCalendar>> googleCalendars() => _run((api) async {
    final answer = await api.get('/calendar/google/calendars');
    final rows = answer is Map ? answer['data'] : null;
    return [
      for (final row in rows is List ? rows : const []) ?GoogleCalendar.of(row),
    ];
  });

  /// Ticks or unticks [calendar]; the server keeps that and syncs at once,
  /// so a refusal of Google after that leaves the tick as it now is.
  Future<void> selectGoogleCalendar(
    GoogleCalendar calendar, {
    required bool enabled,
  }) async {
    try {
      await _run(
        (api) => api.patch(
          '/calendar/google/calendars',
          body: {'calendarId': calendar.id, 'enabled': enabled},
        ),
      );
    } finally {
      _syncDevice();
    }
  }

  /// Lets the server sync the Google calendar now; the device follows.
  Future<void> syncGoogle() async {
    await _run((api) => api.post('/calendar/google/sync', body: const {}));
    _syncDevice();
  }

  /// Whether Yuvomi only reads from Google.
  Future<void> setGoogleReadonly(bool readonly) => _run(
    (api) => api.put('/calendar/google/readonly', body: {'readonly': readonly}),
  );

  /// Signs the Google account out; with [deleteEvents] its events go.
  Future<void> disconnectGoogle({required bool deleteEvents}) async {
    await _run(
      (api) => api.delete(
        '/calendar/google/disconnect',
        query: {'deleteEvents': '$deleteEvents'},
      ),
    );
    if (deleteEvents) _syncDevice();
  }

  /// Removes the events the Google calendar brought in; answers how many.
  Future<int> removeGoogleEvents() async {
    final removed = await _run(
      (api) => api.delete('/calendar/google/mirrored-events'),
    ).then(_removed);
    if (removed > 0) _syncDevice();
    return removed;
  }

  /// The Outlook accounts; also for an account that may read the status
  /// only, but here with the administration.
  Future<OutlookStatus> outlookStatus() => _run(
    (api) async => OutlookStatus.of(await api.get('/calendar/outlook/status')),
  );

  /// The calendars of [account] as the server keeps them; with [refresh]
  /// it asks Microsoft first.
  Future<List<OutlookCalendar>> outlookCalendars(
    OutlookAccount account, {
    bool refresh = false,
  }) => _run((api) async {
    final answer = await api.get(
      '/calendar/outlook/accounts/${account.id}/calendars',
      query: {if (refresh) 'refresh': 'true'},
    );
    final rows = answer is Map ? answer['data'] : null;
    return [
      for (final row in rows is List ? rows : const [])
        ?OutlookCalendar.of(row),
    ];
  });

  /// Whether new events may name [calendar] of [account] as their target.
  Future<void> selectOutlookCalendar(
    OutlookAccount account,
    OutlookCalendar calendar, {
    required bool enabled,
  }) => _run(
    (api) => api.patch(
      '/calendar/outlook/accounts/${account.id}/calendars',
      body: {'calendarId': calendar.id, 'enabled': enabled},
    ),
  );

  /// The calendar the events of the account's person go to; `null` ends
  /// that.
  Future<void> setOutlookAutoSync(OutlookAccount account, String? calendar) =>
      _run(
        (api) => api.put(
          '/calendar/outlook/accounts/${account.id}',
          body: {'autoSyncCalendarId': calendar},
        ),
      );

  /// The person whose visible events go to the account; `null` clears it.
  Future<void> setOutlookOwner(OutlookAccount account, int? owner) => _run(
    (api) => api.put(
      '/calendar/outlook/accounts/${account.id}',
      body: {'ownerUserId': owner},
    ),
  );

  /// Lets the server push to every Outlook account now.
  Future<void> syncOutlook() =>
      _run((api) => api.post('/calendar/outlook/sync', body: const {}));

  /// Removes [account]; events it took stay in Outlook, and events that
  /// named it lose their target, so the device reads them anew.
  Future<void> disconnectOutlook(OutlookAccount account) async {
    await _run((api) => api.delete('/calendar/outlook/accounts/${account.id}'));
    _syncDevice();
  }

  /// The members of the household, who the people of a list are chosen
  /// from.
  Future<List<HouseholdMember>> householdMembers() => _run((api) async {
    final answer = await api.get('/family/members');
    final data = answer is Map ? answer['data'] : null;
    return [
      if (data is List)
        for (final row in data)
          if (row is Map && row['id'] is int)
            (
              id: row['id'] as int,
              name: row['display_name'] is String
                  ? row['display_name'] as String
                  : '?',
            ),
    ];
  });

  static int _removed(Object? answer) {
    final data = answer is Map ? answer['data'] : null;
    final removed = data is Map ? data['removed'] : null;
    return removed is int ? removed : 0;
  }

  /// Reads the appointments anew whatever their age: a plain request would
  /// leave a calendar read a few minutes ago as it is.
  void _syncDevice() => unawaited(_ref.read(syncProvider.notifier).syncNow());
}

final caldavAccountsProvider = Provider<CaldavAccounts>(CaldavAccounts.new);
