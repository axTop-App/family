// Reading in a collection calendar: what the server makes of a file
// before anything is filed, and what the person decides about it.

import 'dart:convert';
import 'dart:io';

import '../areas/day_keys.dart';
import 'waste_sources.dart';
import 'waste_types.dart';

/// The kinds of file a calendar comes as.
const calendarMimeTypes = [
  'text/calendar',
  'application/ics',
  'text/x-vcalendar',
];

/// Whether a file of this [name] and kind is a calendar.
bool isCalendarFile(String name, String? mime) =>
    calendarMimeTypes.contains(mime?.split(';').first.trim().toLowerCase()) ||
    name.trim().toLowerCase().endsWith('.ics');

/// The text of the calendar file at [path]; `null` where it cannot be
/// read.
Future<String?> readCalendarFile(String path) async {
  try {
    return decodeCalendar(await File(path).readAsBytes());
  } on FileSystemException {
    return null;
  }
}

/// A calendar file as text. The format asks for UTF-8; what is none is
/// replaced, and the mark some programs put first is left out.
String decodeCalendar(List<int> bytes) {
  final text = utf8.decode(bytes, allowMalformed: true);
  return text.startsWith('﻿') ? text.substring(1) : text;
}

/// A name for a calendar read from the file called [fileName]: without
/// its ending, cut to what the server takes.
String calendarNameOf(String fileName) {
  var name = fileName.trim();
  final dot = name.lastIndexOf('.');
  if (dot > 0) name = name.substring(0, dot).trim();
  return name.length > wasteSourceNameMax
      ? name.substring(0, wasteSourceNameMax).trim()
      : name;
}

/// One wording the file uses for its entries, such as "Restmüll".
class WasteImportLabel {
  const WasteImportLabel({
    required this.key,
    required this.label,
    this.count = 0,
    this.suggested,
    this.remembered = const [],
    this.rememberedIgnored = false,
  });

  /// What the server knows the wording by.
  final String key;

  /// The wording as the file writes it.
  final String label;

  /// How many days carry it.
  final int count;

  /// The kind of waste of the same name.
  final int? suggested;

  /// The kinds it stood for when this calendar was last read in.
  final List<int> remembered;

  /// It was left out then.
  final bool rememberedIgnored;

  static WasteImportLabel? of(Object? entry) {
    if (entry is! Map<String, dynamic>) return null;
    final key = entry['normalized_label'];
    final label = entry['original_label'];
    if (key is! String || label is! String) return null;
    final count = entry['count'];
    final suggested = entry['suggested_type_id'];
    final remembered = entry['remembered_type_ids'];
    return WasteImportLabel(
      key: key,
      label: label,
      count: count is int ? count : 0,
      suggested: suggested is int ? suggested : null,
      remembered: remembered is List
          ? remembered.whereType<int>().toList()
          : const [],
      rememberedIgnored: entry['remembered_ignored'] == true,
    );
  }
}

/// What the server left out of a file, counted.
class WasteImportNote {
  const WasteImportNote(this.code, this.count);

  /// `cancelled_excluded`, `skipped_unparsable`, `missing_uid_fallback`,
  /// `duplicate_instance`, or one the app does not know.
  final String code;
  final int count;
}

/// An entry the server cannot read in: the rest of the file goes once the
/// person says that this one is left out.
class WasteImportBlock {
  const WasteImportBlock({
    required this.code,
    required this.eventKey,
    this.name = '',
  });

  /// `unbounded_recurrence`, `unsupported_rdate`, or one the app does not
  /// know.
  final String code;
  final String eventKey;

  /// What the entry is called.
  final String name;
}

/// What the server makes of a calendar file. Nothing is filed by it.
class WasteImportPreview {
  const WasteImportPreview({
    required this.digest,
    this.coverageStart,
    this.coverageEnd,
    this.events = 0,
    this.pickups = 0,
    this.labels = const [],
    this.notes = const [],
    this.blocking = const [],
    this.sourceId,
    this.expectedVersion,
  });

