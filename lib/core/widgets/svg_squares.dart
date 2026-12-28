import 'dart:convert';

import 'package:material_ui/material_ui.dart';

/// A picture made of dark squares on light, as the server draws a QR code:
/// an SVG with a `viewBox` and one path of squares
/// (`M x y h s v s h -s z`, again and again). The app has no SVG
/// renderer; this one shape it draws itself.
class SvgSquares {
  const SvgSquares(this.side, this.squares);

  /// Reads [dataUrl], a `data:image/svg+xml;base64,…`; `null` for anything
  /// that is not such a picture.
  static SvgSquares? parse(String dataUrl) {
    const head = 'data:image/svg+xml;base64,';
    if (!dataUrl.startsWith(head)) return null;
    final String svg;
    try {
      svg = utf8.decode(base64Decode(dataUrl.substring(head.length).trim()));
    } on FormatException {
      return null;
    }
    final box = RegExp(r'viewBox="0 0 (\d+(?:\.\d+)?) (\d+(?:\.\d+)?)"')
        .firstMatch(svg);
    final path = RegExp(r'<path d="([^"]*)"').firstMatch(svg);
    if (box == null || path == null || box[1] != box[2]) return null;
    final side = double.parse(box[1]!);
    final drawing = path[1]!;
    final square = RegExp(
      r'M(\d+(?:\.\d+)?) (\d+(?:\.\d+)?)h(\d+(?:\.\d+)?)v\3h-\3z',
    );
    final squares = <Rect>[];
    var at = 0;
    for (final m in square.allMatches(drawing)) {
      // Anything between two squares is a shape this reader does not know.
      if (m.start != at) return null;
      at = m.end;
      final size = double.parse(m[3]!);
      squares.add(
        Rect.fromLTWH(double.parse(m[1]!), double.parse(m[2]!), size, size),
      );
    }
    if (at != drawing.length || squares.isEmpty || side <= 0) return null;
    return SvgSquares(side, squares);
  }

  /// The width and height of the picture, in its own units.
  final double side;
  final List<Rect> squares;
}

/// Draws [picture] black on white, as large as it is given room.
class SvgSquaresView extends StatelessWidget {
  const SvgSquaresView(this.picture, {super.key, this.semanticLabel});

  final SvgSquares picture;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: semanticLabel,
    child: AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(painter: _SquaresPainter(picture)),
    ),
  );
}

class _SquaresPainter extends CustomPainter {
  _SquaresPainter(this.picture);

  final SvgSquares picture;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / picture.side;
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = Colors.white)
      ..scale(scale);
    final dark = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (final square in picture.squares) {
      // A hair larger, so that neighbours meet without a seam.
      canvas.drawRect(square.inflate(0.5 / scale), dark);
    }
  }

  @override
  bool shouldRepaint(_SquaresPainter old) => old.picture != picture;
}
