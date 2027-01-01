import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/device_place.dart';
import '../api/api_exception.dart';
import '../api/auth_api.dart';
import '../auth/auth_controller.dart';
import '../auth/session.dart';
import '../providers.dart';
import '../reminders/reminders_controller.dart';
import '../today/weather_follow.dart';
import 'background_jobs.dart';
import 'sync_engine.dart';

enum SyncPhase { idle, syncing, offline, error }

class SyncStatus {
  const SyncStatus({required this.phase, this.lastSuccess, this.error});

  final SyncPhase phase;
  final DateTime? lastSuccess;
  final ApiException? error;
}

/// While the app is open, the server is asked this often what changed.
const _pollInterval = Duration(seconds: 30);

/// How often the app in front tries again while the server cannot be
/// reached. A part of [_pollInterval].
const _offlinePollInterval = Duration(seconds: 5);

/// How often it is asked whether another device changed something, where the
/// server counts changes. A multiple of [_offlinePollInterval].
const _livePollInterval = Duration(seconds: 10);

/// Changes made in quick succession go out together.
const _debounce = Duration(milliseconds: 350);

/// Permissions are read again this often, and whenever a read is refused.
const _accountMaxAge = Duration(minutes: 10);

/// While a background run holds the database, the app asks again this often.
const _busyRetry = Duration(seconds: 2);

/// The key of `meta` for when the last sync got through, so that it still
/// says how old the data is after a restart without a network.
const lastSyncKey = 'last_sync';

/// The rights the last run went by, as [rightsKeyOf] writes them.
const rightsSeenKey = 'sync_rights_seen';

/// What [session] may do in every module, as one text to compare.
String rightsKeyOf(Session session) {
  final modules = session.account.modules.keys.toList()..sort();
  return [
    for (final module in modules) '$module:${session.moduleAccess(module)}',
  ].join(',');
}

final syncProvider = NotifierProvider<SyncController, SyncStatus>(
  SyncController.new,
);

/// Decides when a sync runs: after every change, when the app comes back to
/// the front, and on a timer while it is open. Only one run is ever active,
/// also next to a run in the background.
class SyncController extends Notifier<SyncStatus> {
  SyncEngine? _engine;
  BackgroundJobs? _jobs;
  Timer? _debounceTimer;
  Timer? _pollTimer;
  AppLifecycleListener? _lifecycle;
  Future<void>? _running;
  bool _again = false;

  /// Somebody asked for a sync since the last run began: the next one also
  /// reads what is otherwise only read every few minutes.
  bool _freshWanted = false;
  bool _foreground = true;
  DateTime? _accountReadAt;

