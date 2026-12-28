@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../test/support/compare/scenario.dart';
import 'real_server.dart';
import 'routes.dart';

const _file = 'test/support/server_schema.json';

/// What a schema says for people, and what the check of a request never
/// reads.
const _prose = {
  'description', 'example', 'examples', 'default', 'deprecated', 'title', //
  'writeOnly', 'readOnly',
};

/// The schemas the real server checks a request against, for the routes the
/// app calls. The fake checks with them too; `UPDATE=1` writes them anew.
void main() {
  test('the fake knows the schemas of the real server', () async {
    final server = await RealServer.start('schema');
    Map<String, Object?> schemas;
    try {
      final answer = await server.side.send('admin', 'GET', '/openapi.json');
      schemas = schemasOf(answer.json! as Map<String, dynamic>);
      await _measureRights(server.side, schemas);
    } finally {
      await server.stop();
    }
    final now = '${const JsonEncoder.withIndent(' ').convert(schemas)}\n';
    final file = File(_file);
    if (Platform.environment['UPDATE'] == '1') file.writeAsStringSync(now);
    expect(
      file.existsSync() && file.readAsStringSync() == now,
      isTrue,
      reason: 'UPDATE=1 flutter test test_real/schema_test.dart',
    );
  });
}

Map<String, Object?> schemasOf(Map<String, dynamic> document) {
  final wanted = _calledRoutes();
  final routes = <String, Object?>{};
  final parts = <String, Object?>{};

  /// [node] without its prose; what it refers to goes to [parts].
  Object? plain(Object? node, {bool names = false}) {
    if (node is List) return [for (final entry in node) plain(entry)];
    if (node is! Map<String, dynamic>) return node;
    if (node[r'$ref'] case final String ref) {
      final name = ref.split('/').last;
      if (!parts.containsKey(name)) {
        parts[name] = null;
        var at = document as Object?;
        for (final step in ref.split('/').skip(1)) {
          at = (at! as Map<String, dynamic>)[step];
        }
        parts[name] = plain(at);
      }
      return {r'$ref': name};
    }
    return {
      for (final MapEntry(:key, :value) in node.entries)
        if (names || !_prose.contains(key))
          key: plain(
            value,
            // Below these a key is a name, `default` of the reasons as well.
            names:
                !names &&
                const {
                  'properties',
                  'patternProperties',
                  'x-reason',
                }.contains(key),
          ),
    };
  }

  final paths = document['paths'] as Map<String, dynamic>;
  for (final MapEntry(key: template, value: item) in paths.entries) {
    if (!template.startsWith('/api/v1/')) continue;
    final path = template.substring('/api/v1'.length);
    final all = item as Map<String, dynamic>;
    for (final method in const ['get', 'post', 'put', 'patch', 'delete']) {
      final operation = all[method] as Map<String, dynamic>?;
      if (operation == null) continue;
      final route = '${method.toUpperCase()} $path';
      final asked = route.replaceAll(RegExp(r'\{\w+\}'), ':p');
      if (!wanted.any((r) => covers(asked, r) || covers(r, asked))) continue;
      Map<String, Object?>? place(String place) {
        final mine = [
          for (final parameter in [
            ...?all['parameters'] as List?,
            ...?operation['parameters'] as List?,
          ].cast<Map<String, dynamic>>())
            if (parameter['in'] == place) parameter,
        ];
        if (mine.isEmpty) return null;
        return {
          'type': 'object',
          'properties': {
            for (final parameter in mine)
              parameter['name'] as String: {
                ...plain(parameter['x-accepts'] ?? parameter['schema'])!
                    as Map<String, Object?>,
                // Split at the comma before the check.
                if (parameter['explode'] == false) 'comma': true,
              },
          },
          if (mine.any((parameter) => parameter['required'] == true))
            'required': [
              for (final parameter in mine)
                if (parameter['required'] == true) parameter['name'],
            ],
        };
      }

      final body = operation['requestBody'] as Map<String, dynamic>?;
      final json = (body?['content'] as Map?)?['application/json'] as Map?;
      final schema = json?['schema'] as Map<String, dynamic>?;
      routes[route] = {
        'path': ?place('path'),
        'query': ?place('query'),
        if (schema != null && schema.isNotEmpty) ...{
          'body': plain(schema),
          if (body!['required'] == true) 'bodyRequired': true,
        },
      };
    }
  }
  return {
    'routes': {
      for (final key in routes.keys.toList()..sort()) key: routes[key],
    },
    'parts': {for (final key in parts.keys.toList()..sort()) key: parts[key]},
  };
}

