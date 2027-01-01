import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../kitchen/kitchen_parts.dart' show kitchenPartsBar;
import '../../core/icons/category_icon.dart';
import '../../core/icons/lucide.dart';
import '../../core/api/server_since.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/health/medication_draft.dart' show parseAmount;
import '../../core/look/clock.dart';
import '../../core/pantry/pantry.dart';
import '../../core/pantry/pantry_search.dart';
import '../../core/pantry/pantry_writer.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../recipes/recipes_providers.dart' show recipeListsProvider;
import 'pantry_form_screen.dart';
import 'pantry_locations_screen.dart';
import 'pantry_product_screen.dart';
import 'pantry_providers.dart';
import '../../core/widgets/search_field.dart';

/// The household's pantry.
class PantryScreen extends ConsumerWidget {
  const PantryScreen({super.key, this.kitchen = false});

  /// Whether the page stands in the kitchen's tab, with its parts to
  /// choose from under the head.
  final bool kitchen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final canWrite =
        ref.watch(authProvider).value?.canWrite(pantryModule) ?? false;
    // The lists to put what runs short on.
    ref.watch(recipeListsProvider);
    return AreaScaffold(
      bottom: kitchen ? kitchenPartsBar(ref, 'pantry') : null,
      module: pantryModule,
      title: l.modulePantry,
      menu: [
        if (canWrite)
          (
            label: l.pantryManageLocations,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => const PantryLocationsScreen(),
              ),
            ),
          ),
      ],
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              key: const ValueKey('pantry add'),
              onPressed: () => editPantryItem(context, ref),
              icon: const Icon(Icons.add),
              label: Text(l.pantryAddItem),
            )
          : null,
      builder: (context) => const PantryList(),
    );
  }
}

/// Opens the form for [item], or for a new batch, and says what came of
/// it.
Future<void> editPantryItem(
  BuildContext context,
  WidgetRef ref, [
  PantryItem? item,
]) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final result = await openPantryForm(context, item: item);
  switch (result) {
    case PantryFormResult.created || PantryFormResult.updated:
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              result == PantryFormResult.created
                  ? l.pantryCreated
                  : l.pantryUpdated,
            ),
          ),
        );
    case PantryFormResult.deleted:
      deletePantryLater(container, messenger, l, item: item!.id);
    case PantryFormResult.take:
      if (context.mounted) await takeFromPantry(context, container, item!);
    case null:
      break;
  }
}

/// Asks how much was taken out of [item], has the server subtract it and
/// says what came of it, with the way back.
Future<void> takeFromPantry(
  BuildContext context,
  ProviderContainer container,
  PantryItem item,
) async {
  final l = context.l10n;
  final locale = Localizations.localeOf(context).toString();
  final messenger = ScaffoldMessenger.of(context);
  final take = await showDialog<PantryTake>(
    context: context,
    builder: (context) => PantryTakeDialog(
      item: item,
      take: (amount, key) async =>
          await container
              .read(pantryWriterProvider)
              ?.take(item.id, amount, key: key) ??
          const PantryTake(failure: PantryFailure.offline),
    ),
  );
  if (take == null) return;
  messenger.clearSnackBars();
  if (take.taken <= 0) {
    messenger.showSnackBar(
      SnackBar(content: Text(l.pantryTakenNothing(item.name))),
    );
    return;
  }
  final what = pantryAmount(l, take.taken, item.unit, locale);
  messenger.showSnackBar(
    SnackBar(
      persist: false,
      content: Text(
        (take.left ?? 1) <= 0
            ? l.pantryTakenAll(item.name, what)
            : l.pantryTaken(what, item.name),
      ),
      action: SnackBarAction(
        label: l.undo,
        onPressed: () async {
          final writer = container.read(pantryWriterProvider);
          final failure = writer == null
              ? PantryFailure.offline
              : await writer.undoTake(item.id, take.taken);
          messenger
            ..clearSnackBars()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  failure == null
                      ? l.pantryTakeUndone
                      : pantryFailureText(l, failure),
                ),
              ),
            );
        },
      ),
    ),
  );
}

