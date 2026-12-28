import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/waste/waste_import.dart';
import 'package:yuvomi_mobile/core/waste/waste_pickups.dart';
import 'package:yuvomi_mobile/core/waste/waste_sources.dart';

/// The calendars a household has read in, what the server makes of a
/// calendar file, and what the person decides about it.
void main() {
  Map<String, dynamic> source({
    int id = 1,
    String kind = 'file',
    String name = 'Abfuhr 2027',
    Object? needsMapping = 0,
    String? error,
    bool needsRefresh = false,
  }) => {
    'id': id,
    'kind': kind,
    'name': name,
    'content_hash': 'b9b6',
    'version': 2,
    'coverage_start': '2026-12-14',
    'coverage_end': '2027-01-20',
    'last_import_at': '2026-12-09T19:49:12Z',
    'last_error': error,
    'url': kind == 'url' ? 'https://example.org/a.ics' : null,
    'needs_mapping': needsMapping,
    'needs_refresh': needsRefresh,
  };

  Map<String, dynamic> label(
    String key,
    String original, {
    int count = 1,
    int? suggested,
    List<int> remembered = const [],
    bool ignored = false,
  }) => {
    'normalized_label': key,
    'original_label': original,
    'count': count,
    'sample_summary': original,
    'suggested_type_id': suggested,
    'remembered_type_ids': remembered,
    'remembered_type_id': remembered.isEmpty ? null : remembered.first,
    'remembered_ignored': ignored,
  };

  Map<String, dynamic> answer({
    List<Map<String, dynamic>>? labels,
    List<Map<String, dynamic>> diagnostics = const [],
    int? sourceId,
    int? version,
  }) => {
    'data': {
      'digest': 'e2a0',
      'coverage': {'start': '2026-12-14', 'end': '2027-01-13'},
      'counts': {'events': 9, 'candidates': 8, 'distinct_labels': 3},
      'diagnostics': diagnostics,
      'labels':
          labels ??
          [
            label('gelber sack', 'Gelber Sack', count: 2),
            label('restmüll', 'Restmüll', count: 3, suggested: 1),
            label('weihnachtsbaum', 'Weihnachtsbaum'),
          ],
      'candidates': const [],
      'source_id': sourceId,
      'expected_version': version,
    },
  };

  group('a calendar that was read in', () {
    test('names where it is from, what it covers and how it stands', () {
      final file = WasteSource.fromRow(source())!;
      expect(file.name, 'Abfuhr 2027');
      expect(file.fromUrl, isFalse);
      expect(file.version, 2);
      expect(file.coverageStart, DateTime.utc(2026, 12, 14));
      expect(file.coverageEnd, DateTime.utc(2027, 1, 20));
      expect(file.lastImport, DateTime.utc(2026, 12, 9, 19, 49, 12));
      expect(file.needsRefresh, isFalse);
      expect(file.needsMapping, isFalse);
      expect(file.fetchProblem, isNull);
      expect(wasteRowId(source(id: 7)), 'source:7');

      expect(WasteSource.fromRow(source(kind: 'url'))!.fromUrl, isTrue);
      expect(
        WasteSource.fromRow(source(kind: 'url', needsMapping: 1))!.needsMapping,
        isTrue,
      );
      expect(
        WasteSource.fromRow(source(kind: 'url', error: 'HTTP 500'))!
            .fetchProblem,
        WasteFetchProblem.other,
      );
      expect(
        WasteSource.fromRow(source(needsRefresh: true))!.needsRefresh,
        isTrue,
      );
    });

    test('is told from the other rows, and the calendars come by name', () {
      final sources = wasteSourcesOf([
        source(id: 3, name: 'Stadt'),
        source(id: 2, name: 'abfuhr'),
        source(id: 1, name: 'Stadt'),
        source(id: 9, kind: 'feed'),
        // A kind of waste and a rhythm.
        {'id': 4, 'name': 'Glas', 'sort_order': 0},
        {'id': 5, 'type_id': 4, 'recurrence_kind': 'weekly'},
      ]);

      expect([for (final s in sources) s.id], [2, 1, 3]);
    });

    test('is named by the collections it brought', () {
      final pickup = WastePickupDay.fromRow({
        'key': '1:2026-12-14',
        'date_key': '2026-12-14',
        'type_id': 1,
        'type_name': 'Restmüll',
        'origins': [
          {'kind': 'import', 'source_id': 1, 'source_name': 'Abfuhr 2027'},
          {'kind': 'import', 'source_id': 2},
        ],
      })!;

      expect(pickup.origins.first.kind, WasteOriginKind.import);
      expect(pickup.origins.first.sourceName, 'Abfuhr 2027');
      expect(pickup.origins.last.sourceName, isNull);
    });
  });

  group('a calendar file', () {
    test('is read as UTF-8 without the mark some programs put first', () {
      expect(
        decodeCalendar([0xEF, 0xBB, 0xBF, ...utf8.encode('BEGIN:Müll')]),
        'BEGIN:Müll',
      );
      expect(decodeCalendar([0x41, 0xFF, 0x42]), 'A�B');
    });

    test('lends its name to the calendar', () {
      expect(calendarNameOf('Abfuhr 2027.ics'), 'Abfuhr 2027');
      expect(calendarNameOf(' kalender '), 'kalender');
      expect(calendarNameOf('.ics'), '.ics');
      expect(calendarNameOf('${'a' * 120}.ics'), 'a' * 120);
      expect(calendarNameOf('${'a' * 170}.ics'), 'a' * 150);
    });
  });

  group('a preview', () {
    test('names days, wordings and what was left out', () {
      final preview = WasteImportPreview.fromJson(
        answer(
          diagnostics: [
            {
              'severity': 'blocking',
              'code': 'unbounded_recurrence',
              'event_key': 'uid:u1',
              'name': 'Glas',
              'message': 'English',
            },
            {'severity': 'info', 'code': 'cancelled_excluded', 'count': 2},
            {'severity': 'blocking', 'code': 'no_key'},
          ],
        ),
      )!;

      expect(preview.digest, 'e2a0');
      expect(preview.coverageStart, DateTime.utc(2026, 12, 14));
      expect(preview.coverageEnd, DateTime.utc(2027, 1, 13));
      expect(preview.events, 9);
      expect(preview.pickups, 8);
      expect(
        [for (final l in preview.labels) l.label],
        ['Gelber Sack', 'Restmüll', 'Weihnachtsbaum'],
      );
      expect(preview.labels[1].suggested, 1);
      expect(preview.labels[1].count, 3);
      expect(preview.blocking.single.eventKey, 'uid:u1');
      expect(preview.blocking.single.name, 'Glas');
      expect(preview.notes.single.code, 'cancelled_excluded');
      expect(preview.notes.single.count, 2);
      expect(preview.sourceId, isNull);
    });

    test('of a calendar that exists names it and its version', () {
      final preview = WasteImportPreview.fromJson(
        answer(sourceId: 4, version: 3),
      )!;

      expect(preview.sourceId, 4);
      expect(preview.expectedVersion, 3);
    });

    test('names every kind the server speaks of', () {
      final preview = WasteImportPreview.fromJson(
        answer(
          labels: [
            label('bio', 'Bio', suggested: 3, remembered: [2, 9]),
            label('restmüll', 'Restmüll', suggested: 1),
            label('glas', 'Glas'),
          ],
        ),
      )!;

      expect(preview.kinds, {1, 2, 3, 9});
    });

    test('that is none is not read', () {
      expect(WasteImportPreview.fromJson(null), isNull);
      expect(
        WasteImportPreview.fromJson({'data': <String, dynamic>{}}),
        isNull,
      );
      expect(
        WasteImportPreview.fromJson({
          'data': {'digest': 'x'},
        }),
        isNull,
      );
    });
  });

  group('a wording', () {
    WasteLabelChoice start(
      Map<String, dynamic> row, [
      Set<int> known = const {1, 2},
    ]) => WasteLabelChoice.startingFor(WasteImportLabel.of(row)!, known);

    test('starts with what held the last time', () {
      final again = start(
        label('bio', 'Bio', suggested: 1, remembered: [2, 1]),
      );
      expect(again.typeIds, {1, 2});
      expect(again.createNew, isFalse);

      final left = start(label('baum', 'Baum', suggested: 1, ignored: true));
      expect(left.ignored, isTrue);
      // Switched on, the new kind has a name to start with.
      expect(left.newName, 'Baum');
    });

    test('of which a remembered kind is gone starts with the rest, or '
        'with the kind of the same name', () {
      expect(start(label('bio', 'Bio', remembered: [2, 7])).typeIds, {2});
      final same = start(label('bio', 'Bio', suggested: 1, remembered: [7]));
      expect(same.typeIds, {1});
      expect(same.createNew, isFalse);
    });

    test('starts with the kind of the same name, else as a new kind '
        'called like it', () {
      expect(start(label('restmüll', 'Restmüll', suggested: 1)).typeIds, {1});

      final fresh = start(label('gelber sack', ' Gelber Sack '));
      expect(fresh.typeIds, isEmpty);
      expect(fresh.createNew, isTrue);
      expect(fresh.newName, 'Gelber Sack');
      // The kind of the same name is one the device does not hold.
      expect(start(label('x', 'X', suggested: 9)).createNew, isTrue);
      expect(start(label('long', 'a' * 130)).newName, 'a' * 100);
    });

    test('says what it decides', () {
      expect(const WasteLabelChoice().decision('baum'), {
        'normalized_label': 'baum',
        'ignored': true,
      });
      expect(const WasteLabelChoice(typeIds: {4, 1}).decision('bio'), {
        'normalized_label': 'bio',
        'type_ids': [1, 4],
      });
      expect(
        const WasteLabelChoice(
          createNew: true,
          newName: ' Gelber Sack ',
        ).decision('gelber sack'),
        {
          'normalized_label': 'gelber sack',
          'new_type': {'name': 'Gelber Sack'},
        },
      );
      expect(
        const WasteLabelChoice(
          typeIds: {1},
          createNew: true,
          newName: 'Bio',
        ).decision('bio + rest'),
        {
          'normalized_label': 'bio + rest',
          'type_ids': [1],
          'new_type': {'name': 'Bio'},
        },
      );
    });

    test('loses a kind that is gone; without any left it is a new kind '
        'again', () {
      const two = WasteLabelChoice(typeIds: {1, 2}, newName: 'Bio');
      expect(two.among({1, 2}), same(two));
      expect(two.among({2}).typeIds, {2});
      expect(two.among({2}).createNew, isFalse);
      final none = two.among({5});
      expect(none.typeIds, isEmpty);
      expect(none.createNew, isTrue);
      expect(none.newName, 'Bio');
    });

    test('is the same as another that chooses the same', () {
      const one = WasteLabelChoice(typeIds: {1, 2}, newName: 'Bio');
      expect(one, const WasteLabelChoice(typeIds: {2, 1}, newName: 'Bio'));
      expect(one, isNot(const WasteLabelChoice(typeIds: {1}, newName: 'Bio')));
      expect(one, isNot(one.copyWith(createNew: true)));
      expect(one, isNot(one.copyWith(newName: 'Biotonne')));
    });

    test('needs a name for a new kind, not too long', () {
      expect(
        const WasteLabelChoice(createNew: true, newName: ' ').nameMissing,
        isTrue,
      );
      expect(const WasteLabelChoice(newName: '').nameMissing, isFalse);
      expect(
        WasteLabelChoice(createNew: true, newName: 'a' * 101).nameTooLong,
        isTrue,
      );
    });
  });

  group('a draft', () {
    final preview = WasteImportPreview.fromJson(answer())!;
    final blocked = WasteImportPreview.fromJson(
      answer(
        diagnostics: [
          {
            'severity': 'blocking',
            'code': 'unbounded_recurrence',
            'event_key': 'uid:u1',
            'name': 'Glas',
          },
        ],
      ),
    )!;

    test('of a new calendar sends name, decisions and the mark of the '
        'preview', () {
      final draft = WasteImportDraft.starting(
        preview,
        {1},
        name: ' Abfuhr 2027 ',
      ).withChoice('weihnachtsbaum', const WasteLabelChoice());

      expect(draft.problems, isEmpty);
      expect(draft.again, isFalse);
      // Two and three days; the tree is left out.
      expect(draft.taken, 5);
      expect(draft.body('ICS'), {
        'ics': 'ICS',
        'name': 'Abfuhr 2027',
        'mappings': [
          {
            'normalized_label': 'gelber sack',
            'new_type': {'name': 'Gelber Sack'},
          },
          {
            'normalized_label': 'restmüll',
            'type_ids': [1],
          },
          {'normalized_label': 'weihnachtsbaum', 'ignored': true},
        ],
        'skip_event_keys': <String>[],
        'preview_digest': 'e2a0',
      });
    });

    test('of a calendar that exists sends its version and no name', () {
      final draft = WasteImportDraft.starting(
        WasteImportPreview.fromJson(answer(sourceId: 4, version: 3))!,
        {1},
      );

      expect(draft.again, isTrue);
      expect(draft.problems, isEmpty);
      final body = draft.body('ICS');
      expect(body.containsKey('name'), isFalse);
      expect(body['expected_version'], 3);
    });

    test('says what is in the way', () {
      final start = WasteImportDraft.starting(blocked, {1});
      expect(start.problems, {
        WasteImportProblem.nameMissing,
        WasteImportProblem.blockedNotSkipped,
      });

      final named = start.copyWith(name: 'Abfuhr', skipBlocked: true);
      expect(named.problems, isEmpty);
      expect(named.body('ICS')['skip_event_keys'], ['uid:u1']);
      expect(named.copyWith(name: 'a' * 150).problems, isEmpty);
      expect(named.copyWith(name: 'a' * 151).problems, {
        WasteImportProblem.nameTooLong,
      });
      expect(
        named
            .withChoice(
              'gelber sack',
              const WasteLabelChoice(createNew: true, newName: ''),
            )
            .problems,
        {WasteImportProblem.kindNameMissing},
      );
      expect(
        named
            .withChoice(
              'gelber sack',
              WasteLabelChoice(createNew: true, newName: 'a' * 101),
            )
            .problems,
        {WasteImportProblem.kindNameTooLong},
      );
    });

    test('tells one content from another', () {
      final draft = WasteImportDraft.starting(preview, {1}, name: 'Abfuhr');

      expect(draft.copyWith(name: 'Abfuhr ').print, draft.print);
      expect(draft.copyWith(name: 'Stadt').print, isNot(draft.print));
      expect(
        draft.withChoice('restmüll', const WasteLabelChoice()).print,
        isNot(draft.print),
      );
    });

    test('is carried to a preview made again: decisions stay, a new '
        'wording starts as any, a kind that is gone drops out', () {
      final draft = WasteImportDraft.starting(preview, {1, 2}, name: 'Abfuhr')
          .withChoice('gelber sack', const WasteLabelChoice(typeIds: {2}))
          .withChoice('restmüll', const WasteLabelChoice(typeIds: {1, 2}))
          .withChoice('weihnachtsbaum', const WasteLabelChoice());
      final fresh = WasteImportPreview.fromJson(
        answer(
          labels: [
            label('gelber sack', 'Gelber Sack', count: 3),
            label('restmüll', 'Restmüll', count: 3, suggested: 1),
            label('schadstoff', 'Schadstoff'),
            label('weihnachtsbaum', 'Weihnachtsbaum'),
          ],
        ),
      )!;

      final carried = draft.carriedTo(fresh, {1});

      expect(carried.name, 'Abfuhr');
      expect(carried.preview, same(fresh));
      // Kind 2 is gone: the sack is a new kind again, the rest keeps 1.
      expect(carried.choices['gelber sack']!.createNew, isTrue);
      expect(carried.choices['gelber sack']!.typeIds, isEmpty);
      expect(carried.choices['restmüll']!.typeIds, {1});
      expect(carried.choices['schadstoff']!.newName, 'Schadstoff');
      expect(carried.choices['weihnachtsbaum']!.ignored, isTrue);
    });

    test('follows the kinds as the device learns of them: a wording '
        'nobody decided about starts again, a decision stays', () {
      final late = WasteImportPreview.fromJson(
        answer(
          labels: [
            label('bio', 'Bio', remembered: [2, 9]),
            label('gelber sack', 'Gelber Sack', suggested: 9),
            label('restmüll', 'Restmüll', suggested: 9),
            label('weihnachtsbaum', 'Weihnachtsbaum', suggested: 9),
          ],
        ),
      )!;
      // Kind 9 is not held yet: its wordings start as new kinds.
      final draft = WasteImportDraft.starting(late, {1, 2}, name: 'Abfuhr');
      expect(draft.choices['bio']!.typeIds, {2});
      expect(draft.choices['restmüll']!.createNew, isTrue);
      final decided = draft
          .withChoice('gelber sack', const WasteLabelChoice(typeIds: {1}))
          .withChoice('weihnachtsbaum', const WasteLabelChoice());

      final moved = decided.among({1, 2, 9}, before: {1, 2});

      expect(moved.name, 'Abfuhr');
      expect(moved.choices['bio']!.typeIds, {2, 9});
      expect(moved.choices['restmüll']!.typeIds, {9});
      expect(moved.choices['restmüll']!.createNew, isFalse);
      expect(moved.choices['gelber sack']!.typeIds, {1});
      expect(moved.choices['weihnachtsbaum']!.ignored, isTrue);

      // And back: a kind that goes drops out of what was decided, too.
      final back = moved.among({2}, before: {1, 2, 9});
      expect(back.choices['bio']!.typeIds, {2});
      expect(back.choices['restmüll']!.createNew, isTrue);
      expect(back.choices['gelber sack']!.typeIds, isEmpty);
      expect(back.choices['gelber sack']!.createNew, isTrue);
      expect(back.choices['weihnachtsbaum']!.ignored, isTrue);
    });

    test('carried on asks again about entries it has not seen', () {
      final agreed = WasteImportDraft.starting(blocked, {
        1,
      }).copyWith(skipBlocked: true);

      expect(agreed.carriedTo(blocked, {1}).skipBlocked, isTrue);
      expect(agreed.carriedTo(preview, {1}).skipBlocked, isTrue);
      final more = WasteImportPreview.fromJson(
        answer(
          diagnostics: [
            {
              'severity': 'blocking',
              'code': 'unsupported_rdate',
              'event_key': 'uid:rd',
              'name': 'Papier',
            },
          ],
        ),
      )!;
      expect(agreed.carriedTo(more, {1}).skipBlocked, isFalse);
    });
  });

  test('what reading in came to is read from the answer', () {
    final result = WasteImportResult.fromJson({
      'data': {
        'source': {'id': 1, 'name': 'Abfuhr 2027', 'version': 2},
        'diff': {'added': 2, 'changed': 1, 'removed': 3, 'coalesced': 4},
      },
    })!;

    expect(result.sourceName, 'Abfuhr 2027');
    expect(
      [result.added, result.changed, result.removed, result.coalesced],
      [2, 1, 3, 4],
    );
    expect(WasteImportResult.fromJson({'data': <String, dynamic>{}}), isNull);
  });
}