/// Asks every route as somebody who lacks a right and notes at the route who
/// is turned away before the request is read: `browser` a member of the
/// household in a browser, `device` a device even of an admin, `modules` the
/// areas a member needs, `writes` those that take more than reading.
Future<void> _measureRights(Side side, Map<String, Object?> schemas) async {
  final routes = schemas['routes']! as Map<String, Object?>;
  final texts = <String, String>{};

  Future<String?> refusal(String actor, String route) async {
    final [method, template] = route.split(' ');
    final rules = (routes[route]! as Map<String, Object?>)['path'];
    final path = template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (match) {
      final rule = ((rules as Map?)?['properties'] as Map?)?[match[1]] as Map?;
      return '${sampleOf(rule)}';
    });
    final answer = await side.send(actor, method, path);
    if (answer.status != 403) return null;
    final refused = answer.json! as Map<String, dynamic>;
    final reason = refused['reason'] as String?;
    if (reason == null) return null;
    texts[reason] = refused['error'] as String;
    return reason;
  }

  // Without these the one who asks would no longer be signed in.
  final asked = [
    for (final route in routes.keys)
      if (!RegExp(r'logout|sign-out|/current$|POST /auth/setup')
          .hasMatch(route))
        route,
  ];
  void note(String route, String key, Object value) {
    final rights =
        (routes[route]! as Map<String, Object?>).putIfAbsent(
              'rights',
              () => <String, Object?>{},
            )!
            as Map<String, Object?>;
    if (key == 'modules' || key == 'writes') {
      (rights.putIfAbsent(key, () => <Object>[])! as List).add(value);
    } else {
      rights[key] = value;
    }
  }

  for (final route in asked) {
    for (final (actor, key) in const [
      ('benweb', 'browser'),
      ('ada', 'device'),
    ]) {
      final reason = await refusal(actor, route);
      if (reason != null) note(route, key, reason);
    }
  }
  final catalog = await side.send('admin', 'GET', '/permissions/catalog');
  final modules = [
    for (final module
        in ((catalog.json! as Map)['data'] as Map)['modules'] as List)
      (module as Map)['key'] as String,
  ];
  for (final module in modules) {
    for (final (level, key, wanted) in const [
      ('none', 'modules', 'module_access_denied'),
      ('read', 'writes', 'module_read_only'),
    ]) {
      final set = await side.send(
        'admin',
        'PUT',
        '/permissions/user/2',
        body: jsonEncode({
          'modules': {module: level},
          'widgets': <String, String>{},
          'capabilities': <String, String>{},
        }),
      );
      if (set.status >= 300) throw StateError(set.text);
      for (final route in asked) {
        if (await refusal('benweb', route) == wanted) note(route, key, module);
      }
    }
  }
  schemas['texts'] = {
    for (final reason in texts.keys.toList()..sort()) reason: texts[reason],
  };
}

/// A value of a path the server takes for [rule], of something nobody has.
Object sampleOf(Map<dynamic, dynamic>? rule) {
  final type = rule?['type'];
  if (type == 'integer') return 987654;
  if (rule?['enum'] case final List<dynamic> some) return some.first as Object;
  if (rule?['format'] == 'date' || '${rule?['pattern']}'.contains(r'\d{4}-')) {
    return '2027-01-01';
  }
  return 'x';
}

Set<String> _calledRoutes() => {
  // Those of the scenarios that only prepare something.
  for (final file in Directory('test_real/scenarios').listSync())
    if (file is File)
      for (final step in readScenario(file.readAsStringSync()).steps)
        step.route,
  ...appRoutes().known.keys,
  for (final line in File('test_real/variable_routes.txt').readAsLinesSync())
    if (line.startsWith(' ')) line.trim(),
};
