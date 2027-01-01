import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/db/database.dart';
import '../../core/health/health.dart' show healthArea;
import '../../core/health/health_failure.dart';
import '../../core/health/health_held.dart';
import '../../core/health/nutrition.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/recipes/plain_number.dart';
import '../../core/recipes/recipes.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../health/health_providers.dart';
import '../health/nutrition_pane.dart' show nutritionClientProvider;
import '../meals/meals_providers.dart';
import '../tasks/tasks_screen.dart' show membersProvider;
import 'recipes_providers.dart';

/// "Als gegessen erfassen": asks for the portions, the day and the meal,
/// and for whom where the account cares for somebody. The server reckons
/// the values and copies them into the nutrition diary.
Future<void> logEatenRecipe(
  BuildContext context,
  WidgetRef ref,
  Recipe recipe,
) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) => messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
  // Without servings "one portion" says nothing: the household is asked.
  if (recipe.servings == null) {
    say(
      recipe.mirrored
          ? l.recipeAteNeedsServingsSource(recipeSourceLabel(l, recipe.source))
          : l.recipeAteNeedsServings,
    );
    return;
  }
  final done = await showDialog<bool>(
    context: context,
    builder: (_) => _AteRecipeDialog(recipe: recipe),
  );
  if (done == true) say(l.recipeAteDone(recipe.title));
}

class _AteRecipeDialog extends ConsumerStatefulWidget {
  const _AteRecipeDialog({required this.recipe});

  final Recipe recipe;

  @override
  ConsumerState<_AteRecipeDialog> createState() => _AteRecipeDialogState();
}

class _AteRecipeDialogState extends ConsumerState<_AteRecipeDialog> {
  final _portions = TextEditingController(text: '1');
  late String _day = mealsToday(ref);

  /// As when planning: the one meal the recipe is for, else dinner; where
  /// it is for several but not for dinner, the first.
  late String _meal = switch (widget.recipe.mealTypes) {
    final types when types.isEmpty || types.contains('dinner') => 'dinner',
    final types => types.first,
  };

  /// `null` for the account itself.
  int? _person;
  bool _busy = false;
  bool _tried = false;
  HealthFailure? _failure;

  double? get _amount {
    final value = plainNumber(_portions.text, context.l10n.localeName);
    return value != null && value >= 0.01 && value <= 99 ? value : null;
  }

  @override
  void dispose() {
    _portions.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = _amount;
    setState(() => _tried = true);
    if (amount == null || _busy) return;
    final client = ref.read(nutritionClientProvider);
    if (client == null) {
      setState(() => _failure = HealthFailure.offline);
      return;
    }
    // Today at the time it is; another day at noon, as the diary asks for
    // a time and the dialog for a day and a meal.
    final now = householdToday(ref.read(householdZoneProvider).value);
    final day = DateTime.parse(_day);
    final at = dayKey(now) == _day
        ? now
        : DateTime.utc(day.year, day.month, day.day, 12);
    setState(() {
      _busy = true;
      _failure = null;
    });
    await ref.read(authProvider.future);
    try {
      await client.ateRecipe(
        widget.recipe.id,
        portions: amount,
        consumedAt: at,
        mealType: _meal,
        forUser: _person,
      );
      if (mounted) Navigator.pop(context, true);
    } on NutritionException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failure = error.failure;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final formats = ref.watch(householdFormatsProvider).value;
    final names = ref.watch(mealTypeNamesProvider).value ?? const {};
    final me = ref.watch(authProvider).value?.account.user.id;
    final health = ref.watch(healthHeldProvider);
    final loaded = ref.watch(areaLoadedProvider(healthArea)).value;
    final members = ref.watch(membersProvider).value ?? const <MemberRow>[];
    final cared = {
      for (final member in members)
        if (member.id != me && (health?.cared.contains(member.id) ?? false))
          member.id: member.displayName,
    };
    final failure = _failure;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: Text(l.recipeAteTitle(widget.recipe.title)),
        content: AbsorbPointer(
          absorbing: _busy,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (failure != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      failure == HealthFailure.noServings &&
                              widget.recipe.mirrored
                          ? l.recipeAteNeedsServingsSource(
                              recipeSourceLabel(l, widget.recipe.source),
                            )
                          : healthFailureText(l, failure),
                      key: const ValueKey('recipe ate failure'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ),
              TextField(
                key: const ValueKey('recipe ate portions'),
                controller: _portions,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: l.recipeAtePortions,
                  errorText: _tried && _amount == null
                      ? l.recipeAtePortionsInvalid
                      : null,
                  errorMaxLines: 2,
                ),
                onChanged: (_) => setState(() {}),
              ),
              // Whom the account cares for stands in the health area; where
              // the device has not read it, nobody is guessed.
              if (loaded == false)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    l.recipeAtePeopleUnknown,
                    key: const ValueKey('recipe ate people unknown'),
                    style: theme.textTheme.bodySmall,
                  ),
                )
              else if (cared.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: DropdownButtonFormField<int?>(
                    key: const ValueKey('recipe ate person'),
                    initialValue: _person,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l.recipeAtePerson),
                    items: [
                      DropdownMenuItem(child: Text(l.recipeAteMe)),
                      for (final MapEntry(:key, :value) in cared.entries)
                        DropdownMenuItem(
                          value: key,
                          child: Text(value, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (person) => setState(() => _person = person),
                  ),
                ),
              ListTile(
                key: const ValueKey('recipe ate date'),
                contentPadding: EdgeInsets.zero,
                title: Text(l.mealsDate),
                subtitle: Text(numericDate(DateTime.parse(_day), formats)),
                trailing: const Icon(Icons.event_outlined),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: DateTime.parse(_day),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null && mounted) {
                    setState(() => _day = dayKey(picked));
                  }
                },
              ),
              const SizedBox(height: 8),
              Text(l.recipeMealType),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final meal in recipeMealTypes)
                    ChoiceChip(
                      key: ValueKey('recipe ate meal $meal'),
                      label: Text(mealTypeLabel(l, names, meal)),
                      selected: _meal == meal,
                      onSelected: (_) => setState(() => _meal = meal),
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const ValueKey('recipe ate save'),
            onPressed: _busy ? null : _save,
            child: Text(l.save),
          ),
        ],
      ),
    );
  }
}
