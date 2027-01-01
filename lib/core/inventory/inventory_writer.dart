import 'dart:async';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import 'inventory.dart';
import 'inventory_draft.dart' show inventoryGiveBack;
import 'inventory_failure.dart';
import 'inventory_photos.dart';

/// Files, changes and deletes things, marks their dates as done, keeps
/// their service logs and reads their histories, and looks after the
/// places and categories they are sorted into: on the server and with a
/// connection only. Puts what the server answers in the
/// place of what the device holds, the photo of a thing included.
class InventoryWriter {
  InventoryWriter({
    required this.api,
    required this.store,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
    this.photos,
  });

  final ApiClient api;
  final AreaStore store;

  /// The photos of the inventory on the device; `null` where there are
  /// none to look after.
  final InventoryPhotos? photos;

  /// Reads the inventory again.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Files that [date] of [item] was done; answers `null` when it went
  /// through. [key] names the try: sent again with the same [draft], the
  /// server files it once and moves the date once.
  Future<InventoryFailure?> complete(
    InventoryItem item,
    TrackedDate date,
    CompletionDraft draft, {
    required String key,
  }) async {
    final Object? answer;
    try {
      answer = await api.post(
        '/inventory/items/${item.id}/dates/${date.id}/complete',
        body: draft.toBody(),
        idempotencyKey: key,
      );
    } on ApiException catch (error) {
      return _failed(error, item.id);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is Map<String, dynamic> && data['id'] == item.id) {
      await _keep(item.id, data);
    }
    // Also where the answer could not be read: the next read tells. What
    // was done stands in the service log now.
    _rereadHistory(item.id);
    unawaited(refresh());
    return null;
  }

  /// Reads the history of the thing [id] and keeps it; answers `null`
  /// when it went through. What the device held of it stays where it did
  /// not.
  Future<InventoryFailure?> readHistory(int id) async {
    final Object? answer;
    try {
      answer = await api.get('/inventory/items/$id/history');
    } on ApiException catch (error) {
      return switch (inventoryLogFailureOf(error)) {
        // This request names no entry.
        InventoryFailure.logGone => InventoryFailure.refused,
        // Nothing was to be written: there is nothing to look up again.
        InventoryFailure.unanswered => InventoryFailure.unanswered,
        final failure => await _carriedOut(failure, id),
      };
    }
    final row = inventoryHistoryRow(id, _data(answer));
    if (row == null) return InventoryFailure.unanswered;
    // Not for a thing that left the device while the answer was under way.
    final held = await store.read(inventoryArea);
    if (held.any((r) => _isThing(r) && r['id'] == id)) {
      await store.put(inventoryArea, inventoryHistoryId(id), row);
    }
    return null;
  }

  /// Writes an entry into the service log of the thing [id]; answers
  /// `null` when it went through. [key] names the try: sent again with the
  /// same [draft], the server files it once.
  Future<InventoryFailure?> addLog(
    int id,
    CompletionDraft draft, {
    required String key,
  }) async {
    final Object? answer;
    try {
      answer = await api.post(
        '/inventory/items/$id/service-log',
        body: draft.toBody(),
        idempotencyKey: key,
      );
    } on ApiException catch (error) {
      return _carriedOut(inventoryLogFailureOf(error), id);
    }
    await _logged(id, (timeline) {
      final log = _data(answer);
      return log == null ? timeline : historyWithLog(timeline, log);
    });
    return null;
  }

  /// Puts [draft] in the place of the entry [log] of the thing [id]: the
  /// server replaces every field.
  Future<InventoryFailure?> changeLog(
    int id,
    int log,
    CompletionDraft draft,
  ) async {
    final Object? answer;
    try {
      answer = await api.put(
        '/inventory/items/$id/service-log/$log',
        body: draft.toBody(),
      );
    } on ApiException catch (error) {
      final failure = inventoryLogFailureOf(error);
      // Somebody deleted the entry: it leaves the device as well.
      if (failure == InventoryFailure.logGone) {
        await _logged(id, (timeline) => historyWithoutLog(timeline, log));
      }
      return _carriedOut(failure, id);
    }
    await _logged(id, (timeline) {
      final row = _data(answer);
      return row == null ? timeline : historyWithLog(timeline, row);
    });
    return null;
  }

