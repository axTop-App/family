import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/name_sheet.dart';
import '../../l10n/app_localizations.dart';
import 'budget_providers.dart';

/// What the sheet of a category or subcategory says about [failure];
/// [count] is how many entries still carry it.
NameSheetRefusal? budgetCategoryRefusal(
  AppLocalizations l,
  BudgetWriteFailure? failure, {
  bool sub = false,
  int count = 0,
}) => switch (failure) {
  null => null,
  BudgetWriteFailure.nameTaken => (
    text: sub ? l.budgetSubcategoryExists : l.categoryManagerExists,
    taken: true,
  ),
  BudgetWriteFailure.inUse => (
    text: sub ? l.budgetSubcategoryInUse(count) : l.categoryManagerInUse(count),
    taken: false,
  ),
  BudgetWriteFailure.last => (
    text: sub ? l.budgetSubcategoryLast : l.categoryManagerLast,
    taken: false,
  ),
  final other => (text: budgetWriteFailureText(l, other), taken: false),
};

Future<void> _openSheet(BuildContext context, Widget sheet) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => sheet,
    );

/// The categories of the household, expenses and income apart, in their
/// order; with the right to write to file, order and open them.
class BudgetCategoriesScreen extends ConsumerStatefulWidget {
  const BudgetCategoriesScreen({super.key});

  @override
  ConsumerState<BudgetCategoriesScreen> createState() =>
      _BudgetCategoriesScreenState();
}

class _BudgetCategoriesScreenState
    extends ConsumerState<BudgetCategoriesScreen> {
  bool _income = false;

  Future<void> _new() {
    final l = context.l10n;
    final income = _income;
    return _openSheet(
      context,
      NameSheet(
        title: l.categoryManagerNew,
        onSave: (name, key) async {
          final writer = ref.read(budgetWriterProvider);
          if (writer == null) {
            return budgetCategoryRefusal(l, BudgetWriteFailure.signedOut);
          }
          return budgetCategoryRefusal(
            l,
            await writer.addCategory(name, income: income, key: key),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final held = ref.watch(budgetHeldProvider);
    final writer = ref.watch(budgetWriterProvider);
    final mayWrite = ref.watch(budgetMayWriteProvider) && writer != null;
    final shown = [
      for (final category in held.categories.values)
        if (category.income == _income) category,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(l.budgetCategories)),
      floatingActionButton: mayWrite
          ? FloatingActionButton.extended(
              onPressed: _new,
              icon: const Icon(Icons.add),
              label: Text(l.categoryManagerNew),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: false, label: Text(l.budgetExpenses)),
                  ButtonSegment(value: true, label: Text(l.budgetIncome)),
                ],
                selected: {_income},
                onSelectionChanged: (choice) =>
                    setState(() => _income = choice.first),
              ),
            ),
          ),
          Expanded(
            child: BudgetOrderList(
              key: ValueKey(_income),
              items: [
                for (final category in shown)
                  (
                    key: category.key,
                    label: category.label,
                    detail: category.subcategories.isEmpty
                        ? l.budgetSubcategoriesNone
                        : category.subcategories.values.join(', '),
                  ),
              ],
              hint: mayWrite ? l.budgetCategoriesHint : null,
              mayWrite: mayWrite,
              onTap: (key) => context.push(
                '/more/budget/categories/${Uri.encodeComponent(key)}',
              ),
              onReorder: (keys) async {
                final income = _income;
                return ref
                    .read(budgetWriterProvider)
                    ?.reorderCategories(keys, income: income);
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// One category with its subcategories: rename and delete it, file,
/// order, rename and delete its subcategories.
class BudgetCategoryScreen extends ConsumerWidget {
  const BudgetCategoryScreen({super.key, required this.categoryKey});

  final String categoryKey;

  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    BudgetCategory category,
  ) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    var deleted = false;
    await _openSheet(
      context,
      NameSheet(
        title: l.contactCategoryEdit,
        name: category.label,
        fixedNote: category.builtIn ? l.budgetCategoryBuiltIn : null,
        onSave: (name, key) async {
          final writer = ref.read(budgetWriterProvider);
          return budgetCategoryRefusal(
            l,
            writer == null
                ? BudgetWriteFailure.signedOut
                : await writer.renameCategory(category.key, name),
          );
        },
        onDelete: () async {
          final writer = ref.read(budgetWriterProvider);
          if (writer == null) {
            return budgetCategoryRefusal(l, BudgetWriteFailure.signedOut);
          }
          final answer = await writer.deleteCategory(category.key);
          deleted = answer.failure == null;
          return budgetCategoryRefusal(l, answer.failure, count: answer.count);
        },
        deleteTitle: l.categoryManagerDeleteConfirm(category.label),
        deleteBody: l.budgetCategoryDeleteDetail,
      ),
    );
    if (!deleted) return;
    router.pop();
    messenger.showSnackBar(SnackBar(content: Text(l.categoryManagerDeleted)));
  }

  Future<void> _subcategory(
    BuildContext context,
    WidgetRef ref,
    BudgetCategory category, [
    String? sub,
  ]) {
    final l = context.l10n;
    final name = sub == null ? '' : category.subcategories[sub] ?? sub;
    return _openSheet(
      context,
      NameSheet(
        title: sub == null ? l.budgetSubcategoryNew : l.budgetSubcategoryEdit,
        name: name,
        fixedNote: sub != null && budgetTranslatedSubcategories.contains(sub)
            ? l.budgetSubcategoryBuiltIn
            : null,
        onSave: (name, key) async {
          final writer = ref.read(budgetWriterProvider);
          if (writer == null) {
            return budgetCategoryRefusal(l, BudgetWriteFailure.signedOut);
          }
          return budgetCategoryRefusal(
            l,
            sub == null
                ? await writer.addSubcategory(category.key, name, key: key)
                : await writer.renameSubcategory(category.key, sub, name),
            sub: true,
          );
        },
        onDelete: sub == null
            ? null
            : () async {
                final writer = ref.read(budgetWriterProvider);
                if (writer == null) {
                  return budgetCategoryRefusal(l, BudgetWriteFailure.signedOut);
                }
                final answer = await writer.deleteSubcategory(
                  category.key,
                  sub,
                );
                return budgetCategoryRefusal(
                  l,
                  answer.failure,
                  sub: true,
                  count: answer.count,
                );
              },
        deleteTitle: l.budgetSubcategoryDeleteTitle(name),
        deleteBody: l.budgetSubcategoryDeleteDetail,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final category = ref.watch(budgetHeldProvider).categories[categoryKey];
    final writer = ref.watch(budgetWriterProvider);
    final mayWrite = ref.watch(budgetMayWriteProvider) && writer != null;
    if (category == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          icon: Icons.label_off_outlined,
          title: l.categoryManagerGone,
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(category.label),
        actions: [
          if (mayWrite)
            IconButton(
              tooltip: l.contactCategoryEdit,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _edit(context, ref, category),
            ),
        ],
      ),
      floatingActionButton: mayWrite
          ? FloatingActionButton.extended(
              onPressed: () => _subcategory(context, ref, category),
              icon: const Icon(Icons.add),
              label: Text(l.budgetSubcategoryNew),
            )
          : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              l.budgetSubcategories,
              style: theme.textTheme.titleSmall,
            ),
          ),
          Expanded(
            child: category.subcategories.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      l.budgetSubcategoriesNone,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : BudgetOrderList(
                    items: [
                      for (final MapEntry(:key, :value)
                          in category.subcategories.entries)
                        (key: key, label: value, detail: null),
                    ],
                    mayWrite: mayWrite,
                    onTap: mayWrite
                        ? (sub) => _subcategory(context, ref, category, sub)
                        : null,
                    onReorder: (keys) async => ref
                        .read(budgetWriterProvider)
                        ?.reorderSubcategories(category.key, keys),
                  ),
          ),
        ],
      ),
    );
  }
}

