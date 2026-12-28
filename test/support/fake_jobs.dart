import 'package:yuvomi_mobile/core/sync/background_jobs.dart';

/// Counts what the app asks the system to run in the background.
class FakeJobs implements BackgroundJobs {
  bool periodic = false;
  int soon = 0;
  int cancelled = 0;

  @override
  Future<void> startPeriodic() async => periodic = true;

  @override
  Future<void> syncSoon() async => soon++;

  @override
  bool prompt = true;

  @override
  Future<void> cancelAll() async {
    periodic = false;
    cancelled++;
  }
}