  /// Deletes the entry [log] of the thing [id]. One that is deleted
  /// already counts as done.
  Future<InventoryFailure?> deleteLog(int id, int log) async {
    try {
      await api.delete('/inventory/items/$id/service-log/$log');
    } on ApiException catch (error) {
      final failure = inventoryLogFailureOf(error);
      if (failure != InventoryFailure.logGone) {
        return _carriedOut(failure, id);
      }
    }
    await _logged(id, (timeline) => historyWithoutLog(timeline, log));
    return null;
  }

  /// Changes the history the device holds of the thing [id] at once, so
  /// that what was written stands also where the next read fails, and has
  /// the history and the thing read again: an entry can move the reading
  /// of the thing, and only the server works that out.
  Future<void> _logged(
    int id,
    List<Map<String, dynamic>> Function(List<Map<String, dynamic>> timeline)
    change,
  ) async {
    for (final row in await store.read(inventoryArea)) {
      final timeline = row['timeline'];
      if (row['history_of'] != id || timeline is! List) continue;
      await store.put(inventoryArea, inventoryHistoryId(id), {
        ...row,
        'timeline': change(timeline.whereType<Map<String, dynamic>>().toList()),
      });
    }
    _rereadHistory(id);
    unawaited(refresh());
  }

  /// Reads the history of the thing [id] again without anybody waiting
  /// for it: what goes wrong on the way is left to the next read.
  void _rereadHistory(int id) {
    unawaited(readHistory(id).then((_) {}, onError: (Object _) {}));
  }

  /// Reads the thing [id] as the server holds it now, with what the rows
  /// of the device do not name, like its photo as the server sends it.
  Future<({Map<String, dynamic>? row, InventoryFailure? failure})> readItem(
    int id,
  ) async {
    final Object? answer;
    try {
      answer = await api.get('/inventory/items/$id');
    } on ApiException catch (error) {
      return (row: null, failure: await _failedItem(error, id));
    }
    final row = _data(answer);
    if (row == null || row['id'] != id) {
      return (row: null, failure: InventoryFailure.unanswered);
    }
    await _keep(id, row);
    return (row: row, failure: null);
  }

  /// Files a thing; answers its number. [key] names the try: sent again
  /// with the same [body], the server files it once.
  Future<({int? id, InventoryFailure? failure})> createItem(
    Map<String, dynamic> body, {
    required String key,
  }) async {
    final Object? answer;
    try {
      answer = await api.post(
        '/inventory/items',
        body: body,
        idempotencyKey: key,
      );
    } on ApiException catch (error) {
      return (id: null, failure: await _failedItem(error, null));
    }
    final row = _data(answer);
    final id = row?['id'];
    if (row != null && id is int) await _keep(id, row);
    // Also where the answer could not be read: the next read tells.
    unawaited(refresh());
    return (id: id is int ? id : null, failure: null);
  }

  /// Puts [body] in the place of the thing [id]: the server replaces every
  /// field, so [body] names all of them.
  Future<InventoryFailure?> updateItem(
    int id,
    Map<String, dynamic> body,
  ) async {
    final Object? answer;
    try {
      answer = await api.put('/inventory/items/$id', body: body);
    } on ApiException catch (error) {
      return _failedItem(error, id);
    }
    final row = _data(answer);
    if (row != null && row['id'] == id) await _keep(id, row);
    unawaited(refresh());
    return null;
  }

