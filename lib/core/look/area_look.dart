import 'package:material_ui/material_ui.dart';

import '../account/area_order.dart';
import '../reminders/reminder_origins.dart';

/// The icon of [area], wherever the app names it.
IconData areaIcon(WebArea area) => switch (area) {
  WebArea.dashboard => Icons.dashboard_outlined,
  WebArea.tasks => Icons.task_alt_outlined,
  WebArea.shopping => Icons.shopping_basket_outlined,
  WebArea.calendar => Icons.calendar_month_outlined,
  WebArea.meals => Icons.restaurant_outlined,
  WebArea.recipes => Icons.menu_book_outlined,
  WebArea.pantry => Icons.kitchen_outlined,
  WebArea.notes => Icons.sticky_note_2_outlined,
  WebArea.documents => Icons.folder_open_outlined,
  WebArea.inventory => Icons.inventory_2_outlined,
  WebArea.budget => Icons.account_balance_wallet_outlined,
  WebArea.contacts => Icons.contacts_outlined,
  WebArea.birthdays => Icons.cake_outlined,
  WebArea.housekeeping => Icons.cleaning_services_outlined,
  WebArea.waste => Icons.delete_outline,
  WebArea.rewards => Icons.emoji_events_outlined,
  WebArea.health => Icons.favorite_border,
  WebArea.schedule => Icons.work_history_outlined,
  WebArea.settings => Icons.settings_outlined,
};

/// The icon of the kitchen, which stands for its four areas.
const kitchenIcon = Icons.soup_kitchen_outlined;

/// What areas of a kind have in common: one colour. The kinds and their
/// colours are the web app's, so that an area looks the same in both.
enum AreaKind {
  overview(Color(0xFF6C3AED), Color(0xFFA78BFA)),
  time(Color(0xFF00668F), Color(0xFF4CB8F0)),
  work(Color(0xFF157F3D), Color(0xFF4ADE80)),
  kitchen(Color(0xFFC2410C), Color(0xFFFB923C)),
  money(Color(0xFF0F766E), Color(0xFF2DD4BF)),
  people(Color(0xFFCE2A63), Color(0xFFFB7185)),
  health(Color(0xFF9E1E88), Color(0xFFDB60CB)),
  records(Color(0xFF42587E), Color(0xFF7E9BCC)),
  neutral(Color(0xFF677079), Color(0xFF94A3B8));

  const AreaKind(this.light, this.dark);

  final Color light;
  final Color dark;

  Color of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}

/// The kind of the area the order calls [name]; the kitchen by [kitchen]
/// or by any of its areas.
AreaKind areaKind(String name) => switch (name) {
  'dashboard' => AreaKind.overview,
  'calendar' || 'schedule' => AreaKind.time,
  'tasks' || 'housekeeping' || 'waste' || 'rewards' => AreaKind.work,
  kitchen || 'meals' || 'recipes' || 'shopping' || 'pantry' => AreaKind.kitchen,
  'budget' => AreaKind.money,
  'contacts' || 'birthdays' => AreaKind.people,
  'health' => AreaKind.health,
  'notes' || 'documents' || 'inventory' => AreaKind.records,
  _ => AreaKind.neutral,
};

/// The colour of the area the order calls [name], on the surface of
/// [context].
Color areaColor(BuildContext context, String name) =>
    areaKind(name).of(Theme.of(context).brightness);
