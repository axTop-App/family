@Timeout(Duration(minutes: 10))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../test/support/compare/difference.dart';
import '../test/support/compare/probe.dart';
import '../test/support/compare/scenario.dart';
import '../test/support/fake_server.dart';
import 'fake_settings.dart';
import 'real_server.dart';
import 'routes.dart';

/// Measures the fake server of the tests against a real one: the same
/// requests to both, the answers side by side. Needs Docker and the image
/// in `real_server.dart`; `flutter test` alone does not run it.
///
///     flutter test test_real/compare_test.dart
///     AREAS=shopping,tasks flutter test test_real/compare_test.dart
///
/// The report goes to `build/compare/`. Areas named `refused-*` hold what
/// the server refuses by its own rules; what it refuses anybody anywhere is
/// asked of every route by [probesOf].
void main() {
  final wanted = Platform.environment['AREAS']?.split(',');
  final onlyReal = Platform.environment['SHOW'] == 'real';
  final scenarios = [
    for (final file in Directory('test_real/scenarios').listSync())
      if (file is File && file.path.endsWith('.txt')) file,
  ]..sort((a, b) => a.path.compareTo(b.path));
  String areaOf(File file) => file.uri.pathSegments.last.split('.').first;

  Future<void> compare(String name, {required bool refusals}) async {
    final chosen = [
      for (final file in scenarios)
        // Those of `refused-*.txt` are refusals already.
        if ((wanted == null || wanted.contains(areaOf(file))) &&
            !(refusals && areaOf(file).startsWith('refused-')))
          file,
    ];
    final results = <String, _Result>{};
    final waiting = [...chosen];
    Future<void> work() async {
      while (waiting.isNotEmpty) {
        final file = waiting.removeAt(0);
        for (var left = 2; ; left--) {
          final result = await _run(
            areaOf(file),
            file.readAsStringSync(),
            onlyReal: onlyReal,
            refusals: refusals,
          );
          results[areaOf(file)] = result;
          // The services on the internet are down now and then.
          if (left == 0 || !result.reasons.contains('upstream_error')) break;
          await Future<void>.delayed(const Duration(seconds: 5));
        }
      }
    }

    // Four servers at a time: more would only make each of them slower.
    await Future.wait([for (var i = 0; i < 4; i++) work()]);
    final allowed = _Rules.read(
      refusals ? 'test_real/allowed_refusals.txt' : 'test_real/allowed.txt',
    );
    final report = _report(
      results,
      allowed,
      all: wanted == null,
      refusals: refusals,
    );
    Directory('build/compare').createSync(recursive: true);
    File('build/compare/$name.txt').writeAsStringSync(report.text);
    _writeOpen(name, report.items);
    if (wanted == null) {
      final reasons = {for (final result in results.values) ...result.reasons};
      File('build/compare/$name.reasons.txt')
          .writeAsStringSync((reasons.toList()..sort()).join('\n'));
    }
    // The test runner cuts what it prints of a failure.
    // ignore: avoid_print
    print(report.summary);
    expect(report.open, 0, reason: 'build/compare/$name.txt names them');
  }

  test(
    'the fake answers like the real server',
    () => compare('report', refusals: false),
  );
  test(
    'the fake refuses like the real server',
    () => compare('refusals', refusals: true),
  );
  test('the real server gave every reason the app tells apart', () async {
    final given = {
      for (final name in const ['report', 'refusals'])
        ...File('build/compare/$name.reasons.txt').readAsLinesSync(),
    };
    final told = appWords().intersection(await reasonsOfServer());
    final listed = {
      for (final line in File(
        'test_real/unreached_reasons.txt',
      ).readAsLinesSync())
        if (line.isNotEmpty && !line.startsWith('#'))
          if (line.split(' # ') case [final reason, _])
            reason
          else
            throw FormatException('Ohne Grund: $line'),
    };
    final open = told.difference(given).difference(listed);
    final idle = listed.where((r) => given.contains(r) || !told.contains(r));
    // ignore: avoid_print
    print(
      'Gründe, die die App unterscheidet: ${told.length}, gemessen: '
      '${told.intersection(given).length}, mit Grund nicht: ${listed.length}',
    );
    _writeOpen('reasons', [
      for (final reason in open) 'Grund nie gemessen: $reason',
      for (final reason in idle) 'Grund umsonst aufgeführt: $reason',
    ]);
    expect(open, isEmpty, reason: 'neither measured nor listed');
    expect(idle, isEmpty, reason: 'listed for nothing');
  }, skip: wanted == null ? false : 'needs every area');
}

/// What is open, one line each: `werkzeuge/nachbau.py` makes its list of it.
void _writeOpen(String name, List<String> items) =>
    File('build/compare/$name.open.txt').writeAsStringSync(
      items.map((item) => '${item.replaceAll('\n', ' ')}\n').join(),
    );

