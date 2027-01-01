import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/server_version.dart';
import '../areas/area_store.dart';
import '../calendar/event_reminders.dart' show remindAtStamp;
import 'meal_reminder.dart';
import 'meal_time.dart';
import 'meals.dart';
import 'random_plan.dart';

/// Why planning, changing or deleting a meal did not go through.
enum MealFailure {
  /// No connection; nothing was sent.
  offline,

  /// Sent, but no answer came; it may have gone through.
  unanswered,

  /// The server could not do it just now.
  temporary,

  /// The device is signed out.
  signedOut,

  /// The account may read the meal plan but not change it.
  readOnly,

  /// The account may not read it at all, or not any more.
  noAccess,

  /// The shopping list: the account may not write it.
  noShopping,

  /// The meal is gone.
  gone,

  /// The shopping list is gone.
  listGone,

  /// The recipe chosen is gone.
  recipeGone,

  /// The weekly series has a meal on the day this one was moved to.
  dayTaken,

  /// The server does not take what was entered.
  invalid,

  /// More ingredients at once than one undo can take back
  /// ([kitchenHandoverLimit]); nothing was written.
  tooLarge,

  /// Refused for a reason the app does not know.
  refused,
}

/// The most ingredients one handover to a shopping list takes, so that
/// its undo fits into one request: `MAX_SHOPPING_ITEMS` of the server
/// (`server/services/kitchen-handover.js`), which also sends it as
/// `params.limit`.
const kitchenHandoverLimit = 1000;

MealFailure mealFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? MealFailure.unanswered
          : MealFailure.offline;
    case ApiErrorKind.protocol:
      return MealFailure.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      return MealFailure.temporary;
    case ApiErrorKind.unauthorized:
      return MealFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => MealFailure.readOnly,
        'module_access_denied' => MealFailure.noAccess,
        'cross_module_access' => MealFailure.noShopping,
        _ => MealFailure.refused,
      };
    case ApiErrorKind.notFound:
      // The server tells the two apart only in its message.
      return (error.message ?? '').startsWith('Shopping list')
          ? MealFailure.listGone
          : MealFailure.gone;
    case ApiErrorKind.rejected:
      if (error.reason == 'meals_selected_recipe_not_found') {
        return MealFailure.recipeGone;
      }
      if (error.reason == 'meals_series_day_taken') {
        return MealFailure.dayTaken;
      }
      if (error.reason == 'kitchen_transfer_too_large') {
        return MealFailure.tooLarge;
      }
      return error.statusCode == 400
          ? MealFailure.invalid
          : MealFailure.refused;
  }
}

/// Which meals of a weekly series a change or a deletion means.
enum MealScope {
  /// Only this date.
  single,

  /// This date and all after it (deleting only).
  future,

  /// Every week.
  series,
}

/// An ingredient as the form holds it; [id] where the meal has it already.
typedef MealIngredientDraft = ({
  int? id,
  String name,
  String? quantity,
  String category,
});

/// What the form holds.
typedef MealDraft = ({
  String date,
  String type,
  String title,
  String? notes,
  String? url,
  int? recipeId,
  int? cookId,
  List<MealIngredientDraft> ingredients,
  bool repeatWeekly,
  String? repeatUntil,
});

/// What taking the meal plan of some days onto a list fails with. The
/// route sits with the shopping list and asks for the meal plan besides,
/// so its reasons mean the other way round from a meal's: a refusal of the
/// module is the list's, a refusal across modules the meal plan's.
MealFailure mealImportFailureOf(ApiException error) {
  if (error.kind == ApiErrorKind.forbidden) {
    return switch (error.reason) {
      'cross_module_access' => MealFailure.readOnly,
      'module_read_only' || 'module_access_denied' => MealFailure.noShopping,
      _ => MealFailure.refused,
    };
  }
  if (error.kind == ApiErrorKind.notFound) return MealFailure.listGone;
  return mealFailureOf(error);
}

/// What the ingredients of the meals of some days would do on a list:
/// [transferred] ingredients of [meals] meals, of which [added] come on new
/// and [skipped] are there already. [usual] names stay at home, and
/// [items] says of each name what would become of it; servers before 2.104
/// tell neither.
typedef MealPlanPreview = ({
  MealFailure? failure,
  int transferred,
  int added,
  int raised,
  int skipped,
  int usual,
  int meals,
  List<MealPlanItem> items,
});

/// One name of the meals: [listed] where it is on the list already and
/// nothing would change there, [usual] where the household has it at home.
typedef MealPlanItem = ({
  String name,
  String? quantity,
  bool listed,
  bool usual,
});

