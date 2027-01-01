import '../../l10n/app_localizations.dart';

/// A page of the web app, with the module whose permission decides whether
/// the account may open it. "More" links to these pages and a tapped
/// reminder opens them, so both lead to the same place.
enum WebArea {
  dashboard('/'),
  tasks('/tasks', module: 'tasks'),
  shopping('/shopping', module: 'shopping'),
  calendar('/calendar', module: 'calendar'),
  meals('/meals', module: 'meals'),
  recipes('/recipes', module: 'meals', switchName: 'recipes'),
  pantry('/pantry', module: 'pantry'),
  notes('/notes', module: 'notes'),
  documents('/documents', module: 'documents'),
  inventory('/inventory', module: 'inventory'),
  budget('/budget', module: 'budget'),
  contacts('/contacts', module: 'contacts'),
  birthdays('/birthdays', module: 'calendar', switchName: 'birthdays'),
  housekeeping('/housekeeping', module: 'housekeeping'),
  waste('/waste', module: 'waste'),
  rewards('/rewards', module: 'rewards'),
  health('/health', module: 'health'),
  schedule('/schedule', module: 'schedule'),
  settings('/settings');

  const WebArea(this.path, {this.module, String? switchName})
    : switchName = switchName ?? module;

  final String path;
  final String? module;

  /// The name under which the household switches the area off; the module's
  /// own, except where an area has a switch but no right of its own.
  final String? switchName;
}

/// The areas this app does not cover itself, in the order "More" lists them.
/// The overview stays among them: the app's "Today" shows the day, the web
/// app's overview much more.
const webOnlyAreas = [WebArea.dashboard, WebArea.settings];

String webAreaLabel(AppLocalizations l, WebArea area) => switch (area) {
  WebArea.dashboard => l.moduleDashboard,
  WebArea.tasks => l.navTasks,
  WebArea.shopping => l.navShopping,
  WebArea.calendar => l.moduleCalendar,
  WebArea.meals => l.moduleMeals,
  WebArea.recipes => l.moduleRecipes,
  WebArea.pantry => l.modulePantry,
  WebArea.notes => l.moduleNotes,
  WebArea.documents => l.moduleDocuments,
  WebArea.inventory => l.moduleInventory,
  WebArea.budget => l.moduleBudget,
  WebArea.contacts => l.moduleContacts,
  WebArea.birthdays => l.moduleBirthdays,
  WebArea.housekeeping => l.moduleHousekeeping,
  WebArea.waste => l.moduleWaste,
  WebArea.rewards => l.moduleRewards,
  WebArea.health => l.moduleHealth,
  WebArea.schedule => l.moduleSchedule,
  WebArea.settings => l.moduleSettings,
};

/// The categories a person can mute or turn off one by one in the system
/// settings.
enum ReminderChannel { tasks, calendar, household, health, summary }

/// How a notification names where its reminder comes from. Mostly the area,
/// but the web app is more precise for some: "Subscriptions" inside the
/// budget, "Cycle" inside health.
enum ReminderLabel {
  tasks,
  calendar,
  subscriptions,
  inventory,
  pantry,
  cycle,
  schedule,
  waste,
  documents,
  prevention,
  fasting,
  shopping,
  meals,
  generic,
}

/// What the app knows about one kind of reminder (`entity_type`).
class ReminderOrigin {
  const ReminderOrigin(this.label, this.channel, this.area, this.route);

  final ReminderLabel label;
  final ReminderChannel channel;
  final WebArea area;

  /// The page of the app a tap opens.
  final String route;
}

/// Every kind the server lists in `VALID_ENTITY_TYPES`, with the page of
/// the app a tap leads to (Yuvomi 2.104). Compare the two whenever a
/// server version names new kinds.
const reminderOrigins = <String, ReminderOrigin>{
  'task': ReminderOrigin(
    ReminderLabel.tasks,
    ReminderChannel.tasks,
    WebArea.tasks,
    '/tasks',
  ),
  'event': ReminderOrigin(
    ReminderLabel.calendar,
    ReminderChannel.calendar,
    WebArea.calendar,
    '/calendar',
  ),
  'subscription': ReminderOrigin(
    ReminderLabel.subscriptions,
    ReminderChannel.household,
    WebArea.budget,
    '/more/budget/subscriptions',
  ),
  'inventory_item': ReminderOrigin(
    ReminderLabel.inventory,
    ReminderChannel.household,
    WebArea.inventory,
    '/more/inventory',
  ),
  'inventory_tracked_date': ReminderOrigin(
    ReminderLabel.inventory,
    ReminderChannel.household,
    WebArea.inventory,
    '/more/inventory',
  ),
  'pantry_item': ReminderOrigin(
    ReminderLabel.pantry,
    ReminderChannel.household,
    WebArea.pantry,
    '/more/pantry',
  ),
  'cycle_period': ReminderOrigin(
    ReminderLabel.cycle,
    ReminderChannel.health,
    WebArea.health,
    '/more/health',
  ),
  'cycle_log_nudge': ReminderOrigin(
    ReminderLabel.cycle,
    ReminderChannel.health,
    WebArea.health,
    '/more/health',
  ),
  'schedule_entry': ReminderOrigin(
    ReminderLabel.schedule,
    ReminderChannel.household,
    WebArea.schedule,
    '/more/schedule',
  ),
  'schedule_extra_entry': ReminderOrigin(
    ReminderLabel.schedule,
    ReminderChannel.household,
    WebArea.schedule,
    '/more/schedule',
  ),
  'waste_pickup': ReminderOrigin(
    ReminderLabel.waste,
    ReminderChannel.household,
    WebArea.waste,
    '/more/waste',
  ),
  'document_expiry': ReminderOrigin(
    ReminderLabel.documents,
    ReminderChannel.household,
    WebArea.documents,
    '/more/documents',
  ),
  'health_prevention_due': ReminderOrigin(
    ReminderLabel.prevention,
    ReminderChannel.health,
    WebArea.health,
    '/more/health',
  ),
  'fasting_goal': ReminderOrigin(
    ReminderLabel.fasting,
    ReminderChannel.health,
    WebArea.health,
    '/more/health',
  ),
  'fasting_next_start': ReminderOrigin(
    ReminderLabel.fasting,
    ReminderChannel.health,
    WebArea.health,
    '/more/health',
  ),
  'shopping_move_returned': ReminderOrigin(
    ReminderLabel.shopping,
    ReminderChannel.household,
    WebArea.shopping,
    '/shopping',
  ),
  'meal': ReminderOrigin(
    ReminderLabel.meals,
    ReminderChannel.household,
    WebArea.meals,
    '/kitchen/meals',
  ),
};

/// A kind that did not exist when the app was built still shows, as a plain
/// reminder that leads to "Today".
const unknownReminderOrigin = ReminderOrigin(
  ReminderLabel.generic,
  ReminderChannel.household,
  WebArea.dashboard,
  '/today',
);

ReminderOrigin reminderOriginOf(String entityType) =>
    reminderOrigins[entityType] ?? unknownReminderOrigin;
