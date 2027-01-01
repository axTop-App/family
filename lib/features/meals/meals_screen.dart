import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/meals/meals_held.dart';
import '../../core/recipes/recipes_held.dart';
import '../kitchen/kitchen_parts.dart' show kitchenPartsBar;
import '../../core/auth/auth_controller.dart';
import '../../core/look/clock.dart';
import '../../core/meals/meal_reminder.dart';
import '../../core/meals/meal_time.dart';
import '../../core/meals/meals.dart';
import '../../core/providers.dart';
import '../../core/recipes/recipes.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_circle.dart';
import '../../l10n/app_localizations.dart';
import '../more/more_screen.dart' show recipesInMore;
import '../recipes/recipe_image.dart';
import '../recipes/recipe_screen.dart' show recipeLink;
import '../recipes/recipes_providers.dart' show recipeListsProvider;
import 'meal_form_screen.dart';
import 'meal_types_screen.dart';
import 'meals_providers.dart';
import 'random_plan_dialog.dart';

/// The day of [day] as `YYYY-MM-DD`, moved by [days].
String _shift(String day, int days) => dayKey(
  DateTime.utc(
    int.parse(day.substring(0, 4)),
    int.parse(day.substring(5, 7)),
    int.parse(day.substring(8, 10)),
  ).add(Duration(days: days)),
);

/// The short name of a weekday, as the web app writes it ("Mo").
String _weekday(DateTime day, String locale) =>
    DateFormat.E(locale).format(day).replaceAll('.', '');

/// The meal plan of the household, a week at a time.
class MealsScreen extends ConsumerWidget {
  const MealsScreen({super.key, this.kitchen = false});

  /// Whether the page stands in the kitchen's tab, with its parts to
  /// choose from under the head.
  final bool kitchen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final canWrite = session?.canWrite(mealsModule) ?? false;
    final canShop = canWrite && (session?.canWrite('shopping') ?? false);
    final shown = ref.watch(mealTypesShownProvider).value ?? mealTypes;
    // Read along, so that the lists and the recipes are there when the
    // menu is used.
    ref.watch(recipeListsProvider);
    ref.watch(recipesHeldProvider);
    return AreaScaffold(
      bottom: kitchen ? kitchenPartsBar(ref, 'meals') : null,
      module: mealsModule,
      rows: mealsArea,
      title: l.moduleMeals,
      floatingActionButton: canWrite
          ? FloatingActionButton(
              key: const ValueKey('meals add'),
              tooltip: l.mealsAdd,
              // As in the web app: today, at the first meal shown.
              onPressed: () => openMealForm(
                context,
                date: mealsToday(ref),
                type: shown.isEmpty ? 'lunch' : shown.first,
              ),
              child: const Icon(Icons.add),
            )
          : null,
      menu: [
        if (canWrite)
          (
            label: l.mealsRandomize,
            onTap: () => unawaited(randomizeMealPlan(context, ref)),
          ),
        // Every member sets the meals for the household, as the server
        // and the web app have it.
        if (session != null)
          (
            label: l.mealTypesMenu,
            onTap: () => unawaited(
              Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => const MealTypesScreen(),
                ),
              ),
            ),
          ),
        if (canShop)
          (
            label: l.mealsWeekToShopping,
            onTap: () {
              final day = ref.read(mealsShownDayProvider) ?? mealsToday(ref);
              unawaited(
                mealsToShopping(
                  context,
                  ref,
                  (writer, list) => writer.weekToShoppingList(day, list),
                ),
              );
            },
          ),
      ],
      builder: (context) =>
          MealsWeekView(week: ref.watch(mealsHeldProvider)?.week),
    );
  }
}

/// The week the device holds, or another one the person turned to.
class MealsWeekView extends ConsumerStatefulWidget {
  const MealsWeekView({super.key, required this.week});

  /// The week the device holds; `null` where it holds none.
  final MealWeek? week;

  @override
  ConsumerState<MealsWeekView> createState() => _MealsWeekViewState();
}

class _MealsWeekViewState extends ConsumerState<MealsWeekView> {
  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final hidden = ref.watch(mealsHiddenProvider);
    final shownDay = ref.read(mealsShownDayProvider.notifier);
    final own = widget.week;
    final held = own == null ? null : withoutHidden(own, hidden);
    if (held == null) {
      return ScrollableFill(
        child: EmptyState(
          icon: Icons.restaurant_menu_outlined,
          title: l.mealsEmptyTitle,
        ),
      );
    }
    final day = ref.watch(mealsShownDayProvider);
    final other = day == null ? null : ref.watch(mealWeekProvider(day));
    final week = day == null
        ? held
        : switch (other!.value) {
            final MealWeek week => withoutHidden(week, hidden),
            null => null,
          };
    void turn(int days) {
      final from = week?.start ?? day ?? held.start;
      final next = _shift(from, days);
      shownDay.show(next == held.start ? null : next);
    }

