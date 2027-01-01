import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import '../api/auth_api.dart';
import '../reminders/reminder_service.dart';

/// A signed-in device: which server, which credential, and who.
class Session {
  const Session({
    required this.server,
    required this.credential,
    required this.account,
    this.disabledModules = const {},
    this.hiddenModules = const {},
    this.display = false,
  });

  final Uri server;
  final String credential;
  final Account account;

  /// Whether the device is paired as a wall display of the household: the
  /// [credential] is the display's, the [account] one without a person.
  final bool display;

  /// The areas the household has switched off, by the names `/preferences`
  /// lists under `disabled_modules`. The server locks nothing for them; the
  /// app leaves them out like the web app does.
  final Set<String> disabledModules;

  /// The areas the account has taken out of its own navigation, by the
  /// names `/preferences` lists under `hidden_modules`. They stay reachable;
  /// "More" and the bar below leave them out.
  final Set<String> hiddenModules;

  /// Identifies the account across sign-ins, to decide whether data held on
  /// the device still belongs to whoever signs in.
  String get owner => '${account.user.id}@$server';

  Session withAccount(Account account) => Session(
    server: server,
    credential: credential,
    account: account,
    disabledModules: disabledModules,
    hiddenModules: hiddenModules,
    display: display,
  );

  /// The same sign-in with a new credential, as after a new password.
  Session withCredential(String credential) => Session(
    server: server,
    credential: credential,
    account: account,
    disabledModules: disabledModules,
    hiddenModules: hiddenModules,
    display: display,
  );

  Session withDisabledModules(Set<String> disabled) => Session(
    server: server,
    credential: credential,
    account: account,
    disabledModules: disabled,
    hiddenModules: hiddenModules,
    display: display,
  );

  Session withHiddenModules(Set<String> hidden) => Session(
    server: server,
    credential: credential,
    account: account,
    disabledModules: disabledModules,
    hiddenModules: hidden,
    display: display,
  );

  /// Whether the account has taken the area of this name out of its
  /// navigation.
  bool hidden(String name) => hiddenModules.contains(name);

  /// Whether the household has switched the area of this name off.
  bool switchedOff(String name) => disabledModules.contains(name);

  /// `write`, `read` or `none`. A module the household has switched off
  /// counts as `none`, whatever the account may do.
  String moduleAccess(String module) =>
      switchedOff(module) ? 'none' : account.modules[module] ?? 'none';
  bool canRead(String module) => moduleAccess(module) != 'none';
  bool canWrite(String module) => moduleAccess(module) == 'write';

  /// Whether the account may change entries of [module] that somebody else
  /// created and that it is not assigned to. Where the device does not know
  /// yet, it counts as allowed: the server decides either way.
  bool mayEditOthers(String module) =>
      account.capabilities['${module}_edit_others'] != 'none';

  /// Whether the account may change the household's own order of tasks.
  /// Where the device does not know yet, it counts as allowed: the server
  /// decides either way.
  bool get mayReorderTasks =>
      canWrite('tasks') &&
      account.capabilities['tasks_reorder_family'] != 'none';

  /// Whether the account sees what the things of the inventory cost. Where
  /// the device does not know yet, it counts as allowed: the server leaves
  /// the prices out either way.
  bool get maySeeInventoryPrices =>
      account.capabilities['inventory_view_prices'] != 'none';

  /// Whether the account may keep a fasting diary. Where the device does
  /// not know yet, it counts as allowed: the server refuses either way.
  bool get mayFast => account.capabilities['health_use_fasting'] != 'none';

  Map<String, dynamic> toJson() => {
    'server': server.toString(),
    'credential': credential,
    'account': account.toJson(),
    'disabled_modules': disabledModules.toList()..sort(),
    'hidden_modules': hiddenModules.toList()..sort(),
    if (display) 'display': true,
  };

  static Session? fromJson(Map<String, dynamic> json) {
    final server = Uri.tryParse(json['server'] as String? ?? '');
    final credential = json['credential'];
    final account = json['account'];
    if (server == null ||
        credential is! String ||
        account is! Map<String, dynamic>) {
      return null;
    }
    final disabled = json['disabled_modules'];
    final hidden = json['hidden_modules'];
    return Session(
      server: server,
      credential: credential,
      account: Account.fromJson(account),
      disabledModules: disabled is List
          ? disabled.whereType<String>().toSet()
          : const {},
      hiddenModules: hidden is List
          ? hidden.whereType<String>().toSet()
          : const {},
      display: json['display'] == true,
    );
  }
}

/// Where the session survives an app restart, together with what belongs
/// to the device rather than to whoever is signed in.
abstract class SessionStore implements ReminderSwitch {
  Future<Session?> read();
  Future<void> write(Session session);

  /// Forgets the session. Everything else in here stays.
  Future<void> clear();

  /// Stable per installation; the server replaces an earlier credential of
  /// the same device instead of listing the phone twice.
  Future<String> deviceId();

  /// The server used last, to prefill the sign-in after signing out.
  Future<String?> lastServer();

  /// Whether reminders are wanted on this device; on until turned off.
  @override
  Future<bool> remindersEnabled();
  Future<void> setRemindersEnabled(bool enabled);

