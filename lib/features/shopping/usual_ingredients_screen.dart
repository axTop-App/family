import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/categories/category_admin.dart';
import '../../core/shopping/usual_ingredients.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

String _errorText(AppLocalizations l, CategoryException e) =>
    switch (e.failure) {
      CategoryFailure.offline => l.adminErrorOffline,
      CategoryFailure.notAllowed => l.shoppingListActionNotAllowed,
      CategoryFailure.ended => l.taskCommentSignedOut,
      _ => e.detail ?? l.errorGeneric,
    };

/// "Meist zu Hause": the ingredients the kitchen leaves off a list by
/// default. A set of names without an order, so there is only adding and
/// removing.
class UsualIngredientsScreen extends ConsumerStatefulWidget {
  const UsualIngredientsScreen({super.key});

  @override
  ConsumerState<UsualIngredientsScreen> createState() =>
      _UsualIngredientsScreenState();
}

class _UsualIngredientsScreenState
    extends ConsumerState<UsualIngredientsScreen> {
  final _name = TextEditingController();
  final _focus = FocusNode();
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<bool> _send(
    Future<void> Function(UsualIngredientList list) act,
  ) async {
    if (_busy) return false;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await act(ref.read(usualIngredientListProvider.notifier));
      return true;
    } on CategoryException catch (e) {
      if (mounted) setState(() => _error = _errorText(context.l10n, e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final added = await _send((list) => list.add(name));
    if (!added || !mounted) return;
    _name.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final rows = ref.watch(usualIngredientListProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.shoppingUsualTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(l.shoppingUsualHint, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('usual name'),
                  controller: _name,
                  focusNode: _focus,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.sentences,
                  onEditingComplete: _add,
                  decoration: InputDecoration(
                    labelText: l.recipeName,
                    hintText: l.shoppingUsualPlaceholder,
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                key: const ValueKey('usual add'),
                tooltip: l.add,
                onPressed: _busy ? null : _add,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                error,
                key: const ValueKey('usual error'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          const SizedBox(height: 12),
          ...switch (rows) {
            AsyncValue(value: final rows?) => [
              if (rows.isEmpty) Text(l.shoppingUsualEmpty),
              for (final row in rows)
                ListTile(
                  key: ValueKey('usual ${row.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(row.name),
                  trailing: IconButton(
                    tooltip: l.shoppingUsualRemove(row.name),
                    onPressed: _busy
                        ? null
                        : () => _send((list) => list.remove(row.id)),
                    icon: const Icon(Icons.close),
                  ),
                ),
            ],
            AsyncValue(:final error?) => [
              Text(
                error is CategoryException
                    ? _errorText(l, error)
                    : l.errorGeneric,
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => ref.invalidate(usualIngredientListProvider),
                  child: Text(l.retry),
                ),
              ),
            ],
            _ => const [Center(child: CircularProgressIndicator())],
          },
        ],
      ),
    );
  }
}