/// An item that was on the list already and got a meal's amount added, with
/// its amount before and after. Since Yuvomi 2.104; an older server leaves
/// such an item as it is and counts it as skipped.
typedef RaisedItem = ({int id, String? before, String after});

/// What putting ingredients on a shopping list did: the items that went
/// on, those whose amount went up, the ingredients marked, and how many
/// were there already, open. [usual] names were left out, as usually at
/// home.
typedef MealTransfer = ({
  MealFailure? failure,
  List<int> added,
  List<RaisedItem> raised,
  List<int> ingredients,
  int transferred,
  int skipped,
  int usual,
});

Map<String, dynamic> _ingredient(MealIngredientDraft ingredient) => {
  'name': ingredient.name,
  'quantity': ingredient.quantity,
  'category': ingredient.category,
};

List<RaisedItem> _raised(Object? list) => [
  if (list is List)
    for (final item in list)
      if (item case {'id': final int id, 'after': final String after})
        (
          id: id,
          before: switch (item['before']) {
            final String before => before,
            _ => null,
          },
          after: after,
        ),
];

List<MealPlanItem> _planItems(Object? list) => [
  if (list is List)
    for (final item in list)
      if (item case {
        'name': final String name,
        'outcome': final String outcome,
      })
        (
          name: name,
          quantity: switch (item['quantity']) {
            final String quantity => quantity,
            _ => null,
          },
          listed: outcome == 'skipped',
          usual: item['usual'] == true,
        ),
];

/// Sent only where something was chosen: older servers know neither.
Map<String, dynamic> _choice(
  Iterable<String> exclude,
  Iterable<String> include,
) => {
  if (exclude.isNotEmpty) 'exclude': [...exclude],
  if (include.isNotEmpty) 'include': [...include],
};

List<int> _ids(Object? list) => [
  if (list is List)
    for (final id in list)
      if (id is int) id,
];

/// Plans, changes and deletes meals and puts their ingredients on a
/// shopping list. Only with a connection.
class MealWriter {
  MealWriter({
    required this.api,
    required this.store,
    required this.sessionEnded,
    required this.refreshRights,
  });

  final ApiClient api;
  final AreaStore store;
  final Future<void> Function() sessionEnded;
  final Future<void> Function() refreshRights;

  /// Plans a meal, or changes [meal].
  ///
  /// For a whole series ([scope] [MealScope.series]) the server takes the
  /// ingredients and the end of the series; the cook goes along only where
  /// [cookChanged]. For one date the ingredients go one by one: changed
  /// ones with `PATCH`, new ones with `POST`, removed ones with `DELETE`.
  /// [ingredientsChanged] says whether the form's ingredients are other
  /// than the meal's; untouched, they are not sent, so that a meal from a
  /// recipe keeps reading the recipe's.
  ///
  /// [times] is `null` where the server knows no times of meals. For a
  /// series only the one changed goes along: sent, it reaches every week.
  Future<({MealFailure? failure, int? id})> save(
    MealDraft draft, {
    Meal? meal,
    MealScope scope = MealScope.single,
    bool cookChanged = true,
    bool ingredientsChanged = true,
    MealTimes? times,
  }) async {
    final timeBody = times == null
        ? const <String, Object?>{}
        : {'start_time': times.start, 'duration_minutes': times.minutes};
    final content = {
      'meal_type': draft.type,
      'title': draft.title,
      'notes': draft.notes,
      'recipe_url': draft.url,
      'recipe_id': draft.recipeId,
    };
    final ingredients = [
      for (final ingredient in draft.ingredients)
        if (ingredient.name.trim().isNotEmpty) ingredient,
    ];
    Object? answer;
    final failure = await _write(() async {
      if (meal == null) {
        answer = await api.post(
          '/meals',
          body: {
            ...content,
            ...timeBody,
            'date': draft.date,
            'cook_user_id': draft.cookId,
            'ingredients': [for (final i in ingredients) _ingredient(i)],
            'repeat_weekly': draft.repeatWeekly,
            if (draft.repeatWeekly) 'repeat_until': draft.repeatUntil ?? '',
          },
          idempotencyKey: const Uuid().v4(),
        );
      } else if (scope == MealScope.series) {
        answer = await api.put(
          '/meals/${meal.id}',
          query: {'scope': 'series'},
          body: {
            ...content,
            if (cookChanged) 'cook_user_id': draft.cookId,
            if (times != null && times.start != meal.seriesTimes.start)
              'start_time': times.start,
            if (times != null && times.minutes != meal.seriesTimes.minutes)
              'duration_minutes': times.minutes,
            'repeat_until': draft.repeatUntil ?? '',
            if (ingredientsChanged)
              'ingredients': [for (final i in ingredients) _ingredient(i)],
          },
        );
      } else {
        answer = await api.put(
          '/meals/${meal.id}',
          query: {'scope': 'single'},
          body: {
            ...content,
            ...timeBody,
            'date': draft.date,
            'cook_user_id': draft.cookId,
          },
        );
        if (!ingredientsChanged) return;
        final kept = {for (final i in ingredients) ?i.id};
        for (final old in meal.ingredients) {
          if (!kept.contains(old.id)) {
            await api.delete('/meals/ingredients/${old.id}');
          }
        }
        for (final ingredient in ingredients) {
          final id = ingredient.id;
          if (id == null) {
            await api.post(
              '/meals/${meal.id}/ingredients',
              body: _ingredient(ingredient),
            );
            continue;
          }
          final old = meal.ingredients.where((i) => i.id == id).firstOrNull;
          if (old == null ||
              old.name != ingredient.name ||
              old.quantity != ingredient.quantity ||
              old.category != ingredient.category) {
            await api.patch(
              '/meals/ingredients/$id',
              body: _ingredient(ingredient),
            );
          }
        }
      }
    });
    final data = answer is Map ? (answer as Map)['data'] : null;
    final id = data is Map && data['id'] is int ? data['id'] as int : meal?.id;
    return (failure: failure, id: failure == null ? id : null);
  }

