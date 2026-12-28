import 'dart:convert';

import 'scenario.dart';

/// A step of a scenario asked once more, with one thing wrong about it: the
/// server is meant to refuse it, and how it does so is what is compared.
class Probe {
  const Probe(
    this.what, {
    this.actor,
    this.path,
    this.body,
    this.after = false,
  });

  /// What is wrong, for the report: `title=null`, `ohne Anmeldung`.
  final String what;

  /// Who asks instead.
  final String? actor;

  /// The path asked for and the body sent instead, made of those of the step.
  final String Function(String path)? path;
  final String? Function(String? body)? body;

  /// Whether it goes after the step: once more the same.
  final bool after;
}

/// An id nothing has.
const nobodysId = 987654;

/// Whatever ends the sign-in of the one who asks.
final _leaving = RegExp(
  r'logout|sign-out|/devices/current$|/me/password$|POST /auth/(setup|login)'
  r'|reset-password|/auth/2fa',
);

/// Whatever takes the code or the mail back that the step before it got.
final _renewing = RegExp(
  r'/pairing-code$|/devices/pair$|/auth/forgot-password$',
);

/// The probes of [step]: nobody signed in, each id of the path unknown, no
/// body and an empty one, each field missing, `null`, empty or an unknown
/// id, and the same once more.
List<Probe> probesOf(Step step) {
  final leaving = _leaving.hasMatch(step.route);
  final parts = step.path.split('?').first.split('/');
  Map<String, dynamic>? sent;
  if (step.body case final body?) {
    try {
      final names = {
        for (final name in RegExp(r'\{([a-z][\w+-]*)\}').allMatches(body))
          name[1]!: 1,
      };
      final read = jsonDecode(fill(body, names, DateTime.now()));
      if (read is Map<String, dynamic>) sent = read;
    } on FormatException {
      sent = null;
    }
  }
  String? Function(String?) change(void Function(Map<String, dynamic>) how) =>
      (body) {
        final all = jsonDecode(body!) as Map<String, dynamic>;
        how(all);
        return jsonEncode(all);
      };
  return [
    if (step.actor != 'nobody') const Probe('ohne Anmeldung', actor: 'nobody'),
    for (final (at, part) in parts.indexed)
      if (part.contains('{') || int.tryParse(part) != null)
        Probe(
          'unbekannt: $part',
          path: (path) {
            final [asked, ...query] = path.split('?');
            final all = asked.split('/');
            all[at] = int.tryParse(all[at]) == null && !_isDay(all[at])
                ? 'unbekannt'
                : _isDay(all[at])
                ? '2019-01-01'
                : '$nobodysId';
            return [all.join('/'), ...query].join('?');
          },
        ),
    if (step.body != null && !leaving) ...[
      Probe('ohne Inhalt', body: (_) => null),
      Probe('leerer Inhalt', body: (_) => '{}'),
    ],
    if (sent != null && !leaving)
      for (final MapEntry(key: field, :value) in sent.entries) ...[
        Probe('ohne $field', body: change((all) => all.remove(field))),
        if (value != null)
          Probe('$field=null', body: change((all) => all[field] = null)),
        if (value is String && value.isNotEmpty) ...[
          Probe('$field leer', body: change((all) => all[field] = '')),
          Probe('$field=???', body: change((all) => all[field] = '???')),
        ],
        if (value is num) ...[
          Probe('$field=-1', body: change((all) => all[field] = -1)),
          Probe('$field=0', body: change((all) => all[field] = 0)),
        ],
        if (value is int && field.endsWith('_id') ||
            value == null && field.endsWith('_id'))
          Probe(
            '$field unbekannt',
            body: change((all) => all[field] = nobodysId),
          ),
        if (value is List) ...[
          Probe('$field=[]', body: change((all) => all[field] = <Object>[])),
          Probe(
            '$field unbekannt',
            body: change((all) => all[field] = [nobodysId]),
          ),
        ],
      ],
    if (step.method != 'GET' && !leaving && !_renewing.hasMatch(step.route))
      const Probe('noch einmal', after: true),
  ];
}

bool _isDay(String part) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(part);
