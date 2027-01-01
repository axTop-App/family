import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_exception.dart';

/// How the server talks to its SMTP server.
enum EmailSecurity {
  ssl('ssl'),
  starttls('starttls'),
  none('none');

  const EmailSecurity(this.wire);

  final String wire;

  /// What the server falls back to is `starttls`, so an unknown value is it.
  static EmailSecurity of(Object? wire) => values.firstWhere(
    (security) => security.wire == wire,
    orElse: () => starttls,
  );
}

/// The fields of the SMTP access, as the server names them.
enum EmailField { host, port, secure, user, pass, fromAddress, fromName }

/// The SMTP access of the server, without its password.
class EmailConfig {
  const EmailConfig({
    this.host = '',
    this.port = 587,
    this.security = EmailSecurity.starttls,
    this.user = '',
    this.fromAddress = '',
    this.fromName = 'Yuvomi',
    this.passwordSet = false,
    this.configured = false,
    this.fromEnvironment = const {},
  });

  factory EmailConfig.of(Object? row) {
    if (row is! Map) return const EmailConfig();
    final env = row['envControlled'];
    final port = row['port'];
    return EmailConfig(
      host: _text(row['host']),
      port: port is int ? port : int.tryParse('$port') ?? 587,
      security: EmailSecurity.of(row['secure']),
      user: _text(row['user']),
      fromAddress: _text(row['fromAddress']),
      fromName: _text(row['fromName']),
      passwordSet: row['passwordSet'] == true,
      configured: row['configured'] == true,
      fromEnvironment: {
        if (env is Map)
          for (final field in EmailField.values)
            if (env[field.name] == true) field,
      },
    );
  }

  final String host;
  final int port;
  final EmailSecurity security;
  final String user;
  final String fromAddress;
  final String fromName;
  final bool passwordSet;

  /// Host and sender are set, so mail can go out.
  final bool configured;

  /// Fields the server takes from its environment: they cannot be changed
  /// here and are not sent.
  final Set<EmailField> fromEnvironment;

  bool locked(EmailField field) => fromEnvironment.contains(field);

  static String _text(Object? value) => value is String ? value : '';
}

/// What is wrong with the entries, found before anything is sent.
enum EmailDraftProblem { portInvalid, fromInvalid }

const emailPortMin = 1;
const emailPortMax = 65535;

final _address = RegExp(r'^[^\s@]+@[^\s@]+$');

/// The entries of the form, measured against what was loaded.
class EmailDraft {
  const EmailDraft({
    required this.loaded,
    this.host = '',
    this.port = '',
    this.security = EmailSecurity.starttls,
    this.user = '',
    this.password = '',
    this.fromAddress = '',
    this.fromName = '',
  });

  factory EmailDraft.of(EmailConfig config) => EmailDraft(
    loaded: config,
    host: config.host,
    port: '${config.port}',
    security: config.security,
    user: config.user,
    fromAddress: config.fromAddress,
    fromName: config.fromName,
  );

  final EmailConfig loaded;
  final String host;
  final String port;
  final EmailSecurity security;
  final String user;
  final String password;
  final String fromAddress;
  final String fromName;

  bool _free(EmailField field) => !loaded.locked(field);

  /// The checks of the web app, for the fields that are sent.
  EmailDraftProblem? check() {
    if (_free(EmailField.port)) {
      final number = int.tryParse(port.trim());
      if (number == null || number < emailPortMin || number > emailPortMax) {
        return EmailDraftProblem.portInvalid;
      }
    }
    if (_free(EmailField.fromAddress)) {
      final from = fromAddress.trim();
      if (from.isNotEmpty && !_address.hasMatch(from)) {
        return EmailDraftProblem.fromInvalid;
      }
    }
    return null;
  }

