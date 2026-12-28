import 'package:material_ui/material_ui.dart';

import '../../core/shopping/shopping_category_admin.dart';
import '../categories/category_manager_screen.dart';
import 'shopping_list_screen.dart' show shoppingCategoryIcon;
import 'shopping_lists_screen.dart' show shoppingCategoriesProvider;

/// The household's categories of shopping: add, rename, order by
/// dragging, delete; the items of a deleted one go to the first one left.
class ShoppingCategoriesScreen extends StatelessWidget {
  const ShoppingCategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) => CategoryManagerScreen(
    admin: (ref) => ref.read(shoppingCategoryAdminProvider),
    categories: (ref, l) => [
      for (final c in ref.watch(shoppingCategoriesProvider).value ?? const [])
        ManagedCategory(
          key: '${c.id}',
          label: c.name,
          icon: shoppingCategoryIcon(c.icon),
        ),
    ],
    texts: (l) => ManagerTexts.categories(
      l,
      deleteDetail: l.shoppingCategoryDeleteDetail,
      notAllowed: l.shoppingCategoryNotAllowed,
    ),
  );
}
