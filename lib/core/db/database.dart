import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// Every synced row carries two ids: [id] is local and never changes, so the
/// UI and the outbox can refer to a row before the server has seen it.
/// `serverId` is filled in once the server has confirmed the row.

@DataClassName('ShoppingListRow')
class ShoppingLists extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get serverId => integer().nullable().unique()();
  TextColumn get name => text()();
  BoolColumn get acceptsNewItems =>
      boolean().withDefault(const Constant(true))();

  /// The list's change counter that matches the items held locally. `null`
  /// forces the next sync to load the items again.
  IntColumn get heldVersion => integer().nullable()();
  IntColumn get position => integer().withDefault(const Constant(0))();
  BoolColumn get pendingDelete =>
      boolean().withDefault(const Constant(false))();
}

@DataClassName('ShoppingItemRow')
class ShoppingItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get serverId => integer().nullable().unique()();
  IntColumn get listId =>
      integer().references(ShoppingLists, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  TextColumn get quantity => text().nullable()();
  TextColumn get category => text()();
  BoolColumn get isChecked => boolean().withDefault(const Constant(false))();
  TextColumn get notes => text().nullable()();
  TextColumn get url => text().nullable()();
  IntColumn get priceCents => integer().nullable()();

  /// What an item of this name cost when it was last bought, where the
  /// server says so (schema 18).
  IntColumn get estimatedPriceCents => integer().nullable()();

  /// The server id of the store the item is bought at (schema 11).
  IntColumn get storeId => integer().nullable()();

  /// The server id of the store the item is to be bought at, which says
  /// nothing about where it was (schema 23).
  IntColumn get plannedStoreId => integer().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get pendingDelete =>
      boolean().withDefault(const Constant(false))();
}

/// The household's stores, by name; the server holds no order of its own
/// (schema 11).
@DataClassName('ShoppingStoreRow')
class ShoppingStores extends Table {
  /// Server id.
  IntColumn get id => integer()();
  TextColumn get name => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('ShoppingCategoryRow')
class ShoppingCategories extends Table {
  /// Server id.
  IntColumn get id => integer()();
  TextColumn get name => text()();
  TextColumn get icon => text()();
  IntColumn get sortOrder => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TaskRow')
class Tasks extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get serverId => integer().nullable().unique()();

  /// Local id of the parent task; `null` for a top-level task.
  IntColumn get parentId => integer().nullable().references(
    Tasks,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  TextColumn get category => text().withDefault(const Constant('misc'))();
  TextColumn get priority => text().withDefault(const Constant('none'))();
  TextColumn get status => text().withDefault(const Constant('open'))();

  /// Dates are kept as the server sends them: `YYYY-MM-DD` and `HH:MM`.
  TextColumn get startDate => text().nullable()();
  TextColumn get dueDate => text().nullable()();
  TextColumn get dueTime => text().nullable()();

  /// JSON array of member ids.
  TextColumn get assigneeIds => text().withDefault(const Constant('[]'))();
  IntColumn get createdBy => integer().nullable()();
  BoolColumn get isRecurring => boolean().withDefault(const Constant(false))();
  TextColumn get recurrenceRule => text().nullable()();

  /// Whether the next one counts from the day it was ticked off rather than
  /// from its due date.
  BoolColumn get recurrenceFromCompletion =>
      boolean().withDefault(const Constant(false))();

  /// How the next one of a series is handed on (`round_robin`); `null` for
  /// not at all.
  TextColumn get rotationMode => text().nullable()();

  /// JSON array of the member ids it goes round, in their order.
  TextColumn get rotationPool => text().withDefault(const Constant('[]'))();

  /// Who gets the next one, as the server reckons it.
  IntColumn get rotationNextUser => integer().nullable()();
  IntColumn get points => integer().withDefault(const Constant(0))();
  TextColumn get visibility => text().withDefault(const Constant('all'))();
  BoolColumn get locked => boolean().withDefault(const Constant(false))();

  /// Whether the overview counts down to it (`countdown`).
  BoolColumn get countdown => boolean().withDefault(const Constant(false))();

  /// Whether a reminder of the signed-in person will go off for the task
  /// (`has_reminder` of the list, since v2.99.0). `null` where the server
  /// has not said: an older server, or a task it has not listed yet.
  BoolColumn get hasReminder => boolean().nullable()();
  IntColumn get sortOrder => integer().nullable()();

  /// JSON array of strings.
  TextColumn get tags => text().withDefault(const Constant('[]'))();

  /// The reminder list the server is still to write the task into, as the
  /// web app names it (`caldav:<account>|<url>`); `null` once mirrored or
  /// for none.
  TextColumn get syncTarget => text().nullable()();

  /// The reminder list the task is kept in, as the server names it
  /// (`synced_list`, since v2.104.0): its id, its name, and the account
  /// where another list has the same name (schema 21).
  IntColumn get syncedListId => integer().nullable()();
  TextColumn get syncedListName => text().nullable()();
  TextColumn get syncedListAccount => text().nullable()();

  /// Whether it is a routine (`is_routine`, since v2.104.0): never overdue,
  /// with a view of its own (schema 22).
  BoolColumn get isRoutine => boolean().withDefault(const Constant(false))();

  /// When and by whom the series of a routine was last done
  /// (`last_completion`); both `null` while nobody has.
  TextColumn get lastDoneAt => text().nullable()();
  TextColumn get lastDoneBy => text().nullable()();
  TextColumn get externalSource =>
      text().withDefault(const Constant('local'))();
  TextColumn get createdAt => text().nullable()();
  BoolColumn get pendingDelete =>
      boolean().withDefault(const Constant(false))();
}

@DataClassName('TaskCategoryRow')
class TaskCategories extends Table {
  TextColumn get key => text()();