    final header = _WeekHeader(
      // A week turned to starts seven days from another, so its days are
      // known before the server answers.
      days:
          week?.days ??
          [
            for (var i = 0; i < 7; i++)
              DateTime.parse('${_shift(day!, i)}T00:00:00Z'),
          ],
      onPrevious: () => turn(-7),
      onNext: () => turn(7),
      onToday: day == null ? null : () => shownDay.show(null),
    );
    if (week == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          header,
          if (other!.hasError)
            Padding(
              padding: const EdgeInsets.only(top: 48),
              child: Column(
                children: [
                  EmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: l.mealsLoadError,
                    description: l.mealsLoadErrorHint,
                  ),
                  TextButton(
                    key: const ValueKey('meals retry'),
                    onPressed: () => ref.invalidate(mealWeekProvider(day!)),
                    child: Text(l.retry),
                  ),
                ],
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.only(top: 48),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        header,
        if (week.meals.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: EmptyState(
              icon: Icons.restaurant_menu_outlined,
              title: l.mealsEmptyTitle,
            ),
          ),
        for (final date in week.days) _Day(week: week, day: date),
      ],
    );
  }
}

class _WeekHeader extends ConsumerWidget {
  const _WeekHeader({
    required this.days,
    required this.onPrevious,
    required this.onNext,
    this.onToday,
  });

  final List<DateTime> days;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  /// Back to the week the device holds; `null` while it is shown.
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final formats = ref.watch(householdFormatsProvider).value;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('meals previous'),
            tooltip: l.mealsPrevWeek,
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text(
              l.mealsDayRange(
                numericDayMonth(days.first, formats),
                numericDayMonth(days.last, formats),
              ),
              key: const ValueKey('meals range'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          IconButton(
            key: const ValueKey('meals next'),
            tooltip: l.mealsNextWeek,
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right),
          ),
          if (onToday case final today?)
            TextButton(
              key: const ValueKey('meals today'),
              onPressed: today,
              child: Text(l.today),
            ),
        ],
      ),
    );
  }
}

/// One day: its name, and the meals the household shows, empty ones too.
class _Day extends ConsumerWidget {
  const _Day({required this.week, required this.day});

  final MealWeek week;
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final formats = ref.watch(householdFormatsProvider).value;
    final shown = ref.watch(mealTypesShownProvider).value ?? mealTypes;
    final names = ref.watch(mealTypeNamesProvider).value ?? const {};
    final key = dayKey(day);
    final isToday =
        key == dayKey(householdToday(ref.watch(householdZoneProvider).value));
    return Padding(
      key: ValueKey('meals day $key'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${_weekday(day, l.localeName)} ${numericDayMonth(day, formats)}',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: isToday ? scheme.primary : null,
                  fontWeight: isToday ? FontWeight.w700 : null,
                ),
              ),
              if (isToday) ...[
                const SizedBox(width: 8),
                Text(
                  l.today,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.primary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          for (final type in shown)
            _Slot(
              day: key,
              type: type,
              label: mealTypeLabel(l, names, type),
              meals: week.at(key, type),
            ),
        ],
      ),
    );
  }
}

/// A meal of a day: its name and what is planned, or "–".
class _Slot extends ConsumerWidget {
  const _Slot({
    required this.day,
    required this.type,
    required this.label,
    required this.meals,
  });

  final String day;
  final String type;
  final String label;
  final List<Meal> meals;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final canWrite =
        ref.watch(authProvider).value?.canWrite(mealsModule) ?? false;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(color: muted),
              ),
            ),
          ),
          Expanded(
            child: meals.isEmpty
                ? InkWell(
                    key: ValueKey('meals slot $day $type'),
                    // An empty meal plans one there, as in the web app.
                    onTap: canWrite
                        ? () => openMealForm(context, date: day, type: type)
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Text('–', style: TextStyle(color: muted)),
                          const Spacer(),
                          if (canWrite)
                            Icon(
                              Icons.add,
                              size: 18,
                              color: muted,
                              semanticLabel: context.l10n.mealsAdd,
                            ),
                        ],
                      ),
                    ),
                  )
                : Column(
                    children: [for (final meal in meals) MealCard(meal: meal)],
                  ),
          ),
        ],
      ),
    );
  }
}

