import '../areas/area_held.dart';
import 'recipes.dart';

/// What the device holds of the recipes, read once.
class RecipesHeld extends AreaHeld {
  RecipesHeld(super.rows);

  /// Nothing: before the device has read the recipes.
  static final empty = RecipesHeld(const []);

  /// The recipes by title.
  late final List<Recipe> all = recipesOf(rows);

  late final Map<int, Recipe> _byId = {
    for (final recipe in all) recipe.id: recipe,
  };

  Recipe? recipe(int id) => _byId[id];
}

final recipesHeldProvider = areaHeldProvider(recipesArea, RecipesHeld.new);
