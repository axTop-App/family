// What the wordings of a collection calendar stand for, kept by the server
// from one time it is read in to the next, and the profile that carries
// them from one calendar to another.

import 'dart:convert';
import 'dart:io';

/// What one wording of a calendar stands for.
class WasteMapping {
  const WasteMapping({
    required this.id,
    required this.key,
    required this.label,
    this.typeIds = const {},
  });

  final int id;

  /// The wording as the server compares it.
  final String key;

  /// The wording as the calendar writes it.
  final String label;

  /// The kinds of waste it stands for. None: it is not read in.
  final Set<int> typeIds;

  /// A row of `mappings`, or `null` for one the app cannot read.
  static WasteMapping? fromRow(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final key = row['normalized_label'];
    if (id is! int || key is! String) return null;
    final label = row['original_label'];
    final types = row['type_ids'];
    return WasteMapping(
      id: id,
      key: key,
      label: label is String && label.isNotEmpty ? label : key,
      typeIds: {...?(types is List ? types.whereType<int>() : null)},
    );
  }
}

/// The mappings in the answer of `GET /waste/sources/:id`, in the order of
/// the server; `null` where it is no such answer.
List<WasteMapping>? wasteMappingsOf(Object? answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  final rows = data is Map ? data['mappings'] : null;
  if (rows is! List) return null;
  return [for (final row in rows) ?WasteMapping.fromRow(row)];
}

/// What the server gets for a wording that stands for [typeIds].
Map<String, dynamic> wasteMappingBody(Set<int> typeIds) => typeIds.isEmpty
    ? {'ignored': true}
    : {'type_ids': typeIds.toList()..sort()};

bool _same(Set<int> a, Set<int> b) => a.length == b.length && a.containsAll(b);

/// The mappings of a calendar as its page holds them: what the server
/// says, and what the person chose otherwise.
class WasteMappingsDraft {
  const WasteMappingsDraft(this.mappings, [this.chosen = const {}]);

  /// As the server holds them.
  final List<WasteMapping> mappings;

  /// What the person chose, by mapping. Only what differs from the
  /// server is kept.
  final Map<int, Set<int>> chosen;

  /// The kinds [mapping] stands for as the page shows it.
  Set<int> typesOf(WasteMapping mapping) =>
      chosen[mapping.id] ?? mapping.typeIds;

  /// With the kind [typeId] chosen for the mapping [mappingId] where it
  /// was not, and the other way round.
  WasteMappingsDraft toggled(int mappingId, int typeId) {
    final found = mappings.where((mapping) => mapping.id == mappingId);
    if (found.isEmpty) return this;
    final mapping = found.first;
    final next = {...typesOf(mapping)};
    if (!next.remove(typeId)) next.add(typeId);
    return WasteMappingsDraft(mappings, {
      for (final entry in chosen.entries)
        if (entry.key != mappingId) entry.key: entry.value,
      // Back to what the server holds is no change.
      if (!_same(next, mapping.typeIds)) mappingId: next,
    });
  }

  /// What is to be sent: the mappings that differ from the server, in the
  /// order of the list.
  List<({int id, Set<int> typeIds})> get changes => [
    for (final mapping in mappings)
      if (chosen[mapping.id] case final types?)
        (id: mapping.id, typeIds: types),
  ];

  bool get changed => chosen.isNotEmpty;

  /// The same choices over what the server holds now. A choice for a
  /// mapping that is gone is dropped, and so is a kind that is not among
  /// the [known] ones any more.
  WasteMappingsDraft carriedTo(List<WasteMapping> fresh, Set<int> known) =>
      WasteMappingsDraft(fresh, {
        for (final mapping in fresh)
          if (chosen[mapping.id] case final types?)
            if (types.intersection(known) case final kept
                when !_same(kept, mapping.typeIds))
              mapping.id: kept,
      });
}

