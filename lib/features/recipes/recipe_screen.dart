import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../core/recipes/recipes_held.dart';
import '../../core/widgets/pull_to_sync.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/health/health.dart' show healthArea;
import '../../core/health/nutrition.dart' show nutrients;
import '../../core/pantry/pantry.dart' show pantryModule;
import '../../core/recipes/recipe_scaling.dart';
import '../../core/recipes/recipes.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import 'recipe_image.dart';
import '../health/nutrition_pane.dart' show nutrientLabel, nutrientUnit;
import '../meals/plan_recipe.dart';
import 'ate_recipe.dart';
import 'recipe_pantry_link.dart';
import 'recipes_providers.dart';

/// The link of a recipe as something to open: with `https://` where the
/// scheme is missing, and nothing but the web.
Uri? recipeLink(String? url) {
  if (url == null) return null;
  final uri = Uri.tryParse(url.contains('://') ? url : 'https://$url');
  return uri != null &&
          (uri.scheme == 'http' || uri.scheme == 'https') &&
          uri.host.isNotEmpty
      ? uri
      : null;
}

/// One recipe: what it needs for how many, and what to do with it.
class RecipeScreen extends ConsumerStatefulWidget {
  const RecipeScreen({super.key, required this.recipeId});

  final int recipeId;

  @override
  ConsumerState<RecipeScreen> createState() => _RecipeScreenState();
}

class _RecipeScreenState extends ConsumerState<RecipeScreen> {
  bool _busy = false;

  /// The servings chosen while the page is open, as in the web app; the
  /// recipe's own where none was chosen.
  double? _chosen;

  void _say(ScaffoldMessengerState messenger, String text) => messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// The try to take the recipe out of the pantry whose answer never came:
  /// the same amounts tapped again go with the same key, so that the server
  /// books them once.
  ({String key, String body})? _take;

