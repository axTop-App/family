import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import '../health/nutrition.dart' show nutrients;

// The recipes of the household: what they need, for how many, and what
// they are for. The right is the kitchen's (`meals`); the household can
// switch recipes off on their own (`recipes`). Recipes a recipe service
// (Mealie, Tandoor) mirrors are read here and changed there.

const recipesArea = 'recipes';

/// The module whose right decides about recipes.
const recipesModule = 'meals';

/// The name under which the household switches recipes off.
const recipesSwitch = 'recipes';

/// What a recipe can be for, in the order of the web app.
const recipeMealTypes = ['breakfast', 'lunch', 'dinner', 'snack'];

/// The category the server gives an ingredient without one.
const recipeDefaultCategory = 'Sonstiges';

/// The key under which the server takes two ingredients for the same
/// wording: trimmed, spaces folded, lower case.
String ingredientMatchKey(String name) =>
    name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

/// What the pantry has of a linked ingredient.
enum IngredientStock { inStock, outOfStock }

/// How far the pantry reaches for a recipe, counted by the server from the
/// links the household confirmed (since Yuvomi 2.104). An ingredient
/// without a link is [unknown], never out of stock; amounts are free text
/// and are not compared.
class Cookability {
  const Cookability({
    required this.status,
    this.inStock = 0,
    this.outOfStock = 0,
    this.unknown = 0,
  });

  /// `null` where the server says nothing: an older one, or an account
  /// that may not read the pantry.
  static Cookability? of(Object? value) {
    if (value is! Map) return null;
    int count(String field) => value[field] is int ? value[field] as int : 0;
    return Cookability(
      status: _text(value['status']) ?? 'unknown',
      inStock: count('in_stock_count'),
      outOfStock: count('out_of_stock_count'),
      unknown: count('unknown_count'),
    );
  }

  /// `ready`, `missing`, `unknown` or `no_ingredients`.
  final String status;
  final int inStock;
  final int outOfStock;
  final int unknown;

  /// Every ingredient is linked and in stock.
  bool get ready => status == 'ready';

  /// Whether at least one ingredient is linked. Without one there is
  /// nothing confirmed to say.
  bool get confirmed => inStock + outOfStock > 0;
}

/// One ingredient: what, how much as free text, and the shelf of the
/// shopping list it goes on.
class RecipeIngredient {
  const RecipeIngredient({
    required this.id,
    required this.name,
    this.quantity,
    this.category = recipeDefaultCategory,
    this.pantryItemId,
    this.pantryItemName,
    this.pantryProductId,
    this.pantryProductName,
    this.byProduct = false,
    this.stock,
    this.groupTitle,
  });

  /// New with every change of the recipe: the server writes the
  /// ingredients anew each time.
  final int id;
  final String name;
  final String? quantity;
  final String category;

  /// The pantry row somebody said the ingredient means; `null` where
  /// nobody did, or where the account may not read the pantry. A server
  /// that links products ([byProduct]) names here the batch of the product
  /// with the lowest number, or none where the product has no batch left;
  /// it has announced to drop the two fields.
  final int? pantryItemId;
  final String? pantryItemName;

  /// The pantry product the household said this wording means, on a server
  /// that links products.
  final int? pantryProductId;
  final String? pantryProductName;

  /// Whether the server links a wording to a product for the whole
  /// household (it then sends `pantry_product_id` with every ingredient,
  /// also as `null`), and not one recipe to one batch as before.
  final bool byProduct;

  /// What the pantry has of the linked product, all batches together;
  /// `null` without a link and on a server before 2.104.
  final IngredientStock? stock;

  /// The heading of the group that begins with this ingredient, as the
  /// recipe service groups them; `null` within a group.
  final String? groupTitle;

  /// Whether somebody said what in the pantry this ingredient means. A
  /// product stays linked after its last batch is used up.
  bool get linked => (byProduct ? pantryProductId : pantryItemId) != null;

  /// What the link is called: the product, or the batch on an older server.
  String? get linkedName => byProduct ? pantryProductName : pantryItemName;

  /// The id the link is known by to the server this row came from.
  int? get linkedId => byProduct ? pantryProductId : pantryItemId;

