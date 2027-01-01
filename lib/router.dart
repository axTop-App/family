import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/tasks/task_filter.dart';
import 'core/widgets/bar_labels.dart';
import 'core/widgets/keyboard_rest.dart';
import 'core/account/area_order.dart' show areaName, kitchen;
import 'core/account/bar_order.dart';
import 'core/auth/auth_controller.dart';
import 'core/reminders/reminder_origins.dart' show WebArea, webAreaLabel;
import 'core/calendar/event_scope.dart';
import 'core/db/database.dart';
import 'core/feeds/feed_links.dart' show FeedKind;
import 'core/money/money_admin.dart';
import 'core/providers.dart';
import 'core/rewards/reward_catalog_admin.dart';
import 'core/share/shared_content.dart';
import 'core/sync/sync_controller.dart';
import 'core/tasks/task_due_notice.dart';
import 'core/waste/waste_sources.dart';
import 'core/widgets/common.dart';
import 'features/admin/admin_screen.dart';
import 'features/admin/holiday_setup_screen.dart';
import 'features/admin/household_areas_screen.dart';
import 'features/admin/immich_settings_screen.dart';
import 'features/admin/household_options_screen.dart';
import 'features/admin/household_region_screen.dart';
import 'features/admin/wall_displays_screen.dart';
import 'features/admin/weather_location_screen.dart';
import 'features/admin/member_order_screen.dart';
import 'features/admin/members_screen.dart';
import 'features/admin/permissions_screen.dart';
import 'features/admin/prevention_types_screen.dart';
import 'features/admin/carddav_screen.dart';
import 'features/admin/dms_accounts_screen.dart';
import 'features/admin/document_storage_screen.dart';
import 'features/admin/calendar_sync_screen.dart';
import 'features/admin/email_settings_screen.dart';
import 'features/admin/notification_channels_screen.dart';
import 'features/admin/recipe_providers_screen.dart';
import 'features/admin/reminder_sync_screen.dart';
import 'features/admin/two_factor_household_screen.dart';
import 'features/admin/password_screen.dart';
import 'features/admin/profile_screen.dart';
import 'features/admin/two_factor_screen.dart';
import 'core/budget/budget.dart';
import 'features/budget/budget_account_form_screen.dart';
import 'features/budget/budget_accounts_screen.dart';
import 'features/budget/budget_form_screen.dart';
import 'features/budget/budget_import_screen.dart';
import 'features/budget/budget_categories_screen.dart';
import 'features/budget/budget_loan_form_screen.dart';
import 'features/budget/budget_loans_screen.dart';
import 'features/budget/budget_subscription_form_screen.dart';
import 'features/budget/budget_subscription_history_screen.dart';
import 'features/budget/budget_subscription_meta_screen.dart';
import 'features/budget/split_expense_form_screen.dart';
import 'features/budget/split_group_form_screen.dart';
import 'features/budget/split_expenses_screen.dart';
import 'features/budget/budget_subscriptions_screen.dart';
import 'features/budget/budget_plan_screen.dart';
import 'features/budget/budget_screen.dart';
import 'features/budget/budget_search_screen.dart';
import 'features/budget/budget_stats_screen.dart';
import 'features/birthdays/birthday_form_screen.dart';
import 'features/birthdays/birthday_import_screen.dart';
import 'features/birthdays/birthday_screen.dart';
import 'features/birthdays/birthdays_screen.dart';
import 'features/meals/meals_screen.dart';
import 'features/pantry/pantry_screen.dart';
import 'features/recipes/recipe_form_screen.dart';
import 'features/recipes/recipe_screen.dart';
import 'features/recipes/recipes_screen.dart';
import 'features/contacts/contact_categories_screen.dart';
import 'features/contacts/contact_form_screen.dart';
import 'features/contacts/contact_import_screen.dart';
import 'features/contacts/contact_screen.dart';
import 'features/contacts/contacts_screen.dart';
import 'features/calendar/calendar_screen.dart';
import 'features/calendar/calendar_import_screen.dart';
import 'features/calendar/calendar_search_screen.dart';
import 'features/calendar/calendar_subscriptions_screen.dart';
import 'features/calendar/event_form_screen.dart';
import 'features/calendar/event_screen.dart';
import 'features/calendar/own_calendars_screen.dart';
import 'features/more/devices_screen.dart';
import 'features/more/app_lock_screen.dart';
import 'features/kitchen/kitchen_parts.dart';
import 'features/more/more_screen.dart';
import 'core/look/area_look.dart';
import 'features/more/own_settings_screen.dart';
import 'features/more/own_weather_screen.dart';
import 'features/more/feed_links_screen.dart';
import 'core/today/quick_links.dart';
import 'core/today/wall_mode.dart';
import 'features/more/quick_link_form_screen.dart';
import 'features/more/quick_links_screen.dart';
import 'features/search/search_screen.dart';
import 'features/more/reminders_section.dart';
import 'features/documents/dms_link_screen.dart';
import 'features/documents/document_folders_screen.dart';
import 'features/documents/document_form_screen.dart';
import 'features/documents/document_screen.dart';
import 'features/documents/documents_screen.dart';
import 'features/more/nav_counts.dart';
import 'features/documents/paperless_folders_screen.dart';
import 'core/documents/paperless_folders.dart' show PaperlessFolder;
import 'features/health/health_screen.dart';
import 'features/health/activity_form_screen.dart';
import 'features/health/health_export_screen.dart';
import 'features/health/nutrition_form_screen.dart';
import 'features/more/own_health_screen.dart';
import 'features/health/nutrition_pane.dart';
import 'features/health/activity_pane.dart' show ActivityFormArgs;
import 'features/health/cycle_day_form.dart';
import 'features/health/cycle_import_screen.dart';
import 'features/health/cycle_period_form.dart';
import 'features/health/cycle_settings_form.dart';
import 'features/health/fasting_form_screen.dart';
import 'features/health/lab_form_screen.dart';
import 'features/health/lab_pane.dart' show LabFormArgs;
import 'features/health/medication_form_screen.dart';
import 'features/health/prevention_form_screen.dart';
import 'features/health/prevention_pane.dart' show PreventionFormArgs;
import 'features/housekeeping/housekeeping_screen.dart';
import 'features/inventory/inventory_categories_screen.dart';
import 'features/inventory/inventory_form_screen.dart';
import 'features/inventory/inventory_item_screen.dart';
import 'features/inventory/inventory_places_screen.dart';
import 'features/inventory/inventory_screen.dart';
import 'features/notes/note_categories_screen.dart';
import 'features/notes/note_form_screen.dart';
import 'features/notes/note_screen.dart';
import 'features/notes/notes_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/money/money_account_screen.dart';
import 'features/money/money_admin_screen.dart';
import 'features/money/money_screen.dart';
import 'features/rewards/reward_catalog_admin_screen.dart';
import 'features/rewards/reward_form_screen.dart';
import 'features/rewards/reward_requests_screen.dart';
import 'features/rewards/reward_setup_screen.dart';
import 'features/rewards/rewards_screen.dart';
import 'features/schedule/schedule_screen.dart';
import 'features/schedule/schedule_compare_screen.dart';
import 'features/schedule/schedule_past_screen.dart';
import 'features/schedule/schedule_pattern_screen.dart';
import 'features/schedule/schedule_patterns_screen.dart';
import 'features/schedule/schedule_setup_screen.dart';
import 'features/schedule/schedule_statistics_screen.dart';
import 'features/share/share_screen.dart';
import 'features/waste/waste_import_screen.dart';
import 'features/waste/waste_mappings_screen.dart';
import 'features/waste/waste_screen.dart';
import 'features/waste/waste_sources_screen.dart';
import 'features/waste/waste_types_screen.dart';
import 'features/shopping/shopping_categories_screen.dart';
import 'features/shopping/shopping_list_screen.dart';
import 'features/shopping/shopping_stores_screen.dart';
import 'features/shopping/usual_ingredients_screen.dart';
import 'features/shopping/shopping_lists_screen.dart';
import 'features/tasks/task_archive_screen.dart';
import 'features/tasks/task_categories_screen.dart';
import 'features/tasks/task_history_screen.dart';
import 'features/tasks/task_screen.dart';
import 'features/tasks/task_tags_screen.dart';
import 'features/tasks/task_templates_screen.dart';
import 'features/tasks/tasks_screen.dart';
import 'features/today/today_screen.dart';
import 'features/today/wall_surface.dart' show leaveWall;