  /// Takes what was cooked out of the pantry: the linked ingredients, for
  /// the servings chosen.
  Future<void> _takeFromPantry(Recipe recipe, double factor) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final sync = ref.read(syncProvider.notifier);
    final writer = ref.read(recipeWriterProvider);
    if (writer == null || _busy) return;
    await ref.read(authProvider.future);
    if (!mounted) return;
    setState(() => _busy = true);
    // What the scaling could not reckon ("eine Prise") stays out: sent as
    // it is, the server would take the amount of the recipe's own servings.
    final quantities = factor == 1
        ? null
        : [
            for (final ingredient in recipe.ingredients)
              switch (scaleQuantity(
                ingredient.quantity,
                factor,
                l.localeName,
              )) {
                final String q when q.isNotEmpty && q != ingredient.quantity =>
                  q,
                _ => null,
              },
          ];
    final body = [
      quantities,
      for (final i in recipe.ingredients) [i.id, i.quantity],
    ].toString();
    final attempt = _take?.body == body
        ? _take!
        : (key: const Uuid().v4(), body: body);
    final result = await writer.takeFromPantry(
      recipe,
      quantities: quantities,
      key: attempt.key,
    );
    _take = result.failure == RecipeFailure.unanswered ? attempt : null;
    if (mounted) setState(() => _busy = false);
    if (result.failure case final failure?) {
      _say(messenger, recipeFailureText(l, failure));
      return;
    }
    // The pantry shows what is left.
    unawaited(sync.syncNow());
    final warn = result.short.isNotEmpty || result.unclear.isNotEmpty;
    final text = [
      if (result.done.isEmpty && result.short.isEmpty) l.recipeTakeNone,
      if (result.done.isNotEmpty) l.recipeTakeDone(result.done.join(', ')),
      if (result.short.isNotEmpty) l.recipeTakeShort(result.short.join(', ')),
      if (result.unclear.isNotEmpty)
        l.recipeTakeSkipped(result.unclear.join(', ')),
    ].join(' ');
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: warn ? const Duration(seconds: 10) : recipeUndoTime,
          content: Text(text),
          action: result.changes.isEmpty
              ? null
              : SnackBarAction(
                  label: l.undo,
                  onPressed: () async {
                    final failure = await writer.undoTake(result.changes);
                    unawaited(sync.syncNow());
                    _say(
                      messenger,
                      failure == null
                          ? l.recipeTakeUndone
                          : recipeFailureText(l, failure),
                    );
                  },
                ),
        ),
      );
  }

  Future<void> _toShopping(Recipe recipe, double factor) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final sync = ref.read(syncProvider.notifier);
    final writer = ref.read(recipeWriterProvider);
    if (writer == null || _busy) return;
    final lists = ref.read(recipeListsProvider);
    if (lists.isEmpty) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(l.recipeNoLists),
            action: SnackBarAction(
              label: l.recipeCreateList,
              onPressed: () => router.go('/shopping'),
            ),
          ),
        );
      return;
    }
    final list = lists.length == 1
        ? lists.single
        : await showDialog<({int id, String name})>(
            context: context,
            builder: (context) => SimpleDialog(
              title: Text(l.recipeWhichList),
              children: [
                for (final list in lists)
                  SimpleDialogOption(
                    key: ValueKey('recipe list ${list.id}'),
                    onPressed: () => Navigator.pop(context, list),
                    child: Text(list.name),
                  ),
              ],
            ),
          );
    if (list == null || !mounted) return;
    await ref.read(authProvider.future);
    setState(() => _busy = true);
    final quantities = factor == 1
        ? null
        : [
            for (final ingredient in recipe.ingredients)
              switch (scaleQuantity(
                ingredient.quantity ?? '',
                factor,
                l.localeName,
              )) {
                final String q when q.isNotEmpty => q,
                _ => null,
              },
          ];
    final result = await writer.toShoppingList(
      recipe,
      list.id,
      quantities: quantities,
    );
    if (mounted) setState(() => _busy = false);
    if (result.failure case final failure?) {
      _say(messenger, recipeFailureText(l, failure));
      return;
    }
    if (result.added.isEmpty) {
      _say(
        messenger,
        nothingTransferredText(
          l,
          skipped: result.skipped,
          usual: result.usual,
          none: l.recipeNoIngredients,
        ),
      );
      return;
    }
    // The list shows what came on.
    unawaited(sync.syncNow());
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: recipeUndoTime,
          content: Text(
            [
              l.recipeTransferred(result.added.length, list.name),
              if (result.skipped > 0) l.recipeTransferSkipped(result.skipped),
              if (result.usual > 0) l.kitchenTransferUsualSkipped(result.usual),
            ].join(' '),
          ),
          action: SnackBarAction(
            label: l.undo,
            onPressed: () async {
              final failure = await writer.undoTransfer(result.added);
              _say(
                messenger,
                failure == null
                    ? l.recipeTransferUndone
                    : recipeFailureText(l, failure),
              );
              if (failure == null) unawaited(sync.syncNow());
            },
          ),
        ),
      );
  }

  Future<void> _duplicate(Recipe recipe) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final writer = ref.read(recipeWriterProvider);
    if (writer == null || _busy) return;
    await ref.read(authProvider.future);
    setState(() => _busy = true);
    // As the web app does: without the meals, which then are all four,
    // and without the image.
    final result = await writer.save((
      title: l.recipeCopyTitle(recipe.title),
      notes: recipe.notes,
      preparation: recipe.preparation,
      preparationChanged: false,
      url: recipe.url,
      servings: recipe.servings,
      mealTypes: recipeMealTypes,
      ingredients: [
        for (final i in recipe.ingredients)
          (name: i.name, quantity: i.quantity, category: i.category),
      ],
      image: null,
      imageChanged: false,
      nutrition: recipe.nutrition,
    ));
    if (mounted) setState(() => _busy = false);
    _say(
      messenger,
      result.failure == null
          ? l.recipeDuplicated
          : recipeFailureText(l, result.failure!),
    );
  }

  Future<void> _delete(Recipe recipe) async {
    final l = context.l10n;
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    if (ref.read(recipeWriterProvider) == null) return;
    deleteRecipeLater(container, messenger, l, recipe);
    if (context.canPop()) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final id = widget.recipeId;
    final held = ref.watch(recipesHeldProvider);
    final session = ref.watch(authProvider).value;
    final recipe = held?.recipe(id);
    final writes =
        (session?.canWrite(recipesModule) ?? false) &&
        ref.watch(recipeWriterProvider) != null;
    // As in the web app, only where there is a list to put them on.
    final shopping =
        (session?.canWrite('shopping') ?? false) &&
        ref.watch(recipeWriterProvider) != null &&
        ref.watch(recipeListsProvider).isNotEmpty;

    // The recipe is gone from the device: the page closes.
    ref.listen(recipesHeldProvider, (previous, now) {
      if (now == null || now.recipe(id) != null) return;
      // Under the form the page waits: the form says it itself.
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      if (context.canPop()) context.pop();
    });

    final own = recipe != null && !recipe.mirrored;
    // As in the web app: the link shows to whoever may read the pantry,
    // and whoever may write it and the meals sets it, mirrored or not.
    final pantryShown = session?.canRead(pantryModule) ?? false;
    final mayLink = writes && (session?.canWrite(pantryModule) ?? false);
    return Scaffold(
      appBar: AppBar(
        title: Text(recipe?.title ?? l.moduleRecipes),
        actions: [
          if (writes && own)
            IconButton(
              key: const ValueKey('recipe edit'),
              tooltip: l.recipeEdit,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push('/more/recipes/$id/edit'),
            ),
          if (writes && recipe != null)
            PopupMenuButton<String>(
              key: const ValueKey('recipe menu'),
              tooltip: l.more,
              onSelected: (choice) {
                switch (choice) {
                  case 'duplicate':
                    _duplicate(recipe);
                  case 'delete':
                    _delete(recipe);
                  case 'plan':
                    final base = recipe.servings;
                    planRecipe(
                      context,
                      ref,
                      recipe,
                      servingsFactor(base, _chosen ?? (base ?? 1).toDouble()),
                    );
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  key: const ValueKey('recipe plan'),
                  value: 'plan',
                  child: Text(l.recipePlan),
                ),
                PopupMenuItem(
                  value: 'duplicate',
                  child: Text(l.recipeDuplicate),
                ),
                if (own) PopupMenuItem(value: 'delete', child: Text(l.delete)),
              ],
            ),
        ],
      ),
      body: held == null
          ? const Center(child: CircularProgressIndicator())
          : recipe == null
          ? EmptyState(icon: Icons.menu_book_outlined, title: l.recipeFailGone)
          : PullToSync(
              child: RecipeView(
                recipe: recipe,
                chosen: _chosen,
                onChoose: (value) => setState(() => _chosen = value),
                readOnly: !writes,
                pantryShown: pantryShown,
                onLink: mayLink
                    ? (ingredient) =>
                          linkIngredient(context, recipe, ingredient)
                    : null,
                onLinkAll: mayLink
                    ? () => linkIngredients(context, recipe)
                    : null,
                onToShopping:
                    shopping && recipe.ingredients.isNotEmpty && !_busy
                    ? (factor) => _toShopping(recipe, factor)
                    : null,
                // As in the web app: only with something linked to a product.
                onTake:
                    mayLink &&
                        !_busy &&
                        recipe.ingredients.any((i) => i.pantryProductId != null)
                    ? (factor) => _takeFromPantry(recipe, factor)
                    : null,
                // Goes into the nutrition diary, not into the kitchen.
                onAte:
                    recipe.nutrition.isNotEmpty &&
                        (session?.canWrite(healthArea) ?? false)
                    ? () => logEatenRecipe(context, ref, recipe)
                    : null,
              ),
            ),
    );
  }
}

