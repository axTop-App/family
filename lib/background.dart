import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show NotificationResponse;
import 'package:intl/date_symbol_data_local.dart';
import 'package:workmanager/workmanager.dart' show Workmanager;

import 'core/auth/session.dart';
import 'core/db/database.dart';
import 'core/documents/device_document_files.dart';
import 'core/inventory/device_inventory_photos.dart';
import 'core/look/app_look.dart';
import 'core/reminders/local_reminder_notifier.dart';
import 'core/reminders/reminder_answers.dart';
import 'core/reminders/reminder_notifier.dart';
import 'core/reminders/reminder_service.dart';
import 'core/sync/background_sync.dart';
import 'core/sync/outbox.dart';
import 'core/sync/workmanager_jobs.dart';
import 'core/look/clock.dart';
import 'features/tasks/tasks_repository.dart';
import 'features/today/today_widget.dart';

// The two ways the system starts code of the app without its screen. Each
// usually runs in an isolate of its own, next to the open app if there is
// one. They share nothing with it but the database and the secure storage.

/// What every such isolate needs before it can do anything.
Future<void> _prepare() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The app's own database connection may live in this very isolate.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  await initializeDateFormatting();
  await loadChosenAppLanguage(SecureSessionStore());
  await localReminderNotifier.init(onAction: reminderActionCallback);
}

/// One sync without the app.
Future<BackgroundOutcome> _sync(AppDatabase db) async {
  final outcome = await runBackgroundSync(
    store: SecureSessionStore(),
    db: db,
    notifier: localReminderNotifier,
    jobs: WorkmanagerJobs(),
    documentFiles: deviceDocumentFiles(),
    inventoryPhotos: deviceInventoryPhotos(),
  );
  debugPrint('background sync: ${outcome.name}');
  await todayWidgetAfterBackground(
    outcome: outcome,
    store: SecureSessionStore(),
    db: db,
    sink: const HomeScreenTodayWidget(),
  );
  return outcome;
}

/// Started by WorkManager: every six hours, and once after an answer to a
/// notification or a closed app left something waiting.
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    await _prepare();
    final db = AppDatabase.defaults();
    await loadHouseholdFormats(db);
    try {
      final outcome = await _sync(db);
      // `false` asks the system to try again later, at growing intervals.
      return outcome != BackgroundOutcome.busy &&
          outcome != BackgroundOutcome.unreachable;
    } finally {
      await db.close();
    }
  });
}

/// Answers are taken one after the other, however fast they are chosen.
Future<void> _answering = Future.value();

/// Started by the notifications plugin when "Done" or "Later" is chosen.
/// Tapping the notification itself opens the app instead.
@pragma('vm:entry-point')
void reminderActionCallback(NotificationResponse response) {
  _answering = _answering.then((_) => _answer(response)).catchError((
    Object error,
    StackTrace stack,
  ) {
    debugPrint('reminder action failed: $error\n$stack');
  });
}

Future<void> _answer(NotificationResponse response) async {
  final answer = ReminderResponse.of(response);
  final action = answer?.action;
  if (answer == null || action == null) return;

  await _prepare();
  final db = AppDatabase.defaults();
  await loadHouseholdFormats(db);
  try {
    final queue = OutboxQueue(db);
    final jobs = WorkmanagerJobs();
    final reminders = ReminderService(
      db: db,
      queue: queue,
      notifier: localReminderNotifier,
      settings: SecureSessionStore(),
    );
    final answers = ReminderAnswers(
      db: db,
      reminders: reminders,
      tasks: TasksRepository(
        db: db,
        queue: queue,
        onChanged: () {},
        reminders: reminders,
      ),
      jobs: jobs,
    );
    switch (action) {
      case ReminderAction.done:
        await answers.done(answer.payload);
        if (!jobs.prompt) await _sync(db);
      case ReminderAction.later:
        await answers.later(answer.payload);
    }
  } finally {
    await db.close();
  }
}