  @override
  SyncStatus build() {
    final api = ref.watch(apiClientProvider);
    ref.onDispose(_stop);
    if (api == null) return const SyncStatus(phase: SyncPhase.idle);

    _engine = SyncEngine(
      db: ref.watch(databaseProvider),
      queue: ref.watch(outboxProvider),
      api: api,
      documentFiles: ref.watch(documentFilesProvider),
      inventoryPhotos: ref.watch(inventoryPhotosProvider),
    );
    // While somebody is signed in, the sync also runs without the app:
    // every few hours, to send what waits and to keep the reminders planned.
    // A wall display stays in front and plans no reminders.
    final jobs = ref.watch(backgroundJobsProvider);
    _jobs = jobs;
    unawaited(
      _quietly(
        ref.watch(isDisplayProvider) ? jobs.cancelAll : jobs.startPeriodic,
      ),
    );
    // Without a connection the app looks for one more often, so that
    // what waits goes out soon after it is back.
    var ticks = 0;
    _pollTimer = Timer.periodic(_offlinePollInterval, (_) {
      ticks++;
      if (!_foreground) return;
      final due =
          ticks % (_pollInterval.inSeconds ~/ _offlinePollInterval.inSeconds) ==
          0;
      if (due || state.phase == SyncPhase.offline) {
        request();
      } else if (ticks %
              (_livePollInterval.inSeconds ~/ _offlinePollInterval.inSeconds) ==
          0) {
        unawaited(lookForChanges());
      }
    });
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _foreground = true;
        request();
      },
      onHide: () {
        _foreground = false;
        unawaited(_quietly(_handOverWaitingChanges));
      },
    );
    scheduleMicrotask(request);
    unawaited(_quietly(() => _recallLastSync(_engine!)));
    return const SyncStatus(phase: SyncPhase.idle);
  }

  Future<void> _recallLastSync(SyncEngine engine) async {
    final at = DateTime.tryParse(await engine.db.readMeta(lastSyncKey) ?? '');
    if (at == null || !ref.mounted || !identical(engine, _engine)) return;
    if (state.lastSuccess != null) return;
    state = SyncStatus(
      phase: state.phase,
      lastSuccess: at.toLocal(),
      error: state.error,
    );
  }

  void _stop() {
    _debounceTimer?.cancel();
    _pollTimer?.cancel();
    _lifecycle?.dispose();
    _debounceTimer = null;
    _pollTimer = null;
    _lifecycle = null;
    _engine = null;
    _jobs = null;
    _accountReadAt = null;
  }

  /// The app leaves the screen with changes still waiting, for example
  /// without a connection. A background run sends them once there is one.
  Future<void> _handOverWaitingChanges() async {
    final engine = _engine;
    final jobs = _jobs;
    if (engine == null || jobs == null) return;
    if (await engine.queue.next() == null) return;
    if (!jobs.prompt) {
      _debounceTimer?.cancel();
      await _start();
      if (await engine.queue.next() == null) return;
    }
    await jobs.syncSoon();
  }

  /// Where the account wants it, the place of its weather follows the
  /// device: at most every half hour, only in front, and never asking for
  /// the permission. The sync does not wait for the device to say where it
  /// is.
  Future<void> _followPlace(SyncEngine engine) async {
    final now = DateTime.now();
    if (!await placeFollowDue(engine.db, now)) return;
    final place = ref.read(devicePlaceProvider);
    unawaited(
      _quietly(
        () =>
            followPlace(api: engine.api, db: engine.db, place: place, now: now),
      ),
    );
  }

  /// Background jobs are a help, never a reason for the app to stumble.
  Future<void> _quietly(Future<void> Function() job) async {
    try {
      await job();
    } catch (e, stack) {
      debugPrint('background job: $e\n$stack');
    }
  }

  /// Asks the server whether another device changed something, and starts a
  /// sync if so.
  Future<void> lookForChanges() async {
    final engine = _engine;
    if (engine == null || _running != null || state.phase != SyncPhase.idle) {
      return;
    }
    if (await engine.changedElsewhere() &&
        ref.mounted &&
        identical(engine, _engine)) {
      request();
    }
  }

  /// Asks for a sync soon. Safe to call as often as wanted.
  void request() {
    if (_engine == null) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounce, _start);
  }

  /// Runs a sync now and completes when it is through, for pull-to-refresh.
  /// Appointments and the notes of the day are read whatever their age.
  Future<void> syncNow() {
    _debounceTimer?.cancel();
    _freshWanted = true;
    return _start();
  }

  /// Like [syncNow], and says whether the run got through. For a change
  /// that was just written and wants the calendar to show it.
  Future<bool> syncNowChecked() async {
    await syncNow();
    return ref.mounted && state.phase == SyncPhase.idle;
  }

  /// Reads again what the account may do: the server refused something the
  /// device thought it could do.
  Future<void> refreshAccount() async {
    final engine = _engine;
    if (engine != null) await _refreshAccount(engine);
  }

  Future<void> _start() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    final run = _loop().whenComplete(() => _running = null);
    _running = run;
    return run;
  }

  Future<void> _loop() async {
    do {
      _again = false;
      await _once();
    } while (_again && ref.mounted && state.phase == SyncPhase.idle);
  }

  Future<void> _once() async {
    final engine = _engine;
    final session = ref.read(authProvider).value;
    if (engine == null || session == null) return;
    engine.readableModules = {
      for (final module in syncedModules)
        if (session.canRead(module)) module,
    };
    // Somebody asked for this run, as by pulling a page down.
    final asked = _freshWanted;
    var fresh = asked;
    _freshWanted = false;
    final previous = state;
    state = SyncStatus(
      phase: SyncPhase.syncing,
      lastSuccess: previous.lastSuccess,
    );
    try {
      // What the account may do changed since the last run: what an area
      // answers goes by the rights, a name of a contact under a birthday
      // or the shifts in the calendar, so everything is read whatever its
      // age.
      final rights = rightsKeyOf(session);
      if (await engine.db.readMeta(rightsSeenKey) case final seen
          when seen != rights) {
        if (seen != null) fresh = true;
        await engine.db.writeMeta(rightsSeenKey, rights);
      }
      if (!ref.mounted || !identical(engine, _engine)) return;
      if (_foreground && !ref.read(isDisplayProvider)) {
        await _quietly(() => _followPlace(engine));
        if (!ref.mounted || !identical(engine, _engine)) return;
      }
      var report = await engine.run(fresh: fresh);
      // A background run is at work. The app waits its turn; the status
      // stays on "syncing" until its own run is through.
      while (report.busy) {
        await Future<void>.delayed(_busyRetry);
        if (!ref.mounted || !identical(engine, _engine)) return;
        report = await engine.run(fresh: fresh);
      }
      if (!ref.mounted || !identical(engine, _engine)) return;
      final now = DateTime.now();
      state = SyncStatus(phase: SyncPhase.idle, lastSuccess: now);
      await engine.db.writeMeta(lastSyncKey, now.toUtc().toIso8601String());
      if (!ref.mounted || !identical(engine, _engine)) return;
      // What the household switched on or off since the last run: the
      // session follows, and one more run drops or reads the area's data.
      final disabled = await readDisabledModules(engine.db);
      if (!ref.mounted || !identical(engine, _engine)) return;
      final known = ref.read(authProvider).value?.disabledModules;
      if (known != null &&
          (known.length != disabled.length || !known.containsAll(disabled))) {
        await ref.read(authProvider.notifier).updateDisabledModules(disabled);
        if (!ref.mounted || !identical(engine, _engine)) return;
        _again = true;
      }
      // What the account took out of its navigation, maybe in the web app.
      final hidden = await readHiddenModules(engine.db);
      if (!ref.mounted || !identical(engine, _engine)) return;
      final shown = ref.read(authProvider).value?.hiddenModules;
      if (hidden != null &&
          shown != null &&
          (shown.length != hidden.length || !shown.containsAll(hidden))) {
        await ref.read(authProvider.notifier).updateHiddenModules(hidden);
        if (!ref.mounted || !identical(engine, _engine)) return;
      }
      // Who was just made an admin, or given an area, pulls the page down
      // and expects to see it.
      final readAt = _accountReadAt;
      if (asked ||
          report.forbiddenModules.isNotEmpty ||
          readAt == null ||
          DateTime.now().difference(readAt) > _accountMaxAge) {
        await _refreshAccount(engine);
      }
      if (!ref.mounted || !identical(engine, _engine)) return;
      final reminders = ref.read(remindersControllerProvider);
      if (report.remindersChanged) {
        // A reminder set in the app is due to be planned now, not whenever
        // the plan is next brought in line.
        await reminders.refreshNow();
      } else {
        await reminders.afterSync();
      }
    } on ApiException catch (e) {
      if (!ref.mounted || !identical(engine, _engine)) return;
      if (e.kind == ApiErrorKind.unauthorized) {
        await ref.read(authProvider.notifier).sessionEnded();
        return;
      }
      state = SyncStatus(
        phase: e.kind == ApiErrorKind.network
            ? SyncPhase.offline
            : SyncPhase.error,
        lastSuccess: state.lastSuccess,
        error: e,
      );
    } catch (e, stack) {
      debugPrint('sync failed: $e\n$stack');
      if (!ref.mounted || !identical(engine, _engine)) return;
      state = SyncStatus(
        phase: SyncPhase.error,
        lastSuccess: state.lastSuccess,
      );
    }
  }

  Future<void> _refreshAccount(SyncEngine engine) async {
    try {
      final account = await fetchAccount(engine.api);
      if (!ref.mounted || !identical(engine, _engine)) return;
      _accountReadAt = DateTime.now();
      await ref.read(authProvider.notifier).updateAccount(account);
    } on ApiException {
      // The next successful run tries again.
    }
  }
}