/// The recipe of [meal] as far as an image needs it.
Recipe _imageOf(Meal meal) => Recipe(
  id: meal.recipeId!,
  title: meal.title,
  ownImage: meal.recipeOwnImage,
  serviceImage: meal.recipeServiceImage,
  source: meal.recipeOwnImage ? 'native' : 'service',
  updatedAt: meal.recipeImageVersion,
);

/// A planned meal: image of the recipe, title, series, cook, ingredients.
class MealCard extends ConsumerWidget {
  const MealCard({super.key, required this.meal});

  final Meal meal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final hasImage =
        meal.recipeId != null &&
        (meal.recipeOwnImage || meal.recipeServiceImage);
    final count = meal.ingredientCount;
    final allOnList =
        meal.ingredients.isNotEmpty && meal.ingredients.every((i) => i.onList);
    return Card(
      key: ValueKey('meal ${meal.id}'),
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showMealDetails(context, ref, meal),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              if (hasImage) ...[
                RecipeImage(recipe: _imageOf(meal), size: 44),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            meal.title,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                        if (meal.recurring) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.repeat,
                            size: 16,
                            color: muted,
                            semanticLabel: l.mealsRecurring,
                          ),
                        ],
                      ],
                    ),
                    if (meal.ownTime || meal.hasReminder)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            if (meal.ownTime)
                              Flexible(
                                child: Text(
                                  mealSpan(l, meal),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: muted,
                                  ),
                                ),
                              ),
                            if (meal.ownTime && meal.hasReminder)
                              const SizedBox(width: 6),
                            if (meal.hasReminder)
                              Icon(
                                Icons.notifications_outlined,
                                size: 16,
                                color: muted,
                                semanticLabel: l.mealsReminderBadge,
                              ),
                          ],
                        ),
                      ),
                    if (meal.cookName != null || count > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            if (meal.cookName case final cook?) ...[
                              _Cook(meal: meal, radius: 10),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  cook,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: muted,
                                  ),
                                ),
                              ),
                              if (count > 0) const SizedBox(width: 12),
                            ],
                            if (count > 0)
                              Text(
                                [
                                  l.recipeIngredientCount(count),
                                  if (allOnList) '✓',
                                ].join(' '),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: muted,
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Who cooks, as a circle with picture or first letter.
class _Cook extends StatelessWidget {
  const _Cook({required this.meal, required this.radius});

  final Meal meal;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final name = meal.cookName ?? '';
    return MemberCircle(
      id: meal.cookId,
      radius: radius,
      color: parseHexColor(
        meal.cookColor ?? '',
        fallback: Theme.of(context).colorScheme.primary,
      ),
      foregroundColor: Colors.white,
      child: Text(
        name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: TextStyle(fontSize: radius * 0.9),
      ),
    );
  }
}

/// What the reading view of a meal asks the page to do.
enum MealAction { edit, toShopping }

/// The meal as the web app shows it to read: the rows it has; then what
/// was chosen there.
Future<void> showMealDetails(
  BuildContext context,
  WidgetRef ref,
  Meal meal,
) async {
  final action = await showModalBottomSheet<MealAction>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => MealDetails(meal: meal),
  );
  if (!context.mounted) return;
  switch (action) {
    case MealAction.edit:
      await openMealForm(context, meal: meal, date: meal.date, type: meal.type);
    case MealAction.toShopping:
      await mealsToShopping(
        context,
        ref,
        (writer, list) => writer.toShoppingList(meal.id, list),
      );
    case null:
      break;
  }
}

class MealDetails extends ConsumerWidget {
  const MealDetails({super.key, required this.meal});

