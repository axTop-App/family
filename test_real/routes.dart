import 'dart:io';

import 'real_server.dart';

final _call = RegExp(r'\.(get|post|put|patch|delete|getBytes)\(\s*');

/// The text of the Dart literal at [i] of [s], `\u0000` for whatever it
/// takes in; `null` where none begins there.
String? _literal(String s, int i) {
  final out = StringBuffer();
  var any = false;
  while (true) {
    while (i < s.length && ' \n\t'.contains(s[i])) {
      i++;
    }
    if (i >= s.length || (s[i] != "'" && s[i] != '"')) {
      return any ? '$out' : null;
    }
    any = true;
    final quote = s[i++];
    while (s[i] != quote) {
      if (s[i] == r'\') {
        out.write(s[i + 1]);
        i += 2;
      } else if (s[i] == r'$') {
        i++;
        if (s[i] == '{') {
          var depth = 1;
          i++;
          while (depth > 0) {
            if (s[i] == '{') depth++;
            if (s[i] == '}') depth--;
            i++;
          }
        } else {
          while (RegExp(r'\w').hasMatch(s[i])) {
            i++;
          }
        }
        out.write('\u0000');
      } else {
        out.write(s[i++]);
      }
    }
    i++;
  }
}

/// Every route the app calls, `METHOD /path/:p` to the places in `lib/`.
/// Calls whose path is a variable come under [unknown], as `file METHOD`
/// with how many there are.
({Map<String, List<String>> known, Map<String, int> unknown}) appRoutes() {
  final known = <String, List<String>>{};
  final unknown = <String, int>{};
  final files = [
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File &&
          file.path.endsWith('.dart') &&
          !file.path.endsWith('.g.dart') &&
          !file.path.contains('/l10n/'))
        file,
  ]..sort((a, b) => a.path.compareTo(b.path));
  for (final file in files) {
    // A page asks the parts of `core/`, never the server itself.
    final page = file.path.contains('lib/features/');
    final s = file.readAsStringSync();
    for (final match in _call.allMatches(s)) {
      final method = match[1] == 'getBytes' ? 'GET' : match[1]!.toUpperCase();
      final path = _literal(s, match.end);
      if (path != null && path.startsWith('/')) {
        final route = path
            .split('?')
            .first
            .split('/')
            .map((part) => part.contains('\u0000') ? ':p' : part)
            .join('/');
        final line = '\n'.allMatches(s.substring(0, match.start)).length + 1;
        known.putIfAbsent('$method $route', () => []).add('${file.path}:$line');
      } else if (!page &&
          RegExp(
            r'(api|client|admin)$',
            caseSensitive: false,
          ).hasMatch(s.substring(0, match.start).trimRight())) {
        unknown.update(
          '${file.path} $method',
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
    }
  }
  return (known: known, unknown: unknown);
}

/// Every word that stands as a text of its own in `lib/`: the names of the
/// fields the app may read or send.
Set<String> appWords() {
  final word = RegExp(r"'([\w-]+)'");
  return {
    for (final file in Directory('lib').listSync(recursive: true))
      if (file is File && file.path.endsWith('.dart'))
        for (final match in word.allMatches(file.readAsStringSync())) match[1]!,
  };
}

/// Whether the route [asked] of a scenario is the [route] of the app: `:p`
/// stands for anything.
bool covers(String asked, String route) {
  if (asked == route) return true;
  final a = asked.split('/');
  final b = route.split('/');
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i] && b[i] != ':p') return false;
  }
  return true;
}

/// Every reason the code of the server names for not doing something, read
/// from its image.
Future<Set<String>> reasonsOfServer() async {
  final read = await Process.run('docker', [
    'run', '--rm', '--entrypoint', 'sh', image, '-c', //
    r"find server modules \( -name '*.js' -o -name '*.ts' \) -print0 "
        '| xargs -0 cat',
  ]);
  if (read.exitCode != 0) throw StateError('${read.stderr}');
  final code = read.stdout as String;
  return {
    for (final pattern in [
      RegExp('''reason\\s*[:=]\\s*['"]([a-z_0-9]+)['"]'''),
      // Handed to a helper that answers with it.
      RegExp(
        r'(?:problem|fail|refuse|refused|refusal|conflict|gone|bad)\w*\('
        '''[^)]*?['"]([a-z]+(?:_[a-z0-9]+)+)['"]''',
      ),
    ])
      for (final match in pattern.allMatches(code)) match[1]!,
  };
}
