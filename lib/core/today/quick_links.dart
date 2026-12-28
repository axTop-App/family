import 'dart:async';

import '../api/api_client.dart';
import '../api/api_exception.dart';

/// A link of the household for the overview, as `GET /quick-links` and the
/// overview's `quicklinks` name it.
class QuickLink {
  const QuickLink({
    required this.id,
    required this.name,
    required this.url,
    this.iconData,
    this.iconName,
    this.color,
    this.private = false,
    this.canEdit = false,
  });

  static QuickLink? of(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'];
    final name = json['name'];
    final url = json['url'];
    if (id is! int || name is! String || url is! String) return null;
    String? text(String key) => switch (json[key]) {
      final String value when value.isNotEmpty => value,
      _ => null,
    };
    return QuickLink(
      id: id,
      name: name,
      url: url,
      iconData: text('icon_data'),
      iconName: text('icon_name'),
      color: text('color'),
      private: json['visibility'] == 'private',
      canEdit: json['can_edit'] == true || json['can_edit'] == 1,
    );
  }

  final int id;
  final String name;
  final String url;

  /// A picture of its own, as a data URL.
  final String? iconData;

  /// A Lucide icon by name.
  final String? iconName;
  final String? color;

  /// Only its maker sees it.
  final bool private;

  /// The account may change and delete it: its own.
  final bool canEdit;

  /// What stands under the name: where the link leads.
  String get host => Uri.tryParse(url)?.authority ?? '';

  /// The letter on the face without picture and icon.
  String get monogram {
    for (final rune in name.runes) {
      final char = String.fromCharCode(rune);
      if (RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(char)) {
        return char.toUpperCase();
      }
    }
    return '?';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'url': url,
    'icon_data': iconData,
    'icon_name': iconName,
    'color': color,
    'visibility': private ? 'private' : 'all',
    'can_edit': canEdit,
  };
}

/// Why an address is no address for a link, as the web app checks it.
enum QuickLinkUrlProblem { empty, tooLong, protocol, malformed }

/// The longest address the server takes.
const quickLinkUrlMax = 2000;

/// An address as the web app takes it: without a scheme `https://` comes
/// before it; only http and https, with a host. Either the address to send
/// or what is wrong with it.
({String? url, QuickLinkUrlProblem? problem}) normalizeQuickLinkUrl(
  String raw,
) {
  final input = raw.trim();
  if (input.isEmpty) return (url: null, problem: QuickLinkUrlProblem.empty);
  if (input.length > quickLinkUrlMax) {
    return (url: null, problem: QuickLinkUrlProblem.tooLong);
  }
  final candidate =
      RegExp(r'^[a-z][a-z0-9+.-]*:', caseSensitive: false).hasMatch(input)
      ? input
      : 'https://$input';
  final Uri parsed;
  try {
    parsed = Uri.parse(candidate);
  } on FormatException {
    return (url: null, problem: QuickLinkUrlProblem.malformed);
  }
  if (parsed.scheme != 'http' && parsed.scheme != 'https') {
    return (url: null, problem: QuickLinkUrlProblem.protocol);
  }
  if (parsed.host.isEmpty) {
    return (url: null, problem: QuickLinkUrlProblem.malformed);
  }
  if (candidate.length > quickLinkUrlMax) {
    return (url: null, problem: QuickLinkUrlProblem.tooLong);
  }
  return (url: candidate, problem: null);
}

/// The colours the web app offers for a link (`USER_COLORS`), with the
/// one a new link starts with.
const quickLinkColors = [
  '#78808C',
  '#3B82F6',
  '#16A34A',
  '#D97706',
  '#059669',
  '#D946EF',
  '#EF4444',
  '#0891B2',
  '#EA580C',
  '#EC4899',
];
const quickLinkDefaultColor = '#0891B2';

/// What the form sends: always all six fields, as the web app does.
class QuickLinkDraft {
  const QuickLinkDraft({
    required this.name,
    required this.url,
    this.iconData,
    this.iconName,
    this.color = quickLinkDefaultColor,
    this.private = false,
  });

