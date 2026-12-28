import 'dart:convert';

import '../db/database.dart';

// A server after v2.100.0 removes every reminder of a task that loses its
// due date, also those of other members, and says so in the answer to the
// change. The app sends such a change some time after the person saved it,
// maybe from the background; what the server took along is kept here until
// somebody has been told.

/// Key in `meta`: the titles of the tasks whose due date took reminders of
/// other members along, as a JSON list, oldest first.
const taskDueNoticeKey = 'task_due_notice';

/// More than this is not kept: the message only says how many.
const _kept = 50;

/// How many reminders of other members went with the due date, as the
/// answer to a changed task says it; 0 where the server does not say.
int othersRemindersRemoved(Object? data) {
  final count = data is Map<String, dynamic>
      ? data['reminders_removed_others']
      : null;
  return count is int && count > 0 ? count : 0;
}

/// Whether the answer to a changed task says that reminders of the account
/// itself went with the due date.
bool ownRemindersRemoved(Object? data) {
  final own = data is Map<String, dynamic>
      ? data['reminders_removed_own']
      : null;
  return own is List && own.isNotEmpty;
}

/// The titles a stored notice holds; nothing for a value nobody can read.
List<String> decodeTaskDueNotice(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  try {
    final list = jsonDecode(raw);
    return list is List ? list.whereType<String>().toList() : const [];
  } on FormatException {
    return const [];
  }
}

/// Notes that the task called [title] lost reminders of other members with
/// its due date. Call it in the transaction that takes the change out of
/// the queue, so it is noted exactly once.
Future<void> addTaskDueNotice(AppDatabase db, String title) async {
  final titles = [
    ...decodeTaskDueNotice(await db.readMeta(taskDueNoticeKey)),
    title,
  ];
  final from = titles.length > _kept ? titles.length - _kept : 0;
  await db.writeMeta(taskDueNoticeKey, jsonEncode(titles.sublist(from)));
}

/// The person has been told.
Future<void> clearTaskDueNotice(AppDatabase db) =>
    (db.delete(db.meta)..where((m) => m.key.equals(taskDueNoticeKey))).go();
