import 'package:material_ui/material_ui.dart';

/// An icon on a small rounded tile in its own colour, at the start of a
/// row: what tells one row from the next at a glance. Without a [color] it
/// is the quiet tone of the surface.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.color, this.size = 36});

  final IconData icon;
  final Color? color;

  /// The side of the tile; the icon takes a little more than half of it.
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tone = color ?? scheme.onSurfaceVariant;
    final dark = scheme.brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tone.withValues(alpha: dark ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.56, color: tone),
    );
  }
}
