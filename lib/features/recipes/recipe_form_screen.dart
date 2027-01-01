import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/server_since.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/health/nutrition.dart' show nutrients;
import '../../core/recipes/plain_number.dart';
import '../../core/recipes/recipes.dart';
import '../../core/recipes/recipes_held.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../core/widgets/square_photo_flow.dart';
import '../../l10n/app_localizations.dart';
import '../health/nutrition_pane.dart' show nutrientLabel, nutrientUnit;
import 'ingredient_lines.dart';
import 'recipe_image.dart';
import 'recipes_providers.dart';

/// The most a nutrient may be (`MAX_NUTRIENT` of the server).
const _nutrientMax = 100000;

/// The longest preparation the server takes (`MAX_PREPARATION`).
const _preparationMax = 20000;

/// What an import fills, each as one text; empty is an empty field.
typedef _ImportFields = ({
  String title,
  String preparation,
  String url,
  String image,
  String ingredients,
});

/// Sets up a recipe, or changes the one with [recipeId].
class RecipeFormScreen extends ConsumerStatefulWidget {
  const RecipeFormScreen({super.key, this.recipeId});

  final int? recipeId;

  @override
  ConsumerState<RecipeFormScreen> createState() => _RecipeFormScreenState();
}

class _RecipeFormScreenState extends ConsumerState<RecipeFormScreen> {
  Recipe? _initial;
  final _title = TextEditingController();
  final _servings = TextEditingController();
  final _notes = TextEditingController();
  final _url = TextEditingController();
  final _preparation = TextEditingController();
  final _nutrition = {
    for (final key in nutrients) key: TextEditingController(),
  };
  final _importUrl = TextEditingController();
  final _meals = <String>{};
  final _ingredients = <IngredientEntry>[];

  /// A data URL; `null` with [_imageChanged] takes the image away.
  String? _image;
  bool _imageChanged = false;

  bool _saving = false;
  bool _closing = false;
  bool _picking = false;
  String? _titleError;
  String? _servingsError;
  RecipeFailure? _failure;
  late final String _start;

  /// The values for one portion are open; from the start where there are
  /// any.
  bool _nutritionOpen = false;
  bool _nutritionTried = false;

  bool _importing = false;
  bool _imported = false;
  bool _importTruncated = false;
  String? _importDuplicate;
  String? _importError;

  /// The form as the last import left it: what stands there was not typed.
  _ImportFields? _lastImport;

