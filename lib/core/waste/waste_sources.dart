// The collection calendars a household has read in: a file of its waste
// company, or an address the server fetches on its own.

import 'dart:convert';

import '../areas/day_keys.dart';

/// The longest name the server takes for a calendar.
const wasteSourceNameMax = 150;

/// How often the server can be told to fetch an address, in minutes, and
/// what the app starts with. The server takes 60 to 43200.
const wasteRefreshChoices = [60, 360, 720, 1440, 10080, 43200];
const wasteRefreshDefault = 1440;

/// Why the server could not fetch a calendar from its address.
enum WasteFetchProblem {
  /// No such host, refused, or no answer in time.
  unreachable,

  /// The address leads into a private network.
  blocked,

  /// The other side answered with a status that is no success.
  status,

  /// The answer is larger than the server takes.
  tooLarge,

  /// The answer holds no calendar entry.
  noEvents,

  /// A cause the app has no words for.
  other,
}

/// The cause the server names as [reason].
WasteFetchProblem wasteFetchProblemOf(Object? reason) => switch (reason) {
  'waste_source_fetch_unreachable' => WasteFetchProblem.unreachable,
  'waste_source_fetch_blocked' => WasteFetchProblem.blocked,
  'waste_source_fetch_http_status' => WasteFetchProblem.status,
  'waste_source_fetch_too_large' => WasteFetchProblem.tooLarge,
  'waste_source_fetch_no_events' => WasteFetchProblem.noEvents,
  _ => WasteFetchProblem.other,
};

/// One calendar that was read in.
class WasteSource {
  const WasteSource({
    required this.id,
    required this.name,
    this.fromUrl = false,
    this.version = 1,
    this.coverageStart,
    this.coverageEnd,
    this.lastImport,
    this.needsRefresh = false,
    this.url,
    this.refreshMinutes,
    this.needsMapping = false,
    this.fetchProblem,
    this.failedStatus,
    this.nextAttempt,
  });

  final int id;
  final String name;

  /// Fetched by the server from an address; otherwise it came as a file.
  final bool fromUrl;

  /// Counts up with every time it is read in: the server takes a new file
  /// only for the version the preview was made for. 0 for an address
  /// nothing was read in from yet.
  final int version;

  /// The first and the last day it names; UTC midnight.
  final DateTime? coverageStart;
  final DateTime? coverageEnd;

  /// When it was last read in. An address is fetched more often than
  /// that: only a fetch that filed something counts.
  final DateTime? lastImport;

  /// It brings no collection from today on any more.
  final bool needsRefresh;

  /// The address the server fetches. The server names it only to an
  /// account that may write the waste area.
  final String? url;

  /// How often the server fetches the address, in minutes.
  final int? refreshMinutes;

  /// The address names something nobody has decided about. Until that is
  /// done the server does not fetch it on its own.
  final bool needsMapping;

  /// Why the last fetch failed; `null` when it did not. Like [url] only
  /// for an account that may write.
  final WasteFetchProblem? fetchProblem;

  /// With [WasteFetchProblem.status]: what the other side answered.
  final int? failedStatus;

  /// When the server tries the address again.
  final DateTime? nextAttempt;

  /// Something was read in from it.
  bool get everRead => version > 0;

  /// A row of `/waste/sources`, or `null` for one the app cannot read.
  static WasteSource? fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final name = row['name'];
    final kind = row['kind'];
    if (id is! int || name is! String || !row.containsKey('content_hash')) {
      return null;
    }
    if (kind != 'file' && kind != 'url') return null;
    final fromUrl = kind == 'url';
    final version = row['version'];
    // Every fetch of an address counts as an import on the server.
    final last =
        row['last_success_at'] ?? (fromUrl ? null : row['last_import_at']);
    final error = row['last_error'];
    final reason = row['last_error_reason'];
    final failed =
        (error is String && error.isNotEmpty) ||
        (reason is String && reason.isNotEmpty);
    final params = row['last_error_params'];
    final status = params is Map ? params['status'] : null;
    final url = row['url'];
    final minutes = row['refresh_interval_minutes'];
    final next = row['next_attempt_at'];
    return WasteSource(
      id: id,
      name: name,
      fromUrl: fromUrl,
      version: version is int ? version : 1,
      coverageStart: parseDayKey(row['coverage_start']),
      coverageEnd: parseDayKey(row['coverage_end']),
      lastImport: last is String ? DateTime.tryParse(last) : null,
      needsRefresh: row['needs_refresh'] == true,
      url: url is String && url.isNotEmpty ? url : null,
      refreshMinutes: minutes is int ? minutes : null,
      needsMapping: row['needs_mapping'] == 1 || row['needs_mapping'] == true,
      fetchProblem: failed ? wasteFetchProblemOf(reason) : null,
      failedStatus: failed && status is int ? status : null,
      nextAttempt: next is String ? DateTime.tryParse(next) : null,
    );
  }
}

