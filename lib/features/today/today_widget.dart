import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/look/app_look.dart';
import '../../core/auth/session.dart';
import '../../core/calendar/calendar_window.dart';
import '../../core/calendar/event_time.dart';
import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../../core/reminders/reminder_texts.dart';
import '../../core/sync/background_sync.dart';
import '../../core/sync/sync_engine.dart'
    show dayNotesKey, householdTimezoneKey;
import '../../core/time/clock.dart';
import '../../core/today/day_notes.dart';
import '../../l10n/app_localizations.dart';
import '../calendar/calendar_providers.dart';
import '../calendar/event_look.dart';
import '../shopping/shopping_lists_screen.dart' show shoppingListsProvider;
import '../tasks/tasks_screen.dart' show allTasksProvider;
import 'today_screen.dart' show dayNotesProvider, shiftTimes;
import 'today_sheet.dart';

// The home screen widget "Today". Android draws it outside of Flutter, from
// values the app put down for it: the lines of today and of tomorrow, so
// that it is right after midnight without the app having run. The app puts
// them down whenever what "Today" shows has changed.

/// The name of the class that draws the widget on Android.
const todayWidgetAndroidName = 'TodayWidgetProvider';

/// The most lines the widget shows.
const todayWidgetMaxLines = 8;

/// What the widget shows for one day.
class TodayWidgetDay {
  const TodayWidgetDay(this.day, this.lines);

  /// `YYYY-MM-DD`, the day on the device.
  final String day;
  final List<String> lines;
}

/// What the app puts down for the widget: the day it was worked out on,
/// and the one after.
class TodayWidgetData {
  const TodayWidgetData({required this.today, required this.tomorrow});

  final TodayWidgetDay today;
  final TodayWidgetDay tomorrow;
}

/// The day in lines, in the app's language: the own shift, collections,
/// appointments with their time on that day, tasks that are due, and what
/// is left to buy. More than [max] end in a line that counts the rest.
List<String> todayWidgetLines(
  TodaySheet sheet,
  AppLocalizations l, {
  int max = todayWidgetMaxLines,
}) {
  final lines = <String>[
    for (final shift in sheet.shifts)
      l.todayWidgetShift([shift.name, ?shiftTimes(l, shift)].join(' · ')),
    if (sheet.pickupsToday.isNotEmpty)
      l.todayWidgetPickupToday(
        [for (final p in sheet.pickupsToday) p.name].join(', '),
      ),
    if (sheet.pickupsTomorrow.isNotEmpty)
      l.todayWidgetPickupTomorrow(
        [for (final p in sheet.pickupsTomorrow) p.name].join(', '),
      ),
    for (final placed in sheet.events)
      '${timeOnDayLabel(l, timeOnDay(placed.span, sheet.today))}  '
          '${eventTitle(l, placed.event, placed.span.firstDay)}',
    for (final task in sheet.tasks) '• ${task.title}',
    if (sheet.shopping case final open?)
      l.todayWidgetShopping(l.todayShoppingOpen(open.items)),
  ];
  if (lines.isEmpty) return [l.todayEmptyTitle];
  if (lines.length <= max) return lines;
  return [...lines.take(max - 1), l.todayWidgetMore(lines.length - (max - 1))];
}

/// Works out today and tomorrow from what the device holds, the way the
/// page "Today" does for everybody, with what [session] may read.
Future<TodayWidgetData> readTodayWidget(
  AppDatabase db,
  Session session,
  DateTime now,
  AppLocalizations l, {
  DeviceClock deviceClock = onThisDevice,
}) async {
  final events = placeEvents(
    await db.select(db.calendarEvents).get(),
    zone: await db.readMeta(householdTimezoneKey),
    clock: deviceClock,
  );
  final tasks = await (db.select(
    db.tasks,
  )..where((t) => t.pendingDelete.equals(false))).get();
  final open = await db
      .customSelect(
        'SELECT (SELECT COUNT(*) FROM shopping_items i '
        '  WHERE i.list_id = l.id AND i.pending_delete = 0 '
        '  AND i.is_checked = 0) AS open '
        'FROM shopping_lists l WHERE l.pending_delete = 0',
        readsFrom: {db.shoppingLists, db.shoppingItems},
      )
      .get();
  final notes = DayNotes.decode(await db.readMeta(dayNotesKey));

  TodayWidgetDay day(String key) => TodayWidgetDay(
    key,
    todayWidgetLines(
      composeToday(
        today: key,
        events: events,
        tasks: tasks,
        openPerList: [for (final row in open) row.read<int>('open')],
        notes: notes,
        onlyMine: false,
        me: session.account.user.id,
        canReadCalendar: session.canRead('calendar'),
        canReadTasks: session.canRead('tasks'),
        canReadShopping: session.canRead('shopping'),
      ),
      l,
    ),
  );

  final today = dayOfClock(now);
  return TodayWidgetData(today: day(today), tomorrow: day(shiftDay(today, 1)));
}

