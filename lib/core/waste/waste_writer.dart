import 'dart:math';

import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import '../areas/day_keys.dart';
import 'waste_import.dart';
import 'waste_mappings.dart';
import 'waste_pickups.dart';
import 'waste_schedules.dart';
import 'waste_sources.dart';
import 'waste_types.dart';

/// The longest note the server takes at a collection entered for one day.
const wastePickupNoteMax = 500;

/// Why a change to a collection did not go through.
enum WasteFailure {
  /// No connection came about. Nothing was sent.
  offline,

  /// The request was sent and no answer came back.
  unanswered,

  /// The server cannot right now.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read the waste area, not write it.
  readOnly,

  /// The account may not read the waste area at all, or not any more.
  noAccess,

  /// The collection, its rhythm or its kind is no longer what the device
  /// holds.
  gone,

  /// A collection is entered for that kind and day already.
  exists,

  /// The kind of waste still has rhythms or collections: it cannot be
  /// deleted, only archived.
  inUse,

  /// The calendar, its file or the kinds of waste are no longer what the
  /// preview showed: it has to be made again.
  stale,

  /// A kind of waste chosen while reading in a calendar is deleted.
  kindGone,

  /// The file holds no calendar entry.
  noEvents,

  /// The file is larger than the server takes.
  tooLarge,

  /// The file holds more entries, days or wordings than the server takes.
  tooMany,

  /// The server could not fetch the calendar from its address: nobody
  /// answers there.
  fetchUnreachable,

  /// The address leads into a private network, where the server does not
  /// go.
  fetchBlocked,

  /// The other side answered the fetch with a status that is no success.
  fetchStatus,

  /// The address gives more than the server takes.
  fetchTooLarge,

  /// What the address gives holds no calendar entry.
  fetchNoEvents,

  /// The address gives what is read in already: there is nothing to
  /// decide and nothing to read in.
  nothingNew,

  /// What was entered is no address of the web.
  urlInvalid,

  /// The server takes only addresses with `https://`.
  urlNotHttps,

  /// The server is fetching this address right now.
  busy,

  /// What was sent as a mapping profile is none.
  profileInvalid,

  /// The server does not take what was entered.
  invalid,

  /// Refused for a reason the app does not know.
  refused,
}

WasteFailure wasteFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? WasteFailure.unanswered
          : WasteFailure.offline;
    case ApiErrorKind.protocol:
      return WasteFailure.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      // The server says 502 where the address of a calendar let it down.
      return switch (error.reason) {
        'waste_source_fetch_unreachable' => WasteFailure.fetchUnreachable,
        'waste_source_fetch_blocked' => WasteFailure.fetchBlocked,
        'waste_source_fetch_http_status' => WasteFailure.fetchStatus,
        'waste_source_fetch_too_large' => WasteFailure.fetchTooLarge,
        'waste_source_fetch_no_events' => WasteFailure.fetchNoEvents,
        _ => WasteFailure.temporary,
      };
    case ApiErrorKind.unauthorized:
      return WasteFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => WasteFailure.readOnly,
        'module_access_denied' => WasteFailure.noAccess,
        _ => WasteFailure.refused,
      };
    case ApiErrorKind.notFound:
      return WasteFailure.gone;
    case ApiErrorKind.rejected:
      if (error.statusCode == 413) return WasteFailure.tooLarge;
      return switch (error.reason) {
        'waste_pickup_exists' => WasteFailure.exists,
        'waste_type_in_use' => WasteFailure.inUse,
        'preview_changed' || 'source_changed' => WasteFailure.stale,
        'waste_source_url_invalid' => WasteFailure.urlInvalid,
        'waste_source_url_not_https' => WasteFailure.urlNotHttps,
        'refresh_in_progress' => WasteFailure.busy,
        'waste_profile_invalid' => WasteFailure.profileInvalid,
        'waste_profile_changed' => WasteFailure.stale,
        'waste_import_no_events' ||
        'waste_import_empty_file' => WasteFailure.noEvents,
        'waste_import_file_too_large' => WasteFailure.tooLarge,
        'waste_import_event_cap_exceeded' ||
        'waste_import_instance_cap_exceeded' ||
        'waste_import_label_cap_exceeded' => WasteFailure.tooMany,
        // The day is no collection of the rhythm any more; the kind is
        // deleted.
        'waste_occurrence_not_found' ||
        'waste_selected_type_not_found' => WasteFailure.gone,
        _ =>
          error.statusCode == 400 ? WasteFailure.invalid : WasteFailure.refused,
      };
  }
}

