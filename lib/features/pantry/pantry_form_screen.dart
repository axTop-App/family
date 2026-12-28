import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/health/medication_draft.dart' show parseAmount;
import '../../core/look/clock.dart';
import '../../core/pantry/pantry.dart';
import '../../core/pantry/pantry_writer.dart';
import '../../core/widgets/common.dart';
import 'pantry_providers.dart';

/// What came of the form.
enum PantryFormResult {
  created,
  updated,
  deleted,

  /// The person wants to take an amount out of the batch.
  take,
}

Future<PantryFormResult?> openPantryForm(
  BuildContext context, {
  PantryItem? item,
}) => Navigator.of(context).push<PantryFormResult>(
  MaterialPageRoute(builder: (context) => PantryFormScreen(item: item)),
);

/// A batch of the pantry, new or to change.
class PantryFormScreen extends ConsumerStatefulWidget {
  const PantryFormScreen({super.key, this.item});

  final PantryItem? item;

  @override
  ConsumerState<PantryFormScreen> createState() => _PantryFormScreenState();
}

String _amountText(double? value, String locale) =>
    value == null ? '' : pantryNumber(value, locale);

class _PantryFormScreenState extends ConsumerState<PantryFormScreen> {
  late final _name = TextEditingController(text: widget.item?.name ?? '');
  final _quantity = TextEditingController();
  final _min = TextEditingController();
  late final _notes = TextEditingController(text: widget.item?.notes ?? '');
  late String _unit = widget.item?.unit ?? 'pcs';
  late int? _location = widget.item?.locationId;
  late String _category = widget.item?.category ?? pantryDefaultCategory;
  late String? _expires = widget.item?.expiresOn;
  late List<Object?> _start;
  String? _nameError;
  String? _quantityError;
  String? _minError;
  PantryFailure? _failure;
  var _saving = false;
  var _closing = false;
  var _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    final locale = Localizations.localeOf(context).toString();
    _quantity.text = _amountText(widget.item?.quantity ?? 1, locale);
    _min.text = _amountText(widget.item?.minQuantity, locale);
    _start = _state();
  }

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _min.dispose();
    _notes.dispose();
    super.dispose();
  }

  List<Object?> _state() => [
    _name.text.trim(),
    _quantity.text.trim(),
    _unit,
    _location,
    _category,
    _expires,
    _min.text.trim(),
    _notes.text.trim(),
  ];

  bool get _dirty => !_listEquals(_state(), _start);

  static bool _listEquals(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    _close();
  }

  /// On to taking an amount out; what was changed here is asked about
  /// first, as when leaving.
  Future<void> _take() async {
    if (_dirty) {
      final l = context.l10n;
      final sure = await confirmAction(
        context,
        title: l.eventDiscardTitle,
        confirm: l.eventDiscardConfirm,
      );
      if (!sure || !mounted) return;
    }
    _close(PantryFormResult.take);
  }

  void _close([PantryFormResult? result]) {
    setState(() => _closing = true);
    Navigator.of(context).pop(result);
  }

  Future<void> _pickDate() async {
    final today = ref.read(pantryTodayProvider);
    final current = _expires == null ? today : DateTime.parse(_expires!);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() => _expires = dayKey(picked));
  }

  Future<void> _save() async {
    final l = context.l10n;
    final name = _name.text.trim();
    final quantity = _quantity.text.trim().isEmpty
        ? 0
        : parseAmount(_quantity.text);
    final min = _min.text.trim().isEmpty ? null : parseAmount(_min.text);
    setState(() {
      _nameError = name.isEmpty ? l.recipeNameRequired : null;
      _quantityError = quantity == null || quantity < 0
          ? l.pantryQuantityInvalid
          : null;
      _minError = _min.text.trim().isNotEmpty && (min == null || min < 0)
          ? l.pantryQuantityInvalid
          : null;
    });
    if (_nameError != null || _quantityError != null || _minError != null) {
      return;
    }
    setState(() {
      _saving = true;
      _failure = null;
    });
    await ref.read(authProvider.future);
    final writer = ref.read(pantryWriterProvider);
    if (!mounted) return;
    if (writer == null) {
      setState(() {
        _saving = false;
        _failure = PantryFailure.offline;
      });
      return;
    }
    final notes = _notes.text.trim();
    final failure = await writer.save(
      (
        name: name,
        quantity: quantity!.toDouble(),
        unit: _unit,
        locationId: _location,
        category: _category,
        expiresOn: _expires,
        minQuantity: min?.toDouble(),
        notes: notes.isEmpty ? null : notes,
      ),
      item: widget.item?.id,
      minChanged: _min.text.trim() != _start[6],
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure != null) {
      setState(() => _failure = failure);
      return;
    }
    _close(
      widget.item == null ? PantryFormResult.created : PantryFormResult.updated,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final stock = ref.watch(pantryStockProvider);
    final formats = ref.watch(householdFormatsProvider).value;
    final item = widget.item;
    final failure = _failure;
    final categories = [
      ...stock.categories,
      if (!stock.categories.contains(_category)) _category,
    ];
    final locations = stock.locations;
    final location = locations.any((p) => p.id == _location) ? _location : null;
    return PopScope(
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(item == null ? l.pantryAddItem : l.pantryEditItem),
          actions: [
            if (_saving)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else ...[
              if (item != null)
                IconButton(
                  key: const ValueKey('pantry delete'),
                  tooltip: l.delete,
                  onPressed: () => _close(PantryFormResult.deleted),
                  icon: const Icon(Icons.delete_outline),
                ),
              TextButton(
                key: const ValueKey('pantry save'),
                onPressed: _save,
                child: Text(item == null ? l.add : l.save),
              ),
            ],
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (failure != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  pantryFailureText(l, failure),
                  key: const ValueKey('pantry failure'),
                  style: TextStyle(color: scheme.error),
                ),
              ),
            TextField(
              key: const ValueKey('pantry name'),
              controller: _name,
              autofocus: item == null,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() => _nameError = null),
              decoration: InputDecoration(
                labelText: '${l.recipeName}*',
                hintText: l.pantryNamePlaceholder,
                errorText: _nameError,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('pantry quantity'),
                    controller: _quantity,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() => _quantityError = null),
                    decoration: InputDecoration(
                      labelText: l.pantryQuantity,
                      errorText: _quantityError,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: const ValueKey('pantry unit'),
                    initialValue: _unit,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l.pantryUnit),
                    items: [
                      // A unit this app does not know stays to choose.
                      for (final unit in {...pantryUnits, ?widget.item?.unit})
                        DropdownMenuItem(
                          value: unit,
                          child: Text(pantryUnitLabel(l, unit, 1)),
                        ),
                    ],
                    onChanged: (unit) => setState(() => _unit = unit!),
                  ),
                ),
              ],
            ),
            // An exact amount that was used: the server subtracts it.
            if (item != null && item.quantity > 0)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const ValueKey('pantry take'),
                  onPressed: _saving ? null : _take,
                  icon: const Icon(Icons.output_outlined),
                  label: Text(l.pantryTakeAmount),
                ),
              ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int?>(
              key: const ValueKey('pantry location'),
              initialValue: location,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.pantryLocation),
              items: [
                DropdownMenuItem(value: null, child: Text(l.pantryUnlocated)),
                for (final place in locations)
                  DropdownMenuItem(
                    value: place.id,
                    child: Text(pantryLocationName(l, place.name)),
                  ),
              ],
              onChanged: (value) => setState(() => _location = value),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const ValueKey('pantry category'),
              initialValue: _category,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.pantryCategory),
              items: [
                for (final category in categories)
                  DropdownMenuItem(value: category, child: Text(category)),
              ],
              onChanged: (value) => setState(() => _category = value!),
            ),
            const SizedBox(height: 12),
            InputDecorator(
              decoration: InputDecoration(
                labelText: l.pantryExpires,
                helperText: l.pantryExpiresHint,
                helperMaxLines: 3,
                suffixIcon: _expires == null
                    ? null
                    : IconButton(
                        key: const ValueKey('pantry expires clear'),
                        tooltip: MaterialLocalizations.of(context)
                            .deleteButtonTooltip,
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => _expires = null),
                      ),
              ),
              child: InkWell(
                key: const ValueKey('pantry expires'),
                onTap: _pickDate,
                child: Text(
                  _expires == null
                      ? '–'
                      : numericDate(DateTime.parse(_expires!), formats),
                ),
              ),
            ),
            ExpansionTile(
              key: const ValueKey('pantry more'),
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              initiallyExpanded: _min.text.isNotEmpty || _notes.text.isNotEmpty,
              title: Text(l.mealsMoreDetails),
              subtitle: Text(l.pantryMoreDetailsHint),
              children: [
                TextField(
                  key: const ValueKey('pantry min'),
                  controller: _min,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() => _minError = null),
                  decoration: InputDecoration(
                    labelText: l.pantryMinQuantity,
                    helperText: l.pantryMinQuantityHint,
                    helperMaxLines: 4,
                    errorText: _minError,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('pantry notes'),
                  controller: _notes,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: l.pantryNotes,
                    hintText: l.pantryNotesPlaceholder,
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
