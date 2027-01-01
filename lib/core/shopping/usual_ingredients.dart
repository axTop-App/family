import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../categories/category_admin.dart';

/// An ingredient the household usually has at home; taking the meal plan or
/// a recipe onto a list leaves it out (since Yuvomi 2.104).
typedef UsualIngredient = ({int id, String name});

/// The usual ingredients of the household, kept at the server alone. The
/// server knows one by its name, case and spaces aside.
class UsualIngredients {
  UsualIngredients(this._ref);

  final Ref _ref;

  Future<List<UsualIngredient>> read() async {
    final answer = await _call((api) => api.get('/shopping/usual-ingredients'));
    final data = answer is Map ? answer['data'] : null;
    return _sorted([
      if (data is List)
        for (final row in data) ?_of(row),
    ]);
  }

  /// Adds [name]; one that is there already is the answer then.
  Future<UsualIngredient> add(String name) async {
    final answer = await _call(
      (api) => api.post('/shopping/usual-ingredients', body: {'name': name}),
    );
    final row = _of(answer is Map ? answer['data'] : null);
    if (row == null) throw const CategoryException(CategoryFailure.refused);
    return row;
  }

  Future<void> remove(int id) => removeCategory(
    () async => _call((api) => api.delete('/shopping/usual-ingredients/$id')),
  );

  static UsualIngredient? _of(Object? row) => switch (row) {
    {'id': final int id, 'name': final String name} => (id: id, name: name),
    _ => null,
  };

  Future<dynamic> _call(Future<dynamic> Function(ApiClient api) send) =>
      callCategoryApi(
        _ref,
        send,
        goneReason: 'shopping_usual_ingredient_not_found',
      );
}

List<UsualIngredient> _sorted(List<UsualIngredient> rows) => rows
  ..sort((a, b) {
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return byName != 0 ? byName : a.id.compareTo(b.id);
  });

final usualIngredientsProvider = Provider<UsualIngredients>(
  UsualIngredients.new,
);

/// The list as the server holds it, read when its page opens.
class UsualIngredientList extends AsyncNotifier<List<UsualIngredient>> {
  @override
  Future<List<UsualIngredient>> build() =>
      ref.read(usualIngredientsProvider).read();

  Future<void> add(String name) async {
    final row = await ref.read(usualIngredientsProvider).add(name);
    final held = state.value;
    // Not read yet: the next answer has it.
    if (held == null) {
      ref.invalidateSelf();
      return;
    }
    if (held.any((other) => other.id == row.id)) return;
    state = AsyncData(_sorted([...held, row]));
  }

  Future<void> remove(int id) async {
    await ref.read(usualIngredientsProvider).remove(id);
    state = AsyncData([
      for (final row in state.value ?? const <UsualIngredient>[])
        if (row.id != id) row,
    ]);
  }
}

final usualIngredientListProvider =
    AsyncNotifierProvider.autoDispose<
      UsualIngredientList,
      List<UsualIngredient>
    >(UsualIngredientList.new);
