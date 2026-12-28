import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/widgets/svg_squares.dart';

import '../support/fake_server.dart' show twoFactorQr;

String svgUrl(String svg) =>
    'data:image/svg+xml;base64,${base64Encode(utf8.encode(svg))}';

/// Reading the QR code the server draws as an SVG.
void main() {
  test('reads the squares of the server', () {
    final picture = SvgSquares.parse(twoFactorQr)!;

    expect(picture.side, 24);
    expect(picture.squares, [
      const Rect.fromLTWH(6, 6, 6, 6),
      const Rect.fromLTWH(12, 12, 6, 6),
    ]);
  });

  test('takes nothing else', () {
    expect(SvgSquares.parse('data:image/png;base64,iVBORw0K'), isNull);
    expect(SvgSquares.parse('data:image/svg+xml;base64,%%%'), isNull);
    // A circle is no square.
    expect(
      SvgSquares.parse(
        svgUrl(
          '<svg viewBox="0 0 10 10"><path d="M1 1h2v2h-2zM4 4a1 1 0 1 0 2 0"/></svg>',
        ),
      ),
      isNull,
    );
    // A square that is not one.
    expect(
      SvgSquares.parse(
        svgUrl('<svg viewBox="0 0 10 10"><path d="M1 1h2v3h-2z"/></svg>'),
      ),
      isNull,
    );
    expect(
      SvgSquares.parse(
        svgUrl('<svg viewBox="0 0 10 20"><path d="M1 1h2v2h-2z"/></svg>'),
      ),
      isNull,
    );
    expect(
      SvgSquares.parse(svgUrl('<svg viewBox="0 0 10 10"><path d=""/></svg>')),
      isNull,
    );
  });

  testWidgets('draws as large as there is room', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 120,
            child: SvgSquaresView(
              SvgSquares.parse(twoFactorQr)!,
              semanticLabel: 'QR-Code',
            ),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(CustomPaint).last), const Size(120, 120));
    expect(find.bySemanticsLabel('QR-Code'), findsOneWidget);
  });
}