/// One line of a [BudgetOrderList].
typedef BudgetOrderItem = ({String key, String label, String? detail});

/// Categories or subcategories in their order, each to tap and, with the
/// right to write, to drag. A dragged order shows until the server's comes
/// back, or springs back with the reason when the server refused it.
class BudgetOrderList extends StatefulWidget {
  const BudgetOrderList({
    super.key,
    required this.items,
    required this.mayWrite,
    required this.onTap,
    required this.onReorder,
    this.hint,
    this.leading,
  });

  final List<BudgetOrderItem> items;

  /// What stands before the line of an item, such as its colour.
  final Widget? Function(String key)? leading;
  final bool mayWrite;
  final void Function(String key)? onTap;

  /// Sends the keys of all items in their new order; `null` when it went
  /// through.
  final Future<BudgetWriteFailure?> Function(List<String> keys) onReorder;

  final String? hint;

  @override
  State<BudgetOrderList> createState() => _BudgetOrderListState();
}

class _BudgetOrderListState extends State<BudgetOrderList> {
  /// The order the person just dragged, until the server's arrives.
  List<String>? _order;

  @override
  void didUpdateWidget(BudgetOrderList old) {
    super.didUpdateWidget(old);
    final before = [for (final item in old.items) item.key];
    final now = [for (final item in widget.items) item.key];
    if (_order != null && !_same(before, now)) _order = null;
  }

  static bool _same(List<String> a, List<String> b) =>
      a.length == b.length &&
      [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((same) => same);

  List<BudgetOrderItem> get _shown {
    final order = _order;
    if (order == null) return widget.items;
    return [
      for (final key in order) ...widget.items.where((i) => i.key == key),
      ...widget.items.where((i) => !order.contains(i.key)),
    ];
  }

  Future<void> _move(int from, int to) async {
    if (_order != null || to == from) return;
    final keys = [for (final item in _shown) item.key];
    keys.insert(to, keys.removeAt(from));
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    setState(() => _order = keys);
    final failure = await widget.onReorder(keys);
    if (failure == null || !mounted) return;
    setState(() => _order = null);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(budgetWriteFailureText(l, failure))),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final shown = _shown;
    final hint = widget.hint;
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      // Room for the button over the last line.
      padding: const EdgeInsets.only(bottom: 96),
      header: hint == null
          ? null
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(
                hint,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
      itemCount: shown.length,
      onReorderItem: (from, to) => unawaited(_move(from, to)),
      itemBuilder: (context, index) {
        final item = shown[index];
        final detail = item.detail;
        final onTap = widget.onTap;
        return ListTile(
          key: ValueKey(item.key),
          leading: widget.leading?.call(item.key),
          title: Text(item.label),
          subtitle: detail == null
              ? null
              : Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: widget.mayWrite
              ? ReorderableDragStartListener(
                  index: index,
                  enabled: _order == null,
                  child: Tooltip(
                    message: l.contactCategoryMove,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.drag_handle),
                    ),
                  ),
                )
              : null,
          onTap: onTap == null ? null : () => onTap(item.key),
        );
      },
    );
  }
}