  /// Whether the person was asked once to allow notifications. The app does
  /// not ask a second time on its own, also not after signing in again.
  Future<bool> notificationPermissionAsked();
  Future<void> markNotificationPermissionAsked();

  /// Left by a background run that found the credential no longer accepted,
  /// so the app can say why it shows the sign-in when it is opened next.
  Future<void> markEndedByServer();

  /// Reads and removes that mark.
  Future<bool> takeEndedByServer();

  /// The server of a wall display whose pairing the server ended, so the
  /// app opens the pairing again, also after a restart; `null` for none.
  Future<String?> endedDisplay();
  Future<void> setEndedDisplay(String? server);

  /// For how many minutes unlocking the administration holds; one of
  /// [adminMinutesChoices], [adminMinutesDefault] until the person chooses.
  Future<int> adminMinutes();
  Future<void> setAdminMinutes(int minutes);

  /// Whether only a fingerprint or face opens the administration and
  /// confirms a booking, and the lock of the device (PIN, pattern,
  /// password) does not. Off until the person turns it on.
  Future<bool> adminBiometricOnly();
  Future<void> setAdminBiometricOnly(bool on);

  /// After how many minutes in the background the app locks itself; one of
  /// [appLockMinutesChoices], or `null` where the lock is off.
  Future<int?> appLockMinutes();
  Future<void> setAppLockMinutes(int? minutes);

  /// The language the app speaks on this device, `de` or `en`; `null`
  /// where it follows the system.
  Future<String?> appLanguage();
  Future<void> setAppLanguage(String? code);

  /// The look of the app on this device: `system`, `light` or `dark`.
  Future<String> appTheme();
  Future<void> setAppTheme(String name);

  /// Whether "Today" shows as the wall on this device, as the web app keeps
  /// it in `yuvomi-wall-mode`.
  Future<bool> wallMode();
  Future<void> setWallMode(bool on);

  /// The night hours of this device as `from-until` (`22-6`); `null` for
  /// the default. A wall display takes its own from the server instead.
  Future<String?> nightHours();
  Future<void> setNightHours(String? hours);

  /// When the kitchen timer of the wall ends, in milliseconds since the
  /// epoch, as the web app keeps it in `yuvomi-wall-timer`; `null` for none.
  Future<int?> wallTimer();
  Future<void> setWallTimer(int? endsAt);

  /// How long this device stays untouched before the photo screensaver,
  /// in seconds; `null` for the default. Whether it shows the time, and
  /// whether a photo fills the screen.
  Future<int?> screensaverIdle();
  Future<void> setScreensaverIdle(int? seconds);
  Future<bool> screensaverClock();
  Future<void> setScreensaverClock(bool on);
  Future<bool> screensaverCover();
  Future<void> setScreensaverCover(bool on);

  /// Whether it starts by itself only in the night hours.
  Future<bool> screensaverNightOnly();
  Future<void> setScreensaverNightOnly(bool on);
}

/// The times an unlocking of the administration can hold, in minutes.
const adminMinutesChoices = [1, 5, 15, 30, 60];
const adminMinutesDefault = 15;

/// The times the app may stay in the background before it locks itself,
/// in minutes: those of the administration.
const appLockMinutesChoices = adminMinutesChoices;
const appLockMinutesDefault = 5;

class SecureSessionStore implements SessionStore {
  SecureSessionStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          // On iOS: readable by a run in the background while the device is
          // locked, and never carried over to another device.
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  static const _sessionKey = 'session';
  static const _deviceIdKey = 'device_id';
  static const _lastServerKey = 'last_server';
  static const _remindersOffKey = 'reminders_off';
  static const _permissionAskedKey = 'notification_permission_asked';
  static const _endedByServerKey = 'ended_by_server';
  static const _endedDisplayKey = 'ended_display';
  static const _adminMinutesKey = 'admin_minutes';
  static const _adminBiometricKey = 'admin_biometric_only';
  static const _appLockKey = 'app_lock_minutes';
  static const _languageKey = 'app_language';
  static const _themeKey = 'app_theme';
  static const _wallModeKey = 'wall_mode';
  static const _nightHoursKey = 'night_hours';
  static const _wallTimerKey = 'wall_timer';
  static const _screensaverIdleKey = 'screensaver_idle';
  static const _screensaverClockKey = 'screensaver_clock';
  static const _screensaverCoverKey = 'screensaver_cover';
  static const _screensaverNightOnlyKey = 'screensaver_night_only';