  /// Names what the preview showed: the server files only what it still
  /// reads the same way.
  final String digest;

  /// The first and the last day; UTC midnight.
  final DateTime? coverageStart;
  final DateTime? coverageEnd;

  /// How many entries the file holds, and how many days they come to.
  final int events;
  final int pickups;
  final List<WasteImportLabel> labels;
  final List<WasteImportNote> notes;
  final List<WasteImportBlock> blocking;

  /// The calendar the file is read in for again, and its version.
  final int? sourceId;
  final int? expectedVersion;

  /// Every kind of waste the server names for a wording of the file.
  Set<int> get kinds => {
    for (final label in labels) ...[...label.remembered, ?label.suggested],
  };

  /// The answer of a preview route; `null` where it is none.
  static WasteImportPreview? fromJson(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! Map<String, dynamic>) return null;
    final digest = data['digest'];
    final labels = data['labels'];
    if (digest is! String || labels is! List) return null;
    final coverage = data['coverage'];
    final counts = data['counts'];
    final diagnostics = data['diagnostics'];
    final notes = <WasteImportNote>[];
    final blocking = <WasteImportBlock>[];
    for (final entry in diagnostics is List ? diagnostics : const []) {
      if (entry is! Map<String, dynamic>) continue;
      final code = entry['code'];
      if (code is! String) continue;
      if (entry['severity'] == 'blocking') {
        final key = entry['event_key'];
        final name = entry['name'];
        if (key is! String) continue;
        blocking.add(
          WasteImportBlock(
            code: code,
            eventKey: key,
            name: name is String ? name : '',
          ),
        );
      } else {
        final count = entry['count'];
        notes.add(WasteImportNote(code, count is int ? count : 0));
      }
    }
    int number(Object? from, String field) {
      final value = from is Map<String, dynamic> ? from[field] : null;
      return value is int ? value : 0;
    }

    final source = data['source_id'];
    final version = data['expected_version'];
    return WasteImportPreview(
      digest: digest,
      coverageStart: parseDayKey(
        coverage is Map<String, dynamic> ? coverage['start'] : null,
      ),
      coverageEnd: parseDayKey(
        coverage is Map<String, dynamic> ? coverage['end'] : null,
      ),
      events: number(counts, 'events'),
      pickups: number(counts, 'candidates'),
      labels: [for (final entry in labels) ?WasteImportLabel.of(entry)],
      notes: notes,
      blocking: blocking,
      sourceId: source is int ? source : null,
      expectedVersion: version is int ? version : null,
    );
  }
}

/// What the person decides about one wording: the kinds of waste it
/// stands for, a new kind on top or instead, or nothing, which leaves its
/// days out.
class WasteLabelChoice {
  const WasteLabelChoice({
    this.typeIds = const {},
    this.createNew = false,
    this.newName = '',
  });

  final Set<int> typeIds;
  final bool createNew;

  /// What the new kind is called.
  final String newName;

  /// Where a wording starts: what held the last time this calendar was
  /// read in, else the kind of the same name, else a new kind called like
  /// the wording. [known] are the kinds the household has now: one that
  /// is gone is no choice.
  factory WasteLabelChoice.startingFor(WasteImportLabel label, Set<int> known) {
    final name = label.label.trim();
    final fresh = WasteLabelChoice(
      createNew: true,
      newName: name.length > wasteTypeNameMax
          ? name.substring(0, wasteTypeNameMax).trim()
          : name,
    );
    if (label.rememberedIgnored) return fresh.copyWith(createNew: false);
    final remembered = label.remembered.where(known.contains).toSet();
    if (remembered.isNotEmpty) {
      return fresh.copyWith(typeIds: remembered, createNew: false);
    }
    final suggested = label.suggested;
    if (suggested != null && known.contains(suggested)) {
      return fresh.copyWith(typeIds: {suggested}, createNew: false);
    }
    return fresh;
  }