/// The dialog of [takeFromPantry]: one amount in the unit of the batch. It
/// closes with what the server took.
class PantryTakeDialog extends StatefulWidget {
  const PantryTakeDialog({super.key, required this.item, required this.take});

  final PantryItem item;
  final Future<PantryTake> Function(double amount, String key) take;

  @override
  State<PantryTakeDialog> createState() => _PantryTakeDialogState();
}

class _PantryTakeDialogState extends State<PantryTakeDialog> {
  final _amount = TextEditingController();

  // One key per try: tapped again after an answer that never came, the
  // server books the take once.
  String _key = const Uuid().v4();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double? get _typed {
    final amount = parseAmount(_amount.text);
    return amount == null || amount <= 0 ? null : amount.toDouble();
  }

  Future<void> _submit() async {
    final l = context.l10n;
    final amount = _typed;
    if (amount == null) {
      setState(() => _error = l.pantryQuantityInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final take = await widget.take(amount, _key);
    if (!mounted) return;
    final failure = take.failure;
    if (failure == null || failure == PantryFailure.gone) {
      Navigator.of(context).pop(failure == null ? take : null);
      return;
    }
    // Only an answer that never came may mean the take is booked.
    if (failure != PantryFailure.unanswered) _key = const Uuid().v4();
    setState(() {
      _busy = false;
      _error = pantryFailureText(l, failure);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final scheme = Theme.of(context).colorScheme;
    final item = widget.item;
    final typed = _typed;
    return AlertDialog(
      title: Text(l.pantryTakeTitle(item.name)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey('pantry take amount'),
            controller: _amount,
            autofocus: true,
            readOnly: _busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {
              _error = null;
              _key = const Uuid().v4();
            }),
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: l.pantryTakeLabel,
              suffixText: pantryUnitLabel(l, item.unit, typed ?? 0),
              helperText: l.pantryTakeInStock(
                pantryAmount(l, item.quantity, item.unit, locale),
              ),
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
          if (typed != null && typed > item.quantity)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                l.pantryTakeMoreThanStock,
                style: TextStyle(color: scheme.tertiary),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const ValueKey('pantry take submit'),
          onPressed: _busy ? null : _submit,
          child: Text(l.pantryTakeSubmit),
        ),
      ],
    );
  }
}

/// Which part of the pantry the page shows.
sealed class PantryFilter {
  const PantryFilter();
}

class PantryAll extends PantryFilter {
  const PantryAll();
}

class PantryExpired extends PantryFilter {
  const PantryExpired();
}

class PantrySoon extends PantryFilter {
  const PantrySoon();
}

class PantryLow extends PantryFilter {
  const PantryLow();
}

class PantryAt extends PantryFilter {
  const PantryAt(this.location);

  final int location;
}

/// The content of the page: search, filters, then the products by
/// category, or what the filter picked.
class PantryList extends ConsumerStatefulWidget {
  const PantryList({super.key});

  @override
  ConsumerState<PantryList> createState() => _PantryListState();
}

class _PantryListState extends ConsumerState<PantryList> {
  final _search = TextEditingController();
  PantryFilter _filter = const PantryAll();

  /// What "runs short" showed last, and the product whose amount is being
  /// changed there: it keeps its place, also once there is enough of it, so
  /// that the next tap does not hit another one.
  var _lowShown = <int>[];
  ({int product, int index})? _held;

  void _hold(int product) {
    if (_held?.product == product) return;
    final index = _lowShown.indexOf(product);
    setState(() => _held = index < 0 ? null : (product: product, index: index));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final canWrite = session?.canWrite(pantryModule) ?? false;
    final canShop = session?.canWrite('shopping') ?? false;
    final stock = ref.watch(pantryStockProvider);
    final today = ref.watch(pantryTodayProvider);
    if (stock.isEmpty) {
      return ScrollableFill(
        child: EmptyState(
          icon: Icons.kitchen_outlined,
          title: l.pantryEmptyTitle,
          description: canWrite ? l.pantryEmptyDescription : null,
        ),
      );
    }
    final query = _search.text;
    final search = PantrySearch(
      stock,
      query,
      placeName: (name) => pantryLocationName(l, name),
    );
    final items = stock.items;
    final expired = [
      for (final item in items)
        if (pantryExpired(item, today) && search.item(item)) item,
    ]..sort((a, b) => a.expiresOn!.compareTo(b.expiresOn!));
    final soon = [
      for (final item in items)
        if (pantrySoon(item, today) && search.item(item)) item,
    ]..sort((a, b) => a.expiresOn!.compareTo(b.expiresOn!));
    final low =
        [
          for (final product in stock.products)
            if ((product.low || product.out) && search.name(product.name))
              product,
        ]..sort((a, b) {
          if (a.out != b.out) return a.out ? -1 : 1;
          double share(PantryProduct p) =>
              p.minQuantity == null || p.minQuantity == 0
              ? 0
              : p.total / p.minQuantity!;
          return share(a).compareTo(share(b));
        });
    final held = switch (_held) {
      null => null,
      (:final product, index: _) =>
        stock.products
            .where((p) => p.id == product && search.name(p.name))
            .firstOrNull,
    };
    final lowShown = [...low];
    if (held != null) {
      lowShown
        ..removeWhere((p) => p.id == held.id)
        ..insert(math.min(_held!.index, lowShown.length), held);
    }
    _lowShown = [for (final product in lowShown) product.id];
    final places = [
      for (final location in stock.locations)
        (location, items.where((i) => i.locationId == location.id).length),
    ].where((p) => p.$2 > 0).toList();
    // A filter whose entries are gone falls back to all.
    final filter = switch (_filter) {
      PantryExpired() when expired.isEmpty => const PantryAll(),
      PantrySoon() when soon.isEmpty => const PantryAll(),
      PantryLow() when lowShown.isEmpty => const PantryAll(),
      PantryAt(:final location) when !places.any((p) => p.$1.id == location) =>
        const PantryAll(),
      final other => other,
    };

    Widget chip(
      String key,
      String label,
      PantryFilter value, {
      IconData? icon,
      String? lucide,
    }) {
      final selected = switch ((filter, value)) {
        (PantryAt(location: final a), PantryAt(location: final b)) => a == b,
        _ => filter.runtimeType == value.runtimeType,
      };
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          key: ValueKey('pantry filter $key'),
          avatar: selected
              ? null
              : lucide != null
              ? LucideIcon(lucide, size: 18)
              : icon == null
              ? null
              : Icon(icon, size: 18),
          label: Text(label),
          selected: selected,
          onSelected: (_) => setState(() {
            _filter = value;
            _held = null;
          }),
        ),
      );
    }

    final children = <Widget>[];
    switch (filter) {
      case PantryExpired():
        children.addAll([for (final item in expired) _batch(item)]);
      case PantrySoon():
        children.addAll([for (final item in soon) _batch(item)]);
      case PantryAt(:final location):
        children.addAll([
          for (final product in stock.products)
            for (final item in product.batches)
              if (item.locationId == location && search.item(item))
                _batch(item, showPlace: false),
        ]);
      case PantryLow():
        if (canShop && low.isNotEmpty) {
          children.add(
            ListTile(
              leading: const Icon(Icons.production_quantity_limits),
              title: Text(l.pantryBulkPill(low.length)),
              trailing: FilledButton.tonalIcon(
                key: const ValueKey('pantry all to shopping'),
                onPressed: () => pantryToShopping(context, ref, low),
                icon: const Icon(Icons.add_shopping_cart),
                label: Text(l.pantryToShoppingAll),
              ),
            ),
          );
        }
        children.addAll([
          for (final product in lowShown)
            if (product.batches.length == 1)
              _batch(product.batches.single)
            else
              PantryProductTile(
                key: ValueKey('pantry product ${product.id}'),
                product: product,
                today: today,
                canWrite: canWrite,
                canShop: canShop,
                batchTile: _batch,
              ),
        ]);
      case PantryAll():
        // A product found by its name shows whole, one found by a note or a
        // place with the batches that hold it.
        final shown = {
          for (final product in stock.products)
            if (search.name(product.name))
              product: product.batches
            else if (product.batches.where(search.item).toList()
                case final found when found.isNotEmpty)
              product: found,
        };
        final order = stock.categories;
        final categories = {for (final p in shown.keys) p.category}.toList()
          ..sort((a, b) {
            int at(String c) {
              final i = order.indexOf(c);
              return i < 0 ? order.length : i;
            }

            return at(a).compareTo(at(b));
          });
        for (final category in categories) {
          final inside = search.closestFirst([
            for (final p in shown.keys)
              if (p.category == category) p,
          ]);
          children.add(SectionHeader('$category (${inside.length})'));
          for (final product in inside) {
            children.add(switch (shown[product]!) {
              [final only] => _batch(only),
              final batches => PantryProductTile(
                key: ValueKey('pantry product ${product.id}'),
                product: product,
                batches: batches,
                today: today,
                canWrite: canWrite,
                canShop: canShop,
                batchTile: _batch,
              ),
            });
          }
        }
    }
    final nothing = children.isEmpty;
    if (nothing) {
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 32),
          child: EmptyState(
            icon: Icons.search_off,
            title: query.trim().isEmpty
                ? l.pantryFilterNone
                : l.pantrySearchNone,
          ),
        ),
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for the button to add, which lies over the end of the list.
      padding: EdgeInsets.only(top: 12, bottom: canWrite ? 96 : 24),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            key: const ValueKey('pantry search'),
            controller: _search,
            onChanged: (_) => setState(() => _held = null),
            textInputAction: TextInputAction.search,
            decoration: searchDecoration(
              context,
              hint: l.pantrySearch,
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .deleteButtonTooltip,
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() {
                        _search.clear();
                        _held = null;
                      }),
                    ),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
          child: Row(
            children: [
              chip('all', l.pantryFilterAll, const PantryAll()),
              if (expired.isNotEmpty)
                chip(
                  'expired',
                  '${l.pantryFilterExpired} ${expired.length}',
                  const PantryExpired(),
                  icon: Icons.event_busy_outlined,
                ),
              if (soon.isNotEmpty)
                chip(
                  'soon',
                  '${l.pantryFilterSoon} ${soon.length}',
                  const PantrySoon(),
                  icon: Icons.schedule,
                ),
              if (low.isNotEmpty || filter is PantryLow)
                chip(
                  'low',
                  '${l.pantryFilterLow} ${low.length}',
                  const PantryLow(),
                  icon: Icons.production_quantity_limits,
                ),
              for (final (location, count) in places)
                chip(
                  'location ${location.id}',
                  '${pantryLocationName(l, location.name)} $count',
                  PantryAt(location.id),
                  lucide: iconOr(location.icon, 'map-pin'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (search.similar && !nothing)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              l.pantrySimilarOnly,
              key: const ValueKey('pantry similar'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ...children,
      ],
    );
  }

  Widget _batch(PantryItem item, {String? title, bool showPlace = true}) {
    final today = ref.watch(pantryTodayProvider);
    final canWrite =
        ref.watch(authProvider).value?.canWrite(pantryModule) ?? false;
    final canShop =
        ref.watch(authProvider).value?.canWrite('shopping') ?? false;
    final product = _productOf(item);
    return PantryBatchTile(
      key: ValueKey('pantry item ${item.id}'),
      item: item,
      product: product?.batches.length == 1 ? product : null,
      title: title,
      showPlace: showPlace,
      today: today,
      canWrite: canWrite,
      canShop: canShop,
      onStep: product == null ? null : () => _hold(product.id),
    );
  }

  PantryProduct? _productOf(PantryItem item) {
    final stock = ref.watch(pantryStockProvider);
    return stock.products
        .where((p) => p.batches.any((b) => b.id == item.id))
        .firstOrNull;
  }
}

/// A small sign beside a quantity: red for what is past or out, the
/// tertiary colour for what is soon or low.
class PantryBadge extends StatelessWidget {
  const PantryBadge(this.text, {super.key, this.danger = false});

  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: danger ? scheme.errorContainer : scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: danger ? scheme.onErrorContainer : scheme.onTertiaryContainer,
        ),
      ),
    );
  }
}