  /// Whether the server keeps times of meals and reminds of them (since
  /// v2.104.0). An older one takes neither.
  Future<bool> offersTimes() => serverAtLeast(api, 2, 104);

  static Map<String, Object> _reminderOf(int meal) => {
    'entity_type': 'meal',
    'entity_id': meal,
  };

  /// The signed-in person's reminder of the meal [meal]; `null` where there
  /// is none. Throws an [ApiException] where the server cannot be asked.
  Future<MealReminder?> readReminder(int meal) async =>
      MealReminder.of(await api.get('/reminders', query: _reminderOf(meal)));

  /// Sets the reminder of the meal [meal] to [wanted], or takes it away.
  ///
  /// Writes only what differs from [stored]: each write is a new reminder,
  /// and one that went out would go out again. A meal moved by [movedDays]
  /// took its reminder along at the server, by the same days.
  Future<MealFailure?> saveReminder(
    int meal, {
    required MealReminder? stored,
    required MealReminder? wanted,
    int movedDays = 0,
    String? zone,
  }) async {
    if (wanted == null) {
      return stored == null
          ? null
          : _write(() => api.delete('/reminders', query: _reminderOf(meal)));
    }
    if (stored != null && stored.movedBy(movedDays, zone).sameAs(wanted)) {
      return null;
    }
    return _write(
      () => api.post(
        '/reminders',
        body: {
          ..._reminderOf(meal),
          'remind_at': remindAtStamp(wanted.at),
          'note': wanted.note,
        },
      ),
    );
  }

  /// Plans the meals of [assignments] at once, as "Plan zufällig füllen"
  /// does; where [replace], what was planned at those meals goes. Gives
  /// how many were planned.
  Future<({MealFailure? failure, int planned})> applyPlan(
    List<RandomAssignment> assignments, {
    required bool replace,
  }) async {
    Object? answer;
    final failure = await _write(
      () async => answer = await api.post(
        '/meals/apply-plan',
        body: {
          'assignments': [for (final a in assignments) randomAssignmentBody(a)],
          'replace_existing': replace,
        },
        // Sent again after a lost answer, the week is not filled twice.
        idempotencyKey: const Uuid().v4(),
      ),
    );
    final data = answer is Map ? (answer as Map)['data'] : null;
    return (
      failure: failure,
      planned: data is List ? data.length : assignments.length,
    );
  }

  /// Deletes [meal]; of a series, as [scope] says.
  Future<MealFailure?> delete(Meal meal, MealScope scope) => _write(
    () => api.delete('/meals/${meal.id}', query: {'scope': scope.name}),
  );

  /// Puts the ingredients of [meal] (of its recipe, where it has none of
  /// its own) on the list [list] that are not on one yet.
  Future<MealTransfer> toShoppingList(int meal, int list) => _transfer(
    () => api.post('/meals/$meal/to-shopping-list', body: {'listId': list}),
  );

  /// Puts the ingredients of the week with [day] in it on the list [list]
  /// that are not on one yet.
  Future<MealTransfer> weekToShoppingList(String day, int list) => _transfer(
    () => api.post(
      '/meals/week-to-shopping-list',
      body: {'listId': list, 'week': day},
    ),
  );

