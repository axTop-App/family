import 'dart:async';

import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/server_version.dart';
import '../api/throttle.dart';
import '../areas/area_store.dart';
import 'contact_draft.dart';
import 'contact_failure.dart';
import 'contacts.dart';

/// How many contacts one request files (`MAX_CONTACT_IMPORT`) and deletes
/// (`MAX_CONTACT_DELETE`) at most.
const contactImportChunk = 200;
const contactDeleteChunk = 500;

/// A contact to file, with the key that names the try.
typedef ContactToFile = ({ContactDraft draft, String key});

/// What became of filing several contacts in a row.
class ContactsCreated {
  /// Which were filed, by their place among what was to be filed.
  final Set<int> filed = {};

  /// What was wrong with one contact alone, by its place.
  final Map<int, ContactFailure> failed = {};

  /// What ended the run for everything that was left.
  ContactFailure? stopped;

  /// The person ended the run.
  bool cancelled = false;
}

/// Changes contacts and their categories on the server, with a connection
/// only, and puts what the server answers in the place of what the device
/// holds. Every call answers `null` when it went through.
class ContactWriter {
  ContactWriter({
    required this.api,
    required this.store,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
    String Function()? newKey,
  }) : newKey = newKey ?? (() => const Uuid().v4());

  final ApiClient api;
  final AreaStore store;

  /// Reads contacts and categories again.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Names a try the server has not seen.
  final String Function() newKey;

  /// Files a new contact. [key] names the try: sent again with the same
  /// [draft], the server files the contact once. A key the server knows
  /// with another content is given up for a new one.
  Future<ContactFailure?> create(
    ContactDraft draft, {
    required String key,
  }) async {
    final body = contactBody(draft);
    Future<dynamic> send(String key) =>
        api.post('/contacts', body: body, idempotencyKey: key);
    try {
      Object? answer;
      try {
        answer = await send(key);
      } on ApiException catch (error) {
        if (error.reason != keyReusedReason) rethrow;
        answer = await send(newKey());
      }
      await _keepContact(answer);
    } on ApiException catch (error) {
      return _failed(error);
    }
    unawaited(refresh());
    return null;
  }

  /// Files [entries] and reads the contacts again once at the end: in one
  /// request per [contactImportChunk] where the server takes many at once
  /// (since v2.97.0), else one after another, each under its key. What is
  /// wrong with one contact alone is kept at it and the run goes on; what
  /// would be wrong for every one ends it. A throttled request waits as
  /// long as the server says and is sent again. [cancelled] is asked before
  /// every request.
  Future<ContactsCreated> createAll(
    List<ContactToFile> entries, {
    void Function(int step, int total)? onProgress,
    bool Function() cancelled = neverCancelled,
    ThrottleWait wait = waitUnlessCancelled,
  }) async {
    final result = ContactsCreated();
    final reread = await _takesMany()
        ? await _importAll(
            entries,
            result,
            onProgress: onProgress,
            cancelled: cancelled,
            wait: wait,
          )
        : await _fileEach(
            entries,
            0,
            entries.length,
            result,
            onProgress: onProgress,
            cancelled: cancelled,
            wait: wait,
          );
    if (reread) unawaited(refresh());
    return result;
  }

  bool? _many;

  /// Whether the server files and deletes many contacts in one request
  /// (`POST /contacts/import`, `DELETE /contacts`, since v2.97.0). Asked
  /// once; an older server would answer 404 or delete nothing.
  Future<bool> _takesMany() async => _many ??= await serverAtLeast(api, 2, 97);

