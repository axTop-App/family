import 'package:drift/drift.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../db/database.dart';
import '../reminders/reminder_service.dart';
import '../sync/sync_engine.dart' show calendarWindowKey;
import 'calendar_reader.dart';
import 'calendar_window.dart';
import 'event_reminders.dart';
import 'event_scope.dart';
import 'write_failure.dart';

// Appointments are written to the server directly, from the form, and not
// through the queue of waiting changes: a change to a series can ask a
// question back, name an occurrence that is no longer one, and comes to
// occurrences only the server works out. Without a connection nothing is
// noted; the form keeps what was entered.

/// What a person wants saved.
class EventSave {
  const EventSave({
    required this.target,
    required this.scope,
    required this.body,
    this.reminders = const KeepEventReminders(),
    this.timeChanged = false,
  });

  /// The appointment to change; `null` for a new one.
  final EventTarget? target;
  final EventScope scope;

  /// The fields to send, as [eventBody] put them together. Empty when only
  /// the reminders changed.
  final Map<String, dynamic> body;
  final EventReminderChange reminders;

  /// Whether day or time changed, so that what the device planned to remind
  /// of is out of date.
  final bool timeChanged;

  bool get _nothingToSend =>
      target != null && body.isEmpty && reminders is KeepEventReminders;
}

sealed class SaveOutcome {
  const SaveOutcome();
}

/// The server has the appointment as the form shows it.
final class EventSaved extends SaveOutcome {
  const EventSaved({this.target, this.calendarFresh = true});

  /// The appointment as the server names it now; `null` when nothing had
  /// to be sent.
  final EventTarget? target;

  /// `false` when the appointments could not be read again afterwards: the
  /// calendar follows with the next sync.
  final bool calendarFresh;
}

/// The appointment is saved, its reminders are not. Trying again sends the
/// reminders only ([EventWriter.saveReminders]) and never the appointment a
/// second time.
final class SavedWithoutReminders extends SaveOutcome {
  const SavedWithoutReminders({
    required this.target,
    required this.owner,
    required this.at,
    required this.failure,
  });

  final EventTarget target;

  /// The id the reminders belong under, and the moments to remind at.
  final int owner;
  final List<DateTime> at;
  final WriteFailure failure;
}

/// Nothing changed on the server, or it is not known whether it did
/// ([WriteFailure.unanswered]).
final class NotSaved extends SaveOutcome {
  const NotSaved(this.failure, [this.error]);

  final WriteFailure failure;
  final ApiException? error;
}

/// The server asked whether changed occurrences may be cut loose from their
/// series, and the person said no.
final class SaveCancelled extends SaveOutcome {
  const SaveCancelled();
}

sealed class DeleteOutcome {
  const DeleteOutcome();
}

final class EventDeleted extends DeleteOutcome {
  const EventDeleted({this.calendarFresh = true});
  final bool calendarFresh;
}

final class NotDeleted extends DeleteOutcome {
  const NotDeleted(this.failure);
  final WriteFailure failure;
}

sealed class ResetOutcome {
  const ResetOutcome();
}

/// The appointment says again what its feed says; where the server kept no
/// copy of the feed ([restored] false), only from the next sync on.
final class EventReset extends ResetOutcome {
  const EventReset({required this.restored, this.calendarFresh = true});
  final bool restored;
  final bool calendarFresh;
}

final class NotReset extends ResetOutcome {
  const NotReset(this.failure);
  final WriteFailure failure;
}

/// Asks the person whether [count] changed occurrences may leave their
/// series and stay as appointments of their own.
typedef ConfirmCutLoose = Future<bool> Function(int count);

/// A series of a synced calendar, by its id and title.
typedef ForeignSeries = ({int id, String title});

