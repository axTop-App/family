import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/look/clock.dart';
import '../../core/meals/meal_writer.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/time/clock.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../meals/meals_providers.dart';
import '../recipes/recipes_providers.dart';

/// "Aus dem Essensplan": puts the ingredients of the meals of some days on
/// [list], as the web app does from the menu of a list. Says afterwards
/// what came on and offers to take it back.
Future<void> showMealPlanImport(
  BuildContext context,
  WidgetRef ref,
  ShoppingListRow list,
) async {
  final server = list.serverId;
  if (server == null) return;
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final sync = ref.read(syncProvider.notifier);
  final container = ProviderScope.containerOf(context, listen: false);
  final today = householdToday(
    ref.read(householdZoneProvider).value,
    ref.read(clockProvider),
  );
  final result = await showDialog<MealTransfer>(
    context: context,
    builder: (context) => _MealPlanImport(list: server, today: today),
  );
  if (result == null) return;
  unawaited(sync.syncNow());
  if (result.added.isEmpty && result.raised.isEmpty) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.recipeTransferAllPresent)));
    return;
  }
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        persist: false,
        duration: recipeUndoTime,
        content: Text(mealTransferText(l, result, list.name)),
        action: SnackBarAction(
          label: l.undo,
          onPressed: () async {
            final writer = container.read(mealWriterProvider);
            if (writer == null) return;
            final failure = await writer.undoTransfer(result);
            messenger
              ..clearSnackBars()
              ..showSnackBar(
                SnackBar(
                  content: Text(
                    failure == null
                        ? mealTransferUndoneText(l, result)
                        : mealFailureText(l, failure),
                  ),
                ),
              );
            if (failure == null) unawaited(sync.syncNow());
          },
        ),
      ),
    );
}

/// What [preview] says: how many come on from how many meals, how many are
/// there and get more, and how many are there already, or what went wrong.
String mealPlanPreviewText(AppLocalizations l, MealPlanPreview preview) {
  if (preview.failure case final failure?) return mealFailureText(l, failure);
  if (preview.transferred == 0) return l.shoppingImportMealsEmpty;
  return [
    if (preview.added > 0)
      l.shoppingImportMealsPreview(
        preview.added,
        l.shoppingImportMealsPreviewMeals(preview.meals),
      ),
    if (preview.raised > 0) l.shoppingImportMealsPreviewRaised(preview.raised),
    if (preview.skipped > 0)
      preview.added > 0 || preview.raised > 0
          ? l.shoppingImportMealsPreviewSkipped(preview.skipped)
          : l.recipeTransferAllPresent,
  ].join(' ');
}

class _MealPlanImport extends ConsumerStatefulWidget {
  const _MealPlanImport({required this.list, required this.today});

  /// The list at the server.
  final int list;
  final DateTime today;

  @override
  ConsumerState<_MealPlanImport> createState() => _MealPlanImportState();
}

class _MealPlanImportState extends ConsumerState<_MealPlanImport> {
  late DateTime _from = widget.today;

  // A week, as the web app proposes.
  late DateTime _to = DateTime(
    widget.today.year,
    widget.today.month,
    widget.today.day + 6,
  );

  /// The line under the days: the preview, or what went wrong.
  String? _said;
  bool _busy = false;

  /// Counts the previews: an answer to days no longer chosen is dropped.
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    _preview();
  }

  Future<void> _preview() async {
    final writer = ref.read(mealWriterProvider);
    if (writer == null) return;
    final asked = ++_asked;
    setState(() => _said = null);
    final preview = await writer.previewMealPlan(
      widget.list,
      dayKey(_from),
      dayKey(_to),
    );
    if (!mounted || asked != _asked) return;
    setState(() => _said = mealPlanPreviewText(context.l10n, preview));
  }

  Future<void> _pick({required bool from}) async {
    final day = await showDatePicker(
      context: context,
      initialDate: from ? _from : _to,
      // "Bis" not before "Von"; a "Von" after "Bis" takes "Bis" along.
      firstDate: from ? DateTime(widget.today.year - 5) : _from,
      lastDate: DateTime(widget.today.year + 5, 12, 31),
    );
    if (day == null || !mounted) return;
    setState(() {
      if (from) {
        _from = day;
        if (_to.isBefore(day)) _to = day;
      } else {
        _to = day;
      }
    });
    await _preview();
  }

  Future<void> _apply() async {
    final writer = ref.read(mealWriterProvider);
    if (writer == null || _busy) return;
    final l = context.l10n;
    _asked++;
    setState(() => _busy = true);
    final result = await writer.importMealPlan(
      widget.list,
      dayKey(_from),
      dayKey(_to),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result.failure case final failure?) {
      setState(() => _said = mealFailureText(l, failure));
      return;
    }
    // Nothing in those days: said where the preview said it.
    if (result.transferred == 0) {
      setState(() => _said = l.shoppingImportMealsEmpty);
      return;
    }
    Navigator.of(context).pop(result);
  }

  Widget _day(String label, DateTime day, {required bool from}) => InkWell(
    key: ValueKey(from ? 'meal import from' : 'meal import to'),
    onTap: _busy ? null : () => _pick(from: from),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: const Icon(Icons.event_outlined),
      ),
      child: Text(numericDate(day)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(l.shoppingImportMealsTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _day(l.shoppingImportFrom, _from, from: true),
          const SizedBox(height: 12),
          _day(l.shoppingImportTo, _to, from: false),
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              _said ?? '',
              key: const ValueKey('meal import preview'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const ValueKey('meal import apply'),
          // Always to be pressed, as in the web app: with nothing in those
          // days it says so in the line above.
          onPressed: _busy ? null : _apply,
          child: Text(l.shoppingImportMealsAction),
        ),
      ],
    );
  }
}