class _Result {
  /// Per route, what differs: the text of the difference to the line of the
  /// scenario that showed it first.
  final differences = <(String route, Difference what, int line)>[];

  /// Steps the real server answered otherwise than the scenario says.
  final broken = <String>[];
  final asked = <String>{};

  /// Of [asked], what the real server did at least once instead of only
  /// refusing it.
  final done = <String>{};
  int steps = 0;

  /// The reasons the real server gave for what it did not do.
  final reasons = <String>{};

  static final _reason = RegExp(
    '"(?:reason|errorCode|syncReason|storage_code|rule)":"([^"]+)"',
  );

  void hear(String answer) =>
      reasons.addAll(_reason.allMatches(answer).map((match) => match[1]!));

  /// Requests with something wrong about them.
  int probes = 0;
}

/// Routes and fields that may differ, each with its reason: lines of
/// `METHOD /route place kind # why`, `*` for anything. A kind with `?`
/// differs only now and then, as thrown dice do: such a rule may be idle.
class _Rules {
  _Rules(this.rules);

  factory _Rules.read(String path) {
    final rules = <({List<String> parts, String why, String line})>[];
    final file = File(path);
    if (!file.existsSync()) return _Rules(rules);
    for (final line in file.readAsLinesSync()) {
      if (line.trim().isEmpty || line.startsWith('#')) continue;
      final cut = line.indexOf(' # ');
      if (cut < 0) throw FormatException('Ohne Grund: $line');
      final parts = line.substring(0, cut).trim().split(RegExp(r'\s+'));
      if (parts.length != 4) throw FormatException('Vier Teile: $line');
      rules.add((parts: parts, why: line.substring(cut + 3), line: line));
    }
    return _Rules(rules);
  }

  final List<({List<String> parts, String why, String line})> rules;
  final used = <String>{};

  static bool _matches(String rule, String text) =>
      RegExp('^${rule.split('*').map(RegExp.escape).join('.*')}\$')
          .hasMatch(text);

  String? why(String route, Difference what) {
    final [method, path, ...wrong] = route.split(' ');
    for (final rule in rules) {
      if (_matches(rule.parts[0], method) &&
          _matches(rule.parts[1], path) &&
          _matches(rule.parts[2], what.place.isEmpty ? '.' : what.place) &&
          _matches(rule.parts[3].replaceAll('?', ''), what.kind.name)) {
        used.add(rule.line);
        return rule.why;
      }
    }
    return null;
  }

  Iterable<String> get unused => rules
      .where((rule) => !rule.parts[3].endsWith('?'))
      .map((rule) => rule.line)
      .where((line) => !used.contains(line));
}

