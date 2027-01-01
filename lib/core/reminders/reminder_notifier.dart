import 'dart:convert';

import '../db/database.dart';
import 'daily_summary.dart' show dailySummaryKind;
import 'reminder_origins.dart';
import 'reward_notices.dart' show rewardDecisionKind, rewardRequestKind;

/// The two answers a notification offers besides being tapped.
abstract final class ReminderAction {
  /// Only on reminders for tasks: ticks the task off.
  static const done = 'done';

  /// Shows the same notification again an hour later.
  static const later = 'later';
}

/// What the system allows the app at the moment.
class NotifierPermissions {
  const NotifierPermissions({
    required this.notifications,
    required this.exactTiming,
  });

  /// Whether the app may show notifications at all.
  final bool notifications;

  /// Whether a notification may be planned for an exact minute. Without it
  /// the system picks a moment that suits it.
  final bool exactTiming;
}

/// Everything a notification has to carry to be answered later, when the
/// row it came from may be long forgotten: the notification itself is the
/// only thing that is certain to still exist when somebody taps it.
class ReminderPayload {
  const ReminderPayload({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.entityTitle,
    required this.firesAt,
    required this.title,
    required this.body,
    required this.locale,
    required this.channel,
    required this.target,
  });

  factory ReminderPayload.of(PlannedReminderRow row) => ReminderPayload(
    id: row.id,
    entityType: row.entityType,
    entityId: row.entityId,
    entityTitle: row.entityTitle,
    firesAt: row.firesAt,
    title: row.title,
    body: row.body,
    locale: row.locale,
    channel: row.channel,
    target: row.target,
  );

  final int id;
  final String entityType;
  final int entityId;
  final String entityTitle;
  final DateTime firesAt;
  final String title;
  final String body;
  final String locale;
  final String channel;
  final String target;

  String encode() => jsonEncode({
    'id': id,
    'type': entityType,
    'entity': entityId,
    'entityTitle': entityTitle,
    'at': firesAt.millisecondsSinceEpoch,
    'title': title,
    'body': body,
    'locale': locale,
    'channel': channel,
    'target': target,
  });

  /// Returns `null` for anything this app did not write itself.
  static ReminderPayload? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'];
    final type = json['type'];
    final at = json['at'];
    if (id is! int || type is! String || at is! int) return null;
    final entity = json['entity'];
    return ReminderPayload(
      id: id,
      entityType: type,
      entityId: entity is int ? entity : 0,
      entityTitle: '${json['entityTitle'] ?? ''}',
      firesAt: DateTime.fromMillisecondsSinceEpoch(at),
      title: '${json['title'] ?? ''}',
      body: '${json['body'] ?? ''}',
      locale: '${json['locale'] ?? ''}',
      channel: '${json['channel'] ?? ''}',
      target: '${json['target'] ?? ''}',
    );
  }

  /// The row the device keeps for this reminder in the given state.
  PlannedReminderRow toRow({required String state, DateTime? snoozedUntil}) {
    return PlannedReminderRow(
      id: id,
      entityType: entityType,
      entityId: entityId,
      entityTitle: entityTitle,
      firesAt: firesAt,
      title: title,
      body: body,
      locale: locale,
      channel: channel,
      target: target,
      state: state,
      snoozedUntil: snoozedUntil,
    );
  }
}

/// Whether the device says something of [kind] by itself: no reminder of the
/// server stands behind it, so there is nothing to put off or to settle.
bool madeOnDevice(String kind) => const {
  dailySummaryKind,
  rewardRequestKind,
  rewardDecisionKind,
}.contains(kind);

/// One notification as the system gets it.
class ReminderNotification {
  const ReminderNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.channel,
    required this.payload,
    required this.completable,
    this.postponable = true,
  });

  factory ReminderNotification.of(PlannedReminderRow row) =>
      ReminderNotification(
        id: row.id,
        title: row.title,
        body: row.body,
        channel:
            ReminderChannel.values.asNameMap()[row.channel] ??
            ReminderChannel.household,
        payload: ReminderPayload.of(row).encode(),
        completable: row.entityType == 'task',
        postponable: !madeOnDevice(row.entityType),
      );

  /// The reminder's id on the server; the same number replaces or cancels
  /// the notification.
  final int id;
  final String title;
  final String body;
  final ReminderChannel channel;
  final String payload;

  /// Whether it offers "Done" next to "Later".
  final bool completable;

  /// Whether it offers "Later"; what the device says itself does not.
  final bool postponable;
}

/// The one place that talks to the operating system about notifications.
/// Everything else plans against this, so a test can stand in for the
/// system and another platform only needs another implementation.
abstract class ReminderNotifier {
  /// Sets up the categories a person can mute one by one, named in the
  /// current language. Safe to call again.
  Future<void> prepare();

  /// Plans [notification] for [at], also when the app is closed, the device
  /// has no connection or was restarted in between. With [exact] it fires in
  /// that minute even while the device is idle.
  Future<void> schedule(
    ReminderNotification notification,
    DateTime at, {
    required bool exact,
  });

  Future<void> show(ReminderNotification notification);

  /// Takes one notification back, whether it is planned or already visible.
  Future<void> cancel(int id);

  /// Takes back every planned and every visible notification.
  Future<void> cancelAll();

  Future<NotifierPermissions> permissions();

  /// Asks the person for the permission to show notifications. Only useful
  /// with a screen; returns what the system allows afterwards.
  Future<bool> requestPermission();

  /// Opens the app's notification settings of the system.
  Future<void> openSettings();
}