  /// Files [entries] in requests of [contactImportChunk]. A request the
  /// server refuses as a whole because of one entry is sent again contact
  /// by contact, so that the others still go through. Answers whether the
  /// contacts are to be read again.
  Future<bool> _importAll(
    List<ContactToFile> entries,
    ContactsCreated result, {
    void Function(int step, int total)? onProgress,
    required bool Function() cancelled,
    required ThrottleWait wait,
  }) async {
    var reread = false;
    run:
    for (var from = 0; from < entries.length; from += contactImportChunk) {
      if (cancelled()) {
        result.cancelled = true;
        break;
      }
      final to = from + contactImportChunk < entries.length
          ? from + contactImportChunk
          : entries.length;
      final chunk = entries.sublist(from, to);
      onProgress?.call(to, entries.length);
      var retries = 0;
      while (true) {
        try {
          final data = _data(
            await api.post(
              '/contacts/import',
              body: {
                'contacts': [
                  for (final entry in chunk) contactBody(entry.draft),
                ],
              },
              idempotencyKey: chunk.first.key,
            ),
          );
          final refused = <int, ContactFailure>{};
          if (data?['failed'] case final List failed) {
            for (final row in failed) {
              if (row is! Map || row['index'] is! int) continue;
              refused[row['index'] as int] = contactFailureOf(
                ApiException(
                  ApiErrorKind.rejected,
                  statusCode: 400,
                  reason: row['reason'] is String
                      ? row['reason'] as String
                      : null,
                ),
              );
            }
          }
          if (data?['created'] case final List created) {
            for (final contact in created) {
              await _keepContact({'data': contact});
            }
          }
          for (var place = 0; place < chunk.length; place++) {
            if (refused[place] case final failure?) {
              result.failed[from + place] = failure;
            } else {
              result.filed.add(from + place);
            }
          }
          reread = true;
          break;
        } on ApiException catch (error) {
          if (error.kind == ApiErrorKind.rateLimited &&
              retries < throttleRetryMax) {
            final go = await wait(
              throttleDelay(error.retryAfter, retries),
              cancelled,
            );
            if (!go || cancelled()) {
              result.cancelled = true;
              break run;
            }
            retries++;
            continue;
          }
          final failure = contactFailureOf(error);
          switch (failure.kind) {
            case ContactFailureKind.signedOut:
              await sessionEnded();
            case ContactFailureKind.readOnly || ContactFailureKind.noAccess:
              await refreshRights();
            case ContactFailureKind.unanswered:
              reread = true;
            case ContactFailureKind.offline || ContactFailureKind.temporary:
              break;
            default:
              // Refused as a whole, as the form of one entry can do it:
              // contact by contact says which one it is.
              reread =
                  await _fileEach(
                    chunk,
                    from,
                    entries.length,
                    result,
                    cancelled: cancelled,
                    wait: wait,
                  ) ||
                  reread;
              if (result.stopped != null || result.cancelled) break run;
              continue run;
          }
          result.stopped = failure;
          break run;
        }
      }
    }
    return reread;
  }

  /// Files [entries] one after another, each under its key; they stand at
  /// [from] among the [total] of the run. Answers whether the contacts are
  /// to be read again.
  Future<bool> _fileEach(
    List<ContactToFile> entries,
    int from,
    int total,
    ContactsCreated result, {
    void Function(int step, int total)? onProgress,
    required bool Function() cancelled,
    required ThrottleWait wait,
  }) async {
    var reread = false;
    run:
    for (final (place, entry) in entries.indexed) {
      final index = from + place;
      if (cancelled()) {
        result.cancelled = true;
        break;
      }
      onProgress?.call(index + 1, total);
      final body = contactBody(entry.draft);
      var retries = 0;
      while (true) {
        try {
          await _keepContact(
            await api.post('/contacts', body: body, idempotencyKey: entry.key),
          );
          result.filed.add(index);
          reread = true;
          break;
        } on ApiException catch (error) {
          if (error.kind == ApiErrorKind.rateLimited &&
              retries < throttleRetryMax) {
            final go = await wait(
              throttleDelay(error.retryAfter, retries),
              cancelled,
            );
            if (!go || cancelled()) {
              result.cancelled = true;
              break run;
            }
            retries++;
            continue;
          }
          final failure = contactFailureOf(error);
          switch (failure.kind) {
            case ContactFailureKind.signedOut:
              await sessionEnded();
              result.stopped = failure;
              break run;
            case ContactFailureKind.readOnly || ContactFailureKind.noAccess:
              await refreshRights();
              result.stopped = failure;
              break run;
            case ContactFailureKind.unanswered:
              reread = true;
              result.stopped = failure;
              break run;
            case ContactFailureKind.offline || ContactFailureKind.temporary:
              result.stopped = failure;
              break run;
            case ContactFailureKind.categoryMissing:
              reread = true;
              result.failed[index] = failure;
            case ContactFailureKind.gone ||
                ContactFailureKind.categoryGone ||
                ContactFailureKind.memberContact ||
                ContactFailureKind.emailProtected ||
                ContactFailureKind.nameTaken ||
                ContactFailureKind.inUse ||
                ContactFailureKind.lastCategory ||
                ContactFailureKind.invalid ||
                ContactFailureKind.refused:
              result.failed[index] = failure;
          }
          break;
        }
      }
    }
    return reread;
  }