/// The signs of a product's stock: out or low.
List<Widget> pantryStockBadges(AppLocalizations l, PantryProduct? product) => [
  if (product?.out ?? false) PantryBadge(l.pantryBadgeOut, danger: true),
  if (product?.low ?? false) PantryBadge(l.pantryBadgeLow),
];

/// A batch: its amount with "−" and "+", what is pressing about it, and
/// where it is. [product] is set where the row stands for the product as
/// a whole, which then shows its stock and the cart.
class PantryBatchTile extends ConsumerStatefulWidget {
  const PantryBatchTile({
    super.key,
    required this.item,
    required this.today,
    this.product,
    this.title,
    this.showPlace = true,
    this.canWrite = false,
    this.canShop = false,
    this.onStep,
  });

  final PantryItem item;
  final PantryProduct? product;
  final DateTime today;

  /// Called with each tap on "−" and "+".
  final VoidCallback? onStep;

  /// What the row is called; the name of the batch where it is `null`.
  final String? title;
  final bool showPlace;
  final bool canWrite;
  final bool canShop;

  @override
  ConsumerState<PantryBatchTile> createState() => _PantryBatchTileState();
}

/// How long "−" and "+" wait for the next tap before they send.
const pantryStepWait = Duration(milliseconds: 450);

class _PantryBatchTileState extends ConsumerState<PantryBatchTile> {
  /// The amount shown and the version of the batch it was reckoned from.
  /// Both move together: an amount somebody else set while taps wait or are
  /// on their way does not mix with them, the server refuses instead.
  late double _quantity = widget.item.quantity;
  late int? _version = widget.item.version;
  Timer? _wait;
  var _sending = false;

