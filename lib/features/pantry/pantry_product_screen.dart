import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/health/medication_draft.dart' show parseAmount;
import '../../core/pantry/pantry.dart';
import '../../core/pantry/pantry_import.dart' show pantryMatchKey;
import '../../core/pantry/pantry_writer.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'pantry_providers.dart';

// A product as a whole: its name, unit, category and minimum for all its
// batches, joining it with another one, and deleting it with its stock.

/// Opens the form of [product] and says what came of it.
Future<void> editPantryProduct(
  BuildContext context,
  WidgetRef ref,
  PantryProduct product,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final done = await Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (context) => PantryProductScreen(product: product),
    ),
  );
  if (done == null) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(done)));
}

/// Asks which product [product] goes into, and moves it there.
Future<void> mergePantryProduct(
  BuildContext context,
  WidgetRef ref,
  PantryProduct product,
) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final targets = product.mergeTargets(ref.read(pantryStockProvider));
  if (targets.isEmpty) return;
  final into = await showDialog<PantryProduct>(
    context: context,
    builder: (context) => _MergeDialog(product: product, targets: targets),
  );
  if (into == null) return;
  final failure = await _merge(container, product, into);
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(
          failure == null
              ? l.pantryMerged(product.name, into.name)
              : pantryFailureText(l, failure),
        ),
      ),
    );
}

Future<PantryFailure?> _merge(
  ProviderContainer container,
  PantryProduct product,
  PantryProduct into,
) async {
  final writer = container.read(pantryWriterProvider);
  if (writer == null) return PantryFailure.offline;
  final failure = await writer.mergeProduct(product.id, into: into.id);
  // The recipes name the product their ingredients mean.
  if (failure == null) await rereadPantryLinks(container);
  return failure;
}

/// Deletes [product], after a question where batches go with it, and with
/// the time to take it back.
Future<void> deletePantryProduct(
  BuildContext context,
  WidgetRef ref,
  PantryProduct product,
) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final batches = product.batches.length;
  if (batches > 0) {
    final sure = await confirmAction(
      context,
      title: l.pantryDeleteProductConfirm(batches, product.name),
      detail: l.pantryDeleteProductDetail,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure) return;
  }
  deletePantryLater(
    container,
    messenger,
    l,
    product: product.id,
    batches: batches,
    // What else goes along is said while it can still be taken back.
    message: batches > 0
        ? l.pantryProductDeletedWithBatches(batches, product.name)
        : product.matchCount > 0
        ? l.pantryProductDeletedWithLinks(product.matchCount, product.name)
        : null,
  );
}

class _MergeDialog extends StatefulWidget {
  const _MergeDialog({required this.product, required this.targets});

  final PantryProduct product;
  final List<PantryProduct> targets;

  @override
  State<_MergeDialog> createState() => _MergeDialogState();
}

class _MergeDialogState extends State<_MergeDialog> {
  late PantryProduct _into = widget.targets.first;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final name = widget.product.name;
    return AlertDialog(
      title: Text(l.pantryMergeTitle(name)),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<PantryProduct>(
            key: const ValueKey('pantry merge target'),
            initialValue: _into,
            isExpanded: true,
            decoration: InputDecoration(labelText: l.pantryMergeTarget),
            items: [
              for (final target in widget.targets)
                DropdownMenuItem(value: target, child: Text(target.name)),
            ],
            onChanged: (target) => setState(() => _into = target!),
          ),
          const SizedBox(height: 12),
          Text(
            l.pantryMergeHint(name),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const ValueKey('pantry merge submit'),
          onPressed: () => Navigator.pop(context, _into),
          child: Text(l.pantryMergeAction),
        ),
      ],
    );
  }
}

/// The form of a product; it closes with the sentence that says what was
/// done.
class PantryProductScreen extends ConsumerStatefulWidget {
  const PantryProductScreen({super.key, required this.product});

  final PantryProduct product;

  @override
  ConsumerState<PantryProductScreen> createState() =>
      _PantryProductScreenState();
}

class _PantryProductScreenState extends ConsumerState<PantryProductScreen> {
  late final _name = TextEditingController(text: widget.product.name);
  final _min = TextEditingController();
  late String _unit = widget.product.unit;
  late String _category = widget.product.category;
  String? _minStart;
  String? _nameError;
  String? _minError;
  PantryFailure? _failure;
  var _saving = false;
  var _closing = false;

