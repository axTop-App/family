import 'dart:convert';

import 'package:clock/clock.dart' as system;
import 'package:drift/drift.dart';

import '../health/cycle.dart' show cycleShownKey;
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../account/area_order.dart' show areaOrderKey;
import '../account/bar_order.dart' show barOrderKey;
import '../areas/area_store.dart';
import '../availability/availability.dart';
import '../areas/day_keys.dart';
import '../budget/budget.dart';
import '../budget/budget_language.dart';
import '../account/own_defaults.dart'
    show
        TaskVisibility,
        eventAssignMeKey,
        eventLengthKey,
        eventRemindersKey,
        eventTargetKey,
        taskLockedKey,
        taskTargetKey,
        taskVisibilityKey;
import '../look/large_text.dart' show largeTextHeld, largeTextKey;
import '../look/clock.dart'
    show dateFormatKey, householdRegionKey, timeFormatKey, weekStartKey;
import '../calendar/calendar_reader.dart';
import '../calendar/calendar_window.dart';
import '../calendar/holidays.dart';
import '../calendar/sync_targets.dart' show CaldavTarget;
import '../shopping/shopping_category_admin.dart' show writeShoppingCategories;
import '../shopping/shopping_store_admin.dart' show writeShoppingStores;
import '../tasks/task_category_admin.dart' show writeTaskCategories;
import '../tasks/task_due_notice.dart';
import '../db/database.dart';
import '../reminders/task_reminder_notes.dart';
import '../members/member_pictures.dart';
import '../money/money.dart';
import '../rewards/rewards_reader.dart';
import '../screensaver/screensaver.dart' show keepScreensaverPreferences;
import '../calendar/event_time.dart' show dayOfClock;
import '../tasks/subtask_display.dart'
    show subtasksExpandedKey, taskCreatorShownKey;
import '../tasks/task_tags.dart' show carryTags;
import '../today/day_notes.dart';
import '../schedule/schedule_presets.dart' show scheduleHiddenTemplatesKey;
import '../today/countdowns.dart' show countdownGraceKey;
import '../today/weather_follow.dart' show followsDevice, weatherFollowKey;
import '../today/weather_pull.dart';
import '../birthdays/birthdays.dart';
import '../contacts/contact_photos.dart';
import '../contacts/contacts.dart';
import '../documents/document_files.dart';
import '../documents/documents.dart';
import '../health/health.dart';
import '../housekeeping/housekeeping.dart';
import '../meals/meals.dart';
import '../pantry/pantry.dart';
import '../recipes/recipes.dart';
import '../inventory/inventory.dart';
import '../inventory/inventory_photos.dart';
import '../notes/notes.dart';
import '../schedule/schedule_days.dart';
import '../schedule/schedule_statistics.dart';
import '../waste/waste_pickups.dart';
import '../waste/waste_types.dart';
import 'outbox.dart';
import 'sync_lock.dart';

part 'sync_areas.dart';
part 'sync_calendar.dart';
part 'sync_household.dart';
part 'sync_live.dart';
part 'sync_send.dart';
part 'sync_send_shopping.dart';
part 'sync_send_tasks.dart';
part 'sync_shopping.dart';
part 'sync_tasks.dart';

/// How often a change is retried against a server that keeps answering 5xx
/// before it is given up, so one broken change cannot block the rest forever.
const _maxServerErrorAttempts = 5;

/// How long member and category lists are used before they are read again.
const _referenceDataMaxAge = Duration(minutes: 10);

/// The areas a sync reads for an account that may read them.
const syncedModules = [
  'shopping',
  'tasks',
  'calendar',
  'rewards',
  'waste',
  'schedule',
  'notes',
  'contacts',
  'inventory',
  'documents',
  'health',
  'budget',
  'housekeeping',
  'meals',
  'pantry',
];

/// How long appointments and the notes of the day are used before a sync
/// reads them again. They change less often than a shopping list, and the
/// calendar is the largest answer the app reads; a person who asks for a
/// sync gets them at once.
const _calendarMaxAge = Duration(minutes: 2);

/// How long points, rewards, requests and the history are used before a
/// sync reads them again. A person who asks gets them at once, and so does
/// a sync that just sent the finishing of a task.
const _rewardsMaxAge = Duration(minutes: 2);

/// Where the name of the household's time zone is kept, as `/preferences`
/// calls the one that applies. Due dates of tasks are wall-clock time there.
const householdTimezoneKey = 'household_timezone';

/// Where the currency of the household is kept, as `/preferences` names it:
/// a three-letter code. Bookings linked to a thing are counted in it.
const householdCurrencyKey = 'household_currency';

