import 'dart:convert';

import '../text/nfc.dart';

/// The most tags a task carries; the server keeps the first ones.
const maxTaskTags = 32;

/// The longest tag; the server cuts the rest.
const maxTaskTagLength = 64;

/// Where two spellings count as the same tag: composed (NFC) and in small
/// letters, as the server compares them.
String taskTagKey(String tag) => nfc(tag).toLowerCase();

/// [input] as the server keeps it (`normalizeTags` in
/// `server/utils/task-tags.js`): trimmed and cut, without empty ones and
/// "." or "..", one per spelling with the first one winning, at most
/// [maxTaskTags].
List<String> normalizeTags(Iterable<String> input) {
  final out = <String>[];
  final seen = <String>{};
  for (final item in input) {
    var tag = item.trim();
    if (tag.length > maxTaskTagLength) {
      tag = tag.substring(0, maxTaskTagLength).trim();
    }
    if (tag.isEmpty || tag == '.' || tag == '..') continue;
    if (!seen.add(taskTagKey(tag))) continue;
    out.add(tag);
    if (out.length >= maxTaskTags) break;
  }
  return out;
}

/// The tags of a task as a row keeps them, a JSON array.
List<String> decodeTags(String json) {
  final decoded = jsonDecode(json);
  return decoded is List ? decoded.whereType<String>().toList() : const [];
}

/// Whether [a] and [b] are the same tags, whatever their order and
/// spelling.
bool sameTags(List<String> a, List<String> b) {
  final left = a.map(taskTagKey).toSet();
  final right = b.map(taskTagKey).toSet();
  return left.length == right.length && left.containsAll(right);
}

/// The change from [before] to [after], made to [now]: what the household
/// renamed or removed meanwhile stays that way.
List<String> carryTags(
  List<String> before,
  List<String> after,
  List<String> now,
) {
  final had = before.map(taskTagKey).toSet();
  final has = after.map(taskTagKey).toSet();
  return normalizeTags([
    for (final tag in now)
      if (has.contains(taskTagKey(tag)) || !had.contains(taskTagKey(tag))) tag,
    for (final tag in after)
      if (!had.contains(taskTagKey(tag))) tag,
  ]);
}

/// How often each tag occurs in [tagLists], in the spelling met first:
/// most used first, then by name, as `GET /tasks/tags` answers.
List<({String tag, int count})> tagCounts(Iterable<List<String>> tagLists) {
  final names = <String, String>{};
  final counts = <String, int>{};
  for (final tags in tagLists) {
    for (final tag in tags) {
      final key = taskTagKey(tag);
      names.putIfAbsent(key, () => tag);
      counts[key] = (counts[key] ?? 0) + 1;
    }
  }
  final list = [
    for (final MapEntry(:key, :value) in counts.entries)
      (tag: names[key]!, count: value),
  ];
  list.sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    return byCount != 0
        ? byCount
        : taskTagKey(a.tag).compareTo(taskTagKey(b.tag));
  });
  return list;
}

/// Whether [tags] holds every one of [wanted], whatever the spelling.
bool hasAllTags(List<String> tags, Iterable<String> wanted) {
  final keys = tags.map(taskTagKey).toSet();
  return wanted.every((tag) => keys.contains(taskTagKey(tag)));
}
