import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/areas/day_keys.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/calendar/event_time.dart';
import '../../core/db/database.dart';
import '../../core/schedule/schedule_days.dart';
import '../../core/schedule/schedule_held.dart';
import '../../core/waste/waste_held.dart';
import '../../core/waste/waste_pickups.dart';
import '../tasks/tasks_repository.dart';
import '../tasks/tasks_screen.dart' show allTasksProvider;
import 'calendar_person_filter.dart';

/// Where the device keeps which layers the calendar shows.
const calendarLayersKey = 'calendar_layers';

/// What the calendar lays over the appointments, as the web app's layers:
/// public and school holidays, the shifts of the schedule, the waste
/// collections and the birthdays. All on but the collections, which a
/// household asks for, as in the web app.
class CalendarLayers {
  const CalendarLayers({
    this.holidays = true,
    this.school = true,
    this.schedule = true,
    this.waste = false,
    this.birthdays = true,
    this.wasteTypes = const {},
  });

  final bool holidays;
  final bool school;
  final bool schedule;
  final bool waste;
  final bool birthdays;

  /// The kinds of waste whose collections are shown, by their id; none
  /// means all of them, also those that come later.
  final Set<int> wasteTypes;

  /// Whether a collection of the kind [typeId] is shown.
  bool showsWasteType(int typeId) =>
      wasteTypes.isEmpty || wasteTypes.contains(typeId);

  /// How many layers that are there are switched off, as the web app
  /// counts them: the collections never, as off is where they start, but
  /// a choice among their kinds while they are on.
  int hidden({
    required bool publicHeld,
    required bool schoolHeld,
    required bool scheduleReadable,
    bool wasteReadable = false,
  }) =>
      (publicHeld && !holidays ? 1 : 0) +
      (schoolHeld && !school ? 1 : 0) +
      (scheduleReadable && !schedule ? 1 : 0) +
      (wasteReadable && waste && wasteTypes.isNotEmpty ? 1 : 0) +
      (birthdays ? 0 : 1);

  CalendarLayers copyWith({
    bool? holidays,
    bool? school,
    bool? schedule,
    bool? waste,
    bool? birthdays,
    Set<int>? wasteTypes,
  }) => CalendarLayers(
    holidays: holidays ?? this.holidays,
    school: school ?? this.school,
    schedule: schedule ?? this.schedule,
    waste: waste ?? this.waste,
    birthdays: birthdays ?? this.birthdays,
    wasteTypes: wasteTypes ?? this.wasteTypes,
  );

  /// Shows the kind [typeId] or leaves it out, as the web app's sheet:
  /// the first one left out turns "all" into the others of [known], and
  /// once all of them are shown again it is "all" again.
  CalendarLayers withWasteType(
    int typeId, {
    required bool shown,
    required Set<int> known,
  }) {
    final types = wasteTypes.isEmpty ? {...known} : {...wasteTypes};
    if (shown) {
      types.add(typeId);
    } else {
      types.remove(typeId);
    }
    return copyWith(wasteTypes: types.containsAll(known) ? const {} : types);
  }

  String encode() => jsonEncode({
    'holidays': holidays,
    'school': school,
    'schedule': schedule,
    'waste': waste,
    'birthdays': birthdays,
    'waste_types': wasteTypes.toList()..sort(),
  });

