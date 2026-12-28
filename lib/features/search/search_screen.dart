import 'dart:async';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/areas/day_keys.dart' show parseDayKey;
import '../../core/calendar/event_time.dart';
import '../../core/account/area_order.dart';
import '../../core/look/area_look.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/reminders/reminder_origins.dart';
import '../../core/search/search.dart';
import '../../core/time/clock.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/icon_tile.dart';
import '../../l10n/app_localizations.dart';
import '../calendar/calendar_providers.dart';
import 'search_places.dart';

/// The magnifier in the head of "Today" and "More" that opens the search.
class SearchButton extends StatelessWidget {
  const SearchButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.l10n.searchOpen,
    icon: const Icon(Icons.search),
    onPressed: () => context.push('/search'),
  );
}

/// Finds entries of every area as the web app's search does; only with a
/// connection. A hit opens where the app has its area, else the web app.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _text = TextEditingController();
  final _field = FocusNode();
  Timer? _pause;
  String _term = '';

  @override
  void dispose() {
    _pause?.cancel();
    _text.dispose();
    _field.dispose();
    super.dispose();
  }

  /// The term counts once the typing pauses, or at once on "search".
  void _typed(String text, {bool now = false}) {
    _pause?.cancel();
    void take() {
      if (mounted) setState(() => _term = text.trim());
    }

    if (now) {
      take();
    } else {
      _pause = Timer(const Duration(milliseconds: 300), take);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final term = _term;
    // Pages, settings and actions by their names: found on the device, so
    // they stand at once and without a connection.
    final session = ref.watch(authProvider).value;
    final places = session == null || term.length < searchMin
        ? const <SearchPlace>[]
        : findPlaces(term, searchPlaces(l, session));
    // What the server found, or says instead, under the places.
    Widget under(Widget rest) => places.isEmpty
        ? rest
        : ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              _Places(places: places),
              SizedBox(height: 260, child: rest),
            ],
          );
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          key: const ValueKey('search'),
          controller: _text,
          focusNode: _field,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: l.searchOpen,
            border: InputBorder.none,
          ),
          onChanged: _typed,
          onSubmitted: (text) => _typed(text, now: true),
        ),
        actions: [
          ListenableBuilder(
            listenable: _text,
            builder: (context, _) => _text.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: l.calendarSearchClear,
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _text.clear();
                      _typed('', now: true);
                      // Ready for the next term.
                      _field.requestFocus();
                    },
                  ),
          ),
        ],
      ),
      body: term.length < searchMin
          ? _Note(icon: Icons.search, text: l.searchHint)
          : switch (ref.watch(searchProvider(term))) {
              // With a place found there is something to show.
              AsyncData(:final value) when value.count == 0 =>
                places.isEmpty
                    ? _Note(icon: Icons.search_off, text: l.searchNoResults)
                    : under(const SizedBox.shrink()),
              AsyncData(:final value) => _Hits(found: value, places: places),
              AsyncError(:final error) => under(
                _Note(
                  icon:
                      error is ApiException &&
                          error.kind == ApiErrorKind.network
                      ? Icons.cloud_off_outlined
                      : Icons.error_outline,
                  text:
                      error is ApiException &&
                          error.kind == ApiErrorKind.network
                      ? l.calendarSearchOffline
                      : l.searchFailed,
                  onRetry: () => ref.invalidate(searchProvider(term)),
                ),
              ),
              _ => under(const Center(child: CircularProgressIndicator())),
            },
    );
  }
}

/// The area of the web app a kind of hit belongs to, for its name and
/// icon.
WebArea searchArea(SearchKind kind) => switch (kind) {
  SearchKind.tasks => WebArea.tasks,
  SearchKind.events => WebArea.calendar,
  SearchKind.notes => WebArea.notes,
  SearchKind.contacts => WebArea.contacts,
  SearchKind.items => WebArea.shopping,
  SearchKind.recipes => WebArea.recipes,
  SearchKind.pantry => WebArea.pantry,
  SearchKind.meds || SearchKind.activities => WebArea.health,
  SearchKind.documents => WebArea.documents,
  SearchKind.inventory => WebArea.inventory,
  SearchKind.birthdays => WebArea.birthdays,
  SearchKind.budget => WebArea.budget,
  SearchKind.waste => WebArea.waste,
};