  /// What [importMealPlan] would put on the list [list]: the meals from
  /// [from] to [to] (`YYYY-MM-DD`), counted at the server, nothing written.
  /// The names in [exclude] stay off, those in [include] go along although
  /// they are usually at home.
  Future<MealPlanPreview> previewMealPlan(
    int list,
    String from,
    String to, {
    Iterable<String> exclude = const [],
    Iterable<String> include = const [],
  }) async {
    Object? answer;
    final failure = await _write(
      () async => answer = await api.post(
        '/shopping/$list/import-meal-plan',
        body: {
          'from': from,
          'to': to,
          'preview': true,
          ..._choice(exclude, include),
        },
      ),
      failureOf: mealImportFailureOf,
      readAgain: false,
    );
    final data = answer is Map ? (answer as Map)['data'] : null;
    int count(String key) =>
        data is Map && data[key] is int ? data[key] as int : 0;
    return (
      failure: failure,
      transferred: count('transferred'),
      added: count('added'),
      raised: count('updated'),
      skipped: count('skipped'),
      usual: count('usual_skipped'),
      meals: count('meals'),
      items: _planItems(data is Map ? data['items'] : null),
    );
  }

  /// Puts the ingredients of the meals from [from] to [to] on the list
  /// [list] that are not on one yet, as the web app does from a list.
  /// [exclude] and [include] as in [previewMealPlan].
  Future<MealTransfer> importMealPlan(
    int list,
    String from,
    String to, {
    Iterable<String> exclude = const [],
    Iterable<String> include = const [],
  }) => _transfer(
    () => api.post(
      '/shopping/$list/import-meal-plan',
      body: {'from': from, 'to': to, ..._choice(exclude, include)},
    ),
    failureOf: mealImportFailureOf,
  );

  /// Takes what [transfer] put on the list off again and sets the amounts it
  /// raised back, except where somebody changed them since; the ingredients
  /// are no longer marked.
  Future<MealFailure?> undoTransfer(MealTransfer transfer) => _write(
    () => api.post(
      '/shopping/items/undo-transfer',
      body: {
        'ids': transfer.added,
        'ingredient_ids': transfer.ingredients,
        if (transfer.raised.isNotEmpty)
          'updated_items': [
            for (final item in transfer.raised)
              {'id': item.id, 'before': item.before, 'after': item.after},
          ],
      },
    ),
  );

  /// Earlier titles that begin with [query]; none where the server does
  /// not answer.
  Future<List<String>> suggestions(String query) async {
    if (query.trim().isEmpty) return const [];
    try {
      final answer = await api.get(
        '/meals/suggestions',
        query: {'q': query.trim()},
      );
      final data = answer is Map ? answer['data'] : null;
      return [
        if (data is List)
          for (final row in data)
            if (row is Map && row['title'] is String) row['title'] as String,
      ];
    } on ApiException {
      return const [];
    }
  }

  /// Reads the current week again, so that what was done shows at once. A
  /// read that fails leaves what the device held; the next sync tells.
  Future<void> reread() async {
    try {
      await store.replace(mealsArea, await readMealRows(api), idOf: mealRowId);
    } on ApiException {
      // Shown as it was until the next sync.
    }
  }

  Future<MealTransfer> _transfer(
    Future<dynamic> Function() send, {
    MealFailure Function(ApiException) failureOf = mealFailureOf,
  }) async {
    Object? answer;
    final failure = await _write(
      () async => answer = await send(),
      failureOf: failureOf,
    );
    final data = answer is Map ? (answer as Map)['data'] : null;
    int count(String key) =>
        data is Map && data[key] is int ? data[key] as int : 0;
    return (
      failure: failure,
      added: _ids(data is Map ? data['added_ids'] : null),
      raised: _raised(data is Map ? data['updated_items'] : null),
      ingredients: _ids(data is Map ? data['ingredient_ids'] : null),
      transferred: count('transferred'),
      skipped: count('skipped'),
      usual: count('usual_skipped'),
    );
  }

  /// Sends; [readAgain] reads the week again afterwards, which a preview,
  /// writing nothing, does not need.
  Future<MealFailure?> _write(
    Future<void> Function() send, {
    MealFailure Function(ApiException) failureOf = mealFailureOf,
    bool readAgain = true,
  }) async {
    try {
      await send();
    } on ApiException catch (error) {
      final failure = failureOf(error);
      switch (failure) {
        case MealFailure.signedOut:
          await sessionEnded();
        case MealFailure.readOnly ||
            MealFailure.noAccess ||
            MealFailure.noShopping:
          await refreshRights();
        default:
          break;
      }
      // Somebody else changed or deleted it, or a part went through: the
      // device shows how the week stands now.
      if (readAgain &&
          failure != MealFailure.offline &&
          failure != MealFailure.signedOut) {
        await reread();
      }
      return failure;
    }
    if (readAgain) await reread();
    return null;
  }
}