  // What is said once the row is gone; its context is no more then.
  late ScaffoldMessengerState _messenger;
  PantryWriter? _writer;
  late AppLocalizations _l;

  bool get _idle => _wait == null && !_sending;

  void _follow() {
    _quantity = widget.item.quantity;
    _version = widget.item.version;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
    _l = context.l10n;
  }

  /// Says that a step sent while the row went away did not land, or that
  /// nobody knows.
  void _tellAfterwards(String name, PantryFailure? failure) {
    if (failure == null || !_messenger.mounted) return;
    _messenger.showSnackBar(
      SnackBar(
        content: Text(switch (failure) {
          PantryFailure.unanswered ||
          PantryFailure.temporary => _l.pantryStepUnclear(name),
          _ => _l.pantryStepDropped(name),
        }),
      ),
    );
  }

  @override
  void didUpdateWidget(PantryBatchTile old) {
    super.didUpdateWidget(old);
    // Right after sending, the row may still come with what was before.
    final now = widget.item.version;
    if (_idle && (now == null || now >= (_version ?? now))) _follow();
  }

  @override
  void dispose() {
    // What was tapped still goes; what is on its way takes it along.
    if (_wait != null) {
      _wait!.cancel();
      _wait = null;
      final writer = _writer;
      if (writer != null && !_sending) {
        final name = widget.item.name;
        unawaited(
          _sendAll(writer).then((failure) => _tellAfterwards(name, failure)),
        );
      }
    }
    super.dispose();
  }

