import 'package:material_ui/material_ui.dart';

import '../../core/account/bar_order.dart' show areaAvailable;
import '../../core/auth/session.dart';
import '../../core/reminders/reminder_origins.dart';
import '../../core/search/places.dart';
import '../../l10n/app_localizations.dart';
import '../../core/look/area_look.dart';

/// What kind of place the search found.
enum PlaceGroup { page, setting, action }

/// A page, a setting or an action of the app the search leads to.
class SearchPlace {
  const SearchPlace({
    required this.group,
    required this.label,
    required this.icon,
    required this.path,
    this.area,
    this.tab = false,
    this.words = '',
  });

  final PlaceGroup group;
  final String label;
  final IconData icon;
  final String path;

  /// The area the place belongs to, whose colour its icon wears; none for
  /// what belongs to the app as a whole.
  final WebArea? area;

  /// One of the places of the bar: gone to, not laid over the search.
  final bool tab;

  /// Found by these words as well.
  final String words;
}

/// How many places the search shows at most.
const searchPlacesMax = 6;

/// Where the app has the page of an area.
String? _areaPath(WebArea area) => switch (area) {
  WebArea.tasks => '/tasks',
  WebArea.calendar => '/calendar',
  WebArea.shopping => '/shopping',
  WebArea.meals => '/more/meals',
  WebArea.recipes => '/more/recipes',
  WebArea.pantry => '/more/pantry',
  WebArea.notes => '/more/notes',
  WebArea.documents => '/more/documents',
  WebArea.inventory => '/more/inventory',
  WebArea.budget => '/more/budget',
  WebArea.contacts => '/more/contacts',
  WebArea.birthdays => '/more/birthdays',
  WebArea.housekeeping => '/more/housekeeping',
  WebArea.waste => '/more/waste',
  WebArea.rewards => '/more/rewards',
  WebArea.health => '/more/health',
  WebArea.schedule => '/more/schedule',
  WebArea.dashboard || WebArea.settings => null,
};

/// Everything the search can lead [session] to by name: the pages of the
/// areas it may open, its settings, and what it may set up. A wall display
/// gets the pages alone.
List<SearchPlace> searchPlaces(AppLocalizations l, Session session) {
  bool has(WebArea area) => areaAvailable(session, area);
  bool writes(WebArea area) =>
      has(area) && area.module != null && session.canWrite(area.module!);
  SearchPlace under(WebArea area, String page, String path) => SearchPlace(
    group: PlaceGroup.page,
    label: l.searchInArea(webAreaLabel(l, area), page),
    icon: areaIcon(area),
    path: path,
    area: area,
  );
  SearchPlace setting(String label, IconData icon, String path, [String? w]) =>
      SearchPlace(
        group: PlaceGroup.setting,
        label: label,
        icon: icon,
        path: path,
        words: w ?? '',
      );
  SearchPlace create(WebArea area, String name, String path) => SearchPlace(
    group: PlaceGroup.action,
    label: l.searchActionNew(name),
    icon: Icons.add,
    path: path,
    area: area,
    words: webAreaLabel(l, area),
  );
  final display = session.display;
  return [
    SearchPlace(
      group: PlaceGroup.page,
      label: l.today,
      icon: Icons.home_outlined,
      path: '/today',
      tab: true,
    ),
    for (final area in WebArea.values)
      if (_areaPath(area) case final path? when has(area))
        SearchPlace(
          group: PlaceGroup.page,
          label: webAreaLabel(l, area),
          icon: areaIcon(area),
          path: path,
          area: area,
          tab: !path.startsWith('/more/'),
          // At school the plan of the week goes by another name.
          words: area == WebArea.schedule ? l.searchScheduleAlias : '',
        ),
    if (has(WebArea.budget)) ...[
      under(WebArea.budget, l.budgetAccounts, '/more/budget/accounts'),
      under(WebArea.budget, l.budgetPlan, '/more/budget/plan'),
      under(WebArea.budget, l.budgetLoans, '/more/budget/loans'),
      under(
        WebArea.budget,
        l.budgetSubscriptions,
        '/more/budget/subscriptions',
      ),
      under(WebArea.budget, l.splitTitle, '/more/budget/split'),
      under(WebArea.budget, l.budgetStats, '/more/budget/stats'),
    ],
    if (!display) ...[
      setting(l.ownSettingsTitle, Icons.tune, '/more/settings'),
      setting(l.appLockTitle, Icons.lock_outline, '/more/lock'),
      setting(l.devicesTitle, Icons.devices_outlined, '/more/devices'),
      setting(l.quickLinksTitle, Icons.explore_outlined, '/more/quick-links'),
      // The administration asks for the password itself; what it holds
      // is found by its name and opens there.
      setting(
        l.adminTitle,
        Icons.admin_panel_settings_outlined,
        '/more/admin',
        [
          l.adminMyProfile,
          l.adminChangePassword,
          l.adminTwoFactor,
          l.membersTitle,
          l.permTitle,
          l.householdAreasTitle,
          l.householdRegionTitle,
          l.householdOptionsTitle,
          l.holidaySetupTitle,
          l.weatherLocationTitle,
          l.calSyncTitle,
          l.remSyncTitle,
          l.carddavTitle,
          l.recipeProvTitle,
          l.wallDispTitle,
          l.immichTitle,
          l.smtpTitle,
          l.notifChTitle,
          l.docStoreTitle,
          l.dmsTitle,
          l.preventionTitle,
          l.memberOrderTitle,
        ].join(' '),
      ),
      if (writes(WebArea.tasks))
        create(WebArea.tasks, l.quickCreateTask, '/tasks/new'),
      if (writes(WebArea.calendar))
        create(WebArea.calendar, l.quickCreateEvent, '/calendar/new'),
      if (writes(WebArea.notes))
        create(WebArea.notes, l.quickCreateNote, '/more/notes/new'),
      if (writes(WebArea.contacts))
        create(WebArea.contacts, l.newLabelContact, '/more/contacts/new'),
      if (writes(WebArea.birthdays))
        create(WebArea.birthdays, l.newLabelBirthday, '/more/birthdays/new'),
      if (writes(WebArea.documents))
        create(WebArea.documents, l.newLabelDocument, '/more/documents/new'),
      if (writes(WebArea.recipes))
        create(WebArea.recipes, l.newLabelRecipe, '/more/recipes/new'),
      if (writes(WebArea.inventory))
        create(WebArea.inventory, l.newLabelInventory, '/more/inventory/new'),
      if (writes(WebArea.budget))
        create(WebArea.budget, l.newLabelBudget, '/more/budget/new'),
    ],
  ];
}

/// The [places] that fit [query]: by name first, then by their other
/// words; the best fit on top, pages before settings before actions.
List<SearchPlace> findPlaces(String query, List<SearchPlace> places) {
  final found = [
    for (final (index, place) in places.indexed)
      if (placeMatches(query, [place.label]))
        (placeRank(query, place.label), index, place)
      else if (place.words.isNotEmpty && placeMatches(query, [place.words]))
        (3, index, place),
  ];
  found.sort((a, b) {
    final byRank = a.$1.compareTo(b.$1);
    if (byRank != 0) return byRank;
    final byGroup = a.$3.group.index.compareTo(b.$3.group.index);
    return byGroup != 0 ? byGroup : a.$2.compareTo(b.$2);
  });
  return [for (final (_, _, place) in found.take(searchPlacesMax)) place];
}
