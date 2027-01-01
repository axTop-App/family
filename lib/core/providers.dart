import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../features/shopping/shopping_repository.dart';
import '../features/tasks/tasks_repository.dart';
import 'api/api_client.dart';
import 'api/device_network.dart';
import 'auth/auth_controller.dart';
import 'auth/session.dart';
import 'db/database.dart';
import 'documents/device_document_files.dart';
import 'documents/document_files.dart';
import 'images/jpeg_encoder.dart';
import 'inventory/device_inventory_photos.dart';
import 'inventory/inventory_photos.dart';
import 'reminders/local_reminder_notifier.dart';
import 'reminders/reminder_answers.dart';
import 'reminders/reminder_notifier.dart';
import 'reminders/reminder_service.dart';
import 'reminders/task_reminder_notes.dart';
import 'rewards/rewards_reader.dart' show taskDefaultPointsKey;
import 'sync/background_jobs.dart';
import 'sync/outbox.dart';
import 'sync/sync_controller.dart';
import 'sync/sync_engine.dart' show householdCurrencyKey, householdTimezoneKey;
import 'sync/workmanager_jobs.dart';
import 'tasks/task_due_notice.dart';

final sessionStoreProvider = Provider<SessionStore>(
  (ref) => SecureSessionStore(),
);

/// The files of documents the device keeps.
final documentFilesProvider = Provider<DocumentFiles>(
  (ref) => deviceDocumentFiles(),
);

/// Writes pixels as a JPEG.
final jpegEncoderProvider = Provider<JpegEncoder>(
  (ref) => const DeviceJpegEncoder(),
);

/// The photos of the inventory the device keeps.
final inventoryPhotosProvider = Provider<InventoryPhotos>(
  (ref) => deviceInventoryPhotos(),
);

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.defaults();
  ref.onDispose(db.close);
  return db;
});

final outboxProvider = Provider<OutboxQueue>(
  (ref) => OutboxQueue(ref.watch(databaseProvider)),
);

/// Server and credential of the signed-in device. It stays the same object
/// while only the account details change, so nothing that talks to the
/// server is rebuilt for a new display name.
final connectionProvider =
    Provider<({Uri server, String credential, bool display})?>((ref) {
      final session = ref.watch(authProvider).value;
      if (session == null) return null;
      return (
        server: session.server,
        credential: session.credential,
        display: session.display,
      );
    });

/// Whether the device runs as a wall display of the household.
final isDisplayProvider = Provider<bool>(
  (ref) => ref.watch(connectionProvider)?.display ?? false,
);

/// Makes the connection every request to the server goes through.
final httpClientFactoryProvider = Provider<http.Client Function()>(
  (ref) => http.Client.new,
);

/// Asks the system whether there is a network.
final deviceNetworkProvider = Provider<Future<bool> Function()>(
  (ref) => deviceHasNetwork,
);

final apiClientProvider = Provider<ApiClient?>((ref) {
  final connection = ref.watch(connectionProvider);
  if (connection == null) return null;
  final api = ApiClient(
    server: connection.server,
    credential: connection.credential,
    display: connection.display,
    httpClient: ref.watch(httpClientFactoryProvider)(),
    hasNetwork: ref.watch(deviceNetworkProvider),
  );
  ref.onDispose(api.close);
  return api;
});

/// The notifier of this isolate; `main` connects it to the system before
/// the first frame.
final reminderNotifierProvider = Provider<ReminderNotifier>(
  (ref) => localReminderNotifier,
);

final backgroundJobsProvider = Provider<BackgroundJobs>(
  (ref) => WorkmanagerJobs(),
);

final reminderServiceProvider = Provider<ReminderService>((ref) {
  final (me, name, decides) = ref.watch(
    authProvider.select(
      (session) => switch (session.value?.account.user) {
        final user? => (user.id, user.displayName, user.isAdmin),
        null => (null, '', false),
      },
    ),
  );
  return ReminderService(
    db: ref.watch(databaseProvider),
    queue: ref.watch(outboxProvider),
    notifier: ref.watch(reminderNotifierProvider),
    settings: ref.watch(sessionStoreProvider),
    api: ref.watch(apiClientProvider),
    me: me,
    name: name,
    decides: decides,
  );
});

final taskReminderNotesProvider = Provider<TaskReminderNotes>(
  (ref) => TaskReminderNotes(
    db: ref.watch(databaseProvider),
    queue: ref.watch(outboxProvider),
  ),
);

final shoppingRepositoryProvider = Provider<ShoppingRepository>((ref) {
  return ShoppingRepository(
    db: ref.watch(databaseProvider),
    queue: ref.watch(outboxProvider),
    api: ref.watch(apiClientProvider),
    onChanged: () => ref.read(syncProvider.notifier).request(),
  );
});

final tasksRepositoryProvider = Provider<TasksRepository>((ref) {
  return TasksRepository(
    db: ref.watch(databaseProvider),
    queue: ref.watch(outboxProvider),
    onChanged: () => ref.read(syncProvider.notifier).request(),
    reminders: ref.watch(reminderServiceProvider),
  );
});

final reminderAnswersProvider = Provider<ReminderAnswers>((ref) {
  return ReminderAnswers(
    db: ref.watch(databaseProvider),
    reminders: ref.watch(reminderServiceProvider),
    tasks: ref.watch(tasksRepositoryProvider),
    jobs: ref.watch(backgroundJobsProvider),
  );
});

/// How many changes made on the device still wait for the server.
final pendingChangesProvider = StreamProvider<int>(
  (ref) => ref.watch(outboxProvider).watchCount(),
);

/// Changes the server refused, newest first.
final syncIssuesProvider = StreamProvider<List<SyncIssueRow>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.syncIssues)
        ..orderBy([(i) => OrderingTerm.desc(i.id)])
        ..limit(50))
      .watch();
});

/// Tasks whose due date took reminders of other members along on the
/// server and nobody has been told yet, by title.
final taskDueNoticeProvider = StreamProvider<List<String>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(taskDueNoticeKey)))
      .watchSingleOrNull()
      .map((row) => decodeTaskDueNotice(row?.value));
});

/// The name of the time zone the household keeps its due dates and most of
/// its appointments in; `null` until a sync has read it.
final householdZoneProvider = StreamProvider<String?>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(householdTimezoneKey)))
      .watchSingleOrNull()
      .map((row) => row?.value)
      .distinct();
});

/// The currency of the household, a three-letter code; `null` until a sync
/// has read it.
final householdCurrencyProvider = StreamProvider<String?>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(householdCurrencyKey)))
      .watchSingleOrNull()
      .map((row) => row?.value)
      .distinct();
});

/// The points the household gives a new task that names none; `null` until
/// a sync has read them, and for an account that may not read the tasks.
final taskDefaultPointsProvider = StreamProvider<int?>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(taskDefaultPointsKey)))
      .watchSingleOrNull()
      .map((row) => int.tryParse(row?.value ?? ''))
      .distinct();
});
