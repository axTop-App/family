import 'package:drift/drift.dart';

import '../../features/tasks/tasks_repository.dart';
import '../calendar/event_time.dart';
import '../db/database.dart';
import '../sync/background_jobs.dart';
import '../sync/sync_engine.dart' show householdTimezoneKey;
import 'daily_summary.dart' show dailySummaryKind;
import 'reminder_notifier.dart';
import 'reminder_origins.dart';
import 'reminder_planner.dart';
import 'reminder_service.dart';
import 'reward_notices.dart' show rewardDecisionKind, rewardRequestKind;

/// What a person's answer to a notification does. None of it needs a
/// screen: "Done" and "Later" arrive in an isolate without one.
class ReminderAnswers {
  ReminderAnswers({
    required this.db,
    required this.reminders,
    required this.tasks,
    required this.jobs,
  });

  final AppDatabase db;
  final ReminderService reminders;
  final TasksRepository tasks;
  final BackgroundJobs jobs;

  /// "Done" on a reminder for a task: the task is ticked off the same way
  /// as in the app, and the reminder is settled.
  Future<void> done(ReminderPayload reminder) async {
    final task = reminder.entityType == 'task'
        ? await _task(reminder.entityId)
        : null;
    if (task == null) {
      // Nothing here to tick off. The answer took the notification away;
      // it goes back so that a tap can still lead somewhere.
      await reminders.notifier.show(
        ReminderNotification.of(reminder.toRow(state: ReminderState.shown)),
      );
      return;
    }
    await tasks.setStatus(task.id, TaskStatus.done);
    // Also when the device had forgotten the reminder by now.
    await reminders.answered(reminder);
    await jobs.syncSoon();
  }

  /// "Later": nothing reaches the server.
  Future<void> later(ReminderPayload reminder) => reminders.snooze(reminder);

  /// The notification itself was tapped: the reminder is settled, and the
  /// answer says where to take the person.
  Future<String> tapped(ReminderPayload reminder) async {
    await reminders.answered(reminder);
    final task = reminder.entityType == 'task'
        ? await _task(reminder.entityId)
        : null;
    final event = reminder.entityType == 'event'
        ? await _event(reminder)
        : null;
    return reminderDestination(
      reminder,
      localTaskId: task?.id,
      event: event?.event,
    );
  }

  /// The appointment the reminder was about, as far as the device has it.
  Future<PlacedEvent?> _event(ReminderPayload reminder) async {
    final rows =
        await (db.select(db.calendarEvents)..where(
              (e) =>
                  e.eventId.equals(reminder.entityId) |
                  e.seriesId.equals(reminder.entityId),
            ))
            .get();
    return occurrenceReminded(
      placeEvents(rows, zone: await db.readMeta(householdTimezoneKey)),
      entityId: reminder.entityId,
      firedAt: reminder.firesAt,
    );
  }

  Future<TaskRow?> _task(int serverId) {
    return (db.select(db.tasks)..where(
          (t) => t.serverId.equals(serverId) & t.pendingDelete.equals(false),
        ))
        .getSingleOrNull();
  }
}

/// The route of the app a tapped reminder leads to. A task opens itself
/// when the device has it ([localTaskId]), the task list otherwise. An
/// appointment opens the one the reminder was about when the device has it
/// ([event]), otherwise the calendar at the day of the reminder. An item of
/// the inventory and a document open themselves (the server names them by
/// the id the app opens them by); every other kind opens its area. A page
/// the server named is one of the web app and does not count.
String reminderDestination(
  ReminderPayload reminder, {
  int? localTaskId,
  CalendarEventRow? event,
  DeviceClock clock = onThisDevice,
}) {
  return switch (reminder.entityType) {
    'task' => localTaskId == null ? '/tasks' : '/tasks/$localTaskId',
    'event' =>
      event == null
          ? '/calendar?day=${dayOfClock(clock(reminder.firesAt))}'
          : eventRoute(event),
    'inventory_item' => '/more/inventory/${reminder.entityId}',
    'document_expiry' => '/more/documents/${reminder.entityId}',
    dailySummaryKind => '/today',
    rewardRequestKind => '/more/rewards?tab=requests',
    rewardDecisionKind => '/more/rewards',
    final kind => reminderOriginOf(kind).route,
  };
}
