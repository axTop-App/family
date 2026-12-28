import 'package:material_ui/material_ui.dart';

import 'extra_icons.dart';
import 'lucide_data.dart';

/// A name of the web app's icon picker turned into Lucide's own key, with
/// Lucide's rule: `clock-1` and `clock1` are both `Clock1`.
String lucidePascal(String name) => name.replaceAllMapped(
  RegExp(r'(\w)(\w*)(_|-|\s*)'),
  (m) => '${m[1]!.toUpperCase()}${m[2]!.toLowerCase()}',
);

/// The drawing behind [name], or `null` where Lucide 0.469 has none.
String? lucideDrawing(String? name) {
  if (name == null || name.isEmpty) return null;
  final index = lucideByPascal[lucidePascal(name)];
  return index == null ? null : lucideDrawings[index];
}

/// Whether the app can draw [name].
bool lucideKnows(String? name) => lucideDrawing(name) != null;

/// What the picker shows before anything is typed: the web app's start.
const lucideSuggestions = [
  'clapperboard', 'film', 'tv', 'music', 'headphones', 'radio', //
  'image', 'camera', 'library', 'book-open', 'newspaper', 'rss',
  'server', 'database', 'hard-drive', 'cloud', 'folder', 'files',
  'house', 'lightbulb', 'thermometer', 'plug', 'wifi', 'router',
  'shield', 'lock', 'key-round', 'user-round', 'users', 'mail',
  'message-circle', 'calendar', 'list-checks', 'shopping-cart', 'wallet',
  'chart-line', 'gamepad-2', 'dumbbell', 'heart-pulse', 'stethoscope', 'car',
  'plane', 'utensils', 'coffee', 'leaf', 'dog', 'graduation-cap', 'wrench',
];

/// How many hits the picker shows at once, as in the web app.
const lucideMaxResults = 120;

/// The hits for [term] as the web app orders them: the suggestions that
/// exist for nothing typed, else first the names that start with it, then
/// those that hold it, at most [lucideMaxResults].
List<String> searchLucide(String term, {List<String> names = lucideNames}) {
  final needle = term.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '-');
  if (needle.isEmpty) {
    final known = names.toSet();
    return [
      for (final name in lucideSuggestions)
        if (known.contains(name)) name,
    ];
  }
  final starts = <String>[];
  final contains = <String>[];
  for (final name in names) {
    if (name.startsWith(needle)) {
      starts.add(name);
    } else if (contains.length < lucideMaxResults && name.contains(needle)) {
      contains.add(name);
    }
    if (starts.length >= lucideMaxResults) break;
  }
  return [...starts, ...contains].take(lucideMaxResults).toList();
}

/// One path of a drawing.
typedef LucidePath = ({Path path, bool filled});

final _parsed = <String, List<LucidePath>>{};

/// The paths of [drawing], read once.
List<LucidePath> lucidePaths(String drawing) => _parsed.putIfAbsent(
  drawing,
  () => [
    for (final part in drawing.split('|'))
      part.startsWith('F')
          ? (path: parseSvgPath(part.substring(1)), filled: true)
          : (path: parseSvgPath(part), filled: false),
  ],
);

/// A Lucide icon of the web app's set, drawn as Lucide draws it: a stroke
/// of 2 on 24 × 24 with round ends. Draws nothing for a name Lucide 0.469
/// does not know; ask [lucideKnows] first where something else should
/// stand instead.
class LucideIcon extends StatelessWidget {
  const LucideIcon(
    this.name, {
    super.key,
    this.size,
    this.color,
    this.extra = false,
  });

  final String name;

  /// Whether the drawings the web app adds for appointments count
  /// ([extraIconDrawings]). Elsewhere the web app draws Lucide 0.469 only.
  final bool extra;

  /// Defaults to the size of the [IconTheme].
  final double? size;

  /// Defaults to the colour of the [IconTheme].
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final side = size ?? theme.size ?? 24;
    final drawing =
        (extra ? extraIconDrawings[name] : null) ?? lucideDrawing(name);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: side,
        child: drawing == null
            ? null
            : CustomPaint(
                painter: _LucidePainter(
                  lucidePaths(drawing),
                  color ?? theme.color ?? const Color(0xFF000000),
                ),
              ),
      ),
    );
  }
}

class _LucidePainter extends CustomPainter {
  _LucidePainter(this.paths, this.color);

  final List<LucidePath> paths;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    // An SVG shows nothing outside its box; one drawing of 0.469 (`save-off`)
    // has a stray stroke there.
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    for (final (:path, :filled) in paths) {
      if (filled) canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LucidePainter old) =>
      old.color != color || !identical(old.paths, paths);
}

