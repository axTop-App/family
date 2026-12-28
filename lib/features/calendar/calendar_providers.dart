import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/calendar/calendar_reader.dart';
import '../../core/calendar/calendar_search.dart';
import '../../core/calendar/calendar_window.dart';
import '../../core/calendar/event_form_loader.dart';
import '../../core/calendar/event_time.dart';
import '../../core/calendar/event_writer.dart';
import '../../core/calendar/calendar_import.dart';
import '../../core/calendar/calendar_subscriptions.dart';
import '../../core/calendar/holidays.dart';
import '../../core/calendar/own_calendars.dart';
import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../../core/reminders/reminders_controller.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/sync/sync_engine.dart'
    show calendarHolidaysKey, calendarWindowKey;
import '../../core/time/clock.dart';

/// The appointments the device keeps.
final heldEventsProvider = StreamProvider<List<CalendarEventRow>>((ref) {
  final db = ref.watch(databaseProvider);
  return db.select(db.calendarEvents).watch();
});

/// How far the clock of the device is from UTC. A person who travels into
/// another zone sees their appointments move with it.
final _deviceOffsetProvider = Provider<Duration>(
  (ref) => ref.watch(clockProvider.select((now) => now.timeZoneOffset)),
);

/// The kept appointments with their days and times on this device.
final placedEventsProvider = Provider<List<PlacedEvent>>((ref) {
  ref.watch(_deviceOffsetProvider);
  return placeEvents(
    ref.watch(heldEventsProvider).value ?? const [],
    zone: ref.watch(householdZoneProvider).value,
  );
});

/// The days the kept appointments were read for; `null` before the first
/// read and for an account without the calendar.
final heldWindowProvider = StreamProvider<CalendarWindow?>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(calendarWindowKey)))
      .watchSingleOrNull()
      .map((row) => CalendarWindow.parse(row?.value))
      .distinct();
});

/// The days the calendar can show without asking the server. Until a sync
/// has read them, that is the stretch it is about to read.
final calendarWindowProvider = Provider<CalendarWindow>(
  (ref) =>
      ref.watch(heldWindowProvider).value ?? calendarWindowAt(DateTime.now()),
);

typedef YearMonth = ({int year, int month});

/// A month the device does not keep, read when somebody turns to it. It
/// lives in memory only; "try again" and a pull to refresh read it anew.
final loadedMonthProvider = FutureProvider.family<List<PlacedEvent>, YearMonth>(
  (ref, month) async {
    final api = ref.watch(apiClientProvider);
    if (api == null) return const [];
    final rows = await loadMonth(api, month.year, month.month);
    return placeEvents(rows, zone: ref.read(householdZoneProvider).value);
  },
  // A person decides when to try again; nothing is retried behind them.
  retry: (_, _) => null,
);

/// The appointments of one month, wherever they come from: the device for
/// a month it keeps, the server for any other.
final monthEventsProvider =
    Provider.family<AsyncValue<List<PlacedEvent>>, YearMonth>((ref, month) {
      final first = dayOfClock(DateTime(month.year, month.month, 1));
      if (ref.watch(calendarWindowProvider).holdsMonthOf(first)) {
        return AsyncData(ref.watch(placedEventsProvider));
      }
      return ref.watch(loadedMonthProvider(month));
    });

/// The holidays of the kept days, as the last sync of the calendar read
/// them.
final heldHolidaysProvider = StreamProvider<List<Holiday>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(calendarHolidaysKey)))
      .watchSingleOrNull()
      .map((row) => holidaysOfStored(row?.value));
});

/// The holidays of a month the device does not keep, read with its
/// appointments and kept in memory only. None where they cannot be read:
/// whether the month could be read, its appointments tell.
final loadedMonthHolidaysProvider =
    FutureProvider.family<List<Holiday>, YearMonth>((ref, month) async {
      final api = ref.watch(apiClientProvider);
      if (api == null) return const [];
      final window = monthWindow(month.year, month.month);
      final rows = await readHolidayRows(api, window.from, window.to);
      return holidaysOf(rows ?? const []);
    }, retry: (_, _) => null);