/// The content of a recipe; [chosen] servings scale its quantities.
class RecipeView extends StatelessWidget {
  const RecipeView({
    super.key,
    required this.recipe,
    required this.chosen,
    required this.onChoose,
    required this.readOnly,
    this.pantryShown = false,
    this.onLink,
    this.onLinkAll,
    this.onToShopping,
    this.onTake,
    this.onAte,
  });

  final Recipe recipe;
  final double? chosen;
  final ValueChanged<double> onChoose;

  /// For an account that may only read: the meals and the shelves of the
  /// ingredients always show, as in the web app.
  final bool readOnly;

  /// Whether the pantry row an ingredient is linked to shows.
  final bool pantryShown;

  /// Asks again which pantry row the ingredient means.
  final void Function(RecipeIngredient ingredient)? onLink;

  /// Asks for the ingredients not linked yet.
  final VoidCallback? onLinkAll;

  /// Puts the ingredients, scaled by the factor, on a shopping list.
  final void Function(double factor)? onToShopping;

  /// Takes what was cooked out of the pantry, where the account may.
  final void Function(double factor)? onTake;

  /// Files the recipe as eaten, where it states values and the account may
  /// write the health area.
  final VoidCallback? onAte;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final base = recipe.servings;
    final value = chosen ?? (base ?? 1).toDouble();
    final factor = servingsFactor(base, value);
    final link = recipeLink(recipe.url);
    final showMeals =
        readOnly || recipe.mealTypes.length < recipeMealTypes.length;
    final unlinked = recipe.unlinked.length;
    final stock = pantryShown && (recipe.cookability?.confirmed ?? false)
        ? recipe.cookability
        : null;
    final stated = NumberFormat.decimalPattern(l.localeName)
      ..maximumFractionDigits = 2;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (recipe.ownImage)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: RecipeImage(
              recipe: recipe,
              size: 220,
              width: double.infinity,
            ),
          ),
        if (recipe.mirrored)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              l.recipeFromService(
                recipe.serviceName ?? recipeSourceLabel(l, recipe.source),
              ),
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          ),
        if (showMeals)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (recipe.mealTypes.isEmpty)
                  Chip(label: Text(l.recipeMealNone)),
                for (final type in recipe.mealTypes)
                  Chip(label: Text(recipeMealLabel(l, type))),
              ],
            ),
          ),
        Row(
          children: [
            Expanded(
              child: Text(
                l.recipeIngredients,
                style: theme.textTheme.titleMedium,
              ),
            ),
            RecipeServings(base: base, value: value, onChanged: onChoose),
          ],
        ),
        const SizedBox(height: 8),
        if (stock != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              [
                if (stock.inStock > 0) l.recipeStockIn(stock.inStock),
                if (stock.outOfStock > 0) l.recipeStockOut(stock.outOfStock),
                if (stock.unknown > 0) l.recipeStockUnknown(stock.unknown),
              ].join(' · '),
              key: const ValueKey('recipe stock'),
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          ),
        for (final (index, ingredient) in recipe.ingredients.indexed) ...[
          if (ingredient.groupTitle case final group?)
            Padding(
              key: ValueKey('recipe group $index'),
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Semantics(
                header: true,
                child: Text(group, style: theme.textTheme.titleSmall),
              ),
            ),
          Padding(
            key: ValueKey('recipe ingredient $index'),
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 104,
                  child: Text(
                    scaleQuantity(ingredient.quantity, factor, l.localeName) ??
                        '',
                    key: ValueKey('recipe quantity $index'),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                // A long amount fills its column; it must not touch the name.
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ingredient.name, style: theme.textTheme.bodyLarge),
                      if (readOnly)
                        Text(
                          ingredient.category,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: muted,
                          ),
                        ),
                    ],
                  ),
                ),
                if (pantryShown)
                  if (ingredient.linkedName case final linked?)
                    _PantryLink(
                      key: ValueKey('recipe pantry $index'),
                      name: linked,
                      stock: ingredient.stock,
                      label: l.recipeLinkAction(ingredient.name),
                      onTap: onLink == null ? null : () => onLink!(ingredient),
                    ),
              ],
            ),
          ),
        ],
        if (onLinkAll != null && unlinked > 0)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('recipe link pantry'),
              onPressed: onLinkAll,
              icon: const Icon(Icons.link),
              label: Text(l.recipeLinkOpen(unlinked)),
            ),
          ),
        if (recipe.preparation case final preparation?) ...[
          const SizedBox(height: 16),
          Text(l.recipePreparation, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SelectableText(preparation, style: theme.textTheme.bodyLarge),
        ],
        if (recipe.nutrition.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(l.recipeNutrition, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final key in nutrients)
            if (recipe.nutrition[key] case final value?)
              Padding(
                key: ValueKey('recipe nutrient $key'),
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: MergeSemantics(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          nutrientLabel(l, key),
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${stated.format(value)} ${nutrientUnit(l, key)}',
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
        if (recipe.notes case final notes?) ...[
          const SizedBox(height: 16),
          Text(l.recipeNotes, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          SelectableText(notes, style: theme.textTheme.bodyLarge),
        ],
        const SizedBox(height: 24),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (onToShopping case final transfer?)
              FilledButton.tonalIcon(
                key: const ValueKey('recipe to shopping'),
                onPressed: () => transfer(factor),
                icon: const Icon(Icons.add_shopping_cart),
                label: Text(l.recipeToShopping),
              ),
            if (onTake case final take?)
              OutlinedButton.icon(
                key: const ValueKey('recipe take pantry'),
                onPressed: () => take(factor),
                icon: const Icon(Icons.output_outlined),
                label: Text(l.recipeTakeFromPantry),
              ),
            if (onAte case final ate?)
              OutlinedButton.icon(
                key: const ValueKey('recipe ate'),
                onPressed: ate,
                icon: const Icon(Icons.restaurant_outlined),
                label: Text(l.recipeAte),
              ),
            if (link != null)
              OutlinedButton.icon(
                key: const ValueKey('recipe link'),
                onPressed: () =>
                    launchUrl(link, mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new),
                label: Text(l.recipeOpenLink),
              ),
          ],
        ),
      ],
    );
  }
}