class EventWriter {
  EventWriter({
    required this.api,
    required this.db,
    required this.reminders,
    required this.userId,
    required this.refreshCalendar,
    required this.refreshPlan,
    required this.refreshRights,
    required this.sessionEnded,
    this.calendarChanged,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ApiClient api;
  final AppDatabase db;
  final ReminderService reminders;

  /// The signed-in account, to recognise an appointment it just created.
  final int userId;

  /// Reads the appointments again right now; `false` when that failed.
  final Future<bool> Function() refreshCalendar;

  /// Brings the planned reminders in line with the server right now.
  final Future<void> Function() refreshPlan;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Something about the appointments changed that the kept rows do not
  /// show: a month held in memory is out of date.
  final void Function()? calendarChanged;
  final DateTime Function() _clock;

  // --------------------------------------------------------------- saving

  /// Sends the appointment, then its reminders, and brings the device in
  /// line. Where the server asks back, [confirm] decides.
  Future<SaveOutcome> save(
    EventSave save, {
    required ConfirmCutLoose confirm,
  }) async {
    if (save._nothingToSend) return const EventSaved();

    var target = save.target;
    final offsets = save.reminders;
    final body = {
      ...save.body,
      if (offsets is OffsetEventReminders) 'reminder_offsets': offsets.minutes,
    };
    Map<String, dynamic>? answer;
    if (target == null || body.isNotEmpty) {
      final sent = await _sendEvent(target, save.scope, body, confirm);
      if (sent.outcome case final outcome?) return outcome;
      answer = sent.answer;
      target = _targetOf(answer) ?? target;
    }
    if (target == null) {
      return const NotSaved(WriteFailure.temporary);
    }

    // The appointment is with the server. Whatever follows, it is saved.
    if (answer != null) await _keepAnswer(answer);
    final changed = save.reminders;
    final planOutOfDate = save.timeChanged || changed is! KeepEventReminders;
    if (planOutOfDate) await _dropPlanned(reminderOwners(target));

    SavedWithoutReminders? withoutReminders;
    if (changed is SetEventReminders) {
      // A series keeps its reminders under its own id.
      final owner = save.scope == EventScope.all
          ? target.seriesId ?? target.eventId
          : target.eventId;
      final failure = await _sendReminders(owner, changed.at);
      if (failure != null) {
        withoutReminders = SavedWithoutReminders(
          target: target,
          owner: owner,
          at: changed.at,
          failure: failure,
        );
      }
    }

    final fresh = await refreshCalendar();
    calendarChanged?.call();
    if (planOutOfDate) await refreshPlan();
    return withoutReminders ?? EventSaved(target: target, calendarFresh: fresh);
  }

  /// The second try after [SavedWithoutReminders]: only the reminders go.
  Future<SaveOutcome> saveReminders(SavedWithoutReminders pending) async {
    final failure = await _sendReminders(pending.owner, pending.at);
    if (failure != null) {
      return SavedWithoutReminders(
        target: pending.target,
        owner: pending.owner,
        at: pending.at,
        failure: failure,
      );
    }
    await _dropPlanned(reminderOwners(pending.target));
    await refreshPlan();
    return EventSaved(target: pending.target);
  }

  Future<({SaveOutcome? outcome, Map<String, dynamic> answer})> _sendEvent(
    EventTarget? target,
    EventScope scope,
    Map<String, dynamic> body,
    ConfirmCutLoose confirm,
  ) async {
    final route = changeRoute(target, scope);
    // What the device held before, to recognise afterwards an appointment
    // whose creation was never confirmed.
    final before = target == null ? await _heldIds() : const <int>{};
    var sending = body;
    while (true) {
      try {
        final answer = route.method == 'POST'
            ? await api.post(route.path, body: sending)
            : await api.put(route.path, body: sending);
        final data = answer is Map<String, dynamic> ? answer['data'] : null;
        if (data is! Map<String, dynamic>) {
          throw const ApiException(ApiErrorKind.protocol);
        }
        return (outcome: null, answer: data);
      } on ApiException catch (error) {
        final failure = writeFailureOf(error);
        if (failure == WriteFailure.needsConfirmation) {
          final count = error.orphanedOverrides ?? 0;
          if (!await confirm(count)) {
            return (
              outcome: const SaveCancelled(),
              answer: const <String, dynamic>{},
            );
          }
          // The same request with the number the person agreed to. Should
          // the number have changed meanwhile, the server asks again.
          sending = {...body, 'confirmed_orphan_count': count};
          continue;
        }
        if (failure == WriteFailure.unanswered && target == null) {
          final found = await _createdAfterAll(before, body);
          if (found != null) return (outcome: null, answer: found);
        }
        await _react(failure);
        return (
          outcome: NotSaved(failure, error),
          answer: const <String, dynamic>{},
        );
      }
    }
  }

  /// `PUT /reminders` with the whole list; `null` when it went through.
  Future<WriteFailure?> _sendReminders(int owner, List<DateTime> at) async {
    try {
      await api.put(
        '/reminders',
        query: {'entity_type': 'event', 'entity_id': owner},
        body: {
          'remind_ats': [for (final moment in at) remindAtStamp(moment)],
        },
      );
      return null;
    } on ApiException catch (error) {
      final failure = writeFailureOf(error);
      if (failure == WriteFailure.signedOut) await sessionEnded();
      if (rightsAreStale(failure)) await refreshRights();
      return failure;
    }
  }

  /// What every failure of a write has to set in motion besides its
  /// message.
  Future<void> _react(WriteFailure failure) async {
    if (failure == WriteFailure.signedOut) await sessionEnded();
    if (rightsAreStale(failure)) await refreshRights();
    // What the device holds is behind the server, or may be.
    if (stateIsStale(failure) || failure == WriteFailure.unanswered) {
      await refreshCalendar();
      calendarChanged?.call();
    }
  }

  // ------------------------------------------------------------- deleting

  Future<DeleteOutcome> delete(EventTarget target, EventScope scope) async {
    final route = deleteRoute(target, scope);
    try {
      await api.delete(route.path);
    } on ApiException catch (error) {
      final failure = writeFailureOf(error);
      // Somebody else was faster: it is gone, which is what was wanted.
      if (failure != WriteFailure.gone) {
        await _react(failure);
        return NotDeleted(failure);
      }
    }

    await _removeRows(target, scope);
    final whole = scope == EventScope.single || scope == EventScope.all;
    final series = target.seriesId;
    await _dropPlanned({
      if (whole) ...reminderOwners(target),
      // An occurrence somebody changed has an id and reminders of its own.
      if (!whole && series != target.eventId) target.eventId,
    }, deleted: true);
    if (!whole && series != null) await _dropPlanned({series});

    final fresh = await refreshCalendar();
    calendarChanged?.call();
    await refreshPlan();
    return EventDeleted(calendarFresh: fresh);
  }

  /// The series the changed occurrence [target] belongs to in its synced
  /// calendar, with its title, where the account may delete it; `null` where
  /// it may not, or where that cannot be read.
  Future<ForeignSeries?> foreignSeriesOf(EventTarget target) async {
    Future<Map<String, dynamic>?> read(int id) async {
      final answer = await api.get('/calendar/$id');
      final data = answer is Map<String, dynamic> ? answer['data'] : null;
      return data is Map<String, dynamic> ? data : null;
    }

    try {
      final id = (await read(target.eventId))?['foreign_series_id'];
      if (id is! int) return null;
      final title = (await read(id))?['title'];
      return title is String ? (id: id, title: title) : null;
    } on ApiException catch (error) {
      await _react(writeFailureOf(error));
      return null;
    }
  }

  /// Deletes [series] with every occurrence, [changed] among them: the row
  /// of that one stands alone on the device.
  Future<DeleteOutcome> deleteForeignSeries(
    ForeignSeries series,
    EventTarget changed,
  ) async {
    final outcome = await delete(
      EventTarget(eventId: series.id),
      EventScope.single,
    );
    if (outcome is EventDeleted && !outcome.calendarFresh) {
      await _removeRows(changed, EventScope.single);
    }
    if (outcome is EventDeleted) {
      await _dropPlanned(reminderOwners(changed), deleted: true);
    }
    return outcome;
  }

  // ------------------------------------------------------------ resetting

  /// Sets an appointment of a subscription that was changed in Yuvomi back
  /// to what its feed says, as "Auf Original zurücksetzen" does in the web
  /// app.
  Future<ResetOutcome> reset(EventTarget target) async {
    final Object? answer;
    try {
      answer = await api.post(
        '/calendar/${target.eventId}/reset',
        body: const <String, Object?>{},
      );
    } on ApiException catch (error) {
      final failure = writeFailureOf(error);
      await _react(failure);
      return NotReset(failure);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final restored = data is! Map || data['restored'] != false;
    final fresh = await refreshCalendar();
    calendarChanged?.call();
    // A start the feed moves takes the reminders along.
    await refreshPlan();
    return EventReset(restored: restored, calendarFresh: fresh);
  }

  /// Takes off the device what the server has just deleted, so the
  /// calendar shows it before anything is read again.
  Future<void> _removeRows(EventTarget target, EventScope scope) {
    final events = db.calendarEvents;
    final series = target.seriesId;
    return (db.delete(events)..where(
          (e) => switch (scope) {
            EventScope.single => e.eventId.equals(target.eventId),
            EventScope.thisOnly =>
              e.eventId.equals(target.eventId) &
                  e.occurrence.equals(target.occurrence),
            EventScope.following =>
              e.seriesId.equals(series ?? -1) &
                  e.occurrence.isBiggerOrEqualValue(target.occurrence),
            EventScope.all =>
              e.seriesId.equals(series ?? -1) |
                  e.eventId.equals(series ?? target.eventId),
          },
        ))
        .go();
  }

  // ------------------------------------------------------- after a write

  EventTarget? _targetOf(Map<String, dynamic>? answer) {
    final id = answer?['id'];
    if (id is! int) return null;
    final series = answer?['series_id'];
    final occurrence = answer?['recurrence_id'];
    return EventTarget(
      eventId: id,
      seriesId: series is int ? series : null,
      occurrence: occurrence is String ? occurrence : '',
    );
  }

  Future<CalendarWindow> _window() async =>
      CalendarWindow.parse(await db.readMeta(calendarWindowKey)) ??
      calendarWindowAt(_clock());

  /// The answer to a single appointment says all there is to say, so it
  /// goes into the kept rows at once. The occurrences of a series only come
  /// with the next read.
  Future<void> _keepAnswer(Map<String, dynamic> answer) async {
    if (answer['series_id'] != null) return;
    final row = eventFromJson(answer);
    if (row == null || !touchesWindow(row, await _window())) return;
    await db.into(db.calendarEvents).insertOnConflictUpdate(row);
  }

  Future<void> _dropPlanned(Set<int> owners, {bool deleted = false}) async {
    if (owners.isEmpty) return;
    await reminders.cancel(
      await reminders.replaceEventReminders(owners, deleted: deleted),
    );
  }

  Future<Set<int>> _heldIds() async => {
    for (final row in await db.select(db.calendarEvents).get()) row.eventId,
  };

  /// A new appointment was sent and no answer came. Once the appointments
  /// are read again, one with this title and start that the account created
  /// and the device did not hold [before] is taken to be it.
  Future<Map<String, dynamic>?> _createdAfterAll(
    Set<int> before,
    Map<String, dynamic> body,
  ) async {
    if (!await refreshCalendar()) return null;
    calendarChanged?.call();
    final title = body['title'];
    final start = body['start_datetime'];
    if (title is! String || start is! String) return null;
    final rows =
        await (db.select(db.calendarEvents)
              ..where(
                (e) =>
                    e.title.equals(title) &
                    e.startsAt.equals(start) &
                    e.createdBy.equals(userId),
              )
              ..orderBy([(e) => OrderingTerm.desc(e.eventId)]))
            .get();
    for (final row in rows) {
      if (before.contains(row.eventId)) continue;
      return {
        'id': row.eventId,
        'series_id': row.seriesId,
        if (row.occurrence.isNotEmpty) 'recurrence_id': row.occurrence,
      };
    }
    return null;
  }
}
