import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:drift/drift.dart' show Value;
import 'package:intl/intl.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/categories/category_admin.dart';
import '../../core/db/database.dart';
import '../../core/look/clock.dart';
import '../../core/money/money.dart';
import '../../core/pantry/pantry.dart' show pantryModule;
import '../../core/providers.dart';
import '../../core/shopping/shopping_prices.dart';
import '../../core/shopping/shopping_store_admin.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/row_group.dart';
import '../../core/widgets/sync_status.dart';
import '../../l10n/app_localizations.dart';
import '../pantry/pantry_import_screen.dart';
import '../pantry/pantry_providers.dart' show pantryWriterProvider;
import 'shopping_lists_screen.dart';
import 'shopping_order_sheet.dart';
import 'shopping_repository.dart';
import 'shopping_stores_screen.dart';

/// Material stand-ins for the icon names the web app stores per category.
IconData shoppingCategoryIcon(String name) {
  return switch (name) {
    'apple' || 'carrot' || 'salad' || 'leaf' => Icons.eco_outlined,
    'wheat' || 'croissant' || 'sandwich' => Icons.bakery_dining_outlined,
    'milk' || 'egg' => Icons.egg_outlined,
    'beef' || 'fish' || 'drumstick' => Icons.set_meal_outlined,
    'snowflake' => Icons.ac_unit,
    'cup-soda' || 'wine' || 'beer' || 'coffee' => Icons.local_drink_outlined,
    'spray-can' || 'home' => Icons.cleaning_services_outlined,
    'pill' || 'heart' => Icons.medication_outlined,
    'shopping-basket' ||
    'shopping-cart' ||
    'shopping-bag' => Icons.shopping_basket_outlined,
    'baby' => Icons.child_care_outlined,
    'paw-print' || 'dog' || 'cat' => Icons.pets_outlined,
    'candy' || 'cookie' => Icons.cookie_outlined,
    _ => Icons.label_outline,
  };
}

class ShoppingListScreen extends ConsumerStatefulWidget {
  const ShoppingListScreen({super.key, required this.listId});

  final int listId;

  @override
  ConsumerState<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

/// Where the name of an item begins: behind its box.
const _itemIndent = 72.0;

class _ShoppingListScreenState extends ConsumerState<ShoppingListScreen> {
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  Timer? _suggestTimer;
  List<ShoppingSuggestion> _suggestions = const [];
  var _showChecked = true;
  ({String text, DateTime at})? _lastAdded;

  ShoppingRepository get _repository => ref.read(shoppingRepositoryProvider);

