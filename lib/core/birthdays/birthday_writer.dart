import 'dart:async';

import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/server_version.dart';
import '../areas/area_store.dart';
import '../contacts/contact_failure.dart' show keyReusedReason;
import '../contacts/contacts.dart' show contactsArea;
import 'birthday_draft.dart';
import 'birthday_import.dart';
import 'birthdays.dart';

/// Why a change to a birthday did not go through.
enum BirthdayFailure {
  offline,
  unanswered,
  temporary,
  signedOut,
  readOnly,
  noAccess,
  gone,
  invalid,
  refused,

  /// Linking or taking over needs the right to read the contacts.
  contactsDenied,

  /// The contact carries another birthday already.
  contactTaken,

  /// A member's birthday follows the profile, not a contact.
  memberNotLinkable,

  /// The contact is gone, or belongs to a housekeeper.
  contactMissing,

  /// Somebody chosen is no longer a member of the household.
  personMissing,
}

BirthdayFailure birthdayFailureOf(ApiException error) => switch (error.kind) {
  ApiErrorKind.network =>
    error.maybeDelivered ? BirthdayFailure.unanswered : BirthdayFailure.offline,
  ApiErrorKind.protocol => BirthdayFailure.unanswered,
  ApiErrorKind.server || ApiErrorKind.rateLimited => BirthdayFailure.temporary,
  ApiErrorKind.unauthorized => BirthdayFailure.signedOut,
  ApiErrorKind.forbidden => switch (error.reason) {
    'module_read_only' => BirthdayFailure.readOnly,
    'module_access_denied' => BirthdayFailure.noAccess,
    'cross_module_access' => BirthdayFailure.contactsDenied,
    _ => BirthdayFailure.refused,
  },
  ApiErrorKind.notFound => BirthdayFailure.gone,
  ApiErrorKind.rejected => switch (error.reason) {
    'birthdays_contact_linked' => BirthdayFailure.contactTaken,
    'birthdays_member_not_linkable' => BirthdayFailure.memberNotLinkable,
    'birthdays_selected_contact_not_found' => BirthdayFailure.contactMissing,
    'birthday_person_not_found' ||
    'birthday_person_not_member' => BirthdayFailure.personMissing,
    _ =>
      error.statusCode == 400
          ? BirthdayFailure.invalid
          : BirthdayFailure.refused,
  },
};

/// Changes birthdays on the server, with a connection only, and puts what
/// the server answers in the place of what the device holds. Every call
/// answers `null` when it went through. Afterwards a sync reads the
/// birthdays and the appointments the server keeps for them.
class BirthdayWriter {
  BirthdayWriter({
    required this.api,
    required this.store,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
    String Function()? newKey,
  }) : newKey = newKey ?? (() => const Uuid().v4());

  final ApiClient api;
  final AreaStore store;
  final Future<void> Function() refresh;
  final Future<void> Function() refreshRights;
  final Future<void> Function() sessionEnded;
  final String Function() newKey;

  /// Whether the server keeps anniversaries and memorial days, and whom a
  /// day concerns (since v2.104.0). An older one files a birthday whatever
  /// it is told.
  Future<bool> offersKinds() => serverAtLeast(api, 2, 104);

  /// Files a new birthday; answers its number in [filed]. [key] names the
  /// try: sent again with the same draft, the server files it once.
  Future<BirthdayFailure?> create(
    BirthdayDraft draft, {
    required String key,
    void Function(int id)? filed,
  }) async {
    final body = birthdayBody(draft, null);
    Future<dynamic> send(String key) =>
        api.post('/birthdays', body: body, idempotencyKey: key);
    try {
      Object? answer;
      try {
        answer = await send(key);
      } on ApiException catch (error) {
        if (error.reason != keyReusedReason) rethrow;
        answer = await send(newKey());
      }
      final id = await _keep(answer);
      if (id != null) filed?.call(id);
    } on ApiException catch (error) {
      return _failed(error);
    }
    unawaited(refresh());
    return null;
  }

  /// Sends what changed between [before] and [draft]; nothing where
  /// nothing did.
  Future<BirthdayFailure?> update(
    int id,
    BirthdayDraft draft,
    BirthdayDraft before,
  ) async {
    final body = birthdayBody(draft, before);
    if (body.isEmpty) return null;
    try {
      await _keep(await api.put('/birthdays/$id', body: body));
    } on ApiException catch (error) {
      return _failed(error, birthday: id);
    }
    unawaited(refresh());
    return null;
  }

