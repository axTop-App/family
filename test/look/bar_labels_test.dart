import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/widgets/bar_labels.dart';

/// The labels of the bar below stay in one line. On a phone 360 wide
/// "Belohnungen" broke into "Belohnunge" and "n" (seen on 26.12.2026). The
/// font of the tests is wider than the one of a phone: every letter is as
/// wide as the text is high.
void main() {
  const short = ['Heute', 'Kalender', 'Aufgaben', 'Küche', 'Mehr'];
  const long = ['Heute', 'Kalender', 'Aufgaben', 'Belohnungen', 'Mehr'];

  Future<void> show(
    WidgetTester tester,
    double width,
    List<String> labels, {
    double scale = 1,
  }) async {
    tester.view
      ..physicalSize = Size(width, 800)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            bottomNavigationBar: NavigationBar(
              labelTextStyle: barLabelStyle(
                context,
                labels,
                MediaQuery.sizeOf(context).width,
              ),
              destinations: [
                for (final label in labels)
                  NavigationDestination(
                    icon: const Icon(Icons.circle_outlined),
                    label: label,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double size(WidgetTester tester, String label) =>
      tester.widget<Text>(find.text(label)).style!.fontSize!;

  RenderParagraph drawn(WidgetTester tester, String label) =>
      tester.renderObject<RenderParagraph>(find.text(label));

  void expectOneLine(WidgetTester tester, List<String> labels, double width) {
    final line = drawn(tester, 'Mehr').size.height;
    for (final label in labels) {
      expect(drawn(tester, label).size.height, line, reason: label);
      expect(
        drawn(tester, label).size.width,
        lessThanOrEqualTo(width / labels.length),
        reason: label,
      );
    }
  }

  testWidgets('labels that fit are written as the theme says', (tester) async {
    await show(tester, 800, short);

    for (final label in short) {
      expect(size(tester, label), 12, reason: label);
      expect(drawn(tester, label).didExceedMaxLines, isFalse, reason: label);
    }
    expectOneLine(tester, short, 800);
  });

  testWidgets('a long label makes all of them smaller and stays whole', (
    tester,
  ) async {
    await show(tester, 600, long);

    final shrunk = size(tester, 'Belohnungen');
    expect(shrunk, lessThan(12));
    expect(shrunk, greaterThanOrEqualTo(barLabelFloor));
    for (final label in long) {
      expect(size(tester, label), shrunk, reason: label);
      expect(drawn(tester, label).didExceedMaxLines, isFalse, reason: label);
    }
    expectOneLine(tester, long, 600);
  });

  testWidgets('what fits at no readable size is cut off, not broken', (
    tester,
  ) async {
    await show(tester, 360, long);

    expect(size(tester, 'Belohnungen'), barLabelFloor);
    expect(drawn(tester, 'Belohnungen').didExceedMaxLines, isTrue);
    expect(drawn(tester, 'Mehr').didExceedMaxLines, isFalse);
    expectOneLine(tester, long, 360);
  });

  testWidgets('large writing of the system shrinks no further than that', (
    tester,
  ) async {
    await show(tester, 360, long, scale: 2);

    // The bar enlarges its labels by 1.3 at most.
    expect(size(tester, 'Belohnungen') * 1.3, closeTo(barLabelFloor, 0.01));
    expectOneLine(tester, long, 360);
  });
}