  /// The way of writing numbers the fields were filled with.
  late final String _locale = context.l10n.localeName;
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    for (final MapEntry(:key, :value) in _nutrition.entries) {
      value.text = plainNumberText(_initial?.nutrition[key], _locale);
    }
    _start = _state();
  }

  @override
  void initState() {
    super.initState();
    final held = ref.read(recipesHeldProvider);
    final id = widget.recipeId;
    final recipe = id == null ? null : held?.recipe(id);
    _initial = recipe;
    if (recipe == null) {
      _meals.addAll(recipeMealTypes);
      _ingredients.add(IngredientEntry());
    } else {
      _title.text = recipe.title;
      _servings.text = recipe.servings?.toString() ?? '';
      _notes.text = recipe.notes ?? '';
      _url.text = recipe.url ?? '';
      _preparation.text = recipe.preparation ?? '';
      _nutritionOpen = recipe.nutrition.isNotEmpty;
      _meals.addAll(recipe.mealTypes);
      _ingredients.addAll([
        for (final i in recipe.ingredients)
          IngredientEntry(
            name: i.name,
            quantity: i.quantity,
            category: i.category,
          ),
      ]);
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _title,
      _servings,
      _notes,
      _url,
      _preparation,
      _importUrl,
      ..._nutrition.values,
    ]) {
      controller.dispose();
    }
    for (final ingredient in _ingredients) {
      ingredient.dispose();
    }
    super.dispose();
  }

  /// What the form holds, to tell whether something was entered.
  String _state() => jsonEncode([
    _title.text.trim(),
    _servings.text.trim(),
    _notes.text.trim(),
    _url.text.trim(),
    _preparation.text.trim(),
    [for (final field in _nutrition.values) field.text.trim()],
    [for (final type in recipeMealTypes) _meals.contains(type)],
    [
      for (final i in _ingredients)
        if (filledText(i.name) != null || filledText(i.quantity) != null)
          [i.name.text.trim(), i.quantity.text.trim(), i.category],
    ],
    _imageChanged ? _image ?? '' : null,
  ]);

  bool get _dirty => _state() != _start;

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    context.pop();
  }

  Future<void> _pickImage(PhotoFrom from) async {
    if (_picking || _saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _picking = true);
    String? image;
    try {
      image = await ref.read(recipeImagePickerProvider)(context, from);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    // Given up or failed: the image that was there stays.
    if (image != null && mounted) {
      setState(() {
        _image = image;
        _imageChanged = true;
      });
    }
  }

  _ImportFields _current() => (
    title: _title.text.trim(),
    preparation: _preparation.text.trim(),
    url: _url.text.trim(),
    image: _imageChanged ? _image ?? '' : '',
    ingredients: _ingredientsText([
      for (final i in _ingredients)
        (
          name: i.name.text.trim(),
          quantity: filledText(i.quantity),
          category: i.category,
        ),
    ]),
  );

  /// The ingredients as one text, empty where none of them says anything.
  static String _ingredientsText(
    List<({String name, String? quantity, String category})> ingredients,
  ) {
    final said = [
      for (final i in ingredients)
        if (i.name.isNotEmpty || i.quantity != null)
          [i.name, i.quantity ?? '', i.category],
    ];
    return said.isEmpty ? '' : jsonEncode(said);
  }

  /// Reads the recipe of a web page into the form. Nothing is saved.
  Future<void> _import() async {
    final l = context.l10n;
    // While one runs, neither saving nor importing starts: half a form would
    // be saved.
    if (_importing || _saving) return;
    final address = Uri.tryParse(_importUrl.text.trim());
    final valid =
        address != null &&
        (address.isScheme('http') || address.isScheme('https')) &&
        address.host.isNotEmpty;
    final writer = ref.read(recipeWriterProvider);
    setState(() {
      _imported = false;
      _importTruncated = false;
      _importDuplicate = null;
      _importError = !valid
          ? l.recipeImportInvalidUrl
          : writer == null
          ? l.recipeImportOffline
          : null;
    });
    if (!valid || writer == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _importing = true);
    final RecipeImport page;
    try {
      await ref.read(authProvider.future);
      page = await writer.readPage('$address');
    } on RecipeImportException catch (error) {
      if (mounted) {
        setState(() => _importError = recipeImportFailureText(l, error));
      }
      return;
    } finally {
      if (mounted) setState(() => _importing = false);
    }
    if (!mounted) return;
    final offered = (
      title: page.title,
      preparation: page.preparation ?? '',
      url: page.url ?? '',
      image: page.image ?? '',
      ingredients: _ingredientsText(page.ingredients),
    );
    // Asked now and not before the page was read: only now is known what it
    // would replace, and what was typed meanwhile counts as well.
    final last = _lastImport;
    final now = _current();
    bool typed(String Function(_ImportFields) field) =>
        field(now).isNotEmpty &&
        (last == null || field(now) != field(last)) &&
        field(offered).isNotEmpty &&
        field(now) != field(offered);
    if (typed((f) => f.title) ||
        typed((f) => f.preparation) ||
        typed((f) => f.url) ||
        typed((f) => f.image) ||
        typed((f) => f.ingredients)) {
      final replace = await confirmAction(
        context,
        title: l.recipeImportReplaceTitle,
        detail: l.recipeImportReplaceDetail,
        confirm: l.recipeImportReplace,
      );
      if (!replace || !mounted) return;
    }
    setState(() {
      _fillFrom(page, offered);
      _imported = true;
      _importTruncated = page.truncated;
      _importDuplicate = page.duplicate;
    });
  }

  /// Takes [page] over. Where it says nothing, what an earlier import wrote
  /// goes and what was typed stays.
  void _fillFrom(RecipeImport page, _ImportFields offered) {
    final now = _current();
    final last = _lastImport;
    bool replaces(String Function(_ImportFields) field) =>
        field(offered).isNotEmpty ||
        field(now) == (last == null ? '' : field(last));
    final title = replaces((f) => f.title);
    final preparation = replaces((f) => f.preparation);
    final url = replaces((f) => f.url);
    final image = replaces((f) => f.image);
    final ingredients = replaces((f) => f.ingredients);
    if (title) {
      _title.text = offered.title;
      _titleError = null;
    }
    if (preparation) _preparation.text = offered.preparation;
    if (url) _url.text = offered.url;
    if (image) {
      _image = page.image;
      _imageChanged = page.image != null;
    }
    if (ingredients) {
      for (final ingredient in _ingredients) {
        ingredient.dispose();
      }
      _ingredients
        ..clear()
        ..addAll([
          for (final i in page.ingredients)
            IngredientEntry(
              name: i.name,
              quantity: i.quantity,
              category: i.category,
            ),
          if (page.ingredients.isEmpty) IngredientEntry(),
        ]);
    }
    final written = _current();
    _lastImport = (
      title: title ? written.title : '',
      preparation: preparation ? written.preparation : '',
      url: url ? written.url : '',
      image: image ? written.image : '',
      ingredients: ingredients ? written.ingredients : '',
    );
  }

  /// What is wrong with a value for one portion.
  String? _nutrientFault(AppLocalizations l, String key) {
    final text = _nutrition[key]!.text;
    if (text.trim().isEmpty) return null;
    final value = plainNumber(text, _locale);
    return value == null || value > _nutrientMax
        ? l.recipeNutritionInvalid
        : null;
  }

  /// Whether the server knows the preparation and the values for one
  /// portion. Until it has said so the fields stay away, and what is not
  /// shown is not sent.
  bool get _preparationShown =>
      (ref.read(serverSinceProvider((2, 101))).value ?? false) ||
      _initial?.preparation != null;

  bool get _nutritionShown =>
      (ref.read(serverSinceProvider((2, 104))).value ?? false) ||
      (_initial?.nutrition.isNotEmpty ?? false);

  Future<void> _save() async {
    if (_importing) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final title = _title.text.trim();
    final servingsText = _servings.text.trim();
    final servings = int.tryParse(servingsText);
    setState(() {
      _titleError = title.isEmpty ? l.recipeNameRequired : null;
      _servingsError =
          servingsText.isNotEmpty &&
              (servings == null || servings < 1 || servings > 99)
          ? l.recipeServingsInvalid
          : null;
    });
    final withNutrition = _nutritionShown;
    final faulty =
        withNutrition && nutrients.any((key) => _nutrientFault(l, key) != null);
    if (faulty) {
      setState(() {
        _nutritionTried = true;
        _nutritionOpen = true;
      });
    }
    if (_titleError != null || _servingsError != null || faulty) return;
    final writer = ref.read(recipeWriterProvider);
    if (writer == null) {
      setState(() => _failure = RecipeFailure.offline);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _saving = true;
      _failure = null;
    });
    await ref.read(authProvider.future);
    final initial = _initial;
    final preparationChanged =
        _preparationShown && filledText(_preparation) != initial?.preparation;
    final result = await writer.save((
      title: title,
      notes: filledText(_notes),
      // Only what was changed: an older server does not know the field, and
      // what somebody else wrote meanwhile stays.
      preparation: preparationChanged ? filledText(_preparation) : null,
      preparationChanged: preparationChanged,
      url: filledText(_url),
      servings: servings,
      mealTypes: [
        for (final type in recipeMealTypes)
          if (_meals.contains(type)) type,
      ],
      ingredients: [
        for (final i in _ingredients)
          if (filledText(i.name) case final name?)
            (
              name: name,
              quantity: filledText(i.quantity),
              category: i.category,
            ),
      ],
      image: _image,
      imageChanged: _imageChanged,
      nutrition: {
        if (withNutrition)
          for (final MapEntry(:key, :value) in _nutrition.entries)
            if (value.text.trim() !=
                plainNumberText(initial?.nutrition[key], _locale))
              key: plainNumber(value.text, _locale),
      },
    ), recipe: initial?.id);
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
          content: Text(initial == null ? l.recipeCreated : l.recipeUpdated),
        ),
      );
    setState(() {
      _saving = false;
      _closing = true;
    });
    if (initial == null && result.id != null) {
      context.pushReplacement('/more/recipes/${result.id}');
    } else {
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final initial = _initial;
    final categories = ref.watch(recipeCategoriesProvider);
    final failure = _failure;
    // Kept awake while the form is open; [_save] reads them again.
    ref
      ..watch(serverSinceProvider((2, 101)))
      ..watch(serverSinceProvider((2, 104)));
    final mayImport =
        initial == null &&
        (ref.watch(serverSinceProvider((2, 104))).value ?? false);
    final gone = widget.recipeId != null && initial == null;
    final hasImage = _imageChanged
        ? _image != null
        : initial?.ownImage ?? false;

    return FormGuard(
      // While saving the form stays: what the server answers belongs to it.
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(initial == null && !gone ? l.recipeAdd : l.recipeEdit),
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
            else if (!gone)
              TextButton(
                key: const ValueKey('recipe save'),
                onPressed: _importing ? null : _save,
                child: Text(initial == null ? l.add : l.save),
              ),
          ],
        ),
        body: gone
            ? EmptyState(
                icon: Icons.menu_book_outlined,
                title: l.recipeFailGone,
              )
            : AbsorbPointer(
                absorbing: _saving,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    if (failure != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          recipeFailureText(l, failure),
                          key: const ValueKey('recipe failure'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.error,
                          ),
                        ),
                      ),
                    if (mayImport) ..._importSection(l, theme),
                    TextField(
                      key: const ValueKey('recipe title'),
                      controller: _title,
                      maxLength: 200,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: '${l.recipeName} *',
                        hintText: l.recipeTitlePlaceholder,
                        errorText: _titleError,
                        counterText: '',
                      ),
                      onChanged: (_) {
                        if (_titleError != null) {
                          setState(() => _titleError = null);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    Text(l.recipeMealType, style: theme.textTheme.labelLarge),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final type in recipeMealTypes)
                          FilterChip(
                            key: ValueKey('recipe meal $type'),
                            label: Text(recipeMealLabel(l, type)),
                            selected: _meals.contains(type),
                            onSelected: (on) => setState(
                              () => on ? _meals.add(type) : _meals.remove(type),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('recipe servings'),
                      controller: _servings,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: l.recipeServings,
                        helperText: l.recipeServingsHint,
                        helperMaxLines: 3,
                        errorText: _servingsError,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      l.recipeIngredients,
                      style: theme.textTheme.titleMedium,
                    ),
                    for (final (index, ingredient) in _ingredients.indexed)
                      IngredientLine(
                        prefix: 'recipe',
                        key: ingredient.key,
                        index: index,
                        ingredient: ingredient,
                        categories: categories,
                        onChanged: () => setState(() {}),
                        onRemove: () => setState(() {
                          _ingredients.remove(ingredient);
                          ingredient.dispose();
                        }),
                      ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        key: const ValueKey('recipe add ingredient'),
                        onPressed: () =>
                            setState(() => _ingredients.add(IngredientEntry())),
                        icon: const Icon(Icons.add),
                        label: Text(l.recipeAddIngredient),
                      ),
                    ),
                    if (_preparationShown) ...[
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('recipe preparation'),
                        controller: _preparation,
                        minLines: 4,
                        maxLines: 16,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(_preparationMax),
                        ],
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          labelText: l.recipePreparation,
                          hintText: l.recipePreparationHint,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                    if (_nutritionShown) ...[
                      const SizedBox(height: 12),
                      ListTile(
                        key: const ValueKey('recipe nutrition'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(l.recipeNutrition),
                        subtitle: Text(l.recipeNutritionHint),
                        trailing: Icon(
                          _nutritionOpen
                              ? Icons.expand_less
                              : Icons.expand_more,
                        ),
                        onTap: () =>
                            setState(() => _nutritionOpen = !_nutritionOpen),
                      ),
                      if (_nutritionOpen)
                        for (final key in nutrients)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: TextField(
                              key: ValueKey('recipe nutrition $key'),
                              controller: _nutrition[key],
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: InputDecoration(
                                labelText: nutrientLabel(l, key),
                                suffixText: nutrientUnit(l, key),
                                errorText: _nutritionTried
                                    ? _nutrientFault(l, key)
                                    : null,
                                errorMaxLines: 2,
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('recipe notes'),
                      controller: _notes,
                      minLines: 3,
                      maxLines: 10,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(labelText: l.recipeNotes),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 16),
                    Text(l.recipeImage, style: theme.textTheme.labelLarge),
                    const SizedBox(height: 8),
                    if (hasImage)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: _imageChanged
                              ? RecipeImageBox(
                                  bytes: recipeImageBytes(_image),
                                  size: 120,
                                )
                              : RecipeImage(recipe: initial!, size: 120),
                        ),
                      ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: const ValueKey('recipe image camera'),
                          onPressed: _picking
                              ? null
                              : () => _pickImage(PhotoFrom.camera),
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: Text(l.documentTakePhoto),
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey('recipe image gallery'),
                          onPressed: _picking
                              ? null
                              : () => _pickImage(PhotoFrom.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: Text(l.inventoryPhotoPick),
                        ),
                        if (hasImage)
                          TextButton(
                            key: const ValueKey('recipe image remove'),
                            onPressed: () => setState(() {
                              _image = null;
                              _imageChanged = true;
                            }),
                            child: Text(l.recipeImageRemove),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const ValueKey('recipe url'),
                      controller: _url,
                      keyboardType: TextInputType.url,
                      decoration: InputDecoration(
                        labelText: l.recipeUrl,
                        hintText: 'https://…',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  List<Widget> _importSection(AppLocalizations l, ThemeData theme) {
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('recipe import url'),
              controller: _importUrl,
              enabled: !_importing,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: l.recipeImportUrl,
                hintText: 'https://…',
                errorText: _importError,
                errorMaxLines: 4,
              ),
              onSubmitted: (_) => _import(),
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton.tonal(
              key: const ValueKey('recipe import'),
              onPressed: _importing ? null : _import,
              child: Text(l.recipeImport),
            ),
          ),
        ],
      ),
      for (final (name, text) in [
        ('loading', _importing ? l.recipeImportLoading : null),
        ('done', _imported ? l.recipeImportDone : null),
        ('truncated', _importTruncated ? l.recipeImportTruncated : null),
        (
          'duplicate',
          switch (_importDuplicate) {
            final String title => l.recipeImportDuplicate(title),
            null => null,
          },
        ),
      ])
        if (text != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                text,
                key: ValueKey('recipe import $name'),
                style: muted,
              ),
            ),
          ),
      const SizedBox(height: 20),
    ];
  }
}
