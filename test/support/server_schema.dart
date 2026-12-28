import 'dart:convert';
import 'dart:io';

/// What a request breaks of the schema the real server checks it against:
/// where, and the rule of JSON Schema.
typedef SchemaField = ({String path, String rule, String? reason});

/// Who is turned away at a route before the request is read, as measured:
/// the reasons for a member's [browser] and for a [device], the [modules]
/// one needs, and the [writes] that need more than reading.
typedef RouteRights = ({
  String? browser,
  String? device,
  List<String> modules,
  List<String> writes,
});

/// Checks requests as the real server does before a route answers
/// (`validateRequest()`, Ajv on the OpenAPI document): the schemas are the
/// server's own, taken over by `test_real/schema_test.dart`.
class ServerSchema {
  ServerSchema._(this._routes, this._parts, this.texts);

  factory ServerSchema.read() => _read ??= () {
    final all = jsonDecode(
      File('test/support/server_schema.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    return ServerSchema._(
      [
        for (final MapEntry(:key, :value)
            in (all['routes'] as Map<String, dynamic>).entries)
          _Route(key, value as Map<String, dynamic>),
      ],
      all['parts'] as Map<String, dynamic>,
      (all['texts'] as Map).cast(),
    );
  }();
  static ServerSchema? _read;

  final List<_Route> _routes;
  final Map<String, dynamic> _parts;

  /// The sentence of the server for a reason of [rightsOf].
  final Map<String, String> texts;

  _Route? _routeOf(String method, List<String> parts) {
    _Route? route;
    for (final one in _routes) {
      if (one.method != method || !one.fits(parts)) continue;
      // A path of its own goes before one with a parameter in its place.
      if (route == null || one.fixed > route.fixed) route = one;
    }
    return route;
  }

  RouteRights? rightsOf(String method, String path) {
    final rights = _routeOf(method, path.split('/'))?.schemas['rights'];
    if (rights is! Map<String, dynamic>) return null;
    return (
      browser: rights['browser'] as String?,
      device: rights['device'] as String?,
      modules: [...?rights['modules'] as List?],
      writes: [...?rights['writes'] as List?],
    );
  }

  /// The fields of a request the server refuses it for, in its order; empty
  /// where it lets it pass. [body] is the text sent, empty for none.
  List<SchemaField> refusalOf(
    String method,
    String path,
    Map<String, List<String>> query,
    String body, {
    bool isJson = true,
  }) {
    final parts = path.split('/');
    final route = _routeOf(method, parts);
    if (route == null) return const [];
    final values = {
      for (final (at, name) in route.names.indexed)
        // Those of the path that stand for something.
        // ignore: use_null_aware_elements
        if (name != null) name: Uri.decodeComponent(parts[at]),
    };
    final schemas = route.schemas;
    final found = <SchemaField>[];
    final pathSchema = schemas['path'] as Map<String, dynamic>?;
    final querySchema = schemas['query'] as Map<String, dynamic>?;
    final asked = {
      for (final MapEntry(:key, :value) in query.entries)
        key: value.length == 1 ? value.single : value,
    };
    found
      ..addAll(_nonDecimal('path', pathSchema, values))
      ..addAll(_nonDecimal('query', querySchema, asked));
    for (final (place, schema, data) in [
      ('path', pathSchema, values),
      ('query', querySchema, asked),
    ]) {
      if (schema == null) continue;
      found.addAll([
        for (final error in _check(schema, _coerced(schema, data), ''))
          (path: '$place${error.path}', rule: error.rule, reason: error.reason),
      ]);
    }
    if (schemas['body'] case final Map<String, dynamic> schema when isJson) {
      if (body.isEmpty) {
        if (schemas['bodyRequired'] == true) {
          found.add((
            path: 'body',
            rule: 'required',
            reason: _reason(_target(schema), 'required'),
          ));
        }
      } else {
        found.addAll([
          for (final error in _check(schema, jsonDecode(body), ''))
            (path: 'body${error.path}', rule: error.rule, reason: error.reason),
        ]);
      }
    }
    final seen = <String>{};
    return [
      for (final field in found)
        if (seen.add('${field.path} ${field.rule}')) field,
    ].take(10).toList();
  }

  /// An integer of the address is written with digits only.
  Iterable<SchemaField> _nonDecimal(
    String place,
    Map<String, dynamic>? schema,
    Map<String, Object?> values,
  ) sync* {
    final properties = schema?['properties'] as Map<String, dynamic>? ?? {};
    for (final MapEntry(key: name, value: rule) in properties.entries) {
      final target = _target(rule as Map<String, dynamic>);
      final types = _typesOf(target);
      if (!types.contains('integer') || types.contains('string')) continue;
      final value = values[name];
      if (value is! String) continue;
      if (!RegExp(r'^-?\d+$').hasMatch(value) ||
          !double.parse(value).isFinite) {
        yield (
          path: '$place/$name',
          rule: 'type',
          reason: _reason(target, 'type'),
        );
      }
    }
  }

  /// The texts of an address as the types their schema names.
  Map<String, Object?> _coerced(
    Map<String, dynamic> schema,
    Map<String, Object?> values,
  ) {
    final properties = schema['properties'] as Map<String, dynamic>;
    Object? read(Map<String, dynamic> rule, Object? value) {
      final target = _target(rule);
      final types = _typesOf(target);
      if (types.contains('array') && value is! List) {
        final items = rule['comma'] == true ? '$value'.split(',') : [value];
        return read(rule, items);
      }
      if (value is List) {
        final items = target['items'];
        return types.contains('array') && items is Map<String, dynamic>
            ? [for (final one in value) read(items, one)]
            : value.length == 1 && !types.contains('array')
            ? read(rule, value.single)
            : value;
      }
      if (types.isEmpty || types.contains('string')) return value;
      final text = '$value';
      if (types.contains('integer') || types.contains('number')) {
        final number = num.tryParse(text);
        if (number != null) return number;
      }
      if (types.contains('boolean')) {
        if (text == 'true' || text == '1') return true;
        if (text == 'false' || text == '0') return false;
      }
      if (types.contains('null') && text.isEmpty) return null;
      return value;
    }

    return {
      for (final MapEntry(:key, :value) in values.entries)
        key: properties[key] is Map<String, dynamic>
            ? read(properties[key] as Map<String, dynamic>, value)
            : value,
    };
  }

  Map<String, dynamic> _target(Map<String, dynamic> schema) {
    var here = schema;
    while (here[r'$ref'] is String) {
      here = _parts[here[r'$ref']] as Map<String, dynamic>;
    }
    return here;
  }

  static List<String> _typesOf(Map<String, dynamic> schema) =>
      switch (schema['type']) {
        final String one => [one],
        final List<dynamic> many => many.cast<String>(),
        _ => const [],
      };

  static String? _reason(
    Map<String, dynamic> schema,
    String rule, {
    bool fallback = true,
  }) => switch (schema['x-reason']) {
    final String reason => fallback ? reason : null,
    final Map<String, dynamic> reasons =>
      (reasons[rule] ?? (fallback ? reasons['default'] : null)) as String?,
    _ => null,
  };

  static bool _isType(String type, Object? value) => switch (type) {
    'null' => value == null,
    'boolean' => value is bool,
    'integer' => value is int || value is double && value % 1 == 0,
    'number' => value is num,
    'string' => value is String,
    'array' => value is List,
    'object' => value is Map,
    _ => throw StateError('Type $type'),
  };

  /// The rules in the order the server's checker takes them; like there the
  /// first one broken ends the check. [branch]: within an `anyOf`.
  List<SchemaField> _check(
    Map<String, dynamic> schema,
    Object? value,
    String path, {
    bool branch = false,
  }) {
    if (schema[r'$ref'] is String) {
      return _check(_target(schema), value, path, branch: branch);
    }
    List<SchemaField> broken(String rule, [String more = '']) => [
      (path: '$path$more', rule: rule, reason: _reason(schema, rule)),
    ];
    final types = _typesOf(schema);
    if (types.isNotEmpty && !types.any((type) => _isType(type, value))) {
      if (!branch) return broken('type');
      // In a branch Ajv goes on after a wrong type to the rules that go for
      // any type, unless the type has rules of its own.
      final own = types.length == 1 ? _ownRules[types.single] : null;
      final typed = _ownRules.values.expand((rules) => rules);
      return [
        ...broken('type'),
        if (!(own ?? typed).any(schema.containsKey))
          ..._anyType(schema, value, path, branch: branch),
      ];
    }
    if (value is num) {
      if (schema['maximum'] case final num top when value > top) {
        return broken('maximum');
      }
      if (schema['minimum'] case final num low when value < low) {
        return broken('minimum');
      }
      if (schema['exclusiveMaximum'] case final num top when value >= top) {
        return broken('exclusiveMaximum');
      }
      if (schema['exclusiveMinimum'] case final num low when value <= low) {
        return broken('exclusiveMinimum');
      }
      if (schema['multipleOf'] case final num step
          when (value / step - (value / step).round()).abs() > 1e-9) {
        return broken('multipleOf');
      }
    }
    if (value is String) {
      if (schema['maxLength'] case final int top
          when value.runes.length > top) {
        return broken('maxLength');
      }
      if (schema['minLength'] case final int low
          when value.runes.length < low) {
        return broken('minLength');
      }
      if (schema['pattern'] case final String pattern
          when !RegExp(pattern, unicode: true).hasMatch(value)) {
        return broken('pattern');
      }
      if (schema['format'] case final String format
          when !_hasFormat(format, value)) {
        return broken('format');
      }
    }
    final broad = _anyType(schema, value, path, branch: branch);
    if (broad.isNotEmpty) return broad;
    if (value is List) {
      if (schema['maxItems'] case final int top when value.length > top) {
        return broken('maxItems');
      }
      if (schema['minItems'] case final int low when value.length < low) {
        return broken('minItems');
      }
      if (schema['uniqueItems'] == true &&
          value.map(jsonEncode).toSet().length != value.length) {
        return broken('uniqueItems');
      }
      if (schema['items'] case final Map<String, dynamic> items) {
        for (final (at, one) in value.indexed) {
          final errors = _check(items, one, '$path/$at', branch: branch);
          if (errors.isNotEmpty) return errors;
        }
      }
    }
    if (value is Map<String, dynamic>) {
      return _object(schema, value, path, branch: branch);
    }
    return const [];
  }

  static const _ownRules = {
    'number': [
      'maximum', 'minimum', 'exclusiveMaximum', 'exclusiveMinimum', //
      'multipleOf',
    ],
    'string': ['maxLength', 'minLength', 'pattern', 'format'],
    'array': ['maxItems', 'minItems', 'uniqueItems', 'items'],
    'object': [
      'maxProperties', 'minProperties', 'required', 'dependentRequired', //
      'propertyNames', 'additionalProperties', 'properties',
      'patternProperties',
    ],
  };

  /// The rules that go for a value of any type.
  List<SchemaField> _anyType(
    Map<String, dynamic> schema,
    Object? value,
    String path, {
    required bool branch,
  }) {
    List<SchemaField> broken(String rule) => [
      (path: path, rule: rule, reason: _reason(schema, rule)),
    ];
    if (schema.containsKey('const') &&
        jsonEncode(schema['const']) != jsonEncode(value)) {
      return broken('const');
    }
    if (schema['enum'] case final List<dynamic> allowed
        when !allowed.any((one) => jsonEncode(one) == jsonEncode(value))) {
      return broken('enum');
    }
    if (schema['not'] case final Map<String, dynamic> not
        when _check(not, value, path).isEmpty) {
      return broken('not');
    }
    for (final rule in const ['anyOf', 'oneOf']) {
      if (schema[rule] case final List<dynamic> branches) {
        final all = [
          for (final one in branches.cast<Map<String, dynamic>>())
            _check(one, value, path, branch: true),
        ];
        final fine = all.where((errors) => errors.isEmpty).length;
        if (fine == 0 || rule == 'oneOf' && fine > 1) {
          return [if (fine == 0) ...all.expand((e) => e), ...broken(rule)];
        }
      }
    }
    for (final one in schema['allOf'] as List? ?? const []) {
      final errors = _check(
        one as Map<String, dynamic>,
        value,
        path,
        branch: branch,
      );
      if (errors.isNotEmpty) return errors;
    }
    return const [];
  }

  List<SchemaField> _object(
    Map<String, dynamic> schema,
    Map<String, dynamic> value,
    String path, {
    required bool branch,
  }) {
    final properties = schema['properties'] as Map<String, dynamic>? ?? {};
    List<SchemaField> broken(
      String rule, [
      String more = '',
      String? reason,
    ]) => [
      (path: '$path$more', rule: rule, reason: reason ?? _reason(schema, rule)),
    ];
    if (schema['maxProperties'] case final int top when value.length > top) {
      return broken('maxProperties');
    }
    if (schema['minProperties'] case final int low when value.length < low) {
      return broken('minProperties');
    }
    for (final name in schema['required'] as List? ?? const []) {
      if (value.containsKey(name)) continue;
      final own = properties[name];
      return broken(
        'required',
        '/$name',
        _reason(schema, 'required', fallback: false) ??
            (own is Map<String, dynamic>
                ? _reason(_target(own), 'required')
                : null),
      );
    }
    if (schema['propertyNames'] case final Map<String, dynamic> names) {
      for (final name in value.keys) {
        final errors = _check(names, name, path, branch: true);
        if (errors.isNotEmpty) return [...errors, ...broken('propertyNames')];
      }
    }
    final more = schema['additionalProperties'];
    final patterns = schema['patternProperties'] as Map<String, dynamic>? ?? {};
    bool extra(String name) =>
        !properties.containsKey(name) &&
        !patterns.keys.any((p) => RegExp(p, unicode: true).hasMatch(name));
    if (more != null && more != true) {
      for (final name in value.keys.where(extra)) {
        if (more == false) return broken('additionalProperties');
        final errors = _check(
          more as Map<String, dynamic>,
          value[name],
          '$path/$name',
          branch: branch,
        );
        if (errors.isNotEmpty) return errors;
      }
    }
    for (final MapEntry(key: name, value: rule) in properties.entries) {
      if (!value.containsKey(name) || rule is! Map<String, dynamic>) continue;
      final errors = _check(rule, value[name], '$path/$name', branch: branch);
      if (errors.isNotEmpty) return errors;
    }
    for (final MapEntry(key: pattern, value: rule) in patterns.entries) {
      for (final name in value.keys) {
        if (!RegExp(pattern, unicode: true).hasMatch(name)) continue;
        final errors = _check(
          rule as Map<String, dynamic>,
          value[name],
          '$path/$name',
          branch: branch,
        );
        if (errors.isNotEmpty) return errors;
      }
    }
    if (schema['dependentRequired'] case final Map<String, dynamic> needs) {
      for (final MapEntry(key: name, value: others) in needs.entries) {
        if (!value.containsKey(name)) continue;
        for (final other in others as List) {
          if (!value.containsKey(other)) {
            return broken('dependentRequired', '/$other');
          }
        }
      }
    }
    return const [];
  }

  static bool _hasFormat(String format, String value) {
    bool day(String text) {
      final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
      if (match == null) return false;
      final [y, m, d] = [for (var i = 1; i < 4; i++) int.parse(match[i]!)];
      final made = DateTime.utc(y, m, d);
      return m >= 1 && m <= 12 && made.month == m && made.day == d;
    }

    switch (format) {
      case 'date':
        return day(value);
      case 'date-time':
        final match = RegExp(
          r'^(\d{4}-\d{2}-\d{2})[Tt\s](\d{2}):(\d{2}):(\d{2})(\.\d+)?'
          r'([Zz]|[+-]\d{2}(:?\d{2})?)$',
        ).firstMatch(value);
        return match != null &&
            day(match[1]!) &&
            int.parse(match[2]!) <= 23 &&
            int.parse(match[3]!) <= 59 &&
            int.parse(match[4]!) <= 59;
      case 'email':
        return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value);
      case 'uri':
        return RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:\S+$').hasMatch(value);
      default:
        return true;
    }
  }
}

class _Route {
  _Route(String route, this.schemas)
    : method = route.split(' ').first,
      _parts = route.split(' ').last.split('/');

  final String method;
  final Map<String, dynamic> schemas;
  final List<String> _parts;

  /// The names of the parameters, by their place in the path.
  late final List<String?> names = [
    for (final part in _parts)
      part.startsWith('{') ? part.substring(1, part.length - 1) : null,
  ];
  late final int fixed = names.where((name) => name == null).length;

  bool fits(List<String> parts) {
    if (parts.length != _parts.length) return false;
    for (final (at, part) in parts.indexed) {
      if (names[at] == null && _parts[at] != part) return false;
      if (names[at] != null && part.isEmpty) return false;
    }
    return true;
  }
}