/// The pantry row an ingredient is linked to, at the end of its line; a
/// button for whoever may set it.
class _PantryLink extends StatelessWidget {
  const _PantryLink({
    super.key,
    required this.name,
    required this.label,
    this.stock,
    this.onTap,
  });

  final String name;

  /// What the pantry has of it, where the server says so.
  final IngredientStock? stock;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final stockText = switch (stock) {
      IngredientStock.inStock => l.recipeStockBadgeIn,
      IngredientStock.outOfStock => l.recipeStockBadgeOut,
      null => null,
    };
    final content = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 140),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.kitchen_outlined, size: 16, color: muted),
          const SizedBox(width: 4),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
                if (stockText != null)
                  Text(
                    stockText,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: stock == IngredientStock.outOfStock
                          ? theme.colorScheme.error
                          : muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    final tap = onTap;
    if (tap == null) return content;
    return Semantics(
      button: true,
      label: stockText == null ? label : '$label, $stockText',
      excludeSemantics: true,
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: content,
        ),
      ),
    );
  }
}

/// How many servings, or how many times the recipe where it does not say
/// for how many: 1 to 99 in whole servings, or × 0.5 to × 10 in halves.
class RecipeServings extends StatelessWidget {
  const RecipeServings({
    super.key,
    required this.base,
    required this.value,
    required this.onChanged,
  });

  final int? base;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final servings = base != null;
    final (min, max, step) = servings ? (1.0, 99.0, 1.0) : (0.5, 10.0, 0.5);
    void set(double next) {
      final rounded = (next / step).round() * step;
      onChanged(rounded.clamp(min, max));
    }

    final number = NumberFormat.decimalPattern(l.localeName)
      ..maximumFractionDigits = 1;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          servings ? l.recipeServings : l.recipeServingsMultiple,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        IconButton(
          key: const ValueKey('recipe servings fewer'),
          tooltip: servings ? l.recipeServingsFewer : l.recipeServingsLess,
          onPressed: value > min ? () => set(value - step) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        Text(
          servings
              ? '${value.round()}'
              : l.recipeServingsTimes(number.format(value)),
          key: const ValueKey('recipe servings value'),
          style: theme.textTheme.titleMedium,
        ),
        IconButton(
          key: const ValueKey('recipe servings more'),
          tooltip: servings
              ? l.recipeServingsMore
              : l.recipeServingsMoreMultiple,
          onPressed: value < max ? () => set(value + step) : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}