  bool get _dirty =>
      _name.text.trim() != widget.product.name ||
      _min.text.trim() != _minStart ||
      _unit != widget.product.unit ||
      _category != widget.product.category;

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (sure && mounted) _close();
  }

  void _close([String? done]) {
    setState(() => _closing = true);
    Navigator.of(context).pop(done);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_minStart != null) return;
    final locale = Localizations.localeOf(context).toString();
    final min = widget.product.minQuantity;
    _min.text = _minStart = min == null ? '' : pantryNumber(min, locale);
  }

  @override
  void dispose() {
    _name.dispose();
    _min.dispose();
    super.dispose();
  }

  /// Only what changed goes along, so that a new category does not write
  /// the name onto every batch.
  Map<String, dynamic>? _changes() {
    final l = context.l10n;
    final product = widget.product;
    final name = _name.text.trim();
    final typed = _min.text.trim();
    final min = typed.isEmpty ? null : parseAmount(typed);
    setState(() {
      _nameError = name.isEmpty ? l.recipeNameRequired : null;
      _minError = typed.isNotEmpty && (min == null || min < 0)
          ? l.pantryQuantityInvalid
          : null;
    });
    if (_nameError != null || _minError != null) return null;
    return {
      if (name != product.name) 'name': name,
      if (_unit != product.unit) 'unit': _unit,
      if (_category != product.category) 'category': _category,
      if (typed != _minStart) 'min_quantity': min?.toDouble(),
    };
  }

  Future<void> _save() async {
    final l = context.l10n;
    final container = ProviderScope.containerOf(context, listen: false);
    final product = widget.product;
    final changes = _changes();
    if (changes == null) return;
    if (changes.isEmpty) return _close();
    setState(() {
      _saving = true;
      _failure = null;
    });
    await ref.read(authProvider.future);
    final writer = ref.read(pantryWriterProvider);
    var failure = writer == null
        ? PantryFailure.offline
        : await writer.editProduct(product.id, changes);
    if (!mounted) return;
    if (failure == null) {
      _close(l.pantryProductUpdated);
      return;
    }
    // Another product is called this already: the two can be one. A new unit
    // is no part of that, the amounts would not add up.
    if (failure == PantryFailure.productExists) {
      final other = product
          .mergeTargets(ref.read(pantryStockProvider))
          .where(
            (p) =>
                _unit == product.unit &&
                pantryMatchKey(p.name) == pantryMatchKey(_name.text),
          )
          .firstOrNull;
      if (other != null) {
        final merge = await confirmAction(
          context,
          title: l.pantryProductExistsMerge(other.name, product.name),
          detail: l.pantryMergeHint(product.name),
          confirm: l.pantryMergeAction,
        );
        if (!mounted) return;
        if (!merge) {
          setState(() => _saving = false);
          return;
        }
        failure = await _merge(container, product, other);
        if (!mounted) return;
        if (failure == null) {
          _close(l.pantryMerged(product.name, other.name));
          return;
        }
      }
    }
    setState(() {
      _saving = false;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final known = ref.watch(pantryStockProvider).categories;
    return FormGuard(
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.pantryEditProduct),
          actions: [
            TextButton(
              key: const ValueKey('pantry product save'),
              onPressed: _saving ? null : _save,
              child: Text(l.save),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (_failure case final failure?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  pantryFailureText(l, failure),
                  key: const ValueKey('pantry product failure'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            Text(l.pantryProductEditHint, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('pantry product name'),
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() => _nameError = null),
              decoration: InputDecoration(
                labelText: '${l.recipeName}*',
                errorText: _nameError,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const ValueKey('pantry product unit'),
              initialValue: _unit,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.pantryUnit),
              items: [
                for (final unit in {...pantryUnits, widget.product.unit})
                  DropdownMenuItem(
                    value: unit,
                    child: Text(pantryUnitLabel(l, unit, 1)),
                  ),
              ],
              onChanged: (unit) => setState(() => _unit = unit!),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const ValueKey('pantry product category'),
              initialValue: _category,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.pantryCategory),
              items: [
                for (final category in {...known, _category})
                  DropdownMenuItem(value: category, child: Text(category)),
              ],
              onChanged: (category) => setState(() => _category = category!),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('pantry product min'),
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
          ],
        ),
      ),
    );
  }
}