  static RecipeIngredient? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final name = _text(row['name']);
    if (id is! int || name == null) return null;
    return RecipeIngredient(
      id: id,
      name: name,
      quantity: _text(row['quantity']),
      category: _text(row['category']) ?? recipeDefaultCategory,
      pantryItemId: row['pantry_item_id'] is int
          ? row['pantry_item_id'] as int
          : null,
      pantryItemName: _text(row['pantry_item_name']),
      pantryProductId: row['pantry_product_id'] is int
          ? row['pantry_product_id'] as int
          : null,
      pantryProductName: _text(row['pantry_product_name']),
      byProduct: row.containsKey('pantry_product_id'),
      stock: switch (row['pantry_stock_status']) {
        'in_stock' => IngredientStock.inStock,
        'out_of_stock' => IngredientStock.outOfStock,
        _ => null,
      },
      groupTitle: _text(row['group_title']),
    );
  }
}

/// A recipe as the server describes it, without its image.
class Recipe {
  const Recipe({
    required this.id,
    required this.title,
    this.notes,
    this.preparation,
    this.url,
    this.servings,
    this.mealTypes = recipeMealTypes,
    this.ingredients = const [],
    this.ownImage = false,
    this.serviceImage = false,
    this.source = 'native',
    this.serviceName,
    this.creatorName,
    this.updatedAt,
    this.nutrition = const {},
    this.cookability,
  });

  final int id;
  final String title;
  final String? notes;

  /// How the dish is made, one step per line. Since v2.101.0 the steps of
  /// a mirrored recipe stand here and no longer in its notes; an older
  /// server names none.
  final String? preparation;

  /// Where it comes from on the web.
  final String? url;
  final int? servings;

  /// Of [recipeMealTypes].
  final List<String> mealTypes;
  final List<RecipeIngredient> ingredients;

  /// Whether the server links the ingredients to products of the pantry,
  /// for the whole household, and not to batches for this recipe alone.
  bool get linksByProduct => ingredients.any((i) => i.byProduct);

  /// The ingredients nobody linked yet, as the choice offers them. Where
  /// a link holds for a wording, each wording stands once, by its first
  /// ingredient: two fields for the same question would let the last one
  /// saved win without a word.
  List<RecipeIngredient> get unlinked {
    final seen = <String>{};
    return [
      for (final ingredient in ingredients)
        if (!ingredient.linked &&
            (!linksByProduct || seen.add(ingredientMatchKey(ingredient.name))))
          ingredient,
    ];
  }

  /// Whether the household gave it an image (`GET /recipes/:id/image`).
  final bool ownImage;

  /// Whether the recipe service has one (`…/provider-thumbnail`).
  final bool serviceImage;

  /// `native`, or the recipe service it is mirrored from.
  final String source;

  /// The name of the account at the service.
  final String? serviceName;
  final String? creatorName;

  /// Tells one image of the recipe from another.
  final String? updatedAt;

  /// The values for one portion, by their name in [nutrients]. One left
  /// out was not given; 0 was.
  final Map<String, num> nutrition;

  /// How far the pantry reaches; `null` where the server does not say.
  final Cookability? cookability;

  /// Mirrored from a recipe service: changed there, not here.
  bool get mirrored => source != 'native';

  bool get hasImage => mirrored ? serviceImage : ownImage;

  static Recipe? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    if (id is! int) return null;
    final servings = row['servings'];
    final types = row['meal_types'];
    final ingredients = row['ingredients'];
    return Recipe(
      id: id,
      title: _text(row['title']) ?? '',
      notes: _text(row['notes']),
      preparation: _text(row['preparation']),
      url: _text(row['recipe_url']),
      servings: servings is num && servings > 0 ? servings.round() : null,
      mealTypes: types is List
          ? [
              for (final type in recipeMealTypes)
                if (types.contains(type)) type,
            ]
          : recipeMealTypes,
      ingredients: [
        if (ingredients is List)
          for (final ingredient in ingredients)
            ?RecipeIngredient.of(ingredient),
      ],
      ownImage: row['has_own_image'] == true,
      serviceImage:
          row['provider_has_image'] == true || row['provider_has_image'] == 1,
      source: _text(row['source']) ?? 'native',
      serviceName: _text(row['provider_account_name']),
      creatorName: _text(row['creator_name']),
      updatedAt: _text(row['updated_at']),
      nutrition: {
        for (final key in nutrients)
          if (row['nutrition_$key'] case final num value) key: value,
      },
      cookability: Cookability.of(row['cookability']),
    );
  }
}

