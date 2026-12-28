import 'package:material_ui/material_ui.dart';

import '../../core/tasks/task_category_admin.dart';
import '../categories/category_manager_screen.dart';
import 'tasks_screen.dart' show taskCategoriesProvider, taskCategoryLabel;

/// The household's categories of tasks: add, rename, order by dragging,
/// delete what no task carries.
class TaskCategoriesScreen extends StatelessWidget {
  const TaskCategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) => CategoryManagerScreen(
    admin: (ref) => ref.read(taskCategoryAdminProvider),
    categories: (ref, l) => [
      for (final c in ref.watch(taskCategoriesProvider).value ?? const [])
        ManagedCategory(key: c.key, label: taskCategoryLabel(l, c.key, c.name)),
    ],
    texts: (l) => ManagerTexts.categories(
      l,
      deleteDetail: l.taskCategoryDeleteDetail,
      notAllowed: l.taskCategoryNotAllowed,
    ),
  );
}
