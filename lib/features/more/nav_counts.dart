import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/birthdays/birthdays.dart';
import '../../core/birthdays/birthdays_held.dart';
import '../../core/calendar/event_time.dart' show dayOfClock;
import '../../core/db/database.dart';
import '../../core/inventory/inventory.dart';
import '../../core/inventory/inventory_held.dart';
import '../../core/time/clock.dart';
import '../tasks/tasks_repository.dart';
import '../tasks/tasks_screen.dart' show allTasksProvider;

// The numbers at the places of the navigation, by the rules of the web
// app (`public/utils/nav-badges.js`): what is overdue or about to be, not
// how much there is. All three are counted from what the device holds.

/// Within how many days a birthday counts (`BIRTHDAY_BADGE_DAYS`).
const birthdayBadgeDays = 3;

/// How many of [tasks] are open and were due before [today]: the tasks
/// themselves, not their subtasks, and none that waits to be deleted.
int overdueTaskCount(Iterable<TaskRow> tasks, String today) => tasks
    .where(
      (task) =>
          task.parentId == null &&
          !task.pendingDelete &&
          task.status != TaskStatus.done &&
          task.dueDate != null &&
          task.dueDate!.compareTo(today) < 0,
    )
    .length;

/// How many of [birthdays] fall on [today] or the three days after.
int birthdaysSoonCount(Iterable<Birthday> birthdays, DateTime today) =>
    birthdays.where((b) => b.daysUntil(today) <= birthdayBadgeDays).length;

/// How many of [items] have a date that is overdue or due soon; a
/// warranty that merely ended does not count.
int inventoryDueCount(Iterable<InventoryItem> items, DateTime today) => items
    .where(
      (item) => switch (deadlineOf(item, today)) {
        final deadline? =>
          !(deadline.isWarranty && deadline.state == DueState.overdue),
        null => false,
      },
    )
    .length;

DateTime _today(Ref ref) {
  final now = ref.watch(clockProvider);
  return DateTime(now.year, now.month, now.day);
}

/// Overdue tasks, for the place "Tasks"; 0 without the right to read them.
final overdueTasksProvider = Provider<int>((ref) {
  final session = ref.watch(authProvider).value;
  if (!(session?.canRead('tasks') ?? false)) return 0;
  return overdueTaskCount(
    ref.watch(allTasksProvider).value ?? const [],
    dayOfClock(ref.watch(clockProvider)),
  );
});

/// Birthdays within three days, for the place "Birthdays".
final birthdaysSoonProvider = Provider<int>((ref) {
  final session = ref.watch(authProvider).value;
  if (session == null ||
      !session.canRead(birthdaysModule) ||
      session.switchedOff(birthdaysSwitch)) {
    return 0;
  }
  final today = _today(ref);
  return birthdaysSoonCount(
    (ref.watch(birthdaysHeldProvider) ?? BirthdaysHeld.empty).upcoming(today),
    today,
  );
});

/// Things with a date running out, for the place "Inventory".
final inventoryDueProvider = Provider<int>((ref) {
  final session = ref.watch(authProvider).value;
  if (!(session?.canRead(inventoryArea) ?? false)) return 0;
  return inventoryDueCount(
    ref.watch(inventoryHeldProvider)?.items ?? const [],
    _today(ref),
  );
});
