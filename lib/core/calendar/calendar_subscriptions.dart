// The ICS subscriptions of the household, as the web app manages them under
// "ICS-Abonnements": read and written only with a connection.

import 'dart:async';

import '../api/api_client.dart';
import '../api/api_exception.dart';

/// The longest name the server takes for a subscription.
const subscriptionNameMax = 100;

/// One ICS subscription the account may see: a shared one or its own.
class CalendarSubscription {
  const CalendarSubscription({
    required this.id,
    required this.name,
    required this.color,
    this.url,
    this.shared = false,
    this.createdBy,
    this.lastSync,
    this.assignees = const [],
  });

  final int id;
  final String name;

  /// `#RRGGBB`.
  final String color;

  /// The address of the feed; `null` where the server leaves it out.
  final String? url;

  /// Seen by the whole household, not only by the one who made it.
  final bool shared;

  final int? createdBy;

  /// When the feed was last fetched; `null` before the first time.
  final DateTime? lastSync;

  /// Who new events of the feed are assigned to; the first sets the colour.
  final List<int> assignees;

  static CalendarSubscription? of(Object? row) {
    if (row is! Map<String, dynamic>) return null;
    final id = row['id'];
    final name = row['name'];
    if (id is! int || name is! String) return null;
    final color = row['color'];
    final url = row['url'];
    final by = row['created_by'];
    final last = row['last_sync'];
    final assignees = row['default_assignee_user_ids'];
    return CalendarSubscription(
      id: id,
      name: name,
      color: color is String ? color : '#3B82F6',
      url: url is String ? url : null,
      shared: row['shared'] == true || row['shared'] == 1,
      createdBy: by is int ? by : null,
      lastSync: last is String ? DateTime.tryParse(last) : null,
      assignees: [
        if (assignees is List)
          for (final id in assignees)
            if (id is int) id,
      ],
    );
  }

  /// Whether [userId] may change, sync and delete it from the app: only the
  /// one who made it. The server lets an admin do it too, but never from a
  /// device (measured).
  bool ownedBy(int? userId) => userId != null && createdBy == userId;
}

/// The subscriptions of an answer of `GET /calendar/subscriptions`, in the
/// order of the server.
List<CalendarSubscription> calendarSubscriptionsOf(Object? answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! List) throw const ApiException(ApiErrorKind.protocol);
  return [for (final row in data) ?CalendarSubscription.of(row)];
}

/// Reads the subscriptions the account may see.
Future<List<CalendarSubscription>> readCalendarSubscriptions(
  ApiClient api,
) async => calendarSubscriptionsOf(await api.get('/calendar/subscriptions'));

/// What a person fills in for a subscription.
class SubscriptionDraft {
  const SubscriptionDraft({
    required this.name,
    required this.color,
    this.url = '',
    this.shared = false,
    this.assignees = const [],
  });

  final String name;
  final String color;

  /// Only for a new one: the server keeps the address it has.
  final String url;
  final bool shared;
  final List<int> assignees;
}

/// The cases a change of a subscription, or an import, fails with.
enum SubscriptionFailure {
  /// No connection to the server.
  offline,

  /// No name, or one longer than [subscriptionNameMax].
  nameInvalid,

  /// The address is no address.
  urlInvalid,

  /// The address does not start with https:// (or webcal://).
  urlScheme,

  /// The address lies in a private network.
  privateAddress,

  /// The feed answered with a status other than success; see the param.
  httpStatus,

  /// The feed is larger than the server fetches; the param says how many MB.
  tooLarge,

  /// The calendar holds more events or repetitions than the server takes.
  tooMany,

  /// The subscription is gone; somebody deleted it meanwhile.
  gone,

  /// It belongs to somebody else.
  notOwner,

  /// The calendar chosen for an import is gone.
  calendarGone,

  /// The account may no longer write the calendar.
  notAllowed,

  /// Anything else the server refused or failed at.
  failed,
}

/// Why a change did not go through, with the number the server named for
/// [SubscriptionFailure.httpStatus] and [SubscriptionFailure.tooLarge].
class SubscriptionProblem {
  const SubscriptionProblem(this.kind, [this.param]);

  final SubscriptionFailure kind;
  final int? param;

  @override
  bool operator ==(Object other) =>
      other is SubscriptionProblem &&
      other.kind == kind &&
      other.param == param;

  @override
  int get hashCode => Object.hash(kind, param);

  @override
  String toString() => 'SubscriptionProblem($kind, $param)';
}

/// A case of a fetch the server named by [reason], with its [params].
SubscriptionProblem? _fetchProblem(Object? reason, Object? params) {
  int? number(String key) {
    final value = params is Map ? params[key] : null;
    return value is int ? value : null;
  }

  return switch (reason) {
    'calendar_ics_url_invalid' => const SubscriptionProblem(
      SubscriptionFailure.urlInvalid,
    ),
    'calendar_ics_url_scheme' => const SubscriptionProblem(
      SubscriptionFailure.urlScheme,
    ),
    'calendar_ics_private_address' => const SubscriptionProblem(
      SubscriptionFailure.privateAddress,
    ),
    'calendar_ics_http_status' => SubscriptionProblem(
      SubscriptionFailure.httpStatus,
      number('status'),
    ),
    'calendar_ics_too_large' => SubscriptionProblem(
      SubscriptionFailure.tooLarge,
      number('limit_mb'),
    ),
    'calendar_ics_too_many_events' => const SubscriptionProblem(
      SubscriptionFailure.tooMany,
    ),
    _ => null,
  };
}