Future<_Result> _run(
  String area,
  String text, {
  required bool onlyReal,
  required bool refusals,
}) async {
  final result = _Result();
  final scenario = readScenario(text);
  final server = await RealServer.start(area, scenario.env);
  final log = StringBuffer();
  try {
    final fake = FakeServer()..wrongOnPurpose = true;
    final fakeSide = Side(fake.client, 'http://fake/api/v1');
    await settle(fake, server.side, fakeSide);
    final now = DateTime.now();
    final realNames = <String, Object?>{'ada': 1, 'ben': 2};
    final fakeNames = <String, Object?>{'ada': 1, 'ben': 2};
    final probed = <String>{};
    // What a probe the server let through would have been noted under: the
    // step itself is then refused, where a name may only be there once.
    final realSpare = <String, Object?>{};
    final fakeSpare = <String, Object?>{};

    /// Asks [step] with something wrong about it, once per route and wrong.
    Future<void> probe(Step step, {required bool after}) async {
      if (!refusals) return;
      for (final probe in probesOf(step)) {
        if (probe.after != after) continue;
        if (!probed.add('${step.route} ${probe.what}')) continue;
        final actor = probe.actor ?? step.actor;
        Future<Answer> ask(Side side, Map<String, Object?> names) {
          final path = fill(step.path, names, now);
          final body = step.body == null ? null : fill(step.body!, names, now);
          return side.send(
            actor,
            step.method,
            probe.path?.call(path) ?? path,
            body: probe.body == null ? body : probe.body!(body),
            key: step.key == null || after
                ? step.key
                : '${step.key}-${probed.length}',
          );
        }

        fake.clock = await _oneSecond();
        final real = await ask(server.side, realNames);
        log.writeln(
          '${step.line}: $actor ${step.method} '
          '${fill(step.path, realNames, now)} [${probe.what}] → '
          '${real.status} ${real.text}',
        );
        result
          ..probes += 1
          ..hear(real.text);
        void spare(Answer answer, Map<String, Object?> names) {
          if (answer.status >= 300) return;
          for (final MapEntry(key: name, value: place)
              in step.captures.entries) {
            if (at(answer.json, place) case final value?) names[name] = value;
          }
        }

        spare(real, realSpare);
        if (onlyReal) continue;
        become(fake, actor);
        void note(Difference what) => result.differences.add((
          '${step.route} [${probe.what}]',
          what,
          step.line,
        ));
        try {
          final other = await ask(fakeSide, fakeNames);
          spare(other, fakeSpare);
          _between(real, other).forEach(note);
        } on Object catch (e) {
          note(
            Difference(
              '',
              DifferenceKind.status,
              '${real.status} ${at(real.json, 'reason') ?? ''}'.trim(),
              'Absturz: ${'$e'.split('\n').first}',
            ),
          );
        }
      }
    }

    for (final (index, step) in scenario.steps.indexed) {
      for (final name in scenario.settings[index] ?? const <String>[]) {
        final setting = settings[name];
        if (setting == null) throw StateError('Unbekannt: fake $name');
        setting(fake);
      }
      if ('${step.body}'.contains('{mailtoken}') &&
          !realNames.containsKey('mailtoken')) {
        realNames['mailtoken'] = await tokenFromMail();
        fakeNames['mailtoken'] = fake.resetTokens.keys.lastOrNull;
      }
      result.steps++;
      result.asked.add(step.route);
      await probe(step, after: false);
      Future<Answer> ask(Side side, Map<String, Object?> names) => side.send(
        step.actor,
        step.method,
        fill(step.path, names, now),
        body: step.body == null ? null : fill(step.body!, names, now),
        key: step.key,
      );
      fake.clock = await _oneSecond();
      final real = await ask(server.side, realNames);
      log.writeln(
        '${step.line}: ${step.actor} ${step.method} '
        '${fill(step.path, realNames, now)} → ${real.status} ${real.text}',
      );
      result.hear(real.text);
      if (real.status < 300) result.done.add(step.route);
      final fine =
          step.status == Step.anything ||
          (step.status == null
              ? real.status < 300
              : real.status == step.status);
      if (!fine) {
        result.broken.add(
          '$area:${step.line} ${step.method} ${step.path} → ${real.status} '
          '${real.text.length > 300 ? real.text.substring(0, 300) : real.text}',
        );
      }
      for (final MapEntry(key: name, value: place) in step.captures.entries) {
        realNames[name] = at(real.json, place) ?? realSpare[name];
        if (realNames[name] == null) {
          result.broken.add('$area:${step.line} ohne $place für $name');
        }
      }
      if (realNames['secret'] case final String secret) {
        realNames.addAll(await codesOf(secret));
      }
      if (onlyReal) continue;
      become(fake, step.actor);
      Answer other;
      try {
        other = await ask(fakeSide, fakeNames);
      } on Object catch (e) {
        result.differences.add((
          step.route,
          Difference('', DifferenceKind.status, real.status, 'Absturz: $e'),
          step.line,
        ));
        continue;
      }
      for (final MapEntry(key: name, value: place) in step.captures.entries) {
        fakeNames[name] = at(other.json, place) ?? fakeSpare[name];
      }
      for (final code in realNames.keys.where((n) => n.startsWith('totp'))) {
        fakeNames[code] = fake.secondFactorCode;
      }
      if (!refusals) {
        result.differences.addAll([
          for (final what in _between(real, other))
            (step.route, what, step.line),
        ]);
      }
      await probe(step, after: true);
    }
  } finally {
    await server.stop();
    Directory('build/compare').createSync(recursive: true);
    File('build/compare/$area.real.log').writeAsStringSync('$log');
  }
  return result;
}

/// Rows are told apart by the second they were made in: both servers live
/// through a step in the same one. The clock both have in it.
Future<DateTime Function()> _oneSecond() async {
  final late = DateTime.now().millisecond;
  if (late > 800) {
    await Future<void>.delayed(Duration(milliseconds: 1005 - late));
  }
  final moment = DateTime.now();
  return () => moment;
}

/// How the answer [other] of the fake differs from the [real] one.
List<Difference> _between(Answer real, Answer other) {
  if (real.status != other.status) {
    return [
      Difference(
        '',
        DifferenceKind.status,
        '${real.status} ${at(real.json, 'reason') ?? ''}'.trim(),
        '${other.status} ${at(other.json, 'reason') ?? ''} '
                '${other.status >= 400 ? at(other.json, 'error') ?? '' : ''}'
            .trim(),
      ),
    ];
  }
  if (real.isJson && other.isJson) return differencesOf(real.json, other.json);
  if (real.contentType != other.contentType) {
    return [
      Difference(
        'content-type',
        DifferenceKind.value,
        real.contentType,
        other.contentType,
      ),
    ];
  }
  if (real.contentType.startsWith('text/') && real.text != other.text) {
    return [Difference('.', DifferenceKind.value, real.text, other.text)];
  }
  return const [];
}

