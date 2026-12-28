import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';

/// The services a household channel sends through.
enum ChannelService {
  gotify('gotify'),
  ntfy('ntfy'),
  webhook('webhook'),
  email('email');

  const ChannelService(this.wire);

  final String wire;

  static ChannelService? of(Object? value) {
    for (final service in values) {
      if (service.wire == value) return service;
    }
    return null;
  }

  /// Whether the channel posts to an address of its own.
  bool get hasUrl => this != email;
}

/// How ntfy asks to be let in.
enum NtfyAuth {
  none('none'),
  token('token'),
  basic('basic');

  const NtfyAuth(this.wire);

  final String wire;

  static NtfyAuth of(Object? value) =>
      values.where((a) => a.wire == value).firstOrNull ?? none;
}

/// The priorities ntfy knows, lowest first.
const ntfyPriorities = ['min', 'low', 'default', 'high', 'urgent'];

/// The placeholders a webhook template may hold.
const webhookPlaceholders = ['title', 'body', 'url', 'tag'];

/// A channel of the household, as `GET /notifications/channels` lists it;
/// its secrets never leave the server.
class NotificationChannel {
  const NotificationChannel({
    required this.id,
    required this.service,
    required this.name,
    this.enabled = true,
    this.personal = false,
    this.config = const {},
    this.secretSet = false,
    this.lastTestAt,
    this.lastSuccessAt,
    this.lastError,
  });

  static NotificationChannel? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final service = ChannelService.of(row['provider']);
    if (id is! int || service == null) return null;
    final config = row['config'];
    final error = row['lastError'];
    return NotificationChannel(
      id: id,
      service: service,
      name: '${row['name'] ?? ''}',
      enabled: row['enabled'] == true || row['enabled'] == 1,
      personal: row['scope'] != null && row['scope'] != 'household',
      config: config is Map ? Map<String, dynamic>.from(config) : const {},
      secretSet: row['secretSet'] == true,
      lastTestAt: _moment(row['lastTestAt']),
      lastSuccessAt: _moment(row['lastSuccessAt']),
      lastError: error is String && error.trim().isNotEmpty ? error : null,
    );
  }

  final int id;
  final ChannelService service;
  final String name;
  final bool enabled;

  /// A channel of one person: the server keeps it from being changed here.
  final bool personal;
  final Map<String, dynamic> config;

  /// Whether a token or password is stored.
  final bool secretSet;
  final DateTime? lastTestAt;
  final DateTime? lastSuccessAt;

  /// Why the last test or delivery failed, as the server put it.
  final String? lastError;

  String get baseUrl => '${config['baseUrl'] ?? ''}';
  String get topic => '${config['topic'] ?? ''}';
  String get toAddress => '${config['toAddress'] ?? ''}';
  String get payloadTemplate => '${config['payloadTemplate'] ?? ''}';
  NtfyAuth get ntfyAuth => NtfyAuth.of(config['authType']);
  String get ntfyPriority {
    final value = config['priority'];
    return ntfyPriorities.contains(value) ? value as String : 'default';
  }

  int get gotifyPriority {
    final value = config['priority'];
    return value is num ? value.toInt().clamp(1, 10) : 5;
  }

  /// Where the channel delivers: an address, with the topic for ntfy.
  String get target => switch (service) {
    ChannelService.ntfy => '$baseUrl/$topic',
    ChannelService.email => toAddress,
    _ => baseUrl,
  };

  /// Why the last test failed; `null` where it went through or none ran.
  ChannelError? get failure =>
      lastError == null ? null : ChannelError.of(lastError);

  static DateTime? _moment(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;
}

/// What went wrong at a delivery, read from `lastError`.
enum ChannelProblem {
  /// The service did not let the server in.
  authRejected,

  /// The address or topic is not there.
  notFound,

  /// The service answered with another status; [ChannelError.detail].
  httpStatus,

  /// The service could not be reached; the code in [ChannelError.detail].
  unreachable,

  /// No SMTP access is set up on the server.
  noSmtp,

  /// The mail server took too long.
  timeout,

  /// The answer of the service was too large.
  tooLarge,

  /// Anything else.
  unknown,
}

class ChannelError {
  const ChannelError(this.problem, [this.detail]);