/// How the rows of the area are told apart.
String? recipeRowId(Map<String, dynamic> row) =>
    row['id'] is int ? 'recipe:${row['id']}' : null;

/// The rows the device keeps from the answer of `GET /recipes`.
List<Map<String, dynamic>> recipeRows(Object? answer) {
  final data = answer is Map ? answer['data'] : null;
  return [
    if (data is List)
      for (final row in data)
        if (row is Map<String, dynamic>) row,
  ];
}

/// The recipes the device holds, by title as the web app sorts them.
List<Recipe> recipesOf(List<Map<String, dynamic>> rows) =>
    [for (final row in rows) ?Recipe.of(row)]..sort((a, b) {
      final byTitle = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      return byTitle != 0 ? byTitle : a.id.compareTo(b.id);
    });

/// Reads all recipes with their ingredients.
Future<List<Map<String, dynamic>>> readRecipeRows(ApiClient api) async =>
    recipeRows(await api.get('/recipes'));

/// What the form of a recipe sends. [image] is a data URL; it goes along
/// only where [imageChanged], and `null` then takes the image away.
/// [preparation] goes along only where there is one or where the form
/// emptied it ([preparationChanged]): a server that gets none keeps what it
/// has, and an older one does not know the field. So do the values of
/// [nutrition]: one left out stays, `null` empties it.
typedef RecipeDraft = ({
  String title,
  String? notes,
  String? preparation,
  bool preparationChanged,
  String? url,
  int? servings,
  List<String> mealTypes,
  List<({String name, String? quantity, String category})> ingredients,
  String? image,
  bool imageChanged,
  Map<String, num?> nutrition,
});

/// A recipe a web page offers, as `POST /recipes/from-url` reads it.
/// Nothing is saved with it.
typedef RecipeImport = ({
  String title,
  String? preparation,
  String? url,
  List<({String name, String? quantity, String category})> ingredients,

  /// A data URL.
  String? image,

  /// The page holds more than could be taken over.
  bool truncated,

  /// The title of a recipe with the same link the household has already.
  String? duplicate,
});

/// Why a web page gave no recipe.
enum RecipeImportFailure {
  offline,
  unanswered,
  temporary,
  signedOut,
  readOnly,
  noAccess,

  /// The address is none.
  invalidUrl,

  /// A private network, which the server does not fetch from.
  blocked,
  noRecipe,
  notHtml,
  tooLarge,

  /// The page answered with an error ([RecipeImportException.status]).
  httpStatus,
  timeout,
  unreachable,

  /// More pages than the server fetches in ten minutes.
  tooMany,
  refused,
}

class RecipeImportException implements Exception {
  const RecipeImportException(this.failure, {this.status});

  final RecipeImportFailure failure;

  /// With [RecipeImportFailure.httpStatus]: what the page answered.
  final int? status;

  @override
  String toString() => 'RecipeImportException($failure, $status)';
}

/// The server names what is wrong with the page also in its 5xx answers.
RecipeImportFailure recipeImportFailureOf(ApiException error) =>
    switch (error.reason) {
      'recipes_import_url_invalid' => RecipeImportFailure.invalidUrl,
      'recipes_import_blocked' => RecipeImportFailure.blocked,
      'recipes_import_no_recipe' => RecipeImportFailure.noRecipe,
      'recipes_import_not_html' => RecipeImportFailure.notHtml,
      'recipes_import_too_large' => RecipeImportFailure.tooLarge,
      'recipes_import_http_status' => RecipeImportFailure.httpStatus,
      'recipes_import_timeout' => RecipeImportFailure.timeout,
      'recipes_import_unreachable' => RecipeImportFailure.unreachable,
      _ =>
        error.kind == ApiErrorKind.rateLimited
            ? RecipeImportFailure.tooMany
            : switch (recipeFailureOf(error)) {
                RecipeFailure.offline => RecipeImportFailure.offline,
                RecipeFailure.unanswered => RecipeImportFailure.unanswered,
                RecipeFailure.temporary => RecipeImportFailure.temporary,
                RecipeFailure.signedOut => RecipeImportFailure.signedOut,
                RecipeFailure.readOnly => RecipeImportFailure.readOnly,
                RecipeFailure.noAccess => RecipeImportFailure.noAccess,
                RecipeFailure.invalid => RecipeImportFailure.invalidUrl,
                _ => RecipeImportFailure.refused,
              },
    };

