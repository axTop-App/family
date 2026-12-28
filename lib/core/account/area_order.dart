import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../db/database.dart';
import '../providers.dart';
import '../reminders/reminder_origins.dart';
import 'own_account.dart';

/// Where the own order of the areas is kept, as `/preferences` lists it
/// under `module_order`: a JSON list of names.
const areaOrderKey = 'module_order';

/// The sections of the web app's navigation, in their order. An area moves
/// only within its section.
enum AreaSection { plan, household, people, finance }

/// The areas in the web app's own order, by the name the order uses.
const baseAreaOrder = [
  'calendar', 'tasks', 'rewards', 'notes', 'schedule', //
  'meals', 'recipes', 'shopping', 'pantry', 'housekeeping', 'waste',
  'documents', 'inventory', //
  'contacts', 'birthdays', 'health', //
  'budget',
];

/// The areas of the kitchen: one entry in the order, wherever the first of
/// them stands.
const kitchenAreas = ['meals', 'recipes', 'shopping', 'pantry'];

/// The name that stands for the kitchen in a sorted list.
const kitchen = 'kitchen';

AreaSection sectionOf(String name) => switch (name) {
  'calendar' ||
  'tasks' ||
  'rewards' ||
  'notes' ||
  'schedule' => AreaSection.plan,
  'contacts' || 'birthdays' || 'health' => AreaSection.people,
  'budget' => AreaSection.finance,
  _ => AreaSection.household,
};

/// [order] with the kitchen's areas as one [kitchen], each name once.
List<String> collapseKitchen(List<String> order) {
  final names = <String>[];
  for (final name in order) {
    final one = kitchenAreas.contains(name) ? kitchen : name;
    if (!names.contains(one)) names.add(one);
  }
  return names;
}

/// [order] with [kitchen] as the kitchen's four areas, as the server takes
/// it.
List<String> expandKitchen(List<String> order) => [
  for (final name in collapseKitchen(order))
    if (name == kitchen) ...kitchenAreas else name,
];

/// [items] in the order of the web app: the overview first and the
/// settings last, the others by section, then where [order] names them,
/// then in the web app's own order. [nameOf] gives the name an item has in
/// the order.
List<T> sortAreas<T>(
  Iterable<T> items,
  List<String> order,
  String Function(T item) nameOf,
) {
  final rank = {
    for (final (index, name) in collapseKitchen(order).indexed) name: index,
  };
  int base(String name) {
    final index = baseAreaOrder.indexOf(name);
    return index < 0 ? baseAreaOrder.length : index;
  }

  final listed = items.indexed.toList();
  listed.sort((a, b) {
    final left = nameOf(a.$2);
    final right = nameOf(b.$2);
    final pinned = _pin(left) - _pin(right);
    if (pinned != 0) return pinned;
    final section = sectionOf(left).index - sectionOf(right).index;
    if (section != 0) return section;
    const none = 1 << 30;
    final byOrder =
        (rank[kitchenAreas.contains(left) ? kitchen : left] ?? none) -
        (rank[kitchenAreas.contains(right) ? kitchen : right] ?? none);
    if (byOrder != 0) return byOrder;
    final byBase = base(left) - base(right);
    return byBase != 0 ? byBase : a.$1 - b.$1;
  });
  return [for (final (_, item) in listed) item];
}

int _pin(String name) => switch (name) {
  'dashboard' => -1,
  'settings' => 1,
  _ => 0,
};

/// The order of an area of the web app.
String areaName(WebArea area) => area.switchName ?? area.name;

/// The own order as last read; empty where there is none.
Future<List<String>> readAreaOrder(AppDatabase db) async =>
    _names(await db.readMeta(areaOrderKey));

List<String> _names(String? raw) {
  if (raw == null) return const [];
  try {
    final list = jsonDecode(raw);
    return list is List ? list.whereType<String>().toList() : const [];
  } on FormatException {
    return const [];
  }
}

/// The own order, as last read.
final areaOrderProvider = StreamProvider<List<String>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(areaOrderKey)))
      .watchSingleOrNull()
      .map((row) => _names(row?.value));
});

/// Saves the own order at the server, with the device's sign-in.
class AreaOrder {
  AreaOrder(this._ref);

  final Ref _ref;

  /// Sends [shown] as the new order, the kitchen as its four areas, and
  /// after it every name of the order before that [shown] does not hold.
  /// Keeps what the server answers.
  Future<List<String>> save(List<String> shown) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    final db = _ref.read(databaseProvider);
    final visible = expandKitchen(shown);
    final before = await readAreaOrder(db);
    final order = [
      ...visible,
      for (final name in before)
        if (!visible.contains(name) && name != kitchen) name,
    ];
    final Object? answer;
    try {
      answer = await api.put('/preferences', body: {'module_order': order});
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const AccountException(AccountFailure.ended);
      }
      throw AccountException.of(e);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final kept = data is Map<String, dynamic> && data['module_order'] is List
        ? (data['module_order'] as List).whereType<String>().toList()
        : order;
    await db.writeMeta(areaOrderKey, jsonEncode(kept));
    return kept;
  }
}

final areaOrderSaverProvider = Provider<AreaOrder>(AreaOrder.new);