  @override
  void dispose() {
    _suggestTimer?.cancel();
    _input.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _onInputChanged(String text) {
    _suggestTimer?.cancel();
    // With a hardware Enter key the on-screen keyboard can hand its
    // unfinished word back right after the field was emptied; adding it a
    // second time would be a duplicate.
    final added = _lastAdded;
    if (added != null &&
        text == added.text &&
        DateTime.now().difference(added.at) < const Duration(seconds: 1)) {
      _input.clear();
      return;
    }
    if (text.trim().isEmpty) {
      setState(() => _suggestions = const []);
      return;
    }
    _suggestTimer = Timer(const Duration(milliseconds: 250), () async {
      final found = await _repository.suggest(text);
      if (mounted && _input.text == text) setState(() => _suggestions = found);
    });
  }

  Future<void> _add({ShoppingSuggestion? suggestion}) async {
    final name = suggestion?.name ?? _input.text.trim();
    if (name.isEmpty) return;
    // A typed name that matches a known one gets that item's category.
    final known =
        suggestion ??
        _suggestions.firstWhereOrNull(
          (s) => s.name.toLowerCase() == name.toLowerCase(),
        );
    if (suggestion == null) {
      _lastAdded = (text: _input.text, at: DateTime.now());
    }
    _input.clear();
    setState(() => _suggestions = const []);
    _inputFocus.requestFocus();
    await _repository.addItem(
      widget.listId,
      name: name,
      quantity: suggestion?.quantity,
      category: known?.category,
    );
  }

  Future<void> _delete(ShoppingItemRow item) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    await _repository.deleteItem(item.id);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l.itemDeleted(item.name)),
          // Mit einer Aktion bliebe die Meldung sonst stehen, bis man sie
          // wegwischt, auch über den Wechsel des Reiters hinweg.
          persist: false,
          action: SnackBarAction(
            label: l.undo,
            onPressed: () => _repository.addItem(
              item.listId,
              name: item.name,
              quantity: item.quantity,
              category: item.category,
              notes: item.notes,
              url: item.url,
              checked: item.isChecked,
            ),
          ),
        ),
      );
  }

  Future<void> _clearChecked() async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final count = await _repository.clearChecked(widget.listId);
    if (count > 0) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(l.itemsRemoved(count))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final canWrite = session?.canWrite('shopping') ?? false;
    final listValue = ref.watch(shoppingListProvider(widget.listId));
    final list = listValue.value;
    final items = ref.watch(shoppingItemsProvider(widget.listId)).value;
    final categories = ref.watch(shoppingCategoriesProvider).value ?? const [];

    if (list == null) {
      return Scaffold(
        appBar: AppBar(),
        body: listValue.isLoading
            ? const Center(child: CircularProgressIndicator())
            : EmptyState(icon: Icons.search_off, title: l.listGone),
      );
    }

    final open = <ShoppingItemRow>[];
    final checked = <ShoppingItemRow>[];
    for (final item in items ?? const <ShoppingItemRow>[]) {
      (item.isChecked ? checked : open).add(item);
    }
    final canAdd = canWrite && list.acceptsNewItems;

    return Scaffold(
      appBar: AppBar(
        title: Text(list.name),
        actions: [
          const SyncStatusButton(),
          if (canWrite)
            ListMenuButton(
              list: list,
              insideList: true,
              onDeleted: () {
                if (mounted) Navigator.of(context).pop();
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.read(syncProvider.notifier).syncNow(),
              child: items == null
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                  ? ScrollableFill(
                      child: EmptyState(
                        icon: Icons.shopping_basket_outlined,
                        title: l.emptyList,
                        description: canAdd ? l.emptyListDescription : null,
                      ),
                    )
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(bottom: 16),
                      children: [
                        ?_summary(items),
                        ..._openSections(list, open, categories, canWrite),
                        if (checked.isNotEmpty)
                          ..._checkedSection(checked, canWrite),
                      ],
                    ),
            ),
          ),
          if (canAdd)
            _AddBar(
              controller: _input,
              focusNode: _inputFocus,
              suggestions: _suggestions,
              onChanged: _onInputChanged,
              onSubmit: () => _add(),
              onSuggestion: (s) => _add(suggestion: s),
            )
          else if (canWrite)
            _FooterNote(text: l.listReadOnly)
          else
            _FooterNote(text: l.readOnlyNotice),
        ],
      ),
    );
  }

  List<Widget> _openSections(
    ShoppingListRow list,
    List<ShoppingItemRow> open,
    List<ShoppingCategoryRow> categories,
    bool canWrite,
  ) {
    final l = context.l10n;
    final byCategory = groupBy(open, (ShoppingItemRow i) => i.category);
    final known = {for (final c in categories) c.name: c};
    final order = [
      for (final c in categories)
        if (byCategory.containsKey(c.name)) c.name,
      // Categories that were renamed or removed since the last sync.
      ...byCategory.keys.where((name) => !known.containsKey(name)).sorted(),
    ];
    return [
      for (final name in order) ...[
        SectionHeader(
          name,
          icon: shoppingCategoryIcon(known[name]?.icon ?? ''),
          // Only what the server knows can be put in order there.
          trailing:
              canWrite &&
                  list.serverId != null &&
                  byCategory[name]!.where((i) => i.serverId != null).length > 1
              ? IconButton(
                  tooltip: l.taskOrderChange,
                  icon: const Icon(Icons.swap_vert),
                  onPressed: () => showShoppingOrderSheet(
                    context,
                    list: list,
                    category: name,
                    items: [
                      for (final item in byCategory[name]!)
                        if (item.serverId != null) item,
                    ],
                  ),
                )
              : null,
        ),
        ...rowGroupSlices([
          for (final item in byCategory[name]!) _tile(item, canWrite),
        ], indent: _itemIndent),
      ],
    ];
  }

  List<Widget> _checkedSection(List<ShoppingItemRow> checked, bool canWrite) {
    final l = context.l10n;
    // As in the web app, for whoever may write the pantry.
    final toPantry =
        (ref.watch(authProvider).value?.canWrite(pantryModule) ?? false) &&
        ref.watch(pantryWriterProvider) != null;
    return [
      const SizedBox(height: 8),
      const Divider(),
      SectionHeader(
        l.checkedSection(checked.length),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canWrite)
              TextButton(onPressed: _clearChecked, child: Text(l.clearChecked)),
            IconButton(
              icon: Icon(_showChecked ? Icons.expand_less : Icons.expand_more),
              onPressed: () => setState(() => _showChecked = !_showChecked),
            ),
          ],
        ),
      ),
      if (toPantry)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.tonalIcon(
              key: const ValueKey('shopping to pantry'),
              onPressed: () =>
                  openPantryImport(context, widget.listId, [...checked]),
              icon: const Icon(Icons.kitchen_outlined),
              label: Text(l.pantryImportAction),
            ),
          ),
        ),
      if (_showChecked)
        ...rowGroupSlices([
          for (final item in checked) _tile(item, canWrite),
        ], indent: _itemIndent),
    ];
  }

  /// An amount of the list, with "~" where an estimate is in it; read out
  /// as "ungefähr", which a screen reader would not make of the sign.
  Widget _amount(int cents, bool estimated, TextStyle? style) {
    final l = context.l10n;
    final currency = ref.watch(householdCurrencyProvider).value ?? 'EUR';
    final text = formatMoney(
      cents,
      currencyDigits(currency),
      currency,
      l.localeName,
    );
    return Text(
      estimated ? l.shoppingEstimatedPrice(text) : text,
      semanticsLabel: estimated ? l.shoppingEstimatedPriceSpoken(text) : null,
      style: style,
    );
  }

  /// "Noch zu kaufen · Im Einkaufswagen · Summe", once an item has a price.
  Widget? _summary(List<ShoppingItemRow> items) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final sums = shoppingSummary([
      for (final item in items)
        (
          price: item.priceCents,
          estimate: item.estimatedPriceCents,
          checked: item.isChecked,
        ),
    ]);
    if (sums == null) return null;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    Widget part(String label, int cents, bool estimated) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label ', style: muted),
        _amount(cents, estimated, theme.textTheme.bodySmall),
      ],
    );
    return Padding(
      key: const ValueKey('shopping summary'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: [
          part(l.shoppingSummaryRemaining, sums.pending, sums.pendingEstimated),
          part(
            l.shoppingSummaryPurchased,
            sums.purchased,
            sums.purchasedEstimated,
          ),
          part(l.shoppingSummaryTotal, sums.total, sums.totalEstimated),
        ],
      ),
    );
  }

  Widget _tile(ShoppingItemRow item, bool canWrite) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final price = rowPrice(item.priceCents, item.estimatedPriceCents);
    final tile = ListTile(
      contentPadding: const EdgeInsets.only(left: 8, right: 16),
      leading: Checkbox(
        value: item.isChecked,
        onChanged: canWrite
            ? (value) => _repository.setChecked(item.id, value ?? false)
            : null,
      ),
      title: Text(
        item.name,
        style: item.isChecked
            ? TextStyle(color: muted, decoration: TextDecoration.lineThrough)
            : null,
      ),
      subtitle: item.notes == null ? null : Text(item.notes!),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (item.quantity != null)
            Text(
              item.quantity!,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          if (price != null) ...[
            if (item.quantity != null)
              Text(
                ' · ',
                style: theme.textTheme.bodyMedium?.copyWith(color: muted),
              ),
            _amount(
              price.cents,
              price.estimated,
              theme.textTheme.bodyMedium?.copyWith(
                color: price.estimated ? muted : null,
              ),
            ),
          ],
          if (item.url != null) ...[
            const SizedBox(width: 8),
            Icon(Icons.link, size: 18, color: muted),
          ],
        ],
      ),
      onTap: canWrite ? () => _edit(item) : null,
    );
    if (!canWrite) return tile;
    return Dismissible(
      key: ValueKey('item-${item.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: theme.colorScheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(
          Icons.delete_outline,
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
      onDismissed: (_) => _delete(item),
      child: tile,
    );
  }

  Future<void> _edit(ShoppingItemRow item) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) =>
          _ItemSheet(item: item, onDelete: () => _delete(item)),
    );
  }
}