/// A collection entered for one day, as its sheet holds it.
class PickupDraft {
  const PickupDraft({required this.typeId, required this.day, this.note = ''});

  final int typeId;

  /// UTC midnight of the day in the household's calendar.
  final DateTime day;
  final String note;

  /// Whether the note is longer than the server takes.
  bool get noteTooLong => note.trim().length > wastePickupNoteMax;

  String? get _note => note.trim().isEmpty ? null : note.trim();
}

/// Changes collections and kinds of waste on the server, with a
/// connection only. The days are the server's to work out, and every
/// collection carries the name and colour of its kind, so after every
/// change the device reads again what it holds. Every call answers `null`
/// when it went through.
class WasteWriter {
  WasteWriter({
    required this.api,
    required this.store,
    required this.clock,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
    String Function()? newKey,
  }) : newKey = newKey ?? (() => const Uuid().v4());

  final ApiClient api;
  final AreaStore store;
  final DateTime Function() clock;

  /// Reads the areas again.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Names a try the server has not seen.
  final String Function() newKey;

  String _override(int scheduleId, DateTime originalDay) =>
      '/waste/schedules/$scheduleId/overrides/${dayKey(originalDay)}';

  /// Lays the collection of a rhythm onto [to].
  Future<WasteFailure?> move(WasteOrigin origin, DateTime to) =>
      _replace(origin, to);

  /// Leaves the collection of a rhythm out this once.
  Future<WasteFailure?> skip(WasteOrigin origin) => _replace(origin, null);

  Future<WasteFailure?> _replace(WasteOrigin origin, DateTime? to) async {
    final scheduleId = origin.scheduleId;
    final originalDay = origin.originalDay;
    if (scheduleId == null || originalDay == null) return WasteFailure.gone;
    try {
      // The server asks for the note every time; the app has none to give.
      await api.put(
        _override(scheduleId, originalDay),
        body: {
          'replacement_date': to == null ? null : dayKey(to),
          'note': null,
        },
      );
    } on ApiException catch (error) {
      return _failed(error);
    }
    await _reread();
    return null;
  }

  /// Puts the collection of a rhythm back onto its day, whether it was
  /// moved or skipped. One that is back already is no failure.
  Future<WasteFailure?> reset(int scheduleId, DateTime originalDay) async {
    try {
      await api.delete(_override(scheduleId, originalDay));
    } on ApiException catch (error) {
      if (error.reason != 'waste_override_not_found') return _failed(error);
    }
    await _reread();
    return null;
  }

  /// Enters a collection for one day. [key] names the try: sent again
  /// with the same [draft], the server enters it once.
  Future<WasteFailure?> addPickup(
    PickupDraft draft, {
    required String key,
  }) async {
    final body = {
      'type_id': draft.typeId,
      'date': dayKey(draft.day),
      'note': ?draft._note,
    };
    try {
      try {
        await api.post('/waste/pickups', body: body, idempotencyKey: key);
      } on ApiException catch (error) {
        if (error.reason != 'idempotency_key_reused') rethrow;
        await api.post('/waste/pickups', body: body, idempotencyKey: newKey());
      }
    } on ApiException catch (error) {
      return _failed(error);
    }
    await _reread();
    return null;
  }

