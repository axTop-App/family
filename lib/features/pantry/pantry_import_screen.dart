import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/db/database.dart';
import '../../core/health/medication_draft.dart' show parseAmount;
import '../../core/pantry/pantry.dart';
import '../../core/pantry/pantry_import.dart';
import '../../core/pantry/pantry_writer.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import 'pantry_providers.dart';

/// Brings what was just checked up to the server, before the server is
/// asked to take the checked items; it takes only what it knows checked.
final pantryImportSyncProvider = Provider<Future<void> Function()>(
  (ref) =>
      () => ref.read(syncProvider.notifier).syncNow(),
);

/// Opens the page that takes the [checked] items of the list [listId]
/// into the pantry.
Future<void> openPantryImport(
  BuildContext context,
  int listId,
  List<ShoppingItemRow> checked,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (context) => PantryImportScreen(listId: listId, items: checked),
  ),
);

/// "To pantry": one row for each checked item, with amount, unit and place
/// proposed as the web app does, and all of it can still be changed.
class PantryImportScreen extends ConsumerStatefulWidget {
  const PantryImportScreen({
    super.key,
    required this.listId,
    required this.items,
  });

  final int listId;
  final List<ShoppingItemRow> items;

  @override
  ConsumerState<PantryImportScreen> createState() => _PantryImportState();
}

class _Row {
  _Row(this.item, PantryImportPreset preset, String locale)
    : quantity = TextEditingController(
        text: pantryNumber(preset.quantity, locale),
      ),
      unit = preset.unit,
      location = preset.locationId;

  final ShoppingItemRow item;
  final TextEditingController quantity;
  String unit;
  int? location;
  String? error;
}

class _PantryImportState extends ConsumerState<PantryImportScreen> {
  List<_Row>? _rows;
  String? _allTo;
  bool _clear = true;
  bool _busy = false;
  String? _failure;

  /// As in the web app, the proposals start from the pantry as it stands
  /// now; offline from what the device holds.
  bool _read = false;

  @override
  void initState() {
    super.initState();
    Future(() async {
      await ref.read(authProvider.future);
      await ref.read(pantryWriterProvider)?.reread();
      if (mounted) setState(() => _read = true);
    });
  }

  @override
  void dispose() {
    for (final row in _rows ?? const <_Row>[]) {
      row.quantity.dispose();
    }
    super.dispose();
  }

  List<_Row> _rowsFor(PantryStock stock, String locale) {
    final decimal = NumberFormat.decimalPattern(locale).symbols.DECIMAL_SEP;
    return _rows ??= [
      for (final item in widget.items)
        _Row(
          item,
          pantryImportPreset(
            name: item.name,
            category: item.category,
            quantity: item.quantity,
            decimal: decimal,
            stock: stock,
          ),
          locale,
        ),
    ];
  }

