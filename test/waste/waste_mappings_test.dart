import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/waste/waste_mappings.dart';

/// What the wordings of a calendar stand for, and the profile that
/// carries it.
void main() {
  Map<String, dynamic> row(
    int id,
    String label, {
    List<int> types = const [],
  }) => {
    'id': id,
    'source_id': 6,
    'original_label': label,
    'normalized_label': label.toLowerCase(),
    'created_at': '2026-12-09T21:14:25Z',
    'updated_at': '2026-12-09T21:14:25Z',
    'type_ids': types,
    'type_id': types.isEmpty ? null : types.first,
    'ignored': types.isEmpty,
  };

  group('the mappings of a calendar', () {
    test('are read from the answer of the server, in its order', () {
      final mappings = wasteMappingsOf({
        'data': {
          'id': 6,
          'name': 'Abfuhr 2027',
          'mappings': [
            row(17, 'Bio + Papier', types: [2, 8]),
            row(18, 'Biotonne', types: [8]),
            row(21, 'Weihnachtsbaum'),
            'nonsense',
            {'id': 'x'},
          ],
        },
      })!;

      expect(mappings.map((m) => m.id), [17, 18, 21]);
      expect(mappings.first.label, 'Bio + Papier');
      expect(mappings.first.key, 'bio + papier');
      expect(mappings.first.typeIds, {2, 8});
      // Not read in.
      expect(mappings.last.typeIds, isEmpty);
    });

    test('of a calendar nothing was read in from are none', () {
      expect(
        wasteMappingsOf({
          'data': {'id': 6, 'mappings': <Object?>[]},
        }),
        isEmpty,
      );
    });

    test('are not made up from an answer that holds none', () {
      expect(wasteMappingsOf(null), isNull);
      expect(wasteMappingsOf({'data': <Object?>[]}), isNull);
      expect(
        wasteMappingsOf({
          'data': {'id': 6},
        }),
        isNull,
      );
    });

    test('fall back on the compared wording where the written one is '
        'missing', () {
      final mapping = WasteMapping.fromRow({
        'id': 3,
        'normalized_label': 'papier',
        'type_ids': [2, 'x'],
      })!;
      expect(mapping.label, 'papier');
      expect(mapping.typeIds, {2});
    });

    test('go to the server as kinds, or as left out', () {
      expect(wasteMappingBody({8, 2}), {
        'type_ids': [2, 8],
      });
      expect(wasteMappingBody({}), {'ignored': true});
    });
  });

  group('the draft of the mappings', () {
    const both = WasteMapping(
      id: 17,
      key: 'bio + papier',
      label: 'Bio + Papier',
      typeIds: {2, 8},
    );
    const paper = WasteMapping(
      id: 20,
      key: 'papier',
      label: 'Papier',
      typeIds: {2},
    );
    const tree = WasteMapping(
      id: 21,
      key: 'weihnachtsbaum',
      label: 'Weihnachtsbaum',
    );
    const draft = WasteMappingsDraft([both, paper, tree]);

    /// What is to be sent, readable: the mapping and its kinds in order.
    List<String> sent(WasteMappingsDraft draft) => [
      for (final change in draft.changes)
        '${change.id}: ${(change.typeIds.toList()..sort()).join(' ')}',
    ];

    test('starts with what the server holds and nothing to send', () {
      expect(draft.typesOf(both), {2, 8});
      expect(draft.typesOf(tree), isEmpty);
      expect(draft.changed, isFalse);
      expect(draft.changes, isEmpty);
    });

    test('takes a kind more, a kind less and none at all', () {
      final next = draft.toggled(21, 8).toggled(17, 2).toggled(20, 2);

      expect(next.typesOf(tree), {8});
      expect(next.typesOf(both), {8});
      expect(next.typesOf(paper), isEmpty);
      expect(next.changed, isTrue);
      // In the order of the list.
      expect(sent(next), ['17: 8', '20: ', '21: 8']);
      // The draft it came from is as it was.
      expect(draft.changes, isEmpty);
    });

    test('counts a way back to what the server holds as no change', () {
      final next = draft.toggled(17, 2).toggled(21, 8).toggled(17, 2);

      expect(next.typesOf(both), {2, 8});
      expect(next.changes.map((c) => c.id), [21]);
      expect(next.toggled(21, 8).changed, isFalse);
    });

    test('ignores a mapping it does not hold', () {
      expect(draft.toggled(99, 1).changed, isFalse);
    });

    test('carries what is not saved yet over what the server holds '
        'now', () {
      final chosen = draft.toggled(17, 2).toggled(20, 1).toggled(21, 8);
      // The first one is saved; the kind 1 is gone; the tree mapping is
      // gone.
      final fresh = [
        const WasteMapping(
          id: 17,
          key: 'bio + papier',
          label: 'Bio + Papier',
          typeIds: {8},
        ),
        paper,
      ];

      final next = chosen.carriedTo(fresh, {2, 8});

      expect(next.mappings, fresh);
      expect(next.typesOf(fresh.first), {8});
      // {1, 2} without the kind that is gone is what the server holds.
      expect(next.typesOf(paper), {2});
      expect(next.changes, isEmpty);

      final kept = chosen.carriedTo(fresh, {1, 2, 8});
      expect(sent(kept), ['20: 1 2']);
    });
  });

  group('the preview of a mapping profile', () {
    Map<String, dynamic> entry(
      String pattern,
      String type,
      String status, {
      String? label,
    }) => {
      'pattern': pattern,
      'type_name': type,
      'mapping_id': label == null ? null : 20,
      'original_label': label,
      'resolved_type_id': 2,
      'status': status,
    };

    test('names every entry, how it stands and how many change '
        'something', () {
      final preview = WasteProfilePreview.fromJson({
        'data': {
          'source_id': 6,
          'entries': [
            entry('papier', 'papier', 'applicable', label: 'Papier'),
            entry('biotonne', 'Biotonne', 'unchanged', label: 'Biotonne'),
            entry('sperrmüll', 'Papier', 'unmatched_pattern'),
            entry('gelbe tonne', 'Restmüll', 'unmatched_type', label: 'G'),
            entry('glas', 'Glas', 'ambiguous_type', label: 'Glas'),
            entry('neu', 'Neu', 'something_new'),
            'nonsense',
          ],
          'applicable_count': 1,
          'profile_digest': 'd1',
        },
      })!;

      expect(preview.applicable, 1);
      expect(preview.digest, 'd1');
      expect(preview.entries.map((e) => e.status), [
        WasteProfileStatus.applicable,
        WasteProfileStatus.unchanged,
        WasteProfileStatus.unmatchedPattern,
        WasteProfileStatus.unmatchedType,
        WasteProfileStatus.ambiguousType,
        WasteProfileStatus.other,
      ]);
      expect(preview.entries.first.label, 'Papier');
      expect(preview.entries.first.typeName, 'papier');
      // The calendar does not know it: as the profile names it.
      expect(preview.entries[2].label, 'sperrmüll');
    });

    test('is none without the mark of the profile', () {
      expect(WasteProfilePreview.fromJson(null), isNull);
      expect(
        WasteProfilePreview.fromJson({
          'data': {'entries': <Object?>[]},
        }),
        isNull,
      );
      expect(
        WasteProfilePreview.fromJson({
          'data': {'profile_digest': 'd1'},
        }),
        isNull,
      );
    });

    test('counts for itself where the server names no number', () {
      final preview = WasteProfilePreview.fromJson({
        'data': {
          'entries': [
            entry('a', 'A', 'applicable'),
            entry('b', 'B', 'applicable'),
            entry('c', 'C', 'unchanged'),
          ],
          'profile_digest': 'd1',
        },
      })!;
      expect(preview.applicable, 2);
    });
  });

  group('a mapping profile file', () {
    final profile = {
      'version': 1,
      'source_name': 'Abfuhr 2027',
      'mappings': [
        {'pattern': 'papier', 'type_name': 'Papier'},
      ],
    };

    test('is read as the object the server takes', () {
      expect(decodeWasteProfile(utf8.encode(jsonEncode(profile))), profile);
      // With the mark some programs put first.
      expect(
        decodeWasteProfile(utf8.encode('﻿${jsonEncode(profile)}')),
        profile,
      );
    });

    test('that is no profile is none', () {
      expect(decodeWasteProfile(utf8.encode('BEGIN:VCALENDAR')), isNull);
      expect(decodeWasteProfile(utf8.encode('[1, 2]')), isNull);
      expect(decodeWasteProfile(utf8.encode('{"version": 1}')), isNull);
      expect(decodeWasteProfile(utf8.encode('{"mappings": "none"}')), isNull);
      expect(decodeWasteProfile(const []), isNull);
    });

    test('is read from the device, up to a size', () async {
      final directory = await Directory.systemTemp.createTemp('profile');
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/profil.json');
      await file.writeAsString(jsonEncode(profile));

      expect(await readWasteProfileFile(file.path), profile);
      expect(await readWasteProfileFile('${directory.path}/none'), isNull);

      await file.writeAsString(
        jsonEncode({...profile, 'filler': 'x' * wasteProfileMaxBytes}),
      );
      expect(await readWasteProfileFile(file.path), isNull);
    });

    test('is called like the web app calls it', () {
      expect(
        wasteProfileFileName('Abfuhr 2027'),
        'waste-mapping-profile-abfuhr-2027.json',
      );
      expect(
        wasteProfileFileName('Müll & Co.'),
        'waste-mapping-profile-m-ll-co-.json',
      );
      expect(wasteProfileFileName(''), 'waste-mapping-profile-source.json');
    });
  });
}
