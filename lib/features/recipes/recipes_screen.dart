import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/recipes/recipes_held.dart';
import '../kitchen/kitchen_parts.dart' show kitchenPartsBar;
import '../../core/auth/auth_controller.dart';
import '../../core/pantry/pantry.dart' show pantryModule;
import '../../core/recipes/recipes.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../meals/meals_providers.dart' show plannedRecipesProvider;
import 'recipe_image.dart';
import 'recipes_providers.dart';
import '../../core/widgets/search_field.dart';
import '../../l10n/app_localizations.dart';

/// Whether [recipe] is found by [query]: in its title, its notes, its
/// preparation or the name of one of its ingredients, as in the web app.
bool recipeMatches(Recipe recipe, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  return recipe.title.toLowerCase().contains(q) ||
      (recipe.notes?.toLowerCase().contains(q) ?? false) ||
      (recipe.preparation?.toLowerCase().contains(q) ?? false) ||
      recipe.ingredients.any((i) => i.name.toLowerCase().contains(q));
}

/// What the pantry says about [recipe] in its row: that it can be cooked,
/// else what is used up, else how much is unknown. `null` where nothing is
/// confirmed.
String? recipeStockText(AppLocalizations l, Recipe recipe) {
  final cookability = recipe.cookability;
  if (cookability == null || !cookability.confirmed) return null;
  if (cookability.ready) return l.recipeCookable;
  return cookability.outOfStock > 0
      ? l.recipeStockOut(cookability.outOfStock)
      : l.recipeStockUnknown(cookability.unknown);
}

/// The recipes of the household.
class RecipesScreen extends ConsumerWidget {
  const RecipesScreen({super.key, this.kitchen = false});

  /// Whether the page stands in the kitchen's tab, with its parts to
  /// choose from under the head.
  final bool kitchen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final canWrite = session?.canWrite(recipesModule) ?? false;
    void create() => context.push('/more/recipes/new');
    return AreaScaffold(
      bottom: kitchen ? kitchenPartsBar(ref, 'recipes') : null,
      module: recipesModule,
      rows: recipesArea,
      title: l.moduleRecipes,
      floatingActionButton: canWrite
          ? FloatingActionButton.extended(
              key: const ValueKey('recipe add'),
              onPressed: create,
              icon: const Icon(Icons.add),
              label: Text(l.recipeAdd),
            )
          : null,
      builder: (context) => RecipesList(
        held: ref.watch(recipesHeldProvider) ?? RecipesHeld.empty,
        onOpen: (recipe) => context.push('/more/recipes/${recipe.id}'),
        onCreate: canWrite ? create : null,
      ),
    );
  }
}

/// A search, the sources where some recipes are mirrored, and the recipes
/// by title.
class RecipesList extends ConsumerStatefulWidget {
  const RecipesList({
    super.key,
    required this.held,
    required this.onOpen,
    this.onCreate,
  });

  /// What the device holds of the recipes.
  final RecipesHeld held;
  final void Function(Recipe recipe) onOpen;

  /// `null` for an account that may only read.
  final VoidCallback? onCreate;

  @override
  ConsumerState<RecipesList> createState() => _RecipesListState();
}

class _RecipesListState extends ConsumerState<RecipesList> {
  final _search = TextEditingController();

  /// `null` for all sources.
  String? _source;

  /// Only what the pantry has everything for.
  bool _cookable = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final hidden = ref.watch(recipesHiddenProvider);
    final planned = ref.watch(plannedRecipesProvider);
    final all = [
      for (final recipe in widget.held.all)
        if (!hidden.contains(recipe.id)) recipe,
    ];
    if (all.isEmpty) {
      return ScrollableFill(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EmptyState(
              icon: Icons.menu_book_outlined,
              title: l.recipesEmptyTitle,
              description: widget.onCreate == null
                  ? null
                  : l.recipesEmptyDescription,
            ),
            if (widget.onCreate case final create?)
              FilledButton.icon(
                onPressed: create,
                icon: const Icon(Icons.add),
                label: Text(l.recipeAdd),
              ),
          ],
        ),
      );
    }
    final sources = {
      for (final recipe in all)
        if (recipe.mirrored) recipe.source,
    }.toList()..sort();
    // A source that is gone no longer filters.
    final source = sources.contains(_source) || _source == 'native'
        ? _source
        : null;
    // Offered once the household linked anything, and as long as it filters,
    // so that an empty result keeps its switch.
    final pantryShown =
        ref.watch(authProvider).value?.canRead(pantryModule) ?? false;
    final cookable = pantryShown && _cookable;
    final cookableOffered =
        pantryShown &&
        (_cookable || all.any((r) => r.cookability?.confirmed ?? false));
    // As in the web app: not where every recipe is planned.
    final markPlanned = !all.every((recipe) => planned.contains(recipe.id));
    final shown = [
      for (final recipe in all)
        if ((source == null || recipe.source == source) &&
            (!cookable || (recipe.cookability?.ready ?? false)) &&
            recipeMatches(recipe, _search.text))
          recipe,
    ];
    void reset() => setState(() {
      _search.clear();
      _source = null;
      _cookable = false;
    });
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for the button over the last recipe.
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            key: const ValueKey('recipes search'),
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: searchDecoration(
              context,
              hint: l.recipesSearch,
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .deleteButtonTooltip,
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
        ),
        if (sources.isNotEmpty || cookableOffered)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                if (cookableOffered)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      key: const ValueKey('recipes cookable'),
                      label: Text(
                        l.recipeCookableCount(
                          all
                              .where((r) => r.cookability?.ready ?? false)
                              .length,
                        ),
                      ),
                      selected: cookable,
                      onSelected: (on) => setState(() => _cookable = on),
                    ),
                  ),
                if (sources.isNotEmpty)
                  for (final (value, label) in [
                    (null, l.recipeSourceAll),
                    ('native', l.recipeSourceNative),
                    for (final s in sources) (s, recipeSourceLabel(l, s)),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        key: ValueKey('recipes source ${value ?? 'all'}'),
                        label: Text(label),
                        selected: source == value,
                        onSelected: (_) => setState(() => _source = value),
                      ),
                    ),
              ],
            ),
          ),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 32),
            child: Column(
              children: [
                EmptyState(
                  icon: Icons.search_off,
                  title: l.recipesNoHitsTitle,
                  description: l.recipesNoHitsDescription,
                ),
                TextButton(onPressed: reset, child: Text(l.recipesSearchReset)),
              ],
            ),
          ),
        for (final recipe in shown)
          ListTile(
            key: ValueKey('recipe ${recipe.id}'),
            leading: recipe.hasImage || recipe.mirrored
                ? RecipeImage(recipe: recipe, size: 48)
                : null,
            title: Text(recipe.title),
            subtitle: Text(
              [
                l.recipeIngredientCount(recipe.ingredients.length),
                if (recipe.mirrored) recipeSourceLabel(l, recipe.source),
                if (pantryShown) ?recipeStockText(l, recipe),
                if (markPlanned && planned.contains(recipe.id))
                  l.recipePlannedThisWeek,
              ].join(' · '),
            ),
            onTap: () => widget.onOpen(recipe),
          ),
      ],
    );
  }
}