  /// Attaches the document [attach] to the thing [id] as a receipt, or
  /// detaches the document [detach]. The server knows receipts only as a
  /// part of the thing, which it replaces as a whole: so the thing is read,
  /// and everything goes back as it came, with the receipts as they are to
  /// be. Receipts the account does not see are not named and stay.
  Future<InventoryFailure?> changeReceipts(
    int id, {
    int? attach,
    int? detach,
  }) async {
    final read = await readItem(id);
    final row = read.row;
    if (row == null) return read.failure ?? InventoryFailure.unanswered;
    final before = _receiptsOf(row);
    // Without the right to read documents the server names none.
    if (before == null) {
      return _carriedOut(InventoryFailure.noDocuments, id);
    }
    final after = [
      for (final document in before)
        if (document != detach) document,
      if (attach != null && !before.contains(attach)) attach,
    ];
    // Attached already, or detached already: what was read says so.
    var same = after.length == before.length;
    for (var i = 0; same && i < after.length; i++) {
      same = after[i] == before[i];
    }
    if (same) return null;
    if (after.length > inventoryReceiptsMax) {
      return InventoryFailure.receiptsFull;
    }
    final Object? answer;
    try {
      answer = await api.put(
        '/inventory/items/$id',
        body: {...inventoryGiveBack(row), 'attachment_document_ids': after},
      );
    } on ApiException catch (error) {
      return _failedItem(error, id);
    }
    final now = _data(answer);
    if (now != null && now['id'] == id) await _keep(id, now);
    // The history names the receipts.
    _rereadHistory(id);
    unawaited(refresh());
    // What the account does not see, or what is deleted, the server
    // leaves out without a word.
    if (attach != null &&
        now != null &&
        !(_receiptsOf(now)?.contains(attach) ?? false)) {
      return InventoryFailure.documentGone;
    }
    return null;
  }

  /// The documents attached to the thing [row], as the account sees them;
  /// `null` where the server names none.
  List<int>? _receiptsOf(Map<String, dynamic> row) {
    final attached = row['attachments'];
    if (attached is! List) return null;
    return [
      for (final receipt in attached)
        if (receipt is Map<String, dynamic>)
          if (receipt['document_id'] case final int document) document,
    ];
  }

  /// Links the booking [entry] of the budget with the thing [id] in [role]
  /// (`purchase`, `refund`, `instalment`, `maintenance`, `accessory`). Only
  /// a booked entry of its own, no occurrence of a series and nothing
  /// expected: the server refuses those.
  Future<InventoryFailure?> linkBooking(int id, int entry, String role) =>
      _bookings(
        id,
        () => api.post(
          '/inventory/items/$id/entries',
          body: {'entry_id': entry, 'role': role},
        ),
      );

  /// Takes the booking [entry] off the thing [id], in every role.
  Future<InventoryFailure?> unlinkBooking(int id, int entry) =>
      _bookings(id, () => api.delete('/inventory/items/$id/entries/$entry'));

  /// Sends a change to the bookings of the thing [id]; the server answers
  /// with the thing.
  Future<InventoryFailure?> _bookings(
    int id,
    Future<dynamic> Function() send,
  ) async {
    final Object? answer;
    try {
      answer = await send();
    } on ApiException catch (error) {
      return _failedItem(error, id);
    }
    final row = _data(answer);
    if (row != null && row['id'] == id) await _keep(id, row);
    // The history names bookings for maintenance and accessories.
    _rereadHistory(id);
    unawaited(refresh());
    return null;
  }

  /// Deletes the thing [id], with its dates and its service log.
  Future<InventoryFailure?> deleteItem(int id) async {
    try {
      await api.delete('/inventory/items/$id');
    } on ApiException catch (error) {
      return _failedItem(error, id);
    }
    await _drop(id);
    unawaited(refresh());
    return null;
  }

  // ------------------------------------------------- places and categories