  /// Reads the contacts whose birthdays the household could take over.
  Future<({BirthdayImportCandidates? candidates, BirthdayFailure? failure})>
  candidates() async {
    try {
      return (candidates: await readImportCandidates(api), failure: null);
    } on ApiException catch (error) {
      return (candidates: null, failure: await _failed(error));
    }
  }

  /// Links the birthday [id] to the contact [contactId]; `null` takes the
  /// link away.
  Future<BirthdayFailure?> link(int id, int? contactId) async {
    try {
      await _keep(
        await api.put('/birthdays/$id', body: {'contact_id': contactId}),
      );
    } on ApiException catch (error) {
      return _failed(error, birthday: id);
    }
    unawaited(refresh());
    return null;
  }

  /// Takes over the birthdays of the contacts [ids], in batches as the
  /// server takes them. Answers how many were taken over, and what ended
  /// the run where something did.
  Future<({int imported, BirthdayFailure? failure})> importContacts(
    List<int> ids,
  ) async {
    var imported = 0;
    BirthdayFailure? failure;
    for (var at = 0; at < ids.length; at += birthdayImportBatch) {
      final batch = ids.sublist(
        at,
        at + birthdayImportBatch < ids.length
            ? at + birthdayImportBatch
            : ids.length,
      );
      try {
        final answer = await api.post(
          '/birthdays/import',
          body: {'contact_ids': batch},
          idempotencyKey: newKey(),
        );
        final data = answer is Map ? answer['data'] : null;
        if (data is Map && data['imported'] is int) {
          imported += data['imported'] as int;
        }
      } on ApiException catch (error) {
        failure = await _failed(error);
        break;
      }
    }
    if (imported > 0 || failure == BirthdayFailure.unanswered) {
      unawaited(refresh());
    }
    return (imported: imported, failure: failure);
  }

  Future<BirthdayFailure?> delete(int id) async {
    try {
      await api.delete('/birthdays/$id');
    } on ApiException catch (error) {
      if (error.kind != ApiErrorKind.notFound) {
        return _failed(error, birthday: id);
      }
    }
    await store.remove(birthdaysArea, '$id');
    unawaited(refresh());
    return null;
  }

  Future<int?> _keep(Object? answer) async {
    final data = answer is Map ? answer['data'] : null;
    if (data is! Map<String, dynamic>) return null;
    final id = birthdayRowId(data);
    if (id == null) return null;
    await store.put(birthdaysArea, id, {
      ...birthdayRow(data),
      'contact_name': ?data['contact_name'] ?? await _nameOf(data, id),
    });
    return data['id'] as int;
  }

  /// The name of the contact a birthday the server answered with carries:
  /// only its list names it, so it comes from what the device holds.
  Future<String?> _nameOf(Map<String, dynamic> data, String id) async {
    final contact = data['contact_id'];
    if (contact is! int) return null;
    for (final row in await store.read(contactsArea)) {
      if (row['id'] == contact) return row['name'] as String?;
    }
    for (final row in await store.read(birthdaysArea)) {
      if ('${row['id']}' == id && row['contact_id'] == contact) {
        return row['contact_name'] as String?;
      }
    }
    return null;
  }

  Future<BirthdayFailure> _failed(ApiException error, {int? birthday}) async {
    final failure = birthdayFailureOf(error);
    switch (failure) {
      case BirthdayFailure.signedOut:
        await sessionEnded();
      case BirthdayFailure.readOnly ||
          BirthdayFailure.noAccess ||
          BirthdayFailure.contactsDenied:
        await refreshRights();
      case BirthdayFailure.contactTaken ||
          BirthdayFailure.contactMissing ||
          BirthdayFailure.personMissing:
        unawaited(refresh());
      case BirthdayFailure.gone:
        if (birthday != null) await store.remove(birthdaysArea, '$birthday');
        unawaited(refresh());
      case BirthdayFailure.unanswered:
        unawaited(refresh());
      case BirthdayFailure.offline ||
          BirthdayFailure.temporary ||
          BirthdayFailure.invalid ||
          BirthdayFailure.refused ||
          BirthdayFailure.memberNotLinkable:
        break;
    }
    return failure;
  }
}