  @override
  Future<Session?> read() async {
    final raw = await _storage.read(key: _sessionKey);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      return json is Map<String, dynamic> ? Session.fromJson(json) : null;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(Session session) async {
    await _storage.write(key: _sessionKey, value: jsonEncode(session.toJson()));
    await _storage.write(key: _lastServerKey, value: session.server.toString());
  }

  @override
  Future<void> clear() => _storage.delete(key: _sessionKey);

  @override
  Future<String> deviceId() async {
    final existing = await _storage.read(key: _deviceIdKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final created = const Uuid().v4();
    await _storage.write(key: _deviceIdKey, value: created);
    return created;
  }

  @override
  Future<String?> lastServer() => _storage.read(key: _lastServerKey);

  @override
  Future<bool> remindersEnabled() async =>
      await _storage.read(key: _remindersOffKey) == null;

  @override
  Future<void> setRemindersEnabled(bool enabled) => enabled
      ? _storage.delete(key: _remindersOffKey)
      : _storage.write(key: _remindersOffKey, value: '1');

  @override
  Future<bool> notificationPermissionAsked() async =>
      await _storage.read(key: _permissionAskedKey) != null;

  @override
  Future<void> markNotificationPermissionAsked() =>
      _storage.write(key: _permissionAskedKey, value: '1');

  @override
  Future<void> markEndedByServer() =>
      _storage.write(key: _endedByServerKey, value: '1');

  @override
  Future<bool> takeEndedByServer() async {
    final marked = await _storage.read(key: _endedByServerKey) != null;
    if (marked) await _storage.delete(key: _endedByServerKey);
    return marked;
  }

  @override
  Future<String?> endedDisplay() => _storage.read(key: _endedDisplayKey);

  @override
  Future<void> setEndedDisplay(String? server) => server == null
      ? _storage.delete(key: _endedDisplayKey)
      : _storage.write(key: _endedDisplayKey, value: server);

  @override
  Future<int> adminMinutes() async {
    final kept = int.tryParse(await _storage.read(key: _adminMinutesKey) ?? '');
    return adminMinutesChoices.contains(kept) ? kept! : adminMinutesDefault;
  }

  @override
  Future<void> setAdminMinutes(int minutes) =>
      _storage.write(key: _adminMinutesKey, value: '$minutes');

  @override
  Future<bool> adminBiometricOnly() async =>
      await _storage.read(key: _adminBiometricKey) == '1';

  @override
  Future<void> setAdminBiometricOnly(bool on) => on
      ? _storage.write(key: _adminBiometricKey, value: '1')
      : _storage.delete(key: _adminBiometricKey);

  @override
  Future<int?> appLockMinutes() async {
    final kept = int.tryParse(await _storage.read(key: _appLockKey) ?? '');
    return appLockMinutesChoices.contains(kept) ? kept : null;
  }

  @override
  Future<void> setAppLockMinutes(int? minutes) => minutes == null
      ? _storage.delete(key: _appLockKey)
      : _storage.write(key: _appLockKey, value: '$minutes');

  @override
  Future<String?> appLanguage() => _storage.read(key: _languageKey);

  @override
  Future<void> setAppLanguage(String? code) => code == null
      ? _storage.delete(key: _languageKey)
      : _storage.write(key: _languageKey, value: code);

  @override
  Future<String> appTheme() async =>
      await _storage.read(key: _themeKey) ?? 'system';

  @override
  Future<void> setAppTheme(String name) =>
      _storage.write(key: _themeKey, value: name);

  @override
  Future<bool> wallMode() async =>
      await _storage.read(key: _wallModeKey) == '1';

  @override
  Future<void> setWallMode(bool on) => on
      ? _storage.write(key: _wallModeKey, value: '1')
      : _storage.delete(key: _wallModeKey);

  @override
  Future<String?> nightHours() => _storage.read(key: _nightHoursKey);

  @override
  Future<void> setNightHours(String? hours) => hours == null
      ? _storage.delete(key: _nightHoursKey)
      : _storage.write(key: _nightHoursKey, value: hours);

  @override
  Future<int?> wallTimer() async =>
      int.tryParse(await _storage.read(key: _wallTimerKey) ?? '');

  @override
  Future<void> setWallTimer(int? endsAt) => endsAt == null
      ? _storage.delete(key: _wallTimerKey)
      : _storage.write(key: _wallTimerKey, value: '$endsAt');

  // As the web app: the default is no key.
  @override
  Future<int?> screensaverIdle() async =>
      int.tryParse(await _storage.read(key: _screensaverIdleKey) ?? '');

  @override
  Future<void> setScreensaverIdle(int? seconds) => seconds == null
      ? _storage.delete(key: _screensaverIdleKey)
      : _storage.write(key: _screensaverIdleKey, value: '$seconds');

  @override
  Future<bool> screensaverClock() async =>
      await _storage.read(key: _screensaverClockKey) != '0';

  @override
  Future<void> setScreensaverClock(bool on) => on
      ? _storage.delete(key: _screensaverClockKey)
      : _storage.write(key: _screensaverClockKey, value: '0');

  @override
  Future<bool> screensaverCover() async =>
      await _storage.read(key: _screensaverCoverKey) == '1';

  @override
  Future<void> setScreensaverCover(bool on) => on
      ? _storage.write(key: _screensaverCoverKey, value: '1')
      : _storage.delete(key: _screensaverCoverKey);

  @override
  Future<bool> screensaverNightOnly() async =>
      await _storage.read(key: _screensaverNightOnlyKey) == '1';

  @override
  Future<void> setScreensaverNightOnly(bool on) => on
      ? _storage.write(key: _screensaverNightOnlyKey, value: '1')
      : _storage.delete(key: _screensaverNightOnlyKey);
}
