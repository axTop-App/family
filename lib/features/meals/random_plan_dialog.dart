import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/meals/meal_writer.dart';
import '../../core/meals/meals.dart';
import '../../core/meals/meals_held.dart';
import '../../core/meals/random_plan.dart';
import '../../core/recipes/recipes.dart';
import '../../core/recipes/recipes_held.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'meals_providers.dart';

/// "Plan zufällig füllen": fills the week the meal plan shows with
/// recipes, after a dialog that says how many meals it fills and, where
/// those planned are replaced, how many go.
Future<void> randomizeMealPlan(BuildContext context, WidgetRef ref) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  void say(String text) => messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
  final day = ref.read(mealsShownDayProvider);
  final held = day == null
      ? ref.read(mealsHeldProvider)?.week
      : ref.read(mealWeekProvider(day)).value;
  if (held == null) {
    // Another week the server has not given yet.
    say(mealFailureText(l, MealFailure.offline));
    return;
  }
  // A meal whose deletion can still be undone is gone already.
  final week = withoutHidden(held, ref.read(mealsHiddenProvider));
  final shown = ref.read(mealTypesShownProvider).value ?? mealTypes;
  final recipes = ref.read(recipesHeldProvider)?.all ?? const <Recipe>[];
  RandomPlan planFor(bool replace) => randomMealPlan(
    week: week,
    shown: shown,
    recipes: recipes,
    replace: replace,
  );
  var replace = false;
  var plan = planFor(replace);
  final chosen = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(l.mealsRandomizeTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              key: const ValueKey('meals random replace'),
              contentPadding: EdgeInsets.zero,
              title: Text(l.mealsRandomizeReplace),
              value: replace,
              onChanged: (value) => setState(() {
                replace = value;
                plan = planFor(value);
              }),
            ),
            const SizedBox(height: 8),
            Text(
              _preview(l, plan),
              key: const ValueKey('meals random preview'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const ValueKey('meals random run'),
            onPressed: plan.assignments.isEmpty
                ? null
                : () => Navigator.pop(context, true),
            child: Text(l.mealsRandomize),
          ),
        ],
      ),
    ),
  );
  if (chosen != true) return;
  final writer = container.read(mealWriterProvider);
  if (writer == null) {
    say(mealFailureText(l, MealFailure.offline));
    return;
  }
  final result = await writer.applyPlan(plan.assignments, replace: replace);
  // A week turned to shows what was planned as well.
  container.invalidate(mealWeekProvider);
  say(
    result.failure == null
        ? l.mealsRandomizeDone(result.planned)
        : mealFailureText(l, result.failure!),
  );
}

String _preview(AppLocalizations l, RandomPlan plan) {
  final fill = plan.assignments.length;
  if (fill == 0) {
    return plan.reason == RandomPlanReason.weekFull
        ? l.mealsRandomizeWeekFull
        : l.mealsRandomizeNoRecipes;
  }
  final replaced = plan.replaced.length;
  return replaced == 0
      ? l.mealsRandomizePreview(fill)
      : '${l.mealsRandomizePreview(fill)} '
            '${l.mealsRandomizePreviewReplace(replaced)}';
}
