import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/server_since.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/db/database.dart';
import '../../core/health/medication_draft.dart' show parseAmount;
import '../../core/pantry/pantry.dart';
import '../../core/pantry/pantry_import.dart';
import '../../core/look/clock.dart';
import '../../core/pantry/pantry_writer.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import 'pantry_providers.dart';
import 'pantry_target_sheet.dart';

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
/// proposed as the web app does, and all of it can still be changed. An
/// item can go into a row of the pantry the person picks, and be split over
/// several.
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

/// What goes into one row of the pantry: a checked item, or with [part]
/// above 0 a further part of it.
class _Row {
  _Row(this.item, PantryImportPreset preset, String locale)
    : part = 0,
      quantity = TextEditingController(
        text: pantryNumber(preset.quantity, locale),
      ),
      unit = preset.unit,
      location = preset.locationId;

  /// Another part of [of]: its amount is for the person to say.
  _Row.partOf(_Row of, this.part)
    : item = of.item,
      quantity = TextEditingController(),
      unit = of.unit,
      location = of.location;

  final ShoppingItemRow item;
  final int part;
  final TextEditingController quantity;
  String unit;
  int? location;
  String? expires;
  PantryTarget target = const PantryTargetAuto();
  String? error;

  /// Tells the fields of the row apart from those of the others.
  String get key => part == 0 ? '${item.id}' : '${item.id}.$part';

  /// The row of [stock] it goes into, where the person picked one.
  PantryItem? rowIn(PantryStock stock) => switch (target) {
    PantryTargetRow(:final id) => stock.item(id),
    _ => null,
  };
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
  int _parts = 0;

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
      // The server adds only to a row in the same unit; the field says so.
      final target = row.rowIn(stock);
      if (row.target is PantryTargetRow &&
          (target == null || target.unit != row.unit)) {
        valid = false;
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
          // The row that was picked is where it is.
          locationId: row.target is PantryTargetRow ? null : row.location,
          expiresOn: row.rowIn(stock)?.expiresOn == null ? row.expires : null,
          target: switch (row.target) {
            PantryTargetRow(:final id) => id,
            _ => null,
          },
          createNew: row.target is PantryTargetNew,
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
    final removed = {for (final row in sent) held[row.item.id]!}.toList();
    if (clear) {
      await repository.clearChecked(
        widget.listId,
        only: {for (final item in removed) item.id},
      );
    }
    final places = {
      for (final row in sent)
        row.target is PantryTargetRow
            ? row.rowIn(stock)?.locationId
            : row.location,
    };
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
    // Older servers find the row on their own.
    final pick = ref.watch(serverSinceProvider((2, 104))).value ?? false;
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
          Text(l.pantryImportIntro(widget.items.length)),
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
          for (final row in rows) _row(row, stock, pick: pick),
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

  void _split(_Row row) {
    final rows = _rows!;
    setState(() {
      final last = rows.lastIndexWhere((r) => r.item.id == row.item.id);
      rows.insert(last + 1, _Row.partOf(row, ++_parts));
    });
  }

  void _unsplit(_Row row) {
    setState(() => _rows!.remove(row));
    // The field still shows until the page is drawn anew.
    WidgetsBinding.instance.addPostFrameCallback((_) => row.quantity.dispose());
  }

  Future<void> _pickTarget(_Row row, PantryStock stock) async {
    final target = await pickPantryTarget(
      context,
      stock: stock,
      name: row.item.name,
      unit: row.unit,
      current: row.target,
    );
    if (target != null && mounted) setState(() => row.target = target);
  }

  Future<void> _pickExpiry(_Row row) async {
    final today = ref.read(pantryTodayProvider);
    final picked = await showDatePicker(
      context: context,
      initialDate: row.expires == null ? today : DateTime.parse(row.expires!),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => row.expires = dayKey(picked));
    }
  }

  Widget _row(_Row row, PantryStock stock, {required bool pick}) {
    final l = context.l10n;
    final id = row.key;
    final places = stock.locations;
    final picked = row.target is PantryTargetRow;
    final target = row.rowIn(stock);
    final formats = ref.watch(householdFormatsProvider).value;
    return Padding(
      key: ValueKey('to pantry row $id'),
      padding: EdgeInsets.fromLTRB(row.part == 0 ? 0 : 16, 8, 0, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  row.item.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (row.part == 0)
                Tooltip(
                  message: l.pantryImportSplitHint,
                  child: TextButton.icon(
                    key: ValueKey('to pantry split $id'),
                    onPressed: _busy ? null : () => _split(row),
                    icon: const Icon(Icons.call_split),
                    label: Text(l.pantryImportSplit),
                  ),
                )
              else
                IconButton(
                  key: ValueKey('to pantry unsplit $id'),
                  tooltip: l.pantryImportSplitRemove,
                  onPressed: _busy ? null : () => _unsplit(row),
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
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
          if (pick) ...[
            const SizedBox(height: 8),
            InkWell(
              key: ValueKey('to pantry target $id'),
              onTap: _busy ? null : () => _pickTarget(row, stock),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: l.pantryImportTarget,
                  suffixIcon: const Icon(Icons.arrow_drop_down),
                  suffixIconConstraints: const BoxConstraints(),
                  errorText: !picked
                      ? null
                      : target == null
                      ? l.pantryImportTargetGone
                      : target.unit != row.unit
                      ? l.pantryImportTargetUnitError(
                          pantryUnitLabel(l, target.unit, 1),
                          pantryUnitLabel(l, row.unit, 1),
                        )
                      : null,
                  errorMaxLines: 3,
                ),
                child: Text(switch (row.target) {
                  PantryTargetAuto() => l.pantryImportTargetAuto,
                  PantryTargetNew() => l.pantryImportTargetNew,
                  PantryTargetRow() =>
                    target == null ? '–' : pantryTargetText(l, target, formats),
                }),
              ),
            ),
          ],
          // A row that was picked keeps its place, and the date it has.
          if (!picked) ...[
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
          if (target?.expiresOn == null) ...[
            const SizedBox(height: 8),
            InkWell(
              key: ValueKey('to pantry expires $id'),
              onTap: () => _pickExpiry(row),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: l.pantryImportBestBefore,
                  suffixIcon: row.expires == null
                      ? null
                      : IconButton(
                          key: ValueKey('to pantry expires clear $id'),
                          tooltip: MaterialLocalizations.of(context)
                              .deleteButtonTooltip,
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(() => row.expires = null),
                        ),
                ),
                child: Text(
                  row.expires == null
                      ? '–'
                      : numericDate(DateTime.parse(row.expires!), formats),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