final _rootKey = GlobalKey<NavigatorState>();

/// Whether a change of the sign-in decides anew where the app may be:
/// only when it starts or stops waiting for the sign-in, or somebody signs
/// in or out. A new name or a new credential of the same account leaves the
/// pages alone; resolving them again while a page closes would bring that
/// page back.
bool signInMovesPages(AsyncValue<Object?>? before, AsyncValue<Object?> now) {
  bool waiting(AsyncValue<Object?>? auth) =>
      auth == null || (auth.isLoading && !auth.hasValue);
  bool signedIn(AsyncValue<Object?>? auth) => auth?.value != null;
  return waiting(before) != waiting(now) || signedIn(before) != signedIn(now);
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(authProvider, (before, now) {
    if (signInMovesPages(before, now)) refresh.value++;
  });
  ref.onDispose(refresh.dispose);

  return GoRouter(
    navigatorKey: _rootKey,
    observers: [KeyboardRestObserver()],
    initialLocation: '/today',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final here = state.matchedLocation;
      if (auth.isLoading && !auth.hasValue) {
        return here == '/loading' ? null : '/loading';
      }
      if (auth.value == null) return here == '/welcome' ? null : '/welcome';
      if (here == '/welcome' || here == '/loading') return '/today';
      return null;
    },
    routes: [
      GoRoute(
        path: '/loading',
        builder: (context, state) =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(
        path: '/welcome',
        builder: (context, state) => const OnboardingScreen(),
      ),
      // What another app shared; pushed over "Today" by main.dart.
      GoRoute(
        path: '/share',
        parentNavigatorKey: _rootKey,
        builder: (context, state) => const ShareScreen(),
      ),
      // Every area at once, from "Today" and "More".
      GoRoute(
        path: '/search',
        parentNavigatorKey: _rootKey,
        builder: (context, state) => const SearchScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) =>
            HomeShell(shell: shell, path: state.uri.path),
        branches: [
          StatefulShellBranch(
            observers: [KeyboardRestObserver()],
            routes: [
              GoRoute(
                path: '/today',
                builder: (context, state) => const TodayScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            observers: [KeyboardRestObserver()],
            routes: [
              GoRoute(
                path: '/calendar',
                builder: (context, state) =>
                    CalendarScreen(day: state.uri.queryParameters['day']),
                routes: [
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => EventFormScreen(
                      day: state.uri.queryParameters['day'],
                      people: peopleOfRoute(state.uri.queryParameters['for']),
                      copyId: int.tryParse(
                        state.uri.queryParameters['copy'] ?? '',
                      ),
                      occurrence: state.uri.queryParameters['occ'] ?? '',
                      opened: switch (state.extra) {
                        final CalendarEventRow row => row,
                        _ => null,
                      },
                    ),
                  ),
                  GoRoute(
                    path: 'search',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const CalendarSearchScreen(),
                  ),
                  GoRoute(
                    path: 'calendars',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const OwnCalendarsScreen(),
                  ),
                  GoRoute(
                    path: 'import',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const CalendarImportScreen(),
                  ),
                  GoRoute(
                    path: 'subscriptions',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) =>
                        const CalendarSubscriptionsScreen(),
                  ),
                  GoRoute(
                    path: 'event/:eventId',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => EventScreen(
                      eventId:
                          int.tryParse(state.pathParameters['eventId']!) ?? 0,
                      occurrence: state.uri.queryParameters['occ'] ?? '',
                      opened: switch (state.extra) {
                        final CalendarEventRow row => row,
                        _ => null,
                      },
                    ),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: _rootKey,
                        builder: (context, state) => EventFormScreen(
                          eventId:
                              int.tryParse(state.pathParameters['eventId']!) ??
                              0,
                          occurrence: state.uri.queryParameters['occ'] ?? '',
                          scope:
                              EventScope.values.asNameMap()[state
                                  .uri
                                  .queryParameters['scope']] ??
                              EventScope.single,
                          opened: switch (state.extra) {
                            final CalendarEventRow row => row,
                            _ => null,
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            observers: [KeyboardRestObserver()],
            routes: [
              GoRoute(
                path: '/tasks',
                builder: (context, state) => const TasksScreen(),
                routes: [
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => TaskScreen(
                      startsAsRoutine:
                          state.uri.queryParameters['routine'] == '1',
                    ),
                  ),
                  GoRoute(
                    path: 'archive',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const TaskArchiveScreen(),
                  ),
                  GoRoute(
                    path: 'history',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => TaskHistoryScreen(
                      selection: switch (state.extra) {
                        final TaskSelection selection => selection,
                        _ => const TaskSelection(),
                      },
                    ),
                  ),
                  GoRoute(
                    path: 'tags',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const TaskTagsScreen(),
                  ),
                  GoRoute(
                    path: 'templates',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const TaskTemplatesScreen(),
                  ),
                  GoRoute(
                    path: 'categories',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const TaskCategoriesScreen(),
                  ),
                  GoRoute(
                    path: ':taskId',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => TaskScreen(
                      taskId: int.parse(state.pathParameters['taskId']!),
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            observers: [KeyboardRestObserver()],
            routes: [
              GoRoute(
                path: '/shopping',
                // Without the shopping list the kitchen opens its first part
                // the account may open.
                redirect: (context, state) {
                  final session = ref.read(authProvider).value;
                  return state.uri.path != '/shopping' || session == null
                      ? null
                      : kitchenRedirect(session);
                },
                builder: (context, state) => const ShoppingListsScreen(),
                routes: [
                  // Before ':listId', which would take these names.
                  GoRoute(
                    path: 'stores',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const ShoppingStoresScreen(),
                  ),
                  GoRoute(
                    path: 'usual',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const UsualIngredientsScreen(),
                  ),
                  GoRoute(
                    path: 'categories',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) =>
                        const ShoppingCategoriesScreen(),
                  ),
                  GoRoute(
                    path: ':listId',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => ShoppingListScreen(
                      listId: int.parse(state.pathParameters['listId']!),
                    ),
                  ),
                ],
              ),
              // The other parts of the kitchen, in its tab.
              GoRoute(
                path: '/kitchen/meals',
                builder: (context, state) => const MealsScreen(kitchen: true),
              ),
              GoRoute(
                path: '/kitchen/recipes',
                builder: (context, state) => const RecipesScreen(kitchen: true),
              ),
              GoRoute(
                path: '/kitchen/pantry',
                builder: (context, state) => const PantryScreen(kitchen: true),
              ),
            ],
          ),
          StatefulShellBranch(
            observers: [KeyboardRestObserver()],
            routes: [
              GoRoute(
                path: '/more',
                builder: (context, state) => const MoreScreen(),
                routes: [
                  GoRoute(
                    path: 'admin',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const AdminScreen(),
                  ),
                  GoRoute(
                    path: 'devices',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const DevicesScreen(),
                  ),
                  GoRoute(
                    path: 'settings',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const OwnSettingsScreen(),
                    routes: [
                      GoRoute(
                        path: 'weather',
                        parentNavigatorKey: _rootKey,
                        builder: (context, state) => const OwnWeatherScreen(),
                      ),
                      GoRoute(
                        path: 'health',
                        parentNavigatorKey: _rootKey,
                        builder: (context, state) => const OwnHealthScreen(),
                      ),
                      GoRoute(
                        path: 'feeds',
                        parentNavigatorKey: _rootKey,
                        builder: (context, state) => FeedLinksScreen(
                          focus:
                              FeedKind.values.asNameMap()[state
                                  .uri
                                  .queryParameters['section']],
                        ),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'lock',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const AppLockScreen(),
                  ),
                  GoRoute(
                    path: 'admin/profile',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const ProfileScreen(),
                  ),
                  GoRoute(
                    path: 'admin/password',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const PasswordScreen(),
                  ),
                  GoRoute(
                    path: 'admin/two-factor',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const TwoFactorScreen(),
                  ),
                  GoRoute(
                    path: 'admin/areas',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const HouseholdAreasScreen(),
                  ),
                  GoRoute(
                    path: 'admin/member-order',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const MemberOrderScreen(),
                  ),
                  GoRoute(
                    path: 'admin/holidays',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const HolidaySetupScreen(),
                  ),
                  GoRoute(
                    path: 'admin/region',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const HouseholdRegionScreen(),
                  ),
                  GoRoute(
                    path: 'admin/options',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const HouseholdOptionsScreen(),
                  ),
                  GoRoute(
                    path: 'admin/weather',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const WeatherLocationScreen(),
                  ),
                  GoRoute(
                    path: 'admin/members',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const MembersScreen(),
                  ),
                  GoRoute(
                    path: 'admin/household-two-factor',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) =>
                        const TwoFactorHouseholdScreen(),
                  ),
                  GoRoute(
                    path: 'admin/permissions',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const PermissionsScreen(),
                  ),
                  GoRoute(
                    path: 'admin/prevention-types',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const PreventionTypesScreen(),
                  ),
                  GoRoute(
                    path: 'admin/calendar-sync',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const CalendarSyncScreen(),
                  ),
                  GoRoute(
                    path: 'admin/recipe-providers',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const RecipeProvidersScreen(),
                  ),
                  GoRoute(
                    path: 'admin/displays',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const WallDisplaysScreen(),
                  ),
                  GoRoute(
                    path: 'admin/immich',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const ImmichSettingsScreen(),
                  ),
                  GoRoute(
                    path: 'admin/email',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const EmailSettingsScreen(),
                  ),
                  GoRoute(
                    path: 'admin/notification-channels',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) =>
                        const NotificationChannelsScreen(),
                  ),
                  GoRoute(
                    path: 'admin/carddav',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const CarddavScreen(),
                  ),
                  GoRoute(
                    path: 'admin/dms',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const DmsAccountsScreen(),
                  ),
                  GoRoute(
                    path: 'admin/document-storage',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const DocumentStorageScreen(),
                  ),
                  GoRoute(
                    path: 'admin/reminder-sync',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const ReminderSyncScreen(),
                  ),
                  GoRoute(
                    path: 'waste',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const WasteScreen(),
                  ),
                  GoRoute(
                    path: 'waste/types',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const WasteTypesScreen(),
                  ),
                  GoRoute(
                    path: 'waste/sources',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const WasteSourcesScreen(),
                  ),
                  GoRoute(
                    path: 'waste/mappings',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => WasteMappingsScreen(
                      source: switch (state.extra) {
                        final WasteSource source => source,
                        _ => null,
                      },
                    ),
                  ),
                  GoRoute(
                    path: 'waste/import',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => WasteImportScreen(
                      request: switch (state.extra) {
                        final WasteImportRequest request => request,
                        _ => null,
                      },
                    ),
                  ),
                  GoRoute(
                    path: 'contacts',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const ContactsScreen(),
                  ),
                  GoRoute(
                    path: 'contacts/new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const ContactFormScreen(),
                  ),
                  GoRoute(
                    path: 'contacts/categories',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) =>
                        const ContactCategoriesScreen(),
                  ),
                  GoRoute(
                    path: 'contacts/import',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => ContactImportScreen(
                      file: switch (state.extra) {
                        final SharedFile file => file,
                        _ => null,
                      },
                    ),
                  ),
                  GoRoute(
                    path: 'contacts/:contactId',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => ContactScreen(
                      contactId: int.parse(state.pathParameters['contactId']!),
                    ),
                  ),
                  GoRoute(
                    path: 'contacts/:contactId/edit',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => ContactFormScreen(
                      contactId: int.parse(state.pathParameters['contactId']!),
                    ),
                  ),
                  GoRoute(
                    path: 'quick-links',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const QuickLinksScreen(),
                  ),
                  GoRoute(
                    path: 'quick-links/new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const QuickLinkFormScreen(),
                  ),
                  GoRoute(
                    path: 'quick-links/edit',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => QuickLinkFormScreen(
                      link: state.extra is QuickLink
                          ? state.extra as QuickLink
                          : null,
                    ),
                  ),
                  GoRoute(
                    path: 'meals',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const MealsScreen(),
                  ),
                  GoRoute(
                    path: 'pantry',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const PantryScreen(),
                  ),
                  GoRoute(
                    path: 'recipes',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const RecipesScreen(),
                  ),
                  GoRoute(
                    path: 'recipes/new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const RecipeFormScreen(),
                  ),
                  GoRoute(
                    path: 'recipes/:recipeId',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => RecipeScreen(
                      recipeId: int.parse(state.pathParameters['recipeId']!),
                    ),
                  ),
                  GoRoute(
                    path: 'recipes/:recipeId/edit',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => RecipeFormScreen(
                      recipeId: int.parse(state.pathParameters['recipeId']!),
                    ),
                  ),
                  GoRoute(
                    path: 'birthdays',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const BirthdaysScreen(),
                  ),
                  GoRoute(
                    path: 'birthdays/new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const BirthdayFormScreen(),
                  ),
                  GoRoute(
                    path: 'birthdays/import',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const BirthdayImportScreen(),
                  ),
                  GoRoute(
                    path: 'birthdays/:birthdayId',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => BirthdayScreen(
                      birthdayId: int.parse(
                        state.pathParameters['birthdayId']!,
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'birthdays/:birthdayId/edit',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => BirthdayFormScreen(
                      birthdayId: int.parse(
                        state.pathParameters['birthdayId']!,
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'notes',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const NotesScreen(),
                  ),
                  GoRoute(
                    path: 'notes/new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const NoteFormScreen(),
                  ),
                  GoRoute(
                    path: 'notes/categories',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const NoteCategoriesScreen(),
                  ),
                  GoRoute(
                    path: 'notes/:noteId',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => NoteScreen(
                      noteId: int.parse(state.pathParameters['noteId']!),
                    ),
                  ),
                  GoRoute(
                    path: 'notes/:noteId/edit',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => NoteFormScreen(
                      noteId: int.parse(state.pathParameters['noteId']!),
                    ),
                  ),
                  GoRoute(
                    path: 'documents',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const DocumentsScreen(),
                  ),
                  GoRoute(
                    path: 'documents/new',
                    parentNavigatorKey: _rootKey,
                    // The file comes along; without it there is nothing to
                    // file.
                    builder: (context, state) => switch (state.extra) {
                      final NewDocument upload => DocumentFormScreen(
                        upload: upload,
                      ),
                      _ => const DocumentsScreen(),
                    },
                  ),
                  GoRoute(
                    path: 'documents/folders',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const DocumentFoldersScreen(),
                  ),
                  GoRoute(
                    path: 'documents/dms',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const DmsLinkScreen(),
                  ),
                  GoRoute(
                    path: 'documents/paperless',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const PaperlessFoldersScreen(),
                  ),
                  GoRoute(
                    path: 'documents/paperless/:folderId',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => PaperlessFolderScreen(
                      folderId: int.parse(state.pathParameters['folderId']!),
                      folder: switch (state.extra) {
                        final PaperlessFolder folder => folder,
                        _ => null,
                      },
                    ),
                  ),
                  GoRoute(
                    path: 'documents/archive',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const DocumentArchiveScreen(),
                  ),
                  GoRoute(
                    path: 'documents/:documentId',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => DocumentScreen(
                      documentId: int.parse(
                        state.pathParameters['documentId']!,
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'documents/:documentId/edit',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => DocumentFormScreen(
                      documentId: int.parse(
                        state.pathParameters['documentId']!,
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'health',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const HealthScreen(),
                  ),
                  GoRoute(
                    path: 'health/activities/new',
                    parentNavigatorKey: _rootKey,
                    redirect: (context, state) =>
                        state.extra is ActivityFormArgs ? null : '/more/health',
                    builder: (context, state) => ActivityFormScreen(
                      args: state.extra! as ActivityFormArgs,
                    ),
                  ),
                  GoRoute(
                    path: 'health/activities/edit',
                    parentNavigatorKey: _rootKey,
                    redirect: (context, state) =>
                        state.extra is ActivityFormArgs ? null : '/more/health',
                    builder: (context, state) => ActivityFormScreen(
                      args: state.extra! as ActivityFormArgs,
                    ),
                  ),
                  GoRoute(
                    path: 'health/export',
                    parentNavigatorKey: _rootKey,
                    redirect: (context, state) =>
                        state.extra is HealthExportArgs ? null : '/more/health',
                    builder: (context, state) => HealthExportScreen(
                      args: state.extra! as HealthExportArgs,
                    ),
                  ),
                  GoRoute(
                    path: 'health/nutrition/new',
                    parentNavigatorKey: _rootKey,
                    redirect: (context, state) =>
                        state.extra is NutritionFormArgs
                        ? null
                        : '/more/health',
                    builder: (context, state) => NutritionFormScreen(
                      args: state.extra! as NutritionFormArgs,
                    ),
                  ),
                  GoRoute(
                    path: 'health/nutrition/edit',
                    parentNavigatorKey: _rootKey,
                    redirect: (context, state) =>
                        state.extra is NutritionFormArgs
                        ? null
                        : '/more/health',
                    builder: (context, state) => NutritionFormScreen(
                      args: state.extra! as NutritionFormArgs,
                    ),
                  ),
                  GoRoute(
                    path: 'health/nutrition/target',
                    parentNavigatorKey: _rootKey,
                    redirect: (context, state) =>
                        state.extra is NutritionTargetArgs
                        ? null
                        : '/more/health',
                    builder: (context, state) => NutritionTargetScreen(
                      args: state.extra! as NutritionTargetArgs,
                    ),
                  ),
                  GoRoute(
                    path: 'health/labs/new',
                    parentNavigatorKey: _rootKey,
                    redirect: (context, state) =>
                        state.extra is LabFormArgs ? null : '/more/health',
                    builder: (context, state) =>
                        LabFormScreen(args: state.extra! as LabFormArgs),
                  ),
                  GoRoute(
                    path: 'health/labs/edit',
                    parentNavigatorKey: _rootKey,
                    redirect: (context, state) =>
                        state.extra is LabFormArgs ? null : '/more/health',
                    builder: (context, state) =>
                        LabFormScreen(args: state.extra! as LabFormArgs),
                  ),
                  GoRoute(
                    path: 'health/fasting/form',
                    parentNavigatorKey: _rootKey,
                    redirect: (context, state) =>
                        state.extra is FastFormArgs ? null : '/more/health',
                    builder: (context, state) =>
                        FastingFormScreen(args: state.extra! as FastFormArgs),
                  ),
                  GoRoute(
                    path: 'health/cycle/period',
                    parentNavigatorKey: _rootKey,
                    redirect: (context, state) =>
                        state.extra is CyclePeriodArgs ? null : '/more/health',
                    builder: (context, state) =>
                        CyclePeriodForm(args: state.extra! as CyclePeriodArgs),
                  ),
                  GoRoute(
                    path: 'health/cycle/import',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const CycleImportScreen(),
                  ),
                  GoRoute(
                    path: 'health/cycle/settings',
                    parentNavigatorKey: _rootKey,
                    redirect: (context, state) =>
                        state.extra is CycleSettingsArgs
                        ? null
                        : '/more/health',
                    builder: (context, state) => CycleSettingsForm(
                      args: state.extra! as CycleSettingsArgs,
                    ),
                  ),
                  GoRoute(
                    path: 'health/cycle/day',
                    parentNavigatorKey: _rootKey,
                    redirect: (context, state) =>
                        state.extra is CycleDayArgs ? null : '/more/health',
                    builder: (context, state) =>
                        CycleDayForm(args: state.extra! as CycleDayArgs),
                  ),
                  GoRoute(
                    path: 'health/prevention/new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => PreventionFormScreen(
                      args:
                          state.extra as PreventionFormArgs? ??
                          const PreventionFormArgs(types: []),
                    ),
                  ),
                  GoRoute(
                    path: 'health/prevention/edit',
                    parentNavigatorKey: _rootKey,
                    redirect: (context, state) =>
                        state.extra is PreventionFormArgs
                        ? null
                        : '/more/health',
                    builder: (context, state) => PreventionFormScreen(
                      args: state.extra! as PreventionFormArgs,
                    ),
                  ),
                  GoRoute(
                    path: 'health/medications/new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const MedicationFormScreen(),
                  ),
                  GoRoute(
                    path: 'health/medications/:medicationId/edit',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => MedicationFormScreen(
                      medicationId: int.parse(
                        state.pathParameters['medicationId']!,
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'budget',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const BudgetScreen(),
                  ),
                  GoRoute(
                    path: 'budget/new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const BudgetFormScreen(),
                  ),
                  GoRoute(
                    path: 'budget/edit',
                    parentNavigatorKey: _rootKey,
                    // Without the entry (the app came back from the system) the
                    // month stands in.
                    redirect: (context, state) =>
                        state.extra is BudgetEntry ||
                            state.extra is BudgetTransferRead
                        ? null
                        : '/more/budget',
                    builder: (context, state) =>
                        BudgetFormScreen.of(state.extra),
                  ),
                  GoRoute(
                    path: 'budget/accounts',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const BudgetAccountsScreen(),
                  ),
                  GoRoute(
                    path: 'budget/accounts/new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) =>
                        const BudgetAccountFormScreen(),
                  ),
                  GoRoute(
                    path: 'budget/accounts/:accountId',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => BudgetStatementScreen(
                      accountId: int.parse(state.pathParameters['accountId']!),
                    ),
                  ),
                  GoRoute(
                    path: 'budget/accounts/:accountId/edit',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => BudgetAccountFormScreen(
                      accountId: int.parse(state.pathParameters['accountId']!),
                    ),
                  ),
                  GoRoute(
                    path: 'budget/import',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const BudgetImportScreen(),
                  ),
                  GoRoute(
                    path: 'budget/search',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const BudgetSearchScreen(),
                  ),
                  GoRoute(
                    path: 'budget/plan',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const BudgetPlanScreen(),
                  ),
                  GoRoute(
                    path: 'budget/categories',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const BudgetCategoriesScreen(),
                  ),
                  GoRoute(
                    path: 'budget/categories/:categoryKey',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => BudgetCategoryScreen(
                      categoryKey: state.pathParameters['categoryKey']!,
                    ),
                  ),
                  GoRoute(
                    path: 'budget/split',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const SplitExpensesScreen(),
                  ),
                  GoRoute(
                    path: 'budget/split/group',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const SplitGroupFormScreen(),
                  ),
                  GoRoute(
                    path: 'budget/split/:groupId/edit',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => SplitGroupFormScreen(
                      group: state.extra is SplitGroup
                          ? state.extra! as SplitGroup
                          : null,
                    ),
                  ),
                  GoRoute(
                    path: 'budget/split/:groupId/expense',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => SplitExpenseFormScreen(
                      groupId:
                          int.tryParse(state.pathParameters['groupId']!) ?? 0,
                      expense: state.extra is SplitExpense
                          ? state.extra! as SplitExpense
                          : null,
                      prefill: state.extra is SplitPrefill
                          ? state.extra! as SplitPrefill
                          : null,
                    ),
                  ),
                  GoRoute(
                    path: 'budget/split/:groupId/recurring',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => SplitExpenseFormScreen(
                      groupId:
                          int.tryParse(state.pathParameters['groupId']!) ?? 0,
                      recurring: true,
                      series: state.extra is SplitRecurring
                          ? state.extra! as SplitRecurring
                          : null,
                    ),
                  ),
                  GoRoute(
                    path: 'budget/split/:groupId',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => SplitGroupScreen(
                      groupId:
                          int.tryParse(state.pathParameters['groupId']!) ?? 0,
                    ),
                  ),
                  GoRoute(
                    path: 'budget/loans',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const BudgetLoansScreen(),
                  ),
                  GoRoute(
                    path: 'budget/loans/new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const BudgetLoanFormScreen(),
                  ),
                  GoRoute(
                    path: 'budget/loans/:loanId',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => BudgetLoanScreen(
                      loanId: int.parse(state.pathParameters['loanId']!),
                    ),
                  ),
                  GoRoute(
                    path: 'budget/loans/:loanId/edit',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => BudgetLoanFormScreen(
                      loanId: int.parse(state.pathParameters['loanId']!),
                    ),
                  ),
                  GoRoute(
                    path: 'budget/subscriptions',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) =>
                        const BudgetSubscriptionsScreen(),
                  ),
                  GoRoute(
                    path: 'budget/subscriptions/new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) =>
                        const BudgetSubscriptionFormScreen(),
                  ),
                  GoRoute(
                    path: 'budget/subscriptions/meta',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) =>
                        const BudgetSubscriptionMetaScreen(),
                  ),
                  GoRoute(
                    path: 'budget/subscriptions/:subscriptionId/edit',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => BudgetSubscriptionFormScreen(
                      subscriptionId: int.parse(
                        state.pathParameters['subscriptionId']!,
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'budget/subscriptions/:subscriptionId/history',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) =>
                        BudgetSubscriptionHistoryScreen(
                          subscriptionId: int.parse(
                            state.pathParameters['subscriptionId']!,
                          ),
                        ),
                  ),
                  GoRoute(
                    path: 'budget/stats',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const BudgetStatsScreen(),
                  ),
                  GoRoute(
                    path: 'housekeeping',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const HousekeepingScreen(),
                  ),
                  GoRoute(
                    path: 'inventory',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const InventoryScreen(),
                  ),
                  GoRoute(
                    path: 'inventory/new',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const InventoryFormScreen(),
                  ),
                  GoRoute(
                    path: 'inventory/places',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const InventoryPlacesScreen(),
                  ),
                  GoRoute(
                    path: 'inventory/categories',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) =>
                        const InventoryCategoriesScreen(),
                  ),
                  GoRoute(
                    path: 'inventory/:itemId',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => InventoryItemScreen(
                      itemId: int.parse(state.pathParameters['itemId']!),
                    ),
                  ),
                  GoRoute(
                    path: 'inventory/:itemId/edit',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => InventoryFormScreen(
                      itemId: int.parse(state.pathParameters['itemId']!),
                    ),
                  ),
                  GoRoute(
                    path: 'schedule',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const ScheduleScreen(),
                  ),
                  GoRoute(
                    path: 'schedule/setup',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const ScheduleSetupScreen(),
                  ),
                  GoRoute(
                    path: 'schedule/compare',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const ScheduleCompareScreen(),
                  ),
                  GoRoute(
                    path: 'schedule/past',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const SchedulePastScreen(),
                  ),
                  GoRoute(
                    path: 'schedule/statistics',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) =>
                        const ScheduleStatisticsScreen(),
                  ),
                  GoRoute(
                    path: 'schedule/patterns',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => const SchedulePatternsScreen(),
                  ),
                  GoRoute(
                    path: 'schedule/patterns/new',
                    parentNavigatorKey: _rootKey,
                    // For another member where the address names one.
                    builder: (context, state) => SchedulePatternScreen(
                      userId: int.tryParse(
                        state.uri.queryParameters['user'] ?? '',
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'schedule/patterns/:patternId',
                    parentNavigatorKey: _rootKey,
                    // What names no pattern opens none.
                    builder: (context, state) => SchedulePatternScreen(
                      patternId:
                          int.tryParse(state.pathParameters['patternId']!) ??
                          -1,
                    ),
                  ),
                  GoRoute(
                    path: 'rewards',
                    parentNavigatorKey: _rootKey,
                    builder: (context, state) => RewardsScreen(
                      tab: state.uri.queryParameters['tab'],
                      person: int.tryParse(
                        state.uri.queryParameters['person'] ?? '',
                      ),
                    ),
                    routes: [
                      GoRoute(
                        path: 'money',
                        parentNavigatorKey: _rootKey,
                        builder: (context, state) => const MoneyScreen(),
                      ),
                      GoRoute(
                        path: 'requests',
                        parentNavigatorKey: _rootKey,
                        builder: (context, state) =>
                            const RewardRequestsScreen(),
                      ),
                      GoRoute(
                        path: 'accounts',
                        parentNavigatorKey: _rootKey,
                        builder: (context, state) => const MoneyAdminScreen(),
                        routes: [
                          GoRoute(
                            path: 'account',
                            parentNavigatorKey: _rootKey,
                            builder: (context, state) => MoneyAccountScreen(
                              account: state.extra! as HouseholdAccount,
                            ),
                          ),
                        ],
                      ),
                      GoRoute(
                        path: 'setup',
                        parentNavigatorKey: _rootKey,
                        builder: (context, state) => const RewardSetupScreen(),
                      ),
                      GoRoute(
                        path: 'catalog',
                        parentNavigatorKey: _rootKey,
                        builder: (context, state) =>
                            const RewardCatalogAdminScreen(),
                      ),
                      GoRoute(
                        path: 'catalog/edit',
                        parentNavigatorKey: _rootKey,
                        builder: (context, state) => RewardFormScreen(
                          reward: switch (state.extra) {
                            final AdminReward reward => reward,
                            _ => null,
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          // An area of its own in the bar, after "More".
          for (final name in areaTabs)
            StatefulShellBranch(
              observers: [KeyboardRestObserver()],
              routes: [
                GoRoute(
                  path: '/tab/$name',
                  builder: (context, state) => _areaTab(name),
                ),
              ],
            ),
        ],
      ),
    ],
  );
});

Widget _areaTab(String name) => switch (name) {
  'rewards' => const RewardsScreen(),
  'notes' => const NotesScreen(),
  'schedule' => const ScheduleScreen(),
  'housekeeping' => const HousekeepingScreen(),
  'waste' => const WasteScreen(),
  'documents' => const DocumentsScreen(),
  'inventory' => const InventoryScreen(),
  'contacts' => const ContactsScreen(),
  'birthdays' => const BirthdaysScreen(),
  'health' => const HealthScreen(),
  _ => const BudgetScreen(),
};

/// The tabs. It also keeps the sync running for as long as somebody
/// is signed in, and says so when the server refused a change.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, required this.shell, this.path});

  final StatefulNavigationShell shell;

  /// Where the app stands, as the router last went.
  final String? path;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  @override
  void initState() {
    super.initState();
    // Only here, after the sign-in: nobody is asked for a permission
    // before they know what the app is.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) explainNotificationsOnce(context, ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.shell;
    final l = context.l10n;
    ref.watch(syncProvider);
    final issues = ref.watch(syncIssuesProvider).value?.length ?? 0;
    // What waits on the shopping list, as the kitchen bar of the web app
    // shows it; not on the tab one stands on.
    final open = ref.watch(shoppingOpenProvider) ?? 0;
    final onShopping = shell.currentIndex == 3;
    ref.listen(syncIssuesProvider, (previous, next) {
      final before = previous?.value?.length;
      final now = next.value?.length;
      if (before == null || now == null || now <= before) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(l.refusedSnack(now - before))));
    });
    // What a server took along when a task lost its due date. The change
    // may have gone out long after it was saved, so the task is named.
    ref.listen(taskDueNoticeProvider, (previous, next) {
      final titles = next.value ?? const <String>[];
      if (titles.isEmpty) return;
      unawaited(clearTaskDueNotice(ref.read(databaseProvider)));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 6),
          content: Text(
            titles.length == 1
                ? l.taskDueOthersRemoved(titles.single)
                : l.taskDueOthersRemovedMany(titles.length),
          ),
        ),
      );
    });

    // Today, the three places, More; what the shell does not hold, as in
    // a test, is left out.
    final bar = ref.watch(barProvider);
    final names = [
      'today',
      ...bar,
      'more',
    ].where((n) => (branchOf(n) ?? 99) < shell.route.branches.length).toList();
    final branches = [for (final name in names) branchOf(name)!];
    final at = branches.indexOf(shell.currentIndex);
    // The wall of "Today" stands alone: no bar, and back leaves it.
    final walling =
        (ref.watch(wallModeProvider).value ?? false) &&
        shell.currentIndex == branchOf('today') &&
        widget.path == '/today';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(wallShowsProvider.notifier).set(walling);
    });
    // What is overdue or about to be, as the web app counts at its
    // navigation; a place that is open says it itself.
    final overdue = ref.watch(overdueTasksProvider);
    final birthdaysSoon = ref.watch(birthdaysSoonProvider);
    final inventoryDue = ref.watch(inventoryDueProvider);
    Widget counted(String place, int count, String says, Widget icon) => Badge(
      key: ValueKey('tab $place badge'),
      isLabelVisible: count > 0 && shell.currentIndex != branchOf(place),
      label: Semantics(
        label: says,
        child: ExcludeSemantics(child: Text('$count')),
      ),
      child: icon,
    );
    NavigationDestination destination(String name) => switch (name) {
      'today' => NavigationDestination(
        icon: const Icon(Icons.home_outlined),
        selectedIcon: const Icon(Icons.home),
        label: l.today,
      ),
      'calendar' => NavigationDestination(
        icon: const Icon(Icons.calendar_month_outlined),
        selectedIcon: const Icon(Icons.calendar_month),
        label: l.moduleCalendar,
      ),
      'tasks' => NavigationDestination(
        icon: counted(
          'tasks',
          overdue,
          l.navTasksOverdue(overdue),
          const Icon(Icons.task_alt_outlined),
        ),
        selectedIcon: const Icon(Icons.task_alt),
        label: l.navTasks,
      ),
      kitchen => NavigationDestination(
        icon: Badge(
          key: const ValueKey('tab kitchen badge'),
          isLabelVisible: open > 0 && !onShopping,
          label: Semantics(
            label: '${l.areaOrderKitchen}: ${l.kitchenShoppingOpen(open)}',
            child: ExcludeSemantics(child: Text('$open')),
          ),
          child: const Icon(Icons.soup_kitchen_outlined),
        ),
        selectedIcon: const Icon(Icons.soup_kitchen),
        label: l.areaOrderKitchen,
      ),
      'more' => NavigationDestination(
        icon: Badge(
          isLabelVisible: issues > 0,
          child: const Icon(Icons.more_horiz),
        ),
        label: l.more,
      ),
      _ => NavigationDestination(
        // As on "More".
        icon: switch (name) {
          'birthdays' => counted(
            name,
            birthdaysSoon,
            l.navBirthdaysSoon(birthdaysSoon),
            Icon(areaIcon(barArea(name))),
          ),
          'inventory' => counted(
            name,
            inventoryDue,
            l.navInventoryDue(inventoryDue),
            Icon(areaIcon(barArea(name))),
          ),
          'documents' => const Icon(Icons.folder_open_outlined),
          _ => Icon(areaIcon(barArea(name))),
        },
        label: webAreaLabel(l, barArea(name)),
      ),
    };
    final destinations = [for (final name in names) destination(name)];
    // What is open without a place in the bar, as the calendar opened from
    // "More", goes back there.
    return PopScope(
      canPop: at >= 0 && !walling,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (walling) {
          leaveWall(context, ref);
        } else {
          shell.goBranch(branchOf('more')!);
        }
      },
      child: Scaffold(
        // Every area opened so far stays in the shell with a button of its
        // own; none of them may take part in the way to a page above.
        body: HeroMode(enabled: false, child: shell),
        bottomNavigationBar: walling
            ? null
            : NavigationBar(
                labelTextStyle: barLabelStyle(
                  context,
                  [for (final d in destinations) d.label],
                  MediaQuery.sizeOf(context).width -
                      MediaQuery.paddingOf(context).horizontal,
                ),
                selectedIndex: at >= 0 ? at : branches.length - 1,
                onDestinationSelected: (position) {
                  final index = branches[position];
                  // The kitchen stays at the part it shows.
                  shell.goBranch(
                    index,
                    initialLocation:
                        index == shell.currentIndex &&
                        index != branchOf(kitchen),
                  );
                },
                destinations: destinations,
              ),
      ),
    );
  }
}

/// The area of the web app a place of the bar named [name] stands for.
WebArea barArea(String name) =>
    WebArea.values.firstWhere((a) => areaName(a) == name);
