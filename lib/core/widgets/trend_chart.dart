import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// One point of a [TrendChart].
class TrendChartPoint {
  const TrendChartPoint({
    required this.at,
    required this.value,
    this.low,
    this.high,
    this.value2,
  });

  /// Where it lies along the period, 0 at the start, 1 at the end.
  final double at;
  final num value;

  /// How far the values it stands for lay apart; drawn as a stroke.
  final num? low;
  final num? high;

  /// The lower end of a bar (the diastolic of a blood pressure).
  final num? value2;
}

/// A course over a period without a chart library: a line through the
/// points with how far each lay apart, or bars from [TrendChartPoint.value2]
/// to [TrendChartPoint.value]; the highest and lowest step of the axis and
/// the start and end of the period as labels. Hidden from screen readers:
/// the list beside it carries the values.
class TrendChart extends StatelessWidget {
  const TrendChart({
    super.key,
    required this.points,
    required this.start,
    required this.end,
    required this.label,
    this.bars = false,
    this.area = false,
    this.domain,
    this.height = 180,
  });

  final List<TrendChartPoint> points;
  final String start;
  final String end;

  /// A value of the axis in words.
  final String Function(num value) label;
  final bool bars;

  /// Fills between the line and the axis, as the web app's course of a
  /// reading.
  final bool area;

  /// A fixed axis, as the mood's 1 to 5.
  final (num, num)? domain;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: CustomPaint(
          size: Size.infinite,
          painter: _TrendChartPainter(
            points: points,
            bars: bars,
            area: area,
            domain: domain ?? trendDomain(points),
            start: start,
            end: end,
            label: label,
            line: theme.colorScheme.primary,
            grid: theme.colorScheme.outlineVariant,
            text: theme.textTheme.labelSmall!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// A round step for an axis from [low] to [high] in about four parts.
num _niceStep(num span) {
  if (span <= 0) return 1;
  final raw = span / 4;
  final power = math.pow(10, (math.log(raw) / math.ln10).floor());
  final fraction = raw / power;
  final nice = fraction <= 1
      ? 1
      : fraction <= 2
      ? 2
      : fraction <= 5
      ? 5
      : 10;
  return nice * power;
}

/// The axis [points] need, widened to round steps.
(num, num) trendDomain(List<TrendChartPoint> points) {
  final values = [
    for (final point in points) ...[
      point.value,
      ?point.low,
      ?point.high,
      ?point.value2,
    ],
  ];
  if (values.isEmpty) return (0, 1);
  var low = values.reduce(math.min);
  var high = values.reduce(math.max);
  if (low == high) {
    low -= 1;
    high += 1;
  }
  final step = _niceStep(high - low);
  return ((low / step).floor() * step, (high / step).ceil() * step);
}

class _TrendChartPainter extends CustomPainter {
  _TrendChartPainter({
    required this.points,
    required this.bars,
    required this.area,
    required this.domain,
    required this.start,
    required this.end,
    required this.label,
    required this.line,
    required this.grid,
    required this.text,
  });

  final List<TrendChartPoint> points;
  final bool bars;
  final bool area;
  final (num, num) domain;
  final String start;
  final String end;
  final String Function(num value) label;
  final Color line;
  final Color grid;
  final TextStyle text;

  TextPainter _text(String value) => TextPainter(
    text: TextSpan(text: value, style: text),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final (bottom, top) = domain;
    final topLabel = _text(label(top));
    final bottomLabel = _text(label(bottom));
    final startLabel = _text(start);
    final endLabel = _text(end);
    final left = math.max(topLabel.width, bottomLabel.width) + 8;
    const right = 8.0;
    final chartTop = topLabel.height / 2;
    final chartBottom = size.height - startLabel.height - 6;
    double x(double at) => left + (size.width - left - right) * at;
    double y(num value) =>
        chartBottom -
        (chartBottom - chartTop) * (value - bottom) / (top - bottom);

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final value in [top, bottom]) {
      canvas.drawLine(
        Offset(left, y(value)),
        Offset(size.width - right, y(value)),
        gridPaint,
      );
    }
    topLabel.paint(canvas, Offset(0, y(top) - topLabel.height / 2));
    bottomLabel.paint(canvas, Offset(0, y(bottom) - bottomLabel.height / 2));
    startLabel.paint(canvas, Offset(left, chartBottom + 6));
    endLabel.paint(
      canvas,
      Offset(size.width - right - endLabel.width, chartBottom + 6),
    );

    if (bars) {
      final width = math.max(
        2.0,
        math.min(8.0, (size.width - left - right) / (points.length * 2 + 1)),
      );
      final bar = Paint()
        ..color = line
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round;
      for (final point in points) {
        final lower = point.value2 ?? point.value;
        canvas.drawLine(
          Offset(x(point.at), y(point.value)),
          Offset(x(point.at), y(lower)),
          bar,
        );
      }
      return;
    }
    final spread = Paint()
      ..color = line.withValues(alpha: 0.35)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (final point in points) {
      final (low, high) = (point.low, point.high);
      if (low != null && high != null && low != high) {
        canvas.drawLine(
          Offset(x(point.at), y(low)),
          Offset(x(point.at), y(high)),
          spread,
        );
      }
    }
    if (area && points.length > 1) {
      final fill = Path()..moveTo(x(points.first.at), y(bottom));
      for (final point in points) {
        fill.lineTo(x(point.at), y(point.value));
      }
      fill
        ..lineTo(x(points.last.at), y(bottom))
        ..close();
      canvas.drawPath(fill, Paint()..color = line.withValues(alpha: 0.15));
    }
    final path = Path();
    for (final (index, point) in points.indexed) {
      final offset = Offset(x(point.at), y(point.value));
      if (index == 0) {
        path.moveTo(offset.dx, offset.dy);
      } else {
        path.lineTo(offset.dx, offset.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
    final dot = Paint()..color = line;
    for (final point in points) {
      canvas.drawCircle(Offset(x(point.at), y(point.value)), 3.5, dot);
    }
  }

  @override
  bool shouldRepaint(_TrendChartPainter old) =>
      old.points != points ||
      old.domain != domain ||
      old.line != line ||
      old.area != area;
}
