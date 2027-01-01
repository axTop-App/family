import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/icons/category_icon.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/inventory/inventory.dart';
import '../../core/inventory/inventory_held.dart';
import '../../core/providers.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import 'inventory_form_screen.dart';
import 'inventory_providers.dart';
import '../../core/widgets/search_field.dart';

/// The things of the household.
class InventoryScreen extends ConsumerWidget {
  const InventoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final zone = ref.watch(householdZoneProvider).value;
    final session = ref.watch(authProvider).value;
    final canWrite = session?.canWrite(inventoryArea) ?? false;
    // As the prices of the things, euro until the household's is read.
    final currency = ref.watch(householdCurrencyProvider).value ?? 'EUR';

    Future<void> create() async {
      final messenger = ScaffoldMessenger.of(context);
      final result = await context.push<InventoryFormResult>(
        '/more/inventory/new',
      );
      if (result != InventoryFormResult.saved) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(l.inventoryCreated)));
    }

    final held = ref.watch(inventoryHeldProvider) ?? InventoryHeld.empty;
    return AreaScaffold(
      module: inventoryArea,
      title: l.moduleInventory,
      menu: [
        if (canWrite)
          (
            label: l.inventoryManagePlaces,
            onTap: () => context.push('/more/inventory/places'),
          ),
        if (canWrite)
          (
            label: l.inventoryManageCategories,
            onTap: () => context.push('/more/inventory/categories'),
          ),
      ],
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              onPressed: create,
              icon: const Icon(Icons.add),
              label: Text(l.inventoryAdd),
            )
          : null,
      builder: (context) => InventoryList(
        items: held.items,
        categories: held.categories,
        today: householdToday(zone),
        currency: currency,
        prices: session?.maySeeInventoryPrices ?? false,
        canAdd: canWrite,
        onOpen: (item) => context.push('/more/inventory/${item.id}'),
      ),
    );
  }
}

/// The colour that says how pressing a date is.
Color dueColor(BuildContext context, DueState state) {
  final scheme = Theme.of(context).colorScheme;
  return switch (state) {
    DueState.overdue => scheme.error,
    DueState.soon => scheme.tertiary,
    DueState.later => scheme.onSurfaceVariant,
  };
}

/// The content of the page: a search, the filter for what is pressing and
/// the things by category.
class InventoryList extends StatefulWidget {
  const InventoryList({
    super.key,
    required this.items,
    required this.categories,
    required this.today,
    required this.onOpen,
    this.currency = 'EUR',
    this.prices = false,
    this.canAdd = false,
  });

  final List<InventoryItem> items;
  final List<InventoryCategory> categories;

  /// The day of the household.
  final DateTime today;
  final void Function(InventoryItem item) onOpen;

  /// The currency of the household: the total counts only prices in it.
  final String currency;

  /// Whether the account may see prices; without, no total.
  final bool prices;

  /// Whether the page offers to file a thing: an empty list then says how.
  final bool canAdd;

  @override
  State<InventoryList> createState() => _InventoryListState();
}

class _InventoryListState extends State<InventoryList> {
  final _search = TextEditingController();
  var _onlyPressing = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    if (widget.items.isEmpty) {
      return ScrollableFill(
        child: EmptyState(
          icon: Icons.inventory_2_outlined,
          title: l.inventoryEmptyTitle,
          description: widget.canAdd
              ? l.inventoryEmptyBodyWrite
              : l.inventoryEmptyBody,
        ),
      );
    }
    final deadlines = {
      for (final item in widget.items) item.id: ?deadlineOf(item, widget.today),
    };
    final found = [
      for (final item in searchInventory(widget.items, _search.text))
        if (!_onlyPressing || deadlines.containsKey(item.id)) item,
    ];
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for the button to add, which lies over the end of the list.
      padding: EdgeInsets.only(top: 12, bottom: widget.canAdd ? 96 : 24),
      children: [
        // Always the whole of it, whatever the search or the filter.
        _Metrics(
          count: widget.items.length,
          total: widget.prices
              ? inventoryPrice(
                  l,
                  inventoryTotal(widget.items, widget.currency),
                  widget.currency,
                )
              : null,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: searchDecoration(
              context,
              hint: l.inventorySearch,
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .deleteButtonTooltip,
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
        ),
        if (deadlines.isNotEmpty || _onlyPressing)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                avatar: _onlyPressing
                    ? null
                    : const Icon(Icons.event_busy_outlined, size: 18),
                label: Text(l.inventoryAttention(deadlines.length)),
                selected: _onlyPressing,
                onSelected: (on) => setState(() => _onlyPressing = on),
              ),
            ),
          ),
        if (found.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 32),
            child: EmptyState(
              icon: _onlyPressing && _search.text.trim().isEmpty
                  ? Icons.event_available_outlined
                  : Icons.search_off,
              title: _onlyPressing && _search.text.trim().isEmpty
                  ? l.inventoryAttentionNone
                  : l.inventoryNothingFound,
            ),
          ),
        for (final group in inventoryGroups(found, widget.categories)) ...[
          SectionHeader(
            inventoryCategoryName(l, group.category),
            lucide: iconOr(group.category?.icon, packageIcon),
          ),
          for (final item in group.items)
            _ItemTile(
              item: item,
              deadline: deadlines[item.id],
              onTap: () => widget.onOpen(item),
            ),
        ],
      ],
    );
  }
}

/// "Gegenstände 4" and "Gesamtwert 1.849,99 €", as the line above the
/// web app's list.
class _Metrics extends StatelessWidget {
  const _Metrics({required this.count, this.total});

  final int count;

  /// The total with its currency; `null` without the right to see prices.
  final String? total;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.labelLarge?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final strong = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
    return MergeSemantics(
      child: Padding(
        key: const ValueKey('inventory metrics'),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 4,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '${l.inventoryMetricItems} ', style: muted),
                  TextSpan(text: '$count', style: strong),
                ],
              ),
            ),
            if (total case final total?)
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${l.inventoryMetricValue} ', style: muted),
                    TextSpan(text: total, style: strong),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.onTap, this.deadline});

  final InventoryItem item;
  final Deadline? deadline;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final pressing = deadline;
    final below = [
      ?item.locationPath,
      if (item.status != 'active') inventoryStatusName(l, item.status),
    ].join(' · ');
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Text(item.name),
      subtitle: below.isEmpty && pressing == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (below.isNotEmpty)
                  Text(below, style: TextStyle(color: muted)),
                if (pressing != null)
                  Text(
                    deadlineText(l, pressing),
                    style: TextStyle(
                      color: dueColor(context, pressing.state),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
