import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The smallest size, as it shows, the labels of the bar shrink to. A label
/// that still does not fit is cut off.
const barLabelFloor = 9.0;

/// The most the bar itself enlarges its labels with the size of the system.
const _barLabelMaxScale = 1.3;

/// How the bar below writes [labels], [width] wide in all: as the theme
/// says, and all of them smaller where the longest would not fit into its
/// place. A label never breaks into a second line; on a phone 360 wide
/// "Belohnungen" did.
WidgetStateProperty<TextStyle?> barLabelStyle(
  BuildContext context,
  List<String> labels,
  double width,
) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final themed = NavigationBarTheme.of(context).labelTextStyle;
  // Where the theme says nothing, as the bar would write them itself.
  TextStyle base(Set<WidgetState> states) =>
      themed?.resolve(states) ??
      theme.textTheme.labelMedium!.apply(
        color: states.contains(WidgetState.disabled)
            ? scheme.onSurfaceVariant.withValues(alpha: 0.38)
            : states.contains(WidgetState.selected)
            ? scheme.onSurface
            : scheme.onSurfaceVariant,
      );

  final written = base(const {WidgetState.selected});
  final size = written.fontSize;
  var factor = 1.0;
  if (labels.isNotEmpty && size != null && width.isFinite) {
    final scaler = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: _barLabelMaxScale);
    final style = DefaultTextStyle.of(context).style.merge(written);
    var widest = 0.0;
    for (final label in labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      widest = math.max(widest, painter.width);
      painter.dispose();
    }
    // A little air to the neighbours.
    final place = width / labels.length - 4;
    if (widest > place && place > 0) {
      factor = math.max(place / widest, barLabelFloor / scaler.scale(size));
      factor = math.min(factor, 1);
    }
  }
  return WidgetStateProperty.resolveWith((states) {
    final style = base(states);
    return (factor < 1
            ? style.apply(fontSizeFactor: factor, letterSpacingFactor: factor)
            : style)
        .copyWith(overflow: TextOverflow.ellipsis);
  });
}
