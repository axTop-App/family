import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/areas/day_keys.dart';
import '../../core/health/labs.dart';
import '../../core/widgets/common.dart';
import 'health_providers.dart';
import 'lab_pane.dart';

/// The course of one value over the reports: a line with the reference as
/// a band, and the values as a list.
class LabTrendSheet extends StatelessWidget {
  const LabTrendSheet({
    super.key,
    required this.analyte,
    required this.points,
    required this.today,
    this.unit,
  });

  final String analyte;
  final List<LabPoint> points;
  final DateTime today;
  final String? unit;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.healthLabTrendHeading(analyte),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (points.length < 2)
              Text(
                l.healthLabTrendTooFew,
                key: const ValueKey('lab trend too few'),
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              )
            else
              ExcludeSemantics(
                child: SizedBox(
                  height: 160,
                  child: CustomPaint(
                    key: const ValueKey('lab trend chart'),
                    painter: _TrendPainter(
                      points: points,
                      line: theme.colorScheme.primary,
                      band: theme.colorScheme.primary.withValues(alpha: 0.12),
                      high: theme.colorScheme.error,
                      low: theme.colorScheme.tertiary,
                    ),
                  ),
                ),
              ),
            if (unit case final String unit) ...[
              const SizedBox(height: 8),
              Text(l.healthLabTrendUnit(unit)),
            ],
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final point in points.reversed)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(labDayText(point.day, today)),
                      subtitle: switch (labReferenceText(
                        l,
                        point.refLow,
                        point.refHigh,
                      )) {
                        final String range => Text(l.healthLabReference(range)),
                        null => null,
                      },
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(healthNumber(l, point.value)),
                          const SizedBox(width: 8),
                          LabFlag(flag: point.flag),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.points,
    required this.line,
    required this.band,
    required this.high,
    required this.low,
  });

  final List<LabPoint> points;
  final Color line;
  final Color band;
  final Color high;
  final Color low;

  @override
  void paint(Canvas canvas, Size size) {
    final days = [
      for (final point in points)
        (parseDayKey(point.day) ?? DateTime(2000)).millisecondsSinceEpoch,
    ];
    final last = points.last;
    final values = [
      for (final point in points) point.value.toDouble(),
      ?last.refLow?.toDouble(),
      ?last.refHigh?.toDouble(),
    ];
    var bottom = values.reduce(math.min);
    var top = values.reduce(math.max);
    if (top == bottom) {
      top += 1;
      bottom -= 1;
    }
    final pad = (top - bottom) * 0.1;
    top += pad;
    bottom -= pad;
    const inset = 8.0;
    final first = days.first;
    final span = math.max(1, days.last - first);
    double x(int day) =>
        inset + (size.width - 2 * inset) * (day - first) / span;
    double y(num value) =>
        inset + (size.height - 2 * inset) * (top - value) / (top - bottom);

    final refLow = last.refLow;
    final refHigh = last.refHigh;
    final fill = Paint()..color = band;
    if (refLow != null && refHigh != null) {
      canvas.drawRect(
        Rect.fromLTRB(0, y(refHigh), size.width, y(refLow)),
        fill,
      );
    } else if (refLow != null || refHigh != null) {
      final at = y((refLow ?? refHigh)!);
      final edge = Paint()
        ..color = line.withValues(alpha: 0.5)
        ..strokeWidth = 1;
      for (var start = 0.0; start < size.width; start += 8) {
        canvas.drawLine(Offset(start, at), Offset(start + 4, at), edge);
      }
    }
    final stroke = Paint()
      ..color = line
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final path = Path();
    for (final (index, point) in points.indexed) {
      final offset = Offset(x(days[index]), y(point.value));
      if (index == 0) {
        path.moveTo(offset.dx, offset.dy);
      } else {
        path.lineTo(offset.dx, offset.dy);
      }
    }
    canvas.drawPath(path, stroke);
    for (final (index, point) in points.indexed) {
      canvas.drawCircle(
        Offset(x(days[index]), y(point.value)),
        4,
        Paint()
          ..color = switch (point.flag) {
            'high' => high,
            'low' => low,
            _ => line,
          },
      );
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) => old.points != points;
}
