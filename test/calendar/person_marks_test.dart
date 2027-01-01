import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/features/calendar/person_marks.dart';

const _ada = Color(0xFFFF2D55);
const _ben = Color(0xFF0A84FF);
const _gap = Color(0xFFFFFFFF);

void main() {
  void paint(Canvas canvas, TextDirection direction) =>
      const PersonMarks([_ada, _ben], gap: _gap).createBoxPainter().paint(
        canvas,
        const Offset(10, 20),
        ImageConfiguration(size: const Size(41, 13), textDirection: direction),
      );

  test('equal parts along the bottom, set off from what is above', () {
    expect(
      (Canvas canvas) => paint(canvas, TextDirection.ltr),
      paints
        ..rect(rect: const Rect.fromLTRB(10, 30, 51, 33), color: _gap)
        ..rect(rect: const Rect.fromLTRB(10, 31, 30, 33), color: _ada)
        ..rect(rect: const Rect.fromLTRB(31, 31, 51, 33), color: _ben),
    );
  });

  test('the primary one stands where the line is read from', () {
    expect(
      (Canvas canvas) => paint(canvas, TextDirection.rtl),
      paints
        ..rect()
        ..rect(color: _ben)
        ..rect(color: _ada),
    );
  });
}