/// Where the areas the household has switched off are kept, as `/preferences`
/// lists them under `disabled_modules`: a JSON list of names.
const disabledModulesKey = 'disabled_modules';

/// Where the areas the account has taken out of its navigation are kept, as
/// `/preferences` lists them under `hidden_modules`: a JSON list of names.
const hiddenModulesKey = 'hidden_modules';

/// The areas the household has switched off, as last read. Empty where the
/// device has not read them yet.
Future<Set<String>> readDisabledModules(AppDatabase db) =>
    _readNames(db, disabledModulesKey);

/// The areas the account has taken out of its navigation, as last read;
/// `null` where the device has not read them yet.
Future<Set<String>?> readHiddenModules(AppDatabase db) async =>
    await db.readMeta(hiddenModulesKey) == null
    ? null
    : _readNames(db, hiddenModulesKey);

Future<Set<String>> _readNames(AppDatabase db, String key) async {
  final raw = await db.readMeta(key);
  if (raw == null) return const {};
  try {
    final list = jsonDecode(raw);
    return list is List ? list.whereType<String>().toSet() : const {};
  } on FormatException {
    return const {};
  }
}

/// The stretch of days the appointments on the device were read for
/// (`from..to`), and when.
const calendarWindowKey = 'calendar_window';
const calendarReadAtKey = 'calendar_read_at';

/// The holidays of the kept days, as JSON (`readHolidayRows`).
const calendarHolidaysKey = 'calendar_holidays';

/// Collections and shifts as the overview of the server named them last, in
/// the form of [DayNotes.encode].
const dayNotesKey = 'today_notes';
const _dayNotesReadAtKey = 'today_notes_at';

class SyncReport {
  const SyncReport({
    required this.refused,
    required this.forbiddenModules,
    this.remindersChanged = false,
  }) : busy = false;

  /// Another sync holds the database, in this isolate or in another one.
  /// Nothing was sent or read; the caller tries again later.
  const SyncReport.busy()
    : busy = true,
      refused = 0,
      forbiddenModules = const {},
      remindersChanged = false;

  final bool busy;

  /// Changes the server did not accept during this run.
  final int refused;

  /// Modules the server answered 403 for, on a read or on a change the
  /// device thought it could make: the account's permissions on the device
  /// are out of date.
  final Set<String> forbiddenModules;

  /// A reminder the person set or removed in the app reached the server in
  /// this run, so what the device has planned is out of date right now.
  final bool remindersChanged;
}

/// Brings the local database and the server together.
///
/// One run sends every waiting change in order and then reads the server
/// state. Rows that still have changes waiting are left alone by the read, so
/// what a person did on the device is never replaced by an older server state.
///
/// Only one run works on a database at a time, whoever starts it: a run
/// takes the [lock] first and reports [SyncReport.busy] when it is taken.
class SyncEngine {
  SyncEngine({
    required this.db,
    required this.queue,
    required this.api,
    SyncLock? lock,
    DateTime Function()? clock,
    this.documentFiles,
    this.inventoryPhotos,
  }) : lock = lock ?? SyncLock(db),
       clock = clock ?? (() => system.clock.now());

  final AppDatabase db;

  final OutboxQueue queue;

  final ApiClient api;

  final SyncLock lock;

  /// What time it is on the device; a test sets it.
  final DateTime Function() clock;

  /// The files of documents on the device, which go with their documents;
  /// `null` where there are none to look after.
  final DocumentFiles? documentFiles;

  /// The photos of the inventory on the device, which go with their
  /// things; `null` where there are none to look after.
  final InventoryPhotos? inventoryPhotos;

  /// Whether this engine is inside [run] and has to keep its lock alive.
  bool _locked = false;

  /// What the run at work found out besides its main result; see the fields
  /// of the same name in [SyncReport].
  var _remindersChanged = false;

  final _forbidden = <String>{};

  /// The change numbers of the last run that got through; `null` before.
  Map<String, int>? _liveSeen;

  /// The areas that changed since then, for the run at work.
  var _moved = const <String>{};

  /// When the server last said it has no change numbers.
  DateTime? _liveMissingAt;

  /// Modules the signed-in account may read.
  Set<String> readableModules = const {'shopping', 'tasks'};

