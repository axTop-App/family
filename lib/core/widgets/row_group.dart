import 'package:material_ui/material_ui.dart';

/// The room a page leaves at the sides of a group.
const pageSides = EdgeInsets.symmetric(horizontal: 16);

const _corner = Radius.circular(18);

/// Rows that belong together on one rounded surface, a fine line between
/// each two. The line begins where the titles do, [indent] from the start;
/// 16 for rows without an icon, [iconIndent] for rows with an icon or a
/// tile at the start.
class RowGroup extends StatelessWidget {
  const RowGroup({
    super.key,
    required this.children,
    this.indent = 16,
    this.margin = EdgeInsets.zero,
  });

  /// Rows with an [IconTile] at the start.
  const RowGroup.tiles({
    super.key,
    required this.children,
    this.margin = EdgeInsets.zero,
  }) : indent = tileIndent;

  /// Where the title of a `ListTile` begins behind a plain icon.
  static const iconIndent = 56.0;

  /// Where it begins behind an [IconTile].
  static const tileIndent = 68.0;

  /// Where it begins behind a round picture of a person.
  static const avatarIndent = 72.0;

  final List<Widget> children;
  final double indent;

  /// The room around the surface; [pageSides] on a page whose list reaches
  /// from edge to edge.
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: margin,
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0) Divider(height: 1, thickness: 1, indent: indent),
            child,
          ],
        ],
      ),
    );
  }
}

/// The rows of a group one by one, for a long list that builds its rows as
/// they come into view: each carries its piece of the surface, the first
/// and the last the round corners. Together they look like one [RowGroup]
/// with [pageSides] around it.
List<Widget> rowGroupSlices(List<Widget> rows, {double indent = 16}) => [
  for (final (index, row) in rows.indexed)
    _Slice(
      // Named after its row, so that a row keeps its state when another
      // one comes or goes before it.
      key: switch (row.key) {
        final key? => ValueKey(('slice', key)),
        null => null,
      },
      first: index == 0,
      last: index == rows.length - 1,
      indent: indent,
      child: row,
    ),
];

class _Slice extends StatelessWidget {
  const _Slice({
    super.key,
    required this.first,
    required this.last,
    required this.indent,
    required this.child,
  });

  final bool first;
  final bool last;
  final double indent;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: pageSides,
      child: Material(
        color: theme.cardTheme.color ?? theme.colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: first ? _corner : Radius.zero,
            bottom: last ? _corner : Radius.zero,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!first) Divider(height: 1, thickness: 1, indent: indent),
            child,
          ],
        ),
      ),
    );
  }
}