/// How long a page may take: the server itself waits for up to five
/// redirects and the picture.
const _importTime = Duration(seconds: 60);

/// Why a recipe was not written.
enum RecipeFailure {
  /// No connection came about. Nothing was sent.
  offline,

  /// The request was sent and no answer came back.
  unanswered,

  /// The server cannot right now.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read the kitchen, not write it.
  readOnly,

  /// The account may not read it at all, or not any more.
  noAccess,

  /// The recipe is gone.
  gone,

  /// Mirrored from a recipe service: changed there.
  mirrored,

  /// The shopping list: the account may not write it.
  noShopping,

  /// The shopping list is gone.
  listGone,

  /// The ingredients changed since the device read them.
  changed,

  /// The account may not write the pantry.
  noPantry,

  /// The ingredient is no longer in the recipe.
  ingredientGone,

  /// The chosen pantry row is gone.
  pantryRowGone,

  /// The server does not take what was entered.
  invalid,

  /// Refused for a reason the app does not know.
  refused,
}

RecipeFailure recipeFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? RecipeFailure.unanswered
          : RecipeFailure.offline;
    case ApiErrorKind.protocol:
      return RecipeFailure.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      return RecipeFailure.temporary;
    case ApiErrorKind.unauthorized:
      return RecipeFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => RecipeFailure.readOnly,
        'module_access_denied' => RecipeFailure.noAccess,
        'recipe_mirrored' => RecipeFailure.mirrored,
        'cross_module_access' => RecipeFailure.noShopping,
        _ => RecipeFailure.refused,
      };
    case ApiErrorKind.notFound:
      return switch (error.reason) {
        'shopping_list_not_found' => RecipeFailure.listGone,
        'recipes_ingredient_not_found' => RecipeFailure.ingredientGone,
        'recipes_selected_pantry_item_not_found' => RecipeFailure.pantryRowGone,
        _ => RecipeFailure.gone,
      };
    case ApiErrorKind.rejected:
      if (error.reason == 'recipes_ingredients_changed') {
        return RecipeFailure.changed;
      }
      return error.statusCode == 400
          ? RecipeFailure.invalid
          : RecipeFailure.refused;
  }
}

/// What putting the ingredients on the shopping list did: the items that
/// went on, and how many were there already, open.
typedef RecipeTransfer = ({
  RecipeFailure? failure,
  List<int> added,
  int skipped,

  /// Left out as usually at home; since Yuvomi 2.104.
  int usual,
});

/// What taking a cooked recipe out of the pantry did: the products it came
/// from ([done]), those that ran out before the amount was reached
/// ([short]), the linked ingredients whose amount or unit could not be
/// reckoned ([unclear]), and what the way back needs ([changes]).
typedef RecipeTake = ({
  RecipeFailure? failure,
  List<String> done,
  List<String> short,
  List<String> unclear,
  List<Map<String, dynamic>> changes,
});

/// Sets up, changes and deletes recipes, and puts their ingredients on a
/// shopping list. Only with a connection.
class RecipeWriter {
  RecipeWriter({
    required this.api,
    required this.store,
    required this.sessionEnded,
    required this.refreshRights,
  });

  final ApiClient api;
  final AreaStore store;
  final Future<void> Function() sessionEnded;
  final Future<void> Function() refreshRights;

