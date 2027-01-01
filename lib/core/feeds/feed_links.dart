import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/server_version.dart';
import '../auth/session.dart';

/// A personal feed of the web app: a calendar link a calendar app
/// subscribes to, by area.
enum FeedKind {
  calendar('/calendar/feed', 'calendar'),
  birthdays('/birthdays/feed', 'calendar', switchName: 'birthdays'),
  meals('/meals/feed', 'meals', since: (2, 104)),
  inventory('/inventory/deadlines-feed', 'inventory'),
  schedule('/schedule/feed', 'schedule'),
  waste('/waste/feed', 'waste'),
  cycle('/health/cycle/feed', 'health');

  const FeedKind(this.path, this.module, {this.switchName, this.since});

  /// Where the feed is managed, below `/api/v1`.
  final String path;

  /// The module whose rights the server checks.
  final String module;

  /// The household's switch for an area within [module].
  final String? switchName;

  /// The first version of the server that has the feed, where that is later
  /// than the oldest one the app works with.
  final (int, int)? since;
}

/// The feeds whose areas the app shows to [session], in the order of the
/// web app's settings.
List<FeedKind> feedKindsFor(Session session) => [
  for (final kind in FeedKind.values)
    if (session.canRead(kind.module) &&
        (kind.switchName == null || !session.switchedOff(kind.switchName!)))
      kind,
];

/// Where a feed stands, as `GET <path>` answers it.
class FeedState {
  const FeedState({
    this.url,
    this.showAssignees = false,
    this.includeBirthdays = true,
    this.typeIds,
  });

  /// `{data: …}` of an answer; `null` and a token of `null` mean off.
  factory FeedState.of(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! Map<String, dynamic>) return const FeedState();
    final url = data['url'];
    final types = data['type_ids'];
    return FeedState(
      url: url is String && url.isNotEmpty && data['token'] != null
          ? url
          : null,
      showAssignees: data['showAssignees'] == true,
      includeBirthdays: data['includeBirthdays'] != false,
      typeIds: types is List ? [for (final t in types) ?_int(t)] : null,
    );
  }

  /// The feed's address; `null` while it is off.
  final String? url;
  bool get on => url != null;

  /// Calendar: the assigned people in each title.
  final bool showAssignees;

  /// Calendar: birthdays and name days in the feed.
  final bool includeBirthdays;

  /// Waste: the kinds of waste in the feed; `null` and an empty list mean
  /// all of them.
  final List<int>? typeIds;

  FeedState copyWith({
    bool? showAssignees,
    bool? includeBirthdays,
    List<int>? Function()? typeIds,
  }) => FeedState(
    url: url,
    showAssignees: showAssignees ?? this.showAssignees,
    includeBirthdays: includeBirthdays ?? this.includeBirthdays,
    typeIds: typeIds == null ? this.typeIds : typeIds(),
  );
}

int? _int(Object? value) => value is int ? value : null;

/// The address as the page shows it: the secret in it cut to its first six
/// signs. Copied and subscribed is the whole address.
String feedShortUrl(String url) {
  final match = RegExp(r'^(.*/)([^/]+)\.ics$').firstMatch(url);
  if (match == null) return url;
  final token = match.group(2)!;
  if (token.length <= 6) return url;
  return '${match.group(1)}${token.substring(0, 6)}….ics';
}

/// The address for a calendar app: `webcal://` instead of `http(s)://`.
Uri feedSubscribeUri(String url) =>
    Uri.parse(url.replaceFirst(RegExp(r'^https?://'), 'webcal://'));

/// A kind of waste the feed may take.
typedef WasteKind = ({int id, String name});

/// Why a change to a feed did not go through.
enum FeedFailure {
  offline,
  temporary,
  signedOut,
  readOnly,
  noAccess,
  gone,
  invalid,
}

class FeedException implements Exception {
  const FeedException(this.failure, {this.message});

  final FeedFailure failure;
  final String? message;
}

FeedException _failureOf(ApiException e) => FeedException(switch (e.kind) {
  ApiErrorKind.network || ApiErrorKind.protocol => FeedFailure.offline,
  ApiErrorKind.server || ApiErrorKind.rateLimited => FeedFailure.temporary,
  ApiErrorKind.unauthorized => FeedFailure.signedOut,
  ApiErrorKind.forbidden =>
    e.reason == 'module_read_only'
        ? FeedFailure.readOnly
        : FeedFailure.noAccess,
  ApiErrorKind.notFound => FeedFailure.gone,
  ApiErrorKind.rejected => FeedFailure.invalid,
}, message: e.message);

/// Reads and changes the account's feeds, with a connection only.
class FeedWriter {
  FeedWriter({
    required this.api,
    required this.sessionEnded,
    required this.refreshRights,
  });

  final ApiClient api;
  final Future<void> Function() sessionEnded;

  /// Reads the account's rights again, after the server refused a change
  /// the device thought allowed.
  final Future<void> Function() refreshRights;

  Future<T> _call<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      final failure = _failureOf(e);
      switch (failure.failure) {
        case FeedFailure.signedOut:
          await sessionEnded();
        case FeedFailure.readOnly || FeedFailure.noAccess:
          await refreshRights();
        default:
      }
      throw failure;
    }
  }

  /// Whether the server has the feed.
  Future<bool> offers(FeedKind kind) async => switch (kind.since) {
    null => true,
    (final major, final minor) => await serverAtLeast(api, major, minor),
  };

  Future<FeedState> read(FeedKind kind) =>
      _call(() async => FeedState.of(await api.get(kind.path)));

  /// Turns the feed on, or gives it a new address: the old one is dead.
  Future<FeedState> renew(FeedKind kind) async {
    final answer = await _call(() => api.post('${kind.path}/regenerate'));
    // The answer of the calendar carries no options; they stay as they
    // were and are read again.
    return kind == FeedKind.calendar ? read(kind) : FeedState.of(answer);
  }

  Future<void> disable(FeedKind kind) => _call(() => api.delete(kind.path));

  Future<void> calendarOptions({bool? showAssignees, bool? includeBirthdays}) =>
      _call(
        () => api.put(
          FeedKind.calendar.path,
          body: {
            'showAssignees': ?showAssignees,
            'includeBirthdays': ?includeBirthdays,
          },
        ),
      );

  /// Puts the kinds of waste of the feed; `null` for all of them.
  Future<FeedState> wasteTypes(List<int>? ids) => _call(
    () async => FeedState.of(
      await api.put('${FeedKind.waste.path}/types', body: {'type_ids': ids}),
    ),
  );

  Future<List<WasteKind>> readWasteKinds() => _call(() async {
    final answer = await api.get('/waste/types');
    return [
      if (answer case {'data': final List<dynamic> rows})
        for (final row in rows)
          if (row case {'id': final int id, 'name': final String name}
              when row['archived'] != 1 && row['archived'] != true)
            (id: id, name: name),
    ];
  });
}
