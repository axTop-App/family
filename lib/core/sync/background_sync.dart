import 'package:http/http.dart' as http;

import '../../l10n/app_localizations.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/session.dart';
import '../db/database.dart';
import '../documents/document_files.dart';
import '../inventory/inventory_photos.dart';
import '../reminders/reminder_notifier.dart';
import '../reminders/reminder_service.dart';
import 'background_jobs.dart';
import 'outbox.dart';
import 'sync_engine.dart';
import 'sync_lock.dart';

/// How a run without the app ended.
enum BackgroundOutcome {
  /// Nobody is signed in on this device.
  signedOut,

  /// Waiting changes are sent, the server state is read and the reminders
  /// are planned.
  synced,

  /// Another sync holds the database, usually the open app. Nothing was
  /// sent; the system should try again shortly.
  busy,

  /// The server could not be reached or stumbled. Everything stays as it
  /// was; the system should try again later.
  unreachable,

  /// The server no longer accepts the credential. The device is signed out
  /// and all reminders are taken back.
  sessionEnded,

  /// The server answered something the app cannot work with.
  failed,
}

/// A run can be asked to start while it is still at work. It goes round
/// again for what was queued meanwhile, but not forever.
const _maxRounds = 3;

/// One sync and one refresh of the reminders without the app: no screen, no
/// Riverpod. The system starts it every few hours and after an answer to a
/// notification queued something.
///
/// The open app may be syncing at the same moment in another isolate; the
/// lock in the database keeps the two apart.
Future<BackgroundOutcome> runBackgroundSync({
  required SessionStore store,
  required AppDatabase db,
  required ReminderNotifier notifier,
  required BackgroundJobs jobs,
  http.Client? httpClient,
  DateTime Function()? clock,
  AppLocalizations Function()? texts,
  DocumentFiles? documentFiles,
  InventoryPhotos? inventoryPhotos,
}) async {
  final session = await store.read();
  if (session == null) return BackgroundOutcome.signedOut;

  final api = ApiClient(
    server: session.server,
    credential: session.credential,
    display: session.display,
    httpClient: httpClient,
  );
  final queue = OutboxQueue(db, clock: clock);
  final engine = SyncEngine(
    db: db,
    queue: queue,
    api: api,
    lock: SyncLock(db, clock: clock),
    clock: clock,
    documentFiles: documentFiles,
    inventoryPhotos: inventoryPhotos,
  );
  // The switch of the household as the last run read it; the stored session
  // may be behind.
  final disabled = await readDisabledModules(db);
  engine.readableModules = {
    for (final module in syncedModules)
      if (session.canRead(module) && !disabled.contains(module)) module,
  };
  final reminders = ReminderService(
    db: db,
    queue: queue,
    notifier: notifier,
    settings: store,
    api: api,
    me: session.account.user.id,
    name: session.account.user.displayName,
    decides: session.account.user.isAdmin,
    lock: SyncLock(db, clock: clock),
    clock: clock,
    texts: texts,
  );

  try {
    for (var round = 0; round < _maxRounds; round++) {
      final report = await engine.run();
      if (report.busy) return BackgroundOutcome.busy;
      if (await queue.next() == null) break;
    }
    final refreshed = await reminders.refresh();
    return refreshed == RefreshOutcome.busy
        ? BackgroundOutcome.busy
        : BackgroundOutcome.synced;
  } on ApiException catch (e) {
    if (e.kind == ApiErrorKind.unauthorized) {
      // The same as in the open app: the data stays for the next sign-in of
      // the same person, the reminders go.
      await store.clear();
      await store.markEndedByServer();
      await reminders.removeAll();
      await jobs.cancelAll();
      return BackgroundOutcome.sessionEnded;
    }
    return e.isTransient
        ? BackgroundOutcome.unreachable
        : BackgroundOutcome.failed;
  } finally {
    api.close();
  }
}