  void _step(double by) {
    widget.onStep?.call();
    _writer = ref.read(pantryWriterProvider);
    final next = ((_quantity + by) * 100).roundToDouble() / 100;
    setState(() => _quantity = next < 0 ? 0 : next);
    _wait?.cancel();
    _wait = Timer(pantryStepWait, _commit);
  }

  /// Sends the amount, and again what was tapped meanwhile: one request at
  /// a time, each on top of the version the one before made.
  Future<PantryFailure?> _sendAll(PantryWriter writer) async {
    final item = widget.item.id;
    _sending = true;
    while (true) {
      final quantity = _quantity;
      final (:failure, :version) = await writer.setQuantity(
        item,
        quantity,
        version: _version,
      );
      if (failure == null) _version = version;
      if (failure != null || _quantity == quantity || _wait != null) {
        _sending = false;
        return failure;
      }
    }
  }

  Future<void> _commit() async {
    _wait = null;
    // The request on its way sends what was tapped since.
    if (_sending) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final name = widget.item.name;
    final writer = ref.read(pantryWriterProvider);
    final failure = writer == null
        ? PantryFailure.offline
        : await _sendAll(writer);
    if (!mounted) return _tellAfterwards(name, failure);
    if (failure == null) {
      // Somebody else changed it right after.
      final now = widget.item.version;
      if (_idle && now != null && now > (_version ?? now)) setState(_follow);
      return;
    }
    _wait?.cancel();
    _wait = null;
    setState(_follow);
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(pantryFailureText(l, failure))));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final formats = ref.watch(householdFormatsProvider).value;
    final item = widget.item;
    final product = widget.product;
    final expiry = pantryExpiryBadge(l, item, widget.today);
    final date = item.expiresOn == null
        ? null
        : DateTime.parse(item.expiresOn!);
    final shopping =
        widget.canShop && product != null && (product.out || product.low);
    return ListTile(
      title: Text(widget.title ?? item.name),
      subtitle: Wrap(
        spacing: 6,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(pantryAmount(l, _quantity, item.unit, locale)),
          ...pantryStockBadges(l, product),
          if (expiry case (final text, final danger))
            PantryBadge(text, danger: danger),
          if (date != null && widget.title == null)
            Text(l.pantryBestBefore(numericDate(date, formats))),
          if (widget.showPlace && item.locationName != null)
            Text(pantryLocationName(l, item.locationName!)),
          if (pantryBoughtText(l, item, widget.today) case final bought?)
            Text(bought),
        ],
      ),
      onTap: () => widget.canWrite
          ? editPantryItem(context, ref, item)
          : showPantryDetails(context, ref, item),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (shopping)
            IconButton(
              key: ValueKey('pantry cart ${product.id}'),
              tooltip: l.recipeToShopping,
              icon: const Icon(Icons.add_shopping_cart),
              onPressed: () => pantryToShopping(context, ref, [product]),
            ),
          if (widget.canWrite) ...[
            IconButton(
              key: ValueKey('pantry decrease ${item.id}'),
              tooltip: l.pantryDecrease,
              icon: const Icon(Icons.remove),
              onPressed: _quantity <= 0
                  ? null
                  : () => _step(-pantryStep(item.unit)),
            ),
            IconButton(
              key: ValueKey('pantry increase ${item.id}'),
              tooltip: l.pantryIncrease,
              icon: const Icon(Icons.add),
              onPressed: () => _step(pantryStep(item.unit)),
            ),
          ],
        ],
      ),
    );
  }
}

