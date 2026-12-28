import 'package:material_ui/material_ui.dart';

import 'common.dart';

/// A row of colours to choose one from, as the web app offers them. A
/// [chosen] colour that is not among [tones] stays as a dot of its own, so
/// that it is never replaced unasked.
class ColorDots extends StatelessWidget {
  const ColorDots({
    super.key,
    required this.tones,
    required this.chosen,
    required this.onChosen,
    required this.label,
    this.noneLabel,
    this.paint,
    this.names,
    this.nonePaint,
  });

  final List<String> tones;

  /// The chosen colour; `''` for none of its own where [noneLabel] offers
  /// that.
  final String chosen;

  /// `null` while nothing may be chosen.
  final ValueChanged<String>? onChosen;

  /// What a screen reader says before the number of a dot.
  final String label;

  /// Where set, a first dot stands for no colour of its own and is read
  /// out with this; choosing it gives `''`.
  final String? noneLabel;

  /// The colour of a tone that is no `#RRGGBB`, such as a variable of the
  /// web app's styles; where it answers `null` the tone is read as hex.
  final Color? Function(String tone)? paint;

  /// What a screen reader says for a tone instead of [label] and its
  /// number.
  final Map<String, String>? names;

  /// Where set, the dot for no colour of its own is filled with it instead
  /// of showing a person.
  final Color? nonePaint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    bool same(String a, String b) => a.toLowerCase() == b.toLowerCase();
    final none = noneLabel;
    final all = [
      ...tones,
      if (!tones.any((tone) => same(tone, chosen)) &&
          (none == null || chosen.isNotEmpty))
        chosen,
    ];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        if (none != null)
          Semantics(
            label: none,
            selected: chosen.isEmpty,
            button: true,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onChosen == null ? null : () => onChosen!(''),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: chosen.isEmpty
                        ? scheme.onSurface
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
                alignment: Alignment.center,
                child: nonePaint != null
                    ? Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: nonePaint,
                          shape: BoxShape.circle,
                        ),
                      )
                    : Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: scheme.outline, width: 1.5),
                        ),
                        child: Icon(
                          Icons.person_outline,
                          size: 16,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
              ),
            ),
          ),
        for (final (index, tone) in all.indexed)
          Semantics(
            label: names?[tone] ?? '$label ${index + 1}',
            selected: same(tone, chosen),
            button: true,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onChosen == null ? null : () => onChosen!(tone),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: same(tone, chosen)
                        ? scheme.onSurface
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: paint?.call(tone) ?? parseHexColor(tone),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
