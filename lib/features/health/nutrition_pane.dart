import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/health/health.dart';
import '../../core/health/health_failure.dart';
import '../../core/health/nutrition.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'health_person.dart';

/// Reads and files nutrition; `null` while nobody is signed in.
final nutritionClientProvider = Provider<NutritionClient?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return NutritionClient(
    api: api,
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
  );
});

/// The meals of the web app.
const nutritionMeals = ['breakfast', 'lunch', 'dinner', 'snack'];

String nutritionMealLabel(AppLocalizations l, String meal) => switch (meal) {
  'breakfast' => l.nutritionMealBreakfast,
  'lunch' => l.nutritionMealLunch,
  'dinner' => l.nutritionMealDinner,
  'snack' => l.nutritionMealSnack,
  _ => meal,
};

String nutrientLabel(AppLocalizations l, String key) => switch (key) {
  'energy_kcal' => l.nutritionEnergyKcal,
  'fat_g' => l.nutritionFat,
  'saturated_fat_g' => l.nutritionSaturatedFat,
  'carbs_g' => l.nutritionCarbs,
  'sugar_g' => l.nutritionSugar,
  'protein_g' => l.nutritionProtein,
  'salt_g' => l.nutritionSalt,
  _ => l.nutritionFiber,
};

String nutrientUnit(AppLocalizations l, String key) =>
    key == 'energy_kcal' ? l.nutritionUnitKcal : l.nutritionUnitG;

/// The digits after the point a value takes in the form: energy whole,
/// salt in hundredths, the rest in tenths (the web app's `step`).
int nutrientDigits(String key) => switch (key) {
  'energy_kcal' => 0,
  'salt_g' => 2,
  _ => 1,
};

/// A number with at most one digit after the point, as the web app shows it.
String nutritionNumber(AppLocalizations l, num value) =>
    NumberFormat('#,##0.#', numberLocale(l.localeName)).format(value);

/// How far a sum has come towards its target (`nutrientProgress`): no bar
/// without a target, a target of 0 full once anything is there, and over
/// only past the target.
({bool hasTarget, double ratio, bool over}) nutritionProgress(
  num value,
  num? target,
) {
  if (target == null) return (hasTarget: false, ratio: 0, over: false);
  if (target == 0) {
    return (hasTarget: true, ratio: value > 0 ? 1 : 0, over: value > 0);
  }
  final ratio = value / target;
  return (
    hasTarget: true,
    ratio: ratio.clamp(0, 1).toDouble(),
    over: ratio > 1,
  );
}

/// What the form of an entry gets.
class NutritionFormArgs {
  const NutritionFormArgs({required this.now, this.forUser, this.entry});

  /// What the clock of the household shows; a new entry starts there.
  final DateTime now;

  /// The person a new entry is for, where it is not the account.
  final int? forUser;

  /// The entry to change; `null` for a new one.
  final NutritionEntry? entry;
}

/// What the page of the target gets.
class NutritionTargetArgs {
  const NutritionTargetArgs({this.forUser, this.target});

  final int? forUser;
  final Map<String, num?>? target;
}

enum NutritionOutcome { saved, deleted, gone, targetSaved }

/// The day and time of an entry, without the year in the current one.
String nutritionWhen(AppLocalizations l, DateTime at, DateTime today) {
  final day = at.year == today.year ? numericDayMonth(at) : numericDate(at);
  return '$day · ${clockText(at, l.localeName)}';
}

/// The part "Nährwerte" of the health page: today's sums against the
/// daily target and every entry of a person. Only with a connection.
class NutritionPane extends ConsumerStatefulWidget {
  const NutritionPane({
    super.key,
    required this.userId,
    required this.access,
    required this.now,
    this.cared = const {},
    this.names = const {},
  });

  final int? userId;
  final String access;

  /// What the clock of the household shows.
  final DateTime now;
  final Set<int> cared;
  final Map<int, String> names;

  @override
  ConsumerState<NutritionPane> createState() => _NutritionPaneState();
}

class _NutritionPaneState extends ConsumerState<NutritionPane> {
  List<NutritionEntry>? _entries;
  NutritionSummary? _summary;
  HealthFailure? _failed;
  var _round = 0;

  int? get _person => healthPersonOf(
    ref.read(healthPersonProvider),
    widget.userId,
    widget.names,
  );

  bool get _mayWrite => mayWriteHealthOf(
    _person,
    userId: widget.userId,
    access: widget.access,
    cared: widget.cared,
  );

  /// Whether the person's target is the reader's to see.
  bool get _caring {
    final person = _person;
    return person != null &&
        (person == widget.userId || widget.cared.contains(person));
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final round = ++_round;
    await ref.read(authProvider.future);
    if (!mounted) return;
    final client = ref.read(nutritionClientProvider);
    final person = _person;
    List<NutritionEntry>? entries;
    NutritionSummary? summary;
    HealthFailure? failed;
    if (client == null || person == null) {
      failed = HealthFailure.signedOut;
    } else {
      try {
        // No day: the server's household zone decides what today is, as
        // in the web app.
        entries = await client.entries(person);
        summary = await client.summary(person);
      } on NutritionException catch (e) {
        failed = e.failure;
      }
    }
    if (!mounted || round != _round) return;
    setState(() {
      _entries = entries;
      _summary = summary;
      _failed = failed;
    });
  }

