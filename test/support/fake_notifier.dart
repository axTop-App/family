import 'package:yuvomi_mobile/core/reminders/reminder_notifier.dart';

/// Stands in for the operating system: remembers what is planned and what
/// is on screen, and counts what was asked of it.
class FakeNotifier implements ReminderNotifier {
  /// Notifications waiting for their time, by id.
  final planned =
      <int, ({ReminderNotification notification, DateTime at, bool exact})>{};

  /// Notifications in the tray, by id.
  final visible = <int, ReminderNotification>{};

  /// Every call, in order, for tests that count them.
  final calls = <String>[];

  bool notificationsAllowed = true;
  bool exactTimingAllowed = true;

  /// What the person answers when asked for the permission.
  bool grantsWhenAsked = true;
  int permissionRequests = 0;
  bool prepared = false;

  /// Makes the next call fail, as when the system refuses.
  Object? failNext;

  void _maybeFail() {
    final failure = failNext;
    failNext = null;
    if (failure != null) throw failure;
  }

  /// Lets time pass: whatever is planned up to [now] appears.
  void fireDue(DateTime now) {
    final due = [
      for (final entry in planned.entries)
        if (!entry.value.at.isAfter(now)) entry.key,
    ];
    for (final id in due) {
      final fired = planned.remove(id)!;
      if (notificationsAllowed) visible[id] = fired.notification;
    }
  }

  @override
  Future<void> prepare() async {
    calls.add('prepare');
    prepared = true;
  }

  @override
  Future<void> schedule(
    ReminderNotification notification,
    DateTime at, {
    required bool exact,
  }) async {
    calls.add('schedule ${notification.id}');
    _maybeFail();
    visible.remove(notification.id);
    planned[notification.id] = (
      notification: notification,
      at: at,
      exact: exact,
    );
  }

  @override
  Future<void> show(ReminderNotification notification) async {
    calls.add('show ${notification.id}');
    _maybeFail();
    planned.remove(notification.id);
    if (notificationsAllowed) visible[notification.id] = notification;
  }

  @override
  Future<void> cancel(int id) async {
    calls.add('cancel $id');
    _maybeFail();
    planned.remove(id);
    visible.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    calls.add('cancelAll');
    planned.clear();
    visible.clear();
  }

  @override
  Future<NotifierPermissions> permissions() async => NotifierPermissions(
    notifications: notificationsAllowed,
    exactTiming: exactTimingAllowed,
  );

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    notificationsAllowed = grantsWhenAsked;
    return notificationsAllowed;
  }

  @override
  Future<void> openSettings() async => calls.add('openSettings');
}