/// Where the lines go: the widget on the home screen, or a test.
abstract class TodayWidgetSink {
  /// Puts [data] down and has the widget drawn. `null`: nobody is signed
  /// in, and the widget shows nothing of the household.
  Future<void> show(TodayWidgetData? data);
}

/// The widget of Android, reached through `home_widget`.
class HomeScreenTodayWidget implements TodayWidgetSink {
  const HomeScreenTodayWidget();

  @override
  Future<void> show(TodayWidgetData? data) async {
    // There is no widget for iOS yet.
    if (defaultTargetPlatform != TargetPlatform.android) return;
    await HomeWidget.saveWidgetData<bool>('today_signed_in', data != null);
    await HomeWidget.saveWidgetData<String>('today_day0', data?.today.day);
    await HomeWidget.saveWidgetData<String>(
      'today_text0',
      data?.today.lines.join('\n'),
    );
    await HomeWidget.saveWidgetData<String>('today_day1', data?.tomorrow.day);
    await HomeWidget.saveWidgetData<String>(
      'today_text1',
      data?.tomorrow.lines.join('\n'),
    );
    await HomeWidget.updateWidget(androidName: todayWidgetAndroidName);
  }
}

/// Brings the widget in line with the device: what [session] may see of
/// today and tomorrow, or nothing where nobody is signed in. A widget that
/// cannot be reached is no reason for anything else to fail.
Future<void> updateTodayWidget({
  required AppDatabase db,
  required Session? session,
  required TodayWidgetSink sink,
  DateTime Function() clock = DateTime.now,
  AppLocalizations Function() texts = reminderLocalizations,
  DeviceClock deviceClock = onThisDevice,
}) async {
  try {
    await sink.show(
      session == null
          ? null
          : await readTodayWidget(
              db,
              session,
              clock(),
              texts(),
              deviceClock: deviceClock,
            ),
    );
  } on Object {
    // No widget on the home screen, or a platform without one.
  }
}

/// After a run without the app: the widget follows what the run left on
/// the device, also where the server was not reached, because the day may
/// have turned. A run that found nobody signed in, or that the server
/// signed out, leaves the widget without anything of the household.
Future<void> todayWidgetAfterBackground({
  required BackgroundOutcome outcome,
  required SessionStore store,
  required AppDatabase db,
  required TodayWidgetSink sink,
  DateTime Function() clock = DateTime.now,
  AppLocalizations Function() texts = reminderLocalizations,
}) async {
  final signedOut =
      outcome == BackgroundOutcome.signedOut ||
      outcome == BackgroundOutcome.sessionEnded;
  await updateTodayWidget(
    db: db,
    session: signedOut ? null : await store.read(),
    sink: sink,
    clock: clock,
    texts: texts,
  );
}

final todayWidgetSinkProvider = Provider<TodayWidgetSink>(
  (ref) => const HomeScreenTodayWidget(),
);

/// Keeps the widget in line while the app is open: it follows everything
/// the page "Today" is made of. Changes that come in a burst, as from a
/// sync, are put down once.
final todayWidgetKeeperProvider = Provider<void>((ref) {
  Timer? waiting;
  var alive = true;
  ref.onDispose(() {
    alive = false;
    waiting?.cancel();
  });

  void changed() {
    waiting?.cancel();
    waiting = Timer(const Duration(milliseconds: 400), () async {
      final auth = ref.read(authProvider);
      // Not yet known whether somebody is signed in.
      if (!alive || auth.isLoading) return;
      await updateTodayWidget(
        db: ref.read(databaseProvider),
        session: auth.value,
        sink: ref.read(todayWidgetSinkProvider),
        clock: () => ref.read(clockProvider),
      );
    });
  }

  ref
    ..listen(authProvider, (_, _) => changed())
    // The widget speaks the language chosen for the app.
    ..listen(appLookProvider, (_, _) => changed())
    ..listen(heldEventsProvider, (_, _) => changed())
    ..listen(householdZoneProvider, (_, _) => changed())
    ..listen(allTasksProvider, (_, _) => changed())
    ..listen(shoppingListsProvider, (_, _) => changed())
    ..listen(dayNotesProvider, (_, _) => changed())
    ..listen(clockProvider.select(dayOfClock), (_, _) => changed());
  changed();
});