  /// Reads the sentence the server stored. Its sentences are fixed; the
  /// app says them in its own words.
  factory ChannelError.of(String? stored) {
    final text = (stored ?? '').trim();
    if (text.endsWith('authentication failed.')) {
      return const ChannelError(ChannelProblem.authRejected);
    }
    if (text.endsWith('not found.')) {
      return const ChannelError(ChannelProblem.notFound);
    }
    final status = RegExp(r'returned HTTP (\d+)').firstMatch(text);
    if (status != null) {
      return ChannelError(ChannelProblem.httpStatus, status.group(1));
    }
    if (text.startsWith('Email is not configured')) {
      return const ChannelError(ChannelProblem.noSmtp);
    }
    if (text.contains('timed out')) {
      return const ChannelError(ChannelProblem.timeout);
    }
    if (text.contains('exceeds')) {
      return const ChannelError(ChannelProblem.tooLarge);
    }
    // A network failure is stored as its code: ECONNREFUSED, ENOTFOUND …
    if (RegExp(r'^E[A-Z_]+$').hasMatch(text)) {
      return ChannelError(ChannelProblem.unreachable, text);
    }
    return const ChannelError(ChannelProblem.unknown);
  }

  final ChannelProblem problem;
  final String? detail;
}

/// What the form says before it sends anything.
enum ChannelDraftProblem {
  nameMissing,
  urlMissing,
  urlInvalid,
  topicMissing,
  tokenMissing,
  loginMissing,
  addressInvalid,
  templatePlaceholder,
  templateInvalid,
}

/// What the form holds; for a change, [editing] is the channel as it was.
class ChannelDraft {
  const ChannelDraft({
    required this.service,
    this.name = '',
    this.enabled = true,
    this.baseUrl = '',
    this.topic = '',
    this.ntfyPriority = 'default',
    this.ntfyAuth = NtfyAuth.none,
    this.token = '',
    this.username = '',
    this.password = '',
    this.gotifyPriority = 5,
    this.payloadTemplate = '',
    this.toAddress = '',
    this.editing,
  });

  factory ChannelDraft.of(NotificationChannel channel) => ChannelDraft(
    service: channel.service,
    name: channel.name,
    enabled: channel.enabled,
    baseUrl: channel.baseUrl,
    topic: channel.topic,
    ntfyPriority: channel.ntfyPriority,
    ntfyAuth: channel.ntfyAuth,
    gotifyPriority: channel.gotifyPriority,
    payloadTemplate: channel.payloadTemplate,
    toAddress: channel.toAddress,
    editing: channel,
  );

  final ChannelService service;
  final String name;
  final bool enabled;
  final String baseUrl;
  final String topic;
  final String ntfyPriority;
  final NtfyAuth ntfyAuth;

  /// The Gotify app token, the ntfy token or the webhook token: empty
  /// keeps what is stored.
  final String token;
  final String username;
  final String password;
  final int gotifyPriority;
  final String payloadTemplate;
  final String toAddress;
  final NotificationChannel? editing;

  /// Whether the stored channel had a token or password, so an empty field
  /// keeps it. Switching ntfy to another way in needs it anew.
  bool get _keepsSecret {
    final before = editing;
    if (before == null || !before.secretSet) return false;
    return service != ChannelService.ntfy || before.ntfyAuth == ntfyAuth;
  }

  /// The first thing the server would refuse, said by the app; `null` for
  /// a draft that may go.
  ChannelDraftProblem? check() {
    if (name.trim().isEmpty) return ChannelDraftProblem.nameMissing;
    if (service.hasUrl) {
      final url = baseUrl.trim();
      if (url.isEmpty) return ChannelDraftProblem.urlMissing;
      final parsed = Uri.tryParse(url);
      if (parsed == null ||
          !const {'http', 'https'}.contains(parsed.scheme) ||
          parsed.host.isEmpty) {
        return ChannelDraftProblem.urlInvalid;
      }
    }
    switch (service) {
      case ChannelService.gotify:
        if (token.trim().isEmpty && !_keepsSecret) {
          return ChannelDraftProblem.tokenMissing;
        }
      case ChannelService.ntfy:
        if (topic.trim().isEmpty) return ChannelDraftProblem.topicMissing;
        if (ntfyAuth == NtfyAuth.token &&
            token.trim().isEmpty &&
            !_keepsSecret) {
          return ChannelDraftProblem.tokenMissing;
        }
        if (ntfyAuth == NtfyAuth.basic &&
            (username.trim().isEmpty || password.isEmpty) &&
            !_keepsSecret) {
          return ChannelDraftProblem.loginMissing;
        }
      case ChannelService.webhook:
        return templateProblem(payloadTemplate);
      case ChannelService.email:
        if (!_isAddress(toAddress.trim())) {
          return ChannelDraftProblem.addressInvalid;
        }
    }
    return null;
  }