/// Reads SVG path data: M L H V C S Q T A Z, absolute and relative, with
/// repeated arguments and compact numbers and arc flags.
Path parseSvgPath(String data) => _SvgPathReader(data).read();

class _SvgPathReader {
  _SvgPathReader(this.data);

  final String data;
  var _at = 0;
  final _path = Path();

  static final _number = RegExp(r'[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?');

  Path read() {
    var x = 0.0, y = 0.0; // current point
    var sx = 0.0, sy = 0.0; // start of the subpath
    double? cx, cy; // last control point of C/S or Q/T
    String? command;
    while (true) {
      _skip();
      if (_at >= data.length) break;
      final char = data[_at];
      if (RegExp('[MmLlHhVvCcSsQqTtAaZz]').hasMatch(char)) {
        command = char;
        _at++;
      } else if (command == null) {
        throw FormatException('path without command', data, _at);
      } else if (command == 'M') {
        command = 'L';
      } else if (command == 'm') {
        command = 'l';
      } else if (command == 'Z' || command == 'z') {
        throw FormatException('number after Z', data, _at);
      }
      final relative = command.toLowerCase() == command;
      final ox = relative ? x : 0.0, oy = relative ? y : 0.0;
      var control = false;
      switch (command.toUpperCase()) {
        case 'M':
          x = ox + _num();
          y = oy + _num();
          sx = x;
          sy = y;
          _path.moveTo(x, y);
        case 'L':
          x = ox + _num();
          y = oy + _num();
          _path.lineTo(x, y);
        case 'H':
          x = (relative ? x : 0) + _num();
          _path.lineTo(x, y);
        case 'V':
          y = (relative ? y : 0) + _num();
          _path.lineTo(x, y);
        case 'C':
          final x1 = ox + _num(), y1 = oy + _num();
          final x2 = ox + _num(), y2 = oy + _num();
          x = ox + _num();
          y = oy + _num();
          _path.cubicTo(x1, y1, x2, y2, x, y);
          (cx, cy, control) = (x2, y2, true);
        case 'S':
          final last = _lastWas('CS', command);
          final x1 = last ? 2 * x - cx! : x, y1 = last ? 2 * y - cy! : y;
          final x2 = ox + _num(), y2 = oy + _num();
          x = ox + _num();
          y = oy + _num();
          _path.cubicTo(x1, y1, x2, y2, x, y);
          (cx, cy, control) = (x2, y2, true);
        case 'Q':
          final x1 = ox + _num(), y1 = oy + _num();
          x = ox + _num();
          y = oy + _num();
          _path.quadraticBezierTo(x1, y1, x, y);
          (cx, cy, control) = (x1, y1, true);
        case 'T':
          final last = _lastWas('QT', command);
          final x1 = last ? 2 * x - cx! : x, y1 = last ? 2 * y - cy! : y;
          x = ox + _num();
          y = oy + _num();
          _path.quadraticBezierTo(x1, y1, x, y);
          (cx, cy, control) = (x1, y1, true);
        case 'A':
          final rx = _num().abs(), ry = _num().abs();
          final rotation = _num();
          final large = _flag(), sweep = _flag();
          x = ox + _num();
          y = oy + _num();
          if (rx == 0 || ry == 0) {
            _path.lineTo(x, y);
          } else {
            _path.arcToPoint(
              Offset(x, y),
              radius: Radius.elliptical(rx, ry),
              // Degrees, as in SVG.
              rotation: rotation,
              largeArc: large,
              clockwise: sweep,
            );
          }
        case 'Z':
          _path.close();
          x = sx;
          y = sy;
      }
      if (!control) cx = cy = null;
      _previous = command.toUpperCase();
    }
    return _path;
  }

  String? _previous;

  bool _lastWas(String kinds, String command) =>
      _previous != null && kinds.contains(_previous!);

  void _skip() {
    while (_at < data.length && ' ,\t\n\r'.contains(data[_at])) {
      _at++;
    }
  }

  double _num() {
    _skip();
    final match = _number.matchAsPrefix(data, _at);
    if (match == null) throw FormatException('number expected', data, _at);
    _at = match.end;
    return double.parse(match[0]!);
  }

  bool _flag() {
    _skip();
    if (_at >= data.length || !'01'.contains(data[_at])) {
      throw FormatException('flag expected', data, _at);
    }
    return data[_at++] == '1';
  }
}