  /// Sets up a recipe, or changes [recipe]. A change sends everything the
  /// form holds: what the server does not get, it empties (the notes, the
  /// ingredients). The image goes along only where it changed. Answers
  /// the recipe's id.
  Future<({RecipeFailure? failure, int? id})> save(
    RecipeDraft draft, {
    int? recipe,
  }) async {
    final body = {
      'title': draft.title,
      'notes': draft.notes,
      if (draft.preparation != null || draft.preparationChanged)
        'preparation': draft.preparation,
      'recipe_url': draft.url,
      'servings': draft.servings,
      'meal_types': draft.mealTypes,
      'ingredients': [
        for (final ingredient in draft.ingredients)
          {
            'name': ingredient.name,
            'quantity': ingredient.quantity,
            'category': ingredient.category,
          },
      ],
      if (draft.imageChanged) 'image_data': draft.image,
      for (final MapEntry(:key, :value) in draft.nutrition.entries)
        'nutrition_$key': value,
    };
    Object? answer;
    final failure = await _write(() async {
      answer = recipe == null
          ? await api.post(
              '/recipes',
              body: body,
              idempotencyKey: const Uuid().v4(),
            )
          : await api.put('/recipes/$recipe', body: body);
    });
    final data = answer is Map ? (answer as Map)['data'] : null;
    final id = data is Map && data['id'] is int ? data['id'] as int : recipe;
    return (failure: failure, id: failure == null ? id : null);
  }

  /// Reads the recipe of the web page [url], for the form to show. Since
  /// Yuvomi 2.104. Throws a [RecipeImportException].
  Future<RecipeImport> readPage(String url) async {
    final Object? answer;
    try {
      answer = await api.post(
        '/recipes/from-url',
        body: {'url': url},
        within: _importTime,
      );
    } on ApiException catch (error) {
      final failure = recipeImportFailureOf(error);
      switch (failure) {
        case RecipeImportFailure.signedOut:
          await sessionEnded();
        case RecipeImportFailure.readOnly || RecipeImportFailure.noAccess:
          await refreshRights();
        default:
          break;
      }
      final status = error.params?['status'];
      throw RecipeImportException(
        failure,
        status: status is int ? status : null,
      );
    }
    final data = answer is Map ? answer['data'] : null;
    if (data is! Map) {
      throw const RecipeImportException(RecipeImportFailure.unanswered);
    }
    final ingredients = data['ingredients'];
    final truncated = data['truncated'];
    final duplicate = data['duplicate'];
    return (
      title: _text(data['title']) ?? '',
      preparation: _text(data['preparation']),
      url: _text(data['recipe_url']),
      ingredients: [
        if (ingredients is List)
          for (final row in ingredients)
            if (row is Map)
              if (_text(row['name']) case final name?)
                (
                  name: name,
                  quantity: _text(row['quantity']),
                  category: _text(row['category']) ?? recipeDefaultCategory,
                ),
      ],
      image: _text(data['image_data']),
      truncated: truncated is List && truncated.isNotEmpty,
      duplicate: duplicate is Map ? _text(duplicate['title']) : null,
    );
  }

  /// Deletes [recipe].
  Future<RecipeFailure?> delete(int recipe) =>
      _write(() => api.delete('/recipes/$recipe'));

  /// Puts the ingredients of [recipe] on the list [list] (its id at the
  /// server). [quantities], one per ingredient in their order, replace
  /// what the recipe says, for other servings; the server then checks
  /// that the ingredients are still those the device knows.
  Future<RecipeTransfer> toShoppingList(
    Recipe recipe,
    int list, {
    List<String?>? quantities,
  }) async {
    Object? answer;
    final failure = await _write(() async {
      answer = await api.post(
        '/recipes/${recipe.id}/to-shopping-list',
        body: {
          'listId': list,
          if (quantities != null) ...{
            'quantities': quantities,
            'ingredientIds': [for (final i in recipe.ingredients) i.id],
          },
        },
      );
    }, reread: false);
    final data = answer is Map ? (answer as Map)['data'] : null;
    final added = data is Map ? data['added_ids'] : null;
    return (
      failure: failure,
      added: [
        if (added is List)
          for (final id in added)
            if (id is int) id,
      ],
      skipped: data is Map && data['skipped'] is int
          ? data['skipped'] as int
          : 0,
      usual: data is Map && data['usual_skipped'] is int
          ? data['usual_skipped'] as int
          : 0,
    );
  }

