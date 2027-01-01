import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/db/database.dart';
import '../../core/look/clock.dart';
import '../../core/api/api_exception.dart';
import '../../core/meals/meal_reminder.dart';
import '../../core/meals/meal_time.dart';
import '../../core/meals/meal_writer.dart';
import '../../core/meals/meals.dart';
import '../../core/providers.dart';
import '../../core/recipes/recipes.dart';
import '../../core/recipes/recipes_held.dart';
import '../../core/reminders/reminders_controller.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../recipes/ingredient_lines.dart';
import '../recipes/recipes_providers.dart';
import '../tasks/tasks_screen.dart' show membersProvider;
import 'meals_providers.dart';

/// Opens the form: to plan a meal on [date] (`YYYY-MM-DD`) at [type], or
/// to change [meal]. Meals of other weeks are not kept on the device, so
/// the meal comes along rather than by its id.
Future<void> openMealForm(
  BuildContext context, {
  Meal? meal,
  required String date,
  required String type,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) => MealFormScreen(meal: meal, date: date, type: type),
  ),
);

DateTime _dayOf(String day) => DateTime.utc(
  int.parse(day.substring(0, 4)),
  int.parse(day.substring(5, 7)),
  int.parse(day.substring(8, 10)),
);

/// A title offered while typing: a saved recipe, or a title planned before.
typedef MealSuggestion = ({String title, Recipe? recipe});

/// What the form offers for [query]: saved recipes whose title has it
/// (those that begin with it first), then [earlier] titles; eight at most.
List<MealSuggestion> mealSuggestions(
  String query,
  List<Recipe> recipes,
  List<String> earlier,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  final found = [
    for (final recipe in recipes)
      if (recipe.title.toLowerCase().contains(q)) recipe,
  ];
  found.sort((a, b) {
    final aStarts = a.title.toLowerCase().startsWith(q) ? 0 : 1;
    final bStarts = b.title.toLowerCase().startsWith(q) ? 0 : 1;
    return aStarts.compareTo(bStarts);
  });
  final titles = {for (final r in found) r.title.toLowerCase()};
  return [
    for (final recipe in found) (title: recipe.title, recipe: recipe),
    for (final title in earlier)
      if (!titles.contains(title.toLowerCase())) (title: title, recipe: null),
  ].take(8).toList();
}

class MealFormScreen extends ConsumerStatefulWidget {
  const MealFormScreen({
    super.key,
    this.meal,
    required this.date,
    required this.type,
  });

  final Meal? meal;
  final String date;
  final String type;

  @override
  ConsumerState<MealFormScreen> createState() => _MealFormScreenState();
}

class _MealFormScreenState extends ConsumerState<MealFormScreen> {
  final _title = TextEditingController();
  final _titleFocus = FocusNode();
  final _notes = TextEditingController();
  final _url = TextEditingController();
  final _ingredients = <IngredientEntry>[];
  late String _date;
  late String _type;
  int? _cookId;
  int? _recipeId;
  bool _repeatWeekly = false;
  String? _repeatUntil;
  MealScope _scope = MealScope.single;

  /// A time of the meal's own; `null` for the usual one of its kind.
  String? _startTime;
  final _minutes = TextEditingController();
  String? _minutesError;

  /// The reminder the server keeps; until it is [_reminderKnown] nobody can
  /// change it, and saving leaves it alone.
  MealReminder? _storedReminder;
  bool _reminderKnown = true;
  bool _reminderFailed = false;
  bool _remind = false;

  /// The day and time chosen or stored, on the household's clock; `null`
  /// while the usual one stands, which follows the meal.
  DateTime? _remindClock;
  final _remindNote = TextEditingController();

  bool _saving = false;

  /// A recipe is being made of the meal.
  bool _makingRecipe = false;
  bool _closing = false;
  String? _titleError;
  String? _untilError;
  MealFailure? _failure;
  late final String _start;
  late final String _startIngredients;

  List<Recipe> get _recipes => ref.read(recipesHeldProvider)?.all ?? const [];

