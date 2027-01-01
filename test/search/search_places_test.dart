import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_origins.dart';
import 'package:yuvomi_mobile/core/search/places.dart';
import 'package:yuvomi_mobile/features/search/search_places.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

Session _session(Map<String, String> modules) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: 'device',
  account: Account(
    user: const SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#0A84FF',
    ),
    modules: modules,
  ),
);

/// Pages, settings and actions found by their names.
void main() {
  final l = AppLocalizationsDe();

  test('found without marks and in any case; short terms only at the '
      'beginning of a word', () {
    expect(foldForSearch('Geburtstäge & Straße'), 'geburtstage & strasse');
    expect(searchTokens('  Bud-get  plan '), ['budget', 'plan']);
    expect(placeMatches('geburts', ['Geburtstage']), isTrue);
    expect(placeMatches('tage', ['Geburtstage']), isTrue);
    expect(placeMatches('ta', ['Geburtstage']), isFalse);
    expect(placeMatches('ge', ['Geburtstage']), isTrue);
    expect(placeMatches('budget plan', ['Budget · Plan']), isTrue);
    expect(placeMatches('budget konto', ['Budget · Plan']), isFalse);
    expect(placeMatches('', ['Budget']), isFalse);
    expect(placeRank('bud', 'Budget · Plan'), 0);
    expect(placeRank('plan', 'Budget · Plan'), 1);
    expect(placeRank('dget', 'Budget · Plan'), 2);
  });

  test('the schedule goes by its name at school as well', () {
    final places = searchPlaces(l, _session({'schedule': 'read'}));
    expect(
      [for (final place in findPlaces('stundenplan', places)) place.area],
      [WebArea.schedule],
    );
  });

  test('the pages of the areas the account may open, what it may set up, '
      'and its settings', () {
    final places = searchPlaces(
      l,
      _session({'tasks': 'write', 'budget': 'read', 'notes': 'none'}),
    );
    List<String> labels(String query) => [
      for (final place in findPlaces(query, places)) place.label,
    ];

    expect(labels('aufgabe'), [
      l.navTasks,
      l.searchActionNew(l.quickCreateTask),
    ]);
    // Read only: the page and its parts, nothing to set up.
    expect(labels('darlehen'), [l.searchInArea(l.moduleBudget, l.budgetLoans)]);
    expect(
      labels('budget').contains(l.searchActionNew(l.newLabelBudget)),
      isFalse,
    );
    // No right, no page.
    expect(labels('notiz'), isEmpty);
    // What the administration holds leads there.
    final members = findPlaces(l.membersTitle, places);
    expect(members.single.path, '/more/admin');
    expect(members.single.group, PlaceGroup.setting);
    expect(findPlaces('heute', places).single.tab, isTrue);
    // A place of an area carries it, for its colour; a setting has none.
    expect(
      [for (final place in findPlaces('aufgabe', places)) place.area],
      [WebArea.tasks, WebArea.tasks],
    );
    expect(findPlaces('darlehen', places).single.area, WebArea.budget);
    expect(members.single.area, isNull);
    expect(findPlaces('heute', places).single.area, isNull);
  });

  test('no more than six, the best fit first', () {
    final places = searchPlaces(
      l,
      _session({'budget': 'write', 'tasks': 'write'}),
    );
    final found = findPlaces('budget', places);
    expect(found.length, searchPlacesMax);
    expect(found.first.label, l.moduleBudget);
  });
}