/// The calendars among the rows of the area, by name.
List<WasteSource> wasteSourcesOf(Iterable<Map<String, dynamic>> rows) {
  final sources = [for (final row in rows) ?WasteSource.fromRow(row)];
  return sources..sort((a, b) {
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return byName != 0 ? byName : a.id.compareTo(b.id);
  });
}

/// What fetching an address came to.
enum WasteRefreshOutcome {
  /// Every wording was decided before: the calendar is read in.
  committed,

  /// The address gives what is read in already.
  unchanged,

  /// It names something nobody has decided about. Nothing is read in.
  needsMapping,

  /// The fetch failed. What was read in before stays.
  failed,
}

/// The answer to subscribing to an address and to fetching one by hand.
class WasteRefresh {
  const WasteRefresh({
    required this.outcome,
    required this.source,
    this.added = 0,
    this.changed = 0,
    this.removed = 0,
    this.problem,
  });

  final WasteRefreshOutcome outcome;

  /// The calendar as the answer names it.
  final WasteSource source;

  /// With [WasteRefreshOutcome.committed]: how many collections are new,
  /// on another day or gone.
  final int added;
  final int changed;
  final int removed;

  /// With [WasteRefreshOutcome.failed]: why.
  final WasteFetchProblem? problem;

  /// The answer of `POST /waste/sources` and of `…/refresh`; `null` where
  /// it is none.
  static WasteRefresh? fromJson(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! Map<String, dynamic>) return null;
    final row = data['source'];
    final source = row is Map<String, dynamic>
        ? WasteSource.fromRow(row)
        : null;
    final outcome = switch (data['outcome']) {
      'committed' => WasteRefreshOutcome.committed,
      'unchanged' => WasteRefreshOutcome.unchanged,
      'needs_mapping' => WasteRefreshOutcome.needsMapping,
      'error' => WasteRefreshOutcome.failed,
      _ => null,
    };
    if (source == null || outcome == null) return null;
    final diff = data['diff'];
    int count(String key) {
      final value = diff is Map ? diff[key] : null;
      return value is int ? value : 0;
    }

    return WasteRefresh(
      outcome: outcome,
      source: source,
      added: count('added'),
      changed: count('changed'),
      removed: count('removed'),
      problem: outcome == WasteRefreshOutcome.failed
          ? wasteFetchProblemOf(data['reason'])
          : null,
    );
  }
}

/// What keeps an address from being subscribed to as the sheet stands.
enum WasteUrlProblem { nameMissing, urlMissing, urlInvalid }

/// A calendar to subscribe to, as its sheet holds it.
class WasteUrlDraft {
  const WasteUrlDraft({
    this.name = '',
    this.url = '',
    this.minutes = wasteRefreshDefault,
  });

  final String name;
  final String url;

  /// How often the server fetches the address.
  final int minutes;

  String get trimmedName => name.trim();
  String get trimmedUrl => url.trim();

  /// Whether the server takes `http://` is for it to say: the app only
  /// asks for an address of the web.
  Set<WasteUrlProblem> get problems {
    final uri = Uri.tryParse(trimmedUrl);
    final typed = trimmedUrl.replaceFirst(RegExp(r'^https?://'), '');
    return {
      if (trimmedName.isEmpty) WasteUrlProblem.nameMissing,
      if (typed.isEmpty)
        WasteUrlProblem.urlMissing
      else if (uri == null ||
          (uri.scheme != 'http' && uri.scheme != 'https') ||
          uri.host.isEmpty)
        WasteUrlProblem.urlInvalid,
    };
  }

  /// What the server gets.
  Map<String, dynamic> get body => {
    'name': trimmedName,
    'url': trimmedUrl,
    'refresh_interval_minutes': minutes,
  };

  /// Tells one content from another: the same one sent again is the same
  /// try.
  String get print => jsonEncode(body);

  WasteUrlDraft copyWith({String? name, String? url, int? minutes}) =>
      WasteUrlDraft(
        name: name ?? this.name,
        url: url ?? this.url,
        minutes: minutes ?? this.minutes,
      );
}