  /// What the server holds of the collection [id]: its day and note, which
  /// the list of collections does not carry.
  Future<({PickupDraft? pickup, WasteFailure? failure})> loadPickup(
    int id,
  ) async {
    final Object? answer;
    try {
      answer = await api.get('/waste/pickups/$id');
    } on ApiException catch (error) {
      return (pickup: null, failure: await _failed(error));
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final day = data is Map<String, dynamic> ? parseDayKey(data['date']) : null;
    final type = data is Map<String, dynamic> ? data['type_id'] : null;
    if (data is! Map<String, dynamic> || day == null || type is! int) {
      return (pickup: null, failure: WasteFailure.refused);
    }
    final note = data['note'];
    return (
      pickup: PickupDraft(
        typeId: type,
        day: day,
        note: note is String ? note : '',
      ),
      failure: null,
    );
  }

  /// Writes what the person changed of the collection [id]: [before] is
  /// what its sheet opened with. Nothing is sent where nothing changed.
  Future<WasteFailure?> updatePickup(
    int id,
    PickupDraft before,
    PickupDraft draft,
  ) async {
    final body = <String, dynamic>{
      if (draft.day != before.day) 'date': dayKey(draft.day),
      if (draft._note != before._note) 'note': draft._note,
    };
    if (body.isEmpty) return null;
    try {
      await api.put('/waste/pickups/$id', body: body);
    } on ApiException catch (error) {
      return _failed(error);
    }
    await _reread();
    return null;
  }

  /// Deletes a collection entered for one day. Gone already is what was
  /// asked for.
  Future<WasteFailure?> deletePickup(int id) async {
    try {
      await api.delete('/waste/pickups/$id');
    } on ApiException catch (error) {
      if (error.kind != ApiErrorKind.notFound) return _failed(error);
    }
    await _reread();
    return null;
  }

  /// Files a kind of waste. [key] names the try: sent again with the same
  /// [draft], the server files it once.
  Future<WasteFailure?> addType(
    WasteTypeDraft draft, {
    required String key,
  }) async {
    final body = {
      'name': draft.trimmedName,
      'color': draft.color,
      'icon': ?draft.icon,
    };
    try {
      try {
        await api.post('/waste/types', body: body, idempotencyKey: key);
      } on ApiException catch (error) {
        if (error.reason != 'idempotency_key_reused') rethrow;
        await api.post('/waste/types', body: body, idempotencyKey: newKey());
      }
    } on ApiException catch (error) {
      return _failed(error, all: true);
    }
    await _rereadAll();
    return null;
  }

  /// Writes what the person changed of the kind [id]: [before] is what its
  /// sheet opened with. Nothing is sent where nothing changed.
  Future<WasteFailure?> updateType(
    int id,
    WasteTypeDraft before,
    WasteTypeDraft draft,
  ) {
    final body = <String, dynamic>{
      if (draft.trimmedName != before.trimmedName) 'name': draft.trimmedName,
      if (draft.color != before.color) 'color': draft.color,
      if (draft.icon != null && draft.icon != before.icon) 'icon': draft.icon,
    };
    return body.isEmpty ? Future.value() : _putType(id, body);
  }

  /// Puts a kind away, or takes it back out.
  Future<WasteFailure?> archiveType(int id, {required bool archived}) =>
      _putType(id, {'archived': archived});

  Future<WasteFailure?> _putType(int id, Map<String, dynamic> body) async {
    try {
      await api.put('/waste/types/$id', body: body);
    } on ApiException catch (error) {
      return _failed(error, all: true);
    }
    await _rereadAll();
    return null;
  }

  /// Deletes a kind of waste. Gone already is what was asked for; one
  /// that still has rhythms or collections stays ([WasteFailure.inUse]).
  Future<WasteFailure?> deleteType(int id) async {
    try {
      await api.delete('/waste/types/$id');
    } on ApiException catch (error) {
      if (error.kind != ApiErrorKind.notFound) {
        return _failed(error, all: true);
      }
    }
    await _rereadAll();
    return null;
  }

  /// Puts the kinds into the order of [wanted], which names every kind
  /// that is not archived as the device holds it. A kind that does not
  /// stand behind the one before it gets a place behind all others, and so
  /// do those after it: an order that breaks off half way never leaves two
  /// kinds on one place. Sent again after a failure, it ends in the same
  /// order.
  Future<WasteFailure?> orderTypes(List<WasteType> wanted) async {
    var free = [for (final type in wanted) type.sortOrder].fold(-1, max) + 1;
    int? last;
    var written = false;
    for (final type in wanted) {
      if (last == null || type.sortOrder > last) {
        last = type.sortOrder;
        continue;
      }
      final place = last = free++;
      try {
        await api.put('/waste/types/${type.id}', body: {'sort_order': place});
        written = true;
      } on ApiException catch (error) {
        final failure = await _failed(error, all: true);
        // What was written before it shows, whatever became of the rest.
        if (written &&
            failure != WasteFailure.gone &&
            failure != WasteFailure.unanswered) {
          await _rereadAll();
        }
        return failure;
      }
    }
    if (written) await _rereadAll();
    return null;
  }

  /// Files a rhythm for the kind [typeId]. [key] names the try: sent
  /// again with the same [draft], the server files it once.
  Future<WasteFailure?> addSchedule(
    int typeId,
    WasteScheduleDraft draft, {
    required String key,
  }) async {
    final body = {
      'type_id': typeId,
      for (final field in draft.fields.entries)
        if (field.value != null) field.key: field.value,
    };
    try {
      try {
        await api.post('/waste/schedules', body: body, idempotencyKey: key);
      } on ApiException catch (error) {
        if (error.reason != 'idempotency_key_reused') rethrow;
        await api.post(
          '/waste/schedules',
          body: body,
          idempotencyKey: newKey(),
        );
      }
    } on ApiException catch (error) {
      return _failed(error, all: true);
    }
    await _rereadAll();
    return null;
  }

  /// Writes what the person changed of the rhythm [id]: [before] is what
  /// its sheet opened with. Nothing is sent where nothing changed.
  Future<WasteFailure?> updateSchedule(
    int id,
    WasteScheduleDraft before,
    WasteScheduleDraft draft,
  ) async {
    final body = draft.changesOver(before);
    if (body.isEmpty) return null;
    try {
      await api.put('/waste/schedules/$id', body: body);
    } on ApiException catch (error) {
      return _failed(error, all: true);
    }
    await _rereadAll();
    return null;
  }

  /// Deletes a rhythm, with the collections of it that were moved or
  /// skipped. Gone already is what was asked for.
  Future<WasteFailure?> deleteSchedule(int id) async {
    try {
      await api.delete('/waste/schedules/$id');
    } on ApiException catch (error) {
      if (error.kind != ApiErrorKind.notFound) {
        return _failed(error, all: true);
      }
    }
    await _rereadAll();
    return null;
  }

  /// What the server makes of the calendar file [ics]: for a new calendar,
  /// or for the one [sourceId] names, whose days the file is to replace.
  /// Without a file the server fetches the address of that calendar
  /// itself. Nothing is filed by it.
  Future<({WasteImportPreview? preview, WasteFailure? failure})> previewImport(
    String? ics, {
    int? sourceId,
  }) async {
    final path = sourceId == null
        ? '/waste/import/preview'
        : '/waste/sources/$sourceId/reimport/preview';
    try {
      final answer = await api.post(path, body: {'ics': ?ics});
      if (_nothingNew(answer)) {
        return (preview: null, failure: WasteFailure.nothingNew);
      }
      final preview = WasteImportPreview.fromJson(answer);
      return preview == null
          ? (preview: null, failure: WasteFailure.unanswered)
          : (preview: preview, failure: null);
    } on ApiException catch (error) {
      return (
        preview: null,
        failure: await _failed(error, all: true, written: false),
      );
    }
  }

  /// Reads in the calendar file [ics] as [draft] decides: the calendar,
  /// what its wordings stand for, new kinds of waste and the collections
  /// are filed in one go. [key] names the try: sent again with the same
  /// [draft], the server files it once.
  Future<({WasteImportResult? result, WasteFailure? failure})> commitImport(
    String? ics,
    WasteImportDraft draft, {
    required String key,
  }) async {
    final source = draft.preview.sourceId;
    final path = source == null
        ? '/waste/import/commit'
        : '/waste/sources/$source/reimport/commit';
    final body = draft.body(ics);
    Object? answer;
    try {
      try {
        answer = await api.post(path, body: body, idempotencyKey: key);
      } on ApiException catch (error) {
        if (error.reason != 'idempotency_key_reused') rethrow;
        answer = await api.post(path, body: body, idempotencyKey: newKey());
      }
    } on ApiException catch (error) {
      return (
        result: null,
        failure: await _failed(
          error,
          all: true,
          // Elsewhere a kind that is gone ends what was begun; here the
          // person decides anew.
          as: error.reason == 'waste_selected_type_not_found'
              ? WasteFailure.kindGone
              : null,
        ),
      );
    }
    await _rereadAll();
    // The address went back to what is read in while the person decided.
    if (_nothingNew(answer)) {
      return (result: null, failure: WasteFailure.nothingNew);
    }
    return (
      result:
          WasteImportResult.fromJson(answer) ??
          WasteImportResult(sourceName: draft.trimmedName),
      failure: null,
    );
  }

  /// Subscribes to the calendar at the address of [draft]. The server
  /// fetches it at once and answers what that came to; the calendar is
  /// there even where the fetch failed. [key] names the try: sent again
  /// with the same [draft], the server subscribes once.
  Future<({WasteRefresh? done, WasteFailure? failure})> addUrlSource(
    WasteUrlDraft draft, {
    required String key,
  }) async {
    final body = draft.body;
    Object? answer;
    try {
      try {
        answer = await api.post(
          '/waste/sources',
          body: body,
          idempotencyKey: key,
        );
      } on ApiException catch (error) {
        if (error.reason != 'idempotency_key_reused') rethrow;
        answer = await api.post(
          '/waste/sources',
          body: body,
          idempotencyKey: newKey(),
        );
      }
    } on ApiException catch (error) {
      return (done: null, failure: await _failed(error, all: true));
    }
    await _rereadAll();
    final done = WasteRefresh.fromJson(answer);
    return done == null
        ? (done: null, failure: WasteFailure.unanswered)
        : (done: done, failure: null);
  }

  /// Has the server fetch the address of the calendar [id] now, outside
  /// its own rhythm, and answers what that came to.
  Future<({WasteRefresh? done, WasteFailure? failure})> refreshSource(
    int id,
  ) async {
    final Object? answer;
    try {
      answer = await api.post('/waste/sources/$id/refresh', body: const {});
    } on ApiException catch (error) {
      return (done: null, failure: await _failed(error, all: true));
    }
    // Also after a fetch that failed: the calendar says why.
    await _rereadAll();
    final done = WasteRefresh.fromJson(answer);
    return done == null
        ? (done: null, failure: WasteFailure.unanswered)
        : (done: done, failure: null);
  }

  /// Gives the calendar [id] another name.
  Future<WasteFailure?> renameSource(int id, String name) async {
    try {
      await api.put('/waste/sources/$id', body: {'name': name.trim()});
    } on ApiException catch (error) {
      return _failed(error, all: true);
    }
    await _rereadAll();
    return null;
  }

  /// Deletes a calendar with the collections it brought; the kinds of
  /// waste stay. Gone already is what was asked for.
  Future<WasteFailure?> deleteSource(int id) async {
    try {
      await api.delete('/waste/sources/$id');
    } on ApiException catch (error) {
      if (error.kind != ApiErrorKind.notFound) {
        return _failed(error, all: true);
      }
    }
    await _rereadAll();
    return null;
  }

  /// What the wordings of the calendar [sourceId] stand for. The device
  /// does not keep them: they are read when their page opens.
  Future<({List<WasteMapping>? mappings, WasteFailure? failure})> readMappings(
    int sourceId,
  ) async {
    try {
      final mappings = wasteMappingsOf(
        await api.get('/waste/sources/$sourceId'),
      );
      return mappings == null
          ? (mappings: null, failure: WasteFailure.unanswered)
          : (mappings: mappings, failure: null);
    } on ApiException catch (error) {
      return (
        mappings: null,
        // Nothing was written: there is nothing to look up again but a
        // calendar that is gone.
        failure: await _failed(error, all: true, written: false),
      );
    }
  }

  /// Has the wording [mappingId] of the calendar [sourceId] stand for
  /// [typeIds] from the next time the calendar is read in; for none, it
  /// is left out then. What is read in already stays.
  Future<WasteFailure?> saveMapping(
    int sourceId,
    int mappingId,
    Set<int> typeIds,
  ) async {
    try {
      await api.put(
        '/waste/sources/$sourceId/mappings/$mappingId',
        body: wasteMappingBody(typeIds),
      );
      return null;
    } on ApiException catch (error) {
      return _failed(
        error,
        all: true,
        as: switch (error.reason) {
          'waste_selected_type_not_found' => WasteFailure.kindGone,
          // The calendar is there, the wording is not: it was read in
          // anew meanwhile.
          'waste_mapping_not_found' => WasteFailure.stale,
          _ => null,
        },
      );
    }
  }

  /// The mapping profile of the calendar [sourceId] as the text of a
  /// file: every wording with the names of its kinds.
  Future<({String? text, WasteFailure? failure})> exportProfile(
    int sourceId,
  ) async {
    try {
      final answer = await api.get(
        '/waste/sources/$sourceId/mapping-profile/export',
      );
      final data = answer is Map<String, dynamic> ? answer['data'] : null;
      if (data is! Map || data['mappings'] is! List) {
        return (text: null, failure: WasteFailure.unanswered);
      }
      return (
        text: const JsonEncoder.withIndent('  ').convert(data),
        failure: null,
      );
    } on ApiException catch (error) {
      return (
        text: null,
        failure: await _failed(error, all: true, written: false),
      );
    }
  }

  /// What the mapping [profile] would change for the calendar
  /// [sourceId]. Nothing is changed by it.
  Future<({WasteProfilePreview? preview, WasteFailure? failure})>
  previewProfile(int sourceId, Map<String, dynamic> profile) async {
    try {
      final preview = WasteProfilePreview.fromJson(
        await api.post(
          '/waste/sources/$sourceId/mapping-profile/import/preview',
          body: {'profile': profile},
        ),
      );
      return preview == null
          ? (preview: null, failure: WasteFailure.unanswered)
          : (preview: preview, failure: null);
    } on ApiException catch (error) {
      return (
        preview: null,
        failure: await _failed(error, all: true, written: false),
      );
    }
  }

  /// Takes over what the mapping [profile] changes for the calendar
  /// [sourceId]; [digest] is the mark of its preview. Answers how many
  /// entries changed something.
  Future<({int? applied, WasteFailure? failure})> commitProfile(
    int sourceId,
    Map<String, dynamic> profile,
    String digest,
  ) async {
    try {
      final answer = await api.post(
        '/waste/sources/$sourceId/mapping-profile/import/commit',
        body: {'profile': profile, 'profile_digest': digest},
      );
      final data = answer is Map<String, dynamic> ? answer['data'] : null;
      final applied = data is Map ? data['applied_count'] : null;
      return (applied: applied is int ? applied : 0, failure: null);
    } on ApiException catch (error) {
      return (applied: null, failure: await _failed(error, all: true));
    }
  }

  bool _nothingNew(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return data is Map && data['unchanged'] == true;
  }

  /// Reads the whole area again, for a page that wants to show what the
  /// server holds now.
  Future<void> readAgain() => _rereadAll();

  /// Reads the whole area again: kinds, rhythms, collections and reminder
  /// settings hang together, and every collection carries the name,
  /// colour and order of its kind. Where that fails, what the device
  /// holds stays and all areas are read again when they can be.
  Future<void> _rereadAll() async {
    try {
      await store.replace(
        wasteArea,
        await readWasteRows(api, clock()),
        idOf: wasteRowId,
      );
    } on ApiException {
      unawaited(refresh());
    }
  }

  /// Reads the collections of the coming months again and puts them in
  /// the place of those the device holds; the reminder settings and the
  /// kinds stay.
  /// Where that fails, what the device holds stays and all areas are read
  /// again when they can be.
  Future<void> _reread() async {
    final window = wasteWindow(clock());
    try {
      final answer = await api.get(
        '/waste/occurrences',
        query: {'from': window.from, 'to': window.to},
      );
      final listed = answer is Map<String, dynamic> ? answer['data'] : null;
      if (listed is! List) return;
      final held = await store.read(wasteArea);
      await store.replace(wasteArea, [
        ...listed.whereType<Map<String, dynamic>>(),
        for (final row in held)
          if (row['key'] is! String) row,
      ], idOf: wasteRowId);
    } on ApiException {
      unawaited(refresh());
    }
  }

  /// What a failure sets in motion besides its message. With [all] the
  /// whole area is read again where the device may hold something stale,
  /// not the collections alone. [as] names the failure where the call
  /// knows better than the answer alone; a call that has [written] nothing
  /// leaves nothing behind when no answer comes.
  Future<WasteFailure> _failed(
    ApiException error, {
    bool all = false,
    WasteFailure? as,
    bool written = true,
  }) async {
    final failure = as ?? wasteFailureOf(error);
    switch (failure) {
      case WasteFailure.signedOut:
        await sessionEnded();
      case WasteFailure.readOnly || WasteFailure.noAccess:
        await refreshRights();
      case WasteFailure.unanswered:
        if (written) await (all ? _rereadAll() : _reread());
      case WasteFailure.gone || WasteFailure.stale || WasteFailure.kindGone:
        await (all ? _rereadAll() : _reread());
      case WasteFailure.noEvents ||
          WasteFailure.tooLarge ||
          WasteFailure.tooMany ||
          WasteFailure.fetchUnreachable ||
          WasteFailure.fetchBlocked ||
          WasteFailure.fetchStatus ||
          WasteFailure.fetchTooLarge ||
          WasteFailure.fetchNoEvents ||
          WasteFailure.nothingNew ||
          WasteFailure.urlInvalid ||
          WasteFailure.urlNotHttps ||
          WasteFailure.busy ||
          WasteFailure.profileInvalid ||
          WasteFailure.offline ||
          WasteFailure.temporary ||
          WasteFailure.exists ||
          WasteFailure.inUse ||
          WasteFailure.invalid ||
          WasteFailure.refused:
        break;
    }
    return failure;
  }
}
