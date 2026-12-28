import 'dart:async';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import 'note_failure.dart';
import 'notes.dart';

/// What filing a category came to: the category, or why not.
class NoteCategoryFiled {
  const NoteCategoryFiled({this.failure, this.category});

  final NoteFailure? failure;

  /// The category as the server filed it; `null` where it failed or the
  /// answer could not be read.
  final NoteCategory? category;
}

/// Changes notes and their categories on the server, with a connection
/// only, and puts what the server answers in the place of what the device
/// holds. Every call answers `null` when it went through.
class NoteWriter {
  NoteWriter({
    required this.api,
    required this.store,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
  });

  final ApiClient api;
  final AreaStore store;

  /// Reads the notes again.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Ticks or clears the entry [line] of the checklist of [note].
  Future<NoteFailure?> check(Note note, NoteLine line, bool checked) => _change(
    note.id,
    () => api.patch(
      '/notes/${note.id}/check',
      body: {'line': line.index, 'checked': checked, 'expect': line.raw},
    ),
  );

  /// Files a new note. [key] names the try: sent again with the same
  /// [draft], the server files the note once.
  Future<NoteFailure?> create(NoteDraft draft, {required String key}) =>
      _change(
        null,
        () => api.post(
          '/notes',
          body: {
            ..._fields(draft),
            'visibility': draft.private ? 'private' : 'all',
            'locked': draft.locked,
            if (draft.categoryIds.isNotEmpty)
              'category_ids': _ids(draft.categoryIds),
          },
          idempotencyKey: key,
        ),
      );

  /// Writes [draft] over [note]. Who sees the note and whether it is
  /// locked are only sent where the account decides that ([setPrivate],
  /// [setLock]): the server refuses a lock from anybody but who wrote the
  /// note. The categories only go along where the choice differs from what
  /// the note carries: they replace every category of the note the account
  /// sees, and a choice the person did not touch must not take away one
  /// somebody else gave the note since.
  Future<NoteFailure?> update(
    Note note,
    NoteDraft draft, {
    required bool setPrivate,
    required bool setLock,
  }) => _change(
    note.id,
    () => api.put(
      '/notes/${note.id}',
      body: {
        ..._fields(draft),
        if (setPrivate) 'visibility': draft.private ? 'private' : 'all',
        if (setLock) 'locked': draft.locked,
        if (!_same(draft.categoryIds, note.categoryIds))
          'category_ids': _ids(draft.categoryIds),
      },
    ),
  );

  /// Says which categories [note] belongs to and nothing else: open also
  /// on a note of somebody else the account may not change, unless it is
  /// locked. [ids] is the whole choice among the categories the account
  /// sees.
  Future<NoteFailure?> categorize(Note note, Set<int> ids) => _change(
    note.id,
    () => api.put('/notes/${note.id}', body: {'category_ids': _ids(ids)}),
  );