  /// Takes the linked ingredients of [recipe] out of the pantry, as cooked.
  /// [quantities], one per ingredient, stand for other servings; `null` in
  /// it leaves an ingredient out. [key] names the try: sent again after an
  /// answer that got lost, the server books it once. The recipes are read
  /// again: what is left decides which of them can be cooked.
  Future<RecipeTake> takeFromPantry(
    Recipe recipe, {
    List<String?>? quantities,
    required String key,
  }) async {
    Object? answer;
    final failure = await _write(() async {
      answer = await api.post(
        '/recipes/${recipe.id}/take-from-pantry',
        body: {
          if (quantities != null) ...{
            'quantities': quantities,
            'ingredientIds': [for (final i in recipe.ingredients) i.id],
          },
        },
        idempotencyKey: key,
      );
    });
    final data = switch (answer) {
      {'data': final Map<String, dynamic> data} => data,
      _ => const <String, dynamic>{},
    };
    List<Map<String, dynamic>> rows(String field) => [
      if (data[field] case final List list)
        for (final row in list)
          if (row is Map<String, dynamic>) row,
    ];
    final taken = rows('taken');
    String product(Map<String, dynamic> row) =>
        '${row['pantry_product_name'] ?? row['name'] ?? ''}';
    return (
      // Here the other module is the pantry.
      failure: failure == RecipeFailure.noShopping
          ? RecipeFailure.noPantry
          : failure,
      done: {
        for (final row in taken)
          if (row['short'] != true &&
              row['quantity_taken'] is num &&
              (row['quantity_taken'] as num) > 0)
            product(row),
      }.toList(),
      short: {
        for (final row in taken)
          if (row['short'] == true) product(row),
      }.toList(),
      unclear: {
        for (final row in rows('skipped'))
          if (row['reason'] != 'not_matched') '${row['name'] ?? ''}',
      }.toList(),
      changes: rows('changes'),
    );
  }

  /// Puts back what [takeFromPantry] took: its `changes`.
  Future<RecipeFailure?> undoTake(List<Map<String, dynamic>> changes) async {
    final failure = await _write(
      () => api.post('/pantry/take/undo', body: {'changes': changes}),
    );
    return failure == RecipeFailure.noShopping
        ? RecipeFailure.noPantry
        : failure;
  }

  /// Says what in the pantry the ingredient [name] of [recipe] means:
  /// the product [id] where the server links products ([byProduct]), else
  /// the batch [id]; `null` takes the link away. Only the account that may
  /// write the pantry may.
  ///
  /// An older server does not know `pantryProductId`: it would read "no
  /// batch" and take the link away, so the field goes only to a server that
  /// names products itself.
  Future<RecipeFailure?> link(
    int recipe,
    String name,
    int? id, {
    required bool byProduct,
  }) async {
    final failure = await _write(
      () => api.put(
        '/recipes/$recipe/ingredient-match',
        body: {
          'name': name,
          byProduct ? 'pantryProductId' : 'pantryItemId': id,
        },
      ),
    );
    // Here the other module is the pantry.
    return failure == RecipeFailure.noShopping
        ? RecipeFailure.noPantry
        : failure;
  }

  /// Takes the [items] a transfer put on the list off again.
  Future<RecipeFailure?> undoTransfer(List<int> items) => _write(
    () => api.post('/shopping/items/undo-transfer', body: {'ids': items}),
    reread: false,
  );

  /// Reads the recipes again, so that what was done shows at once. A read
  /// that fails leaves what the device held; the next sync tells.
  Future<void> reread() async {
    try {
      await store.replace(
        recipesArea,
        await readRecipeRows(api),
        idOf: recipeRowId,
      );
    } on ApiException {
      // Shown as it was until the next sync.
    }
  }

  Future<RecipeFailure?> _write(
    Future<void> Function() send, {
    bool reread = true,
  }) async {
    try {
      await send();
    } on ApiException catch (error) {
      final failure = recipeFailureOf(error);
      switch (failure) {
        case RecipeFailure.signedOut:
          await sessionEnded();
        case RecipeFailure.readOnly ||
            RecipeFailure.noAccess ||
            RecipeFailure.noShopping:
          await refreshRights();
        // Somebody else changed or deleted it: the device shows how it
        // stands now.
        case RecipeFailure.gone ||
            RecipeFailure.mirrored ||
            RecipeFailure.changed ||
            RecipeFailure.ingredientGone ||
            RecipeFailure.pantryRowGone:
          await this.reread();
        default:
          break;
      }
      return failure;
    }
    if (reread) await this.reread();
    return null;
  }
}