  /// Nothing is chosen: the days of the wording are left out.
  bool get ignored => typeIds.isEmpty && !createNew;

  String get trimmedName => newName.trim();
  bool get nameMissing => createNew && trimmedName.isEmpty;
  bool get nameTooLong => createNew && trimmedName.length > wasteTypeNameMax;

  /// The same choice among the kinds that are [known] now. Where the last
  /// kind of it is gone, it becomes a new kind again.
  WasteLabelChoice among(Set<int> known) {
    final left = typeIds.where(known.contains).toSet();
    if (left.length == typeIds.length) return this;
    return copyWith(typeIds: left, createNew: createNew || left.isEmpty);
  }

  WasteLabelChoice copyWith({
    Set<int>? typeIds,
    bool? createNew,
    String? newName,
  }) => WasteLabelChoice(
    typeIds: typeIds ?? this.typeIds,
    createNew: createNew ?? this.createNew,
    newName: newName ?? this.newName,
  );

  @override
  bool operator ==(Object other) =>
      other is WasteLabelChoice &&
      other.createNew == createNew &&
      other.newName == newName &&
      other.typeIds.length == typeIds.length &&
      other.typeIds.containsAll(typeIds);

  @override
  int get hashCode =>
      Object.hash(createNew, newName, Object.hashAllUnordered(typeIds));

  /// The decision as the server takes it for the wording [key].
  Map<String, dynamic> decision(String key) {
    if (ignored) return {'normalized_label': key, 'ignored': true};
    return {
      'normalized_label': key,
      if (typeIds.isNotEmpty) 'type_ids': typeIds.toList()..sort(),
      if (createNew) 'new_type': {'name': trimmedName},
    };
  }
}

/// What keeps a calendar from being read in as the page stands.
enum WasteImportProblem {
  /// A new calendar needs a name.
  nameMissing,

  /// The name of the calendar is longer than the server takes.
  nameTooLong,

  /// A new kind of waste needs a name.
  kindNameMissing,

  /// The name of a new kind is longer than the server takes.
  kindNameTooLong,

  /// The person has not said yet that the entries the server cannot read
  /// are left out.
  blockedNotSkipped,
}

/// A preview with what the person decided about it.
class WasteImportDraft {
  const WasteImportDraft({
    required this.preview,
    required this.choices,
    this.name = '',
    this.skipBlocked = false,
  });

  /// The draft a preview opens with.
  factory WasteImportDraft.starting(
    WasteImportPreview preview,
    Set<int> known, {
    String name = '',
  }) => WasteImportDraft(
    preview: preview,
    name: name,
    choices: {
      for (final label in preview.labels)
        label.key: WasteLabelChoice.startingFor(label, known),
    },
  );

  final WasteImportPreview preview;

  /// The choice for every wording of the preview, by its key.
  final Map<String, WasteLabelChoice> choices;

  /// What a new calendar is called. A calendar that is read in again
  /// keeps its name.
  final String name;

  /// The person said that the entries the server cannot read are left
  /// out.
  final bool skipBlocked;

  /// Whether the file is read in for a calendar that exists.
  bool get again => preview.sourceId != null;

  String get trimmedName => name.trim();

  WasteLabelChoice choiceOf(WasteImportLabel label) =>
      choices[label.key] ?? const WasteLabelChoice();

  /// How many days come to be collections, counted once per kind.
  int get taken => [
    for (final label in preview.labels)
      if (!choiceOf(label).ignored) label.count,
  ].fold(0, (sum, count) => sum + count);

  /// What is in the way, the first of each kind.
  Set<WasteImportProblem> get problems => {
    if (!again && trimmedName.isEmpty) WasteImportProblem.nameMissing,
    if (!again && trimmedName.length > wasteSourceNameMax)
      WasteImportProblem.nameTooLong,
    for (final label in preview.labels) ...[
      if (choiceOf(label).nameMissing) WasteImportProblem.kindNameMissing,
      if (choiceOf(label).nameTooLong) WasteImportProblem.kindNameTooLong,
    ],
    if (preview.blocking.isNotEmpty && !skipBlocked)
      WasteImportProblem.blockedNotSkipped,
  };

