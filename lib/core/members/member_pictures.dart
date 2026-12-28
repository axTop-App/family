import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../areas/area_providers.dart';
import '../areas/area_store.dart';
import '../db/database.dart';

/// Where the members of the household are kept with their pictures.
const membersArea = 'members';

/// What the device keeps of a member: no phone, e-mail or birthday. On a
/// wall display also whom it may tick off tasks for and redeem for.
Map<String, dynamic> memberPictureRow(Map<String, dynamic> member) => {
  'id': member['id'],
  'display_name': member['display_name'],
  'avatar_color': member['avatar_color'],
  'avatar_data': member['avatar_data'],
  'sort_order': member['sort_order'],
  if (member['can_tick_off'] case final bool may) 'can_tick_off': may,
  if (member['can_redeem'] case final bool may) 'can_redeem': may,
};

String? _memberId(Map<String, dynamic> row) =>
    row['id'] is int ? '${row['id']}' : null;

/// Reads the members of the household with their pictures and keeps them.
/// A wall display may not read the members; it reads the people it may act
/// for, in the household's order, which their place keeps.
Future<void> pullMembers(ApiClient api, AppDatabase db) async {
  if (!api.display) return keepMembers(db, await api.get('/family/members'));
  final answer = await api.get('/displays/people');
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! List) return;
  final people = data.whereType<Map<String, dynamic>>().toList();
  await keepMembers(db, {
    'data': [
      for (final (place, person) in people.indexed)
        {...person, 'sort_order': place},
    ],
  });
}

/// Keeps the members as an answer of the server lists them, in the
/// household's order. The members the tasks know take their place in it at
/// once, so every list of members follows.
Future<void> keepMembers(AppDatabase db, Object? answer) async {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! List) return;
  final members = data.whereType<Map<String, dynamic>>().toList();
  await db.transaction(() async {
    await AreaStore(db).replace(membersArea, [
      for (final member in members) memberPictureRow(member),
    ], idOf: _memberId);
    for (final member in members) {
      final id = member['id'];
      final place = member['sort_order'];
      if (id is! int) continue;
      await (db.update(db.members)..where((m) => m.id.equals(id))).write(
        MembersCompanion(sortOrder: Value(place is int ? place : null)),
      );
    }
  });
}

/// The members as last read, in the household's order: those with a place
/// first, the others by name, as the server lists them.
List<Map<String, dynamic>> inMemberOrder(List<Map<String, dynamic>> rows) {
  int? place(Map<String, dynamic> row) =>
      row['sort_order'] is int ? row['sort_order'] as int : null;
  String name(Map<String, dynamic> row) =>
      '${row['display_name'] ?? ''}'.toLowerCase();
  return [...rows]..sort((a, b) {
    final (pa, pb) = (place(a), place(b));
    if (pa != null && pb != null && pa != pb) return pa.compareTo(pb);
    if (pa != null && pb == null) return -1;
    if (pa == null && pb != null) return 1;
    return name(a).compareTo(name(b));
  });
}

/// Puts the picture of one member in at once, as the server just answered.
Future<void> keepMemberPicture(AppDatabase db, Map<String, dynamic> member) {
  final id = _memberId(member);
  if (id == null) return Future.value();
  return AreaStore(db).put(membersArea, id, memberPictureRow(member));
}

/// The bytes of a picture given as a data URL; `null` where it is none.
Uint8List? pictureBytes(Object? dataUrl) {
  if (dataUrl is! String || !dataUrl.startsWith('data:image/')) return null;
  try {
    final bytes = UriData.parse(dataUrl).contentAsBytes();
    return bytes.isEmpty ? null : bytes;
  } on FormatException {
    return null;
  }
}

/// The pictures of the members by their number, as last read. Made anew
/// only when the rows change, so the same picture stays the same bytes and
/// meets itself in the image cache.
final memberPicturesProvider = Provider<Map<int, Uint8List>>((ref) {
  final rows = ref.watch(areaRowsProvider(membersArea)).value ?? const [];
  return {
    for (final row in rows)
      if (row['id'] case final int id) id: ?pictureBytes(row['avatar_data']),
  };
});
