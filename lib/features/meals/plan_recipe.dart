import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/look/clock.dart';
import '../../core/meals/meals.dart';
import '../../core/recipes/recipe_scaling.dart';
import '../../core/recipes/recipes.dart';
import '../../core/widgets/common.dart';
import 'meals_providers.dart';

/// "In den Essensplan": asks for the day and the meal, then plans [recipe]
/// with its ingredients for the servings chosen ([factor]), as the web app
/// does.
Future<void> planRecipe(
  BuildContext context,
  WidgetRef ref,
  Recipe recipe,
  double factor,
) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final formats = ref.read(householdFormatsProvider).value;
  final names = ref.read(mealTypeNamesProvider).value ?? const {};
  final shown = ref.read(mealTypesShownProvider).value ?? mealTypes;
  var day = mealsToday(ref);
  // The one meal the recipe is for, otherwise dinner.
  var type = recipe.mealTypes.length == 1 ? recipe.mealTypes.single : 'dinner';
  final chosen = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(l.recipePlanTitle(recipe.title)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              key: const ValueKey('recipe plan date'),
              contentPadding: EdgeInsets.zero,
              title: Text(l.mealsDate),
              subtitle: Text(numericDate(DateTime.parse(day), formats)),
              trailing: const Icon(Icons.event_outlined),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: DateTime.parse(day),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (picked != null) setState(() => day = dayKey(picked));
              },
            ),
            const SizedBox(height: 8),
            Text(l.recipeMealType),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final option in mealTypes)
                  if (shown.contains(option) || option == type)
                    ChoiceChip(
                      key: ValueKey('recipe plan type $option'),
                      label: Text(mealTypeLabel(l, names, option)),
                      selected: type == option,
                      onSelected: (_) => setState(() => type = option),
                    ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            key: const ValueKey('recipe plan save'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.add),
          ),
        ],
      ),
    ),
  );
  if (chosen != true) return;
  final writer = container.read(mealWriterProvider);
  void say(String text) => messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
  if (writer == null) {
    say(l.noteFailOffline);
    return;
  }
  await container.read(authProvider.future);
  final result = await writer.save((
    date: day,
    type: type,
    title: recipe.title,
    notes: recipe.notes,
    url: recipe.url,
    recipeId: recipe.id,
    cookId: null,
    ingredients: [
      for (final i in recipe.ingredients)
        (
          id: null,
          name: i.name,
          quantity: factor == 1
              ? i.quantity
              : scaleQuantity(i.quantity, factor, l.localeName),
          category: i.category,
        ),
    ],
    repeatWeekly: false,
    repeatUntil: null,
  ));
  container.invalidate(mealWeekProvider);
  say(
    result.failure == null
        ? l.recipePlanned(
            recipe.title,
            numericDate(DateTime.parse(day), formats),
          )
        : mealFailureText(l, result.failure!),
  );
}