  factory QuickLinkDraft.of(QuickLink link) => QuickLinkDraft(
    name: link.name,
    url: link.url,
    iconData: link.iconData,
    iconName: link.iconName,
    color: link.color ?? quickLinkDefaultColor,
    private: link.private,
  );

  final String name;
  final String url;
  final String? iconData;
  final String? iconName;
  final String color;
  final bool private;

  Map<String, dynamic> toJson() => {
    'name': name.trim(),
    'url': url,
    'icon_data': iconData,
    'icon_name': iconName,
    'color': color,
    'visibility': private ? 'private' : 'all',
  };
}

/// Why a change to the links did not go through.
enum QuickLinkFailure {
  offline,
  temporary,
  signedOut,

  /// Somebody else's link.
  refused,

  /// It is gone, or private to somebody else.
  gone,

  /// The household has the most links the overview takes.
  limit,

  /// The server did not take a field; [QuickLinkException.message] says
  /// which.
  invalid,
}

class QuickLinkException implements Exception {
  const QuickLinkException(this.failure, {this.message, this.limit});

  final QuickLinkFailure failure;
  final String? message;
  final int? limit;
}

QuickLinkException _failureOf(ApiException e) => QuickLinkException(
  switch (e.kind) {
    ApiErrorKind.network || ApiErrorKind.protocol => QuickLinkFailure.offline,
    ApiErrorKind.server ||
    ApiErrorKind.rateLimited => QuickLinkFailure.temporary,
    ApiErrorKind.unauthorized => QuickLinkFailure.signedOut,
    ApiErrorKind.forbidden => QuickLinkFailure.refused,
    ApiErrorKind.notFound => QuickLinkFailure.gone,
    ApiErrorKind.rejected =>
      e.reason == 'quick_links_limit_reached'
          ? QuickLinkFailure.limit
          : e.reason == 'quick_links_link_not_found'
          ? QuickLinkFailure.gone
          : QuickLinkFailure.invalid,
  },
  message: e.message,
  limit: switch (e.params?['limit']) {
    final int limit => limit,
    _ => null,
  },
);

/// Reads and changes the household's links, with a connection only; after
/// every change a sync starts, so that "Today" follows.
class QuickLinkWriter {
  QuickLinkWriter({
    required this.api,
    required this.refresh,
    required this.sessionEnded,
  });

  final ApiClient api;
  final Future<void> Function() refresh;
  final Future<void> Function() sessionEnded;

  Future<T> _call<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      final failure = _failureOf(e);
      if (failure.failure == QuickLinkFailure.signedOut) await sessionEnded();
      throw failure;
    }
  }

  static List<QuickLink> _list(Object? answer) => [
    if (answer case {'data': final List<dynamic> rows})
      for (final row in rows) ?QuickLink.of(row),
  ];

  Future<List<QuickLink>> read() =>
      _call(() async => _list(await api.get('/quick-links')));

  /// Adds the link, or changes link [id].
  Future<void> save(QuickLinkDraft draft, {int? id}) async {
    await _call(
      () => id == null
          ? api.post('/quick-links', body: draft.toJson())
          : api.put('/quick-links/$id', body: draft.toJson()),
    );
    unawaited(refresh());
  }

  /// Deletes link [id]; one that is gone already counts as deleted.
  Future<void> delete(int id) async {
    try {
      await _call(() => api.delete('/quick-links/$id'));
    } on QuickLinkException catch (e) {
      if (e.failure != QuickLinkFailure.gone) rethrow;
    }
    unawaited(refresh());
  }

  /// Puts the links in the order of [ids], for the whole household.
  Future<List<QuickLink>> order(List<int> ids) async {
    final links = await _call(
      () async =>
          _list(await api.put('/quick-links/order', body: {'ids': ids})),
    );
    unawaited(refresh());
    return links;
  }
}