/// The holidays of one month, wherever they come from.
final monthHolidaysProvider = Provider.family<List<Holiday>, YearMonth>((
  ref,
  month,
) {
  final first = dayOfClock(DateTime(month.year, month.month, 1));
  if (ref.watch(calendarWindowProvider).holdsMonthOf(first)) {
    return ref.watch(heldHolidaysProvider).value ?? const [];
  }
  return ref.watch(loadedMonthHolidaysProvider(month)).value ?? const [];
});

/// What the server finds for a term, read while the search is open.
final calendarSearchProvider = FutureProvider.autoDispose
    .family<FoundEvents, String>(
      (ref, term) async {
        final api = ref.watch(apiClientProvider);
        if (api == null) return const FoundEvents([], 0);
        return searchEvents(api, term);
      },
      // A person decides when to try again.
      retry: (_, _) => null,
    );

/// The household's own calendars, read while their page is open.
final ownCalendarsProvider = FutureProvider.autoDispose<List<OwnCalendar>>(
  (ref) async {
    final api = ref.watch(apiClientProvider);
    if (api == null) return const [];
    return readOwnCalendars(api);
  },
  // A person decides when to try again.
  retry: (_, _) => null,
);

/// Writes the household's own calendars; `null` while signed out.
final ownCalendarWriterProvider = Provider<OwnCalendarWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return OwnCalendarWriter(
    api: api,
    refresh: () async {
      // The appointments carry the name and colour of their calendar.
      ref.invalidate(loadedMonthProvider);
      await ref.read(syncProvider.notifier).syncNow();
    },
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// The ICS subscriptions the account may see, read while their page is
/// open.
final calendarSubscriptionsProvider =
    FutureProvider.autoDispose<List<CalendarSubscription>>(
      (ref) async {
        final api = ref.watch(apiClientProvider);
        if (api == null) return const [];
        return readCalendarSubscriptions(api);
      },
      // A person decides when to try again.
      retry: (_, _) => null,
    );

/// Writes the ICS subscriptions; `null` while signed out.
final subscriptionWriterProvider = Provider<SubscriptionWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return SubscriptionWriter(
    api: api,
    refresh: () async {
      // A feed brings appointments or takes them away.
      ref.invalidate(loadedMonthProvider);
      await ref.read(syncProvider.notifier).syncNow();
    },
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// Reads calendars in; `null` while signed out.
final calendarImporterProvider = Provider<CalendarImporter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return CalendarImporter(
    api: api,
    refresh: () async {
      ref.invalidate(loadedMonthProvider);
      await ref.read(syncProvider.notifier).syncNow();
    },
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// One kept appointment, by the id of its row and its occurrence.
final heldEventProvider = StreamProvider.autoDispose
    .family<CalendarEventRow?, ({int id, String occurrence})>((ref, key) {
      final db = ref.watch(databaseProvider);
      return (db.select(db.calendarEvents)..where(
            (e) =>
                e.eventId.equals(key.id) & e.occurrence.equals(key.occurrence),
          ))
          .watchSingleOrNull();
    });

/// Writes appointments to the server and brings the device in line
/// afterwards; `null` while nobody is signed in.
final eventWriterProvider = Provider<EventWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  final me = ref.watch(
    authProvider.select((session) => session.value?.account.user.id),
  );
  if (api == null || me == null) return null;
  return EventWriter(
    api: api,
    db: ref.watch(databaseProvider),
    reminders: ref.watch(reminderServiceProvider),
    userId: me,
    refreshCalendar: () => ref.read(syncProvider.notifier).syncNowChecked(),
    refreshPlan: () => ref.read(remindersControllerProvider).refreshNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    // A month the device does not keep lives in memory and knows nothing
    // of what was just written.
    calendarChanged: () => ref.invalidate(loadedMonthProvider),
  );
});

/// Reads what the form of an appointment needs when it opens.
final eventFormLoaderProvider = Provider<EventFormLoader?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return EventFormLoader(api: api, db: ref.watch(databaseProvider));
});
