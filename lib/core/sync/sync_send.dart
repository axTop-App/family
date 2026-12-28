part of 'sync_engine.dart';

/// Sending: what waits in the outbox goes to the server, one change after
/// another, and what the server refuses is settled on the device.
extension SyncSend on SyncEngine {
  /// Sends the waiting changes. Returns how many the server refused.
  Future<int> push() async {
    var refused = 0;
    while (true) {
      await _keepLock();
      final op = await queue.next();
      if (op == null) return refused;
      await queue.markInFlight(op.id);
      try {
        await _execute(op);
      } on ApiException catch (e) {
        final giveUp =
            e.kind == ApiErrorKind.server &&
            op.attempts + 1 >= _maxServerErrorAttempts;
        final keep =
            e.isTransient ||
            e.kind == ApiErrorKind.unauthorized ||
            e.kind == ApiErrorKind.protocol;
        if (keep && !giveUp) {
          await queue.countAttempt(op);
          rethrow;
        }
        if (await _refuse(op, e)) refused++;
        if (op.entity == OutboxEntity.taskReminder) {
          await _afterRefusedTaskReminder(op, e);
        }
      } finally {
        await queue.clearInFlight(op.id);
      }
    }
  }

  Future<void> _execute(OutboxRow op) {
    return switch (op.entity) {
      OutboxEntity.shoppingList => _executeList(op),
      OutboxEntity.shoppingItem => _executeItem(op),
      OutboxEntity.task => _executeTask(op),
      OutboxEntity.reminder => _executeReminder(op),
      OutboxEntity.taskReminder => _executeTaskReminder(op),
      _ => queue.remove(op.id),
    };
  }

  /// The id in the queue is the reminder's id on the server. The server
  /// accepts a dismissal as often as it is sent.
  Future<void> _executeReminder(OutboxRow op) async {
    if (op.op == OutboxOp.dismiss) {
      await api.patch('/reminders/${op.localId}/dismiss');
    }
    await queue.remove(op.id);
  }

  /// The id in the queue is the local id of the task. Its id on the server
  /// is looked up now: a task created without a connection got it from the
  /// change that was sent just before this one.
  Future<void> _executeTaskReminder(OutboxRow op) async {
    final serverId = (await _task(op.localId))?.serverId;
    // Nothing on the server to hang a reminder on.
    if (serverId == null) return queue.remove(op.id);
    switch (op.op) {
      case OutboxOp.set:
        await api.post(
          '/reminders',
          body: {
            'entity_type': 'task',
            'entity_id': serverId,
            'remind_at': OutboxQueue.decodePayload(op)['remind_at'],
          },
        );
      case OutboxOp.clear:
        await api.delete(
          '/reminders',
          query: {'entity_type': 'task', 'entity_id': serverId},
        );
    }
    await queue.remove(op.id);
    // The bell of the list, until the list is read again. Not where the
    // server never said: it would be the only task with one.
    await (db.update(db.tasks)
          ..where((t) => t.id.equals(op.localId) & t.hasReminder.isNotNull()))
        .write(TasksCompanion(hasReminder: Value(op.op == OutboxOp.set)));
    _remindersChanged = true;
  }

  /// The server would not take a change to the reminder of a task. What the
  /// task shows was the person's wish; it is put back to what the server
  /// keeps, or to "not known" where that cannot be read.
  Future<void> _afterRefusedTaskReminder(
    OutboxRow op,
    ApiException error,
  ) async {
    final notes = TaskReminderNotes(db: db, queue: queue);
    if (error.kind == ApiErrorKind.forbidden) _forbidden.add('calendar');
    if (error.kind == ApiErrorKind.notFound) {
      // The task is gone; the read that follows takes it off the device.
      await notes.forget(op.localId);
      return;
    }
    try {
      await notes.refresh(api, op.localId);
    } on ApiException {
      await notes.forget(op.localId);
    }
  }

