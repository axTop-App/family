import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import 'background_jobs.dart';

/// Name of the task the background entry point is started with.
const backgroundSyncTask = 'sync';

const _periodicName = 'yuvomi.sync.periodic';
const _soonName = 'yuvomi.sync.soon';

/// The one name iOS knows the sync by; it stands in `Info.plist` and in
/// `AppDelegate.swift` as well.
const iosRefreshName = 'app.axtop.family.sync';

/// Both jobs wait for a connection instead of running into the void.
final _whenConnected = Constraints(networkType: NetworkType.connected);

/// [BackgroundJobs] on Android's WorkManager. Neither job is expedited or
/// long-running, so none ever becomes a foreground service.
///
/// On iOS the system decides when an app may refresh itself; the times are
/// the earliest ones and nothing is promised.
class WorkmanagerJobs implements BackgroundJobs {
  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<void> _refreshAfter(Duration delay) =>
      Workmanager().registerPeriodicTask(
        iosRefreshName,
        backgroundSyncTask,
        initialDelay: delay,
      );

  @override
  Future<void> startPeriodic() async {
    if (_ios) return _refreshAfter(const Duration(hours: 6));
    if (!_supported) return;
    await Workmanager().registerPeriodicTask(
      _periodicName,
      backgroundSyncTask,
      frequency: const Duration(hours: 6),
      // Whoever registers this has the app open and is syncing anyway.
      initialDelay: const Duration(hours: 6),
      constraints: _whenConnected,
      // Keeps the rhythm of a job that is already registered.
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 1),
    );
  }

  @override
  Future<void> syncSoon() async {
    if (_ios) {
      return _refreshAfter(const Duration(minutes: 15));
    }
    if (!_supported) return;
    await Workmanager().registerOneOffTask(
      _soonName,
      backgroundSyncTask,
      constraints: _whenConnected,
      // One that already waits will send everything; a run in progress
      // looks once more before it ends.
      existingWorkPolicy: ExistingWorkPolicy.keep,
      // A server that only answers inside the home network is tried again
      // at growing intervals until the phone is back there.
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(seconds: 30),
    );
  }

  @override
  bool get prompt => !_ios;

  @override
  Future<void> cancelAll() async {
    if (_ios) return Workmanager().cancelByUniqueName(iosRefreshName);
    if (!_supported) return;
    await Workmanager().cancelByUniqueName(_periodicName);
    await Workmanager().cancelByUniqueName(_soonName);
  }
}