  /// Throws an [ApiException] when the server could not be reached or the
  /// credential is no longer accepted. Waiting changes stay queued then.
  ///
  /// [fresh] is for a person who asked for the sync: appointments and the
  /// notes of the day are read whatever their age.
  Future<SyncReport> run({bool fresh = false}) async {
    if (!await lock.acquire()) return const SyncReport.busy();
    _locked = true;
    _remindersChanged = false;
    _forbidden.clear();
    try {
      final refused = await push();
      final forbidden = _forbidden;
      // After sending, so that the device's own changes count as known, and
      // before reading, so that none made meanwhile is missed.
      final live = await _liveVersions();
      _moved = _movedSince(live);
      for (final (module, pull) in [
        ('shopping', pullShopping),
        ('tasks', pullTasks),
      ]) {
        if (!readableModules.contains(module)) continue;
        await _keepLock();
        try {
          await pull();
        } on ApiException catch (e) {
          if (e.kind != ApiErrorKind.forbidden) rethrow;
          forbidden.add(module);
        }
      }

      await _keepLock();
      if (readableModules.contains('calendar')) {
        try {
          if (await _calendarDue(fresh || _moved.contains('calendar'))) {
            await pullCalendar();
          }
        } on ApiException catch (e) {
          if (e.kind != ApiErrorKind.forbidden) rethrow;
          forbidden.add('calendar');
          await _forgetCalendar();
        }
      } else {
        // Appointments read while the account still had the calendar.
        await _forgetCalendar();
      }

      // What belongs to no module, so every account reads it.
      await _keepLock();
      if (fresh || await _isStale('household_timezone_at')) {
        await _readHouseholdZone();
      }
      await _keepLock();
      if (fresh || await _isStale(_dayNotesReadAtKey, _calendarMaxAge)) {
        await _readDayNotes();
        await _readWeather();
      }
      await _keepLock();
      if (fresh || await _isStale(AreaStore.readAtKey(membersArea))) {
        await _readMembers();
      }
      await _keepLock();
      if (await _availabilityDue(fresh)) await _readAvailability();

      // Last, because nothing else waits for it.
      await _keepLock();
      if (!readableModules.contains('rewards')) {
        // Rewards read while the account still had them.
        await db.transaction(() => forgetRewards(db));
        await AreaStore(db).forget(moneyArea);
      } else if (await _rewardsDue(fresh || _moved.contains('rewards'))) {
        await _readRewards();
      }

      // The areas the app only reads.
      await _keepLock();
      await _readArea(wasteArea, fresh, pullWaste);
      await _keepLock();
      await _readArea(scheduleArea, fresh, pullSchedule);
      if (!readableModules.contains(scheduleArea) ||
          _forbidden.contains(scheduleArea)) {
        // The evaluation read while the account still had the schedule.
        await AreaStore(db).forget(scheduleStatisticsArea);
      }
      await _keepLock();
      await _readArea(notesArea, fresh, pullNotes);
      await _keepLock();
      await _readArea(contactsArea, fresh, pullContacts);
      await _keepLock();
      await _readBirthdays(fresh);
      await _keepLock();
      await _readArea(inventoryArea, fresh, pullInventory);
      await _dropInventoryPhotos();
      await _keepLock();
      await _readArea(documentsArea, fresh, pullDocuments);
      await _dropDocumentFiles();
      await _keepLock();
      await _readArea(healthArea, fresh, pullHealth);
      await _keepLock();
      await _readArea(budgetArea, fresh, pullBudget);
      await _keepLock();
      await _readArea(housekeepingArea, fresh, pullHousekeeping);
      await _keepLock();
      await _readRecipes(fresh);
      await _keepLock();
      await _readArea(mealsArea, fresh, pullMeals);
      await _keepLock();
      await _readArea(pantryArea, fresh, pullPantry);
      _liveSeen = live;
      return SyncReport(
        refused: refused,
        forbiddenModules: {...forbidden},
        remindersChanged: _remindersChanged,
      );
    } on _LockLost {
      return const SyncReport.busy();
    } finally {
      _locked = false;
      await lock.release();
    }
  }

  /// Renews the lock between two steps of a run. A run that lost it stops
  /// before it touches anything else.
  Future<void> _keepLock() async {
    if (_locked && !await lock.renew()) throw const _LockLost();
  }

  Future<bool> _isStale(
    String key, [
    Duration maxAge = _referenceDataMaxAge,
  ]) async {
    final raw = await db.readMeta(key);
    final at = raw == null ? null : DateTime.tryParse(raw);
    if (at == null) return true;
    final age = clock().difference(at);
    // A clock that was set back does not keep old data for good.
    return age > maxAge || age.isNegative;
  }

  Future<void> _touch(String key) =>
      db.writeMeta(key, clock().toIso8601String());
}

class _LockLost implements Exception {
  const _LockLost();
}

/// The rows of an answer that carries a list under `data`.
List<Map<String, dynamic>> _rowList(Object? answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! List) throw const ApiException(ApiErrorKind.protocol);
  return data.whereType<Map<String, dynamic>>().toList();
}