/// A product with several batches, or none: its stock as a whole, the
/// batches below.
class PantryProductTile extends ConsumerWidget {
  PantryProductTile({
    super.key,
    required this.product,
    required this.today,
    required this.batchTile,
    List<PantryItem>? batches,
    this.canWrite = false,
    this.canShop = false,
  }) : shown = batches ?? product.batches;

  final PantryProduct product;

  /// The batches to list: all, or those a search found.
  final List<PantryItem> shown;
  final DateTime today;
  final bool canWrite;
  final bool canShop;
  final Widget Function(PantryItem item, {String? title, bool showPlace})
  batchTile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final formats = ref.watch(householdFormatsProvider).value;
    final batches = product.batches;
    final places = {for (final b in batches) b.locationId};
    final onePlace = places.length == 1;
    final where = onePlace
        ? [
            l.pantryProductBatches(batches.length),
            if (batches.first.locationName case final name?)
              pantryLocationName(l, name),
          ].join(' · ')
        : l.pantryProductPlaces(places.length);
    final expiries = [for (final b in batches) ?pantryExpiryBadge(l, b, today)];
    final cart = canShop && (product.out || product.low)
        ? IconButton(
            key: ValueKey('pantry cart ${product.id}'),
            tooltip: l.recipeToShopping,
            icon: const Icon(Icons.add_shopping_cart),
            onPressed: () => pantryToShopping(context, ref, [product]),
          )
        : null;
    final subtitle = Wrap(
      spacing: 6,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          batches.isEmpty
              ? pantryAmount(l, 0, product.unit, locale)
              : l.pantryProductTotal(
                  pantryAmount(l, product.total, product.unit, locale),
                ),
        ),
        ...pantryStockBadges(l, product),
        if (expiries.isNotEmpty)
          PantryBadge(expiries.first.$1, danger: expiries.first.$2),
        if (batches.isEmpty && product.minQuantity != null)
          Text(
            l.pantryMinimumShort(
              pantryAmount(l, product.minQuantity!, product.unit, locale),
            ),
          ),
        if (batches.isNotEmpty) Text(where),
      ],
    );
    final menu = canWrite ? _menu(context, ref, l) : null;
    if (batches.isEmpty) {
      return ListTile(
        title: Text(product.name),
        subtitle: subtitle,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [?cart, ?menu]),
      );
    }
    return ExpansionTile(
      title: Text(product.name),
      subtitle: subtitle,
      trailing: cart == null && menu == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [?cart, ?menu, const Icon(Icons.expand_more)],
            ),
      childrenPadding: const EdgeInsets.only(left: 16),
      children: [
        for (final b in shown)
          batchTile(
            b,
            title: onePlace
                ? (b.expiresOn == null
                      ? l.pantryNoBestBefore
                      : l.pantryBestBefore(
                          numericDate(DateTime.parse(b.expiresOn!), formats),
                        ))
                : pantryLocationName(l, b.locationName ?? l.pantryUnlocated),
            showPlace: false,
          ),
      ],
    );
  }

  /// What can be done with the product as a whole. Servers before v2.104.0
  /// only delete one that has no batches left.
  Widget? _menu(BuildContext context, WidgetRef ref, AppLocalizations l) {
    final whole = ref.watch(serverSinceProvider((2, 104))).value ?? false;
    // A batch without a product stands here under a number of its own.
    if (product.id <= 0 || (!whole && product.batches.isNotEmpty)) return null;
    final outer = context;
    return PopupMenuButton<void Function()>(
      key: ValueKey('pantry product menu ${product.id}'),
      onSelected: (act) => act(),
      itemBuilder: (context) => [
        if (whole)
          PopupMenuItem(
            key: ValueKey('pantry product edit ${product.id}'),
            value: () => editPantryProduct(outer, ref, product),
            child: Text(l.pantryEditProduct),
          ),
        if (whole &&
            product.mergeTargets(ref.read(pantryStockProvider)).isNotEmpty)
          PopupMenuItem(
            key: ValueKey('pantry product merge ${product.id}'),
            value: () => mergePantryProduct(outer, ref, product),
            child: Text(l.pantryMergeProduct),
          ),
        PopupMenuItem(
          key: ValueKey('pantry product delete ${product.id}'),
          value: () => deletePantryProduct(outer, ref, product),
          child: Text(l.delete),
        ),
      ],
    );
  }
}