  /// Files a place after the others of its level: inside [parent] where
  /// one is named, else among the places of the upper level. [key] names
  /// the try: sent again with the same name, the server files it once.
  Future<InventoryFailure?> createPlace(
    String name, {
    InventoryLocation? parent,
    required String key,
  }) async {
    final Object? answer;
    try {
      answer = await api.post(
        parent == null
            ? '/inventory/locations'
            : '/inventory/locations/${parent.id}/subcategories',
        body: {'name': name.trim()},
        idempotencyKey: key,
      );
    } on ApiException catch (error) {
      return _failedGroup(error);
    }
    final filed = _data(answer);
    if (filed != null && _isPlace(filed)) {
      final id = inventoryRowId(filed);
      await _rows(
        (rows) => [
          ...rows.where((row) => inventoryRowId(row) != id),
          {...filed}..remove('subcategories'),
        ],
      );
    }
    unawaited(refresh());
    return null;
  }

  /// Gives [place] another name. Nothing is sent where it stays.
  Future<InventoryFailure?> renamePlace(
    InventoryLocation place,
    String name,
  ) async {
    if (name.trim() == place.name) return null;
    final Object? answer;
    try {
      // Takes a place of either level.
      answer = await api.put(
        '/inventory/locations/${place.id}',
        body: {'name': name.trim()},
      );
    } on ApiException catch (error) {
      return _failedGroup(error);
    }
    final changed = _data(answer);
    if (changed != null && changed['id'] == place.id && _isPlace(changed)) {
      final id = inventoryRowId(changed);
      await _rows(
        (rows) => [
          for (final row in rows)
            inventoryRowId(row) == id
                ? ({...changed}..remove('subcategories'))
                : row,
        ],
      );
    }
    unawaited(refresh());
    return null;
  }

  /// Deletes [place]. Its things stay, without a place; the places inside
  /// it stay, on their own. A place somebody else deleted already is gone
  /// as asked.
  Future<InventoryFailure?> deletePlace(InventoryLocation place) async {
    try {
      // Takes a place of either level.
      await api.delete('/inventory/locations/${place.id}');
    } on ApiException catch (error) {
      final failure = inventoryGroupFailureOf(error);
      if (failure != InventoryFailure.placeGone) {
        return _carriedOut(failure, null);
      }
    }
    await _rows(
      (rows) => [
        for (final row in rows)
          if (!_isPlace(row) || row['id'] != place.id)
            if (_isPlace(row) && row['parent_id'] == place.id)
              {...row, 'parent_id': null}
            else if (_isThing(row) && row['location_id'] == place.id)
              {...row, 'location_id': null, 'location_path': null}
            else
              row,
      ],
    );
    unawaited(refresh());
    return null;
  }

  /// Puts the places of one level into [order]: those inside [parent], or
  /// those of the upper level. [order] names every one of them the device
  /// holds; the server leaves a place it is not told about where it was.
  Future<InventoryFailure?> reorderPlaces(
    List<int> order, {
    InventoryLocation? parent,
  }) async {
    try {
      await api.patch(
        parent == null
            ? '/inventory/locations/reorder'
            : '/inventory/locations/${parent.id}/subcategories/reorder',
        body: {'order': order},
      );
    } on ApiException catch (error) {
      return _failedGroup(error);
    }
    // As the server does it: each gets its place in the list.
    await _rows(
      (rows) => [
        for (final row in rows)
          if (_isPlace(row) &&
              row['parent_id'] == parent?.id &&
              order.contains(row['id']))
            {...row, 'sort_order': order.indexOf(row['id'] as int)}
          else
            row,
      ],
    );
    unawaited(refresh());
    return null;
  }