  /// Custom name; `null` for a built-in category that is translated by key.
  TextColumn get name => text().nullable()();
  TextColumn get labelKey => text().nullable()();
  IntColumn get sortOrder => integer()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DataClassName('MemberRow')
class Members extends Table {
  IntColumn get id => integer()();
  TextColumn get displayName => text()();
  TextColumn get avatarColor => text()();
  IntColumn get sortOrder => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// A change made on the device that the server has not confirmed yet.
@DataClassName('OutboxRow')
class Outbox extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// One of the `OutboxEntity` names.
  TextColumn get entity => text()();
  IntColumn get localId => integer()();

  /// One of the `OutboxOp` names.
  TextColumn get op => text()();
  TextColumn get payload => text().withDefault(const Constant('{}'))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Set while a sync is sending this change, so nothing merges into a
  /// request that is already on its way. It lives in the database because
  /// the app and a background run are two isolates with one queue.
  DateTimeColumn get sendingSince => dateTime().nullable()();
}

/// A change the server refused, kept so the person can see what was dropped.
@DataClassName('SyncIssueRow')
class SyncIssues extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entity => text()();
  TextColumn get op => text()();

  /// What the change was about, for example the item name.
  TextColumn get subject => text()();
  TextColumn get reason => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// What this device knows about one reminder of the server: when it is due,
/// the finished text of its notification and how far it got.
@DataClassName('PlannedReminderRow')
class ReminderPlan extends Table {
  /// The reminder's id on the server. It is also the number of the
  /// notification, so planning the same reminder twice replaces it.
  IntColumn get id => integer()();

  /// `entity_type` as the server names it, for example `task`.
  TextColumn get entityType => text()();
  IntColumn get entityId => integer()();
  TextColumn get entityTitle => text().withDefault(const Constant(''))();

  /// When the server says the reminder is due.
  DateTimeColumn get firesAt => dateTime()();

  /// The notification as it was handed to the system. No code of the app
  /// runs when it fires, so the wording is fixed when it is planned.
  TextColumn get title => text()();
  TextColumn get body => text()();

  /// Language of [title] and [body]; a different app language plans anew.
  TextColumn get locale => text()();

  /// One of the `ReminderChannel` names.
  TextColumn get channel => text()();

  /// Page of the app a tap opens (older rows: of the web app; a tap goes by
  /// the kind either way).
  TextColumn get target => text()();

  /// One of the `ReminderState` names.
  TextColumn get state => text()();

  /// Only for the state `snoozed`: when it shows again.
  DateTimeColumn get snoozedUntil => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// What this device knows about the signed-in person's own reminder of a
/// task. A row says the reminder is known, also when there is none; a task
/// without a row has not been asked about yet.
@DataClassName('TaskReminderRow')
class TaskReminders extends Table {
  /// Local id of the task.
  IntColumn get taskId =>
      integer().references(Tasks, #id, onDelete: KeyAction.cascade)();

  /// When to remind; `null` when the person has no reminder at this task.
  DateTimeColumn get remindAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {taskId};
}

/// One appointment as the calendar of the server lists it: an event of its
/// own, or one occurrence of a series. Nothing on the device changes these
/// rows; a sync brings them in line with what the server answers.
@DataClassName('CalendarEventRow')
class CalendarEvents extends Table {
  /// The `id` of the row on the server. Every occurrence of a series has
  /// the id of the series, an occurrence somebody moved one of its own.
  IntColumn get eventId => integer()();