  /// The layers kept as [stored]; what it does not name keeps its default.
  static CalendarLayers decode(String? stored) {
    if (stored == null) return const CalendarLayers();
    Object? data;
    try {
      data = jsonDecode(stored);
    } on FormatException {
      return const CalendarLayers();
    }
    if (data is! Map<String, dynamic>) return const CalendarLayers();
    bool? flag(String key) =>
        data is Map && data[key] is bool ? data[key] as bool : null;
    return const CalendarLayers().copyWith(
      holidays: flag('holidays'),
      school: flag('school'),
      schedule: flag('schedule'),
      waste: flag('waste'),
      birthdays: flag('birthdays'),
      wasteTypes: {
        for (final id
            in data['waste_types'] is List ? data['waste_types'] as List : [])
          if (id is int) id,
      },
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CalendarLayers &&
      other.holidays == holidays &&
      other.school == school &&
      other.schedule == schedule &&
      other.waste == waste &&
      other.birthdays == birthdays &&
      other.wasteTypes.length == wasteTypes.length &&
      other.wasteTypes.containsAll(wasteTypes);

  @override
  int get hashCode => Object.hash(
    holidays,
    school,
    schedule,
    waste,
    birthdays,
    Object.hashAllUnordered(wasteTypes),
  );
}

/// A shift on a day of the calendar, with whose it is.
class LayerShift {
  const LayerShift(this.shift, this.who);

  final ShiftDay shift;

  /// The name the schedule knows the person by; `null` where it does not.
  final String? who;

  /// "F · Ben", as the web app's calendar names a shift.
  String get label {
    final kind = shift.shortCode ?? shift.name ?? '';
    return who == null ? kind : '$kind · $who';
  }
}

/// What the layers of the schedule and the waste collection hold for one
/// day, and the tasks due on it.
class LayerDay {
  const LayerDay({
    this.shifts = const [],
    this.pickups = const [],
    this.tasks = const [],
  });

  final List<LayerShift> shifts;
  final List<WastePickupDay> pickups;

  /// The open tasks due on the day, as [calendarTasks] chose and ordered
  /// them.
  final List<TaskRow> tasks;

  /// What of it is to be shown with [layers] and the people [filter]: the
  /// people filter holds for shifts and tasks, not for the collections of
  /// the whole household. Tasks have no layer of their own, as in the web
  /// app.
  LayerDay visible(
    CalendarLayers layers,
    CalendarPersonFilter filter, {
    required int? me,
  }) => LayerDay(
    shifts: layers.schedule
        ? [
            for (final s in shifts)
              if (filter.matchesPeople([s.shift.userId], me: me)) s,
          ]
        : const [],
    pickups: layers.waste
        ? [
            for (final p in pickups)
              if (layers.showsWasteType(p.typeId)) p,
          ]
        : const [],
    tasks: [
      for (final task in tasks)
        if (filter.matchesPeople(decodeIds(task.assigneeIds), me: me)) task,
    ],
  );

  bool get isEmpty => shifts.isEmpty && pickups.isEmpty && tasks.isEmpty;

  /// One colour per entry, collections first, for the marks of the grid.
  List<String?> get colors => [
    for (final p in pickups) p.color,
    for (final s in shifts) s.shift.color,
  ];
}

/// The tasks the calendar shows, as the web app's `filterTasksForCalendar`:
/// open or in progress, with a due date, no routines, and no subtasks (the server's list
/// does not carry those as tasks of their own). By time of day, those
/// without one first, then by title.
List<TaskRow> calendarTasks(Iterable<TaskRow> tasks) =>
    [
      for (final task in tasks)
        if (task.parentId == null &&
            task.dueDate != null &&
            !task.isRoutine &&
            task.status != TaskStatus.done)
          task,
    ]..sort((a, b) {
      final time = (a.dueTime ?? '').compareTo(b.dueTime ?? '');
      if (time != 0) return time;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });

/// The appointments and tasks of [day] in one order by time: a task without
/// a time comes last, and at the same time the appointment comes first.
List<T> dayEntries<T>({
  required List<PlacedEvent> events,
  required List<TaskRow> tasks,
  required String day,
  required T Function(PlacedEvent event) event,
  required T Function(TaskRow task) task,
}) {
  int due(TaskRow task) {
    final parts = task.dueTime?.split(':').map(int.tryParse).toList();
    return switch (parts) {
      [final hour?, final minute?, ...] => hour * 60 + minute,
      _ => 24 * 60,
    };
  }

  final rows = [
    for (final e in events) (placeInDay(e.span, day), event(e)),
    for (final t in tasks) (due(t), task(t)),
  ];
  // Only a stable sort keeps the appointment first and each kind in order.
  mergeSort(rows, compare: (a, b) => a.$1.compareTo(b.$1));
  return [for (final row in rows) row.$2];
}

/// The shifts, collections and due tasks the device holds, by day
/// (`YYYY-MM-DD`).
Map<String, LayerDay> layerDays({
  required ScheduleHeld schedule,
  required WasteHeld waste,
  Iterable<TaskRow> tasks = const [],
}) {
  final names = {for (final m in schedule.members) m.id: m.name};
  final shifts = <String, List<LayerShift>>{};
  for (final shift in schedule.days) {
    // A day off is no entry of the calendar.
    if (shift.isFree) continue;
    (shifts[dayKey(shift.day)] ??= []).add(
      LayerShift(shift, names[shift.userId]),
    );
  }
  final pickups = <String, List<WastePickupDay>>{};
  for (final pickup in waste.pickupDays) {
    (pickups[dayKey(pickup.day)] ??= []).add(pickup);
  }
  final due = <String, List<TaskRow>>{};
  for (final task in calendarTasks(tasks)) {
    (due[task.dueDate!] ??= []).add(task);
  }
  return {
    for (final day in {...shifts.keys, ...pickups.keys, ...due.keys})
      day: LayerDay(
        shifts: shifts[day] ?? const [],
        pickups: pickups[day] ?? const [],
        tasks: due[day] ?? const [],
      ),
  };
}

/// Whether the calendar shows tasks: the account reads them and the
/// household has not switched them off.
final calendarShowsTasksProvider = Provider<bool>((ref) {
  final session = ref.watch(authProvider).value;
  // A module the household switched off counts as unreadable.
  return session != null && session.canRead('tasks');
});

/// [layerDays] of what the device holds now.
final calendarLayerDaysProvider = Provider<Map<String, LayerDay>>(
  (ref) => layerDays(
    schedule: ref.watch(scheduleHeldProvider) ?? ScheduleHeld.empty,
    waste: ref.watch(wasteHeldProvider) ?? WasteHeld.empty,
    tasks: ref.watch(calendarShowsTasksProvider)
        ? ref.watch(allTasksProvider).value ?? const []
        : const [],
  ),
);