  /// Files a category after the others. [key] names the try: sent again
  /// with the same name, the server files it once.
  Future<InventoryFailure?> createCategory(
    String name, {
    String? icon,
    required String key,
  }) async {
    final Object? answer;
    try {
      answer = await api.post(
        '/inventory/categories',
        body: {'name': name.trim(), 'icon': ?icon},
        idempotencyKey: key,
      );
    } on ApiException catch (error) {
      return _failedGroup(error);
    }
    final filed = _data(answer);
    if (filed != null && _isCategory(filed)) {
      final id = inventoryRowId(filed);
      await _rows(
        (rows) => [
          ...rows.where((row) => _isCategory(row) && inventoryRowId(row) != id),
          filed,
          ...rows.where((row) => !_isCategory(row)),
        ],
      );
    }
    unawaited(refresh());
    return null;
  }

  /// Gives [category] another name, another icon, or both; `null` leaves
  /// what is there. A built-in one that gets a name loses the one the app
  /// translates, for good. Nothing is sent where nothing changes.
  Future<InventoryFailure?> changeCategory(
    InventoryCategory category, {
    String? name,
    String? icon,
  }) async {
    final body = {
      if (name != null && (category.builtIn || name.trim() != category.name))
        'name': name.trim(),
      if (icon != null && icon != category.icon) 'icon': icon,
    };
    if (body.isEmpty) return null;
    final Object? answer;
    try {
      answer = await api.put(
        '/inventory/categories/${category.key}',
        body: body,
      );
    } on ApiException catch (error) {
      return _failedGroup(error);
    }
    final changed = _data(answer);
    if (changed != null &&
        changed['key'] == category.key &&
        _isCategory(changed)) {
      await _rows(
        (rows) => [
          for (final row in rows)
            _isCategory(row) && row['key'] == category.key ? changed : row,
        ],
      );
    }
    unawaited(refresh());
    return null;
  }

  /// Deletes [category]; its things fall to `other`. A category somebody
  /// else deleted already is gone as asked.
  Future<InventoryFailure?> deleteCategory(InventoryCategory category) async {
    try {
      await api.delete('/inventory/categories/${category.key}');
    } on ApiException catch (error) {
      final failure = inventoryGroupFailureOf(error);
      if (failure != InventoryFailure.categoryGone) {
        return _carriedOut(failure, null);
      }
    }
    await _rows(
      (rows) => [
        for (final row in rows)
          if (!_isCategory(row) || row['key'] != category.key)
            if (_isThing(row) && row['category'] == category.key)
              {...row, 'category': 'other'}
            else
              row,
      ],
    );
    unawaited(refresh());
    return null;
  }

  /// Puts the categories into [order], which names every one of them the
  /// device holds.
  Future<InventoryFailure?> reorderCategories(List<String> order) async {
    try {
      await api.patch('/inventory/categories/reorder', body: {'order': order});
    } on ApiException catch (error) {
      final failure = inventoryGroupFailureOf(error);
      // The server takes no order that names a category it does not hold:
      // somebody deleted one in the meantime.
      return _carriedOut(
        failure == InventoryFailure.invalid
            ? InventoryFailure.categoryGone
            : failure,
        null,
      );
    }
    // The answer names only what was sent: the device orders its own rows.
    await _rows((rows) {
      final held = rows.where(_isCategory).toList();
      return [
        for (final (index, key) in order.indexed)
          for (final row in held.where((row) => row['key'] == key))
            {...row, 'sort_order': index},
        ...held.where((row) => !order.contains(row['key'])),
        ...rows.where((row) => !_isCategory(row)),
      ];
    });
    unawaited(refresh());
    return null;
  }

  bool _isThing(Map<String, dynamic> row) => row.containsKey('category');

  bool _isPlace(Map<String, dynamic> row) =>
      inventoryRowId(row)?.startsWith('location:') ?? false;

  bool _isCategory(Map<String, dynamic> row) =>
      inventoryRowId(row)?.startsWith('category:') ?? false;

