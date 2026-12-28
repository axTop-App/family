import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../categories/category_admin.dart';
import '../db/database.dart';
import '../providers.dart';

/// The failures of the categories of tasks are those of every area.
typedef TaskCategoryFailure = CategoryFailure;
typedef TaskCategoryException = CategoryException;

/// Puts the household's categories of tasks on the device, as the server
/// lists them; what the server no longer has goes.
Future<void> writeTaskCategories(AppDatabase db, List<dynamic> categories) {
  return db.transaction(() async {
    await db.delete(db.taskCategories).go();
    for (final c in categories.whereType<Map>()) {
      final key = c['key'];
      if (key is! String) continue;
      await db
          .into(db.taskCategories)
          .insert(
            TaskCategoriesCompanion.insert(
              key: key,
              name: Value(c['name'] as String?),
              labelKey: Value(c['label_key'] as String?),
              sortOrder: c['sort_order'] as int? ?? 0,
            ),
            mode: InsertMode.insertOrReplace,
          );
    }
  });
}

/// Adds, renames, orders and deletes the categories of tasks for the whole
/// household, as the web app's "Manage categories" does; at once, not
/// through the waiting changes. After each change the device holds the
/// categories as the server has them.
class TaskCategoryAdmin implements CategoryAdmin {
  TaskCategoryAdmin(this._ref);

  final Ref _ref;

  @override
  Future<void> refresh() async {
    final answer = await _call((api) => api.get('/tasks/categories'));
    final data = answer is Map ? answer['data'] : null;
    if (data is List) {
      await writeTaskCategories(_ref.read(databaseProvider), data);
    }
  }

  @override
  Future<void> add(String name) async {
    await _call((api) => api.post('/tasks/categories', body: {'name': name}));
    await refresh();
  }

  @override
  Future<void> rename(String key, String name) async {
    await _call(
      (api) => api.put(
        '/tasks/categories/${Uri.encodeComponent(key)}',
        body: {'name': name},
      ),
    );
    await refresh();
  }

  @override
  Future<void> reorder(List<String> keys) async {
    final answer = await _call(
      (api) => api.patch('/tasks/categories/reorder', body: {'order': keys}),
    );
    final data = answer is Map ? answer['data'] : null;
    if (data is List) {
      await writeTaskCategories(_ref.read(databaseProvider), data);
    } else {
      await refresh();
    }
  }

  /// Deletes a category no task carries.
  @override
  Future<void> remove(String key) async {
    await removeCategory(
      () async => _call(
        (api) => api.delete('/tasks/categories/${Uri.encodeComponent(key)}'),
      ),
    );
    await refresh();
  }

  Future<dynamic> _call(Future<dynamic> Function(ApiClient api) send) =>
      callCategoryApi(_ref, send, goneReason: 'tasks_category_not_found');
}

final taskCategoryAdminProvider = Provider<TaskCategoryAdmin>(
  TaskCategoryAdmin.new,
);