  /// Takes a change the server will not accept out of the queue and puts the
  /// local row back in line with the server. Returns whether this is worth
  /// telling the person about.
  Future<bool> _refuse(OutboxRow op, ApiException error) async {
    final gone = error.kind == ApiErrorKind.notFound;
    return db.transaction(() async {
      final subject = await _subjectOf(op);
      await queue.remove(op.id);

      switch (op.entity) {
        case OutboxEntity.shoppingList:
          final list = await _list(op.localId);
          if (list == null) return false;
          if (gone || op.op == OutboxOp.create) {
            await _deleteListLocally(list.id);
            if (gone) return false;
          } else if (op.op == OutboxOp.delete) {
            await (db.update(
              db.shoppingLists,
            )..where((l) => l.id.equals(list.id))).write(
              const ShoppingListsCompanion(pendingDelete: Value(false)),
            );
          } else if (op.op == OutboxOp.clearChecked) {
            final items =
                ((OutboxQueue.decodePayload(op)['items'] as List?) ?? const [])
                    .cast<int>();
            await (db.update(
              db.shoppingItems,
            )..where((i) => i.id.isIn(items))).write(
              const ShoppingItemsCompanion(pendingDelete: Value(false)),
            );
            await _forgetVersion(list.id);
          }
        case OutboxEntity.shoppingItem:
          final item = await _item(op.localId);
          if (item == null) return false;
          await _forgetVersion(item.listId);
          // A move that did not happen: the item stands where the server
          // has it, which only reading the lists again shows.
          if (OutboxQueue.decodePayload(op).containsKey(shoppingMoveKey)) {
            await db
                .update(db.shoppingLists)
                .write(const ShoppingListsCompanion(heldVersion: Value(null)));
          }
          if (gone || op.op == OutboxOp.create) {
            await (db.delete(
              db.shoppingItems,
            )..where((i) => i.id.equals(item.id))).go();
            await queue.removeAllFor(OutboxEntity.shoppingItem, item.id);
            if (gone) return false;
          } else if (op.op == OutboxOp.delete) {
            await (db.update(
              db.shoppingItems,
            )..where((i) => i.id.equals(item.id))).write(
              const ShoppingItemsCompanion(pendingDelete: Value(false)),
            );
          }
        case OutboxEntity.task:
          final task = await _task(op.localId);
          if (task == null) return false;
          if (gone || op.op == OutboxOp.create) {
            await (db.delete(
              db.tasks,
            )..where((t) => t.id.equals(task.id))).go();
            await queue.removeAllFor(OutboxEntity.task, task.id);
            await queue.removeAllFor(OutboxEntity.taskReminder, task.id);
            if (gone) return false;
          } else if (op.op == OutboxOp.delete) {
            await (db.update(db.tasks)..where((t) => t.id.equals(task.id)))
                .write(const TasksCompanion(pendingDelete: Value(false)));
          }
        case OutboxEntity.taskReminder:
          // The task is gone on the server or out of the account's sight;
          // the read that follows takes it off the device as well.
          if (gone) return false;
        case OutboxEntity.reminder:
          // Gone on the server: there is nothing left to dismiss. Refused
          // otherwise: nothing on the device is taken back, the notification
          // stays away and the web app goes on listing the reminder.
          if (gone) return false;
      }

      await db
          .into(db.syncIssues)
          .insert(
            SyncIssuesCompanion.insert(
              entity: op.entity,
              op: op.op,
              subject: subject,
              reason: Value(error.reason ?? error.message),
            ),
          );
      return true;
    });
  }

  static String? _checkedText(Object? line) {
    if (line is! String) return null;
    final text = line.replaceFirst(RegExp(r'^\s*[-*+]?\s*\[[ xX]?\]\s*'), '');
    return text.trim().isEmpty ? null : text.trim();
  }

  Future<String> _subjectOf(OutboxRow op) async {
    return switch (op.entity) {
          OutboxEntity.shoppingList => (await _list(op.localId))?.name,
          OutboxEntity.shoppingItem => (await _item(op.localId))?.name,
          // A tick in the description says which line it was.
          OutboxEntity.task when op.op == OutboxOp.check => [
            ?(await _task(op.localId))?.title,
            ?_checkedText(OutboxQueue.decodePayload(op)['expect']),
          ].join(': '),
          OutboxEntity.task ||
          OutboxEntity.taskReminder => (await _task(op.localId))?.title,
          OutboxEntity.reminder =>
            OutboxQueue.decodePayload(op)['subject'] as String?,
          _ => null,
        } ??
        '';
  }
}
