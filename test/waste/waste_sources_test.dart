import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/waste/waste_sources.dart';

/// A calendar the server fetches from an address: how it stands, what
/// fetching it came to, and what the app sends to subscribe to one.
void main() {
  Map<String, dynamic> row({
    int id = 1,
    int version = 2,
    Object? needsMapping = 0,
    String? error,
    String? reason,
    Object? params,
    bool withUrl = true,
  }) => {
    'id': id,
    'kind': 'url',
    'name': 'Stadtwerke',
    'content_hash': version == 0 ? '' : '9c22',
    'version': version,
    'coverage_start': version == 0 ? null : '2026-12-16',
    'coverage_end': version == 0 ? null : '2026-12-29',
    'last_import_at': '2026-12-09T20:33:46Z',
    'last_success_at': version == 0 ? null : '2026-12-09T20:33:17Z',
    'refresh_interval_minutes': 1440,
    'next_attempt_at': needsMapping == 1 ? null : '2026-12-10T20:33:46Z',
    'consecutive_failures': error == null ? 0 : 2,
    'needs_mapping': needsMapping,
    'needs_refresh': version == 0,
    if (withUrl) ...{
      'url': 'https://example.org/abfuhr.ics',
      'last_error': error,
      'last_error_reason': reason,
      'last_error_params': params,
    },
  };

  group('a subscribed calendar', () {
    test('names its address, how often it is fetched and when next', () {
      final source = WasteSource.fromRow(row())!;

      expect(source.fromUrl, isTrue);
      expect(source.url, 'https://example.org/abfuhr.ics');
      expect(source.refreshMinutes, 1440);
      expect(source.nextAttempt, DateTime.utc(2026, 12, 10, 20, 33, 46));
      // A fetch that filed nothing is no import.
      expect(source.lastImport, DateTime.utc(2026, 12, 9, 20, 33, 17));
      expect(source.everRead, isTrue);
      expect(source.needsMapping, isFalse);
      expect(source.fetchProblem, isNull);
    });

    test('nothing was read in from yet says so', () {
      final source = WasteSource.fromRow(row(version: 0))!;

      expect(source.everRead, isFalse);
      expect(source.lastImport, isNull);
      expect(source.coverageStart, isNull);
      expect(source.needsRefresh, isTrue);
    });

    test('that names something undecided waits for it', () {
      final source = WasteSource.fromRow(row(needsMapping: 1))!;

      expect(source.needsMapping, isTrue);
      expect(source.nextAttempt, isNull);
    });

    test('says why its last fetch failed', () {
      WasteSource failed(String? reason, [Object? params]) =>
          WasteSource.fromRow(
            row(error: 'Fetch failed.', reason: reason, params: params),
          )!;

      expect(
        failed('waste_source_fetch_unreachable').fetchProblem,
        WasteFetchProblem.unreachable,
      );
      expect(
        failed('waste_source_fetch_blocked').fetchProblem,
        WasteFetchProblem.blocked,
      );
      final status = failed('waste_source_fetch_http_status', {'status': 404});
      expect(status.fetchProblem, WasteFetchProblem.status);
      expect(status.failedStatus, 404);
      expect(
        failed('waste_source_fetch_too_large', {'limit_mb': 5}).fetchProblem,
        WasteFetchProblem.tooLarge,
      );
      expect(
        failed('waste_source_fetch_no_events').fetchProblem,
        WasteFetchProblem.noEvents,
      );
      // A failure of an older server, or one the app has no words for.
      expect(failed(null).fetchProblem, WasteFetchProblem.other);
      expect(
        failed('waste_import_label_cap_exceeded').fetchProblem,
        WasteFetchProblem.other,
      );
      // A status that belongs to an earlier failure is not said.
      expect(
        WasteSource.fromRow(row(params: {'status': 404}))!.failedStatus,
        isNull,
      );
    });

    test('keeps address and cause from an account that may only read', () {
      final source = WasteSource.fromRow(row(needsMapping: 1, withUrl: false))!;

      expect(source.url, isNull);
      expect(source.fetchProblem, isNull);
      expect(source.needsMapping, isTrue);
    });
  });

  group('what fetching an address came to', () {
    Map<String, dynamic> answer(
      String outcome, {
      Map<String, dynamic>? more,
      Map<String, dynamic>? source,
    }) => {
      'data': {'source': source ?? row(), 'outcome': outcome, ...?more},
    };

    test('is read in every outcome', () {
      final committed = WasteRefresh.fromJson(
        answer(
          'committed',
          more: {
            'diff': {'added': 1, 'changed': 2, 'removed': 3, 'coalesced': 0},
          },
        ),
      )!;
      expect(committed.outcome, WasteRefreshOutcome.committed);
      expect(
        (committed.added, committed.changed, committed.removed),
        (1, 2, 3),
      );
      expect(committed.source.name, 'Stadtwerke');
      expect(committed.problem, isNull);

      expect(
        WasteRefresh.fromJson(answer('unchanged'))!.outcome,
        WasteRefreshOutcome.unchanged,
      );

      final open = WasteRefresh.fromJson(
        answer(
          'needs_mapping',
          source: row(version: 0, needsMapping: 1),
          more: {
            'preview': {'digest': 'd'},
          },
        ),
      )!;
      expect(open.outcome, WasteRefreshOutcome.needsMapping);
      expect(open.source.needsMapping, isTrue);
      expect(open.source.fromUrl, isTrue);

      final failed = WasteRefresh.fromJson(
        answer(
          'error',
          more: {
            'reason': 'waste_source_fetch_http_status',
            'params': {'status': 503},
          },
        ),
      )!;
      expect(failed.outcome, WasteRefreshOutcome.failed);
      expect(failed.problem, WasteFetchProblem.status);
    });

    test('is none without a calendar or with an outcome the app does not '
        'know', () {
      expect(WasteRefresh.fromJson(null), isNull);
      expect(WasteRefresh.fromJson({'data': <String, dynamic>{}}), isNull);
      expect(WasteRefresh.fromJson(answer('later')), isNull);
      expect(
        WasteRefresh.fromJson({
          'data': {'outcome': 'unchanged'},
        }),
        isNull,
      );
    });
  });

  group('a calendar to subscribe to', () {
    const draft = WasteUrlDraft(
      name: ' Stadtwerke ',
      url: ' https://example.org/abfuhr.ics ',
    );

    test('sends name, address and how often to fetch', () {
      expect(draft.problems, isEmpty);
      expect(draft.body, {
        'name': 'Stadtwerke',
        'url': 'https://example.org/abfuhr.ics',
        'refresh_interval_minutes': 1440,
      });
      expect(draft.copyWith(minutes: 60).body['refresh_interval_minutes'], 60);
      expect(wasteRefreshChoices, contains(wasteRefreshDefault));
    });

    test('wants a name and an address of the web', () {
      expect(const WasteUrlDraft().problems, {
        WasteUrlProblem.nameMissing,
        WasteUrlProblem.urlMissing,
      });
      // What the sheet starts with is no address yet.
      expect(draft.copyWith(url: 'https://').problems, {
        WasteUrlProblem.urlMissing,
      });
      for (final url in [
        'abfuhr',
        'example.org/a.ics',
        'ftp://example.org/a',
      ]) {
        expect(draft.copyWith(url: url).problems, {
          WasteUrlProblem.urlInvalid,
        }, reason: url);
      }
      // Whether the server takes it without TLS is for the server to say.
      expect(draft.copyWith(url: 'http://example.org/a.ics').problems, isEmpty);
    });

    test('tells one content from another', () {
      expect(draft.print, draft.copyWith(name: 'Stadtwerke').print);
      expect(draft.print, isNot(draft.copyWith(minutes: 60).print));
      expect(
        draft.print,
        isNot(draft.copyWith(url: 'https://a.example').print),
      );
    });
  });
}