  final Meal meal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final formats = ref.watch(householdFormatsProvider).value;
    final names = ref.watch(mealTypeNamesProvider).value ?? const {};
    final session = ref.watch(authProvider).value;
    final canWrite = session?.canWrite(mealsModule) ?? false;
    // As in the web app: with ingredients not on a list yet, and the right
    // to write the shopping list.
    final transferable =
        canWrite &&
        (session?.canWrite('shopping') ?? false) &&
        ref.watch(recipeListsProvider).isNotEmpty &&
        (meal.ingredients.isEmpty
            ? meal.recipeIngredients > 0
            : meal.ingredients.any((i) => !i.onList));
    final reminder = meal.hasReminder && (session?.canRead('calendar') ?? false)
        ? ref.watch(mealReminderProvider(meal.id)).value
        : null;
    final recipes = ref.watch(recipesHeldProvider);
    final recipeId = meal.recipeId;
    final recipe =
        recipeId == null || session == null || !recipesInMore(session)
        ? null
        : recipes?.recipe(recipeId);
    final link = recipeLink(meal.url);
    final day = DateTime.utc(
      int.parse(meal.date.substring(0, 4)),
      int.parse(meal.date.substring(5, 7)),
      int.parse(meal.date.substring(8, 10)),
    );
    // A meal from a recipe has the recipe's ingredients until its own are
    // set down.
    final ingredients = meal.ingredients.isNotEmpty
        ? [
            for (final i in meal.ingredients)
              (name: i.name, quantity: i.quantity),
          ]
        : [
            for (final i in recipe?.ingredients ?? const <RecipeIngredient>[])
              (name: i.name, quantity: i.quantity),
          ];
    Widget row(String label, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(color: muted),
          ),
          const SizedBox(height: 2),
          value,
        ],
      ),
    );
    Text text(String value) => Text(value, style: theme.textTheme.bodyLarge);
    return SafeArea(
      // As wide as the sheet, whatever the meal holds.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(meal.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            row(
              l.mealsDate,
              text(
                '${DateFormat.EEEE(l.localeName).format(day)}, '
                '${numericDate(day, formats)}',
              ),
            ),
            row(l.recipeMealType, text(mealTypeLabel(l, names, meal.type))),
            if (meal.ownTime) ...[
              row(l.mealsStart, text(clockOfText(meal.start, l.localeName))),
              row(
                l.mealsDurationRead,
                text(l.mealsDurationValue(meal.minutes)),
              ),
            ],
            if (meal.cookName case final cook?)
              row(
                l.mealsCook,
                Row(
                  children: [
                    _Cook(meal: meal, radius: 12),
                    const SizedBox(width: 8),
                    text(cook),
                  ],
                ),
              ),
            if (ingredients.isNotEmpty)
              row(
                l.recipeIngredients,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final i in ingredients)
                      text([?i.quantity, i.name].join(' · ')),
                  ],
                ),
              ),
            if (recipe != null)
              row(
                l.mealsSavedRecipe,
                InkWell(
                  key: const ValueKey('meal recipe'),
                  onTap: () {
                    Navigator.of(context).pop();
                    context.push('/more/recipes/${recipe.id}');
                  },
                  child: Text(
                    recipe.title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.primary,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            if (meal.notes case final notes?) row(l.recipeNotes, text(notes)),
            if (reminder != null)
              row(
                l.mealsReminder,
                text(
                  [
                    mealReminderText(
                      reminder,
                      l,
                      formats,
                      ref.watch(householdZoneProvider).value,
                    ),
                    ?reminder.note,
                  ].join(' · '),
                ),
              ),
            if (link != null)
              row(
                l.mealsRecipeUrl,
                InkWell(
                  onTap: () =>
                      launchUrl(link, mode: LaunchMode.externalApplication),
                  child: Text(
                    meal.url!,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.primary,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            if (meal.recurring) row(l.mealsRecurring, text(l.mealsWeekly)),
            if (meal.repeatUntil case final until?)
              row(
                l.mealsRepeatUntil,
                text(
                  numericDate(
                    DateTime.utc(
                      int.parse(until.substring(0, 4)),
                      int.parse(until.substring(5, 7)),
                      int.parse(until.substring(8, 10)),
                    ),
                    formats,
                  ),
                ),
              ),
            if (canWrite)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      key: const ValueKey('meal edit'),
                      onPressed: () =>
                          Navigator.of(context).pop(MealAction.edit),
                      icon: const Icon(Icons.edit_outlined),
                      label: Text(l.recipeEditAction),
                    ),
                    if (transferable)
                      OutlinedButton.icon(
                        key: const ValueKey('meal to shopping'),
                        onPressed: () =>
                            Navigator.of(context).pop(MealAction.toShopping),
                        icon: const Icon(Icons.add_shopping_cart),
                        label: Text(l.recipeToShopping),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// From when to when a meal is, such as `18:30–19:00`.
String mealSpan(AppLocalizations l, Meal meal) =>
    '${clockOfText(meal.start, l.localeName)}–'
    '${clockOfText(meal.end, l.localeName)}';

/// The day and time of a reminder, on the household's clock.
String mealReminderText(
  MealReminder reminder,
  AppLocalizations l,
  HouseholdFormats? formats,
  String? zone,
) {
  final clock = wallClockAt(reminder.at, zone: zone);
  return '${numericDate(clock, formats)}, ${clockText(clock, l.localeName)}';
}

/// The text of a meal for "Today": which meal, when, and who cooks.
String mealTodayDetail(
  AppLocalizations l,
  Map<String, String> names,
  Meal meal,
) => [
  mealTypeLabel(l, names, meal.type),
  if (meal.ownTime) mealSpan(l, meal),
  if (meal.cookName case final cook?) l.mealsCookNamed(cook),
].join(' · ');
