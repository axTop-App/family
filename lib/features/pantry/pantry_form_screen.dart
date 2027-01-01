import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/server_since.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/categories/category_admin.dart';
import '../../core/health/medication_draft.dart' show parseAmount;
import '../../core/look/clock.dart';
import '../../core/pantry/pantry.dart';
import '../../core/pantry/pantry_writer.dart';
import '../../core/shopping/shopping_category_admin.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../categories/category_manager_screen.dart'
    show ManagerTexts, categoryErrorText;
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
  late String? _bought = widget.item?.purchasedOn;
  late List<Object?> _start;
  String? _nameError;
  String? _quantityError;
  String? _minError;
  PantryFailure? _failure;

  /// Why a new category was refused, in the words of the shopping.
  String? _refused;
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
    _bought,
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

  /// The day it was bought; the server takes none after the household's
  /// today, but one it holds already stays.
  Future<void> _pickBought() async {
    final today = ref.read(pantryTodayProvider);
    final current = _bought == null ? today : DateTime.parse(_bought!);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: current.isAfter(today) ? current : today,
    );
    if (picked == null || !mounted) return;
    setState(() => _bought = dayKey(picked));
  }

  /// A new place, asked for over the form, so that what was typed there
  /// stays. One of that name that is there already is chosen.
  Future<void> _newLocation() async {
    final l = context.l10n;
    final name = await _askName(l.pantryAddLocation);
    if (name == null || !mounted) return;
    PantryLocation? held() => ref
        .read(pantryStockProvider)
        .locations
        .where(
          (p) =>
              _sameName(p.name, name) ||
              _sameName(pantryLocationName(l, p.name), name),
        )
        .firstOrNull;
    if (held() == null) {
      final failure = await _create((writer) => writer.addLocation(name));
      // Somebody else added it meanwhile: theirs is the one.
      if (!mounted ||
          (failure != null && failure != PantryFailure.locationExists)) {
        return;
      }
      await _settled(() => held() != null);
    }
    if (mounted) setState(() => _location = held()?.id ?? _location);
  }

  /// A new category; the list is the one of the shopping.
  Future<void> _newCategory() async {
    final l = context.l10n;
    final name = await _askName(l.pantryNewCategoryPrompt);
    if (name == null || !mounted) return;
    String? held() => ref
        .read(pantryStockProvider)
        .categories
        .where((c) => _sameName(c, name))
        .firstOrNull;
    if (held() == null) {
      setState(() => _saving = true);
      String? refused;
      try {
        await ref.read(shoppingCategoryAdminProvider).add(name);
      } on CategoryException catch (error) {
        if (error.failure != CategoryFailure.exists) {
          refused = categoryErrorText(
            l,
            error,
            ManagerTexts.categories(
              l,
              deleteDetail: l.shoppingCategoryDeleteDetail,
              notAllowed: l.shoppingCategoryNotAllowed,
            ),
          );
        }
      }
      if (refused == null) await ref.read(pantryWriterProvider)?.reread();
      if (!mounted) return;
      setState(() {
        _saving = false;
        _refused = refused;
        _failure = null;
      });
      if (refused != null) return;
      await _settled(() => held() != null);
    }
    if (mounted) setState(() => _category = held() ?? _category);
  }

  /// Names are the same as the server compares them.
  static bool _sameName(String a, String b) =>
      a.trim().toLowerCase() == b.trim().toLowerCase();

  Future<PantryFailure?> _create(
    Future<PantryFailure?> Function(PantryWriter writer) send,
  ) async {
    setState(() => _saving = true);
    final writer = ref.read(pantryWriterProvider);
    final failure = writer == null ? PantryFailure.offline : await send(writer);
    if (!mounted) return failure;
    setState(() {
      _saving = false;
      _refused = null;
      _failure = failure == PantryFailure.locationExists ? null : failure;
    });
    return failure;
  }

  /// What was read again reaches the page with the next turn of the store.
  Future<void> _settled(bool Function() there) async {
    for (var i = 0; i < 20 && mounted && !there(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
  }

  Future<String?> _askName(String title) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _NameDialog(title: title),
    );
    final trimmed = name?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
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
      _refused = null;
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
        purchasedOn: _bought,
        minQuantity: min?.toDouble(),
        notes: notes.isEmpty ? null : notes,
      ),
      item: widget.item?.id,
      minChanged: _min.text.trim() != _start[6],
      boughtChanged: _bought != widget.item?.purchasedOn,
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
    final item = widget.item;
    final failure = _failure;
    final refused =
        _refused ?? (failure == null ? null : pantryFailureText(l, failure));
    final canShop =
        ref.watch(authProvider).value?.canWrite('shopping') ?? false;
    // Older servers do not know when a batch was bought.
    final hasBought =
        _bought != null ||
        item?.purchasedOn != null ||
        (ref.watch(serverSinceProvider((2, 104))).value ?? false);
    final categories = [
      ...stock.categories,
      if (!stock.categories.contains(_category)) _category,
    ];
    final locations = stock.locations;
    final location = locations.any((p) => p.id == _location) ? _location : null;
    return FormGuard(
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
            if (refused != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  refused,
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
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    key: const ValueKey('pantry location'),
                    initialValue: location,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l.pantryLocation),
                    items: [
                      DropdownMenuItem(
                        value: null,
                        child: Text(l.pantryUnlocated),
                      ),
                      for (final place in locations)
                        DropdownMenuItem(
                          value: place.id,
                          child: Text(pantryLocationName(l, place.name)),
                        ),
                    ],
                    onChanged: (value) => setState(() => _location = value),
                  ),
                ),
                IconButton(
                  key: const ValueKey('pantry new location'),
                  tooltip: l.pantryAddLocation,
                  onPressed: _saving ? null : _newLocation,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: const ValueKey('pantry category'),
                    initialValue: _category,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l.pantryCategory),
                    items: [
                      for (final category in categories)
                        DropdownMenuItem(
                          value: category,
                          child: Text(category),
                        ),
                    ],
                    onChanged: (value) => setState(() => _category = value!),
                  ),
                ),
                if (canShop)
                  IconButton(
                    key: const ValueKey('pantry new category'),
                    tooltip: l.pantryNewCategory,
                    onPressed: _saving ? null : _newCategory,
                    icon: const Icon(Icons.add),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _dateField(
              'pantry expires',
              label: l.pantryExpires,
              hint: l.pantryExpiresHint,
              value: _expires,
              onPick: _pickDate,
              onClear: () => setState(() => _expires = null),
            ),
            if (hasBought) ...[
              const SizedBox(height: 12),
              _dateField(
                'pantry purchased',
                label: l.pantryPurchased,
                value: _bought,
                onPick: _pickBought,
                onClear: () => setState(() => _bought = null),
              ),
            ],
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

  Widget _dateField(
    String key, {
    required String label,
    required String? value,
    required VoidCallback onPick,
    required VoidCallback onClear,
    String? hint,
  }) {
    final formats = ref.watch(householdFormatsProvider).value;
    return InkWell(
      key: ValueKey(key),
      onTap: onPick,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          helperText: hint,
          helperMaxLines: 3,
          suffixIcon: value == null
              ? null
              : IconButton(
                  key: ValueKey('$key clear'),
                  tooltip: MaterialLocalizations.of(context)
                      .deleteButtonTooltip,
                  icon: const Icon(Icons.clear),
                  onPressed: onClear,
                ),
        ),
        child: Text(
          value == null ? '–' : numericDate(DateTime.parse(value), formats),
        ),
      ),
    );
  }
}

/// Asks for the name of a place or category.
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title});

  final String title;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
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
      title: Text(widget.title),
      content: TextField(
        key: const ValueKey('pantry new name'),
        controller: _name,
        autofocus: true,
        maxLength: 100,
        textCapitalization: TextCapitalization.sentences,
        onSubmitted: (name) => Navigator.pop(context, name),
        decoration: InputDecoration(labelText: l.recipeName),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const ValueKey('pantry new save'),
          onPressed: () => Navigator.pop(context, _name.text),
          child: Text(l.add),
        ),
      ],
    );
  }
}
