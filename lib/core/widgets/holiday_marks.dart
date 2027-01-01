import 'package:material_ui/material_ui.dart';

import '../calendar/holidays.dart';
import 'common.dart';

/// The holidays of a day: each with its name and a dot in the colour the
/// household chose for its kind. A screen reader hears which kind it is.
/// Takes no room where there are none.
class HolidayMarks extends StatelessWidget {
  const HolidayMarks(this.holidays, {super.key});

  final List<Holiday> holidays;

  @override
  Widget build(BuildContext context) {
    if (holidays.isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final style = theme.textTheme.labelMedium?.copyWith(color: muted);
    return Wrap(
      spacing: 12,
      runSpacing: 2,
      children: [
        for (final holiday in holidays)
          Semantics(
            label: holiday.school
                ? l.scheduleHolidaySchool(holiday.spoken)
                : l.scheduleHolidayPublic(holiday.spoken),
            excludeSemantics: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: parseHexColor(holiday.color ?? '', fallback: muted),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(child: Text(holiday.title, style: style)),
              ],
            ),
          ),
      ],
    );
  }
}