  /// `recurrence_id` of an occurrence; empty for an event that does not
  /// repeat. Together with [eventId] it names a row for good.
  TextColumn get occurrence => text().withDefault(const Constant(''))();
  IntColumn get seriesId => integer().nullable()();
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  TextColumn get location => text().nullable()();

  /// Start and end as the server writes them: a day (`YYYY-MM-DD`),
  /// wall-clock time of the household without a zone, or an instant with
  /// `Z` or an offset. What day and time that is on this device is worked
  /// out when it is shown, because it changes with the device's zone.
  TextColumn get startsAt => text()();
  TextColumn get endsAt => text().nullable()();
  BoolColumn get allDay => boolean().withDefault(const Constant(false))();

  /// The event's own colour, the colour and name of the synced calendar or
  /// subscription it came from, and those of its local calendar.
  TextColumn get color => text().nullable()();
  TextColumn get sourceColor => text().nullable()();
  TextColumn get sourceName => text().nullable()();
  TextColumn get localCalendarColor => text().nullable()();
  TextColumn get localCalendarName => text().nullable()();
  TextColumn get icon => text().nullable()();

  /// Whether the overview counts down to it (`countdown`).
  BoolColumn get countdown => boolean().withDefault(const Constant(false))();
  TextColumn get visibility => text().withDefault(const Constant('all'))();
  TextColumn get recurrenceRule => text().nullable()();
  IntColumn get createdBy => integer().nullable()();
  TextColumn get externalSource =>
      text().withDefault(const Constant('local'))();

  /// `CANCELLED` for an event its source called off.
  TextColumn get providerStatus => text().nullable()();

  /// Only on an event made from the household's birthdays.
  TextColumn get birthdayName => text().nullable()();
  TextColumn get birthdayDate => text().nullable()();
  TextColumn get birthdayKind => text().nullable()();
  TextColumn get nameDay => text().nullable()();
  TextColumn get attachmentName => text().nullable()();

  /// The document the attachment is filed as, where the server names one:
  /// it does only where the account may see it.
  IntColumn get attachmentDocumentId => integer().nullable()();

  /// JSON array of the assigned people, each with `id`, `name` and `color`.
  /// They are kept here because the member list comes with the tasks, which
  /// not every account may read.
  TextColumn get assignees => text().withDefault(const Constant('[]'))();

  /// Whether the server lets this account change a single occurrence of
  /// the series (`can_override_occurrence`). `null` where the server does
  /// not say: for an event that does not repeat, and for a row read before
  /// the app asked.
  BoolColumn get canOverrideOccurrence => boolean().nullable()();

  /// Whether the event is written into a connected calendar (Google,
  /// CalDAV, Outlook). Such an event is changed in the web app. `null` for a
  /// row read before the app asked.
  BoolColumn get syncTarget => boolean().nullable()();

  /// Whether an event of a connected calendar or a subscription was changed
  /// in Yuvomi (`user_modified`); one of a subscription can then be set
  /// back to what its feed says. `null` for a row read before the app
  /// asked.
  BoolColumn get userModified => boolean().nullable()();

  /// Whether a reminder of the signed-in person will go off for this
  /// appointment (`has_reminder`, since v2.99.0); of a series only the
  /// occurrence the reminder belongs to has it. `null` where the server
  /// does not say.
  BoolColumn get hasReminder => boolean().nullable()();

  /// Where the event comes from, as the web app's `eventSourceKey`:
  /// `local:<id>` for one of the household's own calendars, `cal:<id>` for
  /// a connected calendar, `sub:<id>` for a subscription. `null` for an
  /// event without a source and for a row read before the app asked.
  TextColumn get sourceKey => text().nullable()();

  /// Whether the calendar draws it as a thin band instead of an entry
  /// (`is_marker`, since v2.104.0).
  BoolColumn get isMarker => boolean().withDefault(const Constant(false))();

  /// JSON array of the people a birthday names, only on a changed
  /// occurrence of a birthday that came in from a connected calendar
  /// (`birthday_person_ids`): for the filter by people, they are not
  /// assigned to it. `null` for everything else.
  TextColumn get birthdayPeople => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {eventId, occurrence};
}

/// The points of one person who takes part in the rewards, as the overview
/// of the server names them. Whether an account takes part is whether it has
/// a row here. Nothing on the device adds points up: a sync brings these
/// rows in line with what the server answers.
@DataClassName('RewardStandingRow')
class RewardStandings extends Table {
  /// The person's id on the server.
  IntColumn get userId => integer()();
  TextColumn get name => text()();
  TextColumn get color => text()();
  IntColumn get balance => integer()();

