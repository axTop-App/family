import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/recipes/recipes.dart';
import '../../core/recipes/recipes_held.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/square_photo_flow.dart';
import 'ingredient_lines.dart';
import 'recipe_image.dart';
import 'recipes_providers.dart';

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
    _start = _state();
  }

  @override
  void dispose() {
    for (final controller in [_title, _servings, _notes, _url]) {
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

  Future<void> _save() async {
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
    if (_titleError != null || _servingsError != null) return;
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
    final result = await writer.save((
      title: title,
      notes: filledText(_notes),
      // The form has no field for it; the server keeps what it holds.
      preparation: null,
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
    final gone = widget.recipeId != null && initial == null;
    final hasImage = _imageChanged
        ? _image != null
        : initial?.ownImage ?? false;

    return PopScope(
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
                onPressed: _save,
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
}
