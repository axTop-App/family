import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/shopping/shopping_ordering.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

String shoppingOrderErrorText(AppLocalizations l, ShoppingOrderException e) =>
    switch (e.failure) {
      ShoppingOrderFailure.offline => l.adminErrorOffline,
      ShoppingOrderFailure.notAllowed => l.shoppingOrderNotAllowed,
      ShoppingOrderFailure.gone => l.listGone,
      ShoppingOrderFailure.ended => l.taskCommentSignedOut,
      ShoppingOrderFailure.refused => e.detail ?? l.errorGeneric,
    };

/// Opens the sheet that puts the open [items] of [category] on [list] in
/// the household's order.
Future<void> showShoppingOrderSheet(
  BuildContext context, {
  required ShoppingListRow list,
  required String category,
  required List<ShoppingItemRow> items,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) =>
      ShoppingOrderSheet(list: list, category: category, items: items),
);

class ShoppingOrderSheet extends ConsumerStatefulWidget {
  const ShoppingOrderSheet({
    super.key,
    required this.list,
    required this.category,
    required this.items,
  });

  final ShoppingListRow list;
  final String category;

  /// The open items the server knows, in the order the list shows them.
  final List<ShoppingItemRow> items;

  @override
  ConsumerState<ShoppingOrderSheet> createState() => _ShoppingOrderSheetState();
}

class _ShoppingOrderSheetState extends ConsumerState<ShoppingOrderSheet> {
  late final _order = [...widget.items];
  var _busy = false;
  String? _error;

  bool get _moved =>
      _order.indexed.any((entry) => widget.items[entry.$1].id != entry.$2.id);

  Future<void> _apply() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(shoppingOrderingProvider).reorder(
        widget.list,
        widget.category,
        [for (final item in _order) item.serverId!],
      );
      if (mounted) Navigator.of(context).pop();
    } on ShoppingOrderException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = shoppingOrderErrorText(context.l10n, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.category, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              l.shoppingOrderHint,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ReorderableListView(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                // The new index already counts without the moved item.
                onReorderItem: (from, to) {
                  if (_busy) return;
                  setState(() => _order.insert(to, _order.removeAt(from)));
                },
                children: [
                  for (final (index, item) in _order.indexed)
                    ListTile(
                      key: ValueKey(item.id),
                      contentPadding: EdgeInsets.zero,
                      title: Text(item.name),
                      subtitle: item.quantity == null
                          ? null
                          : Text(item.quantity!),
                      trailing: ReorderableDragStartListener(
                        index: index,
                        enabled: !_busy,
                        child: Icon(
                          Icons.drag_handle,
                          color: muted,
                          semanticLabel: l.taskOrderMove(item.name),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy || !_moved ? null : _apply,
                  child: Text(l.taskOrderApply),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
