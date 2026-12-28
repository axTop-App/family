import '../areas/area_held.dart';
import '../calendar/holidays.dart';
import '../reminders/area_reminder_settings.dart';
import 'schedule_days.dart';
import 'schedule_patterns.dart';
import 'schedule_statistics.dart';

/// What the device holds of the shift plan, read once.
class ScheduleHeld extends AreaHeld {
  ScheduleHeld(super.rows);

  /// Nothing: before the device has read the plan.
  static final empty = ScheduleHeld(const []);

  late final List<ScheduleMember> members = scheduleMembers(rows);
  late final List<ShiftType> types = shiftTypesOf(rows);
  late final List<CustomField> fields = customFieldsOf(rows);
  late final List<ShiftPattern> patterns = shiftPatternsOf(rows);
  late final List<Holiday> holidays = holidaysOf(rows);
  late final OvertimeSetting overtime = overtimeSettingOf(rows);

  /// How long before a shift its reminder comes; `null` without one.
  late final ShiftLead? lead = shiftLeadOf(rows);

  /// Every entry, whatever its day.
  late final List<ShiftDay> days = allShiftDays(rows);

  /// The entries from [today] on, as the server ordered them.
  List<ShiftDay> coming(DateTime today) => comingShiftDays(rows, today);

  /// The entries of [userId] before [today], the latest day first.
  List<ShiftDay> pastOwn(DateTime today, int userId) =>
      pastOwnShiftDays(rows, today, userId);

  /// The patterns that belong to [userId], as the server ordered them.
  List<ShiftPattern> patternsOf(int? userId) => [
    for (final pattern in patterns)
      if (pattern.userId == userId) pattern,
  ];
}

final scheduleHeldProvider = areaHeldProvider(scheduleArea, ScheduleHeld.new);