  @override
  void initState() {
    super.initState();
    final meal = widget.meal;
    _date = meal?.date ?? widget.date;
    _type = meal?.type ?? widget.type;
    if (meal != null) {
      _title.text = meal.title;
      _notes.text = meal.notes ?? '';
      _url.text = meal.url ?? '';
      _cookId = meal.cookId;
      _recipeId = meal.recipeId;
      _repeatUntil = meal.repeatUntil;
      _startTime = meal.startTime;
      _minutes.text = '${meal.durationMinutes ?? ''}';
      if (meal.hasReminder) {
        _reminderKnown = false;
        _remind = true;
        unawaited(_loadReminder(meal.id));
      }
      if (meal.ingredients.isNotEmpty) {
        _ingredients.addAll([
          for (final i in meal.ingredients)
            IngredientEntry(
              id: i.id,
              name: i.name,
              quantity: i.quantity,
              category: i.category,
            ),
        ]);
      } else if (meal.recipeId case final id?) {
        // Planned from a recipe: the recipe's ingredients until the meal
        // gets its own.
        final recipe = _recipes.where((r) => r.id == id).firstOrNull;
        _ingredients.addAll([
          for (final i in recipe?.ingredients ?? const <RecipeIngredient>[])
            IngredientEntry(
              name: i.name,
              quantity: i.quantity,
              category: i.category,
            ),
        ]);
      }
    }
    if (_ingredients.isEmpty) _ingredients.add(IngredientEntry());
    _start = _state();
    _startIngredients = _ingredientState();
  }

  @override
  void dispose() {
    for (final controller in [_title, _notes, _url, _minutes, _remindNote]) {
      controller.dispose();
    }
    _titleFocus.dispose();
    for (final ingredient in _ingredients) {
      ingredient.dispose();
    }
    super.dispose();
  }

  String _ingredientState() => jsonEncode([
    for (final i in _ingredients)
      if (filledText(i.name) != null || filledText(i.quantity) != null)
        [i.id, i.name.text.trim(), i.quantity.text.trim(), i.category],
  ]);

  /// What the form holds, to tell whether something was entered.
  String _state() => jsonEncode([
    _title.text.trim(),
    _type,
    _date,
    _cookId,
    _recipeId,
    _notes.text.trim(),
    _url.text.trim(),
    _repeatWeekly,
    _repeatUntil,
    _scope.name,
    _startTime,
    _minutes.text.trim(),
    _ingredientState(),
  ]);

  bool get _dirty => _state() != _start || _reminderTouched;

  String? get _zone => ref.read(householdZoneProvider).value;

  /// The day the meal has once this is saved: a series leaves it.
  String get _savedDate =>
      _scope == MealScope.series ? widget.meal?.date ?? _date : _date;