class _FooterNote extends StatelessWidget {
  const _FooterNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          text,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _AddBar extends StatelessWidget {
  const _AddBar({
    required this.controller,
    required this.focusNode,
    required this.suggestions,
    required this.onChanged,
    required this.onSubmit,
    required this.onSuggestion,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final List<ShoppingSuggestion> suggestions;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;
  final ValueChanged<ShoppingSuggestion> onSuggestion;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      elevation: 3,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (suggestions.isNotEmpty)
              SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  itemCount: suggestions.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final suggestion = suggestions[index];
                    return ActionChip(
                      label: Text(suggestion.name),
                      onPressed: () => onSuggestion(suggestion),
                    );
                  },
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        hintText: context.l10n.addItemHint,
                        filled: true,
                        fillColor: scheme.surfaceContainerHigh,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: onChanged,
                      // Keeps the keyboard open for the next item.
                      onEditingComplete: onSubmit,
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filled(
                    tooltip: context.l10n.add,
                    onPressed: onSubmit,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "2,49 € · Rewe · 12.12.2026", as the web app writes the last purchase.
String _lastLine(AppLocalizations l, LastPurchase last, String currency) {
  final price = formatMoney(
    last.priceCents,
    currencyDigits(currency),
    currency,
    l.localeName,
  );
  final date = last.at == null ? '' : numericDate(last.at!);
  final store = last.storeName;
  return store == null || store.isEmpty
      ? l.shoppingLastPurchasedLineNoStore(price, date)
      : l.shoppingLastPurchasedLine(price, store, date);
}

class _StoreNameDialog extends StatefulWidget {
  const _StoreNameDialog();

  @override
  State<_StoreNameDialog> createState() => _StoreNameDialogState();
}

class _StoreNameDialogState extends State<_StoreNameDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.shoppingStoreNew),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 100,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: l.itemNameLabel,
          counterText: '',
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_name.text),
          child: Text(l.save),
        ),
      ],
    );
  }
}