  /// Where the server lists the person: the most points first.
  IntColumn get position => integer()();

  @override
  Set<Column<Object>> get primaryKey => {userId};
}

/// A reward the household offers right now.
@DataClassName('RewardItemRow')
class RewardItems extends Table {
  IntColumn get id => integer()();
  TextColumn get name => text()();

  /// The price in points.
  IntColumn get cost => integer()();
  TextColumn get icon => text().nullable()();
  TextColumn get description => text().nullable()();

  /// How many units are left; `null` without a limit, 0 when sold out.
  IntColumn get remaining => integer().nullable()();

  /// Where the server lists the reward.
  IntColumn get position => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// A request of the signed-in person for a reward, open or decided.
@DataClassName('RewardRequestRow')
class RewardRequests extends Table {
  IntColumn get id => integer()();

  /// The reward it was made for; `null` once that reward is deleted. Name,
  /// icon and price are those of the moment it was made.
  IntColumn get itemId => integer().nullable()();
  TextColumn get name => text()();
  TextColumn get icon => text().nullable()();
  IntColumn get cost => integer()();

  /// `pending`, `fulfilled`, `rejected` or `cancelled`.
  TextColumn get status => text()();
  TextColumn get note => text().nullable()();

  /// Why the server itself decided, such as `out_of_stock`.
  TextColumn get decisionReason => text().nullable()();

  /// Moments stay the text of the server (UTC with `Z`) and become the
  /// device's time when they are shown.
  TextColumn get decidedAt => text().nullable()();
  TextColumn get decidedByName => text().nullable()();
  TextColumn get createdAt => text()();

  /// Where the server lists the request: open ones first, then the newest.
  IntColumn get position => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// One booking of points, of anybody in the household.
@DataClassName('RewardEntryRow')
class RewardEntries extends Table {
  IntColumn get id => integer()();
  IntColumn get userId => integer()();
  TextColumn get userName => text()();

  /// The points, with their sign.
  IntColumn get delta => integer()();

  /// `earn`, `reversal`, `bonus`, `adjust` or `redeem`.
  TextColumn get type => text()();

  /// The title of the task, the name of the reward or the text of a bonus;
  /// `null` where the server names none or the account may not know it.
  TextColumn get reason => text().nullable()();
  IntColumn get taskId => integer().nullable()();

  /// The request an entry belongs to (`redemption_id`).
  IntColumn get requestId => integer().nullable()();

  /// Only on a task finished late: how many days, and its full value.
  IntColumn get decayDays => integer().nullable()();
  IntColumn get basePoints => integer().nullable()();

  /// The text of the request behind an entry, where the server says it and
  /// the account may read it (schema 19).
  TextColumn get note => text().nullable()();
  TextColumn get createdAt => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// What an area that the app only reads holds of the server: one row of the
/// server per row here, as the server sent it. Areas that the device changes
/// itself or searches have tables of their own.
@DataClassName('AreaRow')
class AreaRows extends Table {
  /// The area's name, such as `waste`.
  TextColumn get area => text()();

  /// What tells the row apart on the server.
  TextColumn get id => text()();

  /// Where the server lists the row.
  IntColumn get position => integer()();

  /// The row as the server sent it.
  TextColumn get json => text()();