  /// Changes the rows of the inventory on the device and brings the things
  /// in line with its places: each names where it is as the server would
  /// ("Keller · Regal 2"). A thing whose place the device does not hold
  /// whole stays as it is.
  Future<void> _rows(
    List<Map<String, dynamic>> Function(List<Map<String, dynamic>> rows) change,
  ) async {
    final rows = change(await store.read(inventoryArea));
    final held = [for (final row in rows) ?InventoryLocation.fromRow(row)];
    final places = {for (final place in held) place.id: place};
    String? pathOf(Object? id) {
      final place = places[id];
      if (place == null) return null;
      final above = place.parentId;
      if (above == null) return place.name;
      final parent = places[above];
      return parent == null ? null : '${parent.name} · ${place.name}';
    }

    await store.replace(
      inventoryArea,
      [
        for (final row in rows)
          if (_isThing(row) && pathOf(row['location_id']) != null)
            {...row, 'location_path': pathOf(row['location_id'])}
          else if (!row.containsKey('history_of'))
            row,
      ],
      idOf: inventoryRowId,
      // A history read meanwhile stays as it was read.
      keep: (id) => inventoryHistoryItem(id) != null,
    );
  }

  Future<InventoryFailure> _failedGroup(ApiException error) =>
      _carriedOut(inventoryGroupFailureOf(error), null);

  /// Puts [row], as the server answered it, in the place of what the
  /// device holds of the thing [id]: the new photo first, so that the row
  /// names none the device does not hold, the old one after.
  Future<void> _keep(int id, Map<String, dynamic> row) async {
    final photo = row['photo_data'];
    await _filed(() => photos?.add(id, photo));
    await store.put(inventoryArea, '$id', inventoryItemRow(row));
    await _filed(() => photos?.put(id, photo));
  }

  /// Takes the thing [id], its history and its photo off the device.
  Future<void> _drop(int id) async {
    await store.remove(inventoryArea, '$id');
    await store.remove(inventoryArea, inventoryHistoryId(id));
    await _filed(() => photos?.remove(id));
  }

  /// What was done on the server stands, also where the storage of the
  /// photos cannot be reached: the next read brings them in line.
  Future<void> _filed(Future<void>? Function() change) async {
    try {
      await change();
    } on Exception {
      return;
    }
  }

  Map<String, dynamic>? _data(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return data is Map<String, dynamic> ? data : null;
  }

  /// What a failure with a thing sets in motion besides its message.
  Future<InventoryFailure> _failedItem(ApiException error, int? id) async {
    final failure = inventoryItemFailureOf(error);
    // A place or a category that is gone: read what there is to choose.
    if (failure == InventoryFailure.locationGone ||
        failure == InventoryFailure.invalid) {
      unawaited(refresh());
    }
    return _carriedOut(failure, id);
  }

  /// What a failure sets in motion besides its message.
  Future<InventoryFailure> _failed(ApiException error, int id) =>
      _carriedOut(inventoryFailureOf(error), id);

  Future<InventoryFailure> _carriedOut(
    InventoryFailure failure,
    int? id,
  ) async {
    switch (failure) {
      case InventoryFailure.signedOut:
        await sessionEnded();
      case InventoryFailure.readOnly ||
          InventoryFailure.noAccess ||
          InventoryFailure.notOwner ||
          InventoryFailure.noDocuments:
        await refreshRights();
      case InventoryFailure.itemGone:
        if (id != null) await _drop(id);
      case InventoryFailure.dateGone ||
          InventoryFailure.placeGone ||
          InventoryFailure.categoryGone ||
          InventoryFailure.bookingLinked ||
          InventoryFailure.bookingGone ||
          InventoryFailure.unanswered:
        unawaited(refresh());
      case InventoryFailure.offline ||
          InventoryFailure.temporary ||
          InventoryFailure.odometerTooLow ||
          InventoryFailure.logGone ||
          InventoryFailure.locationGone ||
          InventoryFailure.nameTaken ||
          InventoryFailure.documentGone ||
          InventoryFailure.receiptsFull ||
          InventoryFailure.invalid ||
          InventoryFailure.refused:
        break;
    }
    return failure;
  }
}
