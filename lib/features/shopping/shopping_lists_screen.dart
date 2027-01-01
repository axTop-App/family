import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../kitchen/kitchen_parts.dart' show kitchenPartsBar;
import '../../core/api/server_since.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/db/database.dart';
import '../../core/meals/meals.dart' show mealsModule;
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/sync_status.dart';
import '../../core/widgets/no_access.dart';
import 'shopping_list_sheets.dart';
import 'shopping_meal_import.dart';
import 'shopping_repository.dart';

/// The unticked items of all lists, for the tab of the shopping; `null`
/// where the account may not read it. "Today" counts them the same way.
final shoppingOpenProvider = Provider<int?>((ref) {
  final session = ref.watch(authProvider).value;
  if (!(session?.canRead('shopping') ?? false)) return null;
  final lists =
      ref.watch(shoppingListsProvider).value ?? const <ShoppingListOverview>[];
  return lists.fold<int>(0, (sum, list) => sum + list.open);
});

final shoppingListsProvider = StreamProvider<List<ShoppingListOverview>>(
  (ref) => ref.watch(shoppingRepositoryProvider).watchLists(),
);

final shoppingListProvider = StreamProvider.autoDispose
    .family<ShoppingListRow?, int>(
      (ref, id) => ref.watch(shoppingRepositoryProvider).watchList(id),
    );

final shoppingItemsProvider = StreamProvider.autoDispose
    .family<List<ShoppingItemRow>, int>(
      (ref, listId) => ref.watch(shoppingRepositoryProvider).watchItems(listId),
    );

final shoppingCategoriesProvider = StreamProvider<List<ShoppingCategoryRow>>(
  (ref) => ref.watch(shoppingRepositoryProvider).watchCategories(),
);

class ShoppingListsScreen extends ConsumerWidget {
  const ShoppingListsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final canRead = session?.canRead('shopping') ?? false;
    final canWrite = session?.canWrite('shopping') ?? false;
    final lists = ref.watch(shoppingListsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l.navShopping),
        actions: const [SyncStatusButton(), SizedBox(width: 4)],
        bottom: kitchenPartsBar(ref, 'shopping'),
      ),
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              onPressed: () => _create(context, ref),
              icon: const Icon(Icons.add),
              label: Text(l.newList),
            )
          : null,
      body: !canRead
          ? const NoAccessState(module: 'shopping')
          : RefreshIndicator(
              onRefresh: () => ref.read(syncProvider.notifier).syncNow(),
              child: lists.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => ScrollableFill(
                  child: EmptyState(
                    icon: Icons.error_outline,
                    title: l.errorGeneric,
                  ),
                ),
                data: (lists) => lists.isEmpty
                    ? ScrollableFill(
                        child: EmptyState(
                          icon: Icons.shopping_basket_outlined,
                          title: l.noLists,
                          description: l.noListsDescription,
                        ),
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                        itemCount: lists.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) => _ListCard(
                          overview: lists[index],
                          canWrite: canWrite,
                        ),
                      ),
              ),
            ),
    );
  }

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final l = context.l10n;
    final name = await promptText(
      context,
      title: l.newList,
      label: l.listNameLabel,
      confirm: l.add,
    );
    if (name == null || !context.mounted) return;
    final id = await ref.read(shoppingRepositoryProvider).createList(name);
    if (context.mounted) context.push('/shopping/$id');
  }
}

class _ListCard extends ConsumerWidget {
  const _ListCard({required this.overview, required this.canWrite});

  final ShoppingListOverview overview;
  final bool canWrite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l = context.l10n;
    final list = overview.list;
    final progress = overview.total == 0
        ? 0.0
        : overview.checked / overview.total;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/shopping/${list.id}'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(list.name, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      overview.total == 0
                          ? l.listEmptySummary
                          : l.listSummary(overview.open, overview.checked),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (overview.total > 0) ...[
                      const SizedBox(height: 10),
                      // The count stands above in words; read once.
                      ExcludeSemantics(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 6,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (canWrite)
                ListMenuButton(list: list)
              else
                const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rename and delete, shared by the overview card and the list's own screen.
class ListMenuButton extends ConsumerWidget {
  const ListMenuButton({
    super.key,
    required this.list,
    this.onDeleted,
    this.insideList = false,
  });

  final ShoppingListRow list;
  final VoidCallback? onDeleted;

  /// Whether the menu sits on the page of the list: a duplicate then takes
  /// its place, as the web app switches lists.
  final bool insideList;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final mealsWritable =
        ref.watch(authProvider).value?.canWrite(mealsModule) ?? false;
    final since104 = ref.watch(serverSinceProvider((2, 104))).value ?? false;
    return PopupMenuButton<String>(
      tooltip: l.more,
      onSelected: (action) async {
        final repository = ref.read(shoppingRepositoryProvider);
        if (action == 'rename') {
          final name = await promptText(
            context,
            title: l.renameList,
            label: l.listNameLabel,
            confirm: l.save,
            initial: list.name,
          );
          if (name != null && name != list.name) {
            await repository.renameList(list.id, name);
          }
        } else if (action == 'duplicate') {
          final id = await showDuplicateListSheet(context, list);
          if (id == null || !context.mounted) return;
          if (insideList) {
            context.pushReplacement('/shopping/$id');
          } else {
            await context.push('/shopping/$id');
          }
        } else if (action == 'meals') {
          await showMealPlanImport(context, ref, list);
        } else if (action == 'send') {
          final open = await repository.openCount(list.id);
          if (!context.mounted) return;
          final messenger = ScaffoldMessenger.of(context);
          if (open == 0) {
            messenger.showSnackBar(
              SnackBar(content: Text(l.shoppingSendEmpty)),
            );
            return;
          }
          final name = await showSendListSheet(context, list, open);
          if (name != null) {
            messenger.showSnackBar(
              SnackBar(content: Text(l.shoppingSendSent(name))),
            );
          }
        } else if (action == 'stores') {
          await context.push('/shopping/stores');
        } else if (action == 'categories') {
          await context.push('/shopping/categories');
        } else if (action == 'usual') {
          await context.push('/shopping/usual');
        } else if (action == 'delete') {
          final agreed = await confirmAction(
            context,
            title: l.deleteListConfirm(list.name),
            detail: l.deleteListConfirmDetail,
            confirm: l.delete,
            destructive: true,
          );
          if (!agreed) return;
          await repository.deleteList(list.id);
          onDeleted?.call();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(value: 'rename', child: Text(l.rename)),
        // Only what the server has can be copied or mailed.
        if (list.serverId != null) ...[
          PopupMenuItem(
            value: 'duplicate',
            child: Text(l.shoppingDuplicateList),
          ),
          // The meal plan is written too (its ingredients are marked), so
          // it takes the right to change that besides the list's.
          if (mealsWritable)
            PopupMenuItem(value: 'meals', child: Text(l.shoppingImportMeals)),
          PopupMenuItem(value: 'send', child: Text(l.shoppingSendList)),
        ],
        PopupMenuItem(value: 'stores', child: Text(l.shoppingStoresTitle)),
        PopupMenuItem(value: 'categories', child: Text(l.categoryManagerTitle)),
        if (since104)
          PopupMenuItem(value: 'usual', child: Text(l.shoppingUsualTitle)),
        PopupMenuItem(value: 'delete', child: Text(l.delete)),
      ],
    );
  }
}