({String text, String summary, int open, List<String> items}) _report(
  Map<String, _Result> results,
  _Rules allowed, {
  required bool all,
  required bool refusals,
}) {
  final words = appWords();
  final out = StringBuffer();
  final summary = StringBuffer();
  var open = 0;
  var openReading = 0;
  var unread = 0;
  var reasoned = 0;
  final done = <String>{};
  final items = <String>[];
  for (final area in results.keys.toList()..sort()) {
    final result = results[area]!;
    done.addAll(result.done);
    final seen = <String, int>{};
    final lines = <String>[];
    var here = 0;
    for (final (route, what, line) in result.differences) {
      final id = '$route ${what.place} ${what.kind.name}';
      seen.update(id, (count) => count + 1, ifAbsent: () => 1);
      if (seen[id]! > 1) continue;
      if (allowed.why(route, what) != null) {
        reasoned++;
        continue;
      }
      if (what.kind == DifferenceKind.missing && !words.contains(what.field)) {
        unread++;
        continue;
      }
      here++;
      if (route.startsWith('GET ')) openReading++;
      lines.add('  $area:$line $route  $what');
      items.add('$area:$line $route  $what');
    }
    open += here;
    out
      ..writeln(
        '== $area: ${result.steps} Schritte, ${result.asked.length} Routen, '
        '${refusals ? '${result.probes} Ablehnungen, ' : ''}$here offen',
      )
      ..writeAll(lines, '\n')
      ..writeln();
    summary.writeln(
      '$area: $here offen '
      '(${refusals ? '${result.probes} Proben' : '${result.steps} Schritte'})',
    );
    if (result.broken.isNotEmpty && !refusals) {
      open += result.broken.length;
      items.addAll(
        result.broken.map((step) => 'Anders ausgegangen als gedacht: $step'),
      );
      out
        ..writeln('  Schritte, die anders ausgingen als gedacht:')
        ..writeln(result.broken.map((step) => '    $step').join('\n'));
      summary.writeln('  ${result.broken.length} Schritte unerwartet');
    }
  }
  if (all && refusals) {
    final idle = allowed.unused.toList();
    open += idle.length;
    items.addAll(idle.map((line) => 'Regel ohne Treffer: $line'));
    out
      ..writeln('== Regeln, die nichts mehr treffen: ${idle.length}')
      ..writeln(idle.map((line) => '  $line').join('\n'));
  } else if (all) {
    final without = _Rules.read('test_real/not_compared.txt');
    final app = appRoutes();
    final variable = <String, List<String>>{};
    final known = <String>{...app.known.keys};
    for (final line in File(
      'test_real/variable_routes.txt',
    ).readAsLinesSync()) {
      if (line.trim().isEmpty || line.startsWith('#')) continue;
      if (line.startsWith(' ')) {
        variable.values.last.add(line.trim());
        known.add(line.trim());
      } else {
        variable[line.trim()] = [];
      }
    }
    for (final MapEntry(key: place, value: count) in app.unknown.entries) {
      if (!variable.containsKey('$place $count')) {
        open++;
        items.add('Pfad aus einer Variable, nicht aufgeführt: $place $count');
        out.writeln(items.last);
      }
    }
    final missing = [
      for (final route in known.toList()..sort())
        if (!done.any((a) => covers(a, route)) &&
            without.why(
                  route,
                  const Difference('', DifferenceKind.status, null, null),
                ) ==
                null)
          route,
    ];
    open += missing.length;
    items.addAll(missing.map((route) => 'Nie ausgeführt: $route'));
    out
      ..writeln(
        '== Routen der App, die der echte Server nie ausgeführt hat: ${missing.length}',
      )
      ..writeln(missing.map((route) => '  $route').join('\n'));
    final idle = [...allowed.unused, ...without.unused];
    open += idle.length;
    items.addAll(idle.map((line) => 'Regel ohne Treffer: $line'));
    out
      ..writeln('== Regeln, die nichts mehr treffen: ${idle.length}')
      ..writeln(idle.map((line) => '  $line').join('\n'));
    summary
      ..writeln(
        'Routen der App: ${known.length}, ohne Vergleich: ${missing.length}, '
        'mit Grund nicht vergleichbar: ${without.used.length}',
      )
      ..writeln('Regeln ohne Treffer: ${idle.length}');
  }
  summary.write(
    'Offen: $open (davon beim Lesen $openReading), mit Grund: $reasoned, '
    'Felder, die die App nicht liest: $unread',
  );
  return (
    text: '$out\n$summary\n',
    summary: '$summary',
    open: open,
    items: items,
  );
}
