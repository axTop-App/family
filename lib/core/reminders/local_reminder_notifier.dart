import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../l10n/app_localizations.dart';
import 'reminder_notifier.dart';
import 'reminder_origins.dart';
import 'reminder_texts.dart';

/// Name of the drawable every notification carries in the status bar
/// (`android/app/src/main/res/drawable/ic_stat_reminder.xml`).
const _smallIcon = 'ic_stat_reminder';

/// The kinds of notifications iOS knows: with "Done" and "Later", and with
/// "Later" alone.
const _completableCategory = 'reminder_completable';
const _otherCategory = 'reminder';

/// A person's answer to a notification: tapped ([action] is `null`) or one
/// of the [ReminderAction]s.
class ReminderResponse {
  const ReminderResponse({required this.payload, this.action});

  final ReminderPayload payload;
  final String? action;

  static ReminderResponse? of(NotificationResponse response) {
    if (response.notificationResponseType ==
        NotificationResponseType.notificationDismissed) {
      return null;
    }
    final payload = ReminderPayload.decode(response.payload);
    if (payload == null) return null;
    final action = response.actionId;
    return ReminderResponse(
      payload: payload,
      action: action == null || action.isEmpty ? null : action,
    );
  }
}

/// The notifier of this isolate. The plugin behind it keeps one set of
/// callbacks per isolate, so everything in an isolate has to share one
/// notifier: a second one would take the taps away from the first.
final localReminderNotifier = LocalReminderNotifier();