/// What [error] means to the page of the subscriptions.
SubscriptionProblem subscriptionProblemOf(ApiException error) {
  final fetch = _fetchProblem(error.reason, error.params);
  if (fetch != null) return fetch;
  switch (error.reason) {
    case 'calendar_subscription_name_invalid':
      return const SubscriptionProblem(SubscriptionFailure.nameInvalid);
    case 'calendar_subscription_not_found':
      return const SubscriptionProblem(SubscriptionFailure.gone);
    case 'calendar_selected_calendar_not_found':
      return const SubscriptionProblem(SubscriptionFailure.calendarGone);
    case 'module_read_only' || 'cross_module_access' || 'module_access_denied':
      return const SubscriptionProblem(SubscriptionFailure.notAllowed);
  }
  return SubscriptionProblem(switch (error.kind) {
    ApiErrorKind.network => SubscriptionFailure.offline,
    // Without a reason: the subscription is somebody else's.
    ApiErrorKind.forbidden => SubscriptionFailure.notOwner,
    _ => SubscriptionFailure.failed,
  });
}

/// What became of filing a subscription: [problem] when it was refused,
/// otherwise [fetchProblem] when it stands but its first fetch failed.
typedef SubscriptionFiled = ({
  SubscriptionProblem? problem,
  SubscriptionProblem? fetchProblem,
});

/// Writes the subscriptions, each change at once to the server.
class SubscriptionWriter {
  SubscriptionWriter({
    required this.api,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
  });

  final ApiClient api;

  /// Reads the appointments again, as a feed brings or takes some. Started
  /// after each change, not awaited.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Files a new subscription; the server fetches its feed at once. [key]
  /// names the try: sent again, the server files it once.
  Future<SubscriptionFiled> create(
    SubscriptionDraft draft, {
    required String key,
  }) async {
    final Object? answer;
    try {
      answer = await api.post(
        '/calendar/subscriptions',
        body: {
          'name': draft.name.trim(),
          'url': draft.url.trim(),
          'color': draft.color,
          'shared': draft.shared,
          'default_assignee_user_ids': draft.assignees,
        },
        idempotencyKey: key,
      );
    } on ApiException catch (error) {
      return (problem: await _refused(error), fetchProblem: null);
    }
    unawaited(refresh());
    final fetch = answer is Map<String, dynamic> && answer['syncError'] != null
        ? _fetchProblem(answer['syncReason'], answer['syncParams']) ??
              const SubscriptionProblem(SubscriptionFailure.failed)
        : null;
    return (problem: null, fetchProblem: fetch);
  }

  /// Changes name, colour, sharing and people of [sub]; sends only what
  /// changed, and nothing where nothing did.
  Future<SubscriptionProblem?> change(
    CalendarSubscription sub,
    SubscriptionDraft draft,
  ) async {
    final body = {
      if (draft.name.trim() != sub.name) 'name': draft.name.trim(),
      if (draft.color.toUpperCase() != sub.color.toUpperCase())
        'color': draft.color,
      if (draft.shared != sub.shared) 'shared': draft.shared,
      if (!_same(draft.assignees, sub.assignees))
        'default_assignee_user_ids': draft.assignees,
    };
    if (body.isEmpty) return null;
    return _send(
      () => api.patch('/calendar/subscriptions/${sub.id}', body: body),
    );
  }

  /// Fetches the feed of [sub] now.
  Future<SubscriptionProblem?> sync(CalendarSubscription sub) => _send(
    () => api.post('/calendar/subscriptions/${sub.id}/sync', body: const {}),
  );

  /// Deletes [sub] with its appointments. One somebody deleted already is
  /// gone as asked.
  Future<SubscriptionProblem?> delete(CalendarSubscription sub) async {
    final problem = await _send(
      () => api.delete('/calendar/subscriptions/${sub.id}'),
    );
    if (problem?.kind == SubscriptionFailure.gone) {
      unawaited(refresh());
      return null;
    }
    return problem;
  }

  Future<SubscriptionProblem?> _send(Future<Object?> Function() request) async {
    try {
      await request();
    } on ApiException catch (error) {
      return _refused(error);
    }
    unawaited(refresh());
    return null;
  }

  Future<SubscriptionProblem> _refused(ApiException error) async {
    final problem = subscriptionProblemOf(error);
    if (error.kind == ApiErrorKind.unauthorized) await sessionEnded();
    if (problem.kind == SubscriptionFailure.notAllowed) await refreshRights();
    return problem;
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
