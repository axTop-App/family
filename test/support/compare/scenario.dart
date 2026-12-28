import 'dart:convert';

/// One request of a scenario, as a line of its file:
///
///     ben POST /shopping {"name":"Woche"} > list
///     ben GET /shopping/{list}/items
///     admin PUT /preferences {"region":7} !400
///
/// Who asks, the method, the path with its query, the body as JSON, the
/// status the real server is meant to answer (`!400`; a success unless
/// named) and the names under which later lines find an id (`> list` for
/// `data.id`, `> item=data.items.0.id` for another place). `^name` sends an
/// `Idempotency-Key`. A line that begins with a blank goes on with the one
/// before; `#` begins a comment.
class Step {
  Step({
    required this.line,
    required this.actor,
    required this.method,
    required this.path,
    required this.body,
    required this.status,
    required this.captures,
    required this.key,
  });

  final int line;
  final String actor;
  final String method;
  final String path;
  final String? body;
  final int? status;

  /// A [status] that lets the real server answer as it likes (`!` alone).
  static const anything = -1;
  final Map<String, String> captures;
  final String? key;

  /// The route: the path without its query, every name in it as `:p`.
  String get route => '$method ${routeOf(path)}';
}

/// [path] without its query, with `:p` for whatever a name stands for.
String routeOf(String path) => path
    .split('?')
    .first
    .split('/')
    .map(
      (part) => part.contains('{') || int.tryParse(part) != null ? ':p' : part,
    )
    .join('/');

final _step = RegExp(r'^(\w+)\s+(GET|POST|PUT|PATCH|DELETE)\s+(\S+)\s*(.*)$');

/// The steps of a scenario file, the settings it asks of the fake
/// (`fake <name>` lines, by the number of the step they stand before), and
/// how the real server is set up for it (`env NAME=value` lines).
({List<Step> steps, Map<int, List<String>> settings, Map<String, String> env})
readScenario(String text) {
  final joined = <(int, String)>[];
  for (final (index, raw) in text.split('\n').indexed) {
    if (raw.trim().isEmpty || raw.trimLeft().startsWith('#')) continue;
    if (raw.startsWith(RegExp(r'\s')) && joined.isNotEmpty) {
      final (line, before) = joined.removeLast();
      joined.add((line, '$before ${raw.trim()}'));
    } else {
      joined.add((index + 1, raw.trim()));
    }
  }
  final steps = <Step>[];
  final settings = <int, List<String>>{};
  final env = <String, String>{};
  for (final (line, text) in joined) {
    if (text.startsWith('env ')) {
      final cut = text.indexOf('=');
      env[text.substring(4, cut)] = text.substring(cut + 1);
      continue;
    }
    if (text.startsWith('fake ')) {
      settings.putIfAbsent(steps.length, () => []).add(text.substring(5));
      continue;
    }
    final match = _step.firstMatch(text);
    if (match == null) throw FormatException('Line $line: $text');
    var rest = match[4]!;
    final captures = <String, String>{};
    final names = RegExp(r'\s*>\s*([\w=.,\s]+)$').firstMatch(rest);
    if (names != null) {
      rest = rest.substring(0, names.start);
      for (final name in names[1]!.split(',')) {
        final parts = name.trim().split('=');
        captures[parts[0]] = parts.length > 1 ? parts[1] : 'data.id';
      }
    }
    int? status;
    String? key;
    for (var again = true; again;) {
      again = false;
      final wanted = RegExp(r'\s*!(\d{3})?$').firstMatch(rest);
      if (wanted != null) {
        status = wanted[1] == null ? Step.anything : int.parse(wanted[1]!);
        rest = rest.substring(0, wanted.start);
        again = true;
      }
      final named = RegExp(r'\s*\^(\w+)$').firstMatch(rest);
      if (named != null) {
        key = named[1];
        rest = rest.substring(0, named.start);
        again = true;
      }
    }
    rest = rest.trim();
    if (rest.isNotEmpty && !rest.startsWith('{') && !rest.startsWith('[')) {
      throw FormatException('Line $line: what is "$rest"?');
    }
    steps.add(
      Step(
        line: line,
        actor: match[1]!,
        method: match[2]!,
        path: match[3]!,
        body: rest.isEmpty ? null : rest,
        status: status,
        captures: captures,
        key: key,
      ),
    );
  }
  return (steps: steps, settings: settings, env: env);
}

String _two(int n) => '$n'.padLeft(2, '0');

String _day(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// Puts what the names stand for into [text]: the ids of earlier answers in
/// [names], and the days around [now] (`{today}`, `{today-3}`, `{month}`,
/// `{month+1}`, `{year}`, and `{at+2}`, the moment in two hours in UTC).
///
/// A string of a body that is nothing but a name becomes a number where the
/// name stands for one.
String fill(String text, Map<String, Object?> names, DateTime now) {
  String? named(String name) {
    // `{x201}`: as many letters. `{rows501}`: as many lines of a table.
    if (RegExp(r'^x(\d+)$').firstMatch(name) case final long?) {
      return 'x' * int.parse(long[1]!);
    }
    if (RegExp(r'^rows(\d+)$').firstMatch(name) case final long?) {
      return '2026-01-01,2026-01-03\n' * int.parse(long[1]!);
    }
    final day = RegExp(r'^(today|month|year|at|monday)([+-]\d+)?$')
        .firstMatch(name);
    if (day != null) {
      final by = int.parse(day[2] ?? '0');
      switch (day[1]) {
        case 'today':
          return _day(DateTime(now.year, now.month, now.day + by));
        case 'monday':
          return _day(
            DateTime(now.year, now.month, now.day - now.weekday + 1 + by),
          );
        case 'month':
          return _day(DateTime(now.year, now.month + by)).substring(0, 7);
        case 'year':
          return '${now.year + by}';
        default:
          final at = now.toUtc().add(Duration(hours: by));
          return '${_day(at)}T${_two(at.hour)}:00:00Z';
      }
    }
    return names.containsKey(name) ? '${names[name]}' : null;
  }

  return text
      .replaceAllMapped(RegExp(r'"\{([\w+-]+)\}"(\s*:)?'), (match) {
        // The name of a field stays a text, also if it is a number.
        if (match[2] != null) {
          return '"${named(match[1]!) ?? '{${match[1]}}'}"${match[2]}';
        }
        final value = names[match[1]];
        if (value != null && value is! String) return jsonEncode(value);
        final string = named(match[1]!);
        return string == null ? match[0]! : jsonEncode(string);
      })
      .replaceAllMapped(
        RegExp(r'\{([a-z][\w+-]*)\}'),
        (match) => named(match[1]!) ?? match[0]!,
      );
}

/// What stands at [place] (`data.items.0.id`) of an answer.
Object? at(Object? answer, String place) {
  var here = answer;
  for (final part in place.split('.')) {
    here = switch (here) {
      final Map<Object?, Object?> map => map[part],
      final List<Object?> list
          when int.tryParse(part) != null && int.parse(part) < list.length =>
        list[int.parse(part)],
      _ => null,
    };
  }
  return here;
}
