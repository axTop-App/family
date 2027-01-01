import 'package:yuvomi_mobile/core/auth/session.dart';

/// A [SessionStore] that lives as long as the test.
class MemorySessionStore implements SessionStore {
  MemorySessionStore([this.session]);

  Session? session;
  bool enabled = true;
  bool asked = false;
  bool endedByServer = false;
  String? endedDisplayServer;
  int minutes = adminMinutesDefault;
  String? language;
  String theme = 'system';

  @override
  Future<Session?> read() async => session;

  @override
  Future<void> write(Session session) async => this.session = session;

  @override
  Future<void> clear() async => session = null;

  @override
  Future<String> deviceId() async => 'test-device';

  @override
  Future<String?> lastServer() async => session?.server.toString();

  @override
  Future<bool> remindersEnabled() async => enabled;

  @override
  Future<void> setRemindersEnabled(bool enabled) async =>
      this.enabled = enabled;

  @override
  Future<bool> notificationPermissionAsked() async => asked;

  @override
  Future<void> markNotificationPermissionAsked() async => asked = true;

  @override
  Future<void> markEndedByServer() async => endedByServer = true;

  @override
  Future<String?> endedDisplay() async => endedDisplayServer;

  @override
  Future<void> setEndedDisplay(String? server) async =>
      endedDisplayServer = server;

  @override
  Future<bool> takeEndedByServer() async {
    final was = endedByServer;
    endedByServer = false;
    return was;
  }

  @override
  Future<int> adminMinutes() async => minutes;

  /// The minutes of the app's lock; `null` while it is off.
  int? lockMinutes;

  @override
  Future<int?> appLockMinutes() async => lockMinutes;

  @override
  Future<void> setAppLockMinutes(int? minutes) async => lockMinutes = minutes;

  @override
  Future<void> setAdminMinutes(int minutes) async => this.minutes = minutes;

  /// Whether the administration takes a fingerprint or face alone.
  bool biometricOnly = false;

  @override
  Future<bool> adminBiometricOnly() async => biometricOnly;

  @override
  Future<void> setAdminBiometricOnly(bool on) async => biometricOnly = on;

  @override
  Future<String?> appLanguage() async => language;

  @override
  Future<void> setAppLanguage(String? code) async => language = code;

  @override
  Future<String> appTheme() async => theme;

  @override
  Future<void> setAppTheme(String name) async => theme = name;

  bool wall = false;
  String? night;

  @override
  Future<bool> wallMode() async => wall;

  @override
  Future<void> setWallMode(bool on) async => wall = on;

  @override
  Future<String?> nightHours() async => night;

  @override
  Future<void> setNightHours(String? hours) async => night = hours;

  int? timer;

  @override
  Future<int?> wallTimer() async => timer;

  @override
  Future<void> setWallTimer(int? endsAt) async => timer = endsAt;

  int? idle;
  bool clock = true;
  bool cover = false;
  bool nightOnly = false;

  @override
  Future<int?> screensaverIdle() async => idle;

  @override
  Future<void> setScreensaverIdle(int? seconds) async => idle = seconds;

  @override
  Future<bool> screensaverClock() async => clock;

  @override
  Future<void> setScreensaverClock(bool on) async => clock = on;

  @override
  Future<bool> screensaverCover() async => cover;

  @override
  Future<void> setScreensaverCover(bool on) async => cover = on;

  @override
  Future<bool> screensaverNightOnly() async => nightOnly;

  @override
  Future<void> setScreensaverNightOnly(bool on) async => nightOnly = on;
}