  Future<void> _loadReminder(int meal) async {
    MealReminder? found;
    var failed = false;
    try {
      // The session and the zone may still be on their way from the store.
      await ref.read(authProvider.future);
      await ref.read(householdZoneProvider.future);
      if (!mounted) return;
      final writer = ref.read(mealWriterProvider);
      failed = writer == null;
      found = await writer?.readReminder(meal);
    } on ApiException {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _reminderFailed = failed;
      if (failed) return;
      _reminderKnown = true;
      _storedReminder = found;
      _remind = found != null;
      _remindNote.text = found?.note ?? '';
      _remindClock = found == null
          ? null
          : wallClockAt(
              found.at,
              zone: _zone,
            ).add(Duration(days: mealDaysMoved(widget.meal!.date, _savedDate)));
    });
  }

  /// The day and time the reminder has now, on the household's clock.
  DateTime _reminderClock() =>
      _remindClock ??
      usualMealReminder(
        _savedDate,
        _startTime,
        now: DateTime.now(),
        zone: _zone,
      );

  /// What the form says about the reminder; `null` for none.
  MealReminder? _wantedReminder() => _remind
      ? MealReminder(
          momentOfClock(_reminderClock(), _zone),
          note: _remindNote.text,
        )
      : null;

  int get _movedDays => switch (widget.meal) {
    final meal? => mealDaysMoved(meal.date, _savedDate),
    null => 0,
  };

  bool get _reminderTouched {
    if (!_reminderKnown) return false;
    final wanted = _wantedReminder();
    final stored = _storedReminder;
    if (wanted == null || stored == null) return wanted != stored;
    return !stored.movedBy(_movedDays, _zone).sameAs(wanted);
  }

  /// Changes the day of the meal or what a change is for; a reminder stored
  /// or chosen moves along by as many days, as the server moves it.
  void _moveMeal(VoidCallback change) {
    final before = _savedDate;
    change();
    _remindClock = _remindClock?.add(
      Duration(days: mealDaysMoved(before, _savedDate)),
    );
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

  void _close() {
    setState(() => _closing = true);
    Navigator.of(context).pop();
  }

  /// Takes over what [recipe] says, as the web app does when one is chosen.
  void _fillFrom(Recipe recipe) {
    setState(() {
      _recipeId = recipe.id;
      _title.text = recipe.title;
      _notes.text = recipe.notes ?? '';
      _url.text = recipe.url ?? '';
      for (final ingredient in _ingredients) {
        ingredient.dispose();
      }
      _ingredients
        ..clear()
        ..addAll([
          for (final i in recipe.ingredients)
            IngredientEntry(
              name: i.name,
              quantity: i.quantity,
              category: i.category,
            ),
        ]);
      if (_ingredients.isEmpty) _ingredients.add(IngredientEntry());
    });
  }

  Future<Iterable<MealSuggestion>> _suggest(TextEditingValue value) async {
    final query = value.text.trim();
    if (query.isEmpty) return const [];
    final recipes = _recipes;
    // Earlier titles from the server, once typing pauses.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (!mounted || _title.text.trim() != query) {
      return mealSuggestions(query, recipes, const []);
    }
    final earlier =
        await ref.read(mealWriterProvider)?.suggestions(query) ?? const [];
    return mealSuggestions(query, recipes, earlier);
  }

  Future<void> _pickDate({required bool until}) async {
    final current = until ? (_repeatUntil ?? _date) : _date;
    final picked = await showDatePicker(
      context: context,
      initialDate: _dayOf(current),
      firstDate: DateTime.utc(2000),
      lastDate: DateTime.utc(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (until) {
        _repeatUntil = dayKey(picked);
        _untilError = null;
      } else {
        _moveMeal(() => _date = dayKey(picked));
      }
    });
  }

  Future<void> _save() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final meal = widget.meal;
    final title = _title.text.trim();
    final repeats = meal == null ? _repeatWeekly : _scope == MealScope.series;
    final until = repeats ? _repeatUntil : null;
    setState(() {
      _titleError = title.isEmpty ? l.recipeNameRequired : null;
      _untilError = until != null && until.compareTo(_date) < 0
          ? l.mealsRepeatEndBeforeDate
          : null;
      final minutes = _minutes.text.trim();
      final number = int.tryParse(minutes);
      _minutesError =
          minutes.isNotEmpty &&
              (number == null || number < 1 || number > longestMealMinutes)
          ? l.mealsDurationInvalid
          : null;
    });
    if (_titleError != null || _untilError != null || _minutesError != null) {
      return;
    }
    // The rights and the server decide whether it was on the page at all.
    final withReminder = _reminderKnown && _reminderTouched;
    final wanted = _wantedReminder();
    if (withReminder && wanted != null && !wanted.at.isAfter(DateTime.now())) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(l.taskReminderPast)));
      return;
    }
    final movedDays = _movedDays;
    final stored = _storedReminder;
    final zone = _zone;
    final writer = ref.read(mealWriterProvider);
    if (writer == null) {
      setState(() => _failure = MealFailure.offline);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _saving = true;
      _failure = null;
    });
    final container = ProviderScope.containerOf(context, listen: false);
    await ref.read(authProvider.future);
    final result = await writer.save(
      (
        date: _date,
        type: _type,
        title: title,
        notes: filledText(_notes),
        url: filledText(_url),
        recipeId: _recipeId,
        cookId: _cookId,
        ingredients: [
          for (final i in _ingredients)
            if (filledText(i.name) case final name?)
              (
                id: i.id,
                name: name,
                quantity: filledText(i.quantity),
                category: i.category,
              ),
        ],
        repeatWeekly: meal == null && _repeatWeekly,
        repeatUntil: until,
      ),
      meal: meal,
      scope: _scope,
      cookChanged: _cookId != meal?.cookId,
      ingredientsChanged: _ingredientState() != _startIngredients,
      times: (ref.read(mealTimesProvider).value ?? false)
          ? (start: _startTime, minutes: int.tryParse(_minutes.text.trim()))
          : null,
    );
    MealFailure? reminderFailure;
    if (result.id case final id? when withReminder) {
      // The meal is saved by now: a reminder that fails only says so, for a
      // form left open would plan a new meal a second time.
      reminderFailure = await writer.saveReminder(
        id,
        stored: stored,
        wanted: wanted,
        movedDays: movedDays,
        zone: zone,
      );
      container.invalidate(mealReminderProvider);
    }
    if (result.failure == null && (withReminder || stored != null)) {
      // Due to be planned on this device now, not at the next sync.
      unawaited(container.read(remindersControllerProvider).refreshNow());
    }
    // A week turned to shows what changed as well.
    container.invalidate(mealWeekProvider);
    if (!mounted) return;
    if (result.failure case final failure?) {
      setState(() {
        _saving = false;
        _failure = failure;
      });
      return;
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            reminderFailure != null
                ? l.mealsReminderFailed
                : meal == null
                ? l.mealsSaved
                : l.mealsUpdated,
          ),
        ),
      );
    setState(() => _saving = false);
    _close();
  }

  /// Makes a recipe of what the form holds and chooses it for the meal,
  /// as the web app's "Als Rezept speichern"; the meal points to it once
  /// it is saved.
  Future<void> _saveAsRecipe() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final title = _title.text.trim();
    setState(() => _titleError = title.isEmpty ? l.recipeNameRequired : null);
    if (title.isEmpty) return;
    void say(String text) => messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
    final writer = ref.read(recipeWriterProvider);
    if (writer == null) {
      say(recipeFailureText(l, RecipeFailure.offline));
      return;
    }
    setState(() => _makingRecipe = true);
    final result = await writer.save((
      title: title,
      notes: filledText(_notes),
      preparation: null,
      preparationChanged: false,
      url: filledText(_url),
      servings: null,
      // The server's own choice where none is sent; the writer always
      // sends the list, and an empty one would empty it.
      mealTypes: mealTypes,
      ingredients: [
        for (final i in _ingredients)
          if (filledText(i.name) case final name?)
            (
              name: name,
              quantity: filledText(i.quantity),
              category: i.category,
            ),
      ],
      image: null,
      imageChanged: false,
      nutrition: const {},
    ));
    if (!mounted) return;
    setState(() {
      _makingRecipe = false;
      if (result.id case final id?) _recipeId = id;
    });
    say(
      result.failure == null
          ? l.recipeCreated
          : recipeFailureText(l, result.failure!),
    );
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final meal = widget.meal!;
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final scope = meal.recurring
        ? await showDialog<MealScope>(
            context: context,
            builder: (context) => SimpleDialog(
              title: Text(l.mealsDeleteSeriesTitle),
              children: [
                for (final (scope, label) in [
                  (MealScope.single, l.mealsOnlyThisDate),
                  (MealScope.future, l.mealsDeleteThisAndFollowing),
                  (MealScope.series, l.mealsDeleteWholeSeries),
                ])
                  SimpleDialogOption(
                    key: ValueKey('meal delete ${scope.name}'),
                    onPressed: () => Navigator.pop(context, scope),
                    child: Text(label),
                  ),
              ],
            ),
          )
        : MealScope.single;
    if (scope == null || !mounted) return;
    // As in the web app: only one date comes back with "Undo".
    if (scope == MealScope.single) {
      deleteMealLater(container, messenger, l, meal);
      _close();
      return;
    }
    final writer = ref.read(mealWriterProvider);
    if (writer == null) {
      setState(() => _failure = MealFailure.offline);
      return;
    }
    setState(() {
      _saving = true;
      _failure = null;
    });
    await ref.read(authProvider.future);
    final failure = await writer.delete(meal, scope);
    container.invalidate(mealWeekProvider);
    if (!mounted) return;
    if (failure != null && failure != MealFailure.gone) {
      setState(() {
        _saving = false;
        _failure = failure;
      });
      return;
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            scope == MealScope.future
                ? l.mealsSeriesEnded
                : l.mealsSeriesDeleted,
          ),
        ),
      );
    setState(() => _saving = false);
    _close();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final meal = widget.meal;
    final formats = ref.watch(householdFormatsProvider).value;
    final names = ref.watch(mealTypeNamesProvider).value ?? const {};
    final shown = ref.watch(mealTypesShownProvider).value ?? mealTypes;
    final members = ref.watch(membersProvider).value ?? const [];
    final recipes = ref.watch(recipesHeldProvider)?.all ?? const <Recipe>[];
    final categories = ref.watch(recipeCategoriesProvider);
    final session = ref.watch(authProvider).value;
    // Recipes belong to the meal plan's rights; the household may have
    // switched them off on their own.
    final canMakeRecipe =
        (session?.canWrite(recipesModule) ?? false) &&
        !(session?.switchedOff('recipes') ?? false);
    final failure = _failure;
    final series = _scope == MealScope.series;
    final types = [
      for (final type in mealTypes)
        if (shown.contains(type) || type == _type) type,
    ];
    final cookGone =
        _cookId != null && !members.any((member) => member.id == _cookId);
    // In a household of one, nobody else cooks: the web app leaves it out.
    final showCook = members.length > 1 || cookGone;

    return FormGuard(
      // While saving the form stays: what the server answers belongs to it.
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(meal == null ? l.mealsAdd : l.mealsEditTitle),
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
              if (meal != null)
                IconButton(
                  key: const ValueKey('meal delete'),
                  tooltip: l.delete,
                  onPressed: _delete,
                  icon: const Icon(Icons.delete_outline),
                ),
              TextButton(
                key: const ValueKey('meal save'),
                onPressed: _save,
                child: Text(l.save),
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
                  mealFailureText(l, failure),
                  key: const ValueKey('meal failure'),
                  style: TextStyle(color: scheme.error),
                ),
              ),
            ..._scopeFields(meal: meal, series: series),
            ..._titleField(),
            ..._typeDayCook(
              types: types,
              names: names,
              series: series,
              formats: formats,
              showCook: showCook,
              members: members,
              cookGone: cookGone,
              meal: meal,
            ),
            if (ref.watch(mealTimesProvider).value ?? false) ...[
              ..._timeFields(),
              ..._reminderFields(meal: meal, formats: formats),
            ],
            ..._ingredientFields(categories: categories),
            ..._moreFields(
              recipes: recipes,
              meal: meal,
              canMakeRecipe: canMakeRecipe,
            ),
          ],
        ),
      ),
    );
  }

  /// Whether a change holds for this meal or for its series.
  List<Widget> _scopeFields({required Meal? meal, required bool series}) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;
    return [
      if (meal != null && meal.recurring) ...[
        Text(
          l.mealsSeriesHint,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        _label(l.mealsApplyTo),
        SegmentedButton<MealScope>(
          segments: [
            ButtonSegment(
              value: MealScope.single,
              label: Text(
                l.mealsOnlyThisDate,
                key: const ValueKey('meal scope single'),
              ),
            ),
            ButtonSegment(
              value: MealScope.series,
              label: Text(
                l.mealsWholeSeries,
                key: const ValueKey('meal scope series'),
              ),
            ),
          ],
          selected: {_scope},
          onSelectionChanged: (chosen) => setState(() {
            _chooseScope(chosen.single);
            _untilError = null;
          }),
        ),
        if (series) _untilField(),
        const SizedBox(height: 8),
      ],
    ];
  }

  /// The title, with what the household cooked before on offer.
  List<Widget> _titleField() {
    final l = context.l10n;
    final theme = Theme.of(context);
    return [
      RawAutocomplete<MealSuggestion>(
        textEditingController: _title,
        focusNode: _titleFocus,
        displayStringForOption: (option) => option.title,
        optionsBuilder: _suggest,
        onSelected: (option) {
          if (option.recipe case final recipe?) {
            _fillFrom(recipe);
          } else {
            setState(() {});
          }
        },
        fieldViewBuilder: (context, controller, focusNode, submit) => TextField(
          key: const ValueKey('meal title'),
          controller: controller,
          focusNode: focusNode,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 200,
          decoration: InputDecoration(
            labelText: '${l.mealsName} *',
            hintText: l.mealsNamePlaceholder,
            errorText: _titleError,
            counterText: '',
          ),
          onChanged: (_) => setState(() => _titleError = null),
        ),
        optionsViewBuilder: (context, select, options) => Align(
          alignment: Alignment.topLeft,
          child: Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320, maxWidth: 480),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  for (final (index, option) in options.indexed)
                    ListTile(
                      key: ValueKey('meal suggestion $index'),
                      dense: true,
                      title: Text(option.title),
                      trailing: option.recipe == null
                          ? null
                          : Text(
                              l.mealsSuggestionRecipe,
                              style: theme.textTheme.labelSmall,
                            ),
                      onTap: () => select(option),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }

  /// Which meal of which day it is, and who cooks.
  List<Widget> _typeDayCook({
    required List<String> types,
    required Map<String, String> names,
    required bool series,
    required HouseholdFormats? formats,
    required bool showCook,
    required List<MemberRow> members,
    required bool cookGone,
    required Meal? meal,
  }) {
    final l = context.l10n;
    return [
      _label(l.recipeMealType),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final type in types)
            ChoiceChip(
              key: ValueKey('meal type $type'),
              label: Text(mealTypeLabel(l, names, type)),
              selected: _type == type,
              onSelected: (_) => setState(() => _type = type),
            ),
        ],
      ),
      ListTile(
        key: const ValueKey('meal date'),
        contentPadding: EdgeInsets.zero,
        enabled: !series,
        title: Text(l.mealsDate),
        subtitle: Text(numericDate(_dayOf(_date), formats)),
        trailing: const Icon(Icons.event_outlined),
        onTap: () => _pickDate(until: false),
      ),
      if (showCook)
        DropdownButtonFormField<int?>(
          key: const ValueKey('meal cook'),
          initialValue: _cookId,
          isExpanded: true,
          decoration: InputDecoration(labelText: l.mealsCook),
          items: [
            DropdownMenuItem(value: null, child: Text(l.mealsNobody)),
            for (final member in members)
              DropdownMenuItem(
                value: member.id,
                child: Text(member.displayName),
              ),
            if (cookGone)
              DropdownMenuItem(
                value: _cookId,
                child: Text(meal?.cookName ?? '?'),
              ),
          ],
          onChanged: (id) => setState(() => _cookId = id),
        ),
    ];
  }

  /// Chooses what a change is for. A time nobody touched shows what is
  /// stored there: the meal's own, or the series'.
  void _chooseScope(MealScope scope) {
    MealTimes storedAt(MealScope scope) => scope == MealScope.series
        ? widget.meal!.seriesTimes
        : (
            start: widget.meal!.startTime,
            minutes: widget.meal!.durationMinutes,
          );
    final before = storedAt(_scope);
    final now = storedAt(scope);
    if (_startTime == before.start) _startTime = now.start;
    if (_minutes.text.trim() == '${before.minutes ?? ''}') {
      _minutes.text = '${now.minutes ?? ''}';
    }
    _moveMeal(() => _scope = scope);
  }

  Future<void> _pickStart() async {
    final current = _startTime ?? usualMealStart(_type);
    final picked = await _pickClock(DateTime.parse('2000-01-01T$current:00Z'));
    if (picked == null) return;
    setState(() => _startTime = _clockOf(picked));
  }

  String _clockOf(TimeOfDay time) =>
      '${'${time.hour}'.padLeft(2, '0')}:${'${time.minute}'.padLeft(2, '0')}';

  Future<TimeOfDay?> _pickClock(DateTime current) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
    );
    return mounted ? picked : null;
  }

  /// When the meal is and how long it takes.
  List<Widget> _timeFields() {
    final l = context.l10n;
    final start = _startTime;
    return [
      ListTile(
        key: const ValueKey('meal start'),
        contentPadding: EdgeInsets.zero,
        title: Text(l.mealsStart),
        subtitle: Text(
          start == null
              ? l.mealsUsualTime(
                  clockOfText(usualMealStart(_type), l.localeName),
                )
              : clockOfText(start, l.localeName),
        ),
        trailing: start == null
            ? const Icon(Icons.schedule_outlined)
            : IconButton(
                key: const ValueKey('meal start clear'),
                tooltip: l.mealsUsualTimeSet,
                onPressed: () => setState(() => _startTime = null),
                icon: const Icon(Icons.close),
              ),
        onTap: _pickStart,
      ),
      TextField(
        key: const ValueKey('meal minutes'),
        controller: _minutes,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: l.mealsDuration,
          hintText: '$usualMealMinutes',
          floatingLabelBehavior: FloatingLabelBehavior.always,
          errorText: _minutesError,
        ),
        onChanged: (_) => setState(() => _minutesError = null),
      ),
    ];
  }

  /// The signed-in person's reminder of this meal. The server files it
  /// under the calendar: without that right there is none, with reading
  /// only it shows and stays.
  List<Widget> _reminderFields({
    required Meal? meal,
    required HouseholdFormats? formats,
  }) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    ref.watch(householdZoneProvider);
    final writable = session?.canWrite('calendar') ?? false;
    // The server names no reminder to an account without the calendar.
    if (!writable && !_remind) return const [];
    final muted = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final changeable = writable && _reminderKnown;
    final clock = _reminderClock();
    Widget hint(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(text, style: muted),
    );
    return [
      SwitchListTile(
        key: const ValueKey('meal remind'),
        contentPadding: EdgeInsets.zero,
        title: Text(l.mealsReminderSet),
        value: _remind,
        onChanged: changeable ? (on) => setState(() => _remind = on) : null,
      ),
      if (!writable) hint(l.mealsReminderReadOnly),
      if (_reminderFailed) hint(l.mealsReminderUnknown),
      if (_remind && _reminderKnown) ...[
        if (meal?.recurring ?? _repeatWeekly) hint(l.mealsReminderSingle),
        ListTile(
          key: const ValueKey('meal remind day'),
          contentPadding: EdgeInsets.zero,
          enabled: changeable,
          title: Text(l.mealsReminderDate),
          subtitle: Text(numericDate(clock, formats)),
          trailing: const Icon(Icons.event_outlined),
          onTap: _pickReminderDay,
        ),
        ListTile(
          key: const ValueKey('meal remind time'),
          contentPadding: EdgeInsets.zero,
          enabled: changeable,
          title: Text(l.mealsReminderTime),
          subtitle: Text(clockText(clock, l.localeName)),
          trailing: const Icon(Icons.schedule_outlined),
          onTap: _pickReminderTime,
        ),
        TextField(
          key: const ValueKey('meal remind note'),
          controller: _remindNote,
          enabled: changeable,
          maxLength: mealReminderNoteLimit,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: l.mealsReminderNote,
            hintText: l.mealsReminderNoteHint,
            counterText: '',
          ),
          onChanged: (_) => setState(() {}),
        ),
      ],
    ];
  }

  Future<void> _pickReminderDay() async {
    final current = _reminderClock();
    final today = householdToday(_zone);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: current.isBefore(today) ? current : today,
      lastDate: DateTime.utc(2100),
    );
    if (picked == null || !mounted) return;
    setState(
      () => _remindClock = DateTime.utc(
        picked.year,
        picked.month,
        picked.day,
        current.hour,
        current.minute,
      ),
    );
  }

  Future<void> _pickReminderTime() async {
    final current = _reminderClock();
    final picked = await _pickClock(current);
    if (picked == null) return;
    setState(
      () => _remindClock = DateTime.utc(
        current.year,
        current.month,
        current.day,
        picked.hour,
        picked.minute,
      ),
    );
  }

  /// The ingredients of the meal.
  List<Widget> _ingredientFields({required List<String> categories}) {
    final l = context.l10n;
    return [
      _label(l.recipeIngredients),
      for (final (index, ingredient) in _ingredients.indexed)
        IngredientLine(
          prefix: 'meal',
          key: ingredient.key,
          index: index,
          ingredient: ingredient,
          categories: categories,
          onChanged: () => setState(() {}),
          onRemove: () => setState(() {
            _ingredients.removeAt(index).dispose();
          }),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: const ValueKey('meal add ingredient'),
          onPressed: () => setState(() => _ingredients.add(IngredientEntry())),
          icon: const Icon(Icons.add),
          label: Text(l.recipeAddIngredient),
        ),
      ),
    ];
  }

  /// What a meal may carry besides: recipe, link, notes and its repetition.
  List<Widget> _moreFields({
    required List<Recipe> recipes,
    required Meal? meal,
    required bool canMakeRecipe,
  }) {
    final l = context.l10n;
    return [
      ExpansionTile(
        key: const ValueKey('meal more'),
        tilePadding: EdgeInsets.zero,
        childrenPadding: EdgeInsets.zero,
        initiallyExpanded:
            _recipeId != null || _notes.text.isNotEmpty || _url.text.isNotEmpty,
        title: Text(l.mealsMoreDetails),
        subtitle: Text(l.mealsMoreDetailsHint),
        children: [
          if (recipes.isNotEmpty || _recipeId != null)
            // Made anew when the recipe changes from elsewhere (a
            // suggestion, a recipe made of the meal): the field keeps
            // its own value otherwise.
            KeyedSubtree(
              key: ValueKey(('meal recipe of', _recipeId)),
              child: DropdownButtonFormField<int?>(
                key: const ValueKey('meal recipe'),
                initialValue: _recipeId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l.mealsSavedRecipe,
                  hintText: l.mealsPickRecipe,
                ),
                items: [
                  DropdownMenuItem(value: null, child: Text(l.mealsNoRecipe)),
                  for (final recipe in recipes)
                    DropdownMenuItem(
                      value: recipe.id,
                      child: Text(recipe.title),
                    ),
                  if (_recipeId case final id?
                      when !recipes.any((r) => r.id == id))
                    DropdownMenuItem(
                      value: id,
                      child: Text(meal?.title ?? '?'),
                    ),
                ],
                onChanged: (id) {
                  final recipe = recipes.where((r) => r.id == id).firstOrNull;
                  if (recipe != null) {
                    _fillFrom(recipe);
                  } else {
                    setState(() => _recipeId = id);
                  }
                },
              ),
            ),
          if (canMakeRecipe)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: OutlinedButton.icon(
                  key: const ValueKey('meal save as recipe'),
                  onPressed: _makingRecipe || _saving ? null : _saveAsRecipe,
                  icon: _makingRecipe
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bookmark_add_outlined),
                  label: Text(l.mealsSaveAsRecipe),
                ),
              ),
            ),
          TextField(
            key: const ValueKey('meal notes'),
            controller: _notes,
            minLines: 2,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: l.recipeNotes,
              hintText: l.mealsNotesPlaceholder,
            ),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            key: const ValueKey('meal url'),
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: l.recipeUrl,
              hintText: l.mealsUrlPlaceholder,
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (meal == null) ...[
            SwitchListTile(
              key: const ValueKey('meal repeat'),
              contentPadding: EdgeInsets.zero,
              title: Text(l.mealsRepeatWeekly),
              subtitle: Text(l.mealsRepeatWeeklyHint),
              value: _repeatWeekly,
              onChanged: (on) => setState(() {
                _repeatWeekly = on;
                _untilError = null;
              }),
            ),
            if (_repeatWeekly) _untilField(),
          ],
        ],
      ),
    ];
  }

  Widget _label(String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Text(text, style: theme.textTheme.labelLarge),
    );
  }

  Widget _untilField() {
    final l = context.l10n;
    final formats = ref.watch(householdFormatsProvider).value;
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      key: const ValueKey('meal repeat until'),
      contentPadding: EdgeInsets.zero,
      title: Text(l.mealsRepeatUntil),
      subtitle: Text(
        _untilError ??
            switch (_repeatUntil) {
              final until? => numericDate(_dayOf(until), formats),
              null => l.mealsRepeatUntilHint,
            },
        style: _untilError == null ? null : TextStyle(color: scheme.error),
      ),
      onTap: () => _pickDate(until: true),
      trailing: _repeatUntil == null
          ? const Icon(Icons.event_outlined)
          : IconButton(
              key: const ValueKey('meal repeat until clear'),
              tooltip: l.mealsRepeatUntilHint,
              onPressed: () => setState(() {
                _repeatUntil = null;
                _untilError = null;
              }),
              icon: const Icon(Icons.close),
            ),
    );
  }
}
