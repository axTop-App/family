import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'common.dart';

/// Entries in the order of the household, each to tap and to drag for an
/// account that may write. The order the person dragged is shown until the
/// server answered; what the server refused is said in a snack bar.
class ReorderableKeyedList<T, F> extends StatefulWidget {
  const ReorderableKeyedList({
    super.key,
    required this.entries,
    required this.keyOf,
    required this.canWrite,
    required this.hint,
    required this.moveTooltip,
    required this.leading,
    required this.title,
    required this.onOpen,
    required this.onReorder,
    required this.failureText,
  });

  final List<T> entries;
  final String Function(T entry) keyOf;
  final bool canWrite;

  /// What stands over the entries for an account that may write.
  final String hint;
  final String moveTooltip;
  final Widget Function(T entry) leading;
  final String Function(T entry) title;
  final void Function(T entry) onOpen;

  /// Sends the keys of all entries in their new order; `null` when it went
  /// through.
  final Future<F?> Function(List<String> order) onReorder;
  final String Function(AppLocalizations l, F failure) failureText;

  @override
  State<ReorderableKeyedList<T, F>> createState() =>
      _ReorderableKeyedListState<T, F>();
}

class _ReorderableKeyedListState<T, F>
    extends State<ReorderableKeyedList<T, F>> {
  /// The order the person just dragged, shown until the server answered.
  List<String>? _order;

  List<T> get _shown {
    final order = _order;
    if (order == null) return widget.entries;
    final keyOf = widget.keyOf;
    return [
      for (final key in order) ...widget.entries.where((e) => keyOf(e) == key),
      ...widget.entries.where((e) => !order.contains(keyOf(e))),
    ];
  }

  Future<void> _move(int from, int to) async {
    if (_order != null || to == from) return;
    final keys = [for (final entry in _shown) widget.keyOf(entry)];
    keys.insert(to, keys.removeAt(from));
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    setState(() => _order = keys);
    final failure = await widget.onReorder(keys);
    if (mounted) setState(() => _order = null);
    if (failure == null) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(widget.failureText(l, failure))));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final shown = _shown;
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      // Room for the button over the last entry.
      padding: const EdgeInsets.only(bottom: 96),
      header: widget.canWrite
          ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Text(
                widget.hint,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            )
          : null,
      itemCount: shown.length,
      onReorderItem: _move,
      itemBuilder: (context, index) {
        final entry = shown[index];
        return ListTile(
          key: ValueKey(widget.keyOf(entry)),
          leading: widget.leading(entry),
          title: Text(widget.title(entry)),
          trailing: widget.canWrite
              ? ReorderableDragStartListener(
                  index: index,
                  child: Tooltip(
                    message: widget.moveTooltip,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.drag_handle),
                    ),
                  ),
                )
              : null,
          onTap: widget.canWrite ? () => widget.onOpen(entry) : null,
        );
      },
    );
  }
}
