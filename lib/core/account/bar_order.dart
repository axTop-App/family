import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../auth/session.dart';
import '../providers.dart';
import '../reminders/reminder_origins.dart';
import 'area_order.dart';
import 'own_account.dart';

/// Where the person's own places of the bottom bar are kept, as
/// `/preferences` lists them under `mobile_nav_order`: a JSON list of up to
/// three names, the kitchen as `kitchen`.
const barOrderKey = 'mobile_nav_order';

/// What fills the places the person has not chosen, as in the web app.
const defaultBar = ['calendar', 'tasks', 'kitchen'];

/// The three places of the bar, as the web app resolves them: the own
/// choice where it is [available], then [defaultBar], then the other
/// [available] names in their order.
List<String> resolveBar(List<String> chosen, List<String> available) {
  final open = available.toSet();
  final bar = <String>[];
  for (final name in [...chosen.take(3), ...defaultBar, ...available]) {
    if (open.contains(name) && !bar.contains(name)) bar.add(name);
    if (bar.length == 3) break;
  }
  return bar;
}

/// What is stored once [name] was chosen and the bar shows [shown]. The bar
/// leaves out a name that is not [available] right now and fills up, so its
/// places are not the [stored] ones: what stands up to the chosen place is
/// kept as shown, and so is every later choice of the person. One that is
/// not available keeps its position while there is room, the earliest gives
/// way first; one the person [hidden] gives its place away.
List<String> placesAfterChoice({
  required List<String> stored,
  required List<String> shown,
  required String name,
  required Set<String> available,
  required Set<String> hidden,
}) {
  final parked = [
    for (final one in stored)
      if (!available.contains(one) && !hidden.contains(one)) one,
  ];
  if (parked.isEmpty) return shown;
  final index = shown.indexOf(name);
  final places = [
    for (final (slot, one) in shown.indexed)
      if (slot <= index || stored.contains(one)) one,
  ];
  final room = math.max(0, 3 - places.length);
  for (final one in parked.skip(math.max(0, parked.length - room))) {
    final before = stored
        .take(stored.indexOf(one))
        .where((other) => available.contains(other) || places.contains(other));
    places.insert(math.min(before.length, places.length), one);
  }
  return places;
}

/// Whether [area] may have a place in the bar: the account may read it,
/// the household has not switched it off and the person has not hidden it.
bool areaAvailable(Session session, WebArea area) =>
    area.module != null &&
    session.canRead(area.module!) &&
    !session.switchedOff(area.switchName!) &&
    !session.hidden(area.switchName!);

/// What may have a place in the bar, in the order of "More": the areas,
/// the kitchen as one where any of its parts is available.
List<String> barCandidates(Session session, List<String> order) =>
    collapseKitchen([
      for (final area in sortAreas(
        WebArea.values.where((a) => areaAvailable(session, a)),
        order,
        areaName,
      ))
        areaName(area),
    ]);

/// The parts of the kitchen [session] may open, in their fixed order.
List<String> kitchenParts(Session session) => [
  for (final area in [
    WebArea.meals,
    WebArea.recipes,
    WebArea.shopping,
    WebArea.pantry,
  ])
    if (areaAvailable(session, area)) areaName(area),
];

List<String> _names(String? raw) {
  if (raw == null) return const [];
  try {
    final list = jsonDecode(raw);
    return list is List ? list.whereType<String>().toList() : const [];
  } on FormatException {
    return const [];
  }
}

/// The own choice as last read; empty where there is none.
final barOrderProvider = StreamProvider<List<String>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(barOrderKey)))
      .watchSingleOrNull()
      .map((row) => _names(row?.value));
});

/// Saves the own places of the bar at the server, with the device's
/// sign-in.
class BarOrder {
  BarOrder(this._ref);

  final Ref _ref;

  /// Sends [places] as the new choice and keeps what the server answers.
  Future<List<String>> save(List<String> places) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    final Object? answer;
    try {
      answer = await api.put('/preferences', body: {barOrderKey: places});
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const AccountException(AccountFailure.ended);
      }
      throw AccountException.of(e);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final kept = data is Map<String, dynamic> && data[barOrderKey] is List
        ? (data[barOrderKey] as List).whereType<String>().toList()
        : places;
    await _ref.read(databaseProvider).writeMeta(barOrderKey, jsonEncode(kept));
    return kept;
  }
}

/// The areas that may have a place in the bar besides the calendar, the
/// tasks and the kitchen; each has a tab after "More".
const areaTabs = [
  'rewards', 'notes', 'schedule', //
  'housekeeping', 'waste', 'documents', 'inventory', //
  'contacts', 'birthdays', 'health', 'budget',
];

/// The tab of [name] in the shell, by its index.
int? branchOf(String name) => switch (name) {
  'today' => 0,
  'calendar' => 1,
  'tasks' => 2,
  kitchen => 3,
  'more' => 4,
  _ when areaTabs.contains(name) => 5 + areaTabs.indexOf(name),
  _ => null,
};

/// The three places of the bar, for whoever is signed in.
final barProvider = Provider<List<String>>((ref) {
  final session = ref.watch(authProvider).value;
  if (session == null) return const [];
  final chosen = ref.watch(barOrderProvider).value ?? const <String>[];
  final order = ref.watch(areaOrderProvider).value ?? const <String>[];
  return resolveBar(chosen, barCandidates(session, order));
});

final barOrderSaverProvider = Provider<BarOrder>(BarOrder.new);
