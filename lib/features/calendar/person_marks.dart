import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/widgets/common.dart';
import 'event_look.dart';

/// Who an appointment is for, as the web app's month shows it: a thin edge
/// along the bottom with one equal part per person in that person's colour,
/// the primary one first.
@immutable
class PersonMarks extends Decoration {
  const PersonMarks(this.colors, {required this.gap});

  /// The marks of [event]; `null` where nobody is assigned.
  static PersonMarks? of(BuildContext context, CalendarEventRow event) {
    final people = assigneesOf(event);
    if (people.isEmpty) return null;
    final scheme = Theme.of(context).colorScheme;
    return PersonMarks([
      for (final person in people)
        parseHexColor(person.color ?? '', fallback: scheme.primary),
    ], gap: scheme.surface);
  }

  final List<Color> colors;

  /// Between two people, and between the edge and the appointment.
  final Color gap;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _PersonMarksPainter(this);

  @override
  bool operator ==(Object other) =>
      other is PersonMarks &&
      other.gap == gap &&
      listEquals(other.colors, colors);

  @override
  int get hashCode => Object.hash(gap, Object.hashAll(colors));
}

class _PersonMarksPainter extends BoxPainter {
  _PersonMarksPainter(this.marks);

  final PersonMarks marks;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size!;
    final bottom = offset.dy + size.height;
    canvas.drawRect(
      Rect.fromLTRB(offset.dx, bottom - 3, offset.dx + size.width, bottom),
      Paint()..color = marks.gap,
    );
    final colors = configuration.textDirection == TextDirection.rtl
        ? marks.colors.reversed.toList()
        : marks.colors;
    final width = (size.width - (colors.length - 1)) / colors.length;
    for (final (i, color) in colors.indexed) {
      canvas.drawRect(
        Rect.fromLTWH(offset.dx + i * (width + 1), bottom - 2, width, 2),
        Paint()..color = color,
      );
    }
  }
}