/// What the account may only look at: a batch with all it holds.
Future<void> showPantryDetails(
  BuildContext context,
  WidgetRef ref,
  PantryItem item,
) {
  final l = context.l10n;
  final locale = Localizations.localeOf(context).toString();
  final formats = ref.read(householdFormatsProvider).value;
  Widget line(String label, String? value) =>
      ListTile(dense: true, title: Text(label), subtitle: Text(value ?? '–'));
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(
        key: const ValueKey('pantry details'),
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              item.name,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          line(
            l.pantryQuantity,
            pantryAmount(l, item.quantity, item.unit, locale),
          ),
          line(
            l.pantryLocation,
            item.locationName == null
                ? l.pantryUnlocated
                : pantryLocationName(l, item.locationName!),
          ),
          line(l.pantryCategory, item.category),
          line(
            l.pantryExpires,
            item.expiresOn == null
                ? null
                : numericDate(DateTime.parse(item.expiresOn!), formats),
          ),
          if (item.purchasedOn case final bought?)
            line(
              l.pantryPurchased,
              numericDate(DateTime.parse(bought), formats),
            ),
          line(
            l.pantryMinQuantity,
            item.minQuantity == null
                ? null
                : pantryAmount(l, item.minQuantity!, item.unit, locale),
          ),
          line(l.pantryNotes, item.notes),
        ],
      ),
    ),
  );
}