class _ItemSheet extends ConsumerStatefulWidget {
  const _ItemSheet({required this.item, required this.onDelete});

  final ShoppingItemRow item;
  final VoidCallback onDelete;

  @override
  ConsumerState<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends ConsumerState<_ItemSheet> {
  late final _name = TextEditingController(text: widget.item.name);
  late final _quantity = TextEditingController(text: widget.item.quantity);
  late final _notes = TextEditingController(text: widget.item.notes);
  late final _url = TextEditingController(text: widget.item.url);
  final _price = TextEditingController();
  late var _category = widget.item.category;
  late int? _storeId = widget.item.storeId;
  late var _listId = widget.item.listId;
  var _priceShown = false;
  String? _priceError;
  String? _storeError;
  var _filing = false;

  /// Counts the tries to file a store, so that the choice shows the store
  /// again afterwards instead of "Neuer Laden …".
  var _storeTries = 0;

  /// What "Neuer Laden …" stands for in the choice of the store.
  static const _newStore = -1;

  String get _currency => ref.read(householdCurrencyProvider).value ?? 'EUR';

  @override
  void initState() {
    super.initState();
    // The places of the price follow the currency, which the device may
    // still be reading when the sheet opens.
    ref.listenManual(householdCurrencyProvider, (_, _) {
      if (mounted) _showPrice();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _showPrice();
  }

  void _showPrice() {
    if (_priceShown || ref.read(householdCurrencyProvider).isLoading) return;
    _priceShown = true;
    final cents = widget.item.priceCents;
    if (cents != null) {
      _price.text = _amountInput(cents, currencyDigits(_currency));
    }
  }

  /// A price as people here write it: with a comma where the language has
  /// one.
  String _amountInput(int minor, int digits) {
    final separator = NumberFormat.decimalPattern(context.l10n.localeName)
        .symbols
        .DECIMAL_SEP;
    return amountText(minor, digits).replaceAll('.', separator);
  }

  @override
  void dispose() {
    for (final c in [_name, _quantity, _notes, _url, _price]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return;
    final digits = currencyDigits(_currency);
    final raw = _price.text.trim();
    final cents = raw.isEmpty ? null : parsePrice(raw, digits);
    if (raw.isNotEmpty && cents == null) {
      setState(
        () => _priceError = context.l10n.shoppingPriceInvalid(
          _amountInput(249, digits),
        ),
      );
      return;
    }
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final lists = ref.read(shoppingListsProvider).value ?? const [];
    final target = _listId == widget.item.listId
        ? null
        : lists.where((o) => o.list.id == _listId).firstOrNull?.list;
    await ref
        .read(shoppingRepositoryProvider)
        .updateItem(
          widget.item,
          name: _name.text,
          quantity: _quantity.text,
          category: _category,
          notes: _notes.text,
          url: _url.text,
          // A price not shown yet is left as it is.
          priceCents: _priceShown ? Value(cents) : const Value.absent(),
          storeId: Value(_storeId),
          listId: target?.id,
        );
    navigator.pop();
    if (target != null) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(l.shoppingItemMoved(_name.text.trim(), target.name)),
          ),
        );
    }
  }

  /// Asks for the name of a new store and files it; only with a
  /// connection, as in the web app.
  Future<void> _fileStore() async {
    final l = context.l10n;
    FocusManager.instance.primaryFocus?.unfocus();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => const _StoreNameDialog(),
    );
    if (!mounted) return;
    if (name == null || name.trim().isEmpty) {
      setState(() => _storeTries++);
      return;
    }
    setState(() {
      _filing = true;
      _storeError = null;
    });
    try {
      final id = await ref.read(shoppingStoreAdminProvider).file(name.trim());
      if (mounted) setState(() => _storeId = id);
    } on CategoryException catch (e) {
      if (mounted) {
        setState(
          () => _storeError = switch (e.failure) {
            CategoryFailure.offline => l.adminErrorOffline,
            CategoryFailure.notAllowed => l.shoppingStoreNotAllowed,
            CategoryFailure.ended => l.taskCommentSignedOut,
            _ => e.detail ?? l.errorGeneric,
          },
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _filing = false;
          _storeTries++;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final categories = ref.watch(shoppingCategoriesProvider).value ?? const [];
    final names = {...categories.map((c) => c.name), _category}.toList();
    final link = Uri.tryParse(_url.text.trim());
    final canOpen = link != null && link.hasScheme && link.host.isNotEmpty;
    final stores = ref.watch(shoppingStoresProvider).value ?? const [];
    // A store deleted meanwhile is no longer offered.
    final storeId = stores.any((s) => s.id == _storeId) ? _storeId : null;
    final currency = ref.watch(householdCurrencyProvider).value ?? 'EUR';
    final last = ref
        .watch(
          shoppingLastPurchaseProvider((
            widget.item.name,
            widget.item.serverId,
          )),
        )
        .value;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    // Where the item may go: its own list and every one that takes new
    // items, as in the web app; with nothing else to choose, no choice.
    final targets = [
      for (final overview
          in ref.watch(shoppingListsProvider).value ??
              const <ShoppingListOverview>[])
        if (overview.list.id == widget.item.listId ||
            overview.list.acceptsNewItems)
          overview.list,
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.editItem, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l.itemNameLabel,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _quantity,
              decoration: InputDecoration(
                labelText: l.itemQuantityLabel,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _category,
              // Otherwise the field typed in last takes the focus back when
              // the choice closes and opens the keyboard again.
              onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
              decoration: InputDecoration(
                labelText: l.itemCategoryLabel,
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final name in names)
                  DropdownMenuItem(value: name, child: Text(name)),
              ],
              onChanged: (value) =>
                  setState(() => _category = value ?? _category),
            ),
            if (targets.length > 1) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                key: const ValueKey('item list'),
                initialValue: _listId,
                onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                decoration: InputDecoration(
                  labelText: l.itemListLabel,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  for (final list in targets)
                    DropdownMenuItem(value: list.id, child: Text(list.name)),
                ],
                onChanged: (value) =>
                    setState(() => _listId = value ?? _listId),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: l.shoppingPriceLabel,
                suffixText: NumberFormat.simpleCurrency(
                  locale: l.localeName,
                  name: currency,
                ).currencySymbol,
                errorText: _priceError,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_priceError != null) setState(() => _priceError = null);
              },
            ),
            if (last != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                child: Text(
                  '${l.shoppingLastPurchased}: ${_lastLine(l, last, currency)}',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: muted),
                ),
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              // A new store chosen afterwards rebuilds the choice.
              key: ValueKey((storeId, _storeTries)),
              initialValue: storeId,
              onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
              decoration: InputDecoration(
                labelText: l.shoppingStoreLabel,
                errorText: _storeError,
                border: const OutlineInputBorder(),
              ),
              items: [
                DropdownMenuItem(value: null, child: Text(l.shoppingStoreNone)),
                for (final store in stores)
                  DropdownMenuItem(value: store.id, child: Text(store.name)),
                DropdownMenuItem(
                  value: _newStore,
                  child: Text(l.shoppingStoreAddEntry),
                ),
              ],
              onChanged: _filing
                  ? null
                  : (value) {
                      if (value == _newStore) {
                        unawaited(_fileStore());
                        return;
                      }
                      setState(() {
                        _storeId = value;
                        _storeError = null;
                      });
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              textCapitalization: TextCapitalization.sentences,
              minLines: 1,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: l.itemNotesLabel,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: l.itemUrlLabel,
                hintText: 'https://…',
                border: const OutlineInputBorder(),
                suffixIcon: canOpen
                    ? IconButton(
                        tooltip: l.openLink,
                        icon: const Icon(Icons.open_in_new),
                        onPressed: () => launchUrl(
                          link,
                          mode: LaunchMode.externalApplication,
                        ),
                      )
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onDelete();
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l.delete),
                ),
                const Spacer(),
                FilledButton(onPressed: _save, child: Text(l.save)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