  /// The same decisions for a preview that was fetched again: a wording
  /// it still has keeps its choice among the kinds that are [known] now,
  /// a new one starts as any does.
  WasteImportDraft carriedTo(WasteImportPreview fresh, Set<int> known) =>
      WasteImportDraft(
        preview: fresh,
        name: name,
        // What cannot be read may be something else now.
        skipBlocked:
            skipBlocked &&
            _keys(fresh.blocking).difference(_keys(preview.blocking)).isEmpty,
        choices: {
          for (final label in fresh.labels)
            label.key:
                choices[label.key]?.among(known) ??
                WasteLabelChoice.startingFor(label, known),
        },
      );

  /// The same decisions among the kinds that are [known] now, where the
  /// device held the kinds [before]. A choice loses a kind that is gone.
  /// A wording that still stands as it started starts again: a kind the
  /// device learns of late is chosen as if it had been there, instead of
  /// being made a second time.
  WasteImportDraft among(Set<int> known, {required Set<int> before}) =>
      copyWith(
        choices: {
          for (final label in preview.labels)
            label.key: switch (choices[label.key]) {
              final choice?
                  when choice != WasteLabelChoice.startingFor(label, before) =>
                choice.among(known),
              _ => WasteLabelChoice.startingFor(label, known),
            },
        },
      );

  WasteImportDraft copyWith({
    String? name,
    bool? skipBlocked,
    Map<String, WasteLabelChoice>? choices,
  }) => WasteImportDraft(
    preview: preview,
    choices: choices ?? this.choices,
    name: name ?? this.name,
    skipBlocked: skipBlocked ?? this.skipBlocked,
  );

  WasteImportDraft withChoice(String key, WasteLabelChoice choice) =>
      copyWith(choices: {...choices, key: choice});

  /// What the server gets beside the file.
  Map<String, dynamic> get decisions => {
    if (!again) 'name': trimmedName,
    'mappings': [
      for (final label in preview.labels) choiceOf(label).decision(label.key),
    ],
    'skip_event_keys': [
      if (skipBlocked)
        for (final block in preview.blocking) block.eventKey,
    ],
    'preview_digest': preview.digest,
    if (again) 'expected_version': preview.expectedVersion,
  };

  /// The whole body for the file [ics]. A calendar with an address has
  /// no file: the server fetches it itself.
  Map<String, dynamic> body(String? ics) => {'ics': ?ics, ...decisions};

  /// Tells two contents apart: the same one sent again is the same try.
  String get print => jsonEncode(decisions);
}

Set<String> _keys(List<WasteImportBlock> blocks) => {
  for (final block in blocks) block.eventKey,
};

/// What reading in a calendar came to.
class WasteImportResult {
  const WasteImportResult({
    required this.sourceName,
    this.added = 0,
    this.changed = 0,
    this.removed = 0,
    this.coalesced = 0,
  });

  final String sourceName;
  final int added;
  final int changed;
  final int removed;

  /// How many of its collections fall on a day another calendar, a rhythm
  /// or an entry names for the same kind already.
  final int coalesced;

  /// The answer of a commit route; `null` where it is none.
  static WasteImportResult? fromJson(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! Map<String, dynamic>) return null;
    final source = data['source'];
    final diff = data['diff'];
    if (source is! Map<String, dynamic> || diff is! Map<String, dynamic>) {
      return null;
    }
    final name = source['name'];
    int number(String field) {
      final value = diff[field];
      return value is int ? value : 0;
    }

    return WasteImportResult(
      sourceName: name is String ? name : '',
      added: number('added'),
      changed: number('changed'),
      removed: number('removed'),
      coalesced: number('coalesced'),
    );
  }
}
