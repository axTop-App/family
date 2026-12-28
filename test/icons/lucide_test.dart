import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/icons/lucide.dart';
import 'package:yuvomi_mobile/core/icons/lucide_data.dart';
import 'package:yuvomi_mobile/core/icons/lucide_license.dart';

/// The Lucide drawings the app carries, read and found as the web app
/// finds them.
void main() {
  test('every drawing reads and stays on its 24 × 24', () {
    expect(lucideVersion, '0.469.0');
    expect(lucideDrawings, hasLength(1543));
    // Lucide 0.469 itself draws one stroke of `save-off` outside the box;
    // the icon cuts it off as the browser does.
    final strays = {lucideDrawing('save-off')};
    for (final drawing in lucideDrawings) {
      if (strays.contains(drawing)) continue;
      for (final (:path, filled: _) in lucidePaths(drawing)) {
        // Along the line, not the box: that holds the control points.
        for (final metric in path.computeMetrics()) {
          for (var i = 0; i <= 16; i++) {
            final at = metric.getTangentForOffset(metric.length * i / 16);
            final p = at!.position;
            expect(p.dx, inInclusiveRange(-0.5, 24.5), reason: drawing);
            expect(p.dy, inInclusiveRange(-0.5, 24.5), reason: drawing);
          }
        }
      }
    }
  });

  test('names resolve as Lucide resolves them', () {
    expect(lucidePascal('a-arrow-down'), 'AArrowDown');
    expect(lucidePascal('clock-1'), 'Clock1');
    expect(lucideDrawing('clock-1'), isNotNull);
    expect(lucideDrawing('clock1'), lucideDrawing('clock-1'));
    expect(lucideKnows('gamepad-2'), isTrue);
    expect(lucideKnows('sunrise'), isTrue);
    // An alias draws what the current name draws.
    expect(lucideDrawing('alert-circle'), lucideDrawing('circle-alert'));
    expect(lucideKnows('gibt-es-nicht'), isFalse);
    expect(lucideKnows(''), isFalse);
    expect(lucideKnows(null), isFalse);
  });

  test('the names are those of the web app', () {
    expect(lucideNames, hasLength(1739));
    expect([...lucideNames]..sort(), lucideNames);
    expect(lucideNames.toSet(), hasLength(lucideNames.length));
    expect(lucideNames.every(lucideKnows), isTrue);
  });

  test('search: suggestions, then the start before the rest', () {
    // `gamepad-2` is `gamepad2` in the set, so it drops out as on the web.
    final start = [...lucideSuggestions]..remove('gamepad-2');
    expect(searchLucide(''), start);
    expect(searchLucide('  '), hasLength(47));
    final cars = searchLucide('car');
    expect(cars.first, 'car');
    expect(cars.indexOf('caravan'), lessThan(cars.indexOf('shopping-cart')));
    expect(searchLucide('Book Open').first, 'book-open');
    expect(searchLucide('a'), hasLength(lucideMaxResults));
    expect(searchLucide('xyzzy'), isEmpty);
  });

  test('paths: compact numbers, flags and repeats', () {
    Rect box(String d) => parseSvgPath(d).getBounds();
    expect(box('M.5.5L1 1'), const Rect.fromLTRB(0.5, 0.5, 1, 1));
    expect(box('m2 16 4.5-9 4.5 9'), const Rect.fromLTRB(2, 7, 11, 16));
    expect(box('M10 10h2v2H10z'), const Rect.fromLTRB(10, 10, 12, 12));
    final arc = box('M11 12a1 1 0 102 0a1 1 0 10-2 0Z');
    expect(arc.left, closeTo(11, 0.01));
    expect(arc.right, closeTo(13, 0.01));
    expect(arc.height, closeTo(2, 0.05));
    expect(() => parseSvgPath('L1'), throwsFormatException);
    expect(() => parseSvgPath('M1'), throwsFormatException);
  });

  test('the licence names Lucide and Feather', () {
    expect(lucideLicense, contains('ISC License'));
    expect(lucideLicense, contains('Feather'));
  });

  testWidgets('draws a known name, nothing for another', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            LucideIcon('sunrise', key: Key('known'), size: 32),
            LucideIcon('gibt-es-nicht', key: Key('unknown')),
          ],
        ),
      ),
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('known')),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
    expect(tester.getSize(find.byKey(const Key('known'))), const Size(32, 32));
    expect(
      find.descendant(
        of: find.byKey(const Key('unknown')),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
  });
}