  Future<void> _apply(List<_Row> rows, PantryStock stock) async {
    final l = context.l10n;
    var valid = true;
    final amounts = <_Row, double>{};
    for (final row in rows) {
      final amount = parseAmount(row.quantity.text);
      row.error = amount == null || amount <= 0
          ? l.pantryImportQuantityInvalid
          : null;
      if (amount == null || amount <= 0) {
        valid = false;
      } else {
        amounts[row] = amount.toDouble();
      }
    }
    setState(() {
      _failure = null;
      _busy = valid;
    });
    if (!valid) return;

    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    await ref.read(authProvider.future);
    final writer = ref.read(pantryWriterProvider);
    final session = ref.read(authProvider).value;
    final clear = _clear && (session?.canWrite('shopping') ?? false);
    if (writer == null) return _fail(PantryFailure.signedOut);

    // The server takes only what is checked there: what was just checked
    // goes up first.
    await ref.read(pantryImportSyncProvider)();
    final db = ref.read(databaseProvider);
    final list = await (db.select(
      db.shoppingLists,
    )..where((t) => t.id.equals(widget.listId))).getSingleOrNull();
    final held = {
      for (final item in await (db.select(
        db.shoppingItems,
      )..where((t) => t.id.isIn([for (final row in rows) row.item.id]))).get())
        item.id: item,
    };
    final sent = [
      for (final row in rows)
        if (held[row.item.id]?.serverId != null) row,
    ];
    final listServer = list?.serverId;
    if (listServer == null || sent.isEmpty) {
      return _fail(PantryFailure.offline);
    }
    final result = await writer.importShopping(listServer, [
      for (final row in sent)
        (
          item: held[row.item.id]!.serverId!,
          quantity: amounts[row]!,
          unit: row.unit,
          locationId: row.location,
        ),
    ]);
    if (!mounted) return;
    if (result.failure case final failure?) return _fail(failure);

    Navigator.of(context).pop();
    if (result.stored == 0) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(l.pantryImportNothing)));
      return;
    }
    final repository = container.read(shoppingRepositoryProvider);
    final removed = [for (final row in sent) held[row.item.id]!];
    if (clear) {
      await repository.clearChecked(
        widget.listId,
        only: {for (final item in removed) item.id},
      );
    }
    final places = {for (final row in sent) row.location};
    final place = places.length == 1 && places.first != null
        ? stock.location(places.first!)
        : null;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            place == null
                ? l.pantryImportDone(result.stored)
                : l.pantryImportDoneAt(
                    result.stored,
                    pantryLocationName(l, place.name),
                  ),
          ),
          duration: const Duration(seconds: 5),
          persist: false,
          action: SnackBarAction(
            label: l.undo,
            onPressed: () async {
              final failure = await writer.undoImport(result.changes);
              if (failure != null) {
                messenger.showSnackBar(
                  SnackBar(content: Text(pantryFailureText(l, failure))),
                );
                return;
              }
              if (!clear) return;
              for (final item in removed) {
                await repository.addItem(
                  item.listId,
                  name: item.name,
                  quantity: item.quantity,
                  category: item.category,
                  notes: item.notes,
                  url: item.url,
                  checked: true,
                );
              }
            },
          ),
        ),
      );
  }

  void _fail(PantryFailure failure) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failure = pantryFailureText(context.l10n, failure);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final stock = ref.watch(pantryStockProvider);
    final session = ref.watch(authProvider).value;
    // The proposals need the pantry the device holds.
    if (!_read || !ref.watch(pantryReadProvider)) {
      return Scaffold(
        appBar: AppBar(title: Text(l.pantryImportTitle)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final rows = _rowsFor(stock, l.localeName);
    final places = stock.locations;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.pantryImportTitle),
        actions: [
          TextButton(
            key: const ValueKey('to pantry apply'),
            onPressed: _busy ? null : () => _apply(rows, stock),
            child: Text(l.pantryImportApply),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(l.pantryImportIntro(rows.length)),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: const ValueKey('to pantry all'),
            initialValue: _allTo,
            isExpanded: true,
            hint: Text(l.pantryImportAllToPick),
            decoration: InputDecoration(labelText: l.pantryImportAllTo),
            items: [
              DropdownMenuItem(value: '', child: Text(l.pantryUnlocated)),
              for (final place in places)
                DropdownMenuItem(
                  value: '${place.id}',
                  child: Text(pantryLocationName(l, place.name)),
                ),
            ],
            onChanged: (value) => setState(() {
              _allTo = value;
              for (final row in rows) {
                row.location = int.tryParse(value ?? '');
              }
            }),
          ),
          const SizedBox(height: 8),
          for (final row in rows) _row(row, places),
          if (session?.canWrite('shopping') ?? false)
            SwitchListTile(
              key: const ValueKey('to pantry clear'),
              contentPadding: EdgeInsets.zero,
              title: Text(l.pantryImportClear),
              value: _clear,
              onChanged: (value) => setState(() => _clear = value),
            ),
          if (_failure case final failure?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                failure,
                key: const ValueKey('to pantry failure'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  Widget _row(_Row row, List<PantryLocation> places) {
    final l = context.l10n;
    final id = row.item.id;
    return Padding(
      key: ValueKey('to pantry row $id'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(row.item.name, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Semantics(
                  label: l.pantryImportQuantityOf(row.item.name),
                  child: TextField(
                    key: ValueKey('to pantry quantity $id'),
                    controller: row.quantity,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: l.pantryQuantity,
                      errorText: row.error,
                      errorMaxLines: 2,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  key: ValueKey('to pantry unit $id'),
                  initialValue: row.unit,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l.pantryUnit),
                  items: [
                    for (final unit in {...pantryUnits, row.unit})
                      DropdownMenuItem(
                        value: unit,
                        child: Text(pantryUnitLabel(l, unit, 1)),
                      ),
                  ],
                  onChanged: (unit) => setState(() => row.unit = unit!),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int?>(
            key: ValueKey('to pantry location $id'),
            initialValue: places.any((p) => p.id == row.location)
                ? row.location
                : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: l.pantryLocation),
            items: [
              DropdownMenuItem(value: null, child: Text(l.pantryUnlocated)),
              for (final place in places)
                DropdownMenuItem(
                  value: place.id,
                  child: Text(pantryLocationName(l, place.name)),
                ),
            ],
            onChanged: (value) => setState(() => row.location = value),
          ),
        ],
      ),
    );
  }
}
