/// Work the system runs for the app while it is closed.
abstract class BackgroundJobs {
  /// Registers the run that repeats about every six hours while there is a
  /// connection. Safe to call again.
  Future<void> startPeriodic();

  /// Asks for one run as soon as there is a connection, also hours from
  /// now: something is waiting for the server and the app may stay closed.
  Future<void> syncSoon();

  /// Whether [syncSoon] keeps that word. Where it does not (iOS starts an
  /// app when it sees fit, if at all), whoever leaves something waiting
  /// also sends it while the app is still awake.
  bool get prompt;

  /// Ends both, for when nobody is signed in any more.
  Future<void> cancelAll();
}