  /// Pins the note, or lets it go where it is pinned. The server switches;
  /// what it answers is what holds.
  Future<NoteFailure?> togglePin(Note note) async {
    final Object? answer;
    try {
      answer = await api.patch('/notes/${note.id}/pin');
    } on ApiException catch (error) {
      return _failed(error, note.id);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final pinned = data is Map<String, dynamic> ? data['pinned'] : null;
    final id = '${note.id}';
    for (final row in await store.read(notesArea)) {
      if (noteRowId(row) != id) continue;
      if (pinned == 0 || pinned == 1 || pinned is bool) {
        await store.put(notesArea, id, {...row, 'pinned': pinned});
      }
    }
    unawaited(refresh());
    return null;
  }

  Future<NoteFailure?> delete(Note note) async {
    try {
      await api.delete('/notes/${note.id}');
    } on ApiException catch (error) {
      return _failed(error, note.id);
    }
    await store.remove(notesArea, '${note.id}');
    unawaited(refresh());
    return null;
  }

  /// Files a category at the end of the personal ones, or of those of the
  /// household. [key] names the try: sent again, the server files it once.
  Future<NoteCategoryFiled> createCategory(
    String name, {
    required bool household,
    required String key,
  }) async {
    final Object? answer;
    try {
      answer = await api.post(
        '/notes/categories',
        body: {
          'name': name.trim(),
          'scope': household ? 'household' : 'personal',
        },
        idempotencyKey: key,
      );
    } on ApiException catch (error) {
      return NoteCategoryFiled(failure: await _categoryFailed(error));
    }
    final data = _data(answer);
    final filed = NoteCategory.fromRow(data);
    if (data != null && filed != null) {
      await store.put(
        notesArea,
        noteCategoryRowId(filed.id),
        noteCategoryRow(data),
      );
    }
    unawaited(refresh());
    return NoteCategoryFiled(category: filed);
  }

  /// Gives [category] another name, in the catalogue and at the notes.
  Future<NoteFailure?> renameCategory(
    NoteCategory category,
    String name,
  ) async {
    final Object? answer;
    try {
      answer = await api.put(
        '/notes/categories/${category.id}',
        body: {'name': name.trim()},
      );
    } on ApiException catch (error) {
      return _categoryFailed(error, category.id);
    }
    final data = _data(answer);
    final changed = NoteCategory.fromRow(data);
    if (data != null && changed != null) {
      await store.put(
        notesArea,
        noteCategoryRowId(changed.id),
        noteCategoryRow(data),
      );
      await _atNotes(changed.id, name: changed.name);
    }
    unawaited(refresh());
    return null;
  }

  /// Puts the categories into [order], which names all personal ones or
  /// all of the household: the server gives each the place it has in the
  /// list, and takes one kind at a time.
  Future<NoteFailure?> reorderCategories(List<int> order) async {
    final Object? answer;
    try {
      answer = await api.patch(
        '/notes/categories/reorder',
        body: {'order': order},
      );
    } on ApiException catch (error) {
      return _categoryFailed(error);
    }
    if (answer is Map<String, dynamic> && answer['data'] is List) {
      final held = await store.read(notesArea);
      await store.replace(notesArea, [
        ...noteCategoryRows(answer),
        ...held.where((row) => !isNoteCategoryRow(row)),
      ], idOf: noteRowId);
    }
    unawaited(refresh());
    return null;
  }

  /// Deletes [category]: it falls off every note.
  Future<NoteFailure?> deleteCategory(NoteCategory category) async {
    try {
      await api.delete('/notes/categories/${category.id}');
    } on ApiException catch (error) {
      return _categoryFailed(error, category.id);
    }
    await _dropCategory(category.id);
    unawaited(refresh());
    return null;
  }

  Map<String, dynamic>? _data(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return data is Map<String, dynamic> ? data : null;
  }

  /// Takes the category [id] off the device: its row, and the notes that
  /// carry it.
  Future<void> _dropCategory(int id) async {
    await store.remove(notesArea, noteCategoryRowId(id));
    await _atNotes(id);
  }

  /// Renames the category [id] at the notes the device holds, or takes it
  /// off them where no [name] is given.
  Future<void> _atNotes(int id, {String? name}) async {
    for (final row in await store.read(notesArea)) {
      final rowId = noteRowId(row);
      final held = row['categories'];
      if (isNoteCategoryRow(row) || rowId == null || held is! List) continue;
      if (!held.any((category) => category is Map && category['id'] == id)) {
        continue;
      }
      await store.put(notesArea, rowId, {
        ...row,
        'categories': [
          for (final category in held)
            if (category is Map && category['id'] == id) ...[
              if (name != null) {...category, 'name': name},
            ] else
              category,
        ],
      });
    }
  }

  List<int> _ids(Set<int> ids) => ids.toList()..sort();

  bool _same(Set<int> a, Set<int> b) =>
      a.length == b.length && a.containsAll(b);

  // The title always goes along: without it the server keeps the old one,
  // and an empty one takes it away.
  Map<String, dynamic> _fields(NoteDraft draft) => {
    'title': draft.title.trim(),
    'content': draft.content.trim(),
    'color': ?draft.color,
  };

  /// Sends a change that answers with the note and keeps that answer.
  Future<NoteFailure?> _change(int? id, Future<dynamic> Function() send) async {
    final Object? answer;
    try {
      answer = await send();
    } on ApiException catch (error) {
      return _failed(error, id);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final rowId = data is Map<String, dynamic> ? noteRowId(data) : null;
    if (data is Map<String, dynamic> && rowId != null) {
      await store.put(notesArea, rowId, noteRow(data));
    }
    // Also where the answer could not be read: the next read tells.
    unawaited(refresh());
    return null;
  }

  /// What a failure sets in motion besides its message.
  Future<NoteFailure> _failed(ApiException error, int? id) async {
    final failure = noteFailureOf(error);
    switch (failure) {
      case NoteFailure.signedOut:
        await sessionEnded();
      case NoteFailure.readOnly || NoteFailure.noAccess || NoteFailure.notOwner:
        await refreshRights();
      case NoteFailure.gone:
        if (id != null) await store.remove(notesArea, '$id');
      case NoteFailure.locked ||
          NoteFailure.changed ||
          NoteFailure.unanswered ||
          NoteFailure.categoryMissing ||
          NoteFailure.categoryGone ||
          NoteFailure.householdRefused:
        unawaited(refresh());
      case NoteFailure.offline ||
          NoteFailure.temporary ||
          NoteFailure.invalid ||
          NoteFailure.nameTaken ||
          NoteFailure.refused:
        break;
    }
    return failure;
  }

  /// What a failed change to a category sets in motion besides its
  /// message. A category that is gone leaves the device; a refusal for
  /// those of the household has the rights read again.
  Future<NoteFailure> _categoryFailed(ApiException error, [int? id]) async {
    final failure = noteCategoryFailureOf(error);
    switch (failure) {
      case NoteFailure.signedOut:
        await sessionEnded();
      case NoteFailure.readOnly || NoteFailure.noAccess:
        await refreshRights();
      case NoteFailure.categoryGone:
        if (id != null) await _dropCategory(id);
        unawaited(refresh());
      case NoteFailure.householdRefused ||
          NoteFailure.unanswered ||
          NoteFailure.notOwner ||
          NoteFailure.locked ||
          NoteFailure.gone ||
          NoteFailure.changed ||
          NoteFailure.categoryMissing:
        unawaited(refresh());
      case NoteFailure.offline ||
          NoteFailure.temporary ||
          NoteFailure.invalid ||
          NoteFailure.nameTaken ||
          NoteFailure.refused:
        break;
    }
    return failure;
  }
}
