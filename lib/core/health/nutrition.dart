import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'health.dart';
import 'health_failure.dart';

/// The eight nutrients of `/health/nutrition`, in the order of the web app.
const nutrients = [
  'energy_kcal',
  'fat_g',
  'saturated_fat_g',
  'carbs_g',
  'sugar_g',
  'protein_g',
  'salt_g',
  'fiber_g',
];

/// Something a person ate, as `/health/nutrition/entries` lists it.
class NutritionEntry {
  const NutritionEntry({
    required this.id,
    required this.userId,
    required this.title,
    required this.consumedAt,
    this.mealType,
    this.values = const {},
    this.note,
    this.visibility = 'private',
  });

  static NutritionEntry? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final userId = row['user_id'];
    final title = row['title'];
    final at = parseWallTime(row['consumed_at']);
    if (id is! int || userId is! int || title is! String || at == null) {
      return null;
    }
    final note = row['note'];
    return NutritionEntry(
      id: id,
      userId: userId,
      title: title,
      consumedAt: at,
      mealType: row['meal_type'] is String ? row['meal_type'] as String : null,
      values: {
        for (final key in nutrients)
          if (row[key] case final num value) key: value,
      },
      note: note is String && note.trim().isNotEmpty ? note : null,
      // The table names "family" `all`.
      visibility: row['visibility'] == 'all' ? 'all' : 'private',
    );
  }

  final int id;
  final int userId;
  final String title;

  /// Wall time of the household.
  final DateTime consumedAt;
  final String? mealType;

  /// The nutrients given; one left out was not given.
  final Map<String, num> values;
  final String? note;

  /// `private` or `all`.
  final String visibility;
}

/// The day of a person: the sums of what is visible and the target, which
/// only the person and a caregiver see (`null` without one).
class NutritionSummary {
  const NutritionSummary({
    required this.date,
    required this.totals,
    required this.entryCount,
    this.target,
  });

  static NutritionSummary? of(Object? data) {
    if (data is! Map) return null;
    final date = data['date'];
    if (date is! String) return null;
    final totals = data['totals'];
    return NutritionSummary(
      date: date,
      totals: {
        for (final key in nutrients)
          key: totals is Map && totals[key] is num ? totals[key] as num : 0,
      },
      entryCount: data['entryCount'] is int ? data['entryCount'] as int : 0,
      target: nutritionTargetOf(data['target']),
    );
  }

  final String date;
  final Map<String, num> totals;
  final int entryCount;
  final Map<String, num?>? target;
}

/// The eight values of a target; `null` for none.
Map<String, num?>? nutritionTargetOf(Object? target) {
  if (target is! Map) return null;
  return {
    for (final key in nutrients)
      key: target[key] is num ? target[key] as num : null,
  };
}

/// What the form of an entry sends.
class NutritionDraft {
  const NutritionDraft({
    required this.title,
    required this.consumedAt,
    this.mealType,
    this.values = const {},
    this.note = '',
    this.visibility,
  });

  final String title;
  final DateTime consumedAt;
  final String? mealType;
  final Map<String, num?> values;
  final String note;

  /// `private` or `all`; `null` leaves it to the default of the person.
  final String? visibility;

  /// What `POST` and `PATCH` take. A new entry leaves out what is empty; a
  /// changed one sends it as `null`, which clears it on the server.
  Map<String, Object?> body({required bool existing, int? forUser}) {
    final note = this.note.trim();
    final fields = <String, Object?>{
      'meal_type': mealType,
      for (final key in nutrients) key: values[key],
      'note': note.isEmpty ? null : note,
    };
    return {
      'title': title.trim(),
      'consumed_at': wallTimeText(consumedAt),
      for (final MapEntry(:key, :value) in fields.entries)
        if (value != null || existing) key: value,
      'visibility': ?visibility,
      if (!existing) 'user_id': ?forUser,
    };
  }
}

/// Thrown when the server did not do what was asked.
class NutritionException implements Exception {
  const NutritionException(this.failure);

  final HealthFailure failure;

  @override
  String toString() => 'NutritionException($failure)';
}

/// Reads and files what a person ate and their daily target. Only with a
/// connection: nothing of it is kept on the device.
class NutritionClient {
  NutritionClient({
    required this.api,
    required this.sessionEnded,
    required this.refreshRights,
  });

  final ApiClient api;
  final Future<void> Function() sessionEnded;
  final Future<void> Function() refreshRights;

  /// All entries of [userId] the account may see, the latest first, as
  /// the web app lists them.
  Future<List<NutritionEntry>> entries(int userId) => _call(() async {
    final answer = await api.get(
      '/health/nutrition/entries',
      query: {'user_id': '$userId'},
    );
    return [
      if (answer case {'data': final List rows})
        for (final row in rows) ?NutritionEntry.of(row),
    ];
  });

  /// The sums of [userId] today, by the household's clock on the server,
  /// and their target.
  Future<NutritionSummary?> summary(int userId) => _call(() async {
    final answer = await api.get(
      '/health/nutrition/summary',
      query: {'user_id': '$userId'},
    );
    return answer is Map ? NutritionSummary.of(answer['data']) : null;
  });

  /// Sets the target of [userId] (the account when `null`): all eight,
  /// as the server asks; all empty deletes it.
  Future<Map<String, num?>?> saveTarget(
    Map<String, num?> target, {
    int? forUser,
  }) => _call(() async {
    final answer = await api.put(
      '/health/nutrition/targets',
      body: {
        'user_id': ?forUser,
        for (final key in nutrients) key: target[key],
      },
    );
    return answer is Map && answer['data'] is Map
        ? nutritionTargetOf((answer['data'] as Map)['target'])
        : null;
  });

  /// Files [draft] for [forUser] (the account when `null`), or changes the
  /// entry [id].
  Future<void> save(NutritionDraft draft, {int? id, int? forUser}) =>
      _call(() async {
        if (id == null) {
          await api.post(
            '/health/nutrition/entries',
            body: draft.body(existing: false, forUser: forUser),
          );
        } else {
          await api.patch(
            '/health/nutrition/entries/$id',
            body: draft.body(existing: true),
          );
        }
      });

  /// Files [portions] of [recipe] as eaten by [forUser] (the account when
  /// `null`): the server reckons the values from those the recipe states
  /// for one portion, and copies them. Since Yuvomi 2.104.
  Future<void> ateRecipe(
    int recipe, {
    required num portions,
    required DateTime consumedAt,
    required String mealType,
    int? forUser,
  }) => _call(
    () => api.post(
      '/health/nutrition/entries/from-recipe',
      body: {
        'recipe_id': recipe,
        'portions': portions,
        'consumed_at': wallTimeText(consumedAt),
        'meal_type': mealType,
        'user_id': ?forUser,
      },
    ),
  );

  /// Deletes the entry [id]; one that is gone already counts as deleted.
  Future<void> delete(int id) async {
    try {
      await _call(() => api.delete('/health/nutrition/entries/$id'));
    } on NutritionException catch (e) {
      if (e.failure != HealthFailure.gone) rethrow;
    }
  }

  Future<T> _call<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiException catch (e) {
      final failure = healthFailureOf(e);
      switch (failure) {
        case HealthFailure.signedOut:
          await sessionEnded();
        case HealthFailure.readOnly || HealthFailure.noAccess:
          await refreshRights();
        default:
          break;
      }
      throw NutritionException(failure);
    }
  }
}