Map<String, dynamic> _data(dynamic answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! Map<String, dynamic> || data['id'] is! int) {
    throw const ApiException(ApiErrorKind.protocol);
  }
  return data;
}

List<Map<String, dynamic>> _rows(dynamic answer) {
  final data = answer is Map<String, dynamic> ? answer['data'] : answer;
  if (data is! List) throw const ApiException(ApiErrorKind.protocol);
  return data.cast<Map<String, dynamic>>();
}

bool _flag(dynamic value) => value == 1 || value == true;

ShoppingItemsCompanion _itemFromJson(Map<String, dynamic> json, int listId) {
  return ShoppingItemsCompanion(
    serverId: Value(json['id'] as int),
    listId: Value(listId),
    name: Value(json['name'] as String? ?? ''),
    quantity: Value(json['quantity'] as String?),
    category: Value(json['category'] as String? ?? ''),
    isChecked: Value(_flag(json['is_checked'])),
    notes: Value(json['notes'] as String?),
    url: Value(json['url'] as String?),
    priceCents: Value(json['price_cents'] as int?),
    estimatedPriceCents: Value(switch (json['estimated_price_cents']) {
      final int cents => cents,
      _ => null,
    }),
    storeId: Value(json['store_id'] as int?),
    plannedStoreId: Value(switch (json['planned_store_id']) {
      final int store => store,
      _ => null,
    }),
    sortOrder: Value(json['sort_order'] as int? ?? 0),
    // A row without waiting changes cannot be waiting for its deletion.
    pendingDelete: const Value(false),
  );
}

TasksCompanion _taskFromJson(Map<String, dynamic> json) {
  final assigned = json['assigned_users'];
  final assignees = assigned is List
      ? [for (final a in assigned.cast<Map<String, dynamic>>()) a['id'] as int]
      : [if (json['assigned_to'] is int) json['assigned_to'] as int];
  final tags = json['tags'];
  final list = switch (json['synced_list']) {
    final Map list => list,
    _ => const {},
  };
  final last = switch (json['last_completion']) {
    final Map last => last,
    _ => const {},
  };
  return TasksCompanion(
    serverId: Value(json['id'] as int),
    parentId: const Value(null),
    title: Value(json['title'] as String? ?? ''),
    description: Value(json['description'] as String?),
    category: Value(json['category'] as String? ?? 'misc'),
    priority: Value(json['priority'] as String? ?? 'none'),
    status: Value(json['status'] as String? ?? 'open'),
    startDate: Value(json['start_date'] as String?),
    dueDate: Value(json['due_date'] as String?),
    dueTime: Value(json['due_time'] as String?),
    assigneeIds: Value(jsonEncode(assignees)),
    createdBy: Value(json['created_by'] as int?),
    isRecurring: Value(_flag(json['is_recurring'])),
    recurrenceRule: Value(json['recurrence_rule'] as String?),
    recurrenceFromCompletion: Value(_flag(json['recurrence_from_completion'])),
    rotationMode: Value(json['rotation_mode'] as String?),
    rotationPool: Value(
      jsonEncode(
        (json['rotation_pool'] as List?)?.whereType<int>().toList() ??
            const <int>[],
      ),
    ),
    rotationNextUser: Value(json['rotation_next_user'] as int?),
    points: Value(json['points'] as int? ?? 0),
    visibility: Value(json['visibility'] as String? ?? 'all'),
    locked: Value(_flag(json['locked'])),
    countdown: Value(_flag(json['countdown'])),
    // Only the list says it, and only since v2.99.0.
    hasReminder: Value(
      json.containsKey('has_reminder') ? _flag(json['has_reminder']) : null,
    ),
    sortOrder: Value(json['sort_order'] as int?),
    tags: Value(jsonEncode(tags is List ? tags : const [])),
    syncedListId: Value(list['id'] as int?),
    syncedListName: Value(list['name'] as String?),
    syncedListAccount: Value(list['account_name'] as String?),
    isRoutine: Value(_flag(json['is_routine'])),
    lastDoneAt: Value(last['completed_at'] as String?),
    lastDoneBy: Value(last['person_name'] as String?),
    // Where the server is still to write it; gone once it is mirrored.
    syncTarget: Value(switch ((
      json['target_caldav_account_id'],
      json['target_caldav_list_url'],
    )) {
      (final int account, final String url) when url.isNotEmpty => CaldavTarget(
        account,
        url,
      ).value,
      _ => null,
    }),
    externalSource: Value(json['external_source'] as String? ?? 'local'),
    createdAt: Value(json['created_at'] as String?),
    pendingDelete: const Value(false),
  );
}