  /// Writes what [draft] changes over [contact]. Nothing is sent where
  /// nothing changed.
  Future<ContactFailure?> update(Contact contact, ContactDraft draft) async {
    final body = contactBody(draft, over: contact);
    if (body.isEmpty) return null;
    try {
      await _keepContact(await api.put('/contacts/${contact.id}', body: body));
    } on ApiException catch (error) {
      return _failed(error, contact: contact.id);
    }
    unawaited(refresh());
    return null;
  }

  Future<ContactFailure?> delete(Contact contact) async {
    try {
      await api.delete('/contacts/${contact.id}');
    } on ApiException catch (error) {
      return _failed(error, contact: contact.id);
    }
    await store.remove(contactsArea, '${contact.id}');
    unawaited(refresh());
    return null;
  }

  /// Deletes [contacts]: in one request per [contactDeleteChunk] where the
  /// server takes many at once (since v2.97.0), else one after another. One
  /// deleted already counts as deleted. Stops at the first other failure.
  /// Gives how many of them, from the front, are done with.
  Future<({int deleted, ContactFailure? failure})> deleteAll(
    List<Contact> contacts,
  ) async {
    var deleted = 0;
    ContactFailure? failure;
    if (await _takesMany()) {
      for (
        var from = 0;
        from < contacts.length && failure == null;
        from += contactDeleteChunk
      ) {
        final chunk = contacts.skip(from).take(contactDeleteChunk).toList();
        try {
          final data = _data(
            await api.delete(
              '/contacts',
              body: {
                'ids': [for (final contact in chunk) contact.id],
              },
            ),
          );
          // A contact of a member of the household stays; the list offers
          // none, so this is one that became a member meanwhile.
          final kept = {
            if (data?['kept'] case final List ids) ...ids.whereType<int>(),
          };
          for (final contact in chunk) {
            if (kept.contains(contact.id)) continue;
            await store.remove(contactsArea, '${contact.id}');
          }
          deleted += chunk.length;
          if (kept.isNotEmpty) {
            failure = const ContactFailure(ContactFailureKind.memberContact);
          }
        } on ApiException catch (error) {
          failure = await _failed(error);
        }
      }
      if (deleted > 0) unawaited(refresh());
      return (deleted: deleted, failure: failure);
    }
    for (final contact in contacts) {
      try {
        await api.delete('/contacts/${contact.id}');
      } on ApiException catch (error) {
        final failed = await _failed(error, contact: contact.id);
        if (failed.kind != ContactFailureKind.gone) {
          failure = failed;
          break;
        }
      }
      deleted++;
      await store.remove(contactsArea, '${contact.id}');
    }
    if (deleted > 0) unawaited(refresh());
    return (deleted: deleted, failure: failure);
  }

  /// Files a category at the end of the others. [color] is one of
  /// [contactCategoryColors] or `null`.
  Future<ContactFailure?> createCategory(
    String name, {
    required String? color,
    String? icon,
    required String key,
  }) async {
    final Object? answer;
    try {
      answer = await api.post(
        '/contacts/categories',
        body: {'name': name.trim(), 'color': ?color, 'icon': ?icon},
        idempotencyKey: key,
      );
    } on ApiException catch (error) {
      return _failed(error);
    }
    final filed = _data(answer);
    if (filed != null && contactRowId(filed) != null) {
      await _categories((held) => [...held, filed]);
    }
    unawaited(refresh());
    return null;
  }