/// What an entry of a mapping profile would do to a calendar.
enum WasteProfileStatus {
  /// It changes the kinds of a wording.
  applicable,

  /// The wording stands for these kinds already.
  unchanged,

  /// The calendar knows no such wording.
  unmatchedPattern,

  /// The household has no kind of waste of this name.
  unmatchedType,

  /// The household has several kinds of this name.
  ambiguousType,

  /// A state the app has no words for.
  other,
}

/// One entry of a mapping profile as the server reads it for a calendar.
class WasteProfileEntry {
  const WasteProfileEntry({
    required this.label,
    required this.typeName,
    required this.status,
  });

  /// The wording as the calendar writes it, or as the profile names it
  /// where the calendar does not know it.
  final String label;
  final String typeName;
  final WasteProfileStatus status;
}

/// What the server makes of a mapping profile for a calendar. Nothing is
/// changed by it.
class WasteProfilePreview {
  const WasteProfilePreview({
    required this.entries,
    required this.applicable,
    required this.digest,
  });

  final List<WasteProfileEntry> entries;

  /// How many entries change something.
  final int applicable;

  /// Names the profile this preview was made for.
  final String digest;

  /// The answer of `…/mapping-profile/import/preview`; `null` where it is
  /// none.
  static WasteProfilePreview? fromJson(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! Map) return null;
    final rows = data['entries'];
    final digest = data['profile_digest'];
    if (rows is! List || digest is! String) return null;
    final entries = <WasteProfileEntry>[];
    for (final row in rows) {
      if (row is! Map) continue;
      final pattern = row['pattern'];
      final label = row['original_label'];
      final name = row['type_name'];
      if (pattern is! String || name is! String) continue;
      entries.add(
        WasteProfileEntry(
          label: label is String && label.isNotEmpty ? label : pattern,
          typeName: name,
          status: switch (row['status']) {
            'applicable' => WasteProfileStatus.applicable,
            'unchanged' => WasteProfileStatus.unchanged,
            'unmatched_pattern' => WasteProfileStatus.unmatchedPattern,
            'unmatched_type' => WasteProfileStatus.unmatchedType,
            'ambiguous_type' => WasteProfileStatus.ambiguousType,
            _ => WasteProfileStatus.other,
          },
        ),
      );
    }
    final count = data['applicable_count'];
    return WasteProfilePreview(
      entries: entries,
      applicable: count is int
          ? count
          : entries
                .where((e) => e.status == WasteProfileStatus.applicable)
                .length,
      digest: digest,
    );
  }
}

/// What kinds of file the chooser offers for a mapping profile. Many file
/// managers do not know what a `.json` file is.
const wasteProfileMimeTypes = [
  'application/json',
  'text/plain',
  'application/octet-stream',
];

/// The most a profile file may hold. A profile is a few lines.
const wasteProfileMaxBytes = 1024 * 1024;

/// The mapping profile in a file, as the object the server takes; `null`
/// where the file is no JSON or holds no list of mappings.
Map<String, dynamic>? decodeWasteProfile(List<int> bytes) {
  final Object? decoded;
  try {
    var text = utf8.decode(bytes, allowMalformed: true);
    if (text.startsWith('﻿')) text = text.substring(1);
    decoded = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, dynamic>) return null;
  return decoded['mappings'] is List ? decoded : null;
}

/// The mapping profile in the file at [path]; `null` where it cannot be
/// read or is none.
Future<Map<String, dynamic>?> readWasteProfileFile(String path) async {
  try {
    final file = File(path);
    if (await file.length() > wasteProfileMaxBytes) return null;
    return decodeWasteProfile(await file.readAsBytes());
  } on FileSystemException {
    return null;
  }
}

/// What the profile of the calendar [sourceName] is called as a file: as
/// the web app calls it.
String wasteProfileFileName(String sourceName) {
  final name = sourceName.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-');
  return 'waste-mapping-profile-${name.isEmpty ? 'source' : name}.json';
}