  /// What `POST` or `PUT /notifications/channels` takes. Secrets go only
  /// where a field holds one.
  Map<String, dynamic> get body {
    final secrets = <String, dynamic>{};
    final config = <String, dynamic>{};
    if (service.hasUrl) config['baseUrl'] = baseUrl.trim();
    switch (service) {
      case ChannelService.gotify:
        config['priority'] = gotifyPriority;
        if (token.trim().isNotEmpty) secrets['appToken'] = token.trim();
      case ChannelService.ntfy:
        config
          ..['topic'] = topic.trim()
          ..['priority'] = ntfyPriority
          ..['authType'] = ntfyAuth.wire;
        if (ntfyAuth == NtfyAuth.token && token.trim().isNotEmpty) {
          secrets['token'] = token.trim();
        }
        if (ntfyAuth == NtfyAuth.basic) {
          if (username.trim().isNotEmpty) {
            secrets['username'] = username.trim();
          }
          if (password.isNotEmpty) secrets['password'] = password;
        }
      case ChannelService.webhook:
        config['payloadTemplate'] = payloadTemplate.trim();
        if (token.trim().isNotEmpty) secrets['token'] = token.trim();
      case ChannelService.email:
        config['toAddress'] = toAddress.trim();
    }
    return {
      if (editing == null) 'provider': service.wire,
      'name': name.trim(),
      'enabled': enabled,
      'config': config,
      if (secrets.isNotEmpty) 'secrets': secrets,
    };
  }

  /// Whether the form differs from what the channel was; a new one from
  /// an empty form.
  bool get changed {
    final before = editing;
    if (before == null) {
      return name.trim().isNotEmpty ||
          baseUrl.trim().isNotEmpty ||
          topic.trim().isNotEmpty ||
          token.isNotEmpty ||
          username.isNotEmpty ||
          password.isNotEmpty ||
          payloadTemplate.trim().isNotEmpty ||
          toAddress.trim().isNotEmpty;
    }
    final was = ChannelDraft.of(before);
    return name != was.name ||
        enabled != was.enabled ||
        baseUrl != was.baseUrl ||
        topic != was.topic ||
        ntfyPriority != was.ntfyPriority ||
        ntfyAuth != was.ntfyAuth ||
        gotifyPriority != was.gotifyPriority ||
        payloadTemplate != was.payloadTemplate ||
        toAddress != was.toAddress ||
        token.isNotEmpty ||
        username.isNotEmpty ||
        password.isNotEmpty;
  }
}

/// What the server checks in a webhook template, checked first: only the
/// four placeholders, and with the server's sample values put in, JSON.
ChannelDraftProblem? templateProblem(String template) {
  final text = template.trim();
  if (text.isEmpty) return null;
  final placeholders = RegExp(r'\{\{\s*([a-zA-Z0-9_]+)\s*\}\}');
  for (final match in placeholders.allMatches(text)) {
    if (!webhookPlaceholders.contains(match.group(1))) {
      return ChannelDraftProblem.templatePlaceholder;
    }
  }
  // The server's own sample: quotes, a backslash, a line break.
  const sample = {
    'title': 'Yuvomi "Test"',
    'body': 'Zeile 1\nZeile 2 \\ Ende',
    'url': '/tasks',
    'tag': 'reminder-1',
  };
  final filled = text.replaceAllMapped(placeholders, (match) {
    final encoded = jsonEncode(sample[match.group(1)]);
    return encoded.substring(1, encoded.length - 1);
  });
  try {
    jsonDecode(filled);
    return null;
  } on FormatException {
    return ChannelDraftProblem.templateInvalid;
  }
}