  /// Gives [category] another name, tone or icon. The name only
  /// goes along when it is given: a built-in category that gets one loses
  /// the name the app translates, for good. Nothing is sent where nothing
  /// changes.
  Future<ContactFailure?> changeCategory(
    ContactCategory category, {
    String? name,
    required String? color,
    String? icon,
  }) async {
    final body = <String, dynamic>{
      if (name != null && name.trim() != category.name) 'name': name.trim(),
      if (color != category.color) 'color': color,
      if (icon != null && icon != category.icon) 'icon': icon,
    };
    if (body.isEmpty) return null;
    final Object? answer;
    try {
      answer = await api.put(
        '/contacts/categories/${category.key}',
        body: body,
      );
    } on ApiException catch (error) {
      return _failed(error);
    }
    final changed = _data(answer);
    final id = changed == null ? null : contactRowId(changed);
    if (changed != null && id != null) {
      await store.put(contactsArea, id, changed);
    }
    unawaited(refresh());
    return null;
  }

  /// Puts the categories into [order], which names every one of them: the
  /// server leaves a category it is not told about where it was.
  Future<ContactFailure?> reorderCategories(List<String> order) async {
    final Object? answer;
    try {
      answer = await api.patch(
        '/contacts/categories/reorder',
        body: {'order': order},
      );
    } on ApiException catch (error) {
      return _failed(error);
    }
    final all = answer is Map<String, dynamic> ? answer['data'] : null;
    if (all is List) {
      await _categories((_) => all.whereType<Map<String, dynamic>>().toList());
    }
    unawaited(refresh());
    return null;
  }

  Future<ContactFailure?> deleteCategory(ContactCategory category) async {
    try {
      await api.delete('/contacts/categories/${category.key}');
    } on ApiException catch (error) {
      return _failed(error);
    }
    await store.remove(contactsArea, 'category:${category.key}');
    unawaited(refresh());
    return null;
  }

  Map<String, dynamic>? _data(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return data is Map<String, dynamic> ? data : null;
  }

  /// Keeps the contact the server answered with, numbers and all.
  Future<void> _keepContact(Object? answer) async {
    final data = _data(answer);
    final id = data == null ? null : contactRowId(data);
    if (data == null || id == null) return;
    await store.put(contactsArea, id, contactRow(data, details: data));
  }

  /// Writes the categories anew, before the contacts as a sync leaves them.
  Future<void> _categories(
    List<Map<String, dynamic>> Function(List<Map<String, dynamic>> held) change,
  ) async {
    final rows = await store.read(contactsArea);
    bool isCategory(Map<String, dynamic> row) => row['key'] != null;
    await store.replace(contactsArea, [
      ...change(rows.where(isCategory).toList()),
      ...rows.where((row) => !isCategory(row)),
    ], idOf: contactRowId);
  }

  /// What a failure sets in motion besides its message.
  Future<ContactFailure> _failed(ApiException error, {int? contact}) async {
    final failure = contactFailureOf(error);
    switch (failure.kind) {
      case ContactFailureKind.signedOut:
        await sessionEnded();
      case ContactFailureKind.readOnly || ContactFailureKind.noAccess:
        await refreshRights();
      case ContactFailureKind.gone:
        if (contact != null) await store.remove(contactsArea, '$contact');
      case ContactFailureKind.unanswered ||
          ContactFailureKind.categoryGone ||
          ContactFailureKind.categoryMissing ||
          ContactFailureKind.memberContact ||
          ContactFailureKind.emailProtected ||
          ContactFailureKind.inUse:
        unawaited(refresh());
      case ContactFailureKind.offline ||
          ContactFailureKind.temporary ||
          ContactFailureKind.nameTaken ||
          ContactFailureKind.lastCategory ||
          ContactFailureKind.invalid ||
          ContactFailureKind.refused:
        break;
    }
    return failure;
  }
}