/// The heading of a kind of hit, as the web app's search names it.
String searchHeading(AppLocalizations l, SearchKind kind) => switch (kind) {
  SearchKind.tasks => l.navTasks,
  SearchKind.events => l.moduleCalendar,
  SearchKind.notes => l.moduleNotes,
  SearchKind.contacts => l.moduleContacts,
  SearchKind.items => l.navShopping,
  SearchKind.recipes => l.moduleRecipes,
  SearchKind.pantry => l.modulePantry,
  SearchKind.meds => l.healthTabMedications,
  SearchKind.activities => l.searchActivity,
  SearchKind.documents => l.moduleDocuments,
  SearchKind.inventory => l.moduleInventory,
  SearchKind.birthdays => l.moduleBirthdays,
  SearchKind.budget => l.moduleBudget,
  SearchKind.waste => l.moduleWaste,
};

/// A day of the server, as the web app writes it: without the year in the
/// current one.
String searchDay(String day, DateTime now, HouseholdFormats formats) {
  final date = parseDayKey(day.length >= 10 ? day.substring(0, 10) : day);
  if (date == null) return day;
  return date.year == now.year
      ? numericDayMonth(date, formats)
      : numericDate(date, formats);
}

/// The title of a hit; appointments of birthdays named in the app's
/// language, an activity of the web app's kinds by its name.
String searchTitle(AppLocalizations l, SearchHit hit) {
  if (hit.kind == SearchKind.events) {
    final name = hit.birthdayName;
    if (name == null) return hit.title;
    if (hit.nameDay) return l.eventNameDayOf(name);
    final born = int.tryParse((hit.birthdayDate ?? '').split('-').first);
    final year = int.tryParse((hit.startDay ?? '').split('-').first);
    final age = born == null || year == null ? 0 : year - born;
    return age > 0 ? l.eventBirthdayTurns(name, age) : l.eventBirthdayOf(name);
  }
  if (hit.kind == SearchKind.activities) {
    return switch (hit.title) {
      'running' => l.searchActivityRunning,
      'cycling' => l.searchActivityCycling,
      'swimming' => l.searchActivitySwimming,
      'strength' => l.searchActivityStrength,
      'yoga' => l.searchActivityYoga,
      'walking' => l.searchActivityWalking,
      'other' => l.searchActivityOther,
      final title => title,
    };
  }
  return hit.title;
}

/// The line under a hit's title, as the web app has it: what the kind
/// says about the hit, then the piece of text that holds the term.
String searchLine(
  AppLocalizations l,
  SearchHit hit,
  DateTime now,
  HouseholdFormats formats,
) {
  String? day(String? value) =>
      value == null ? null : searchDay(value, now, formats);
  final meta = switch (hit.kind) {
    SearchKind.tasks => [if (hit.archived) l.searchArchived, ?day(hit.dueDate)],
    SearchKind.events => [
      if (hit.startDay case final start?)
        [
          searchDay(start, now, formats),
          if (!hit.allDay && hit.start!.length >= 16)
            clockOfText(hit.start!.substring(11, 16), l.localeName, formats),
        ].join(' · '),
    ],
    SearchKind.pantry => [?day(hit.expiresOn)],
    SearchKind.meds => [?hit.dosage],
    SearchKind.activities => [?day(hit.performedAt)],
    SearchKind.inventory => [
      if ([?hit.brand, ?hit.model].join(' ') case final made
          when made.isNotEmpty)
        made,
    ],
    SearchKind.budget => [?day(hit.date)],
    _ => <String>[],
  };
  return [...meta, ?hit.excerpt].join(' · ');
}

/// The hits under the headings of their kinds, the number above.
class _Hits extends ConsumerWidget {
  const _Hits({required this.found, this.places = const []});

  final SearchResults found;

  /// The pages, settings and actions found, above the hits.
  final List<SearchPlace> places;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final now = ref.watch(clockProvider);
    final formats =
        ref.watch(householdFormatsProvider).value ?? householdFormats;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        if (places.isNotEmpty) _Places(places: places),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Text(
            l.searchCount(found.count),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        for (final MapEntry(key: kind, value: hits) in found.hits.entries) ...[
          SectionHeader(searchHeading(l, kind)),
          for (final hit in hits)
            ListTile(
              leading: IconTile(
                areaIcon(searchArea(kind)),
                color: areaColor(context, areaName(searchArea(kind))),
              ),
              title: Text(searchTitle(l, hit)),
              subtitle: switch (searchLine(l, hit, now, formats)) {
                '' => null,
                final line => Text(
                  line,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              },
              onTap: () {
                // Back from the hit, the keyboard stays down and the hits
                // in view.
                FocusManager.instance.primaryFocus?.unfocus();
                openSearchHit(context, ref, hit);
              },
            ),
        ],
      ],
    );
  }
}