/// One address, as the server takes it: something before and one `@`, a
/// dot inside the part after it, no space, comma or semicolon.
bool _isAddress(String value) {
  if (value.isEmpty || value.length > 254) return false;
  if (RegExp(r'[\s,;]').hasMatch(value)) return false;
  final at = value.indexOf('@');
  if (at <= 0 || value.indexOf('@', at + 1) != -1) return false;
  final domain = value.substring(at + 1);
  final dot = domain.indexOf('.');
  return dot > 0 && dot < domain.length - 1;
}

enum NotificationChannelFailure {
  /// The channel is gone meanwhile.
  gone,

  /// A channel of one person: the server changes it only there.
  personal,

  /// The address lies in a private network, which the server refuses
  /// without its switch.
  privateNetwork,

  /// The server refused the channel otherwise.
  refused,
}

class NotificationChannelException implements Exception {
  const NotificationChannelException(this.failure);

  final NotificationChannelFailure failure;

  @override
  String toString() => 'NotificationChannelException($failure)';
}

/// A test that did not arrive. The server answers 500 then and keeps the
/// reason at the channel.
class ChannelTestFailed implements Exception {
  const ChannelTestFailed();
}

/// The household channels, read and changed with the sign-in of the
/// administration.
class NotificationChannels {
  NotificationChannels(this._ref);

  final Ref _ref;

  Future<T> _run<T>(
    Future<T> Function(ApiClient api) action, {
    bool test = false,
  }) => _ref.read(ownAccountProvider).administered((api) async {
    try {
      return await action(api);
    } on ApiException catch (e) {
      // Since v2.98.0 the server names this refusal, on saving and on a
      // test alike; an older one only has the sentence (below).
      if (e.reason == 'notifications_private_network') {
        throw const NotificationChannelException(
          NotificationChannelFailure.privateNetwork,
        );
      }
      if (test && e.statusCode == 500) throw const ChannelTestFailed();
      final failure = switch (e.statusCode) {
        404 => NotificationChannelFailure.gone,
        409 => NotificationChannelFailure.personal,
        400 when e.reason == null || e.reason == 'validation' =>
          (e.message ?? '').contains('private or local network')
              ? NotificationChannelFailure.privateNetwork
              : NotificationChannelFailure.refused,
        _ => null,
      };
      if (failure != null) throw NotificationChannelException(failure);
      rethrow;
    }
  });

  Future<List<NotificationChannel>> channels() => _run((api) async {
    final answer = await api.get('/notifications/channels');
    final rows = answer is Map ? answer['data'] : null;
    return [
      if (rows is List)
        for (final row in rows) ?NotificationChannel.of(row),
    ];
  });

  /// Whether mail can go out: the server has SMTP access. `true` where it
  /// does not say.
  Future<bool> emailReady() => _run((api) async {
    final answer = await api.get('/notifications/providers');
    final rows = answer is Map ? answer['data'] : null;
    if (rows is! List) return true;
    for (final row in rows) {
      if (row is Map && row['id'] == 'email') return row['ready'] != false;
    }
    return true;
  });

  Future<void> add(ChannelDraft draft) =>
      _run((api) => api.post('/notifications/channels', body: draft.body));

  Future<void> update(NotificationChannel channel, ChannelDraft draft) => _run(
    (api) => api.put('/notifications/channels/${channel.id}', body: draft.body),
  );

  Future<void> setEnabled(
    NotificationChannel channel, {
    required bool enabled,
  }) => _run(
    (api) => api.put(
      '/notifications/channels/${channel.id}',
      body: {'enabled': enabled},
    ),
  );

  Future<void> remove(NotificationChannel channel) =>
      _run((api) => api.delete('/notifications/channels/${channel.id}'));

  /// Sends a test through [channel]; throws [ChannelTestFailed] where it
  /// did not arrive.
  Future<void> test(NotificationChannel channel) => _run(
    (api) => api.post('/notifications/channels/${channel.id}/test'),
    test: true,
  );
}

final notificationChannelsProvider = Provider<NotificationChannels>(
  NotificationChannels.new,
);