  void _reload() {
    setState(() {
      _entries = null;
      _summary = null;
      _failed = null;
    });
    unawaited(_load());
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _open([NutritionEntry? entry]) async {
    final l = context.l10n;
    final person = _person;
    final result = await context.push<NutritionOutcome>(
      entry == null
          ? '/more/health/nutrition/new'
          : '/more/health/nutrition/edit',
      extra: NutritionFormArgs(
        now: widget.now,
        forUser: person == widget.userId ? null : person,
        entry: entry,
      ),
    );
    if (result == null || !mounted) return;
    _say(switch (result) {
      NutritionOutcome.deleted => l.nutritionDeleted,
      NutritionOutcome.gone => l.nutritionEntryGone,
      _ => l.nutritionSaved,
    });
    _reload();
  }

  Future<void> _openTarget() async {
    final l = context.l10n;
    final person = _person;
    final result = await context.push<NutritionOutcome>(
      '/more/health/nutrition/target',
      extra: NutritionTargetArgs(
        forUser: person == widget.userId ? null : person,
        target: _summary?.target,
      ),
    );
    if (result == null || !mounted) return;
    _say(l.nutritionTargetSaved);
    _reload();
  }

  // The part is one child of a list: without this a screen reader reads
  // every text of it as one node, before its buttons.
  @override
  Widget build(BuildContext context) =>
      Semantics(explicitChildNodes: true, child: _build(context));

  Widget _build(BuildContext context) {
    final l = context.l10n;
    ref.watch(healthPersonProvider);
    final entries = _entries;
    final failed = _failed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HealthPersonPicker(
          userId: widget.userId,
          person: _person,
          names: widget.names,
          mayWrite: _mayWrite,
          onChanged: (chosen) {
            ref.read(healthPersonProvider.notifier).choose(chosen);
            _reload();
          },
        ),
        if (failed != null)
          HealthLoadFailed(
            failure: failed,
            fallback: l.nutritionLoadError,
            onRetry: _reload,
          )
        else if (entries == null)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          ..._content(context, entries),
      ],
    );
  }

  List<Widget> _content(BuildContext context, List<NutritionEntry> entries) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final summary = _summary;
    final target = summary?.target;
    final today = DateTime(widget.now.year, widget.now.month, widget.now.day);
    return [
      if (_mayWrite)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              key: const ValueKey('nutrition add'),
              onPressed: () => _open(),
              icon: const Icon(Icons.add),
              label: Text(l.nutritionAdd),
            ),
          ),
        ),
      // As in the web app with entries or a target; also where the target
      // may be set, so that it can come before the first entry.
      if (summary != null &&
          (entries.isNotEmpty || target != null || _mayWrite)) ...[
        SectionHeader(
          l.nutritionTodayTitle,
          trailing: _mayWrite
              ? TextButton(
                  key: const ValueKey('nutrition target'),
                  onPressed: _openTarget,
                  child: Text(
                    target == null
                        ? l.nutritionTargetSet
                        : l.nutritionTargetEdit,
                  ),
                )
              : null,
        ),
        if (target == null && _caring)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.nutritionTargetNone),
                Text(l.nutritionTargetNoneHint, style: muted),
              ],
            ),
          ),
        for (final key in nutrients)
          _NutrientRow(
            key: ValueKey('nutrition total $key'),
            label: nutrientLabel(l, key),
            unit: nutrientUnit(l, key),
            value: summary.totals[key] ?? 0,
            target: target?[key],
          ),
      ],
      if (entries.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            key: const ValueKey('nutrition empty'),
            children: [
              Icon(
                Icons.restaurant_outlined,
                size: 40,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 8),
              Text(
                l.nutritionEmptyTitle,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                l.nutritionEmptyDesc,
                style: muted,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        )
      else ...[
        SectionHeader(l.nutritionEntriesTitle),
        for (final entry in entries)
          _EntryTile(
            entry: entry,
            today: today,
            onTap: _mayWrite ? () => _open(entry) : null,
          ),
      ],
    ];
  }
}

/// A nutrient of today: its sum, against the target with a bar.
class _NutrientRow extends StatelessWidget {
  const _NutrientRow({
    super.key,
    required this.label,
    required this.unit,
    required this.value,
    this.target,
  });

  final String label;
  final String unit;
  final num value;
  final num? target;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final progress = nutritionProgress(value, target);
    final text = progress.hasTarget
        ? l.nutritionOfTarget(
            nutritionNumber(l, value),
            nutritionNumber(l, target!),
            unit,
          )
        : l.nutritionNoTargetValue(nutritionNumber(l, value), unit);
    final warning = theme.brightness == Brightness.dark
        ? const Color(0xFFF5B14C)
        : const Color(0xFFB45309);
    return Semantics(
      container: true,
      label: '$label: $text',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(label)),
                const SizedBox(width: 8),
                Text(text, style: theme.textTheme.bodyMedium),
              ],
            ),
            if (progress.hasTarget) ...[
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  key: const ValueKey('nutrition bar'),
                  value: progress.ratio,
                  minHeight: 8,
                  color: progress.over ? warning : theme.colorScheme.primary,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, required this.today, this.onTap});

  final NutritionEntry entry;
  final DateTime today;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final details = [
      if (entry.mealType case final String meal) nutritionMealLabel(l, meal),
      for (final key in nutrients)
        if (entry.values[key] case final num value)
          '${nutrientLabel(l, key)} '
              '${l.nutritionNoTargetValue(nutritionNumber(l, value), nutrientUnit(l, key))}',
    ].join(' · ');
    final lines = [
      nutritionWhen(l, entry.consumedAt, today),
      if (details.isNotEmpty) details,
      ?entry.note,
    ];
    return ListTile(
      key: ValueKey('nutrition ${entry.id}'),
      leading: const Icon(Icons.restaurant_outlined),
      title: Text(entry.title),
      subtitle: Text(lines.join('\n')),
      isThreeLine: lines.length > 2,
      trailing: onTap == null ? null : const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