  /// What `PUT /email/config` gets: the free fields; the password only when
  /// one was typed, so an empty field keeps the stored one.
  Map<String, Object> get body => {
    if (_free(EmailField.host)) 'host': host.trim(),
    if (_free(EmailField.port) && int.tryParse(port.trim()) != null)
      'port': int.parse(port.trim()),
    if (_free(EmailField.secure)) 'secure': security.wire,
    if (_free(EmailField.user)) 'user': user.trim(),
    if (_free(EmailField.pass) && password.isNotEmpty) 'pass': password,
    if (_free(EmailField.fromAddress)) 'fromAddress': fromAddress.trim(),
    if (_free(EmailField.fromName)) 'fromName': fromName.trim(),
  };

  bool get changed {
    final before = EmailDraft.of(loaded);
    return host.trim() != before.host ||
        port.trim() != before.port ||
        security != before.security ||
        user.trim() != before.user ||
        password.isNotEmpty ||
        fromAddress.trim() != before.fromAddress ||
        fromName.trim() != before.fromName;
  }
}

/// A field the server refused, or the whole entry.
enum EmailRefusal { port, fromAddress, other }

class EmailSettingsException implements Exception {
  const EmailSettingsException(this.refusal);

  final EmailRefusal refusal;

  @override
  String toString() => 'EmailSettingsException(${refusal.name})';
}

/// How the test mail went.
enum EmailTestOutcome {
  sent,
  notConfigured,
  auth,
  connection,
  tls,
  rejected,

  /// Reached, but it never greeted (since v2.104.0).
  greeting,

  /// Reached, but it fell silent later, at a step it names (since
  /// v2.104.0).
  stalled,
  unknown,

  /// The account has no address of its own to send the test to.
  noRecipient,
}

typedef EmailTestResult = ({EmailTestOutcome outcome, String? step});

/// The server answers a test once SMTP gave up, which takes up to 5 s for
/// each of connecting, greeting and sending; it is awaited longer than a
/// usual answer.
const emailTestWait = Duration(seconds: 45);

/// The SMTP access of the server, for an admin with the administration
/// signed in.
class EmailSettings {
  EmailSettings(this._ref);

  final Ref _ref;

  Future<EmailConfig> config() => _ref
      .read(ownAccountProvider)
      .administered(
        (api) async => EmailConfig.of(_data(await api.get('/email/config'))),
      );

  Future<EmailConfig> save(EmailDraft draft) =>
      _ref.read(ownAccountProvider).administered((api) async {
        try {
          return EmailConfig.of(
            _data(await api.put('/email/config', body: draft.body)),
          );
        } on ApiException catch (e) {
          if (e.statusCode != 400) rethrow;
          throw EmailSettingsException(switch (e.reason) {
            'email_port_invalid' => EmailRefusal.port,
            'email_from_invalid' => EmailRefusal.fromAddress,
            _ => EmailRefusal.other,
          });
        }
      });

  /// Sends a test mail; [EmailTestResult] with the step for a server that
  /// fell silent.
  Future<EmailTestResult> test() => _ref.read(ownAccountProvider).administered((
    api,
  ) async {
    try {
      final result = _data(
        await api.post('/email/test', body: const {}, within: emailTestWait),
      );
      if (result is Map && result['ok'] == true) {
        return (outcome: EmailTestOutcome.sent, step: null);
      }
      final reason = result is Map ? result['reason'] : null;
      final step = result is Map ? result['step'] : null;
      final outcome = switch (reason) {
        'not_configured' => EmailTestOutcome.notConfigured,
        'auth' => EmailTestOutcome.auth,
        'connection' => EmailTestOutcome.connection,
        'tls' => EmailTestOutcome.tls,
        'rejected' => EmailTestOutcome.rejected,
        'greeting' => EmailTestOutcome.greeting,
        'stalled' when step is String => EmailTestOutcome.stalled,
        _ => EmailTestOutcome.unknown,
      };
      return (outcome: outcome, step: step is String ? step : null);
    } on ApiException catch (e) {
      if (e.statusCode == 400 && e.reason == 'email_no_recipient') {
        return (outcome: EmailTestOutcome.noRecipient, step: null);
      }
      rethrow;
    }
  });

  static Object? _data(Object? answer) => answer is Map ? answer['data'] : null;
}

final emailSettingsProvider = Provider<EmailSettings>(EmailSettings.new);