/// Opens [hit] in the app; a task, an appointment or a list the device
/// does not hold opens its tab, an appointment at its day.
Future<void> openSearchHit(
  BuildContext context,
  WidgetRef ref,
  SearchHit hit,
) async {
  final db = ref.read(databaseProvider);

  /// The row on the device of what the server names [id]; [key] is what
  /// the app opens it by.
  Future<int?> local(
    String table,
    String column, {
    int? id,
    String key = 'id',
  }) async {
    final row = await db
        .customSelect(
          'SELECT $key AS id FROM $table WHERE $column = ? LIMIT 1',
          variables: [Variable.withInt(id ?? hit.id)],
        )
        .getSingleOrNull();
    return row?.read<int>('id');
  }

  switch (hit.kind) {
    case SearchKind.tasks:
      final id = await local('tasks', 'server_id');
      if (!context.mounted) return;
      id == null ? context.go('/tasks') : await context.push('/tasks/$id');
    case SearchKind.events:
      final day = hit.startDay;
      final placed = ref
          .read(placedEventsProvider)
          .where((p) => p.event.eventId == hit.id && p.span.firstDay == day)
          .firstOrNull;
      if (placed != null) {
        await context.push(eventRoute(placed.event), extra: placed.event);
        return;
      }
      final held = await local('calendar_events', 'event_id', key: 'event_id');
      if (!context.mounted) return;
      held == null
          ? context.go(day == null ? '/calendar' : '/calendar?day=$day')
          : await context.push('/calendar/event/${hit.id}');
    case SearchKind.items:
      final list = hit.listId;
      final id = list == null
          ? null
          : await local('shopping_lists', 'server_id', id: list);
      if (!context.mounted) return;
      id == null
          ? context.go('/shopping')
          : await context.push('/shopping/$id');
    case SearchKind.notes:
      await context.push('/more/notes/${hit.id}');
    case SearchKind.contacts:
      await context.push('/more/contacts/${hit.id}');
    case SearchKind.documents:
      await context.push('/more/documents/${hit.id}');
    case SearchKind.inventory:
      await context.push('/more/inventory/${hit.id}');
    case SearchKind.birthdays:
      await context.push('/more/birthdays/${hit.id}');
    case SearchKind.meds:
      await context.push('/more/health');
    case SearchKind.budget:
      await context.push('/more/budget');
    case SearchKind.waste:
      await context.push('/more/waste');
    case SearchKind.recipes:
      await context.push('/more/recipes/${hit.id}');
    case SearchKind.pantry:
      await context.push('/more/pantry');
    case SearchKind.activities:
      await context.push('/more/health');
  }
}

/// The places found, under the headings of their kinds.
class _Places extends StatelessWidget {
  const _Places({required this.places});

  final List<SearchPlace> places;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in PlaceGroup.values)
          if (places.any((place) => place.group == group)) ...[
            SectionHeader(switch (group) {
              PlaceGroup.page => l.searchPlaces,
              PlaceGroup.setting => l.searchSettings,
              PlaceGroup.action => l.searchActions,
            }),
            for (final place in places)
              if (place.group == group)
                ListTile(
                  key: ValueKey('search place ${place.path} ${place.label}'),
                  leading: IconTile(
                    place.icon,
                    color: switch (place.area) {
                      final area? => areaColor(context, areaName(area)),
                      null => null,
                    },
                  ),
                  title: Text(place.label),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    FocusManager.instance.primaryFocus?.unfocus();
                    // A place of the bar takes the search's place; any
                    // other page lies over it, and back leads here.
                    place.tab
                        ? context.go(place.path)
                        : context.push(place.path);
                  },
                ),
          ],
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.onRetry});

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              FilledButton.tonal(onPressed: onRetry, child: Text(l.retry)),
            ],
          ],
        ),
      ),
    );
  }
}