/// [ReminderNotifier] on top of `flutter_local_notifications`: alarms of the
/// system that survive a closed app and a restart, on Android and iOS;
/// elsewhere every call does nothing.
class LocalReminderNotifier implements ReminderNotifier {
  LocalReminderNotifier({
    FlutterLocalNotificationsPlugin? plugin,
    AppLocalizations Function()? texts,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _texts = texts ?? reminderLocalizations;

  final FlutterLocalNotificationsPlugin _plugin;
  final AppLocalizations Function() _texts;
  bool _initialized = false;
  void Function(ReminderResponse response)? _onTap;
  DidReceiveBackgroundNotificationResponseCallback? _onAction;

  bool get _onAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get _onIos => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  bool get _supported => _onAndroid || _onIos;

  AndroidFlutterLocalNotificationsPlugin? get _android => _onAndroid
      ? _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
      : null;

  IOSFlutterLocalNotificationsPlugin? get _ios => _onIos
      ? _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
      : null;

  /// Connects to the system. Has to run once in every isolate before
  /// anything else, with the same [onAction] everywhere. Calling it again
  /// changes nothing.
  ///
  /// [onTap] hears about notifications tapped while this isolate has a
  /// screen. [onAction] has to be a top-level function: the system starts
  /// it in an isolate of its own when "Done" or "Later" is chosen.
  Future<void> init({
    void Function(ReminderResponse response)? onTap,
    DidReceiveBackgroundNotificationResponseCallback? onAction,
  }) async {
    if (!_supported || _initialized) return;
    _onTap = onTap;
    _onAction = onAction;
    await _connect();
    _initialized = true;
  }

  Future<void> _connect() async {
    final onTap = _onTap;
    await _plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings(_smallIcon),
        // The person is asked when they switch the reminders on.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
          notificationCategories: _onIos ? _categories() : const [],
        ),
      ),
      onDidReceiveNotificationResponse: onTap == null
          ? null
          : (response) {
              final parsed = ReminderResponse.of(response);
              if (parsed != null) onTap(parsed);
            },
      onDidReceiveBackgroundNotificationResponse: _onAction,
    );
  }

  /// What a notification offers to answer. iOS wants to know it beforehand
  /// and not with every notification.
  List<DarwinNotificationCategory> _categories() {
    final l = _texts();
    final later = DarwinNotificationAction.plain(
      ReminderAction.later,
      l.reminderActionLater,
    );
    return [
      DarwinNotificationCategory(
        _completableCategory,
        actions: [
          DarwinNotificationAction.plain(
            ReminderAction.done,
            l.reminderActionDone,
          ),
          later,
        ],
      ),
      DarwinNotificationCategory(_otherCategory, actions: [later]),
    ];
  }

  /// The notification whose tap started the app, if that is how it started.
  Future<ReminderResponse?> launchResponse() async {
    if (!_supported) return null;
    final details = await _plugin.getNotificationAppLaunchDetails();
    final response = details?.notificationResponse;
    if (details?.didNotificationLaunchApp != true || response == null) {
      return null;
    }
    return ReminderResponse.of(response);
  }

  @override
  Future<void> prepare() async {
    // The language may have changed, and with it the answers.
    if (_onIos && _initialized) return _connect();
    final android = _android;
    if (android == null) return;
    final l = _texts();
    for (final channel in ReminderChannel.values) {
      await android.createNotificationChannel(
        AndroidNotificationChannel(
          _channelId(channel),
          reminderChannelName(l, channel),
          description: reminderChannelDescription(l, channel),
          importance: Importance.high,
        ),
      );
    }
  }

  @override
  Future<void> schedule(
    ReminderNotification notification,
    DateTime at, {
    required bool exact,
  }) async {
    if (!_supported) return;
    // The system only plans for the future. What is due by now shows now.
    if (!at.isAfter(DateTime.now())) return show(notification);
    try {
      await _plugin.zonedSchedule(
        id: notification.id,
        title: notification.title,
        body: notification.body,
        // An instant, so no time zone database is needed.
        scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
        notificationDetails: _details(notification),
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: notification.payload,
      );
    } on ArgumentError catch (e) {
      // Its time passed between the check above and the plugin's own.
      if (e.name != 'scheduledDate') rethrow;
      await show(notification);
    }
  }

  @override
  Future<void> show(ReminderNotification notification) async {
    if (!_supported) return;
    await _plugin.show(
      id: notification.id,
      title: notification.title,
      body: notification.body,
      notificationDetails: _details(notification),
      payload: notification.payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    if (!_supported) return;
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> cancelAll() async {
    if (!_supported) return;
    await _plugin.cancelAll();
  }

  @override
  Future<NotifierPermissions> permissions() async {
    final ios = _ios;
    if (ios != null) {
      final granted = await ios.checkPermissions();
      return NotifierPermissions(
        notifications: granted?.isEnabled ?? false,
        exactTiming: true,
      );
    }
    final android = _android;
    if (android == null) {
      return const NotifierPermissions(
        notifications: false,
        exactTiming: false,
      );
    }
    return NotifierPermissions(
      notifications: await android.areNotificationsEnabled() ?? false,
      exactTiming: await android.canScheduleExactNotifications() ?? false,
    );
  }

  @override
  Future<bool> requestPermission() async {
    final ios = _ios;
    if (ios != null) {
      return await ios.requestPermissions(alert: true, sound: true) ?? false;
    }
    final android = _android;
    if (android == null) return false;
    return await android.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> openSettings() async {
    if (!_supported) return;
    await _plugin.openAppNotificationSettings();
  }

  NotificationDetails _details(ReminderNotification notification) {
    final l = _texts();
    final channel = notification.channel;
    return NotificationDetails(
      iOS: DarwinNotificationDetails(
        categoryIdentifier: notification.completable
            ? _completableCategory
            : notification.postponable
            ? _otherCategory
            : null,
        threadIdentifier: _channelId(channel),
        // Shown as well while the app is open, as on Android.
        presentBanner: true,
        presentList: true,
        presentSound: true,
        presentBadge: false,
      ),
      android: AndroidNotificationDetails(
        _channelId(channel),
        reminderChannelName(l, channel),
        channelDescription: reminderChannelDescription(l, channel),
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        // Long wordings such as the shopping notice open up in full.
        styleInformation: BigTextStyleInformation(notification.body),
        // Health: nothing of it shows on a locked device; it appears once
        // the device is unlocked. "Private" would only hide the content
        // where the person has told the system to hide sensitive content,
        // which is not the default.
        visibility: channel == ReminderChannel.health
            ? NotificationVisibility.secret
            : null,
        actions: [
          if (notification.completable)
            AndroidNotificationAction(
              ReminderAction.done,
              l.reminderActionDone,
            ),
          if (notification.postponable)
            AndroidNotificationAction(
              ReminderAction.later,
              l.reminderActionLater,
            ),
        ],
      ),
    );
  }
}

String _channelId(ReminderChannel channel) => 'reminders_${channel.name}';