  @override
  Set<Column<Object>> get primaryKey => {area, id};
}

class Meta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(
  tables: [
    ShoppingLists,
    ShoppingItems,
    ShoppingCategories,
    ShoppingStores,
    Tasks,
    TaskCategories,
    Members,
    Outbox,
    SyncIssues,
    Meta,
    ReminderPlan,
    TaskReminders,
    CalendarEvents,
    RewardStandings,
    RewardItems,
    RewardRequests,
    RewardEntries,
    AreaRows,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// How often the order of the tasks was changed from here. A list asked
  /// for before the last change does not put the old order back.
  int taskOrderMoves = 0;

  /// The database of the installed app. One isolate of its own holds the
  /// file and every isolate of the app connects to it: the open app, a
  /// background run and the answer to a notification action then take turns
  /// instead of locking each other out, and the screens see what the others
  /// wrote.
  AppDatabase.defaults()
    : super(
        driftDatabase(
          name: 'yuvomi_mobile',
          native: const DriftNativeOptions(shareAcrossIsolates: true),
        ),
      );

  @override
  int get schemaVersion => 23;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(reminderPlan);
        await m.addColumn(outbox, outbox.sendingSince);
      }
      if (from < 3) await m.createTable(taskReminders);
      if (from < 4) {
        await m.createTable(calendarEvents);
      } else if (from < 5) {
        // A table created just now already has them.
        await m.addColumn(calendarEvents, calendarEvents.canOverrideOccurrence);
        await m.addColumn(calendarEvents, calendarEvents.syncTarget);
      }
      if (from < 6) {
        await m.createTable(rewardStandings);
        await m.createTable(rewardItems);
        await m.createTable(rewardRequests);
        await m.createTable(rewardEntries);
      }
      if (from < 7) {
        await m.createTable(areaRows);
      }
      if (from < 8) {
        await m.addColumn(tasks, tasks.recurrenceFromCompletion);
      }
      if (from < 9) {
        await m.addColumn(tasks, tasks.rotationMode);
        await m.addColumn(tasks, tasks.rotationPool);
        await m.addColumn(tasks, tasks.rotationNextUser);
      }
      if (from < 10) {
        await m.addColumn(tasks, tasks.syncTarget);
      }
      if (from < 11) {
        await m.addColumn(shoppingItems, shoppingItems.storeId);
        await m.createTable(shoppingStores);
      }
      // A table created above already has it.
      if (from >= 4 && from < 12) {
        await m.addColumn(calendarEvents, calendarEvents.countdown);
      }
      if (from >= 4 && from < 13) {
        await m.addColumn(calendarEvents, calendarEvents.attachmentDocumentId);
      }
      if (from >= 4 && from < 14) {
        await m.addColumn(calendarEvents, calendarEvents.userModified);
      }
      if (from < 15) {
        await m.addColumn(tasks, tasks.countdown);
      }
      if (from >= 4 && from < 16) {
        await m.addColumn(calendarEvents, calendarEvents.sourceKey);
        // The next sync reads the appointments again and with them where
        // each comes from, instead of when they are next due.
        await customStatement(
          "DELETE FROM meta WHERE key = 'calendar_read_at'",
        );
      }
      if (from < 17) {
        await m.addColumn(tasks, tasks.hasReminder);
      }
      if (from >= 4 && from < 17) {
        await m.addColumn(calendarEvents, calendarEvents.hasReminder);
        // The next sync reads the appointments again, with the bell. The
        // tasks come whole with every sync anyway.
        await customStatement(
          "DELETE FROM meta WHERE key = 'calendar_read_at'",
        );
      }
      if (from < 18) {
        // The lists come whole with every sync, and with them the estimate.
        await m.addColumn(shoppingItems, shoppingItems.estimatedPriceCents);
      }
      if (from >= 6 && from < 19) {
        // The entries come whole with every read of the rewards.
        await m.addColumn(rewardEntries, rewardEntries.note);
      }
      if (from >= 4 && from < 20) {
        await m.addColumn(calendarEvents, calendarEvents.isMarker);
        await m.addColumn(calendarEvents, calendarEvents.birthdayPeople);
        await customStatement(
          "DELETE FROM meta WHERE key = 'calendar_read_at'",
        );
      }
      if (from < 21) {
        // The tasks come whole with every sync, and with them their list.
        await m.addColumn(tasks, tasks.syncedListId);
        await m.addColumn(tasks, tasks.syncedListName);
        await m.addColumn(tasks, tasks.syncedListAccount);
      }
      if (from < 22) {
        await m.addColumn(tasks, tasks.isRoutine);
        await m.addColumn(tasks, tasks.lastDoneAt);
        await m.addColumn(tasks, tasks.lastDoneBy);
      }
      if (from < 23) {
        await m.addColumn(shoppingItems, shoppingItems.plannedStoreId);
        // The next sync reads the items again, and with them where each is
        // to be bought.
        await customStatement('UPDATE shopping_lists SET held_version = NULL');
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  Future<String?> readMeta(String key) async {
    final row = await (select(
      meta,
    )..where((m) => m.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> writeMeta(String key, String value) {
    return into(meta)
        .insertOnConflictUpdate(MetaCompanion.insert(key: key, value: value));
  }

  /// Removes everything that belongs to the signed-in account.
  Future<void> wipe() {
    return transaction(() async {
      for (final table in allTables) {
        await delete(table).go();
      }
    });
  }
}
