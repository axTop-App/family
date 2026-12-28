import 'dart:async';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import '../schedule/schedule_days.dart';
import '../waste/waste_pickups.dart';

// The reminders of collections and of shifts are made by the server from
// what an account has set; they cannot be set one by one. The device keeps
// these settings as rows of their areas and changes them with a connection.

/// The id of the row that holds the setting for one kind of waste.
String wasteSettingRowId(int typeId) => 'setting:$typeId';

/// The id of the row that holds the account's settings of the schedule.
const schedulePreferencesRowId = 'preferences';

/// The most days before a collection the server takes.
const maxWasteReminderDays = 14;

/// The lead times before a shift the app offers, in minutes.
const shiftLeadChoices = [0, 15, 30, 60, 120, 720, 1440];

/// Whether and when the account is reminded of the collections of one kind
/// of waste.
class WasteReminderSetting {
  const WasteReminderSetting({
    required this.typeId,
    required this.name,
    required this.enabled,
    required this.offsetDays,
    required this.time,
  });

  final int typeId;
  final String name;
  final bool enabled;

  /// Days before the collection, 0 for the day itself.
  final int offsetDays;

  /// The time of day on the household's clock, `08:00`.
  final String time;

  static WasteReminderSetting? fromRow(Map<String, dynamic> row) {
    final typeId = row['type_id'];
    final enabled = row['enabled'];
    final days = row['offset_days'];
    final time = row['delivery_time'];
    if (row.containsKey('date_key') || typeId is! int) return null;
    if (enabled is! bool && enabled is! int) return null;
    if (days is! int || time is! String) return null;
    return WasteReminderSetting(
      typeId: typeId,
      name: row['type_name'] as String? ?? '',
      enabled: enabled == true || enabled == 1,
      offsetDays: days,
      time: time,
    );
  }

  WasteReminderSetting copyWith({
    bool? enabled,
    int? offsetDays,
    String? time,
  }) => WasteReminderSetting(
    typeId: typeId,
    name: name,
    enabled: enabled ?? this.enabled,
    offsetDays: offsetDays ?? this.offsetDays,
    time: time ?? this.time,
  );
}

/// The settings among the rows of the waste area, in the order of the
/// server.
List<WasteReminderSetting> wasteReminderSettings(
  List<Map<String, dynamic>> rows,
) => [for (final row in rows) ?WasteReminderSetting.fromRow(row)];

/// How long before a shift the account is reminded; [minutes] is `null`
/// where it is not.
class ShiftLead {
  const ShiftLead(this.minutes);
  final int? minutes;
}

/// The lead time among the rows of the schedule; `null` while the device
/// has not read it.
ShiftLead? shiftLeadOf(List<Map<String, dynamic>> rows) {
  for (final row in rows) {
    if (!row.containsKey('reminderOffsetMinutes')) continue;
    final minutes = row['reminderOffsetMinutes'];
    return ShiftLead(minutes is int ? minutes : null);
  }
  return null;
}

/// Why a setting was not saved.
enum SettingFailure {
  /// No connection came about. Nothing was sent.
  offline,

  /// The request was sent and no answer came back.
  unanswered,

  /// The server cannot right now, or too many requests came.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read the area, not write it.
  readOnly,

  /// The account may not read the area at all, or not any more.
  noAccess,

  /// The kind of waste is deleted.
  gone,

  /// The server does not take a value as it is.
  invalid,

  /// Refused for a reason the app does not know.
  refused,
}

SettingFailure settingFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? SettingFailure.unanswered
          : SettingFailure.offline;
    case ApiErrorKind.protocol:
      return SettingFailure.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      return SettingFailure.temporary;
    case ApiErrorKind.unauthorized:
      return SettingFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => SettingFailure.readOnly,
        'module_access_denied' => SettingFailure.noAccess,
        _ => SettingFailure.refused,
      };
    case ApiErrorKind.notFound:
      return SettingFailure.gone;
    case ApiErrorKind.rejected:
      return error.statusCode == 400
          ? SettingFailure.invalid
          : SettingFailure.refused;
  }
}

/// Saves the settings on the server, with a connection only, and puts what
/// the server answers in the place of what the device holds. Every call
/// answers `null` when it went through.
class ReminderSettingsWriter {
  ReminderSettingsWriter({
    required this.api,
    required this.store,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
    required this.replan,
  });

  final ApiClient api;
  final AreaStore store;

  /// Reads the areas again.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Brings the reminders planned on the device in line with the server,
  /// which has just made or removed some.
  final Future<void> Function() replan;

  /// Saves whether and when the account is reminded of one kind of waste.
  /// The server wants all three values every time.
  Future<SettingFailure?> setWaste(WasteReminderSetting setting) async {
    final Object? answer;
    try {
      answer = await api.put(
        '/waste/reminder-settings/${setting.typeId}',
        body: {
          'enabled': setting.enabled,
          'offset_days': setting.offsetDays,
          'delivery_time': setting.time,
        },
      );
    } on ApiException catch (error) {
      return _failed(error);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is Map<String, dynamic> && data['type_id'] == setting.typeId) {
      // The answer does not name the kind; the device knows it.
      await store.put(wasteArea, wasteSettingRowId(setting.typeId), {
        'type_name': setting.name,
        ...data,
      });
    } else {
      unawaited(refresh());
    }
    await replan();
    return null;
  }

  /// Saves how long before a shift the account is reminded; `null` for not
  /// at all. Nothing else of the account's settings is sent, so it stays.
  Future<SettingFailure?> setShiftLead(int? minutes) async {
    final Object? answer;
    try {
      answer = await api.put(
        '/schedule/preferences',
        body: {'reminderOffsetMinutes': minutes},
      );
    } on ApiException catch (error) {
      return _failed(error);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is Map<String, dynamic> &&
        data.containsKey('reminderOffsetMinutes')) {
      await store.put(scheduleArea, schedulePreferencesRowId, data);
    } else {
      unawaited(refresh());
    }
    await replan();
    return null;
  }

  /// Saves against how many hours a week overtime is marked and whether it
  /// is marked at all. Only what is named is sent, so the rest stays; with
  /// nothing named nothing is sent.
  Future<SettingFailure?> setOvertime({int? weeklyHours, bool? enabled}) async {
    final body = {'weeklyHours': ?weeklyHours, 'overtimeEnabled': ?enabled};
    if (body.isEmpty) return null;
    final Object? answer;
    try {
      answer = await api.put('/schedule/preferences', body: body);
    } on ApiException catch (error) {
      return _failed(error);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is Map<String, dynamic> &&
        data.containsKey('reminderOffsetMinutes')) {
      await store.put(scheduleArea, schedulePreferencesRowId, data);
    } else {
      unawaited(refresh());
    }
    return null;
  }

  /// What a failure sets in motion besides its message.
  Future<SettingFailure> _failed(ApiException error) async {
    final failure = settingFailureOf(error);
    switch (failure) {
      case SettingFailure.signedOut:
        await sessionEnded();
      case SettingFailure.readOnly || SettingFailure.noAccess:
        await refreshRights();
      case SettingFailure.gone ||
          SettingFailure.unanswered ||
          SettingFailure.refused:
        unawaited(refresh());
      case SettingFailure.offline ||
          SettingFailure.temporary ||
          SettingFailure.invalid:
        break;
    }
    return failure;
  }
}
