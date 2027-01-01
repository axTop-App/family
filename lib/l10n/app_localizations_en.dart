// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'axTop Family';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get delete => 'Delete';

  @override
  String get rename => 'Rename';

  @override
  String get add => 'Add';

  @override
  String get undo => 'Undo';

  @override
  String get continueLabel => 'Continue';

  @override
  String get back => 'Back';

  @override
  String get more => 'More';

  @override
  String get welcomeTitle => 'Connect to your Yuvomi';

  @override
  String get welcomeIntro =>
      'Enter the address you open Yuvomi at in your browser.';

  @override
  String get serverAddressLabel => 'Server address';

  @override
  String get serverInsecureWarning =>
      'This address is not encrypted (http). Your password and data can be read on the network.';

  @override
  String get connect => 'Connect';

  @override
  String get errorAddressInvalid => 'That is not a valid address.';

  @override
  String get errorNotYuvomi => 'No Yuvomi server answers at this address.';

  @override
  String get errorServerTooOld =>
      'This server is too old for the app. Update Yuvomi to version 2.84 or newer.';

  @override
  String get errorSetupRequired =>
      'This server has not been set up yet. Finish the setup in your browser first.';

  @override
  String get errorNetwork =>
      'The server cannot be reached. Check the address and your connection.';

  @override
  String get errorRateLimited => 'Too many attempts. Wait a moment.';

  @override
  String get errorServer => 'The server reports an error. Try again later.';

  @override
  String get errorGeneric => 'That did not work.';

  @override
  String signInAt(String server) {
    return 'Sign in to $server';
  }

  @override
  String get methodPassword => 'Password';

  @override
  String get methodPairingCode => 'Pairing code';

  @override
  String get usernameLabel => 'Username';

  @override
  String get passwordLabel => 'Password';

  @override
  String get deviceNameLabel => 'Name of this device';

  @override
  String get deviceNameHelp =>
      'This is how the device appears in Yuvomi under \"Signed-in devices\".';

  @override
  String get signIn => 'Sign in';

  @override
  String get pairingCodeLabel => 'Pairing code';

  @override
  String get pairingHelp =>
      'Create the code in the web app under Settings → Account → Signed-in devices → Pair device. It is valid for five minutes and only once.';

  @override
  String get pair => 'Pair';

  @override
  String get ssoHint =>
      'This server uses single sign-on. Sign in in your browser and create a pairing code there.';

  @override
  String get errorCredentials => 'Username or password is wrong.';

  @override
  String get errorAccountCannotSignIn => 'This account cannot sign in.';

  @override
  String get errorPasswordLoginDisabled =>
      'Password sign-in is turned off on this server. Use a pairing code.';

  @override
  String get errorPairingCode =>
      'The code is unknown, expired or already used.';

  @override
  String get errorNotHouseholdMember => 'This account cannot sign in a device.';

  @override
  String get secondFactorTitle => 'Second factor';

  @override
  String get secondFactorHelp =>
      'Enter the six-digit code from your authenticator app, or a recovery code.';

  @override
  String get secondFactorLabel => 'Code';

  @override
  String get errorSecondFactor => 'The code is wrong.';

  @override
  String get errorSecondFactorExpired =>
      'The sign-in has expired. Start again.';

  @override
  String get changeServer => 'Different server';

  @override
  String get sessionEndedNotice =>
      'You have been signed out. Sign in again – changes that were not sent yet are kept.';

  @override
  String get pairLinkTitle => 'Pair this device?';

  @override
  String pairLinkBody(String server) {
    return 'This app will be connected to $server.';
  }

  @override
  String get pairLinkSignedIn =>
      'You are already signed in. Sign out to pair another account.';

  @override
  String get navShopping => 'Shopping';

  @override
  String get navTasks => 'Tasks';

  @override
  String get syncStatusSynced => 'Up to date';

  @override
  String get syncStatusSyncing => 'Syncing …';

  @override
  String get syncStatusOffline => 'Offline – changes are sent later';

  @override
  String get syncStatusError => 'Sync failed';

  @override
  String get syncTitle => 'Sync';

  @override
  String pendingChanges(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes waiting',
      one: '1 change waiting',
      zero: 'No change waiting',
    );
    return '$_temp0';
  }

  @override
  String lastSync(String time) {
    return 'Last synced: $time';
  }

  @override
  String get neverSynced => 'Not synced yet';

  @override
  String get syncNow => 'Sync now';

  @override
  String get issuesTitle => 'Changes that were not accepted';

  @override
  String get issuesHint =>
      'The server refused these changes. They were undone on the device.';

  @override
  String get issuesClear => 'Clear list';

  @override
  String issueLine(String subject, String op) {
    String _temp0 = intl.Intl.selectLogic(op, {
      'create': 'creating',
      'update': 'changing',
      'status': 'status change',
      'check': 'ticking an entry of the description',
      'delete': 'deleting',
      'clear_checked': 'removing the checked items',
      'dismiss': 'dismissing the reminder',
      'set': 'setting the reminder',
      'clear': 'removing the reminder',
      'other': 'change',
    });
    return '\"$subject\": $_temp0 refused';
  }

  @override
  String refusedSnack(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The server refused $count changes.',
      one: 'The server refused one change.',
    );
    return '$_temp0';
  }

  @override
  String get readOnlyNotice => 'You can only read here.';

  @override
  String get noAccessTitle => 'No access';

  @override
  String get noAccessBody => 'Your account may not open this area.';

  @override
  String get noLists => 'No lists';

  @override
  String get noListsDescription =>
      'One list per shop or store, visible to the whole household.';

  @override
  String get newList => 'New list';

  @override
  String get listNameLabel => 'List name';

  @override
  String get renameList => 'Rename list';

  @override
  String get deleteList => 'Delete list';

  @override
  String deleteListConfirm(String name) {
    return 'Delete list \"$name\"?';
  }

  @override
  String get deleteListConfirmDetail => 'The items go with the list.';

  @override
  String listSummary(int open, int checked) {
    return '$open open · $checked checked';
  }

  @override
  String get listEmptySummary => 'Empty';

  @override
  String get emptyList => 'The list is empty';

  @override
  String get emptyListDescription =>
      'The name is enough – quantity and category are optional.';

  @override
  String get addItemHint => 'Add item';

  @override
  String checkedSection(int count) {
    return 'Checked ($count)';
  }

  @override
  String get clearChecked => 'Remove checked';

  @override
  String itemsRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items removed.',
      one: '1 item removed.',
    );
    return '$_temp0';
  }

  @override
  String itemDeleted(String name) {
    return '\"$name\" deleted.';
  }

  @override
  String get editItem => 'Edit item';

  @override
  String get itemNameLabel => 'Name';

  @override
  String get itemQuantityLabel => 'Quantity';

  @override
  String get itemCategoryLabel => 'Category';

  @override
  String get itemNotesLabel => 'Note';

  @override
  String get itemUrlLabel => 'Link';

  @override
  String get openLink => 'Open link';

  @override
  String get listGone => 'This list no longer exists.';

  @override
  String get listReadOnly => 'This list does not accept new items.';

  @override
  String get filterMine => 'Mine';

  @override
  String get filterAll => 'All';

  @override
  String get sectionOverdue => 'Overdue';

  @override
  String get sectionToday => 'Today';

  @override
  String get sectionUpcoming => 'Upcoming';

  @override
  String get sectionLater => 'Later';

  @override
  String get sectionNoDate => 'No date';

  @override
  String sectionDone(int count) {
    return 'Done ($count)';
  }

  @override
  String get noTasks => 'No tasks';

  @override
  String get noTasksDescription => 'All done – or nothing created yet.';

  @override
  String get newTask => 'New task';

  @override
  String get taskTitleLabel => 'Title';

  @override
  String get taskDescriptionLabel => 'Description';

  @override
  String get taskDescriptionHint => 'Markdown is supported.';

  @override
  String get taskDescriptionEdit => 'Edit description';

  @override
  String get taskDueDateLabel => 'Due on';

  @override
  String get taskDueTimeLabel => 'Time';

  @override
  String get taskNoDate => 'No date';

  @override
  String get taskNoTime => 'No time';

  @override
  String get removeDate => 'Remove date';

  @override
  String get removeTime => 'Remove time';

  @override
  String get taskPriorityLabel => 'Priority';

  @override
  String get taskCategoryLabel => 'Category';

  @override
  String get taskAssigneesLabel => 'Assigned to';

  @override
  String get subtasksLabel => 'Subtasks';

  @override
  String get addSubtaskHint => 'Add subtask';

  @override
  String get deleteTask => 'Delete task';

  @override
  String deleteTaskConfirm(String title) {
    return 'Delete \"$title\"?';
  }

  @override
  String get deleteTaskConfirmDetail => 'Subtasks are deleted too.';

  @override
  String get taskDeleted => 'Task deleted.';

  @override
  String get taskGone => 'This task no longer exists.';

  @override
  String get taskLockedNotice =>
      'This task is locked. You can tick it off and comment on it.';

  @override
  String get taskRecurring => 'Repeats';

  @override
  String get taskReminderLabel => 'Reminder';

  @override
  String get taskReminderNone => 'None';

  @override
  String taskReminderLead(String lead) {
    String _temp0 = intl.Intl.selectLogic(lead, {
      'atDue': 'When it is due',
      'min15': '15 minutes before',
      'hour1': '1 hour before',
      'day1': '1 day before',
      'day2': '2 days before',
      'week1': '1 week before',
      'week2': '2 weeks before',
      'other': 'Before',
    });
    return '$_temp0';
  }

  @override
  String get taskReminderOwnMoment => 'Custom time';

  @override
  String get taskReminderOwnMomentChoose => 'Custom time …';

  @override
  String taskReminderWithMoment(String choice, String moment) {
    return '$choice · $moment';
  }

  @override
  String get taskReminderLoading => 'Loading …';

  @override
  String get taskReminderUnknown => 'Not known without a connection';

  @override
  String get taskReminderNeedsDueDate => 'A reminder needs a due date.';

  @override
  String get taskReminderPast => 'The time has to be in the future.';

  @override
  String get taskReminderHintWaiting =>
      'This device will only remind you once the change has been sent.';

  @override
  String get taskReminderHintDeviceSilent =>
      'Reminders are turned off or blocked on this device. You will not be notified here.';

  @override
  String get removeReminder => 'Remove reminder';

  @override
  String get taskMarkDone => 'Mark as done';

  @override
  String get taskReopen => 'Reopen';

  @override
  String get titleRequired => 'Enter a title.';

  @override
  String get priorityNone => 'None';

  @override
  String get priorityLow => 'Low';

  @override
  String get priorityMedium => 'Medium';

  @override
  String get priorityHigh => 'High';

  @override
  String get priorityUrgent => 'Urgent';

  @override
  String get statusInProgress => 'In progress';

  @override
  String get categoryHousehold => 'Household';

  @override
  String get categorySchool => 'School';

  @override
  String get categoryShopping => 'Shopping';

  @override
  String get categoryRepair => 'Repair';

  @override
  String get categoryHealth => 'Health';

  @override
  String get categoryFinance => 'Finance';

  @override
  String get categoryLeisure => 'Leisure';

  @override
  String get categoryMisc => 'Miscellaneous';

  @override
  String get today => 'Today';

  @override
  String get tomorrow => 'Tomorrow';

  @override
  String get yesterday => 'Yesterday';

  @override
  String subtaskProgress(int done, int total) {
    return '$done/$total';
  }

  @override
  String get accountTitle => 'Account';

  @override
  String get signOut => 'Sign out';

  @override
  String get signOutConfirmTitle => 'Sign out?';

  @override
  String get signOutConfirmBody =>
      'The data on this device is removed. Everything stays on the server.';

  @override
  String signOutPendingWarning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes have not been sent yet and will be lost.',
      one: '1 change has not been sent yet and will be lost.',
    );
    return '$_temp0';
  }

  @override
  String get openInBrowserTitle => 'Open in browser';

  @override
  String get openInBrowserHint =>
      'Only in the web app: its overview and the administration of the server.';

  @override
  String get moduleDashboard => 'Overview';

  @override
  String get moduleCalendar => 'Calendar';

  @override
  String get moduleMeals => 'Meals';

  @override
  String get moduleRecipes => 'Recipes';

  @override
  String get modulePantry => 'Pantry';

  @override
  String get moduleNotes => 'Notes';

  @override
  String get moduleDocuments => 'Documents';

  @override
  String get moduleInventory => 'Inventory';

  @override
  String get moduleBudget => 'Budget';

  @override
  String get moduleContacts => 'Contacts';

  @override
  String get moduleBirthdays => 'Birthdays';

  @override
  String get moduleHousekeeping => 'Housekeeping';

  @override
  String get moduleWaste => 'Waste collection';

  @override
  String get moduleRewards => 'Rewards';

  @override
  String get moduleHealth => 'Health';

  @override
  String get moduleSchedule => 'Schedule';

  @override
  String get moduleSettings => 'Settings';

  @override
  String get aboutTitle => 'About';

  @override
  String get aboutUnofficial =>
      'Unofficial app for Yuvomi. It is not part of the Yuvomi project and only talks to your own server.';

  @override
  String get licenses => 'Licences';

  @override
  String get statusOpen => 'Open';

  @override
  String get statusDone => 'Done';

  @override
  String get reminderGeneric => 'Reminder';

  @override
  String get reminderLabelSubscriptions => 'Subscriptions';

  @override
  String get reminderLabelCycle => 'Cycle';

  @override
  String get reminderLabelPrevention => 'Prevention';

  @override
  String get reminderLabelFasting => 'Fasting';

  @override
  String get reminderCycleLogNudge => 'Remind me daily to log';

  @override
  String reminderCycleNextPeriod(String date) {
    return 'Next period – $date';
  }

  @override
  String reminderCyclePartner(String name, String date) {
    return '$name\'s period is predicted to start on $date.';
  }

  @override
  String reminderCyclePartnerNeutral(String date) {
    return 'Partner reminder: period – $date';
  }

  @override
  String get reminderFastingGoal => 'Goal reached';

  @override
  String get reminderFastingNext => 'Ready for your next fast';

  @override
  String reminderPreventionFor(String title, String name) {
    return '$title – $name';
  }

  @override
  String reminderMoveWaited(String item, String target, String back) {
    return '\"$item\" was not moved to \"$target\": syncing for \"$back\" has been off for over a week. The item will show up on \"$back\" again once that list is switched on.';
  }

  @override
  String reminderMoveRefused(String item, String back, String target) {
    return '\"$item\" is back on \"$back\": the server did not accept it in \"$target\".';
  }

  @override
  String get reminderActionDone => 'Done';

  @override
  String get reminderActionLater => 'Later';

  @override
  String get reminderChannelHousehold => 'Household';

  @override
  String get reminderChannelTasksDescription => 'Reminders for tasks';

  @override
  String get reminderChannelCalendarDescription =>
      'Reminders for events and birthdays';

  @override
  String get reminderChannelHouseholdDescription =>
      'Waste collection, inventory, pantry, documents, subscriptions, schedule and notices of the shopping list';

  @override
  String get reminderChannelHealthDescription =>
      'Cycle, prevention and fasting. These reminders do not appear on the lock screen, only after unlocking.';

  @override
  String get remindersTitle => 'Reminders';

  @override
  String get remindersSwitch => 'Reminders on this device';

  @override
  String get remindersSwitchDetail =>
      'Whatever becomes due in Yuvomi appears as a notification, also without a connection and with the app closed. When you are reminded is set where it belongs, such as at the task or the appointment.';

  @override
  String get remindersStateActive => 'On';

  @override
  String get remindersStateOff => 'Turned off on this device';

  @override
  String get remindersStateBlocked =>
      'Notifications are blocked for the app. Allow them in the system settings.';

  @override
  String get remindersStateInexact =>
      'On, but the system does not allow the app exact timing. Reminders may arrive late.';

  @override
  String get remindersStateNoAccess =>
      'Your account has no access to reminders on the server.';

  @override
  String get remindersOpenSettings => 'Open system settings';

  @override
  String get remindersHintDuplicates =>
      'If you have also set up web push, ntfy, Gotify or email in Yuvomi, a reminder arrives twice.';

  @override
  String get remindersHintBattery =>
      'Some devices delay notifications to save battery. If that happens, exclude the app from battery optimisation in the battery settings.';

  @override
  String get reminderPermissionTitle => 'Reminders as notifications';

  @override
  String get reminderPermissionBody =>
      'The app can remind you of tasks, events and other things from Yuvomi: on time, also without a connection and with the app closed. For that it needs permission to show notifications.';

  @override
  String get reminderPermissionSkip => 'Not now';

  @override
  String get eventAllDay => 'All day';

  @override
  String eventTimeRange(String from, String to) {
    return '$from – $to';
  }

  @override
  String eventTimeFrom(String time) {
    return 'from $time';
  }

  @override
  String eventTimeUntil(String time) {
    return 'until $time';
  }

  @override
  String eventBirthdayTurns(String name, int age) {
    return '$name turns $age';
  }

  @override
  String eventBirthdayOf(String name) {
    return '$name\'s birthday';
  }

  @override
  String eventNameDayOf(String name) {
    return '$name\'s name day';
  }

  @override
  String get retry => 'Try again';

  @override
  String get calendarViewMonth => 'Month';

  @override
  String get calendarViewList => 'List';

  @override
  String get calendarDayEmpty => 'Nothing on this day.';

  @override
  String calendarDayEvents(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appointments',
      one: '1 appointment',
      zero: 'no appointments',
    );
    return '$_temp0';
  }

  @override
  String get calendarListEmpty => 'No upcoming appointments';

  @override
  String get calendarListEmptyDescription =>
      'The appointments of the household appear here as soon as there are any.';

  @override
  String calendarListEnd(String date) {
    return 'The list runs until $date. The month view shows later appointments.';
  }

  @override
  String get calendarMonthOffline =>
      'This month cannot be loaded without a connection.';

  @override
  String get calendarMonthFailed => 'This month could not be loaded.';

  @override
  String get eventScreenTitle => 'Appointment';

  @override
  String get eventCancelled => 'Cancelled';

  @override
  String get eventRepeats => 'Repeats';

  @override
  String get eventPrivate => 'Private: only you can see this appointment.';

  @override
  String get eventAssigneesOnly =>
      'Only the people assigned can see this appointment.';

  @override
  String get eventAttachment => 'Attachment';

  @override
  String get eventAttachmentHint => 'It can be opened in the web app.';

  @override
  String get eventLocationOpen => 'Open in a maps app';

  @override
  String get eventNoMapsApp => 'No maps app found.';

  @override
  String get eventGoneTitle => 'This appointment no longer exists';

  @override
  String get eventGoneBody => 'It was deleted or moved.';

  @override
  String get todayEvents => 'Appointments';

  @override
  String get todayNotes => 'Also today';

  @override
  String get todayEmptyTitle => 'Nothing on today';

  @override
  String get todayEmptyBody => 'No appointments and no tasks due.';

  @override
  String get todayEmptyMine => 'Nothing is assigned to you today.';

  @override
  String get todayPickupToday => 'Collected today';

  @override
  String get todayPickupTomorrow => 'Collected tomorrow. Put it out today.';

  @override
  String get todayShift => 'Your shift today';

  @override
  String todayShiftUntilTomorrow(String start, String end) {
    return '$start – tomorrow $end';
  }

  @override
  String todayShoppingOpen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items to buy',
      one: '1 item to buy',
    );
    return '$_temp0';
  }

  @override
  String todayShoppingLists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'on $count shopping lists',
      one: 'on one shopping list',
    );
    return '$_temp0';
  }

  @override
  String get eventNew => 'New appointment';

  @override
  String get eventEdit => 'Edit appointment';

  @override
  String get eventEditAction => 'Edit';

  @override
  String get eventTitleLabel => 'Title';

  @override
  String get eventStartLabel => 'Starts';

  @override
  String get eventEndLabel => 'Ends';

  @override
  String get eventFirstDayLabel => 'First day';

  @override
  String get eventLastDayLabel => 'Last day';

  @override
  String get eventNoEnd => 'No end';

  @override
  String get eventSameDay => 'This day only';

  @override
  String get eventRemoveEnd => 'Remove end';

  @override
  String get eventEndBeforeStart => 'The end is before the start.';

  @override
  String get eventTimesOfDevice =>
      'Times are those of this device. The household keeps another time zone.';

  @override
  String get eventRepeatLabel => 'Repeats';

  @override
  String get eventRepeatEndsBeforeStart => 'The series ends before it starts.';

  @override
  String get eventDayFixed =>
      'Change the day of this series in the web app. The time can be changed here.';

  @override
  String get eventLocationLabel => 'Place';

  @override
  String get eventDescriptionLabel => 'Description';

  @override
  String get eventAssigneesLabel => 'Assigned to';

  @override
  String eventPersonGone(String name) {
    return '$name is no longer part of the household and was taken off.';
  }

  @override
  String eventPersonUnknown(int id) {
    return 'Person $id';
  }

  @override
  String get eventVisibilityLabel => 'Visible to';

  @override
  String eventVisibility(String visibility) {
    String _temp0 = intl.Intl.selectLogic(visibility, {
      'all': 'Everyone',
      'assignees': 'Assignees only',
      'private': 'Only me',
      'other': 'Everyone',
    });
    return '$_temp0';
  }

  @override
  String get eventCalendarLabel => 'Calendar';

  @override
  String get eventRemindersLabel => 'Reminders';

  @override
  String get eventReminderAdd => 'Add reminder';

  @override
  String eventReminderLead(String lead) {
    String _temp0 = intl.Intl.selectLogic(lead, {
      'atDue': 'At the start',
      'min15': '15 minutes before',
      'hour1': '1 hour before',
      'day1': '1 day before',
      'day2': '2 days before',
      'week1': '1 week before',
      'week2': '2 weeks before',
      'other': 'Before',
    });
    return '$_temp0';
  }

  @override
  String get eventRemindersUnreadable =>
      'The reminders cannot be loaded right now. They can be changed with a connection.';

  @override
  String get eventRemindersFull =>
      'An appointment takes no more than five reminders.';

  @override
  String get eventRemindersSeriesHint =>
      'A series only reminds before its first appointment. A single appointment of the series can have a reminder of its own.';

  @override
  String get eventRemindersInheritedHint =>
      'The reminder of the series belongs to its first appointment. What you set here only applies to this appointment.';

  @override
  String get eventReminderSameAsSeries =>
      'The server does not remind of a single appointment that has the same reminders as its series. Choose another lead time.';

  @override
  String get eventReminderAfterStart =>
      'A single appointment of a series can only be reminded of up to its start.';

  @override
  String eventWriteFailure(String failure) {
    String _temp0 = intl.Intl.selectLogic(failure, {
      'offline': 'No connection to the server. Saving needs a connection; what you entered stays.',
      'unanswered': 'It is not known whether this was saved: the server did not answer. Look at the calendar before you try again.',
      'temporary':
          'The server could not save right now. Try again in a moment.',
      'rateLimited': 'Too many requests in a short time. Try again shortly.',
      'readOnly': 'The calendar is read-only for this account.',
      'notOwner':
          'You can only change appointments you created or are assigned to.',
      'noAccess': 'This account no longer has access to the calendar.',
      'forbidden': 'The server does not allow this account to do that.',
      'gone': 'This appointment no longer exists.',
      'stale': 'The series was changed in the meantime. The calendar shows how it is now.',
      'endBeforeStart': 'The end is before the start.',
      'repeatEmpty': 'This repetition comes to no appointment.',
      'calendarGone': 'This calendar no longer exists.',
      'attachmentUploadRefused':
          'Only members who may edit documents can add an attachment.',
      'attachmentChangeRefused': 'You can\'t change this attachment: the document is private, or you don\'t have access to documents.',
      'attachmentTooLarge': 'The attachment is too large.',
      'attachmentUnreadable': 'The attachment could not be read.',
      'seriesChanged':
          'The series was just changed elsewhere. Please save again.',
      'storageChanged':
          'The document storage was just changed. Please save again.',
      'other': 'The server did not accept what was entered.',
    });
    return '$_temp0';
  }

  @override
  String eventDeleteFailure(String failure) {
    String _temp0 = intl.Intl.selectLogic(failure, {
      'offline': 'No connection to the server. Deleting needs a connection.',
      'unanswered': 'It is not known whether this was deleted: the server did not answer. The calendar will show it once it is read again.',
      'temporary':
          'The server could not delete right now. Try again in a moment.',
      'rateLimited': 'Too many requests in a short time. Try again shortly.',
      'readOnly': 'The calendar is read-only for this account.',
      'notOwner':
          'You can only delete appointments you created or are assigned to.',
      'noAccess': 'This account no longer has access to the calendar.',
      'stale': 'The series was changed in the meantime. The calendar shows how it is now.',
      'foreignOccurrence': 'This changed appointment belongs to a series in a synced calendar and cannot be deleted on its own here. Delete it in the calendar it comes from.',
      'other': 'The server did not accept the deletion.',
    });
    return '$_temp0';
  }

  @override
  String get eventSavedRemindersMissing =>
      'The appointment is saved, its reminders are not yet. “Save” tries again.';

  @override
  String get eventRemindersRefused =>
      'The appointment is saved. The server did not take the reminders.';

  @override
  String get eventSavedCalendarLater =>
      'Saved. The calendar follows with the next sync.';

  @override
  String get eventDeleted => 'Appointment deleted';

  @override
  String get eventDiscardTitle => 'Discard what you entered?';

  @override
  String get eventDiscardConfirm => 'Discard';

  @override
  String eventCutLooseTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changed appointments leave the series',
      one: 'One changed appointment leaves the series',
    );
    return '$_temp0';
  }

  @override
  String eventCutLooseBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'They no longer fit the new days of the series and stay as appointments of their own on their day.',
      one: 'It no longer fits the new days of the series and stays as an appointment of its own on its day.',
    );
    return '$_temp0';
  }

  @override
  String get eventCutLooseConfirm => 'Change series';

  @override
  String get eventScopeEditTitle => 'What should be changed?';

  @override
  String get eventScopeDeleteTitle => 'What should be deleted?';

  @override
  String eventScope(String scope) {
    String _temp0 = intl.Intl.selectLogic(scope, {
      'thisOnly': 'Only this appointment',
      'following': 'This and all following',
      'all': 'All appointments of the series',
      'other': 'This appointment',
    });
    return '$_temp0';
  }

  @override
  String eventDeleteConfirm(String title) {
    return 'Delete “$title”?';
  }

  @override
  String eventDeleteConfirmDetail(String scope) {
    String _temp0 = intl.Intl.selectLogic(scope, {
      'thisOnly': 'Only this appointment of the series is deleted.',
      'following':
          'This and all following appointments of the series are deleted.',
      'all': 'The whole series is deleted.',
      'other': 'The appointment is deleted for the whole household.',
    });
    return '$_temp0';
  }

  @override
  String eventLock(String lock) {
    String _temp0 = intl.Intl.selectLogic(lock, {
      'birthday': 'Birthdays and name days are kept under “Birthdays” and changed there.',
      'readOnly': 'The calendar is read-only for this account.',
      'notOwner':
          'You can only change appointments you created or are assigned to.',
      'other': 'This appointment cannot be changed here.',
    });
    return '$_temp0';
  }

  @override
  String get eventEditInWeb => 'Edit in the web app';

  @override
  String get eventChangedElsewhere =>
      'This appointment no longer exists like this. It was deleted or its series was changed.';

  @override
  String get eventFormLoading => 'Loading appointment …';

  @override
  String rewardPoints(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count points',
      one: '1 point',
    );
    return '$_temp0';
  }

  @override
  String get moreAreasTitle => 'Areas';

  @override
  String get rewardsTabOverview => 'Overview';

  @override
  String get rewardsTabCatalog => 'Rewards';

  @override
  String get rewardsTabHistory => 'History';

  @override
  String get rewardsOpenInWeb => 'Open in the web app';

  @override
  String get rewardsNotLoadedTitle => 'Not loaded yet';

  @override
  String get rewardsNotLoadedBody =>
      'The rewards could not be loaded yet. They appear here as soon as there is a connection.';

  @override
  String get rewardsReadFailed =>
      'The rewards could not be loaded. You see what was loaded last.';

  @override
  String get rewardsReadOnlyNotice =>
      'This account may only read the rewards. Redeeming and taking back are not possible here.';

  @override
  String get rewardsUnsettledNotice =>
      'It is still open whether your last request arrived. Until that is known, nothing else can be redeemed or taken back.';

  @override
  String get rewardsUnsettledCheck => 'Check now';

  @override
  String get rewardsYourPoints => 'Your points';

  @override
  String rewardsGoalNext(String name) {
    return 'Next goal: $name';
  }

  @override
  String rewardsGoalMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count points to go',
      one: '1 point to go',
    );
    return '$_temp0';
  }

  @override
  String get rewardsGoalReached =>
      'Your points are enough for every reward. You can redeem now.';

  @override
  String get rewardsNotParticipating =>
      'You do not take part in the points system. An admin sets who takes part.';

  @override
  String get rewardsNobodyTitle => 'Nobody collects points yet';

  @override
  String get rewardsNobodyBody =>
      'An admin sets who takes part in the points system.';

  @override
  String get rewardsOthersTitle => 'Points of the others';

  @override
  String get rewardsOpenRequestsTitle => 'Open requests';

  @override
  String rewardsDecidedRequestsTitle(int count) {
    return 'Decided requests ($count)';
  }

  @override
  String rewardsHouseholdPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requests are open in the household',
      one: '1 request is open in the household',
    );
    return '$_temp0';
  }

  @override
  String get rewardsHouseholdPendingHint => 'Tap to fulfil or reject them.';

  @override
  String get rewardDecideTitle => 'Decide requests';

  @override
  String get rewardDecideNone =>
      'No request is open in the household right now.';

  @override
  String get rewardDecideFulfill => 'Fulfil';

  @override
  String get rewardDecideReject => 'Reject';

  @override
  String rewardDecideBalance(int points) {
    String _temp0 = intl.Intl.pluralLogic(
      points,
      locale: localeName,
      other: '$points points',
      one: '1 point',
    );
    return 'Afterwards $_temp0';
  }

  @override
  String rewardDecideFulfilled(String reward, String person) {
    return '“$reward” fulfilled for $person.';
  }

  @override
  String rewardDecideRejected(String reward, String person) {
    return '“$reward” rejected for $person.';
  }

  @override
  String rewardDecideSoldOut(String reward) {
    return '“$reward” is sold out: the server rejected the request and the points are back.';
  }

  @override
  String get rewardDecideAlready => 'The request had already been decided.';

  @override
  String get rewardDecideGone => 'The request no longer exists.';

  @override
  String get rewardDecideNeedsAdmin =>
      'To decide, sign in to the administration first (More → Administration).';

  @override
  String get rewardDecideAccept => 'Accept';

  @override
  String rewardDecideMoneyBalance(String amount) {
    return 'Pocket money now: $amount';
  }

  @override
  String rewardDecideMoneyFulfilled(String kind, String amount, String person) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'withdrawal': 'Withdrawal',
      'other': 'Deposit',
    });
    return '$_temp0 of $amount for $person accepted.';
  }

  @override
  String rewardDecideMoneyRejected(String kind, String amount, String person) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'withdrawal': 'Withdrawal',
      'other': 'Deposit',
    });
    return '$_temp0 of $amount for $person rejected.';
  }

  @override
  String get rewardDecideNotCovered =>
      'The balance no longer covers this withdrawal. The request stays open.';

  @override
  String get rewardDecideTooLarge =>
      'The balance would become too large. The request stays open.';

  @override
  String get rewardDecideDeactivated =>
      'This account is deactivated and only paid out. The request was withdrawn.';

  @override
  String get rewardDecideUndone =>
      'The decision is taken back, the request is open again.';

  @override
  String get rewardDecideUndoExpired =>
      'A decision can only be taken back within 10 minutes.';

  @override
  String get rewardDecideUndoNotAllowed => 'Only who decided can take it back.';

  @override
  String get rewardDecideUndoNotCovered =>
      'The balance no longer allows taking it back.';

  @override
  String get rewardDecideUndoOpen => 'The request is open again already.';

  @override
  String get rewardBonusTitle => 'Give bonus';

  @override
  String get rewardBonusMember => 'Member';

  @override
  String get rewardBonusKindCredit => 'Credit';

  @override
  String get rewardBonusKindDebit => 'Deduction';

  @override
  String get rewardBonusPoints => 'Points';

  @override
  String get rewardBonusPointsRange => '1 to 1,000,000 points';

  @override
  String rewardBonusAfter(String points) {
    return 'Afterwards $points';
  }

  @override
  String get rewardBonusReason => 'Reason (optional)';

  @override
  String get rewardBonusReasonHint => 'e.g. helped a lot';

  @override
  String get rewardBonusCredit => 'Credit';

  @override
  String get rewardBonusDebit => 'Deduct';

  @override
  String rewardBonusCredited(String points, String person) {
    return '$points credited to $person.';
  }

  @override
  String rewardBonusDebited(String points, String person) {
    return '$points deducted from $person.';
  }

  @override
  String rewardBonusNotParticipating(String person) {
    return '$person does not take part in the rewards; nothing was booked.';
  }

  @override
  String get rewardBonusNeedsAdmin =>
      'To book points, sign in to the administration first (More → Administration).';

  @override
  String get rewardAdminTitle => 'Manage rewards';

  @override
  String get rewardAdminAdd => 'Add reward';

  @override
  String get rewardAdminEditTitle => 'Edit reward';

  @override
  String get rewardAdminNone => 'No rewards yet. Add the first one.';

  @override
  String get rewardAdminHidden => 'Hidden';

  @override
  String get rewardAdminUnlimited => 'unlimited';

  @override
  String rewardAdminUnits(int quantity, int remaining) {
    return '$quantity units, $remaining left';
  }

  @override
  String get rewardAdminIcon => 'Symbol';

  @override
  String get rewardAdminIconTooLong => 'One symbol only';

  @override
  String get rewardAdminName => 'Name';

  @override
  String get rewardAdminNameHint => 'e.g. Movie night';

  @override
  String get rewardAdminNameMissing => 'Please enter a name.';

  @override
  String get rewardAdminCost => 'Cost (points)';

  @override
  String get rewardAdminCostRange =>
      'Please enter a cost from 1 to 1,000,000 points.';

  @override
  String get rewardAdminQuantity => 'Quantity';

  @override
  String get rewardAdminQuantityHint =>
      'Leave empty for unlimited. The number applies to the whole household.';

  @override
  String get rewardAdminQuantityRange =>
      'Please enter a quantity from 1 to 1,000,000 or leave the field empty.';

  @override
  String get rewardAdminDescription => 'Description';

  @override
  String get rewardAdminDescriptionHint => 'Optional details';

  @override
  String get rewardAdminActive => 'Visible in the catalog';

  @override
  String get rewardAdminActiveHint => 'Nobody can request a hidden reward.';

  @override
  String rewardAdminDeleteTitle(String reward) {
    return 'Really delete “$reward”?';
  }

  @override
  String get rewardAdminDeleteBody =>
      'The reward leaves the catalog and can no longer be requested. Open requests can still be decided; fulfilled ones and the history stay as they are.';

  @override
  String rewardAdminDeleted(String reward) {
    return '“$reward” deleted.';
  }

  @override
  String rewardAdminSaved(String reward) {
    return '“$reward” saved.';
  }

  @override
  String rewardAdminCreated(String reward) {
    return '“$reward” added.';
  }

  @override
  String get rewardAdminGone => 'The reward no longer exists.';

  @override
  String get rewardAdminNeedsAdmin =>
      'To manage rewards, sign in to the administration first (More → Administration).';

  @override
  String get rewardSetupTitle => 'Set up rewards';

  @override
  String get rewardSetupMembers => 'Participants';

  @override
  String get rewardSetupMembersHint =>
      'Choose who can collect points. Only enabled members appear in the overview.';

  @override
  String get rewardSetupPoints => 'Points';

  @override
  String get rewardSetupApproval => 'Parents must approve';

  @override
  String get rewardSetupApprovalHint =>
      'Redemptions have to be confirmed by an administrator. When off, they are granted at once.';

  @override
  String get rewardSetupLateDecay => 'Points decay when late';

  @override
  String get rewardSetupLateDecayHint =>
      'One point less per overdue calendar day, at least 1 point remains. A changed due date counts from when the task is ticked off.';

  @override
  String get rewardSetupDefaultPoints => 'Points for new tasks';

  @override
  String get rewardSetupDefaultPointsHint =>
      'New tasks start with this many points; each task can override it. 0 = no default, the points field stays empty.';

  @override
  String get rewardSetupPointsRange =>
      'Please enter a whole number from 0 to 10,000.';

  @override
  String get rewardSetupSaved => 'Reward setting saved.';

  @override
  String get rewardSetupPointsSaved => 'Default points saved.';

  @override
  String rewardSetupRebaseTitle(int count, int from, int to) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks',
      one: '1 task',
    );
    return 'Move $_temp0 from $from to $to points?';
  }

  @override
  String get rewardSetupRebaseBody =>
      'Affects tasks still on the old default. Tasks with their own points and tasks already done stay as they are.';

  @override
  String get rewardSetupRebaseConfirm => 'Move tasks';

  @override
  String rewardSetupRebased(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks updated.',
      one: '1 task updated.',
    );
    return '$_temp0';
  }

  @override
  String get rewardSetupNeedsAdmin =>
      'To set up rewards, sign in to the administration first (More → Administration).';

  @override
  String get moneyAdminTitle => 'Manage pocket money';

  @override
  String get moneyAdminNone =>
      'Nobody has a pocket money account yet. Open one for a child to keep their pocket money here.';

  @override
  String get moneyAdminNoPlan => 'No plan';

  @override
  String get moneyAdminFormer => 'Former';

  @override
  String get moneyAdminOpen => 'Open account';

  @override
  String get moneyAdminOpenTitle => 'Open an account for';

  @override
  String moneyAdminOpened(String name) {
    return 'Account for $name opened.';
  }

  @override
  String get moneyAdminClose => 'Close account';

  @override
  String moneyAdminCloseTitle(String name) {
    return 'Close the account of $name?';
  }

  @override
  String get moneyAdminCloseBody =>
      'The history is kept. An account opened again starts in the currency the household uses then.';

  @override
  String moneyAdminClosed(String name) {
    return 'Account of $name closed.';
  }

  @override
  String get moneyAdminNotEmpty =>
      'The account can only be closed when no balance, no plan and no open request is left on it.';

  @override
  String get moneyAdminBook => 'Book';

  @override
  String moneyAdminBookTitle(String name) {
    return 'Book · $name';
  }

  @override
  String moneyAdminBalance(String amount) {
    return 'Pocket money now: $amount';
  }

  @override
  String get moneyAdminCredit => 'Credit';

  @override
  String get moneyAdminDebit => 'Deduct';

  @override
  String moneyAdminAfter(String amount) {
    return 'Afterwards $amount';
  }

  @override
  String get moneyAdminAmountInvalid =>
      'Please enter an amount above zero, with no more decimal places than the currency has.';

  @override
  String get moneyAdminReason => 'Reason (optional)';

  @override
  String moneyAdminCredited(String amount, String name, String balance) {
    return '$amount credited to $name, now $balance.';
  }

  @override
  String moneyAdminDebited(String amount, String name, String balance) {
    return '$amount deducted from $name, now $balance.';
  }

  @override
  String get moneyAdminFormerOnly => 'Former members are only paid out.';

  @override
  String get moneyAdminNeedsAdmin =>
      'To manage pocket money, sign in to the administration first (More → Administration).';

  @override
  String get moneyPlanButton => 'Credit by plan';

  @override
  String moneyPlanTitle(String name) {
    return 'Credit by plan · $name';
  }

  @override
  String get moneyPlanRhythmWeekly => 'Weekly';

  @override
  String get moneyPlanRhythmMonthly => 'Monthly';

  @override
  String get moneyPlanWeekday => 'Weekday';

  @override
  String get moneyPlanMonthDay => 'Day of the month';

  @override
  String get moneyPlanMonthDayHint =>
      'In shorter months the credit comes on the last day.';

  @override
  String get moneyPlanPause => 'Pause the plan';

  @override
  String get moneyPlanEnd => 'End plan';

  @override
  String moneyPlanEndTitle(String name) {
    return 'End the plan for $name?';
  }

  @override
  String get moneyPlanEndBody => 'Balance and history are kept.';

  @override
  String moneyPlanSaved(String name) {
    return 'Plan for $name saved.';
  }

  @override
  String moneyPlanEnded(String name) {
    return 'Plan for $name ended.';
  }

  @override
  String get moneyAccountGone => 'This account no longer exists.';

  @override
  String get moneyAdminBalanceLabel => 'Balance';

  @override
  String rewardRequestState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'open': 'open',
      'fulfilled': 'redeemed',
      'rejected': 'rejected',
      'rejectedSoldOut': 'rejected: sold out',
      'cancelled': 'taken back',
      'other': 'state unknown',
    });
    return '$_temp0';
  }

  @override
  String get rewardRequestWaiting => 'Waiting for an admin to approve.';

  @override
  String get rewardRequestPointsBack => 'The points are back.';

  @override
  String rewardRequestedOn(String when) {
    return 'requested $when';
  }

  @override
  String get rewardWithdraw => 'Take back';

  @override
  String get rewardWithdrawn => 'Request taken back. The points are back.';

  @override
  String get rewardWithdrawUndone => 'The request is open again.';

  @override
  String get rewardWithdrawUndoLost =>
      'The undo did not arrive. The request stays withdrawn.';

  @override
  String get rewardWithdrawLost => 'Taking it back did not arrive. Try again.';

  @override
  String get rewardWithdrawUnanswered =>
      'It is not known whether taking it back arrived. The app checks as soon as there is a connection.';

  @override
  String get rewardRedeem => 'Redeem';

  @override
  String rewardMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count points missing',
      one: '1 point missing',
    );
    return '$_temp0';
  }

  @override
  String get rewardSoldOut => 'Sold out';

  @override
  String rewardRemaining(int count) {
    return '$count left';
  }

  @override
  String get rewardsCatalogEmptyTitle => 'No rewards yet';

  @override
  String get rewardsCatalogEmptyBody =>
      'An admin creates rewards under “Manage rewards”.';

  @override
  String rewardRedeemTitle(String name) {
    return 'Redeem “$name”?';
  }

  @override
  String get rewardRedeemCost => 'Price';

  @override
  String get rewardRedeemBalanceAfter => 'Points afterwards';

  @override
  String get rewardRedeemNoteLabel => 'Note (if you like)';

  @override
  String get rewardRedeemNeedsApproval =>
      'An admin has to approve. The points are taken at once and come back if the request is rejected.';

  @override
  String get rewardRedeemAtOnce => 'The reward is redeemed at once.';

  @override
  String get rewardRedeemRetry => 'Try again';

  @override
  String get rewardRedeemSending => 'Sending …';

  @override
  String get rewardRedeemedPending =>
      'Request made. An admin still has to approve.';

  @override
  String get rewardRedeemedAtOnce => 'Redeemed.';

  @override
  String get rewardRedeemUnanswered =>
      'It is not known whether the request arrived. You can try again: it is made once at most, and the points are taken once at most.';

  @override
  String get rewardRedeemRefused => 'Redeeming was not accepted.';

  @override
  String get rewardRedeemHeld =>
      'Your last request is still open. Until that is known, nothing else can be redeemed.';

  @override
  String rewardFailure(String failure) {
    String _temp0 = intl.Intl.selectLogic(failure, {
      'offline': 'This needs a connection. Nothing was changed.',
      'unanswered':
          'The server did not answer. It is not known whether it arrived.',
      'temporary': 'The server cannot right now. Try again in a moment.',
      'rateLimited': 'Too many requests. It will work again in a moment.',
      'signedOut': 'This device was signed out.',
      'readOnly': 'This account may only read the rewards.',
      'noAccess': 'This account no longer has access to the rewards.',
      'forbidden': 'This account is not allowed to do that.',
      'tooFewPoints': 'The points are no longer enough.',
      'soldOut': 'This reward is sold out by now.',
      'rewardGone': 'This reward no longer exists.',
      'notParticipating': 'You no longer take part in the points system.',
      'alreadyDecided': 'The request has been decided in the meantime.',
      'requestGone': 'This request no longer exists.',
      'undoExpired': 'Undo only works within the first 10 minutes.',
      'other': 'The server did not accept that.',
    });
    return '$_temp0';
  }

  @override
  String get rewardsHistoryAll => 'All';

  @override
  String get rewardsHistoryEmpty => 'No entries yet';

  @override
  String get rewardsHistoryOlder => 'Older entries are in the web app.';

  @override
  String rewardEntryKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'taskDone': 'Task finished',
      'taskReopened': 'Task reopened',
      'bonus': 'Bonus',
      'adjustment': 'Correction',
      'redeemed': 'Reward redeemed',
      'pointsBack': 'Points back',
      'other': 'Entry',
    });
    return '$_temp0';
  }

  @override
  String rewardEntryReopened(String name) {
    return 'Reopened: $name';
  }

  @override
  String rewardEntryPointsBack(String name) {
    return 'Points back: $name';
  }

  @override
  String rewardEntryLate(int full, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'instead of $full, $days days late',
      one: 'instead of $full, 1 day late',
    );
    return '$_temp0';
  }

  @override
  String get taskPointsLabel => 'Points';

  @override
  String taskPointsTooMany(int max) {
    return 'At most $max points are possible.';
  }

  @override
  String get taskPointsDoneHint =>
      'Points that were already credited stay as they are.';

  @override
  String get moduleOffTitle => 'Switched off by the household';

  @override
  String get moduleOffBody =>
      'The household does not use this area. An admin can switch it on under “Areas of the household” in the administration.';

  @override
  String get showDoneTasks => 'Show done tasks';

  @override
  String get hideDoneTasks => 'Hide done tasks';

  @override
  String get areaNotLoadedBody =>
      'This area could not be loaded yet. It appears here as soon as there is a connection.';

  @override
  String get areaReadFailed =>
      'The area could not be loaded. You see the last state.';

  @override
  String get wasteNextTitle => 'Up next';

  @override
  String get wasteAllTitle => 'All collections';

  @override
  String get wasteEmptyTitle => 'No collections planned';

  @override
  String get wasteEmptyBody =>
      'You add kinds of waste and their schedules in the menu under “Kinds of waste and schedules”, and read in a calendar of your waste company under “Collection calendars”.';

  @override
  String wasteInDays(int days) {
    return 'in $days days';
  }

  @override
  String wasteMovedFrom(String day) {
    return 'moved from $day';
  }

  @override
  String wasteNextLine(String distance, String name) {
    return '$distance: $name';
  }

  @override
  String get scheduleMine => 'Mine';

  @override
  String get scheduleAll => 'Everyone';

  @override
  String get scheduleFree => 'Off';

  @override
  String get scheduleOverride => 'Exception';

  @override
  String scheduleForPerson(String name) {
    return 'For $name';
  }

  @override
  String get scheduleAddFor => 'Enter for someone';

  @override
  String get schedulePickPerson => 'For whom?';

  @override
  String get schedulePerson => 'Person';

  @override
  String get scheduleAdminNeedsAdmin =>
      'An admin with the administration signed in changes other people\'s days and patterns (More → Administration).';

  @override
  String get scheduleExtra => 'Extra shift';

  @override
  String get scheduleEmptyTitle => 'No shifts planned';

  @override
  String get scheduleEmptyBody =>
      'A pattern is created in the menu under “Patterns”.';

  @override
  String get scheduleAdd => 'Add entry';

  @override
  String get scheduleAddOverrideHint =>
      'A day or span that differs from the pattern, or is off.';

  @override
  String get scheduleAddExtraHint => 'Comes on top of what the day has anyway.';

  @override
  String get scheduleFrom => 'From';

  @override
  String get scheduleTo => 'To';

  @override
  String get scheduleDay => 'Day';

  @override
  String get scheduleShiftType => 'Shift type';

  @override
  String get scheduleNote => 'Note';

  @override
  String get scheduleExtraLead => 'Reminder';

  @override
  String get scheduleExtraLeadDefault => 'As for all shifts';

  @override
  String get scheduleNoTypes =>
      'The household has no shift type yet. Create one under “Shift types and extra fields” in the menu of the schedule.';

  @override
  String get scheduleFaultType => 'Choose a shift type.';

  @override
  String scheduleFaultSpan(int days) {
    return 'No more than $days days at once.';
  }

  @override
  String scheduleFillTitle(int count) {
    return 'Enter $count days?';
  }

  @override
  String get scheduleFillOverrideBody =>
      'Exceptions that already exist in this span are replaced, along with their notes.';

  @override
  String get scheduleFillExtraBody => 'Each of these days gets an extra shift.';

  @override
  String get scheduleFillConfirm => 'Enter';

  @override
  String get scheduleClear => 'Remove exception';

  @override
  String get scheduleClearTitle => 'Remove exception?';

  @override
  String get scheduleClearBody =>
      'After that the day follows the pattern again.';

  @override
  String scheduleClearSpanTitle(int count) {
    return 'Remove the exceptions of $count days?';
  }

  @override
  String get scheduleClearSpanBody =>
      'After that these days follow the pattern again.';

  @override
  String get scheduleClearConfirm => 'Remove';

  @override
  String get scheduleExtraDeleteTitle => 'Delete extra shift?';

  @override
  String scheduleBeyond(String day) {
    return 'Saved. The app shows the schedule up to $day.';
  }

  @override
  String get scheduleFailReadOnly => 'You may only read the schedule.';

  @override
  String get scheduleFailNoAccess =>
      'You no longer have access to the schedule.';

  @override
  String get scheduleFailTypeGone =>
      'This shift type no longer exists. The schedule is being reloaded.';

  @override
  String get scheduleFailExtraGone => 'This extra shift no longer exists.';

  @override
  String get scheduleFailReversed => 'To lies before From.';

  @override
  String get scheduleFailInvalid =>
      'The server does not accept this input. The schedule is being reloaded.';

  @override
  String get scheduleSetupTitle => 'Shift types and extra fields';

  @override
  String get scheduleTypesHeader => 'Shift types';

  @override
  String get scheduleFieldsHeader => 'Extra fields';

  @override
  String get scheduleTypeAdd => 'Add shift type';

  @override
  String get scheduleFieldAdd => 'Add extra field';

  @override
  String get scheduleTypesEmpty => 'No shift type yet.';

  @override
  String get scheduleFieldsEmpty =>
      'No extra field yet. An extra field asks for a detail at each shift of a shift type, such as the ward.';

  @override
  String scheduleOwnedBy(String name) {
    return 'by $name';
  }

  @override
  String get scheduleOwnedByOther => 'by somebody else';

  @override
  String get scheduleOrphaned => 'no owner';

  @override
  String get scheduleTypeNew => 'New shift type';

  @override
  String get scheduleTypeName => 'Name';

  @override
  String get scheduleTypeCode => 'Short code';

  @override
  String get scheduleTypeTimes => 'Fixed times';

  @override
  String get scheduleTypeStart => 'Start';

  @override
  String get scheduleTypeEnd => 'End';

  @override
  String get scheduleTypeColor => 'Colour';

  @override
  String get scheduleTypeFieldAttach => 'Attach extra field';

  @override
  String get scheduleTypeFieldOverlay => 'Show in the overview of the web app';

  @override
  String scheduleTypeFieldUp(String name) {
    return 'Move “$name” up';
  }

  @override
  String scheduleTypeFieldDown(String name) {
    return 'Move “$name” down';
  }

  @override
  String scheduleTypeFieldDetach(String name) {
    return 'Detach “$name”';
  }

  @override
  String get scheduleTypeNoFields =>
      'Extra fields are created on the page under “Extra fields”.';

  @override
  String get scheduleTypeMadeNoFields =>
      'The shift type is created, its extra fields are not yet. “Save” tries again.';

  @override
  String get scheduleFaultName => 'The name is missing.';

  @override
  String scheduleTypeDeleteTitle(String name) {
    return 'Delete shift type “$name”?';
  }

  @override
  String get scheduleTypeDeleteBody =>
      'It can no longer be chosen afterwards. As long as a pattern, an exception or an extra shift uses it, it cannot be deleted.';

  @override
  String get scheduleFieldNew => 'New extra field';

  @override
  String get scheduleFieldEdit => 'Extra field';

  @override
  String scheduleFieldDeleteTitle(String name) {
    return 'Delete extra field “$name”?';
  }

  @override
  String get scheduleFieldDeleteBody =>
      'It disappears from all shift types, and what shifts hold for it is deleted, for other members as well.';

  @override
  String get scheduleFailNotCreator => 'Only who created it can change it.';

  @override
  String get scheduleFailTypeInUse =>
      'The shift type is still in use: in a pattern, an exception or an extra shift.';

  @override
  String get scheduleFailFieldGone =>
      'This extra field no longer exists. The schedule is being reloaded.';

  @override
  String get schedulePatternsTitle => 'Patterns';

  @override
  String get schedulePatternsHint =>
      'A pattern repeats your shifts in a fixed cycle. The web app calls it “schedule plan”.';

  @override
  String get schedulePatternsEmpty => 'No pattern yet.';

  @override
  String schedulePatternsHintFor(String name) {
    return 'A pattern repeats the shifts of $name in a fixed cycle. The web app calls it “schedule plan”.';
  }

  @override
  String get schedulePatternAdd => 'Add pattern';

  @override
  String schedulePatternLine(int count, String day) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0 · starts $day';
  }

  @override
  String schedulePatternValidFromLine(String day) {
    return 'Valid from $day';
  }

  @override
  String schedulePatternValidUntilLine(String day) {
    return 'Valid until $day';
  }

  @override
  String schedulePatternValidSpanLine(String from, String until) {
    return 'Valid $from – $until';
  }

  @override
  String get schedulePatternInactive => 'Not active';

  @override
  String get schedulePatternWins => 'Takes precedence today';

  @override
  String schedulePatternHidden(String name) {
    return 'Hidden today by “$name”';
  }

  @override
  String get schedulePatternNoTypes =>
      'The days of a pattern need a shift type. Create one under “Shift types and extra fields”.';

  @override
  String get schedulePatternNew => 'New pattern';

  @override
  String get schedulePatternEdit => 'Pattern';

  @override
  String get schedulePatternAnchor => 'Cycle starts on';

  @override
  String get schedulePatternCycle => 'Cycle length in days';

  @override
  String get schedulePatternActive => 'Active';

  @override
  String get schedulePatternActiveHint =>
      'A pattern that is switched off stays saved and shows no days.';

  @override
  String get schedulePatternValidFrom => 'Valid from';

  @override
  String get schedulePatternValidUntil => 'Valid until';

  @override
  String get schedulePatternNoDay => 'No date';

  @override
  String schedulePatternClearDay(String label) {
    return 'Clear “$label”';
  }

  @override
  String get schedulePatternDays => 'Cycle days';

  @override
  String schedulePatternDaysHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'The cycle repeats every $count days from its start; days before it follow the same rhythm backwards.',
      one: 'The cycle repeats every day.',
    );
    return '$_temp0';
  }

  @override
  String schedulePatternDayHeader(int number, String day) {
    return 'Day $number · $day';
  }

  @override
  String get schedulePatternShiftAdd => 'Add shift';

  @override
  String schedulePatternShiftAddAt(int number) {
    return 'Add shift on day $number';
  }

  @override
  String schedulePatternShiftRemove(int number) {
    return 'Remove shift on day $number';
  }

  @override
  String schedulePatternDropped(int from, int to) {
    return 'Days $from to $to are dropped with their shifts when you save.';
  }

  @override
  String schedulePatternDroppedOne(int number) {
    return 'Day $number is dropped with its shifts when you save.';
  }

  @override
  String schedulePatternFaultCycle(int max) {
    return 'A cycle has 1 to $max days.';
  }

  @override
  String get schedulePatternFaultWindow =>
      '“Valid from” is after “Valid until”.';

  @override
  String schedulePatternFaultShifts(int max) {
    return 'A pattern holds at most $max shifts.';
  }

  @override
  String schedulePatternOverlapTitle(String name) {
    return 'Overlaps with “$name”';
  }

  @override
  String get schedulePatternOverlapBody =>
      'Both patterns would be active at the same time. The one with the later “Valid from” applies then, otherwise the newer one. The other stays saved but shows no days there.';

  @override
  String get schedulePatternOverlapConfirm => 'Save anyway';

  @override
  String get schedulePatternMadeNoDays =>
      'The pattern is created, its cycle days are not yet. “Save” tries again.';

  @override
  String schedulePatternDeleteTitle(String name) {
    return 'Delete pattern “$name”?';
  }

  @override
  String get schedulePatternDeleteBody =>
      'Its days disappear from the schedule. Exceptions and extra shifts stay.';

  @override
  String get schedulePatternGoneTitle => 'This pattern no longer exists.';

  @override
  String get scheduleFailPatternGone =>
      'This pattern no longer exists. The schedule is being reloaded.';

  @override
  String get scheduleFailCycleConflict =>
      'The server still holds shifts behind the end of the cycle. The schedule is being reloaded; try again afterwards.';

  @override
  String get notesSearch => 'Search notes';

  @override
  String get notesEmptyTitle => 'No notes yet';

  @override
  String get notesEmptyBody => 'Add the first one with “New note”.';

  @override
  String get notesNothingFound => 'Nothing found';

  @override
  String get noteNew => 'New note';

  @override
  String get noteEdit => 'Edit note';

  @override
  String get noteTitleLabel => 'Title';

  @override
  String get noteContentLabel => 'Text';

  @override
  String get noteContentHint => 'A line like “- [ ] milk” becomes a checkbox.';

  @override
  String get noteColorLabel => 'Colour';

  @override
  String get notePrivateLabel => 'Only for me';

  @override
  String get notePrivateHint => 'Others in the household do not see the note.';

  @override
  String get noteLockLabel => 'Lock editing';

  @override
  String get noteLockHint =>
      'Only you and administrators can change, pin or delete this note, ticking its checklist items included. Everyone else can still read it.';

  @override
  String get noteLinkNoApp => 'Nothing on this device can open this link.';

  @override
  String get notePrivate => 'Private';

  @override
  String get noteLocked => 'Locked';

  @override
  String get notePinned => 'Pinned';

  @override
  String get notePin => 'Pin';

  @override
  String get noteUnpin => 'Unpin';

  @override
  String get noteDeleteTitle => 'Delete note?';

  @override
  String get noteDeleteBody => 'This cannot be undone in the app.';

  @override
  String noteBy(String name) {
    return 'by $name';
  }

  @override
  String noteChangedOn(String date) {
    return 'Changed on $date';
  }

  @override
  String get noteContentMissing => 'The text is missing.';

  @override
  String get noteContentTooLong => 'The text may have at most 5000 characters.';

  @override
  String get noteTitleTooLong => 'The title may have at most 200 characters.';

  @override
  String get noteLockedHint =>
      'This note is locked. Only who wrote it can change it.';

  @override
  String get noteFailOffline => 'This needs a connection.';

  @override
  String get noteFailUnanswered =>
      'No answer came back. Whether the change arrived shows in a moment.';

  @override
  String get noteFailTemporary =>
      'The server cannot right now. Try again in a moment.';

  @override
  String get noteFailSignedOut => 'The sign-in has ended.';

  @override
  String get noteFailReadOnly => 'You may only read notes.';

  @override
  String get noteFailNoAccess => 'You no longer have access to the notes.';

  @override
  String get noteFailNotOwner => 'You may only change your own notes.';

  @override
  String get noteFailLocked => 'The note is locked.';

  @override
  String get noteFailGone => 'The note no longer exists.';

  @override
  String get noteFailChanged =>
      'The note was changed in the meantime. It is being loaded again.';

  @override
  String get noteFailInvalid => 'The server does not take the text like this.';

  @override
  String get noteFailRefused => 'The server refused the change.';

  @override
  String get noteFailNameTaken => 'A category with this name already exists.';

  @override
  String get noteFailCategoryGone => 'The category no longer exists.';

  @override
  String get noteFailCategoryMissing =>
      'One of the chosen categories no longer exists.';

  @override
  String get noteFailHouseholdRefused =>
      'You may not manage the household categories.';

  @override
  String get noteCategories => 'Categories';

  @override
  String get noteCategoriesFilter => 'Filter by categories';

  @override
  String get notesFilterCreator => 'Created by';

  @override
  String get noteCategoriesAssign => 'Assign categories';

  @override
  String get noteCategoriesEmpty => 'No categories yet.';

  @override
  String get noteCategoryHousehold => 'Household';

  @override
  String get noteCategoryPersonal => 'Personal';

  @override
  String get noteCategoryNew => 'New category';

  @override
  String get noteCategoryEdit => 'Edit category';

  @override
  String get noteCategoryName => 'Name';

  @override
  String get noteCategoryNameMissing => 'Enter a name.';

  @override
  String get noteCategoryScope => 'Category type';

  @override
  String get noteCategoryScopeHelp =>
      'Only you can see and manage personal categories. Notes in them stay visible to the whole household. Every household member can use household categories.';

  @override
  String get noteCategoriesPersonalHint =>
      'You can manage your personal categories here. Only you see them; notes in them are visible to the whole household. You can use household categories, but you may not manage them.';

  @override
  String get noteCategoriesManageHint =>
      'Tap to rename or delete. Drag the handle to reorder.';

  @override
  String get noteCategoryMove => 'Move';

  @override
  String get noteCategoryDeleteBody =>
      'This category is removed from every note and dashboard filter. The notes themselves stay unchanged.';

  @override
  String noteCategoryScoped(String name, String scope) {
    return '$name ($scope)';
  }

  @override
  String noteCategoryDeleteTitle(String name) {
    return 'Delete category “$name”?';
  }

  @override
  String get noteFormatBar => 'Text formatting';

  @override
  String get noteFormatBold => 'Bold';

  @override
  String get noteFormatItalic => 'Italic';

  @override
  String get noteFormatUnderline => 'Underline';

  @override
  String get noteFormatStrikethrough => 'Strikethrough';

  @override
  String get noteFormatHeading => 'Heading';

  @override
  String get noteFormatList => 'Bullet list';

  @override
  String get noteFormatOrderedList => 'Numbered list';

  @override
  String get noteFormatChecklist => 'Checklist';

  @override
  String get noteFormatLink => 'Link';

  @override
  String get noteFormatCode => 'Code';

  @override
  String get noteFormatQuote => 'Quote';

  @override
  String get noteFormatDivider => 'Divider';

  @override
  String get noteFormatWordText => 'Text';

  @override
  String get noteFormatWordCode => 'Code';

  @override
  String get noteFormatWordLinkText => 'Link text';

  @override
  String get noteFormatWordUrl => 'url';

  @override
  String get contactsSearch => 'Search contacts';

  @override
  String get contactsEmptyTitle => 'No contacts yet';

  @override
  String get contactsCategoryDoctor => 'Doctor';

  @override
  String get contactsCategorySchool => 'School';

  @override
  String get contactsCategoryAuthority => 'Authority';

  @override
  String get contactsCategoryInsurance => 'Insurance';

  @override
  String get contactsCategoryCraftsman => 'Tradesperson';

  @override
  String get contactsCategoryEmergency => 'Emergency';

  @override
  String get contactsCategoryOther => 'Other';

  @override
  String get contactPhone => 'Phone';

  @override
  String get contactEmail => 'E-mail';

  @override
  String get contactAddress => 'Address';

  @override
  String get contactWebsite => 'Website';

  @override
  String get contactBirthday => 'Birthday';

  @override
  String get contactNotes => 'Note';

  @override
  String get contactCopied => 'Copied';

  @override
  String get contactNoApp => 'Nothing on this device can open this.';

  @override
  String get contactMember => 'Member of the household';

  @override
  String get contactGone => 'The contact no longer exists.';

  @override
  String get contactNew => 'New contact';

  @override
  String get contactEdit => 'Edit contact';

  @override
  String get contactsEmptyCreate => 'Add a contact';

  @override
  String get contactsCategories => 'Categories';

  @override
  String get contactFirstName => 'First name';

  @override
  String get contactLastName => 'Last name';

  @override
  String get contactNameMissing => 'Enter a first or last name.';

  @override
  String get contactNameTooLong => 'The name may have at most 200 characters.';

  @override
  String get contactCategory => 'Category';

  @override
  String get contactCategoryMissing =>
      'This category no longer exists. Choose another one.';

  @override
  String get contactPhones => 'Phone numbers';

  @override
  String get contactEmails => 'E-mail addresses';

  @override
  String get contactPhoneNumber => 'Number';

  @override
  String get contactEmailAddress => 'Address';

  @override
  String get contactEntryLabel => 'Label';

  @override
  String get contactPhoneAdd => 'Add number';

  @override
  String get contactEmailAdd => 'Add address';

  @override
  String get contactEntryRemove => 'Remove';

  @override
  String get contactEmailInvalid => 'This is not an e-mail address.';

  @override
  String get contactEmailsLocked =>
      'The e-mail addresses of a household member are changed by the member under “My profile” or by an admin in the administration.';

  @override
  String get contactAddressesFixed =>
      'This address comes from a connected address book. The app leaves it as it is.';

  @override
  String get contactBirthdayNone => 'Not set';

  @override
  String get contactBirthdayYearUnknown => 'Year unknown';

  @override
  String get contactBirthdayClear => 'Remove birthday';

  @override
  String get contactDeleteTitle => 'Delete contact?';

  @override
  String get contactFailReadOnly => 'You may only read contacts.';

  @override
  String get contactFailNoAccess =>
      'You no longer have access to the contacts.';

  @override
  String get contactFailAlreadyDeleted =>
      'The contact had already been deleted.';

  @override
  String get contactFailCategoryGone => 'This category no longer exists.';

  @override
  String get contactFailMember =>
      'This contact belongs to a household member and cannot be deleted.';

  @override
  String get contactFailEmailProtected =>
      'The e-mail addresses belong to a household member and cannot be changed here.';

  @override
  String get contactFailNameTaken =>
      'A category with this name already exists.';

  @override
  String contactFailInUse(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count contacts still use this category.',
      one: 'One contact still uses this category.',
    );
    return '$_temp0';
  }

  @override
  String get contactFailInUseSome => 'Contacts still use this category.';

  @override
  String get contactFailLastCategory => 'The last category cannot be deleted.';

  @override
  String get contactFailInvalid => 'The server does not accept this input.';

  @override
  String get contactCategoryNew => 'New category';

  @override
  String get contactCategoryEdit => 'Edit category';

  @override
  String get contactCategoryName => 'Name';

  @override
  String get contactCategoryNameMissing => 'Enter a name.';

  @override
  String get contactCategoryColor => 'Colour';

  @override
  String get contactCategoryNoColor => 'No colour';

  @override
  String get contactCategoryRenameTitle => 'Rename built-in category?';

  @override
  String get contactCategoryRenameBody =>
      'Its name will no longer be translated: it will read the same in every language. This cannot be undone.';

  @override
  String contactCategoryDeleteTitle(String name) {
    return 'Delete category “$name”?';
  }

  @override
  String get contactCategoryMove => 'Move';

  @override
  String get contactCategoriesHint =>
      'Drag the handle to reorder. The order applies to the whole household.';

  @override
  String get inventorySearch => 'Search inventory';

  @override
  String get inventoryEmptyTitle => 'No inventory yet';

  @override
  String get inventoryEmptyBody =>
      'What the household owns shows here once somebody has added something.';

  @override
  String get inventoryNothingFound => 'Nothing found';

  @override
  String inventoryAttention(int count) {
    return 'Needs attention ($count)';
  }

  @override
  String get inventoryAttentionNone => 'Nothing needs attention';

  @override
  String get inventoryCategoryElectronics => 'Electronics';

  @override
  String get inventoryCategoryVehicles => 'Vehicles';

  @override
  String get inventoryCategoryHousehold => 'Household';

  @override
  String get inventoryCategorySports => 'Sports';

  @override
  String get inventoryCategoryOther => 'Other';

  @override
  String get inventoryCategoryUnknown => 'No known category';

  @override
  String get inventoryStatusActive => 'Owned';

  @override
  String get inventoryStatusSold => 'Sold';

  @override
  String get inventoryStatusDisposed => 'Disposed of';

  @override
  String get inventoryStatusLost => 'Lost';

  @override
  String get inventoryConditionNew => 'New';

  @override
  String get inventoryConditionGood => 'Good';

  @override
  String get inventoryConditionFair => 'Fair';

  @override
  String get inventoryConditionPoor => 'Worn';

  @override
  String get inventoryDueOverdue => 'overdue';

  @override
  String inventoryDueLine(String label, String state) {
    return '$label $state';
  }

  @override
  String inventoryWarrantyUntil(String day) {
    return 'Warranty until $day';
  }

  @override
  String inventoryWarrantyEnded(String day) {
    return 'Warranty ended on $day';
  }

  @override
  String get inventoryDatesTitle => 'Dates to keep';

  @override
  String get inventoryItemTitle => 'Item';

  @override
  String get inventoryPurchaseTitle => 'Purchase';

  @override
  String get inventoryNotesTitle => 'Notes';

  @override
  String get inventoryLocation => 'Location';

  @override
  String get inventoryBrand => 'Brand';

  @override
  String get inventoryModel => 'Model';

  @override
  String get inventorySerial => 'Serial number';

  @override
  String get inventoryAccount => 'Account';

  @override
  String get inventoryCondition => 'Condition';

  @override
  String get inventoryStatus => 'Status';

  @override
  String get inventoryOdometer => 'Odometer';

  @override
  String inventoryOdometerOn(String reading, String day) {
    return '$reading (on $day)';
  }

  @override
  String get inventoryPurchaseDate => 'Bought on';

  @override
  String get inventoryPrice => 'Price';

  @override
  String get inventoryVendor => 'Vendor';

  @override
  String get inventoryWarranty => 'Warranty until';

  @override
  String inventoryEveryMonths(int months) {
    String _temp0 = intl.Intl.pluralLogic(
      months,
      locale: localeName,
      other: 'every $months months',
      one: 'every month',
    );
    return '$_temp0';
  }

  @override
  String get inventoryDone => 'Done';

  @override
  String inventoryDoneTitle(String label) {
    return '$label: done';
  }

  @override
  String get inventoryDoneOn => 'Done on';

  @override
  String inventoryDoneOdometer(String unit) {
    return 'Odometer ($unit)';
  }

  @override
  String get inventoryDoneVendor => 'Workshop or vendor';

  @override
  String get inventoryDoneNote => 'Note';

  @override
  String get inventoryDoneSaved => 'Filed as done.';

  @override
  String get inventoryFaultOdometer =>
      'The odometer reading has to be a whole number.';

  @override
  String get inventoryFaultTooLong => 'The text is too long.';

  @override
  String get inventoryFailReadOnly => 'You may only read the inventory.';

  @override
  String get inventoryFailNoAccess =>
      'You no longer have access to the inventory.';

  @override
  String get inventoryFailNotOwner => 'You may only change items you added.';

  @override
  String get inventoryFailItemGone => 'This item no longer exists.';

  @override
  String get inventoryFailDateGone =>
      'This date is already done or deleted. The inventory is being read again.';

  @override
  String get inventoryFailOdometerTooLow =>
      'The reading is below the last one on record.';

  @override
  String get inventoryFailInvalid => 'The server does not accept this input.';

  @override
  String get inventoryFailLocationGone =>
      'The chosen place no longer exists. Choose another one.';

  @override
  String get inventoryFailNameTaken => 'This name is already taken here.';

  @override
  String get inventoryFailPlaceGone =>
      'This location no longer exists. The inventory is being read again.';

  @override
  String get inventoryFailCategoryGone =>
      'This category no longer exists. The inventory is being read again.';

  @override
  String get inventoryFailLogGone =>
      'This entry no longer exists. The history is being reloaded.';

  @override
  String get inventoryReceiptsTitle => 'Receipts';

  @override
  String get inventoryBookingsTitle => 'Linked bookings';

  @override
  String get inventoryHistoryTitle => 'History';

  @override
  String get inventoryHistoryTotal => 'Total cost';

  @override
  String get inventoryHistoryEmpty => 'Nothing recorded yet.';

  @override
  String get inventoryHistoryNotLoaded =>
      'The history has not been loaded on this device yet.';

  @override
  String get inventoryLogAdd => 'Add entry';

  @override
  String get inventoryLogNewTitle => 'New service log entry';

  @override
  String get inventoryLogEditTitle => 'Edit entry';

  @override
  String inventoryLogDeleteTitle(String label) {
    return 'Delete entry “$label”?';
  }

  @override
  String get inventoryLogDeleteBody =>
      'The entry is removed from the service log. If the item\'s reading came from it, the latest reading among the remaining entries applies.';

  @override
  String get inventoryRolePurchase => 'Purchase';

  @override
  String get inventoryRoleRefund => 'Refund';

  @override
  String get inventoryRoleInstalment => 'Instalment';

  @override
  String get inventoryRoleMaintenance => 'Repair/maintenance';

  @override
  String get inventoryRoleAccessory => 'Accessory';

  @override
  String get inventoryFailNoDocuments =>
      'You may not read documents, so you cannot attach receipts.';

  @override
  String get inventoryFailDocumentGone =>
      'The document is gone, or you can no longer see it. The documents are being reloaded.';

  @override
  String inventoryFailReceiptsFull(int count) {
    return 'An item takes at most $count receipts.';
  }

  @override
  String get inventoryReceiptsHint =>
      'Attach a receipt, warranty card, or manual.';

  @override
  String get inventoryReceiptAdd => 'Add receipt';

  @override
  String get inventoryReceiptExisting => 'Existing document';

  @override
  String get inventoryReceiptUploadFile => 'Upload file';

  @override
  String get inventoryReceiptDetach => 'Detach receipt';

  @override
  String inventoryReceiptDetachTitle(String name) {
    return 'Detach receipt “$name”?';
  }

  @override
  String get inventoryReceiptDetachBody =>
      'The document stays under “Documents”.';

  @override
  String get inventoryReceiptDetachConfirm => 'Detach';

  @override
  String get inventoryReceiptPickTitle => 'Select document';

  @override
  String get inventoryReceiptPickSearch => 'Search documents';

  @override
  String get inventoryReceiptPickNoMatch => 'No matching documents';

  @override
  String get inventoryReceiptPickEmpty =>
      'There is no document left that could be attached.';

  @override
  String get inventoryReceiptUploadTitle => 'Upload receipt';

  @override
  String inventoryReceiptName(String name) {
    return '$name - receipt';
  }

  @override
  String get inventoryReceiptCategory => 'Document category';

  @override
  String inventoryReceiptUploadHint(String folder) {
    return 'The document will be under “Documents” in the folder “$folder”, visible to the family.';
  }

  @override
  String get inventoryReceiptFolder => 'Inventory';

  @override
  String inventoryReceiptFiledNotAttached(String reason) {
    return '$reason The document is filed already and can be found under “Documents”; “Attach” tries again.';
  }

  @override
  String get inventoryReceiptAttach => 'Attach';

  @override
  String get inventoryCategoriesChanged =>
      'The categories have changed in the meantime. They are being read again.';

  @override
  String get inventoryManagePlaces => 'Manage locations';

  @override
  String get inventoryManageCategories => 'Manage categories';

  @override
  String get inventoryPlaces => 'Locations';

  @override
  String get inventoryCategories => 'Categories';

  @override
  String get inventoryPlacesHint =>
      'Tap to rename or delete. Drag the handle to reorder. Items of a deleted location are kept.';

  @override
  String get inventoryCategoriesHint =>
      'Tap to rename or delete. Drag the handle to reorder. Items of a deleted category fall back to “Other”.';

  @override
  String get inventoryPlacesEmptyTitle => 'No locations yet';

  @override
  String get inventoryPlacesEmptyBody =>
      'Add the first one with “New location”.';

  @override
  String get inventoryPlaceNew => 'New location';

  @override
  String inventoryPlaceInsideNew(String place) {
    return 'New location in “$place”';
  }

  @override
  String inventoryPlaceAddInside(String place) {
    return 'Add a location inside “$place”';
  }

  @override
  String get inventoryPlaceEdit => 'Edit location';

  @override
  String inventoryPlaceDeleteTitle(String name) {
    return 'Delete location “$name”?';
  }

  @override
  String get inventoryPlaceDeleteBodyInside =>
      'Items at this location are kept, but end up without a location. The locations inside it become locations of their own.';

  @override
  String get inventoryPlaceDeleteBody =>
      'Items at this location are kept, but end up without a location.';

  @override
  String get inventoryCategoryDeleteBody =>
      'Items in this category are kept and fall back to “Other” afterwards.';

  @override
  String get inventoryEmptyBodyWrite => 'Add the first one with “Add item”.';

  @override
  String get inventoryAdd => 'Add item';

  @override
  String get inventoryNew => 'New item';

  @override
  String get inventoryEdit => 'Edit item';

  @override
  String get inventoryEditAction => 'Edit';

  @override
  String inventoryDeleteTitle(String name) {
    return 'Delete “$name”?';
  }

  @override
  String get inventoryDeleteBody =>
      'The item\'s dates and its service log go with it. Linked documents and bookings stay.';

  @override
  String get inventoryCreated => 'Item added.';

  @override
  String get inventorySaved => 'Item saved.';

  @override
  String get inventoryDeleted => 'Item deleted.';

  @override
  String get inventoryName => 'Name';

  @override
  String get inventoryPhoto => 'Photo';

  @override
  String get inventoryPhotoPick => 'Choose a picture';

  @override
  String get inventoryPhotoRemove => 'Remove photo';

  @override
  String get photoUnreadable => 'The picture could not be read.';

  @override
  String get photoCropTitle => 'Crop picture';

  @override
  String get photoCropConfirm => 'Crop';

  @override
  String get photoCropZoom => 'Zoom';

  @override
  String get photoCropHint =>
      'Move and enlarge the picture. The circle shows what is seen of the photo.';

  @override
  String get inventoryCategory => 'Category';

  @override
  String get inventoryNoLocation => 'No place';

  @override
  String get inventoryPurchaseDateField => 'Purchase date';

  @override
  String get inventoryPriceField => 'Purchase price';

  @override
  String inventoryPriceIn(String currency) {
    return 'Purchase price ($currency)';
  }

  @override
  String get inventoryWarrantyMonths => 'Warranty (months)';

  @override
  String get inventoryOdometerUnit => 'Unit';

  @override
  String get inventoryOdometerReadOn => 'Read on';

  @override
  String get inventoryDayClear => 'Remove date';

  @override
  String get inventoryDateAdd => 'Add date';

  @override
  String get inventoryDateNew => 'New date';

  @override
  String get inventoryDateEdit => 'Edit date';

  @override
  String get inventoryDateRemove => 'Remove date';

  @override
  String get inventoryDateLabel => 'Label';

  @override
  String get inventoryDateDay => 'Date';

  @override
  String get inventoryDateOffset => 'Remind (days before)';

  @override
  String get inventoryDateMonths => 'Repeat every (months)';

  @override
  String inventoryDateDistance(String unit) {
    return 'Repeat after distance ($unit)';
  }

  @override
  String get inventoryDateApply => 'Apply';

  @override
  String inventoryDateOffsetLine(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days before',
      one: '1 day before',
      zero: 'on the day',
    );
    return '$_temp0';
  }

  @override
  String inventoryDateDistanceLine(String distance, String unit) {
    return 'every $distance $unit';
  }

  @override
  String get inventoryDatesFull => 'The server takes no more than ten dates.';

  @override
  String get inventoryFaultName => 'The name is missing.';

  @override
  String get inventoryFaultPrice => 'The price must be a number of 0 or more.';

  @override
  String get inventoryFaultWarranty =>
      'The warranty must be between 0 and 600 months.';

  @override
  String get inventoryFaultReading =>
      'The reading must be a whole number of 0 or more.';

  @override
  String get inventoryFaultDateLabel => 'The label is missing.';

  @override
  String get inventoryFaultDateDay => 'The date is missing.';

  @override
  String get inventoryFaultDateOffset => 'Between 0 and 365 days.';

  @override
  String get inventoryFaultDateMonths => 'Between 1 and 600 months.';

  @override
  String get inventoryFaultDateDistance => 'A whole number above 0.';

  @override
  String get documentsSearch => 'Search documents';

  @override
  String get documentsEmptyTitle => 'No documents yet';

  @override
  String get documentUpload => 'Upload';

  @override
  String get documentPickFile => 'Choose a file';

  @override
  String get documentTakePhoto => 'Take a photo';

  @override
  String get documentsArchive => 'Archive';

  @override
  String get documentsArchiveEmpty => 'Nothing archived';

  @override
  String documentPhotoName(String day) {
    return 'Photo of $day';
  }

  @override
  String get documentNew => 'New document';

  @override
  String get documentEdit => 'Edit document';

  @override
  String get documentName => 'Name';

  @override
  String get documentNameMissing => 'Enter a name.';

  @override
  String get documentNameTooLong => 'The name may have at most 200 characters.';

  @override
  String get documentCategory => 'Category';

  @override
  String get documentSubjectNone => 'Nobody';

  @override
  String get documentNobodyChosen => 'Choose at least one member.';

  @override
  String get documentExpiryNone => 'No expiry date';

  @override
  String get documentExpiryClear => 'Remove expiry date';

  @override
  String get documentReminder => 'Reminder';

  @override
  String get documentReminderNone => 'No reminder';

  @override
  String get documentReminderOnDay => 'On the day it expires';

  @override
  String documentReminderDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days before',
      one: '1 day before',
    );
    return '$_temp0';
  }

  @override
  String get documentArchive => 'Archive';

  @override
  String get documentRestore => 'Restore';

  @override
  String get documentArchived => 'Archived';

  @override
  String get documentArchivedBody =>
      'This document is only listed in the archive.';

  @override
  String get documentDeleteTitle => 'Delete document?';

  @override
  String get documentDeleteBody =>
      'The file is deleted on the server and on this device. This cannot be undone.';

  @override
  String get documentFailNotOwner =>
      'Only the person who uploaded the document can change it.';

  @override
  String get documentFailFolderMissing =>
      'This folder no longer exists. Choose another one.';

  @override
  String get documentSourceNoApp => 'No app on this device can do that.';

  @override
  String get documentSourceTooLarge => 'The file is too large for the app.';

  @override
  String get documentSourceUnreadable => 'The file could not be read.';

  @override
  String get documentsNothingFound => 'Nothing found';

  @override
  String documentsExpiring(int count) {
    return 'Expiring soon ($count)';
  }

  @override
  String get documentsExpiringNone => 'Nothing expires soon';

  @override
  String get documentsNoFolder => 'No folder';

  @override
  String get documentCategoryMedical => 'Medical';

  @override
  String get documentCategorySchool => 'School';

  @override
  String get documentCategoryIdentity => 'Identity';

  @override
  String get documentCategoryInsurance => 'Insurance';

  @override
  String get documentCategoryFinance => 'Finance';

  @override
  String get documentCategoryHome => 'Home';

  @override
  String get documentCategoryVehicle => 'Vehicle';

  @override
  String get documentCategoryLegal => 'Legal';

  @override
  String get documentCategoryTravel => 'Travel';

  @override
  String get documentCategoryPets => 'Pets';

  @override
  String get documentCategoryWarranty => 'Warranty';

  @override
  String get documentCategoryTaxes => 'Taxes';

  @override
  String get documentCategoryWork => 'Work';

  @override
  String get documentCategoryOther => 'Other';

  @override
  String documentExpired(String day) {
    return 'expired on $day';
  }

  @override
  String get documentExpiresToday => 'expires today';

  @override
  String get documentExpiresTomorrow => 'expires tomorrow';

  @override
  String documentExpiresInDays(int days) {
    return 'expires in $days days';
  }

  @override
  String get documentOnDevice => 'On this device';

  @override
  String get documentOnDeviceBody =>
      'The file is kept on this device and opens without a connection.';

  @override
  String get documentOpen => 'Open';

  @override
  String get documentLoading => 'Loading…';

  @override
  String get documentRemoveFile => 'Remove from device';

  @override
  String get documentFileRemoved => 'Removed from this device.';

  @override
  String get documentFile => 'File';

  @override
  String documentFileLine(String name, String size) {
    return '$name · $size';
  }

  @override
  String get documentFolder => 'Folder';

  @override
  String get documentSubject => 'Person';

  @override
  String get documentVisibility => 'Visible to';

  @override
  String get documentVisibilityFamily => 'Household';

  @override
  String get documentVisibilityRestricted => 'Selected members';

  @override
  String get documentVisibilityPrivate => 'Only me';

  @override
  String get documentExpires => 'Expires on';

  @override
  String get documentDescription => 'Description';

  @override
  String get documentUploaded => 'Uploaded';

  @override
  String documentUploadedBy(String name, String day) {
    return '$name, $day';
  }

  @override
  String get documentFailOffline => 'Loading the file needs a connection.';

  @override
  String get documentFailNoAccess =>
      'You no longer have access to the documents.';

  @override
  String get documentFailGone => 'This document no longer exists.';

  @override
  String get documentFailStorageDown =>
      'The server cannot fetch the file right now.';

  @override
  String get documentFailNoSpace =>
      'The file could not be kept on this device.';

  @override
  String get documentFailRefused => 'The server refused to hand out the file.';

  @override
  String get documentNoApp =>
      'Nothing on this device can show this kind of file.';

  @override
  String get documentOpenFailed => 'The file could not be opened.';

  @override
  String get healthTabMedications => 'Medications';

  @override
  String get healthTabVitals => 'Values';

  @override
  String get healthPrnTitle => 'When needed';

  @override
  String get healthAllMedsTitle => 'All medications';

  @override
  String get healthNothingToday => 'Nothing to take today.';

  @override
  String get healthNoMedsTitle => 'No medications';

  @override
  String get healthNoMedsBody =>
      'Medications and their schedule are listed here.';

  @override
  String get healthDoseOpen => 'open';

  @override
  String get healthDoseOverdue => 'overdue';

  @override
  String get healthDoseTaken => 'taken';

  @override
  String healthDoseTakenAt(String time) {
    return 'taken at $time';
  }

  @override
  String get healthDoseSkipped => 'skipped';

  @override
  String get healthTake => 'Taken';

  @override
  String get healthSkip => 'Skip';

  @override
  String get healthUndo => 'Reset';

  @override
  String get healthTakeNow => 'Taken now';

  @override
  String healthQty(String qty) {
    return '$qty×';
  }

  @override
  String healthPrnLast(String time) {
    return 'Last today at $time';
  }

  @override
  String get healthPrnNone => 'Not taken today';

  @override
  String healthPrnNext(String time) {
    return 'Next possible: $time';
  }

  @override
  String healthPlanDaily(String times) {
    return 'daily $times';
  }

  @override
  String healthPlanDays(String days, String times) {
    return '$days $times';
  }

  @override
  String healthStock(String amount) {
    return 'Stock: $amount';
  }

  @override
  String get healthStockLow => 'Stock is running low';

  @override
  String get healthNoVitalsTitle => 'No values yet';

  @override
  String get healthNoVitalsBody =>
      'The measurements of the last 90 days show here.';

  @override
  String get healthAddVital => 'Add value';

  @override
  String get healthVitalBp => 'Blood pressure';

  @override
  String get healthVitalWeight => 'Weight';

  @override
  String get healthVitalTemp => 'Temperature';

  @override
  String get healthVitalGlucose => 'Blood glucose';

  @override
  String get healthVitalSpo2 => 'Oxygen saturation';

  @override
  String get healthVitalHeight => 'Height';

  @override
  String get healthVitalHead => 'Head circumference';

  @override
  String get healthVitalSleep => 'Sleep';

  @override
  String get healthVitalMood => 'Mood';

  @override
  String healthPulse(String value) {
    return 'Pulse $value';
  }

  @override
  String healthVitalValue(String unit) {
    return 'Value ($unit)';
  }

  @override
  String get healthVitalSystolic => 'Upper value (mmHg)';

  @override
  String get healthVitalDiastolic => 'Lower value (mmHg)';

  @override
  String get healthVitalPulse => 'Pulse (if measured)';

  @override
  String get healthVitalWhen => 'Measured';

  @override
  String get healthVitalNote => 'Note';

  @override
  String get healthVitalSaved => 'Value saved.';

  @override
  String get healthVitalDeleteTitle => 'Delete this measurement?';

  @override
  String get healthVitalDelete => 'Delete measurement';

  @override
  String get healthFaultMissing => 'Please enter a value.';

  @override
  String get healthFaultNumber => 'That is not a number.';

  @override
  String get healthFaultRange => 'This value is not possible.';

  @override
  String get healthFaultBpOrder =>
      'The upper value has to be above the lower one.';

  @override
  String get healthFailReadOnly => 'You may only read the health area.';

  @override
  String get healthFailNoAccess =>
      'You no longer have access to the health area.';

  @override
  String get healthFailNotYours =>
      'You may not enter anything for this person.';

  @override
  String get healthFailGone =>
      'This no longer exists. The health area is being read again.';

  @override
  String get healthFailInvalidUnit => 'The server does not accept this unit.';

  @override
  String get moneyTitle => 'Pocket money';

  @override
  String get moneyBalanceLabel => 'Your pocket money';

  @override
  String moneyPlanWeekly(String amount) {
    return '$amount every week';
  }

  @override
  String moneyPlanMonthly(String amount) {
    return '$amount every month';
  }

  @override
  String moneyPlanNext(String day) {
    return 'next credit on $day';
  }

  @override
  String get moneyPlanPaused => 'paused';

  @override
  String get moneyWithdrawal => 'Withdraw';

  @override
  String get moneyDeposit => 'Deposit';

  @override
  String get moneyNoAccountTitle => 'No pocket money account';

  @override
  String get moneyNoAccountBody =>
      'The household keeps no pocket money for this account. An admin manages accounts under “Manage pocket money”.';

  @override
  String get moneyReadOnlyNotice =>
      'This account may only read the rewards. Requesting and taking back are not possible here.';

  @override
  String get moneyOpenRequestsTitle => 'Open requests';

  @override
  String moneyDecidedRequestsTitle(int count) {
    return 'Decided requests ($count)';
  }

  @override
  String moneyRequestLine(String kind, String amount) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'withdrawal': 'Withdrawal',
      'other': 'Deposit',
    });
    return '$_temp0 · $amount';
  }

  @override
  String moneyRequestState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'open': 'open',
      'accepted': 'accepted',
      'rejected': 'rejected',
      'withdrawn': 'taken back',
      'other': 'state unknown',
    });
    return '$_temp0';
  }

  @override
  String get moneyCancelled => 'Request taken back.';

  @override
  String get moneyHistoryTitle => 'History';

  @override
  String get moneyHistoryEmpty => 'No entries yet';

  @override
  String moneyEntryKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'allowance': 'Pocket money',
      'credit': 'Credit',
      'adjustment': 'Correction',
      'withdrawal': 'Withdrawal',
      'deposit': 'Deposit',
      'other': 'Entry',
    });
    return '$_temp0';
  }

  @override
  String moneySheetTitle(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'withdrawal': 'Ask for a withdrawal',
      'other': 'Ask for a deposit',
    });
    return '$_temp0';
  }

  @override
  String get moneySheetBalance => 'Balance';

  @override
  String get moneyAmountLabel => 'Amount';

  @override
  String get moneyAmountTooMuch => 'The account does not hold that much.';

  @override
  String get moneySheetHint =>
      'An admin has to agree. Nothing is booked before that.';

  @override
  String get moneySheetSend => 'Ask';

  @override
  String get moneyRequested => 'Request filed. An admin still has to agree.';

  @override
  String get moneyRequestUnanswered =>
      'It is not known whether the request arrived. You can try again: it is filed once at most.';

  @override
  String moneyFailure(String failure) {
    String _temp0 = intl.Intl.selectLogic(failure, {
      'offline': 'This needs a connection. Nothing was changed.',
      'unanswered':
          'The server did not answer. It is not known whether it arrived.',
      'temporary': 'The server cannot right now. Try again in a moment.',
      'signedOut': 'This device was signed out.',
      'readOnly': 'This account may only read the rewards.',
      'noAccess': 'This account no longer has access to the rewards.',
      'insufficientFunds': 'The balance does not cover that.',
      'noAccount': 'There is no pocket money account for you any more.',
      'invalid': 'The amount was not accepted.',
      'alreadyDecided': 'The request has been decided in the meantime.',
      'gone': 'This request no longer exists.',
      'undoExpired': 'Undo only works within the first 10 minutes.',
      'other': 'The request was not accepted.',
    });
    return '$_temp0';
  }

  @override
  String get wasteRemindersTitle => 'Reminders';

  @override
  String get reminderSettingOff => 'Off';

  @override
  String wasteReminderDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days before',
      one: 'The day before',
      zero: 'On the day of the collection',
    );
    return '$_temp0';
  }

  @override
  String wasteReminderLine(String when, String time) {
    return '$when at $time';
  }

  @override
  String wasteReminderSheetTitle(String name) {
    return 'Reminder for “$name”';
  }

  @override
  String get wasteReminderSwitch => 'Remind me of the collection';

  @override
  String get wasteReminderWhen => 'When';

  @override
  String get wasteReminderTime => 'Time';

  @override
  String get shiftLeadTitle => 'Reminder before a shift';

  @override
  String get shiftLeadAtStart => 'When the shift begins';

  @override
  String shiftLeadMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minutes before',
      one: '1 minute before',
    );
    return '$_temp0';
  }

  @override
  String shiftLeadHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours before',
      one: '1 hour before',
    );
    return '$_temp0';
  }

  @override
  String settingFailure(String failure) {
    String _temp0 = intl.Intl.selectLogic(failure, {
      'offline': 'This needs a connection. Nothing was changed.',
      'unanswered':
          'The server did not answer. It is not known whether it arrived.',
      'temporary': 'The server cannot right now. Try again in a moment.',
      'signedOut': 'This device was signed out.',
      'readOnly': 'This account may only read here.',
      'noAccess': 'This account no longer has access here.',
      'gone': 'This kind of waste no longer exists.',
      'other': 'The setting was not accepted.',
    });
    return '$_temp0';
  }

  @override
  String todayWidgetShift(String name) {
    return 'Shift: $name';
  }

  @override
  String todayWidgetPickupToday(String names) {
    return 'Collection today: $names';
  }

  @override
  String todayWidgetPickupTomorrow(String names) {
    return 'Collection tomorrow: $names';
  }

  @override
  String todayWidgetShopping(String open) {
    return 'Shopping: $open';
  }

  @override
  String todayWidgetMore(int count) {
    return '+ $count more';
  }

  @override
  String get shareTitle => 'Share';

  @override
  String get shareTextLabel => 'Text';

  @override
  String get shareTargetLabel => 'Save as';

  @override
  String get shareTargetShopping => 'Shopping';

  @override
  String get shareTargetTask => 'Task';

  @override
  String get shareTargetNote => 'Note';

  @override
  String get shareListLabel => 'List';

  @override
  String sharePreviewItem(String name) {
    return 'Becomes the item “$name”.';
  }

  @override
  String get sharePreviewItemLink => 'The link is kept with the item.';

  @override
  String get sharePreviewItemNotes =>
      'The whole text goes into the item\'s notes.';

  @override
  String sharePreviewTask(String title) {
    return 'Becomes the task “$title”.';
  }

  @override
  String get sharePreviewTaskMore =>
      'The whole text goes into the description.';

  @override
  String get sharePreviewNote => 'Becomes a note with the whole text.';

  @override
  String sharePreviewNoteTitled(String title) {
    return 'Becomes the note “$title” with the whole text.';
  }

  @override
  String shareCut(int count) {
    return 'The text is too long and is cut after $count characters.';
  }

  @override
  String get shareNoTargets => 'This account cannot save text anywhere.';

  @override
  String shareSavedItem(String list) {
    return 'Added to “$list”';
  }

  @override
  String get shareSavedTask => 'Task created';

  @override
  String get shareSavedNote => 'Note created';

  @override
  String get shareSavedDocument => 'Document uploaded';

  @override
  String get shareFileNameLabel => 'Name of the document';

  @override
  String get shareUpload => 'Upload';

  @override
  String get shareUploadHint =>
      'The file is uploaded as a document of the household. Folder, category and who sees it are set afterwards at the document under “Edit document”.';

  @override
  String get shareFileNoRight => 'This account cannot upload documents.';

  @override
  String get shareFileTooLargeForApp =>
      'The file is too large to share with axTop Family.';

  @override
  String get shareUnnamedFile => 'Shared file';

  @override
  String get uploadFailOffline => 'Uploading needs a connection.';

  @override
  String get uploadFailUnanswered =>
      'No answer came back. Try again; the document will not be created twice.';

  @override
  String uploadFailTooLarge(String size) {
    return 'The file is too large. The server takes at most $size.';
  }

  @override
  String get uploadFailTooLargeUnknown =>
      'The file is too large for the server.';

  @override
  String get uploadFailType => 'The server does not take this kind of file.';

  @override
  String get uploadFailEmpty => 'The file is empty.';

  @override
  String get uploadFailUnreadable => 'The file can no longer be read.';

  @override
  String get uploadFailReadOnly => 'You may only read documents.';

  @override
  String get uploadFailInvalid => 'The server does not accept these details.';

  @override
  String get uploadFailRefused => 'The server refused the upload.';

  @override
  String get documentsFolders => 'Folders';

  @override
  String get folderNew => 'New folder';

  @override
  String get folderEdit => 'Edit folder';

  @override
  String get foldersEmptyTitle => 'No folders yet';

  @override
  String folderDocuments(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documents',
      one: '1 document',
      zero: 'No documents',
    );
    return '$_temp0';
  }

  @override
  String get folderName => 'Name';

  @override
  String get folderNameMissing => 'The name is missing.';

  @override
  String get folderLiesIn => 'Inside';

  @override
  String get folderTop => 'Top level';

  @override
  String get folderFailNameTaken =>
      'A folder with this name already exists there.';

  @override
  String get folderFailTooDeep =>
      'Folders can be nested five levels deep at most.';

  @override
  String get folderFailGone => 'The folder no longer exists.';

  @override
  String get folderFailContentChanged =>
      'The contents of the folder changed. Nothing was deleted. Try again.';

  @override
  String get folderFailNotManageable =>
      'Nothing was deleted. This folder now holds documents you may not delete.';

  @override
  String get folderFailBusy =>
      'This folder is being deleted right now. Try again afterwards.';

  @override
  String folderFailPartial(int deleted, int failed) {
    return 'Documents deleted: $deleted. Not deleted: $failed. The folder was kept.';
  }

  @override
  String folderDeleteTitle(String name) {
    return 'Delete folder “$name”?';
  }

  @override
  String folderDeleteSubfolders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count subfolders are deleted with it.',
      one: 'One subfolder is deleted with it.',
    );
    return '$_temp0';
  }

  @override
  String folderDeleteDocuments(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The folder holds $count documents.',
      one: 'The folder holds one document.',
    );
    return '$_temp0';
  }

  @override
  String get folderDeleteLinked =>
      'Deleting the documents too affects entries in other areas:';

  @override
  String get folderDeleteNotAllowed =>
      'You may not delete every document in this folder.';

  @override
  String get folderDeleteKeep => 'Delete folder only, keep documents';

  @override
  String get folderDeleteAll => 'Delete folder and documents';

  @override
  String get moduleSplitExpenses => 'Split expenses';

  @override
  String get documentsSort => 'Sort';

  @override
  String documentsSortKind(String sort) {
    String _temp0 = intl.Intl.selectLogic(sort, {
      'updated': 'Last changed',
      'size': 'Size',
      'expiring': 'Expiry',
      'other': 'Name',
    });
    return '$_temp0';
  }

  @override
  String get documentsSortAscending => 'Ascending';

  @override
  String get documentsSortDescending => 'Descending';

  @override
  String get documentsFilterAll => 'All';

  @override
  String get documentsSelect => 'Select';

  @override
  String documentsSelected(int count) {
    return '$count selected';
  }

  @override
  String get documentsSelectAll => 'Select all';

  @override
  String get documentsSelectNone => 'Select none';

  @override
  String get documentsSelectDone => 'End selection';

  @override
  String get documentsMove => 'Move';

  @override
  String get documentsMoveTitle => 'Move to';

  @override
  String documentsDeleteTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count documents?',
      one: 'Delete 1 document?',
    );
    return '$_temp0';
  }

  @override
  String get documentsDeleteBody =>
      'The files are deleted on the server and on this device. This cannot be undone.';

  @override
  String documentsBulkDone(int count, String action) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documents',
      one: '1 document',
    );
    String _temp1 = intl.Intl.selectLogic(action, {
      'move': 'moved',
      'archive': 'archived',
      'restore': 'restored',
      'other': 'deleted',
    });
    return '$_temp0 $_temp1.';
  }

  @override
  String documentsBulkPartial(int done, int total, String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'move': 'moved',
      'archive': 'archived',
      'restore': 'restored',
      'other': 'deleted',
    });
    return '$done of $total $_temp0.';
  }

  @override
  String documentsUploaded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documents',
      one: '1 document',
    );
    return '$_temp0 uploaded.';
  }

  @override
  String documentFilesTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return '$_temp0';
  }

  @override
  String get documentFilesNames => 'Each document is named after its file.';

  @override
  String documentFilesProgress(int current, int total) {
    return 'File $current of $total …';
  }

  @override
  String documentFilesPartial(int done, int total) {
    return '$done of $total uploaded. What is left is listed below with the reason.';
  }

  @override
  String documentFilesLeftOut(int count, int max) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files were left out',
      one: 'One file was left out',
    );
    return '$_temp0: at most $max at once.';
  }

  @override
  String documentFilesSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files are missing',
      one: 'One file is missing',
    );
    return '$_temp0: too large for the app or not readable.';
  }

  @override
  String get documentPickFolder => 'Choose a folder';

  @override
  String folderUploadTitle(String name) {
    return 'Folder “$name”';
  }

  @override
  String folderUploadCountFolders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new folders',
      one: '1 new folder',
    );
    return '$_temp0';
  }

  @override
  String folderUploadCountSkipped(int count) {
    return '$count skipped';
  }

  @override
  String folderUploadCountRejected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cannot go',
      one: '1 cannot go',
    );
    return '$_temp0';
  }

  @override
  String get folderUploadWillCreate => 'Will be created';

  @override
  String get folderUploadWillMerge => 'Exists already, will be used';

  @override
  String get folderUploadWillUpload => 'Will be uploaded';

  @override
  String get folderUploadWillSkip => 'Is there already, will be skipped';

  @override
  String get folderUploadIsDone => 'Uploaded';

  @override
  String folderUploadReject(String reason) {
    String _temp0 = intl.Intl.selectLogic(reason, {
      'unsafePath': 'The path holds a part the app does not take.',
      'nameTooLong': 'A file or folder name is too long.',
      'tooDeep': 'Lies deeper than five folder levels.',
      'empty': 'The file is empty.',
      'type': 'The server does not take this kind of file.',
      'tooLarge': 'The file is too large.',
      'other': 'Cannot go.',
    });
    return '$_temp0';
  }

  @override
  String get folderUploadParentFailed => 'The folder above it was not created.';

  @override
  String get folderUploadExistingFolders => 'Existing folders';

  @override
  String get folderUploadMerge => 'Use it';

  @override
  String folderUploadMergeOff(String name) {
    return 'New next to it: $name';
  }

  @override
  String get folderUploadSkipExisting => 'Skip existing files';

  @override
  String folderUploadSkipExistingHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files are there already.',
      one: 'One file is there already.',
    );
    return '$_temp0 Switched off, they are added with date and time in their name.';
  }

  @override
  String folderUploadRejectedTitle(int count) {
    return 'Cannot go ($count)';
  }

  @override
  String folderUploadMore(int max) {
    return 'The folder holds more than $max files. The rest is missing here.';
  }

  @override
  String folderUploadHint(String size) {
    return 'Each file may be $size at most. Empty folders are not created.';
  }

  @override
  String get folderUploadHintNoLimit => 'Empty folders are not created.';

  @override
  String get folderUploadNothing => 'Nothing in this folder can be uploaded.';

  @override
  String get folderUploadEmpty => 'There are no files in this folder.';

  @override
  String folderUploadProgress(int current, int total) {
    return '$current of $total …';
  }

  @override
  String get folderUploadCancelled => 'Cancelled.';

  @override
  String get folderUploadReplan =>
      'A folder was deleted in the meantime. The preview shows how things are now.';

  @override
  String get folderUploadFoldersOnly => 'Folders created.';

  @override
  String folderUploadPartial(int done, int total) {
    return '$done of $total uploaded.';
  }

  @override
  String get contactShare => 'Share';

  @override
  String get contactToPhone => 'Add to phone contacts';

  @override
  String get contactCardFailed => 'The vCard could not be written.';

  @override
  String get contactsImport => 'Import vCard';

  @override
  String get contactImportTitle => 'Import contacts';

  @override
  String get contactImportIntro =>
      'Choose which contacts from the file are added.';

  @override
  String get contactImportSelectAll => 'Select all';

  @override
  String get contactImportDeselectAll => 'Deselect all';

  @override
  String get contactImportExists => 'already there';

  @override
  String get contactImportFitted => 'shortened';

  @override
  String get contactImportFiled => 'added';

  @override
  String contactImportNameless(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards without a name are left out.',
      one: '1 card without a name is left out.',
    );
    return '$_temp0';
  }

  @override
  String contactImportMore(int max) {
    return 'The file holds more than $max contacts. The rest is left out.';
  }

  @override
  String get contactImportNone => 'The file holds no contact with a name.';

  @override
  String contactImportSubmit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count contacts',
      one: 'Add 1 contact',
      zero: 'Add contacts',
    );
    return '$_temp0';
  }

  @override
  String contactImportProgress(int current, int total) {
    return '$current of $total …';
  }

  @override
  String contactImportedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count contacts added.',
      one: '1 contact added.',
    );
    return '$_temp0';
  }

  @override
  String contactImportPartial(int done, int total) {
    return '$done of $total added.';
  }

  @override
  String get contactImportNoRight => 'This account cannot add contacts.';

  @override
  String get healthMedAdd => 'Add medication';

  @override
  String get healthMedNew => 'New medication';

  @override
  String get healthMedEdit => 'Edit medication';

  @override
  String get healthMedName => 'Name';

  @override
  String get healthMedDosage => 'Dose';

  @override
  String get healthMedDosageHint => 'for example 400 mg';

  @override
  String get healthMedForm => 'Form';

  @override
  String get healthMedFormHint => 'for example tablet';

  @override
  String get healthMedActive => 'Active';

  @override
  String get healthMedInactive => 'Inactive';

  @override
  String get healthMedInterval => 'Minimum interval (hours)';

  @override
  String get healthMedPrnDose => 'Amount per dose';

  @override
  String get healthMedPrnDoseHint => 'Leaves the stock with every dose.';

  @override
  String get healthMedPlan => 'Schedule';

  @override
  String get healthMedPlanAdd => 'Add a time';

  @override
  String get healthMedPlanNone => 'No times yet.';

  @override
  String get healthMedPlanRemove => 'Remove time';

  @override
  String healthMedPlanFrom(String day) {
    return 'from $day';
  }

  @override
  String healthMedPlanUntil(String day) {
    return 'until $day';
  }

  @override
  String get healthMedPlanOff => 'switched off';

  @override
  String get healthScheduleTitle => 'Time of the schedule';

  @override
  String get healthScheduleTime => 'Time';

  @override
  String get healthScheduleDays => 'Days of the week';

  @override
  String get healthScheduleDaysHint =>
      'Without a choice the time holds every day.';

  @override
  String get healthScheduleDose => 'Amount';

  @override
  String get healthScheduleDaily => 'daily';

  @override
  String get healthMedVisibility => 'Visibility';

  @override
  String get healthVisibilityPrivate => 'Private';

  @override
  String get healthVisibilityFamily => 'Family';

  @override
  String get healthVisibilityAuto => 'Default';

  @override
  String get healthMedStock => 'Stock';

  @override
  String get healthMedStockUnit => 'Unit';

  @override
  String get healthMedThreshold => 'Refill at';

  @override
  String get healthMedPerson => 'For';

  @override
  String get healthMedPersonMe => 'Me';

  @override
  String healthMedOwner(String name) {
    return 'For $name';
  }

  @override
  String get healthMedDeleteTitle => 'Delete medication?';

  @override
  String get healthMedDeleteBody =>
      'Its schedule and history are deleted with it.';

  @override
  String get healthMedSaved => 'Medication saved.';

  @override
  String get healthMedDeleted => 'Medication deleted.';

  @override
  String get healthMedGone => 'This medication no longer exists.';

  @override
  String get healthFaultNameMissing => 'The name is missing.';

  @override
  String get healthFaultNegative => 'Not less than zero.';

  @override
  String get healthFaultInterval =>
      'More than 0 and at most 672 hours (28 days).';

  @override
  String get healthFaultTooManyTimes => 'At most 48 times.';

  @override
  String get healthLogTitle => 'Dose log';

  @override
  String get healthLogEmpty => 'No entries yet.';

  @override
  String get healthLogMore => 'Show more';

  @override
  String get healthLogPending => 'pending';

  @override
  String get healthLogCorrect => 'Correct';

  @override
  String get healthLogEditTitle => 'Correct entry';

  @override
  String get healthLogStatus => 'Status';

  @override
  String get healthLogStatusSkipped => 'Skipped';

  @override
  String get healthLogStatusPending => 'Pending';

  @override
  String get healthLogWhen => 'Taken on';

  @override
  String get healthLogPlannedHint =>
      'A scheduled dose can be reset, not deleted.';

  @override
  String get healthLogAdhocHint =>
      'This entry comes from no schedule and can be deleted.';

  @override
  String get healthLogSaved => 'Entry saved.';

  @override
  String get healthLogDeleted => 'Entry deleted.';

  @override
  String get healthLogAdd => 'Add a past dose';

  @override
  String get healthLogAddMedication => 'Medication';

  @override
  String get healthLogAdded => 'Dose filed.';

  @override
  String get healthVitalEdit => 'Edit value';

  @override
  String get healthVitalPlain => 'Value';

  @override
  String get healthVitalHours => 'Hours';

  @override
  String get healthVitalMinutes => 'Minutes';

  @override
  String healthSleepValue(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String healthSleepHours(int hours) {
    return '$hours h';
  }

  @override
  String get healthMood1 => 'Very bad';

  @override
  String get healthMood2 => 'Bad';

  @override
  String get healthMood3 => 'Okay';

  @override
  String get healthMood4 => 'Good';

  @override
  String get healthMood5 => 'Very good';

  @override
  String get wastePickupAdd => 'Add a collection';

  @override
  String get wasteOriginSchedule => 'Regular collection';

  @override
  String get wasteOriginOneOff => 'One-off collection';

  @override
  String get wasteOriginImport =>
      'From a calendar that was read in. It changes when the calendar is read in again.';

  @override
  String get wasteMove => 'Move';

  @override
  String get wasteSkip => 'Skip';

  @override
  String wasteResetTo(String day) {
    return 'Back to $day';
  }

  @override
  String get wasteChange => 'Change';

  @override
  String get wasteMoved => 'Collection moved.';

  @override
  String get wasteSkipped => 'Collection skipped.';

  @override
  String get wasteResetDone => 'Collection reset.';

  @override
  String get wasteOneOffEdit => 'Change collection';

  @override
  String get wasteOneOffType => 'Kind of waste';

  @override
  String get wasteOneOffDay => 'Day';

  @override
  String get wasteOneOffNote => 'Note';

  @override
  String get wasteOneOffSaved => 'Collection saved.';

  @override
  String get wasteOneOffDeleted => 'Collection deleted.';

  @override
  String get wasteFailExists =>
      'There is a one-off collection for this kind on that day already.';

  @override
  String get wasteFailGone =>
      'That is no longer there. The collections are loaded again.';

  @override
  String get wasteFailReadOnly => 'You may only read the waste area.';

  @override
  String get wasteFailNoAccess =>
      'You no longer have access to the waste area.';

  @override
  String get wasteTypesTitle => 'Kinds of waste and schedules';

  @override
  String get wasteTypeAdd => 'Add a kind of waste';

  @override
  String get wasteTypeNew => 'New kind of waste';

  @override
  String get wasteTypeEdit => 'Edit kind of waste';

  @override
  String get wasteTypeName => 'Name';

  @override
  String get wasteTypeNameMissing => 'Enter a name.';

  @override
  String get wasteTypeColor => 'Color';

  @override
  String get wasteTypePresets => 'Start from a preset';

  @override
  String get wastePresetGeneral => 'General waste';

  @override
  String get wastePresetRecycling => 'Recycling';

  @override
  String get wastePresetOrganic => 'Organic';

  @override
  String get wastePresetPaper => 'Paper';

  @override
  String get wastePresetGlass => 'Glass';

  @override
  String get wastePresetBulky => 'Bulky waste';

  @override
  String get wasteTypeArchived => 'Archived';

  @override
  String get wasteTypeArchive => 'Archive';

  @override
  String get wasteTypeRestore => 'Restore';

  @override
  String wasteTypeDeleteTitle(String name) {
    return 'Delete “$name”?';
  }

  @override
  String get wasteTypeDeleteBody => 'Its name and color are lost.';

  @override
  String get wasteTypeSaved => 'Kind of waste saved.';

  @override
  String wasteTypeArchivedDone(String name) {
    return '“$name” archived.';
  }

  @override
  String wasteTypeRestoredDone(String name) {
    return '“$name” restored.';
  }

  @override
  String get wasteTypeDeleted => 'Kind of waste deleted.';

  @override
  String get wasteTypesEmptyTitle => 'No kinds of waste yet';

  @override
  String get wasteTypesEmptyBody =>
      'Add a kind of waste to enter collections for it.';

  @override
  String get wasteTypesHint =>
      'Drag the handle to reorder. The order applies to the whole household.';

  @override
  String get wasteFailInUse =>
      'This kind of waste still has schedules or collections. Archive it instead.';

  @override
  String wasteEveryWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count weeks',
      one: 'Weekly',
    );
    return '$_temp0';
  }

  @override
  String wasteEveryMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count months',
      one: 'Monthly',
    );
    return '$_temp0';
  }

  @override
  String wasteRhythmWeekly(String every, String days) {
    return '$every: $days';
  }

  @override
  String wasteRhythmMonthDay(String every, int day) {
    return '$every on day $day';
  }

  @override
  String wasteRhythmMonthLast(String every) {
    return '$every on the last day';
  }

  @override
  String wasteRhythmMonthWeekday(String every, String ordinal, String weekday) {
    String _temp0 = intl.Intl.selectLogic(ordinal, {
      'first': 'first',
      'second': 'second',
      'third': 'third',
      'fourth': 'fourth',
      'other': 'last',
    });
    return '$every on the $_temp0 $weekday';
  }

  @override
  String get wasteRhythmPaused => 'paused';

  @override
  String wasteRhythmFrom(String day) {
    return 'from $day';
  }

  @override
  String wasteRhythmUntil(String day) {
    return 'until $day';
  }

  @override
  String get wasteRhythmAdd => 'Add a schedule';

  @override
  String get wasteRhythmNew => 'New schedule';

  @override
  String get wasteRhythmEdit => 'Edit schedule';

  @override
  String get wasteRhythmKind => 'Repeats';

  @override
  String get wasteRhythmKindWeekly => 'Weekly';

  @override
  String get wasteRhythmKindMonthDay => 'Monthly on a day';

  @override
  String get wasteRhythmKindMonthWeekday => 'Monthly on a weekday';

  @override
  String get wasteRhythmInterval => 'Interval';

  @override
  String get wasteRhythmLess => 'Decrease interval';

  @override
  String get wasteRhythmMore => 'Increase interval';

  @override
  String get wasteRhythmDays => 'On these days';

  @override
  String get wasteRhythmFirst => 'First collection';

  @override
  String get wasteRhythmLastDay => 'Always on the last day of the month';

  @override
  String wasteRhythmLastWeekday(String weekday) {
    return 'Always on the last $weekday of the month';
  }

  @override
  String get wasteRhythmEnd => 'Ends on';

  @override
  String get wasteRhythmNoEnd => 'No end';

  @override
  String get wasteRhythmEndClear => 'Remove end';

  @override
  String get wasteRhythmActive => 'Active';

  @override
  String get wasteRhythmActiveHint =>
      'While paused the schedule brings no collections.';

  @override
  String get wasteRhythmDaysMissing => 'Choose at least one weekday.';

  @override
  String get wasteRhythmEndsEarly => 'The end is before the first collection.';

  @override
  String get wasteRhythmSaved => 'Schedule saved.';

  @override
  String get wasteRhythmDeleted => 'Schedule deleted.';

  @override
  String get wasteRhythmDeleteTitle => 'Delete this schedule?';

  @override
  String get wasteRhythmDeleteBody =>
      'Collections of this schedule that were moved or skipped are lost with it.';

  @override
  String get wasteFailStale =>
      'The calendar or the kinds of waste have changed in the meantime. Check the mapping again.';

  @override
  String get wasteFailKindGone =>
      'A kind of waste you chose no longer exists. Check the mapping again.';

  @override
  String get wasteFailNoEvents => 'The file contains no calendar entries.';

  @override
  String get wasteFailTooLarge => 'The file is too large for the server.';

  @override
  String get wasteFailTooMany =>
      'The file contains more entries or labels than the server reads in. Split it up.';

  @override
  String get wasteSourcesTitle => 'Collection calendars';

  @override
  String get wasteSourceImport => 'Read in a calendar file';

  @override
  String get wasteSourcesEmptyTitle => 'No collection calendar yet';

  @override
  String get wasteSourcesEmptyBody =>
      'Many waste companies offer their collection days as a calendar file (ICS). Read it in here or subscribe to its address.';

  @override
  String get wasteSourceFile => 'File';

  @override
  String get wasteSourceUrl => 'Subscription';

  @override
  String wasteSourceCoverage(String from, String to) {
    return '$from – $to';
  }

  @override
  String wasteSourceLastImport(String day) {
    return 'Last read in on $day';
  }

  @override
  String get wasteSourceNeedsRefresh => 'Brings no more collections ahead.';

  @override
  String get wasteSourceEdit => 'Edit calendar';

  @override
  String get wasteSourceName => 'Name of the calendar';

  @override
  String get wasteSourceNameMissing => 'Give the calendar a name.';

  @override
  String get wasteSourceReimport => 'Read in again';

  @override
  String get wasteSourceReimportHint =>
      'A new file replaces the days of this calendar.';

  @override
  String wasteSourceDeleteTitle(String name) {
    return 'Delete “$name”?';
  }

  @override
  String get wasteSourceDeleteBody =>
      'The collections from this calendar disappear. The kinds of waste stay.';

  @override
  String get wasteSourceRenamed => 'Calendar renamed.';

  @override
  String get wasteSourceDeleted => 'Calendar deleted.';

  @override
  String wasteImportDone(String name, int added, int changed, int removed) {
    return '“$name” read in: $added new, $changed changed, $removed removed.';
  }

  @override
  String get wasteImportTitle => 'Read in calendar';

  @override
  String wasteImportFor(String name) {
    return 'For “$name”';
  }

  @override
  String wasteImportSummary(int count, String from, String to) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count collection days',
      one: '1 collection day',
    );
    return '$_temp0 from $from to $to';
  }

  @override
  String get wasteImportSummaryNone =>
      'The calendar holds no days the server reads in.';

  @override
  String wasteImportNoteCancelled(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cancelled entries are left out.',
      one: '1 cancelled entry is left out.',
    );
    return '$_temp0';
  }

  @override
  String wasteImportNoteUnparsable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries without a readable date are left out.',
      one: '1 entry without a readable date is left out.',
    );
    return '$_temp0';
  }

  @override
  String wasteImportNoteNoUid(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count entries have no identifier; they are known by label and day.',
      one: '1 entry has no identifier; it is known by label and day.',
    );
    return '$_temp0';
  }

  @override
  String wasteImportNoteDuplicate(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count duplicate days are merged.',
      one: '1 duplicate day is merged.',
    );
    return '$_temp0';
  }

  @override
  String get wasteImportNoteOther => 'The server left out some entries.';

  @override
  String get wasteImportBlockedTitle =>
      'The server cannot read in these entries:';

  @override
  String wasteImportBlockEndless(String name) {
    return '“$name” repeats without an end.';
  }

  @override
  String wasteImportBlockRdate(String name) {
    return '“$name” lists extra dates one by one.';
  }

  @override
  String wasteImportBlockOther(String name) {
    return '“$name” cannot be read in.';
  }

  @override
  String get wasteImportSkipBlocked => 'Read in without these entries';

  @override
  String get wasteImportNeedSkip =>
      'Confirm that the entries that cannot be read are left out.';

  @override
  String get wasteImportLabels => 'Labels';

  @override
  String get wasteImportLabelsHint =>
      'Choose for each label which kind of waste its days belong to. Several are possible; nothing chosen means: do not read in.';

  @override
  String wasteImportLabelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get wasteImportNewKind => 'New kind of waste';

  @override
  String get wasteImportNewKindName => 'Name of the new kind';

  @override
  String get wasteImportIgnored => 'Is not read in.';

  @override
  String get wasteImportKindNameMissing =>
      'Give every new kind of waste a name.';

  @override
  String get wasteImportNameTooLong =>
      'A name is too long (100 characters at most).';

  @override
  String get wasteImportRun => 'Read in';

  @override
  String get wasteImportSourceGone => 'This calendar no longer exists.';

  @override
  String get wasteFailFetchUnreachable =>
      'The calendar cannot be reached at its address.';

  @override
  String get wasteFailFetchBlocked =>
      'The address leads into a private network. The server fetches nothing there.';

  @override
  String get wasteFailFetchStatus => 'The address answers with an error.';

  @override
  String wasteFetchStatusNumber(int status) {
    return 'The address answers with an error ($status).';
  }

  @override
  String get wasteFailFetchTooLarge =>
      'What the address gives is larger than the server takes.';

  @override
  String get wasteFailFetchNoEvents => 'The address gives no calendar.';

  @override
  String get wasteFetchOther => 'The fetch failed.';

  @override
  String get wasteFailNothingNew =>
      'The address gives nothing new. There is nothing to assign.';

  @override
  String get wasteFailUrlInvalid => 'That is no web address.';

  @override
  String get wasteFailUrlNotHttps =>
      'The server takes only addresses that begin with https://.';

  @override
  String get wasteFailBusy =>
      'The server is fetching this address right now. Try again in a moment.';

  @override
  String get wasteSourceSubscribe => 'Subscribe to a calendar';

  @override
  String get wasteSourceNeverRead => 'nothing read in yet';

  @override
  String get wasteSourceMappingOpen => 'Labels to assign';

  @override
  String get wasteSourceFetchFailed => 'Last fetch failed';

  @override
  String get wasteUrlAddress => 'Address';

  @override
  String get wasteUrlAddressHint =>
      'The address of the calendar file (ICS) as your waste company gives it.';

  @override
  String get wasteUrlMissing => 'Enter the address of the calendar.';

  @override
  String get wasteUrlInterval => 'Fetch';

  @override
  String get wasteUrlHourly => 'hourly';

  @override
  String get wasteUrlDaily => 'daily';

  @override
  String get wasteUrlWeekly => 'weekly';

  @override
  String wasteUrlEveryHours(int count) {
    return 'every $count hours';
  }

  @override
  String wasteUrlEveryDays(int count) {
    return 'every $count days';
  }

  @override
  String wasteUrlEveryMinutes(int count) {
    return 'every $count minutes';
  }

  @override
  String get wasteUrlSubscribeRun => 'Subscribe';

  @override
  String wasteUrlSubscribedFailed(String name, String reason) {
    return '“$name” is subscribed, but the first fetch failed: $reason';
  }

  @override
  String wasteSourceUnchanged(String name) {
    return '“$name” is unchanged.';
  }

  @override
  String wasteSourceRefreshFailed(String reason) {
    return 'Fetch failed: $reason';
  }

  @override
  String wasteSourceFetched(String how) {
    return 'Fetched: $how';
  }

  @override
  String get wasteSourceFixed =>
      'Address and interval cannot be changed. For another address, subscribe again.';

  @override
  String get wasteSourceMappingOpenBody =>
      'The calendar names something nobody has decided about. Until then the server does not fetch it on its own.';

  @override
  String get wasteSourceReview => 'Review labels';

  @override
  String get wasteSourceRefreshNow => 'Refresh now';

  @override
  String wasteSourceNextAttempt(String when) {
    return 'Next try: $when';
  }

  @override
  String get wasteSourceMappings => 'Mappings';

  @override
  String get wasteSourceMappingsHint =>
      'Which label belongs to which kind of waste.';

  @override
  String get wasteMappingsNote =>
      'A change applies from the next time the calendar is read in. Collections that are read in already stay as they are.';

  @override
  String get wasteMappingsEmpty =>
      'No mappings yet. They come with the first time the calendar is read in.';

  @override
  String get wasteMappingsSaved => 'Mappings saved.';

  @override
  String get wasteProfileTitle => 'Mapping profile';

  @override
  String get wasteProfileBody =>
      'The profile records which label belongs to which kind of waste. As a file it can be passed on and read in for another calendar or household.';

  @override
  String get wasteProfileShare => 'Share profile';

  @override
  String get wasteProfileImport => 'Read in a profile';

  @override
  String get wasteProfileNoApp => 'No app on this device takes the file.';

  @override
  String get wasteProfileShareFailed => 'The file could not be handed over.';

  @override
  String get wasteProfileInvalid => 'This file is no mapping profile.';

  @override
  String get wasteProfileReviewTitle => 'Review mapping profile';

  @override
  String wasteProfileApplicable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mappings will be applied.',
      one: '1 mapping will be applied.',
      zero: 'There is nothing to apply.',
    );
    return '$_temp0';
  }

  @override
  String get wasteProfileApply => 'Apply';

  @override
  String get wasteProfileApplied => 'Mapping profile applied.';

  @override
  String wasteProfileEntry(String label, String type) {
    return '$label → $type';
  }

  @override
  String get wasteProfileStatusApplicable => 'Will be applied';

  @override
  String get wasteProfileStatusUnchanged => 'Matches already';

  @override
  String get wasteProfileStatusUnmatchedPattern =>
      'No such label in this calendar';

  @override
  String get wasteProfileStatusUnmatchedType => 'No kind of waste of this name';

  @override
  String get wasteProfileStatusAmbiguous =>
      'Several kinds of waste have this name';

  @override
  String get wasteProfileStatusOther => 'Will not be applied';

  @override
  String wasteOriginImportNamed(String name) {
    return 'From the calendar “$name” that was read in. It changes when the calendar is read in again.';
  }

  @override
  String get scheduleStatsTitle => 'Statistics';

  @override
  String get scheduleStatsRange => 'Period';

  @override
  String get scheduleStatsRangeCurrent => 'Current month';

  @override
  String get scheduleStatsRangeMonths => 'Full months';

  @override
  String get scheduleStatsRangeCustom => 'Custom range';

  @override
  String get scheduleStatsMonthFrom => 'Month from';

  @override
  String get scheduleStatsMonthTo => 'Month to';

  @override
  String scheduleStatsPeriod(String from, String to) {
    return '$from to $to';
  }

  @override
  String get scheduleStatsEmpty => 'No shift entries in the selected period.';

  @override
  String get scheduleStatsCount => 'Shift count';

  @override
  String get scheduleStatsShifts => 'Shifts';

  @override
  String scheduleStatsFreeDays(int count) {
    return 'Days off: $count';
  }

  @override
  String get scheduleStatsTotalHours => 'Total hours';

  @override
  String get scheduleStatsPlanned => 'planned';

  @override
  String get scheduleStatsOvertime => 'Overtime';

  @override
  String scheduleStatsOvertimeNote(int hours) {
    return 'More than $hours h in 7 consecutive days of this period';
  }

  @override
  String get scheduleStatsCountHint =>
      'Number of planned shifts by shift type.';

  @override
  String get scheduleStatsHoursTitle => 'Hours by shift type';

  @override
  String get scheduleStatsHoursHint => 'Planned hours by shift type.';

  @override
  String get scheduleStatsNoHours => 'No shift type in this period has times.';

  @override
  String scheduleStatsHours(String value) {
    return '$value h';
  }

  @override
  String scheduleStatsOver(String value) {
    return '+$value h';
  }

  @override
  String scheduleStatsRow(String name, String value) {
    return '$name: $value';
  }

  @override
  String get scheduleStatsInvalidRange => 'Please choose a valid period.';

  @override
  String scheduleStatsTooLong(int days) {
    return 'The period may be at most $days days long.';
  }

  @override
  String get scheduleStatsLast => 'Statistics loaded last';

  @override
  String get scheduleStatsShare => 'Share';

  @override
  String get scheduleStatsPrint => 'Print';

  @override
  String get scheduleStatsDocTitle => 'Schedule statistics';

  @override
  String scheduleStatsDocName(String from, String to) {
    return 'Schedule statistics $from to $to';
  }

  @override
  String get scheduleStatsNoShare => 'No app on this device takes the text.';

  @override
  String get scheduleStatsNoPrint => 'This device cannot print.';

  @override
  String get scheduleStatsOutFailed =>
      'The statistics could not be handed over.';

  @override
  String get scheduleOvertimeTitle => 'Overtime settings';

  @override
  String get scheduleOvertimeTrack => 'Track overtime';

  @override
  String get scheduleOvertimeTrackHint =>
      'Switch off if the statistics should not mark any overtime.';

  @override
  String get scheduleWeeklyHours => 'Weekly hours';

  @override
  String get scheduleWeeklyHoursHint =>
      'Your own guide value. The statistics mark overtime as soon as 7 consecutive days in the selected period exceed it.';

  @override
  String scheduleWeeklyHoursFault(int min, int max) {
    return 'Enter a whole number from $min to $max.';
  }

  @override
  String get scheduleStatsFailUnanswered => 'The server did not answer.';

  @override
  String get scheduleStatsFailRead => 'The statistics could not be read.';

  @override
  String get schedulePastTitle => 'Earlier days';

  @override
  String get schedulePastHint =>
      'Your days of the last three months. What lies before that is counted in the statistics.';

  @override
  String schedulePastHintFor(String name) {
    return '$name\'s days of the last three months. What lies before that is counted in the statistics.';
  }

  @override
  String get schedulePastEmpty => 'No earlier days planned';

  @override
  String scheduleHolidayPublic(String name) {
    return 'Public holiday: $name';
  }

  @override
  String scheduleHolidaySchool(String name) {
    return 'School holidays: $name';
  }

  @override
  String get adminTitle => 'Administration';

  @override
  String get adminTileNone => 'Sign in with your password';

  @override
  String get adminTileLocked => 'Locked';

  @override
  String adminOpenUntil(String time) {
    return 'Open until $time';
  }

  @override
  String get adminIntro =>
      'What only admins may do, and what concerns your own account, the server does not allow a signed-in device. For that you sign in here with your password as well.';

  @override
  String get adminKeepOk =>
      'The app keeps the sign-in encrypted on this device. After that your fingerprint, your face or the lock of the device is enough to unlock.';

  @override
  String get adminKeepOkStrict =>
      'The app keeps the sign-in encrypted on this device. After that your fingerprint or your face is enough to unlock.';

  @override
  String get adminKeepNoLock =>
      'This device has no screen lock. So the sign-in is not kept: after the chosen time you need your password again.';

  @override
  String get adminKeepUnsupported =>
      'This device cannot keep the sign-in protected. After the chosen time you need your password again.';

  @override
  String adminAccount(String name) {
    return 'Account: $name';
  }

  @override
  String get adminErrorPassword => 'The password is not right.';

  @override
  String get adminErrorPasswordOff =>
      'This server has signing in with a password switched off. The administration stays in the web app.';

  @override
  String get adminErrorOtherAccount =>
      'This sign-in does not belong to the account of this device.';

  @override
  String get adminErrorOffline => 'This needs a connection to the server.';

  @override
  String get adminErrorEnded =>
      'The sign-in was ended on the server. Sign in with your password again.';

  @override
  String get adminErrorKeyGone =>
      'The fingerprints or the lock of this device have changed. Sign in with your password again. The earlier sign-in runs out on the server.';

  @override
  String get adminErrorLockout =>
      'Too many tries. The device lets nobody in right now; try again later.';

  @override
  String get adminLockedText => 'The administration is locked.';

  @override
  String get adminLockedHint =>
      'Unlock it with fingerprint, face or the lock of this device.';

  @override
  String get adminLockedHintStrict => 'Unlock it with fingerprint or face.';

  @override
  String get adminUnlock => 'Unlock';

  @override
  String get adminLockNow => 'Lock now';

  @override
  String get adminSignOut => 'Sign out of administration';

  @override
  String get adminSignOutConfirm => 'Sign out of administration?';

  @override
  String get adminSignOutDetail =>
      'The sign-in ends on the server. After that you need your password here again.';

  @override
  String get adminSignedOut => 'Signed out of administration.';

  @override
  String get adminSignedOutNotReached =>
      'Signed out of administration. The server did not hear of it: the sign-in runs out there. “Sign out on other devices” in the web app ends it at once; that signs this app out as well.';

  @override
  String get adminOpenAdmin => 'With admin rights';

  @override
  String get adminOpenMember =>
      'Without admin rights: what concerns your own account is open.';

  @override
  String get adminAfterKept =>
      'After that fingerprint, face or the lock of the device is enough to unlock.';

  @override
  String get adminAfterKeptStrict =>
      'After that fingerprint or face is enough to unlock.';

  @override
  String get adminAfterNotKept =>
      'After that the sign-in ends, and you need your password again.';

  @override
  String get adminHoldTitle => 'Unlocking holds for';

  @override
  String get adminHoldHint =>
      'After that the administration locks itself. A change counts from the next unlocking.';

  @override
  String adminHoldMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String get adminHoldHour => '1 hour';

  @override
  String get adminPromptKeepTitle => 'Keep the sign-in';

  @override
  String get adminPromptKeepSubtitle =>
      'After that this is enough to unlock the administration.';

  @override
  String get adminPromptUnlockTitle => 'Unlock administration';

  @override
  String get adminPromptBookTitle => 'Confirm booking';

  @override
  String get adminBookNotConfirmed => 'Not confirmed, nothing was changed.';

  @override
  String get adminPromptSignOutSubtitle =>
      'So that the sign-in ends on the server.';

  @override
  String get adminMyProfile => 'My profile';

  @override
  String get adminMyProfileHint =>
      'Name, picture, colour, phone, e-mail, birthday';

  @override
  String get adminChangePassword => 'Change password';

  @override
  String get adminChangePasswordHint =>
      'Signs out all other devices and browsers of the account';

  @override
  String get adminTwoFactor => 'Second factor';

  @override
  String get adminTwoFactorHint =>
      'A code from an authenticator app when signing in';

  @override
  String get householdAreasTitle => 'Areas of the household';

  @override
  String get householdAreasEntryHint => 'Switch areas on and off for everyone';

  @override
  String get householdAreasHint =>
      'An area switched off disappears for everyone in the household, in the app and in the web app. Its data stays.';

  @override
  String get memberOrderTitle => 'Order of the members';

  @override
  String get memberOrderEntryHint => 'Everyone sees the members in this order';

  @override
  String get memberOrderHint =>
      'This order applies to the whole household, in the app and in the web app: in pickers, filters and overviews. Drag the handle to change it.';

  @override
  String get memberOrderSingle => 'A single member has no order.';

  @override
  String memberOrderHandle(String name) {
    return 'Move $name';
  }

  @override
  String get memberOrderChanged =>
      'The members have changed meanwhile. The list has been read anew.';

  @override
  String get memberOrderNeedsAdmin =>
      'An admin with the administration signed in sets the order of the members (More → Administration).';

  @override
  String get holidaySetupTitle => 'Holidays';

  @override
  String get holidaySetupEntryHint =>
      'Which public and school holidays everyone sees';

  @override
  String get holidaySetupHint =>
      'Public and school holidays appear at the days of the schedule, in the app and in the web app. The setting applies to the whole household.';

  @override
  String get holidayCountry => 'Country';

  @override
  String get holidayCountryNone => 'No holidays';

  @override
  String get holidaySubdivision => 'Region';

  @override
  String get holidaySubdivisionNone => 'Whole country';

  @override
  String get holidayGroup => 'School holiday group';

  @override
  String get holidayGroupNone => 'No group';

  @override
  String get holidayGroupHint =>
      'Where a region has several communities with school holidays of their own.';

  @override
  String get holidayShowPublic => 'Show public holidays';

  @override
  String get holidayShowSchool => 'Show school holidays';

  @override
  String get holidaySchoolUnavailable =>
      'The server knows no school holidays for this country.';

  @override
  String get holidayColor => 'Colour';

  @override
  String holidayLastSync(String when) {
    return 'Last fetched: $when';
  }

  @override
  String get holidayNeverSynced => 'Never fetched yet.';

  @override
  String get holidaySetupSaved => 'Saved. The holidays have been fetched.';

  @override
  String get holidaySetupSavedNone => 'Saved.';

  @override
  String get holidaySetupNeedsAdmin =>
      'An admin with the administration signed in sets up the holidays (More → Administration).';

  @override
  String get householdRegionTitle => 'Region and language';

  @override
  String get householdRegionEntryHint =>
      'Currency, number and date format, language of stored entries, time zone';

  @override
  String get householdRegionHint =>
      'Applies to the whole household, in the app and in the web app. Every choice is saved at once.';

  @override
  String get dataLanguageLabel => 'Language of stored entries';

  @override
  String get dataLanguageHint =>
      'The language Yuvomi stores entries it creates itself in, such as birthday events. It does not change what the app shows.';

  @override
  String get automatic => 'Automatic';

  @override
  String automaticWith(String value) {
    return 'Automatic ($value)';
  }

  @override
  String get currencyLabel => 'Currency';

  @override
  String get currencyHint => 'Applies to all amounts of the household.';

  @override
  String get timezoneLabel => 'Time zone';

  @override
  String get timezoneHint =>
      'Decides which day is “today”, when reminders come and at what time events without a zone of their own take place.';

  @override
  String get timezoneSearch => 'Search time zone';

  @override
  String get householdRegionSaved => 'Saved.';

  @override
  String get householdRegionNeedsAdmin =>
      'An admin with the administration signed in sets region, language, currency and time zone (More → Administration).';

  @override
  String get weatherLocationTitle => 'Weather location';

  @override
  String get weatherLocationEntryHint =>
      'For the weather on “Today” and the web app\'s overview';

  @override
  String get weatherLocationHint =>
      '“Today” and the web app\'s overview show the weather for this place. Members can store a place of their own under “My settings” › “My location”.';

  @override
  String get weatherSourceLabel => 'Weather';

  @override
  String get weatherSourceNone => 'Not set up';

  @override
  String get weatherSourceSaved => 'Open-Meteo';

  @override
  String get weatherSourceServer => 'Open-Meteo from the server configuration';

  @override
  String get weatherPlaceLabel => 'Place';

  @override
  String get weatherPlacePlaceholder => 'City or town';

  @override
  String get weatherPlaceHint =>
      'The search goes to the weather service Open-Meteo. Only the name of the place leaves.';

  @override
  String get weatherPlaceSearch => 'Search';

  @override
  String weatherPlaceCurrent(String place) {
    return 'Place: $place';
  }

  @override
  String get weatherPlaceNone => 'No place chosen yet.';

  @override
  String get weatherPlaceNotFound =>
      'No place of that name found. Add the country, e.g. “Halle, Germany”.';

  @override
  String get weatherPlaceTooShort => 'Enter at least two characters.';

  @override
  String get weatherPlaceUnavailable =>
      'The place search cannot be reached right now. Try again in a moment.';

  @override
  String get weatherPlaceRequired =>
      'Search a place and choose it from the list.';

  @override
  String get weatherUnitsLabel => 'Units';

  @override
  String get weatherUnitsMetric => '°C, km/h';

  @override
  String get weatherUnitsImperial => '°F, mph';

  @override
  String get weatherAutoLocateLabel =>
      'Automatically update location every 30 minutes';

  @override
  String get weatherAutoLocateHint =>
      'Applies to everyone who has not set it under “My location”: while the app is in front or the web app\'s dashboard is open, their own location follows the device. The app never asks for location access on its own.';

  @override
  String get weatherRemove => 'Switch weather off';

  @override
  String get weatherRemoveTitle => 'Switch weather off?';

  @override
  String get weatherRemoved => 'Weather switched off.';

  @override
  String get weatherLocationSaved => 'Saved.';

  @override
  String get weatherLocationNeedsAdmin =>
      'An admin with the administration signed in sets the weather location (More → Administration).';

  @override
  String get membersTitle => 'Members';

  @override
  String get membersEntryHint => 'Add, change and remove accounts';

  @override
  String get membersAdd => 'Add member';

  @override
  String get membersYou => 'Me';

  @override
  String get membersAdmin => 'Admin';

  @override
  String get membersAdminHint =>
      'May open the administration and set up the household.';

  @override
  String get membersAdminOwn =>
      'If you give the role up, only another admin can give it back to you.';

  @override
  String get membersFormer => 'Former';

  @override
  String get membersWorker => 'Household help';

  @override
  String get membersNewTitle => 'New member';

  @override
  String get membersEditTitle => 'Change member';

  @override
  String get membersDisplayName => 'Display name';

  @override
  String get membersNameMissing => 'Enter a name.';

  @override
  String get membersUsername => 'Username';

  @override
  String get membersUsernameHint =>
      'For signing in: 3 to 64 characters, letters without accents, digits, dot, hyphen and underscore.';

  @override
  String get membersUsernameInvalid =>
      'The username needs 3 to 64 characters and may only contain letters without accents, digits, dot, hyphen and underscore.';

  @override
  String get membersUsernameTaken =>
      'Another account already has this username.';

  @override
  String get membersPassword => 'Password';

  @override
  String get membersPasswordHint =>
      'At least 8 characters. The member can change it later.';

  @override
  String get membersNewPassword => 'New password (optional)';

  @override
  String get membersNewPasswordHint => 'Leave empty to keep the password.';

  @override
  String get membersPasswordMissing => 'Enter a password.';

  @override
  String get membersPasswordShort =>
      'The password needs at least 8 characters.';

  @override
  String get membersFamilyRole => 'Family role';

  @override
  String get familyRoleDad => 'Father';

  @override
  String get familyRoleMom => 'Mother';

  @override
  String get familyRoleParent => 'Parent';

  @override
  String get familyRoleChild => 'Child';

  @override
  String get familyRoleGrandparent => 'Grandparent';

  @override
  String get familyRoleRelative => 'Relative';

  @override
  String get familyRoleOther => 'Family member';

  @override
  String get membersPhone => 'Phone number (optional)';

  @override
  String get membersEmail => 'Email (optional)';

  @override
  String get membersBirthday => 'Birthday (optional)';

  @override
  String get membersBirthdayNone => 'No birthday';

  @override
  String get membersBirthdayClear => 'Remove birthday';

  @override
  String get membersContactHint =>
      'Phone, email and birthday go into the household\'s contacts and birthdays.';

  @override
  String get membersRemove => 'Remove';

  @override
  String membersRemoveTitle(String name) {
    return 'Remove $name?';
  }

  @override
  String membersRemoveDetail(String name) {
    return 'Where entries still point to $name, the account stays as a former one and can no longer sign in; otherwise it is deleted.';
  }

  @override
  String membersDeleted(String name) {
    return '$name deleted.';
  }

  @override
  String membersDeactivated(String name) {
    return '$name deactivated. The entries are kept.';
  }

  @override
  String membersAdded(String name) {
    return '$name added.';
  }

  @override
  String membersUpdated(String name) {
    return '$name updated.';
  }

  @override
  String get membersLastAdmin => 'At least one admin must remain.';

  @override
  String get membersOwnAccount => 'You cannot remove your own account.';

  @override
  String get membersGone => 'This member no longer exists.';

  @override
  String get membersNeedsAdmin =>
      'An admin with the administration signed in manages members (More → Administration).';

  @override
  String get invitesTitle => 'Invitations';

  @override
  String get invitesHint =>
      'Invite new members by link. They set their password themselves. A link is valid for seven days.';

  @override
  String get invitesEmpty => 'No invitation is open.';

  @override
  String get invitesUntitled => 'Open invitation';

  @override
  String invitesExpires(String date) {
    return 'Valid until $date';
  }

  @override
  String get invitesAdd => 'Create invitation';

  @override
  String get invitesCreate => 'Create';

  @override
  String get invitesDone => 'Done';

  @override
  String get invitesPreset => 'Starting rights';

  @override
  String get invitesPresetRestricted => 'Without personal areas';

  @override
  String get invitesPresetRole => 'As the role profile';

  @override
  String get invitesPresetRestrictedHint =>
      'Health, budget and documents stay locked. You can open them any time under roles and rights.';

  @override
  String get invitesPresetRoleHint =>
      'The member gets what the role profile of their family role allows.';

  @override
  String get invitesUsernameHint =>
      'Optional. Left empty, the invited person chooses the name.';

  @override
  String get invitesSendEmail => 'Send the invitation by email';

  @override
  String get invitesLinkTitle => 'Invitation link';

  @override
  String get invitesLinkOnce =>
      'This link is shown only now. Pass it on before you leave the page.';

  @override
  String get invitesShare => 'Share';

  @override
  String get invitesShareSubject => 'Invitation to Yuvomi';

  @override
  String get invitesCopy => 'Copy';

  @override
  String get invitesCopied => 'Link copied.';

  @override
  String get invitesEmailSent => 'The invitation was sent by email.';

  @override
  String get invitesEmailNotSent =>
      'No email delivery is set up. Pass the link on yourself.';

  @override
  String get invitesRevoke => 'Revoke';

  @override
  String get invitesRevokeTitle => 'Revoke this invitation?';

  @override
  String get invitesRevokeDetail =>
      'A link already sent or copied stops working at once. For an account you have to invite the person again.';

  @override
  String get invitesRevoked => 'The invitation was revoked.';

  @override
  String get invitesNeedsAdmin =>
      'An admin with the administration signed in manages invitations (More → Administration).';

  @override
  String get twoFactorRequiredSetUp =>
      'This household requires two-factor sign-in. Set it up.';

  @override
  String get twoFactorHouseholdTitle => 'Two-factor sign-in';

  @override
  String get twoFactorHouseholdEntryHint =>
      'Who has set it up, required for everyone';

  @override
  String get twoFactorHouseholdHint =>
      'Who in the household has already set up a second factor, and whether it is required for everyone.';

  @override
  String get twoFactorHouseholdRequire => 'Required for everyone';

  @override
  String get twoFactorHouseholdRequireHint =>
      'Nobody is locked out: whoever has no second factor yet gets a notice, and nobody can switch it off any more.';

  @override
  String get twoFactorHouseholdMemberOn => 'set up';

  @override
  String get twoFactorHouseholdMemberOff => 'not set up';

  @override
  String get twoFactorHouseholdNeedsAdmin =>
      'An admin with the administration signed in manages the household\'s two-factor sign-in (More → Administration).';

  @override
  String get membersSignOut => 'Sign out on all devices';

  @override
  String get membersSignOutHint =>
      'For a lost phone: ends every sign-in of the account, in the app and in the browser.';

  @override
  String membersSignOutTitle(String name) {
    return 'Sign $name out on all devices?';
  }

  @override
  String membersSignOutDetail(String name) {
    return 'Every phone, tablet and browser $name is signed in on is signed out at once. Afterwards $name signs in again with the password.';
  }

  @override
  String membersSignedOut(String name) {
    return '$name is signed out on all devices.';
  }

  @override
  String get permTitle => 'Roles and rights';

  @override
  String get permEntryHint =>
      'What each role and each member may see and change';

  @override
  String get permIntro =>
      'Set which areas, widgets of the overview and further rights each family role has; single members can differ from that. Without a setting every role has full access, admins always.';

  @override
  String get permByRole => 'By role';

  @override
  String get permByMember => 'By member';

  @override
  String get permRoleLegend =>
      'Applies to every member with this family role unless something of their own is set for the member.';

  @override
  String get permMemberLegend =>
      'Applies only to this member and comes before the role.';

  @override
  String get permModules => 'Areas';

  @override
  String get permWidgets => 'Further widgets of the overview';

  @override
  String get permDetails => 'Widgets and further rights';

  @override
  String get permAccessNone => 'No access';

  @override
  String get permAccessRead => 'Read only';

  @override
  String get permAccessWrite => 'Full';

  @override
  String get permWidgetBlocked => 'Blocked';

  @override
  String get permWidgetAllowed => 'Available';

  @override
  String get permCapabilityBlocked => 'Not allowed';

  @override
  String get permCapabilityAllowed => 'Allowed';

  @override
  String permInherited(String level) {
    return 'As the role ($level)';
  }

  @override
  String get permModuleLocked => 'Area blocked';

  @override
  String get permSummaryFull => 'Full access to all areas and widgets.';

  @override
  String permDeviations(String list) {
    return 'Differences: $list';
  }

  @override
  String permChildStart(String list) {
    return 'New child accounts also get starting rights of their own when they are created: $list. After that they are set at the member.';
  }

  @override
  String get permAdminText =>
      'Admins always have full access and cannot be restricted.';

  @override
  String get permNoMembers => 'No members yet.';

  @override
  String get permNoRoles => 'The server names no family roles.';

  @override
  String permSaved(String name) {
    return 'Rights for $name saved.';
  }

  @override
  String get permReset => 'Reset to default';

  @override
  String permResetTitle(String name) {
    return 'Reset all rights for $name to default?';
  }

  @override
  String get permResetDetail =>
      'All restrictions so far are dropped. For a family role this applies to every member with that role.';

  @override
  String get permNeedsAdmin =>
      'An admin with the administration signed in manages roles and rights (More → Administration).';

  @override
  String get permWidgetCycle => 'Cycle';

  @override
  String get permWidgetFasting => 'Fasting';

  @override
  String get permWidgetNutrition => 'Nutrition';

  @override
  String get permWidgetPantry => 'Expiring soon';

  @override
  String get permWidgetFamily => 'Family';

  @override
  String get permWidgetWeather => 'Weather';

  @override
  String get permWidgetClock => 'Clock';

  @override
  String get permWidgetMetrics => 'Metrics';

  @override
  String get permWidgetCountdown => 'Countdowns';

  @override
  String get permWidgetQuicklinks => 'Quick links';

  @override
  String get permCapabilityNoteCategories => 'Manage shared note categories';

  @override
  String get permCapabilityFasting => 'Use fasting';

  @override
  String get permCapabilityHousekeepingAmounts => 'See wages and payments';

  @override
  String get permCapabilityCalendarEditOthers => 'Change others\' events';

  @override
  String get permCapabilityNotesEditOthers => 'Change others\' notes';

  @override
  String get permCapabilityInventoryEditOthers => 'Change others\' items';

  @override
  String get permCapabilityInventoryPrices => 'See purchase prices';

  @override
  String get permCapabilityTasksReorder => 'Change the family\'s order';

  @override
  String get membersCaregivers => 'May enter health data';

  @override
  String get membersCaregiversHint =>
      'These people may enter vitals, medication, lab values and activities for this member and see their private entries while doing so. The cycle diary stays excluded.';

  @override
  String get preventionTitle => 'Kinds of prevention';

  @override
  String get preventionEntryHint =>
      'The household\'s vaccinations and check-ups';

  @override
  String get preventionHint =>
      'Vaccinations and check-ups the household names itself – there is no list to start from.';

  @override
  String get preventionEmpty => 'No kind of prevention yet.';

  @override
  String get preventionAdd => 'Add kind';

  @override
  String get preventionEdit => 'Edit kind';

  @override
  String get preventionName => 'Name';

  @override
  String get preventionNameMissing => 'Please enter a name.';

  @override
  String get preventionKind => 'Category';

  @override
  String get preventionKindVaccination => 'Vaccination';

  @override
  String get preventionKindCheckup => 'Check-up';

  @override
  String get preventionInterval => 'Default interval';

  @override
  String get preventionUnit => 'Unit';

  @override
  String get preventionMonths => 'Months';

  @override
  String get preventionYears => 'Years';

  @override
  String get preventionIntervalHint =>
      'Leave empty for one-off events that do not repeat.';

  @override
  String get preventionIntervalInvalid =>
      'The interval must be between 1 month and 50 years.';

  @override
  String get preventionOneOff => 'One-off';

  @override
  String preventionEveryMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count months',
      one: 'Every month',
    );
    return '$_temp0';
  }

  @override
  String preventionEveryYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count years',
      one: 'Every year',
    );
    return '$_temp0';
  }

  @override
  String get preventionSaved => 'Kind of prevention saved.';

  @override
  String get preventionDeleted => 'Kind of prevention deleted.';

  @override
  String get preventionGone => 'This kind of prevention no longer exists.';

  @override
  String get preventionDeleteTitle => 'Really delete this kind of prevention?';

  @override
  String get preventionDeleteDetail =>
      'Existing entries stay but lose their link to this kind.';

  @override
  String get preventionNeedsAdmin =>
      'An admin with the administration signed in manages kinds of prevention (More → Administration).';

  @override
  String get householdAreasNeedsAdmin =>
      'An admin with the administration signed in switches the areas of the household (More → Administration).';

  @override
  String get twoFactorOffText =>
      'Signing in then also asks for a code from an authenticator app, such as Aegis or Google Authenticator. Switching it on signs out every other device and browser of the account; this device stays signed in.';

  @override
  String get twoFactorSetUp => 'Set up';

  @override
  String get twoFactorStepApp => '1. Connect Yuvomi to your authenticator app.';

  @override
  String get twoFactorOpenApp => 'Open in authenticator app';

  @override
  String get twoFactorNoApp =>
      'No app on this device takes the link. Scan the QR code with another device or type the key in by hand.';

  @override
  String get twoFactorStepQr => 'Or scan this QR code with another device:';

  @override
  String get twoFactorQrLabel => 'QR code for the authenticator app';

  @override
  String get twoFactorStepKey => 'Or type this key in by hand:';

  @override
  String get twoFactorCopyKey => 'Copy key';

  @override
  String get twoFactorStepCode => '2. Enter the code the app shows now.';

  @override
  String get twoFactorCode => 'Code';

  @override
  String get twoFactorCodeOrRecovery => 'Code from the app or recovery code';

  @override
  String get twoFactorCodeMissing => 'Enter the code.';

  @override
  String get twoFactorCodeWrong => 'The code is not right.';

  @override
  String get twoFactorEnable => 'Switch on';

  @override
  String get twoFactorCodesTitle => 'The second factor is on.';

  @override
  String get twoFactorCodesNewTitle => 'New recovery codes';

  @override
  String get twoFactorCodesText =>
      'Keep these recovery codes somewhere safe, such as a password manager. Each works once when the authenticator app is missing. They are shown only now.';

  @override
  String get twoFactorCodesShareSubject => 'Yuvomi: recovery codes';

  @override
  String get twoFactorCopied => 'Copied.';

  @override
  String get twoFactorCopyCodes => 'Copy';

  @override
  String get twoFactorShareCodes => 'Share';

  @override
  String get twoFactorShareNoApp => 'No app on this device takes the text.';

  @override
  String get twoFactorDone => 'Done';

  @override
  String get twoFactorLeaveTitle => 'Codes saved?';

  @override
  String get twoFactorLeaveText => 'The recovery codes are not shown again.';

  @override
  String get twoFactorLeaveConfirm => 'Saved';

  @override
  String get twoFactorOn => 'On';

  @override
  String twoFactorRemaining(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count recovery codes left',
      one: '1 recovery code left',
      zero: 'No recovery codes left',
    );
    return '$_temp0';
  }

  @override
  String get twoFactorRenew => 'New recovery codes';

  @override
  String get twoFactorRenewText => 'The codes so far stop working.';

  @override
  String get twoFactorRenewConfirm => 'Renew';

  @override
  String get twoFactorDisable => 'Switch off';

  @override
  String get twoFactorDisableText =>
      'Signing in then needs only the password again.';

  @override
  String get twoFactorDisabled => 'Second factor switched off.';

  @override
  String get twoFactorRequiredText =>
      'The household requires the second factor; it cannot be switched off.';

  @override
  String get twoFactorStaleText =>
      'The second factor changed in the meantime. The page now shows how it stands.';

  @override
  String get twoFactorDeviceLeftText =>
      'The second factor is on. The server signed this device out with it, and it could not sign in again. Sign in again with your password and a code from the app; the data on the device stays.';

  @override
  String get devicesTitle => 'Signed-in devices';

  @override
  String get devicesHint =>
      'Phones with axTop Family that are signed in with your account.';

  @override
  String get devicesEmpty => 'No device signed in yet.';

  @override
  String get devicesCurrent => 'This device';

  @override
  String devicesLastUsed(String when) {
    return 'Last used: $when';
  }

  @override
  String get devicesNeverUsed => 'Not used yet';

  @override
  String get devicesRevoke => 'Sign out';

  @override
  String devicesRevokeNamed(String name) {
    return 'Sign out “$name”';
  }

  @override
  String devicesRevokeConfirm(String name) {
    return 'Sign out “$name”?';
  }

  @override
  String get devicesRevokeDetail =>
      'The app on that device is signed out. To use it again, pair the device anew.';

  @override
  String devicesRevoked(String name) {
    return '“$name” is signed out.';
  }

  @override
  String get devicesLoadError => 'The devices could not be loaded.';

  @override
  String get devicesPair => 'Pair a device';

  @override
  String get devicesPairText =>
      'Another phone signs in with a pairing code, without a password.';

  @override
  String get devicesPairNeedsAdmin =>
      'To pair, first sign in to the administration (More → Administration).';

  @override
  String get devicesPairSteps =>
      'On the other phone, tap “Scan QR code” in axTop Family, or enter the code there under “Pairing code”.';

  @override
  String get devicesPairWarning =>
      'This code signs a device in as you. Show it to nobody.';

  @override
  String get devicesPairQrAlt => 'QR code for pairing';

  @override
  String get devicesPairCodeLabel => 'Pairing code';

  @override
  String get devicesPairNewCode => 'New code';

  @override
  String devicesPairValidUntil(String time) {
    return 'Valid until $time, once only.';
  }

  @override
  String get devicesPairExpired =>
      'The code has expired. Create a new one if you still need it.';

  @override
  String get devicesPairNotMember =>
      'Only household members can sign in a device.';

  @override
  String devicesPairJoined(String name, String platform) {
    return '“$name” ($platform) just signed in. If that was not you, sign it out in the list above.';
  }

  @override
  String get ownSettingsTitle => 'My settings';

  @override
  String get ownSettingsDesign => 'Appearance';

  @override
  String get ownSettingsThemeSystem => 'System';

  @override
  String get ownSettingsThemeLight => 'Light';

  @override
  String get ownSettingsThemeDark => 'Dark';

  @override
  String get ownSettingsLanguage => 'Language';

  @override
  String get ownSettingsLanguageSystem => 'Like the system';

  @override
  String get ownSettingsDeviceHint =>
      'Appearance and language apply to the app on this device.';

  @override
  String get ownSettingsAreas => 'Areas in my navigation';

  @override
  String get ownSettingsAreasHint =>
      'Hidden areas only leave your navigation: in the app “More” and the bar below, on all your devices and in the web app. They stay reachable through links.';

  @override
  String get ownSettingsAreasEmpty => 'No area can be hidden.';

  @override
  String get areaOrderTitle => 'Order of the areas';

  @override
  String get areaOrderHint =>
      'Drag by the handle to move. The order applies in “More” and in your navigation of the web app, on all your devices; areas move only within their section.';

  @override
  String get areaOrderPlan => 'Plan';

  @override
  String get areaOrderHousehold => 'Household';

  @override
  String get areaOrderPeople => 'People';

  @override
  String get areaOrderFinance => 'Finance';

  @override
  String get areaOrderKitchen => 'Kitchen';

  @override
  String get formatsTitle => 'Date and time';

  @override
  String get formatsHint =>
      'Date and time format and the first day of the week apply to the whole household. Every member can change them.';

  @override
  String get formatsDate => 'Date format';

  @override
  String get formatsTime => 'Time format';

  @override
  String get formatsWeekStart => 'First day of the week';

  @override
  String formatsTime24(String example) {
    return '24 hours ($example)';
  }

  @override
  String formatsTime12(String example) {
    return 'AM/PM ($example)';
  }

  @override
  String get ownDefaultsEvents => 'New appointments';

  @override
  String get ownDefaultsEventsHint =>
      'Every new appointment you create starts with this, in the app and in the web app. You can change it in the appointment. How long a new appointment lasts is set by an admin under “More” › “Administration”.';

  @override
  String get ownDefaultsAssignMe => 'Assign to me';

  @override
  String get ownDefaultsAssignMeHint =>
      'New appointments name you as their person.';

  @override
  String get accountErrorTooManyTries =>
      'Too many attempts. Please wait a minute.';

  @override
  String get accountErrorLocked => 'The administration is locked.';

  @override
  String get accountErrorSignedOut =>
      'The administration is no longer signed in. Go back and sign in there again.';

  @override
  String get accountErrorEnded =>
      'The server ended the sign-in of the administration. Go back and sign in there again.';

  @override
  String get accountErrorEmailTaken =>
      'This e-mail address already belongs to another account.';

  @override
  String get accountErrorRefused => 'The server refused this.';

  @override
  String accountErrorRefusedDetail(String detail) {
    return 'The server refused this: $detail';
  }

  @override
  String get profileName => 'Name';

  @override
  String get profileNameMissing => 'Enter a name.';

  @override
  String get profileUsername => 'Username';

  @override
  String get profileUsernameHint => 'Cannot be changed.';

  @override
  String get profilePicture => 'Profile picture';

  @override
  String get profilePictureRemove => 'Remove picture';

  @override
  String get profileGravatarUse => 'Use my Gravatar';

  @override
  String get profileGravatarFetching => 'Fetching…';

  @override
  String profileGravatarHint(String host, String email) {
    return 'Fetches the picture that $host has for $email, once, and stores it as your profile picture. Only a hash of the address and the server\'s IP reach $host.';
  }

  @override
  String profileGravatarHintUnnamed(String email) {
    return 'Fetches the picture that the avatar service set up on the server has for $email, once, and stores it as your profile picture. Only a hash of the address and the server\'s IP reach that service.';
  }

  @override
  String get profileGravatarNeedsEmail =>
      'Save your email address first, then your Gravatar can be fetched.';

  @override
  String get profileGravatarDone => 'Gravatar picture applied.';

  @override
  String get profileGravatarDisabled =>
      'Fetching from Gravatar is switched off on this server.';

  @override
  String profileGravatarNotFound(String host) {
    return '$host has no picture for your address.';
  }

  @override
  String profileGravatarUnreachable(String host) {
    return '$host could not be reached. Please try again later.';
  }

  @override
  String profileGravatarTooLarge(String host) {
    return 'The picture at $host is too large.';
  }

  @override
  String profileGravatarNotImage(String host) {
    return '$host did not return a valid picture.';
  }

  @override
  String get profileGravatarRateLimited =>
      'Too many attempts. Please try again in a few minutes.';

  @override
  String get profileGravatarStale =>
      'Your picture, address or account changed while the picture was being fetched. Nothing was stored.';

  @override
  String get profileGravatarNotMember =>
      'Only household members can fetch a Gravatar.';

  @override
  String get profileColor => 'Colour';

  @override
  String profileColorNumber(int number) {
    return 'Colour $number';
  }

  @override
  String get profilePhone => 'Phone';

  @override
  String get profileEmail => 'E-mail';

  @override
  String get profileFollows =>
      'The server takes name, phone and e-mail over into your contact, and the birthday into the birthdays of the household.';

  @override
  String get profileSaved => 'Profile saved.';

  @override
  String get passwordCurrent => 'Current password';

  @override
  String get passwordNew => 'New password';

  @override
  String get passwordAgain => 'Repeat new password';

  @override
  String get passwordMissing => 'Please fill in.';

  @override
  String get passwordTooShort => 'At least 8 characters.';

  @override
  String get passwordMismatch => 'The passwords do not match.';

  @override
  String get passwordCurrentWrong => 'The current password is not right.';

  @override
  String get passwordHint =>
      'After that the server signs out all other devices and browsers of this account. This app stays signed in.';

  @override
  String get passwordChanged => 'Password changed.';

  @override
  String get passwordDeviceLeftTitle => 'Password changed';

  @override
  String get passwordDeviceLeftText =>
      'After that this device could not sign in again. Sign in with the new password. What is on the device stays.';

  @override
  String get passwordDeviceLeftConfirm => 'To the sign-in';

  @override
  String get calSyncTitle => 'Calendar sync';

  @override
  String get calSyncEntryHint => 'Connect CalDAV accounts and choose calendars';

  @override
  String get calSyncNeedsAdmin =>
      'An admin with the administration signed in manages the calendar sync (More → Administration).';

  @override
  String get caldavTitle => 'CalDAV Calendars';

  @override
  String get caldavHint =>
      'Connect multiple CalDAV accounts (iCloud, Nextcloud, Radicale, Baikal, etc.) and choose which calendars to sync.';

  @override
  String get caldavEmpty =>
      'No CalDAV accounts connected yet. Add your first account to get started.';

  @override
  String get caldavAdd => 'Add CalDAV Account';

  @override
  String get caldavName => 'Account Name';

  @override
  String get caldavNamePlaceholder => 'e.g. My Radicale, iCloud, Nextcloud';

  @override
  String get caldavUrl => 'CalDAV Server URL';

  @override
  String get caldavUrlHint => 'The base URL of your CalDAV server';

  @override
  String get caldavUrlPlaceholder => 'https://caldav.icloud.com';

  @override
  String get caldavUsername => 'Username';

  @override
  String get caldavPassword => 'Password';

  @override
  String get caldavPasswordHint =>
      'For iCloud: Use app-specific password from account.apple.com';

  @override
  String get caldavFieldsMissing => 'Please fill in all required fields.';

  @override
  String get caldavAdded => 'CalDAV account added successfully';

  @override
  String get caldavRemoved => 'CalDAV account removed';

  @override
  String get caldavConnected => 'Connected';

  @override
  String get caldavNotConnected => 'Not connected';

  @override
  String caldavLastSync(String value) {
    return 'Last sync: $value';
  }

  @override
  String get caldavNeverSynced => 'Never synced';

  @override
  String get caldavSyncNow => 'Sync now';

  @override
  String get caldavSynced => 'CalDAV sync successful';

  @override
  String get caldavRefresh => 'Refresh calendars';

  @override
  String get caldavRefreshed => 'Calendars refreshed';

  @override
  String get caldavDisconnect => 'Disconnect';

  @override
  String get caldavReadOnly => 'Read-only: new events cannot be saved here';

  @override
  String caldavReadOnlyWaiting(int count) {
    return 'Read-only: $count events waiting to be uploaded here will not arrive';
  }

  @override
  String get caldavNoneEnabled =>
      'No calendar is active yet. Pick the ones that should come into this household.';

  @override
  String caldavEnabledOfTotal(int enabled, int total) {
    return '$enabled of $total calendars active';
  }

  @override
  String get caldavCalendarOn => 'Calendar enabled';

  @override
  String get caldavCalendarOff => 'Calendar disabled';

  @override
  String caldavDisconnectTitle(String name) {
    return 'Disconnect “$name”?';
  }

  @override
  String get caldavDisconnectDetail =>
      'The calendar selection for this account is removed and syncing stops immediately. Events already imported stay in Yuvomi but will no longer be updated.';

  @override
  String caldavCleanupQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count synced appointments?',
      one: 'Delete $count synced appointment?',
    );
    return '$_temp0';
  }

  @override
  String get caldavCleanupDetail =>
      'The calendar is now unticked. You can keep the appointments it already brought in, or remove them. Nothing changes at the provider, and switching it back on fetches them again.';

  @override
  String get caldavKeep => 'Keep';

  @override
  String caldavEventsRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appointments removed.',
      one: '$count appointment removed.',
    );
    return '$_temp0';
  }

  @override
  String caldavAccountCleanupQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Disconnect the account and delete $count appointments?',
      one: 'Disconnect the account and delete $count appointment?',
    );
    return '$_temp0';
  }

  @override
  String get caldavAccountCleanupDetail =>
      'Without deleting, the imported appointments stay behind with no calendar of their own.';

  @override
  String get caldavDuplicate =>
      'An account with this address and username is already connected.';

  @override
  String get caldavNoCalendars =>
      'Connected, but this account has no calendars.';

  @override
  String caldavFailedDetail(String error) {
    return 'Connection failed: $error';
  }

  @override
  String get caldavFailed => 'Could not connect to the CalDAV server';

  @override
  String get caldavGone => 'This account no longer exists.';

  @override
  String get remSyncTitle => 'Reminder sync';

  @override
  String get remSyncEntryHint => 'Sync reminder lists with tasks or shopping';

  @override
  String get remSyncNeedsAdmin =>
      'Reminder sync is managed by an admin with the administration signed in (More → Administration).';

  @override
  String get remHint =>
      'Reminder lists from any CalDAV server (iCloud, Nextcloud, Radicale) sync with Tasks or Shopping in both directions.';

  @override
  String get remSyncNow => 'Sync reminders';

  @override
  String get remSynced => 'Reminders synced';

  @override
  String get remNoAccounts =>
      'No CalDAV accounts connected yet. Connect one under “Calendar sync”.';

  @override
  String get remTargetTasks => 'Tasks';

  @override
  String get remTargetShopping => 'Shopping';

  @override
  String get remMapUpdated => 'Mapping updated';

  @override
  String get remListOn => 'Reminder list enabled';

  @override
  String get remListOff => 'Reminder list disabled';

  @override
  String get remReadOnly => 'Read-only: new entries cannot be saved here';

  @override
  String remReadOnlyWaiting(int count) {
    return 'Read-only: $count entries waiting to upload here will not arrive';
  }

  @override
  String remEnabledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reminder lists enabled',
      one: '1 reminder list enabled',
    );
    return '$_temp0';
  }

  @override
  String get remAppleNote =>
      'Apple Reminders: since iOS 13 and macOS 10.15 the Reminders app no longer publishes its lists over CalDAV. iCloud only shows task lists created before that switch here; lists from today\'s Reminders app stay invisible. This is an Apple limitation.';

  @override
  String get remEmpty =>
      'This server offers no reminder lists. Create one on the server, then refresh the search.';

  @override
  String get remRefresh => 'Refresh reminder lists';

  @override
  String get remRefreshed => 'Reminder lists refreshed';

  @override
  String get remAssignees => 'Default assignees';

  @override
  String get remAssigneesNone => 'None';

  @override
  String get remAssigneesHint =>
      'Newly synced tasks are assigned to these people automatically.';

  @override
  String get remAssigneeUnknown =>
      'This person no longer exists. Reload the page.';

  @override
  String get remAssigneeNotTasks =>
      'People can only be set for lists that go to Tasks.';

  @override
  String get calAssigneesHint =>
      'Newly synced events are assigned to these people automatically. The first one sets the colour.';

  @override
  String get calBackfillTitle => 'Fill in assignments';

  @override
  String get calBackfillDescription =>
      'A default assignee only applies to appointments imported after it was set. Here you can apply it once to the appointments already imported from all accounts.';

  @override
  String get calBackfillDescriptionMore =>
      'Unassigned appointments get it directly. Appointments that still carry the default assignee of another calendar are listed one by one for you to choose. Any other assignment stays as it is.';

  @override
  String get calBackfillAction => 'Apply to existing appointments';

  @override
  String calBackfillDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appointments assigned.',
      one: '1 appointment assigned.',
    );
    return '$_temp0';
  }

  @override
  String get calBackfillChanged =>
      'Appointments changed since they were counted. Please apply it again.';

  @override
  String get calBackfillNone =>
      'There are no appointments to apply a default assignee to.';

  @override
  String calBackfillQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Assign $count unassigned appointments?',
      one: 'Assign 1 unassigned appointment?',
    );
    return '$_temp0';
  }

  @override
  String get calBackfillConfirm => 'Assign';

  @override
  String get calBackfillDetail =>
      'Each appointment gets the default assignee of its calendar. This includes appointments whose assignment someone removed by hand. It can only be undone one appointment at a time.';

  @override
  String calBackfillFillCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unassigned appointments',
      one: '1 unassigned appointment',
    );
    return '$_temp0';
  }

  @override
  String get calBackfillMovedTitle =>
      'Appointments with another calendar\'s default assignee';

  @override
  String get calBackfillMovedHint =>
      'These appointments still carry the default assignee of another calendar of the same account. That can be an appointment that was moved, or a calendar whose default assignee was changed later. Only the selected appointments change; the others stay as they are.';

  @override
  String calBackfillMovedPartial(int first, int last, int total) {
    return 'Appointments $first to $last of $total. “Assign” applies the selection on this page, “Show next” moves on without applying it. Appointments that are not selected stay as they are.';
  }

  @override
  String get calBackfillMovedAll => 'Select all';

  @override
  String get calBackfillMovedNext => 'Show next';

  @override
  String calBackfillMovedChange(String from, String to) {
    return 'From $from to $to';
  }

  @override
  String get appleTitle => 'Apple Calendar (iCloud)';

  @override
  String get appleLegacy => 'Legacy';

  @override
  String get appleLegacyHint =>
      'Apple sync remains available for compatibility.';

  @override
  String appleConnectedLast(String date) {
    return 'Connected · Last: $date';
  }

  @override
  String get appleConfigured => 'Configured (via .env)';

  @override
  String appleConfiguredLast(String date) {
    return 'Configured (via .env) · Last: $date';
  }

  @override
  String appleLastError(String error) {
    return 'Last run: $error';
  }

  @override
  String get appleConnect => 'Connect Apple Calendar';

  @override
  String get appleConnectAction => 'Connect & test';

  @override
  String get appleIdLabel => 'Apple ID (email)';

  @override
  String get applePasswordLabel => 'App-specific password';

  @override
  String get applePasswordHint =>
      'Create the password at account.apple.com → Sign-In and Security → App-Specific Passwords.';

  @override
  String get appleConnected => 'Apple Calendar connected.';

  @override
  String get appleSynced => 'Apple Calendar synced.';

  @override
  String get appleDisconnect => 'Disconnect';

  @override
  String get appleDisconnectTitle => 'Disconnect Apple Calendar?';

  @override
  String get appleDisconnectDetail =>
      'Events already imported stay in Yuvomi and the app-specific password has to be entered again. If the credentials are also set through environment variables, syncing carries on.';

  @override
  String get appleDisconnected => 'Apple Calendar disconnected.';

  @override
  String appleOrphanHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count appointments from this connection are still stored in Yuvomi.',
      one: '$count appointment from this connection is still stored in Yuvomi.',
    );
    return '$_temp0';
  }

  @override
  String get appleOrphanAction => 'Remove imported appointments';

  @override
  String appleOrphanQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count imported appointments?',
      one: 'Delete $count imported appointment?',
    );
    return '$_temp0';
  }

  @override
  String get appleOrphanDetail =>
      'The connection is disconnected - no sync touches these appointments any more. Nothing changes at the provider, and reconnecting fetches them again.';

  @override
  String get appleUrlInvalid =>
      'The address must start with http:// or https://.';

  @override
  String get appleNotConnected => 'No Apple calendar is connected.';

  @override
  String get googleTitle => 'Google Calendar';

  @override
  String get googleBadge => 'Provider specific';

  @override
  String get googleReauth => 'Sign-in expired - please reconnect';

  @override
  String get googleReconnect => 'Reconnect';

  @override
  String get googleNotConfigured => 'Not configured (missing .env variables)';

  @override
  String get googleConnect => 'Connect with Google';

  @override
  String get googleBrowserHint =>
      'Signing in with Google happens in the browser, in the web app. Then switch back to the app.';

  @override
  String get googleSetupMissing =>
      'To sync with Google, Yuvomi needs its own access at Google. Still missing in .env:';

  @override
  String get googleSetupWithout =>
      'It also works without any Google setup: subscribe to a Google calendar through its secret iCal address (read only), or import it once as an .ics file.';

  @override
  String get googleSetupInWeb => 'Guide in the web app';

  @override
  String get googleDisconnectTitle => 'Disconnect Google Calendar?';

  @override
  String get googleDisconnectDetail =>
      'Events already imported stay in Yuvomi and syncing stops immediately. Deletions not yet pushed are dropped, and the calendar selection is reset: after reconnecting, every calendar is deselected again.';

  @override
  String get googleSynced => 'Google Calendar synced.';

  @override
  String get googleDisconnected => 'Google Calendar disconnected.';

  @override
  String get googleCalendars => 'Synced calendars';

  @override
  String get googleCalendarsHint =>
      'Choose which Google calendars appear in Yuvomi.';

  @override
  String get googleRoutingHint =>
      'Default assignees: events from a calendar get the people chosen there, and a new event assigned to exactly these people is created in that calendar. This applies to Google and CalDAV calendars, not to Apple or Outlook.';

  @override
  String get googleCalendarOn => 'Calendar enabled';

  @override
  String get googleCalendarOff => 'Calendar disabled';

  @override
  String get googleReadonly => 'Read-only';

  @override
  String get googleReadonlyHint =>
      'Yuvomi reads events from Google Calendar but does not write any back.';

  @override
  String get googleNoCalendars => 'This Google account has no calendars.';

  @override
  String googleTickKept(String error) {
    return 'The choice is saved, the sync after it failed: $error';
  }

  @override
  String get eventSyncTarget => 'Sync target';

  @override
  String get eventSyncTargetLocal => 'Store locally only';

  @override
  String get eventSyncTargetHint => 'Choose a calendar to sync this event to.';

  @override
  String get eventSyncTargetGoogle => 'Google';

  @override
  String get eventSyncTargetCaldav => 'CalDAV';

  @override
  String get eventSyncTargetOutlook => 'Outlook';

  @override
  String get eventSyncTargetAmbiguous =>
      'Several calendars have this person as their default assignee. Choose the target yourself.';

  @override
  String eventSyncTargetSeveral(String target) {
    return 'No calendar has exactly these people as its default assignees, so the assignment does not pick one. Used instead: $target.';
  }

  @override
  String get eventSyncTargetOutlookHint =>
      'Events with an Outlook target are pushed one-way to Outlook. Yuvomi remains the source of truth - changes made in Outlook are overwritten.';

  @override
  String get ownDefaultTarget => 'Default calendar';

  @override
  String get ownDefaultTargetHint =>
      'New events are assigned to this calendar. You can still pick a different target each time you create one.';

  @override
  String get ownDefaultTargetUnavailable =>
      'Previously selected calendar (no longer available)';

  @override
  String get ownDefaultTargetOffline =>
      'The targets can only be loaded with a connection to the server.';

  @override
  String get outlookTitle => 'Outlook';

  @override
  String get outlookPushHint =>
      'Events with an Outlook target are pushed one-way to Outlook. Yuvomi remains the source of truth - changes made in Outlook are overwritten.';

  @override
  String get outlookConnect => 'Connect Microsoft account';

  @override
  String get outlookBrowserHint =>
      'Signing in with Microsoft happens in the browser, in the web app. Then switch back to the app.';

  @override
  String get outlookAutoSyncCalendar => 'Auto-sync target calendar';

  @override
  String get outlookAutoSyncOff => 'Off - pick a target per event';

  @override
  String get outlookAutoSyncHint =>
      'Recommended: create a dedicated calendar in Outlook (e.g. \"Yuvomi\") and pick it as the auto-sync target - all events visible to the selected person are pushed there automatically.';

  @override
  String get outlookOwner => 'Account belongs to';

  @override
  String get outlookOwnerNone => '- select person -';

  @override
  String get outlookOverrides =>
      'Outlook cannot sync series with linked single exceptions. Turn off their target calendar so they stay editable here. You do not need to delete any exceptions.';

  @override
  String get outlookDisconnectDetail =>
      'The connection will be removed. Events already pushed remain in Outlook.';

  @override
  String get outlookCalendarsHint =>
      'A ticked calendar can be chosen under “Sync target” when creating an event.';

  @override
  String get outlookNoCalendars =>
      'No calendars read yet. “Refresh calendars” asks Microsoft.';

  @override
  String get outlookSynced => 'Outlook synced.';

  @override
  String get outlookDisconnected => 'Outlook disconnected.';

  @override
  String get outlookSaved => 'Saved.';

  @override
  String get docStoreTitle => 'Document storage';

  @override
  String get docStoreEntryHint => 'Choose where new document files are stored.';

  @override
  String get docStoreDescription =>
      'Choose where new Documents and Calendar attachments are stored.';

  @override
  String get docStoreSelected => 'Selected destination';

  @override
  String get docStoreEffective => 'Effective destination';

  @override
  String get docStoreCount => 'Stored WebDAV documents';

  @override
  String get docStoreLastTest => 'Last test';

  @override
  String get docStoreNeverTested => 'Never tested';

  @override
  String get docStoreLastError => 'Last error';

  @override
  String get docStoreDriveCount => 'Stored Google Drive documents';

  @override
  String get docStoreDatabase => 'Database';

  @override
  String get docStoreNotConfigured => 'Not configured';

  @override
  String get docStoreEnabled => 'Store new document files on WebDAV';

  @override
  String get docStoreUrl => 'URL';

  @override
  String get docStoreUsername => 'Username';

  @override
  String get docStorePassword => 'Password';

  @override
  String get docStorePasswordKeep => 'Leave unchanged';

  @override
  String get docStorePath => 'Base path';

  @override
  String get docStoreTest => 'Test connection';

  @override
  String get docStoreTestSuccess => 'Connection successful';

  @override
  String docStoreTestFailed(String error) {
    return 'Connection failed: $error';
  }

  @override
  String docStoreChangeFailed(String error) {
    return 'The change was not applied: $error';
  }

  @override
  String get docStoreSaved => 'Saved';

  @override
  String get docStoreDestination => 'Upload destination';

  @override
  String get docStoreDestinationHint =>
      'Connecting a provider does not select it. This choice applies to future uploads.';

  @override
  String get docStoreWebdavTitle => 'WebDAV';

  @override
  String get docStoreLocal => 'Local';

  @override
  String get docStoreLocalFolder => 'Local folder';

  @override
  String get docStoreDriveTitle => 'Google Drive';

  @override
  String get docStoreDriveAccount => 'Account';

  @override
  String get docStoreDriveFolder => 'Folder';

  @override
  String get docStoreDriveConnect => 'Connect Google Drive';

  @override
  String get docStoreDriveDescription =>
      'Store new files in a private Yuvomi/Documents folder created by this app.';

  @override
  String get docStoreDrivePrivacy =>
      'Yuvomi visibility settings only control access through Yuvomi. Anyone with access to the connected Google Drive folder can view all files stored there.';

  @override
  String get docStoreDriveSetupHint =>
      'To connect, first add OAuth credentials: set GOOGLE_DRIVE_CLIENT_ID and GOOGLE_DRIVE_CLIENT_SECRET (Installer → Advanced → Google Drive) or in your environment.';

  @override
  String get docStoreDriveDisconnectConfirm =>
      'Disconnect Google Drive document storage?';

  @override
  String get docStoreDriveDisconnectBlocked =>
      'Select another destination and remove Drive-backed documents before disconnecting.';

  @override
  String get docStoreEnvHint => 'Managed by an environment variable';

  @override
  String get docStoreBackupWarning =>
      'Database backups do not include files stored outside the database.';

  @override
  String get docStoreConfirmExisting =>
      'Existing WebDAV documents must remain accessible with the new configuration. Confirm this change?';

  @override
  String get docStoreLocalEnvManaged =>
      'Configured via the environment (host folder mount).';

  @override
  String get docStoreOverride =>
      'The environment-managed local folder overrides the selected destination.';

  @override
  String get docStoreFailed =>
      'The document storage did not respond. Try again later.';

  @override
  String get docStoreNeedsAdmin =>
      'An admin with the administration signed in manages the document storage (More → Administration).';

  @override
  String get docStoreUnreadable =>
      'These details cannot read the existing documents. The previous settings stay.';

  @override
  String get docStoreRequired =>
      'While documents are stored on WebDAV, URL, username, password and base path must stay filled in.';

  @override
  String get docStoreWebdavNotReady =>
      'WebDAV must stay switched on and fully set up while it is the upload target.';

  @override
  String get docStoreDriveNotReady => 'Google Drive is not connected.';

  @override
  String get docStorePrivateNetwork =>
      'This address is in a private network. The server allows that only with DOCUMENT_STORAGE_WEBDAV_ALLOW_PRIVATE_NETWORK=true in its .env.';

  @override
  String get docStoreUnresolved =>
      'The server cannot resolve the name of the WebDAV server.';

  @override
  String get docStoreInvalidUrl =>
      'The URL must start with http:// or https:// and must not contain credentials.';

  @override
  String get docStoreInvalidPath => 'The base path is invalid.';

  @override
  String get docStorePasswordSet => 'A password is stored.';

  @override
  String get docStoreDriveDisconnected => 'Google Drive disconnected.';

  @override
  String get dmsTitle => 'DMS';

  @override
  String get dmsDescription =>
      'Connect Yuvomi to a document management system (Paperless-ngx or Papra) to search, link and upload documents.';

  @override
  String get dmsProvider => 'Provider';

  @override
  String get dmsProviderPaperless => 'Paperless-ngx';

  @override
  String get dmsProviderPapra => 'Papra';

  @override
  String get dmsName => 'Display name';

  @override
  String get dmsBaseUrl => 'Server URL';

  @override
  String get dmsOrgId => 'Organization ID';

  @override
  String get dmsToken => 'API token';

  @override
  String get dmsAdd => 'Connect DMS';

  @override
  String get dmsConnected => 'DMS connection added.';

  @override
  String get dmsTest => 'Test connection';

  @override
  String get dmsTestOk => 'Connection successful.';

  @override
  String dmsTestFail(int status) {
    return 'Connection failed ($status).';
  }

  @override
  String get dmsRemove => 'Remove';

  @override
  String get dmsRemoveConfirm =>
      'Remove this DMS connection? Linked documents will lose their preview.';

  @override
  String get dmsRemoveConfirmDetail =>
      'Downloads stop working too, and creating a new account does not restore the link. The files themselves stay untouched with the provider.';

  @override
  String get dmsNone => 'No DMS connection configured yet.';

  @override
  String get dmsUrlInvalid =>
      'The server URL must start with http:// or https://.';

  @override
  String get dmsExists => 'A DMS is already connected with this server URL.';

  @override
  String get dmsFieldsMissing => 'Please fill in all required fields.';

  @override
  String get dmsGone => 'This DMS account no longer exists.';

  @override
  String get dmsEntryHint => 'Connect Paperless-ngx or Papra';

  @override
  String get dmsNeedsAdmin =>
      'An admin with the administration signed in manages the DMS connections (More → Administration).';

  @override
  String get dmsRemoved => 'DMS connection removed.';

  @override
  String dmsLastCheck(String date) {
    return 'Last tested: $date';
  }

  @override
  String get dmsNeverChecked => 'Never tested';

  @override
  String get carddavTitle => 'CardDAV Contacts';

  @override
  String get carddavDescription =>
      'Connect multiple CardDAV accounts (iCloud, Nextcloud, Radicale, etc.) and sync your contacts.';

  @override
  String get carddavAdd => 'Add CardDAV Account';

  @override
  String get carddavEdit => 'Edit CardDAV account';

  @override
  String get carddavEmpty =>
      'No CardDAV accounts connected yet. Add your first account to sync contacts.';

  @override
  String get carddavSynced => 'CardDAV sync successful';

  @override
  String get carddavRefresh => 'Refresh addressbooks';

  @override
  String get carddavRefreshed => 'Addressbooks refreshed';

  @override
  String get carddavBookOn => 'Addressbook enabled';

  @override
  String get carddavBookOff => 'Addressbook disabled';

  @override
  String carddavBooksOfTotal(int enabled, int total) {
    return '$enabled of $total address books active';
  }

  @override
  String get carddavAllOn => 'All address books enabled';

  @override
  String get carddavAllOff => 'All address books disabled';

  @override
  String get carddavNoneEnabled => 'No address book enabled';

  @override
  String get carddavDisconnectDetail =>
      'Your synced contacts stay, but lose their CardDAV link.';

  @override
  String get carddavRemoved => 'CardDAV account removed';

  @override
  String get carddavNamePlaceholder => 'e.g. iCloud, Nextcloud';

  @override
  String get carddavUrl => 'CardDAV Server URL';

  @override
  String get carddavUrlHint => 'The base URL of your CardDAV server';

  @override
  String get carddavUrlPlaceholder => 'https://contacts.icloud.com';

  @override
  String get carddavPasswordKeep => 'Leave empty to keep the saved password.';

  @override
  String get carddavTrustHint =>
      'Your credentials stay encrypted on your own server and are only sent to the CardDAV server above.';

  @override
  String get carddavUpdated => 'Account updated';

  @override
  String get carddavAdded => 'CardDAV account added successfully';

  @override
  String get carddavPartlyFailed => 'Last run had errors';

  @override
  String get carddavNotSynced => 'Not synced yet';

  @override
  String get carddavEnableAll => 'Enable all';

  @override
  String get carddavDisableAll => 'Disable all';

  @override
  String get carddavDisconnect => 'Disconnect';

  @override
  String get carddavEditAction => 'Edit';

  @override
  String get carddavPasswordRequired =>
      'A new server or username needs the password again.';

  @override
  String get carddavFailed => 'Connection to the CardDAV server failed';

  @override
  String get carddavEntryHint => 'Connect and sync address books';

  @override
  String get carddavNeedsAdmin =>
      'An admin with the administration signed in manages the CardDAV accounts (More → Administration).';

  @override
  String get carddavSyncFailed => 'CardDAV sync failed';

  @override
  String get recipeProvTitle => 'Recipe Providers';

  @override
  String get recipeProvDescription =>
      'Mirror recipes from a self-hosted Mealie or Tandoor instance. The source stays the source of truth - recipes are read-only here and update automatically.';

  @override
  String get recipeProvAdd => 'Add Recipe Provider';

  @override
  String get recipeProvEmpty => 'No recipe provider connected yet.';

  @override
  String recipeProvLastError(String message) {
    return 'Last sync error: $message';
  }

  @override
  String get recipeProvSyncFailed => 'Sync failed.';

  @override
  String get recipeProvSynced => 'Recipes synced.';

  @override
  String get recipeProvEditLink => 'Edit link URL';

  @override
  String get recipeProvDisable => 'Disable';

  @override
  String get recipeProvEnable => 'Enable';

  @override
  String recipeProvDeleteDetail(int count) {
    return 'This also removes $count mirrored recipes and unlinks them from any meal plan entries.';
  }

  @override
  String get recipeProvDeleted => 'Recipe provider account deleted.';

  @override
  String get recipeProvExternalUrl => 'Public link URL (optional)';

  @override
  String recipeProvExternalUrlHint(String provider) {
    return 'Used for \"Open in $provider\" links shown to you. Leave blank to use the server URL above - but if that\'s a Docker-internal or otherwise non-public address, links will fail to open, so set a reachable one here.';
  }

  @override
  String get recipeProvUpdated => 'Recipe provider account updated.';

  @override
  String get recipeProvService => 'Provider';

  @override
  String get recipeProvName => 'Name';

  @override
  String get recipeProvUrl => 'Server URL';

  @override
  String get recipeProvUrlHint =>
      'The address the server uses to sync - this can be a Docker-internal or LAN-only URL.';

  @override
  String get recipeProvToken => 'API token';

  @override
  String get recipeProvTokenHintMealie =>
      'Create a long-lived API token in Mealie under Settings → API Tokens.';

  @override
  String get recipeProvTokenHintTandoor =>
      'Create a long-lived API token in Tandoor under Settings → API → Generate.';

  @override
  String get recipeProvAdded => 'Recipe provider account added.';

  @override
  String get recipeProvNotConnected => 'Not connected';

  @override
  String get recipeProvDelete => 'Delete';

  @override
  String get recipeProvErrGone =>
      'This recipe provider account no longer exists.';

  @override
  String get recipeProvErrUrl =>
      'The server URL must start with http:// or https://.';

  @override
  String get recipeProvErrExternalUrl =>
      'The public link URL must start with http:// or https://.';

  @override
  String get recipeProvErrPrivate =>
      'The server URL points to a private or local network. To allow this, set RECIPE_PROVIDER_ALLOW_PRIVATE_NETWORK=true on the server.';

  @override
  String get recipeProvErrConnection =>
      'Could not connect to the recipe provider. Check the server URL and the API token.';

  @override
  String get recipeProvErrExists =>
      'A recipe provider account with this server URL already exists.';

  @override
  String get recipeProvErrSyncAuth =>
      'The recipe provider refuses the API token. It may have expired or been revoked.';

  @override
  String get recipeProvErrSyncWrongUrl =>
      'No recipe provider answers at the server URL. Check the address.';

  @override
  String recipeProvErrSyncStatus(int status) {
    return 'The recipe provider answered with an error (status $status). Try again later.';
  }

  @override
  String get recipeProvErrSyncTimeout =>
      'The recipe provider did not answer in time. Try again later.';

  @override
  String get recipeProvErrSyncUnreachable =>
      'The recipe provider cannot be reached. Check the server URL and whether the service is running.';

  @override
  String get recipeProvErrSyncCertificate =>
      'The recipe provider\'s certificate is not trusted, for example because it is self-signed.';

  @override
  String get recipeProvErrSyncBadResponse =>
      'The recipe provider\'s answer could not be read or was too large.';

  @override
  String get recipeProvErrSyncUnknown =>
      'The sync failed. The server log names the cause.';

  @override
  String get recipeProvDisabled => 'Disabled';

  @override
  String get recipeProvEntryHint => 'Connect Mealie or Tandoor';

  @override
  String get recipeProvNeedsAdmin =>
      'An admin with the administration signed in manages the recipe services (More → Administration).';

  @override
  String get dmsLinkTitle => 'Link from DMS';

  @override
  String get dmsPush => 'Upload to DMS';

  @override
  String get dmsPushed =>
      'Document was added to the DMS and is being processed there.';

  @override
  String get dmsSearchLabel => 'Search the DMS';

  @override
  String get dmsSearchFailed => 'The DMS is currently unreachable.';

  @override
  String get dmsAsnHint =>
      'Tip: “asn:123” matches the one document with that archive serial number (ASN). A bare number also searches titles and content.';

  @override
  String get dmsAccount => 'DMS account';

  @override
  String get dmsNoHits => 'No matches in the DMS.';

  @override
  String get dmsLinkAction => 'Link';

  @override
  String get dmsBadge => 'DMS';

  @override
  String get dmsBadgeGone => 'DMS unavailable';

  @override
  String get dmsAlreadyLinked => 'This DMS document is already linked.';

  @override
  String get dmsDocumentGone => 'This document no longer exists in the DMS.';

  @override
  String get dmsAlreadyStored => 'This document is already stored in a DMS.';

  @override
  String get dmsLinked => 'Linked from DMS.';

  @override
  String get dmsBadgeBody =>
      'Linked from a document management system; the file lives there.';

  @override
  String get dmsBadgeGoneBody =>
      'The DMS connection was removed; the file can no longer be loaded.';

  @override
  String get dmsPushWhere => 'Which DMS?';

  @override
  String get dmsStorageFailed =>
      'The server could not read the file to hand it over.';

  @override
  String get notifChTitle => 'Household channels';

  @override
  String get notifChEntry =>
      'Reminders also via ntfy, Gotify, webhook or email';

  @override
  String get notifChIntro =>
      'The server also sends the household\'s reminders out through these channels.';

  @override
  String get notifChEmpty => 'No household channels configured yet.';

  @override
  String get notifChAdd => 'Add channel';

  @override
  String get notifChEditTitle => 'Edit channel';

  @override
  String get notifChService => 'Provider';

  @override
  String get notifChName => 'Name';

  @override
  String get notifChEnabled => 'Enabled';

  @override
  String get notifChBaseUrl => 'Base URL';

  @override
  String get notifChWebhookUrl => 'Webhook URL';

  @override
  String get notifChGotifyToken => 'Gotify app token';

  @override
  String get notifChGotifyPriority => 'Gotify priority';

  @override
  String get notifChSecretKeep => 'Leave empty to keep the secret';

  @override
  String get notifChNtfyTopic => 'ntfy topic';

  @override
  String get notifChNtfyPriority => 'ntfy priority';

  @override
  String get notifChNtfyAuth => 'ntfy authentication';

  @override
  String get notifChNtfyAuthNone => 'None';

  @override
  String get notifChNtfyAuthToken => 'Bearer token';

  @override
  String get notifChNtfyAuthBasic => 'Username and password';

  @override
  String get notifChNtfyToken => 'ntfy token';

  @override
  String get notifChNtfyUsername => 'ntfy username';

  @override
  String get notifChNtfyPassword => 'ntfy password';

  @override
  String get notifChWebhookToken => 'Bearer token (optional)';

  @override
  String get notifChWebhookTemplate => 'Payload template (optional)';

  @override
  String notifChWebhookTemplateHint(String placeholders) {
    return 'Leave empty to send Yuvomi\'s default body. Available placeholders: $placeholders.';
  }

  @override
  String get notifChEmailTo => 'Recipient address';

  @override
  String get notifChEmailToHint =>
      'One address per channel. If you need two recipients, add two channels.';

  @override
  String get notifChNoSmtp =>
      'SMTP is not set up yet. Without it this channel cannot send anything.';

  @override
  String get notifChTest => 'Send test';

  @override
  String get notifChSave => 'Save channel';

  @override
  String get notifChSaved => 'Channel saved.';

  @override
  String get notifChTestSent => 'Test notification sent.';

  @override
  String get notifChDeleteTitle => 'Delete this notification channel?';

  @override
  String get notifChDeleteDetail =>
      'No notification will go out through this channel from now on, not even urgent ones. Address and credentials have to be entered again for a new channel.';

  @override
  String get notifChDeleted => 'Channel deleted.';

  @override
  String get notifChRefused => 'Notification channel could not be saved.';

  @override
  String get notifChNeedsAdmin =>
      'An admin with the administration signed in manages the household channels (More → Administration).';

  @override
  String get notifChActive => 'Active';

  @override
  String get notifChInactive => 'Disabled';

  @override
  String get notifChPersonal => 'Personal channel';

  @override
  String get notifChNeverTested => 'Never tested';

  @override
  String notifChTestedOk(String when) {
    return 'Last success: $when';
  }

  @override
  String notifChTestedFailed(String when, String reason) {
    return 'Last attempt failed ($when): $reason';
  }

  @override
  String notifChTestFailed(String reason) {
    return 'Test failed: $reason';
  }

  @override
  String get notifChErrAuth =>
      'The service refused the sign-in. Check the token or credentials.';

  @override
  String get notifChErrNotFound => 'The service has no such address or topic.';

  @override
  String notifChErrStatus(String status) {
    return 'The service answered with HTTP $status.';
  }

  @override
  String notifChErrUnreachable(String code) {
    return 'The service cannot be reached ($code).';
  }

  @override
  String get notifChErrTimeout => 'The mail server took too long.';

  @override
  String get notifChErrTooLarge => 'The service\'s answer was too large.';

  @override
  String get notifChErrUnknown => 'The message did not arrive.';

  @override
  String get notifChGone => 'This channel no longer exists.';

  @override
  String get notifChPersonalRefused =>
      'Only its person changes a personal channel; deleting is possible.';

  @override
  String get notifChPrivateNetwork =>
      'The address is in a private network. The server allows that only with NOTIFICATION_ALLOW_PRIVATE_NETWORK=true set.';

  @override
  String get notifChNameMissing => 'Please enter a name.';

  @override
  String get notifChUrlMissing => 'Please enter the URL.';

  @override
  String get notifChUrlInvalid =>
      'The URL must start with http:// or https://.';

  @override
  String get notifChTopicMissing => 'Please enter a topic.';

  @override
  String get notifChTokenMissing => 'Please enter the token.';

  @override
  String get notifChLoginMissing => 'Please enter username and password.';

  @override
  String get notifChAddressInvalid => 'Please enter a valid email address.';

  @override
  String notifChTemplatePlaceholder(String placeholders) {
    return 'The template knows only these placeholders: $placeholders.';
  }

  @override
  String get notifChTemplateInvalid =>
      'Filled with sample values, the template is not valid JSON.';

  @override
  String get smtpTitle => 'Email (SMTP)';

  @override
  String get smtpEntry =>
      'Set up SMTP access for password resets and notifications.';

  @override
  String get smtpPurpose =>
      'Without an SMTP server, Yuvomi cannot send password reset links or notifications.';

  @override
  String get smtpConfigured => 'Set up: the server can send email.';

  @override
  String get smtpNotConfigured =>
      'Not set up yet: the SMTP host or the sender address is missing.';

  @override
  String get smtpHost => 'SMTP host';

  @override
  String get smtpPort => 'Port';

  @override
  String get smtpSecurity => 'Encryption';

  @override
  String get smtpSecuritySsl => 'SSL/TLS';

  @override
  String get smtpSecurityStarttls => 'STARTTLS';

  @override
  String get smtpSecurityNone => 'None';

  @override
  String get smtpUser => 'Username';

  @override
  String get smtpPassword => 'Password';

  @override
  String get smtpPasswordKeep => 'Leave empty to keep the stored password.';

  @override
  String get smtpFromAddress => 'Sender address';

  @override
  String get smtpFromName => 'Sender name';

  @override
  String get smtpFromEnvironment => 'Managed by an environment variable';

  @override
  String get smtpTest => 'Test connection';

  @override
  String get smtpSaved => 'Settings saved.';

  @override
  String get smtpTestSent => 'Test email sent successfully.';

  @override
  String get smtpTestNotConfigured =>
      'Enter the SMTP host and sender address first.';

  @override
  String get smtpTestAuth => 'The server rejected the username or password.';

  @override
  String get smtpTestConnection =>
      'The server cannot be reached at this host and port.';

  @override
  String get smtpTestTls =>
      'The encrypted connection failed. Check the encryption and the port.';

  @override
  String get smtpTestRejected =>
      'The server did not accept the test email. Check the sender address.';

  @override
  String get smtpTestUnknown => 'The test email could not be sent.';

  @override
  String get smtpTestNoRecipient =>
      'The test email goes to your own email address, which is still missing. Add it under “My profile”.';

  @override
  String get smtpOpenProfile => 'Open my profile';

  @override
  String smtpPortInvalid(int min, int max) {
    return 'Enter a port from $min to $max.';
  }

  @override
  String get smtpFromInvalid => 'Enter a valid email address.';

  @override
  String get smtpRefused => 'The email settings could not be saved.';

  @override
  String get smtpNeedsAdmin =>
      'Sending email is set up by an admin with the administration signed in (More → Administration).';

  @override
  String get notifChSetUpSmtp => 'Set up SMTP';

  @override
  String get wallDispTitle => 'Wall tablets';

  @override
  String get wallDispEntry =>
      'Create a wall tablet, pair a device and revoke its access.';

  @override
  String get wallDispLead =>
      'A wall tablet gets its own account that only this device can use. It is not a family member, it does not sign in, and it only sees what is visible to the household.';

  @override
  String get wallDispMore =>
      'Its overview follows the household default, or the standard layout if none is set. Wall mode does not follow it: it always shows the time, today\'s schedule, who\'s up today and the weather.';

  @override
  String wallDispAreas(String areas) {
    return 'It shows $areas.';
  }

  @override
  String get wallDispStepCode =>
      'Add a wall tablet here and generate a pairing code.';

  @override
  String get wallDispStepOpen =>
      'On the tablet, open this address and type the code in there:';

  @override
  String get wallDispEmpty => 'No wall tablet created yet.';

  @override
  String get wallDispCreate => 'Add wall tablet';

  @override
  String get wallDispNameLabel => 'Tablet name';

  @override
  String get wallDispNameHint =>
      'For example “Kitchen” or “Hallway” - only to tell them apart in this list.';

  @override
  String get wallDispPaired => 'Paired';

  @override
  String get wallDispNotPaired => 'Not paired yet';

  @override
  String get wallDispDeviceUnnamed => 'Unnamed device';

  @override
  String wallDispDeviceLastSeen(String when) {
    return 'Last seen: $when';
  }

  @override
  String get wallDispDeviceNeverSeen => 'Never connected';

  @override
  String wallDispDeviceRevokedAt(String when) {
    return 'Revoked: $when';
  }

  @override
  String get wallDispRevoke => 'Revoke';

  @override
  String get wallDispRemoveDevice => 'Remove';

  @override
  String get wallDispRevokeConfirm => 'End this device\'s access?';

  @override
  String get wallDispRevokeDetail =>
      'The tablet stops showing anything immediately. To use it again it has to be paired anew.';

  @override
  String get wallDispRemoveDeviceConfirm => 'Remove the entry for this device?';

  @override
  String get wallDispRemoveDeviceDetail =>
      'The entry disappears from the list for good. This cannot be undone.';

  @override
  String get wallDispRemoveDeviceActive =>
      'This device is still paired. Revoke it first.';

  @override
  String get wallDispScreensaverLabel => 'Show the photo screensaver';

  @override
  String get wallDispScreensaverHint =>
      'When nobody has touched this tablet for a while, it shows photos from Immich over the wall display. Off until you switch it on here. Takes effect once Immich is connected.';

  @override
  String wallDispScreensaverOn(String name) {
    return '$name shows the photo screensaver.';
  }

  @override
  String wallDispScreensaverOff(String name) {
    return '$name no longer shows the photo screensaver.';
  }

  @override
  String get wallDispIssueCode => 'Generate pairing code';

  @override
  String get wallDispCodeLabel => 'Pairing code';

  @override
  String get wallDispCodeHint =>
      'Valid for 15 minutes and works exactly once. Open /pair on the tablet and type it in there. It is shown only now.';

  @override
  String get wallDispCopy => 'Copy';

  @override
  String get wallDispCodeCopied => 'Copied';

  @override
  String get wallDispClose => 'Close';

  @override
  String wallDispDeleteConfirm(String name) {
    return 'Delete “$name”?';
  }

  @override
  String get wallDispDeleteDetail =>
      'The account and all paired devices are removed. This cannot be undone.';

  @override
  String get wallDispSettings => 'Device settings';

  @override
  String get wallDispSettingsHint =>
      'These choices apply only to this tablet. It picks up changes automatically while online; the clock and photo layout apply when the screensaver next starts.';

  @override
  String get wallDispSettingsLocal =>
      'Not saved here yet. The tablet keeps its local settings until you save.';

  @override
  String get wallDispNightLabel => 'Night hours';

  @override
  String get wallDispNightFrom => 'Dim from';

  @override
  String get wallDispNightUntil => 'Dim until';

  @override
  String wallDispHour(int hour) {
    return '$hour:00';
  }

  @override
  String get wallDispIdleLabel => 'Start the screensaver after';

  @override
  String wallDispMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String get wallDispClockLabel => 'Show the time on the screensaver';

  @override
  String get wallDispCoverLabel => 'Fill the screen with the photo';

  @override
  String wallDispSaved(String name) {
    return '“$name” saved.';
  }

  @override
  String wallDispCreated(String name) {
    return '“$name” created. Now issue a pairing code.';
  }

  @override
  String get wallDispRevoked => 'The device\'s access has ended.';

  @override
  String get wallDispRemoved => 'Entry removed.';

  @override
  String wallDispDeleted(String name) {
    return '“$name” deleted.';
  }

  @override
  String get wallDispGone => 'This wall tablet no longer exists.';

  @override
  String get wallDispDeviceGone => 'This device no longer exists.';

  @override
  String get wallDispRefused => 'The server did not accept that.';

  @override
  String get wallDispNeedsAdmin =>
      'Wall tablets are managed by an admin with the administration signed in (More → Administration).';

  @override
  String wallDispAreaList(String rest, String last) {
    return '$rest and $last';
  }

  @override
  String get taskVisibilityLabel => 'Visibility';

  @override
  String get taskVisibilityAll => 'All family members';

  @override
  String get taskVisibilityAssignees => 'Assignees only';

  @override
  String get taskVisibilityPrivate => 'Only me';

  @override
  String get taskVisibilityHint => 'Controls who can see this entry in Yuvomi.';

  @override
  String get taskVisibilityNobody =>
      'With no one assigned, only you can see this entry.';

  @override
  String get taskVisibilityPrivateAssigned =>
      'Only the person who created this entry can see it, the other assigned people cannot. Choose \"Assignees only\" if they should see it.';

  @override
  String get taskLockLabel => 'Lock editing';

  @override
  String get taskLockHint =>
      'Only you and administrators can change, archive or delete this task. Everyone else can still tick it off, comment on it and assign themselves.';

  @override
  String get taskLockedBadge => 'Locked';

  @override
  String get ownDefaultsTasks => 'New tasks';

  @override
  String get ownDefaultsTasksHint =>
      'Every new task you create starts with this, in the app and in the web app. You can change it in the task.';

  @override
  String get ownDefaultTaskVisibility => 'Default visibility';

  @override
  String get ownDefaultTaskLocked => 'Lock editing by default';

  @override
  String get ownDefaultTaskLockedHint =>
      'New tasks open with editing locked. You can unlock them when you create one.';

  @override
  String get taskRepeatLabel => 'Recurrence';

  @override
  String get taskRepeatNone => 'No recurrence';

  @override
  String taskRepeatFreq(String freq) {
    String _temp0 = intl.Intl.selectLogic(freq, {
      'daily': 'Daily',
      'weekly': 'Weekly',
      'monthly': 'Monthly',
      'yearly': 'Yearly',
      'other': 'Daily',
    });
    return '$_temp0';
  }

  @override
  String get taskRepeatFreqLabel => 'Frequency';

  @override
  String get taskRepeatEvery => 'Every';

  @override
  String taskRepeatUnit(String freq, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'days',
      one: 'day',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'weeks',
      one: 'week',
    );
    String _temp2 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'months',
      one: 'month',
    );
    String _temp3 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'years',
      one: 'year',
    );
    String _temp4 = intl.Intl.selectLogic(freq, {
      'daily': '$_temp0',
      'weekly': '$_temp1',
      'monthly': '$_temp2',
      'yearly': '$_temp3',
      'other': '',
    });
    return '$_temp4';
  }

  @override
  String taskRepeatDay(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      'MO': 'Mo',
      'TU': 'Tu',
      'WE': 'We',
      'TH': 'Th',
      'FR': 'Fr',
      'SA': 'Sa',
      'SU': 'Su',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get taskRepeatOnDays => 'On these days';

  @override
  String get taskRepeatLastDay => 'On the last day of the month';

  @override
  String get taskRepeatLastDayHint =>
      'This task stays due on the date you entered; the next run falls on the month end.';

  @override
  String get taskRepeatEnds => 'Ends';

  @override
  String get taskRepeatEndNever => 'Never';

  @override
  String get taskRepeatEndOnDate => 'On date';

  @override
  String get taskRepeatUntil => 'Ends on';

  @override
  String get taskRepeatFromCompletion => 'Repeat from completion';

  @override
  String get taskRepeatFromCompletionHint =>
      'The interval starts on the day you tick the task off, not on its due date.';

  @override
  String get taskRepeatSummaryFromCompletion => 'from completion';

  @override
  String taskRepeatSummaryUntil(String date) {
    return 'until $date';
  }

  @override
  String get taskRepeatForeign => 'Rule from another app';

  @override
  String get taskRepeatForeignHint =>
      'This recurrence cannot be changed in the app.';

  @override
  String get taskRepeatApply => 'Apply';

  @override
  String get taskRepeatRemove => 'Remove recurrence';

  @override
  String get taskRepeatIntervalInvalid => '1 to 99';

  @override
  String get taskRotationLabel => 'Rotation';

  @override
  String get taskRotationNone => 'No rotation';

  @override
  String get taskRotationRoundRobin => 'Take turns';

  @override
  String taskRotationSummary(String names) {
    return 'Take turns: $names';
  }

  @override
  String taskRotationNext(String name) {
    return 'next up: $name';
  }

  @override
  String get taskRotationPeople => 'People';

  @override
  String get taskRotationPoolHint =>
      'At least two people. The task goes round in this order.';

  @override
  String get taskRotationAdvancesHint =>
      'Somebody else ticks it off: the rotation still moves on.';

  @override
  String get taskRotationNeedsPool => 'Rotation needs at least two people.';

  @override
  String taskRotationMoveUp(String name) {
    return 'Move $name up';
  }

  @override
  String taskRotationMoveDown(String name) {
    return 'Move $name down';
  }

  @override
  String get taskRotationRemove => 'Remove rotation';

  @override
  String get taskCommentsLabel => 'Comments';

  @override
  String get taskCommentsEmpty => 'No comments yet.';

  @override
  String get taskCommentsLoadError => 'Comments could not be loaded.';

  @override
  String get taskCommentPlaceholder => 'Comment, @ to mention';

  @override
  String get taskCommentSubmit => 'Comment';

  @override
  String get taskCommentEdit => 'Edit comment';

  @override
  String get taskCommentDelete => 'Delete comment';

  @override
  String get taskCommentDeleteConfirm => 'Delete this comment?';

  @override
  String get taskCommentDeleted => 'Comment deleted.';

  @override
  String taskCommentEdited(String when) {
    return '$when · edited';
  }

  @override
  String get taskCommentUnknownAuthor => 'Unknown';

  @override
  String get taskCommentGone => 'This comment no longer exists.';

  @override
  String get taskCommentTaskGone =>
      'The task can no longer be seen on the server.';

  @override
  String get taskCommentNotAllowed =>
      'That is only possible with your own comments.';

  @override
  String get taskCommentSignedOut => 'This device has been signed out.';

  @override
  String get taskTagsLabel => 'Tags';

  @override
  String get taskTagsPlaceholder => 'Add tag';

  @override
  String get taskTagsHint =>
      'Confirm with Enter or comma. Tags sync with CalDAV task lists.';

  @override
  String taskTagRemove(String tag) {
    return 'Remove tag $tag';
  }

  @override
  String taskTagsMore(int count) {
    return '+$count';
  }

  @override
  String get taskTagFilterEmpty => 'No task carries all the chosen tags.';

  @override
  String get taskTagFilterLabel => 'Filter by tags';

  @override
  String get taskOrderChange => 'Reorder';

  @override
  String get taskOrderReset => 'Sort automatically';

  @override
  String taskOrderResetDone(String group) {
    return '\"$group\" is sorted automatically again.';
  }

  @override
  String get taskOrderNotAllowed =>
      'You can view the family order but not change it.';

  @override
  String get taskOrderApply => 'Apply';

  @override
  String get taskOrderHint =>
      'Hold the handle and drag to the new place. The order applies to the whole family.';

  @override
  String get taskOrderGone =>
      'One of these tasks no longer exists. Close the sheet and try again after syncing.';

  @override
  String taskOrderMove(String title) {
    return 'Move $title';
  }

  @override
  String get taskSyncTargetLabel => 'Reminders list';

  @override
  String get taskSyncTargetLocal => 'Store locally only';

  @override
  String get taskSyncTargetHint =>
      'Choose a reminder list to write this task to.';

  @override
  String get taskSyncTargetMirrored =>
      'This task already syncs with a reminder list. The list cannot be changed afterwards.';

  @override
  String get taskSyncTargetUnavailable =>
      'Previously selected list (no longer available)';

  @override
  String get ownTaskTarget => 'Default reminder list';

  @override
  String get ownTaskTargetHint =>
      'New tasks are assigned to this list. You can still pick a different target each time you create one.';

  @override
  String get ownTaskTargetUnavailable =>
      'Previously selected list (no longer available)';

  @override
  String get ownTaskTargetEmpty =>
      'No reminder list has been enabled for tasks yet. An admin decides which lists the household syncs - until then, new tasks stay in Yuvomi only.';

  @override
  String get ownTaskTargetOffline =>
      'The reminder lists can only be loaded with a connection to the server.';

  @override
  String get taskArchive => 'Archive task';

  @override
  String get taskArchivedDone => 'Task archived.';

  @override
  String get taskRestore => 'Restore task';

  @override
  String get taskRestoredDone => 'Task restored.';

  @override
  String get taskArchivedAtLabel => 'Archived on';

  @override
  String get taskArchiveTitle => 'Archived';

  @override
  String get taskArchiveLoadError => 'Tasks could not be loaded.';

  @override
  String get taskLoadErrorHint => 'Please check your connection and try again.';

  @override
  String get taskArchiveEmpty => 'Nothing is in the archive.';

  @override
  String get taskArchiveEmptyHint =>
      'Archived tasks leave the list and can be restored here.';

  @override
  String get taskArchiveNotAllowed =>
      'This task is locked. Only whoever created it can archive or restore it.';

  @override
  String get taskArchiveGone => 'This task no longer exists.';

  @override
  String get taskHistoryTitle => 'History';

  @override
  String get taskHistoryPerson => 'Filter by person';

  @override
  String get taskHistoryUnknownMember => 'No longer in the household';

  @override
  String get taskHistoryViaSync => 'Via sync';

  @override
  String get taskHistoryEmpty => 'Nothing recorded yet';

  @override
  String get taskHistoryEmptyPerson => 'Nothing recorded for this person';

  @override
  String get taskHistoryEmptyDescription =>
      'This is where you see who did which task, and when.';

  @override
  String get taskHistoryEmptyHint =>
      'Recording starts now - nothing wrote down what was completed before.';

  @override
  String get taskHistoryLoadError => 'History could not be loaded';

  @override
  String get taskHistoryLoadMore => 'Show more';

  @override
  String get taskHistorySeries => 'Last completed';

  @override
  String get taskHistorySeriesEmpty => 'Never completed yet';

  @override
  String get taskHistorySeriesLoadError => 'Could not be loaded';

  @override
  String taskHistoryTickedBy(String name) {
    return 'ticked off by $name';
  }

  @override
  String get taskTagsManage => 'Manage tags';

  @override
  String get taskTagsManageHint =>
      'Renaming applies to every task you can see. Renaming onto an existing tag merges the two.';

  @override
  String get taskTagsNone => 'No tags yet.';

  @override
  String taskTagUsage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks',
      one: '$count task',
    );
    return '$_temp0';
  }

  @override
  String taskTagRename(String tag) {
    return 'Rename tag $tag';
  }

  @override
  String taskTagRemoveEverywhere(String tag) {
    return 'Remove tag $tag everywhere';
  }

  @override
  String taskTagRemoveConfirm(int count, String tag) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remove $tag from $count tasks?',
      one: 'Remove $tag from $count task?',
    );
    return '$_temp0';
  }

  @override
  String taskTagsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks updated',
      one: '$count task updated',
    );
    return '$_temp0';
  }

  @override
  String taskTagRemovedFrom(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tag removed from $count tasks',
      one: 'Tag removed from $count task',
    );
    return '$_temp0';
  }

  @override
  String taskTagsSkippedLocked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count locked tasks skipped.',
      one: '$count locked task skipped.',
    );
    return '$_temp0';
  }

  @override
  String get taskTagName => 'Name';

  @override
  String get taskTagsLoadError => 'The tags could not be loaded.';

  @override
  String get taskTagGone => 'No task carries this tag any more.';

  @override
  String get taskTagNotAllowed =>
      'Only whoever may edit tasks can manage tags.';

  @override
  String get categoryManagerTitle => 'Manage categories';

  @override
  String get categoryManagerHint => 'Add, rename, reorder or delete.';

  @override
  String get categoryManagerNew => 'New category';

  @override
  String get categoryManagerAdd => 'Add';

  @override
  String get categoryManagerRenamePrompt => 'New name';

  @override
  String categoryManagerRenameNamed(String name) {
    return 'Rename $name';
  }

  @override
  String categoryManagerDeleteNamed(String name) {
    return 'Delete category $name';
  }

  @override
  String categoryManagerDeleteConfirm(String name) {
    return 'Delete category “$name”?';
  }

  @override
  String get taskCategoryDeleteDetail =>
      'Deleting only works while the category is not assigned anywhere, so existing entries keep their assignment. The category itself does not come back.';

  @override
  String get categoryManagerAdded => 'Category added';

  @override
  String get categoryManagerRenamed => 'Category renamed';

  @override
  String get categoryManagerDeleted => 'Category deleted';

  @override
  String categoryManagerInUse(int count) {
    return 'This category is still in use ($count).';
  }

  @override
  String get categoryManagerLast => 'The last category can\'t be deleted.';

  @override
  String get categoryManagerExists => 'This category already exists.';

  @override
  String get categoryManagerGone => 'This category no longer exists.';

  @override
  String get categoryManagerLoadError => 'The categories could not be loaded.';

  @override
  String get taskCategoryNotAllowed =>
      'Only whoever may edit tasks can manage categories.';

  @override
  String get taskDocumentsTitle => 'Documents';

  @override
  String get taskDocumentsEmpty => 'Nothing attached yet';

  @override
  String get taskDocumentsLoadFailed => 'Documents could not be loaded.';

  @override
  String taskDocumentRemove(String name) {
    return 'Remove $name';
  }

  @override
  String get taskDocumentsFolder => 'Tasks';

  @override
  String get taskDocumentUploadTitle => 'Upload file';

  @override
  String get taskDocumentsAdd => 'Attach document';

  @override
  String taskDocumentUploadHint(String folder) {
    return 'The document then lies under “Documents” in the folder “$folder” and is visible like the task.';
  }

  @override
  String get taskDocumentNoDocuments =>
      'Documents on tasks need access to documents.';

  @override
  String get taskDocumentLocked =>
      'This task is locked. Only whoever created it can attach and remove documents.';

  @override
  String get shoppingCategoryDeleteDetail =>
      'Items in this category are not lost, they move to the first remaining category. The assignment is gone afterwards, and the last category cannot be deleted.';

  @override
  String get shoppingCategoryNotAllowed =>
      'Only whoever may edit shopping can manage categories.';

  @override
  String get shoppingOrderHint =>
      'Hold the handle and drag to the new place. The order applies to the whole family; checked items stay behind.';

  @override
  String get shoppingOrderNotAllowed =>
      'Only whoever may edit shopping can change the order.';

  @override
  String get shoppingStoresTitle => 'Manage shops';

  @override
  String get shoppingStoresHint =>
      'The shops you buy at. A price without a shop answers only half the question.';

  @override
  String get shoppingStoreNew => 'New shop';

  @override
  String shoppingStoreDeleteConfirm(String name) {
    return 'Delete shop “$name”?';
  }

  @override
  String get shoppingStoreDeleteDetail =>
      'Items from this shop stay, and so do their prices - only the shop assignment is empty afterwards. There is no replacement shop.';

  @override
  String get shoppingStoreAdded => 'Shop added';

  @override
  String get shoppingStoreRenamed => 'Shop renamed';

  @override
  String get shoppingStoreDeleted => 'Shop deleted';

  @override
  String shoppingStoreDeleteNamed(String name) {
    return 'Delete shop $name';
  }

  @override
  String shoppingStoreRenameNamed(String name) {
    return 'Rename shop $name';
  }

  @override
  String get shoppingStoreExists =>
      'This shop already exists. Choose a different name.';

  @override
  String get shoppingStoreGone => 'This shop no longer exists.';

  @override
  String get shoppingStoresLoadError => 'The shops could not be loaded.';

  @override
  String get shoppingStoreNotAllowed =>
      'Only whoever may edit shopping can manage shops.';

  @override
  String get shoppingPriceLabel => 'Price';

  @override
  String get shoppingStoreLabel => 'Shop';

  @override
  String get shoppingStoreNone => 'No shop';

  @override
  String get shoppingStoreAddEntry => 'New shop …';

  @override
  String shoppingPriceInvalid(String example) {
    return 'Enter digits and one decimal separator only, for example $example';
  }

  @override
  String get shoppingLastPurchased => 'Last purchased';

  @override
  String shoppingLastPurchasedLine(String price, String store, String date) {
    return '$price · $store · $date';
  }

  @override
  String shoppingLastPurchasedLineNoStore(String price, String date) {
    return '$price · $date';
  }

  @override
  String get shoppingDuplicateList => 'Duplicate list';

  @override
  String shoppingDuplicateTitle(String name) {
    return 'Duplicate \"$name\"';
  }

  @override
  String get shoppingDuplicateName => 'New list name';

  @override
  String shoppingDuplicateDefaultName(String name) {
    return '$name - Copy';
  }

  @override
  String get shoppingDuplicateResetChecked => 'Reset checked state';

  @override
  String get shoppingDuplicateKeepQuantities => 'Keep quantities';

  @override
  String get shoppingDuplicateKeepNotes => 'Keep notes & links';

  @override
  String get shoppingDuplicateSubmit => 'Duplicate';

  @override
  String get shoppingDuplicateError => 'The list could not be duplicated.';

  @override
  String get shoppingNameRequired => 'Name is required';

  @override
  String get shoppingSendList => 'Send list';

  @override
  String get shoppingSendTitle => 'Send shopping list';

  @override
  String shoppingSendDescription(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count open items will go to the member you pick.',
      one: '$count open item will go to the member you pick.',
    );
    return '$_temp0';
  }

  @override
  String get shoppingSendRecipient => 'Recipient';

  @override
  String get shoppingSendSnapshotHint =>
      'This sends the list as it stands now. Anything ticked off later will not be in the email.';

  @override
  String get shoppingSendSubmit => 'Send';

  @override
  String shoppingSendSent(String name) {
    return 'Shopping list sent to $name.';
  }

  @override
  String get shoppingSendEmpty => 'This list has no open items.';

  @override
  String get shoppingSendNoRecipients =>
      'No household member has an email address on file.';

  @override
  String get shoppingSendNoEmail => 'This member has no email address on file.';

  @override
  String get shoppingSendSmtpMissing =>
      'SMTP is not set up yet. Configure it in Settings first.';

  @override
  String get shoppingSendError => 'The list could not be sent.';

  @override
  String get shoppingListActionNotAllowed =>
      'Only whoever may edit shopping can do this.';

  @override
  String get shoppingRecipientsLoadError =>
      'The recipients could not be loaded.';

  @override
  String get iconPickerTitle => 'Choose icon';

  @override
  String get iconPickerSearchLabel => 'Search icons';

  @override
  String get iconPickerSearchHint => 'Search in English, e.g. film';

  @override
  String get iconPickerNoResults => 'No icon found.';

  @override
  String get iconPickerClear => 'No icon';

  @override
  String get scheduleTypeIcon => 'Icon';

  @override
  String get scheduleTypeChooseIcon => 'Choose icon';

  @override
  String get eventIconGroupGeneral => 'General';

  @override
  String get eventIconCalendar => 'Calendar';

  @override
  String get eventIconAlarm => 'Alarm';

  @override
  String get eventIconClock => 'Clock';

  @override
  String get eventIconBell => 'Reminder';

  @override
  String get eventIconLocation => 'Location';

  @override
  String get eventIconStar => 'Favorite';

  @override
  String get eventIconFlag => 'Flag';

  @override
  String get eventIconTarget => 'Goal';

  @override
  String get eventIconFlame => 'Important';

  @override
  String get eventIconGroupHealth => 'Health & Sports';

  @override
  String get eventIconTooth => 'Dentist';

  @override
  String get eventIconHospital => 'Hospital';

  @override
  String get eventIconDoctor => 'Doctor';

  @override
  String get eventIconVaccine => 'Vaccination';

  @override
  String get eventIconMedicine => 'Medicine';

  @override
  String get eventIconBandage => 'Bandage';

  @override
  String get eventIconHealth => 'Health';

  @override
  String get eventIconActivity => 'Activity';

  @override
  String get eventIconHaircut => 'Hairdresser';

  @override
  String get eventIconSports => 'Sports';

  @override
  String get eventIconTrophy => 'Competition';

  @override
  String get eventIconGroupTransport => 'Mobility & Travel';

  @override
  String get eventIconCar => 'Car';

  @override
  String get eventIconBus => 'Bus';

  @override
  String get eventIconTrain => 'Train';

  @override
  String get eventIconPlane => 'Travel';

  @override
  String get eventIconFlight => 'Flight';

  @override
  String get eventIconFuel => 'Refuel';

  @override
  String get eventIconNavigation => 'Navigation';

  @override
  String get eventIconBike => 'Bike';

  @override
  String get eventIconGroupWork => 'Work & Education';

  @override
  String get eventIconWork => 'Work';

  @override
  String get eventIconLaptop => 'Laptop';

  @override
  String get eventIconPresentation => 'Presentation';

  @override
  String get eventIconSchool => 'School';

  @override
  String get eventIconEducation => 'Education';

  @override
  String get eventIconReading => 'Reading';

  @override
  String get eventIconStudy => 'Study';

  @override
  String get eventIconCalculator => 'Calculator';

  @override
  String get eventIconGroupFood => 'Food & Drinks';

  @override
  String get eventIconMeal => 'Meal';

  @override
  String get eventIconCooking => 'Cooking';

  @override
  String get eventIconCoffee => 'Coffee';

  @override
  String get eventIconCake => 'Birthday';

  @override
  String get eventIconPizza => 'Pizza';

  @override
  String get eventIconWine => 'Wine';

  @override
  String get eventIconBeer => 'Bar';

  @override
  String get eventIconGroupShopping => 'Shopping & Finance';

  @override
  String get eventIconShopping => 'Shopping';

  @override
  String get eventIconGroceries => 'Groceries';

  @override
  String get eventIconGift => 'Gift';

  @override
  String get eventIconCard => 'Card';

  @override
  String get eventIconWallet => 'Wallet';

  @override
  String get eventIconSavings => 'Savings';

  @override
  String get eventIconBank => 'Bank';

  @override
  String get eventIconGroupLeisure => 'Leisure & Entertainment';

  @override
  String get eventIconMusic => 'Music';

  @override
  String get eventIconMovie => 'Movie';

  @override
  String get eventIconTicket => 'Ticket';

  @override
  String get eventIconGame => 'Game';

  @override
  String get eventIconPhoto => 'Photo';

  @override
  String get eventIconParty => 'Party';

  @override
  String get eventIconGroupFamily => 'Family & Pets';

  @override
  String get eventIconFamily => 'Family';

  @override
  String get eventIconBaby => 'Baby';

  @override
  String get eventIconDog => 'Dog';

  @override
  String get eventIconCat => 'Cat';

  @override
  String get eventIconPet => 'Pet';

  @override
  String get eventIconGroupHome => 'Home & Household';

  @override
  String get eventIconHome => 'Home';

  @override
  String get eventIconBuilding => 'Building';

  @override
  String get eventIconRepair => 'Repair';

  @override
  String get eventIconMaintenance => 'Maintenance';

  @override
  String get eventIconCleaning => 'Cleaning';

  @override
  String get eventIconFurniture => 'Furniture';

  @override
  String get eventIconLaundry => 'Laundry';

  @override
  String get eventIconGroupNature => 'Nature & Miscellaneous';

  @override
  String get eventIconLeaf => 'Nature';

  @override
  String get eventIconTree => 'Tree';

  @override
  String get eventIconFlower => 'Flower';

  @override
  String get eventIconSun => 'Day';

  @override
  String get eventIconMoon => 'Night';

  @override
  String get eventIconWeather => 'Weather';

  @override
  String get eventIconField => 'Icon';

  @override
  String get eventColorField => 'Colour';

  @override
  String get eventColorInherit => 'Colour of the assigned person';

  @override
  String get eventColorInheritHint =>
      'The event gets no colour of its own and takes the one of the person it is assigned to. With nobody assigned, the calendar\'s colour applies.';

  @override
  String get eventCountdownToggle => 'Count down on the overview';

  @override
  String get eventCountdownHint =>
      'Shows on the overview how long there is to go, only in Yuvomi, not at your calendar provider.';

  @override
  String get eventCountdownDetail => 'Counts down on the overview';

  @override
  String get appLockTitle => 'App lock';

  @override
  String get appLockOff => 'Off';

  @override
  String appLockAfterMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'After $count minutes in the background',
      one: 'After 1 minute in the background',
    );
    return '$_temp0';
  }

  @override
  String get appLockAfterHour => 'After 1 hour in the background';

  @override
  String get appLockSwitch => 'Lock the app';

  @override
  String get appLockSwitchHint =>
      'Asks for fingerprint, face or the lock of the device when the app starts or was in the background for a while.';

  @override
  String get appLockNoDeviceLock =>
      'For this the device needs a screen lock (PIN, pattern or password). Set one up in the settings of the device.';

  @override
  String get appLockUnsupported =>
      'This device cannot do it: the app lock needs Android 11 or later.';

  @override
  String get appLockTimeTitle => 'Lock after';

  @override
  String get appLockTimeHint =>
      'This long the app may be in the background without asking. After a restart it always asks.';

  @override
  String get appLockStillShown =>
      'Notifications and the widget on the home screen still show what is due.';

  @override
  String get appLockStillShownNoWidget =>
      'Notifications still show what is due.';

  @override
  String get appLockLocked => 'The app is locked.';

  @override
  String get appLockUnlock => 'Unlock';

  @override
  String get appLockPromptUnlock => 'Unlock the app';

  @override
  String get appLockPromptOn => 'Turn on the app lock';

  @override
  String get appLockPromptOff => 'Turn off the app lock';

  @override
  String get appLockLockout =>
      'Too many tries. The device lets nobody in right now; try again later.';

  @override
  String get appLockUnavailable =>
      'The device could not ask just now. Try again.';

  @override
  String get budgetIncome => 'Income';

  @override
  String get budgetExpenses => 'Expenses';

  @override
  String get budgetBalance => 'Balance';

  @override
  String budgetPendingLine(int count, String amount) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count expected entries: $amount',
      one: '1 expected entry: $amount',
    );
    return '$_temp0';
  }

  @override
  String get budgetScopeMine => 'Mine';

  @override
  String get budgetScopeHousehold => 'Household';

  @override
  String get budgetPreviousMonth => 'Previous month';

  @override
  String get budgetNextMonth => 'Next month';

  @override
  String get budgetThisMonth => 'To the current month';

  @override
  String get budgetAllCategories => 'All';

  @override
  String get budgetMonthEmpty => 'No entries in this month.';

  @override
  String get budgetPrivate => 'Private';

  @override
  String get budgetNoCategory => 'No category';

  @override
  String get budgetExpected => 'Expected';

  @override
  String get budgetSeries => 'Series';

  @override
  String get budgetSubscription => 'Subscription';

  @override
  String get budgetTransfer => 'Transfer';

  @override
  String get budgetDetailDate => 'Date';

  @override
  String get budgetDetailCategory => 'Category';

  @override
  String get budgetDetailAccount => 'Account';

  @override
  String get budgetDetailResponsible => 'Responsible';

  @override
  String get budgetDetailCreator => 'Entered by';

  @override
  String get budgetDetailVisibility => 'Visible to';

  @override
  String get budgetVisibilityShared => 'Everyone in the household';

  @override
  String get budgetVisibilitySharedAmount => 'Others see only date and amount';

  @override
  String get budgetVisibilityPrivate => 'Only me';

  @override
  String get budgetAttachmentsHidden =>
      'This account does not see receipts because it may not read the documents.';

  @override
  String budgetRepeatWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count weeks',
      one: 'Every week',
    );
    return '$_temp0';
  }

  @override
  String budgetRepeatMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count months',
      one: 'Every month',
    );
    return '$_temp0';
  }

  @override
  String budgetRepeatYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count years',
      one: 'Every year',
    );
    return '$_temp0';
  }

  @override
  String get budgetExpectedHint =>
      'Expected: counts in no sum until it is booked.';

  @override
  String get budgetSubscriptionHint =>
      'Expected payment of a subscription: counts in no sum.';

  @override
  String get budgetHiddenHint =>
      'You see only the date and amount of this entry.';

  @override
  String get budgetFailOffline =>
      'This needs a connection to the server. Without network the app shows the current month.';

  @override
  String get budgetFailUnanswered => 'The server did not answer.';

  @override
  String get budgetFailNoAccess => 'This account may not read the budget.';

  @override
  String get budgetSearch => 'Search';

  @override
  String get budgetSearchHint => 'Titles in all months';

  @override
  String get budgetSearchEmpty => 'No entry found.';

  @override
  String budgetSearchTruncated(int count) {
    return 'Showing the newest $count hits.';
  }

  @override
  String get budgetStats => 'Report';

  @override
  String get budgetRangeWeek => 'Week';

  @override
  String get budgetRangeMonth => 'Month';

  @override
  String get budgetRangeYear => 'Year';

  @override
  String get budgetEarlier => 'Earlier';

  @override
  String get budgetLater => 'Later';

  @override
  String budgetCompared(String amount) {
    return 'Period before: $amount';
  }

  @override
  String get budgetChart => 'Income and expenses over time';

  @override
  String get budgetExpensesByCategory => 'Expenses by category';

  @override
  String get budgetIncomeByCategory => 'Income by category';

  @override
  String get budgetStatsEmpty => 'Nothing is booked in this period.';

  @override
  String get budgetNew => 'New entry';

  @override
  String get budgetEdit => 'Edit';

  @override
  String get budgetExpense => 'Expense';

  @override
  String get budgetIncomeOne => 'Income';

  @override
  String get budgetAmount => 'Amount';

  @override
  String get budgetTitle => 'Title';

  @override
  String get budgetSubcategory => 'Subcategory';

  @override
  String get budgetNoAccount => 'No account';

  @override
  String get budgetOtherAccount => 'An account the app does not show';

  @override
  String get budgetRepeat => 'Recurring';

  @override
  String get budgetEvery => 'Every';

  @override
  String get budgetWeeks => 'weeks';

  @override
  String get budgetMonths => 'months';

  @override
  String get budgetYears => 'years';

  @override
  String get budgetConfirmEach => 'Book only after confirmation';

  @override
  String get budgetConfirmEachHint =>
      'Each entry of the series stands as expected and only counts once you book it.';

  @override
  String get budgetRhythmHint =>
      'A changed rhythm applies to the whole series from today on.';

  @override
  String get budgetSeriesEndHint =>
      'Without repeating, the series ends. What it already created stays.';

  @override
  String get budgetOccurrence => 'Part of a series';

  @override
  String get budgetOccurrenceHint =>
      'Part of a series. Change the rhythm at its first entry.';

  @override
  String get budgetScopeSave => 'Entry of a series';

  @override
  String get budgetScopeEntry => 'Only this entry';

  @override
  String get budgetScopeComing => 'Change all future occurrences';

  @override
  String get budgetScopeSaveNote =>
      'Changes apply from today on. Entries already booked, the first one included, keep their values. Only visibility applies to the whole series.';

  @override
  String get budgetScopeDelete => 'Delete an entry of a series';

  @override
  String get budgetScopeWhole => 'Delete entire series';

  @override
  String get budgetDeleteFirstHint =>
      'This is the first entry of the series. Here “Only this entry” also ends the series: no new entries are added, those already created stay as single entries.';

  @override
  String get budgetDeleteTitle => 'Delete this entry?';

  @override
  String get budgetBook => 'Book';

  @override
  String get budgetBookTitle => 'Confirm booking';

  @override
  String get budgetFaultTitle => 'Enter a title of at most 200 characters.';

  @override
  String get budgetFaultAmount =>
      'Enter an amount above zero with at most two decimal places.';

  @override
  String get budgetFaultCategory => 'Choose a category.';

  @override
  String get budgetFaultCount => 'The interval lies between 1 and 99.';

  @override
  String get budgetWriteOffline =>
      'This needs a connection to the server. What you entered stays.';

  @override
  String get budgetWriteReadOnly => 'You may only read the budget.';

  @override
  String get budgetWriteNotOwner =>
      'This is not your entry. Only who entered it can change it.';

  @override
  String get budgetWriteGone => 'The entry no longer exists.';

  @override
  String get budgetWriteBooked => 'The entry is booked already.';

  @override
  String get budgetWriteDate => 'The server does not take the date.';

  @override
  String get budgetWriteStartTooEarly =>
      'The start day cannot lie in a month before the first entry of the series.';

  @override
  String get budgetWriteCategory =>
      'The category no longer exists. Choose another one.';

  @override
  String get budgetWriteAccount =>
      'The account no longer exists or does not fit. Choose another one.';

  @override
  String get budgetWriteRefused =>
      'The server does not take the entry like this.';

  @override
  String get inventoryBookingAdd => 'Add booking';

  @override
  String get inventoryBookingLink => 'Link a booking';

  @override
  String get inventoryBookingPick => 'Select a booking';

  @override
  String get inventoryBookingNone =>
      'No booked entries this month. Entries of a series are linked through their first entry.';

  @override
  String get inventoryBookingRole => 'Role';

  @override
  String get inventoryBookingsEmpty => 'No bookings linked yet.';

  @override
  String get inventoryBookingUnlink => 'Unlink';

  @override
  String inventoryBookingChosen(String title) {
    return 'Will link: $title';
  }

  @override
  String get inventoryBookingPriceHint =>
      'If the purchase price stays empty, the server takes the amount of the booking.';

  @override
  String get inventoryFailBookingLinked =>
      'This booking is already linked in this role.';

  @override
  String get inventoryBookingOffline =>
      'Linking bookings needs a connection to the server.';

  @override
  String get budgetAccounts => 'Accounts';

  @override
  String get budgetNetWorth => 'Net worth';

  @override
  String budgetNetWorthApprox(String date) {
    return 'Converted at rates from $date';
  }

  @override
  String get budgetNetWorthPerCurrency =>
      'No exchange rate: total per currency';

  @override
  String get budgetNetWorthNote => 'All active accounts, as of today';

  @override
  String get budgetAccountsShowArchived => 'Show archived';

  @override
  String get budgetAccountsHideArchived => 'Hide archived';

  @override
  String get budgetAccountArchived => 'Archived';

  @override
  String budgetAccountAvailable(String amount) {
    return 'Available $amount';
  }

  @override
  String get budgetAccountStartingBalance => 'Starting balance';

  @override
  String get budgetAccountStartingHint =>
      'Balance at the start. Can be negative (e.g. credit card).';

  @override
  String get budgetAccountBank => 'Bank';

  @override
  String get budgetAccountLimit => 'Credit limit';

  @override
  String get budgetAccountLimitHint =>
      'The card\'s agreed limit. The available amount is derived from it.';

  @override
  String get budgetAccountStatement => 'Show transactions';

  @override
  String get budgetAccountNew => 'New account';

  @override
  String get budgetAccountEdit => 'Edit account';

  @override
  String get budgetAccountName => 'Account name';

  @override
  String get budgetAccountNameHint => 'e.g. Checking';

  @override
  String get budgetAccountType => 'Account type';

  @override
  String get budgetAccountArchive => 'Archive';

  @override
  String get budgetAccountRestore => 'Restore';

  @override
  String get budgetAccountArchivedDone => 'Account archived';

  @override
  String get budgetAccountRestoredDone => 'Account restored';

  @override
  String budgetAccountDeleteTitle(String name) {
    return 'Delete the account “$name”?';
  }

  @override
  String budgetAccountDeleteEntries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The $count entries stay but will',
      one: 'The entry stays but will',
    );
    return '$_temp0 no longer belong to any account. The balance and account type cannot be restored.';
  }

  @override
  String get budgetAccountDeleteEmpty => 'No entry is booked on this account.';

  @override
  String budgetAccountDeleted(String name) {
    return 'Account “$name” deleted';
  }

  @override
  String get budgetAccountsEmpty => 'No accounts yet';

  @override
  String get budgetAccountsEmptyHint =>
      'Add accounts like checking or savings to track your balances.';

  @override
  String get budgetAccountFaultName =>
      'Give the account a name of at most 100 characters.';

  @override
  String get budgetAccountFaultBalance =>
      'Enter the starting balance as an amount, e.g. 1,250.00 or -80.';

  @override
  String get budgetAccountFaultLimit =>
      'The credit limit is an amount from zero.';

  @override
  String get budgetAccountHasTransfers =>
      'The account has transfers and cannot be deleted. Archive it instead.';

  @override
  String get budgetAccountTypeChecking => 'Checking';

  @override
  String get budgetAccountTypeSavings => 'Savings';

  @override
  String get budgetAccountTypeCash => 'Cash';

  @override
  String get budgetAccountTypeCredit => 'Credit card';

  @override
  String get budgetAccountTypeInvestment => 'Investment';

  @override
  String get budgetAccountTypeOther => 'Other';

  @override
  String get budgetAccountGone => 'The account no longer exists.';

  @override
  String get budgetAccountStatementOffline =>
      'The account statement needs a connection to the server.';

  @override
  String get budgetExport => 'Share as CSV';

  @override
  String get budgetExportOffline =>
      'The export needs a connection to the server.';

  @override
  String get budgetExportNoApp => 'No app on this device takes the file.';

  @override
  String get budgetExportFailed => 'The month could not be shared.';

  @override
  String budgetReceiptName(String title, String date) {
    return 'Receipt: $title ($date)';
  }

  @override
  String get budgetReceiptFolder => 'Receipts';

  @override
  String get budgetReceiptsHint => 'Receipt or invoice for this transaction.';

  @override
  String get budgetReceiptNoDocuments =>
      'Receipts are documents, and this account may not read the documents.';

  @override
  String get budgetPlan => 'Plan';

  @override
  String get budgetPlanCategories => 'Category budgets';

  @override
  String get budgetPlanAdd => 'Set category budget';

  @override
  String get budgetPlanSavingsSet => 'Set a savings goal';

  @override
  String get budgetPlanSavingsSetHint =>
      'Set a monthly savings goal and track your progress';

  @override
  String get budgetPlanSavings => 'Savings goal';

  @override
  String get budgetPlanSavingsMet => 'Goal reached';

  @override
  String get budgetPlanSavingsNegative => 'In the red this month';

  @override
  String budgetPlanSavingsShort(String amount) {
    return '$amount to go';
  }

  @override
  String get budgetPlanSavingsHint =>
      'The savings goal compares your planned savings with this month’s income minus expenses.';

  @override
  String get budgetPlanEmpty => 'No budgets yet';

  @override
  String get budgetPlanEmptyHint =>
      'Set a monthly budget per category to keep spending in check.';

  @override
  String budgetPlanOverBy(String amount) {
    return '$amount over budget';
  }

  @override
  String budgetPlanLeft(String amount) {
    return '$amount left';
  }

  @override
  String get budgetPlanAllSet => 'Every category already has a budget.';

  @override
  String get budgetPlanAmount => 'Monthly amount';

  @override
  String get budgetPlanSaved => 'Budget saved';

  @override
  String get budgetPlanRemoved => 'Budget removed';

  @override
  String get budgetPlanHistoric =>
      'Measured against your current plan. Yuvomi does not record what the plan was in an earlier month.';

  @override
  String budgetPlanOf(String actual, String planned) {
    return '$actual / $planned';
  }

  @override
  String get budgetPlanRemove => 'Remove';

  @override
  String get budgetPlanAmountInvalid => 'The amount must be greater than zero.';

  @override
  String get budgetPlanOffline => 'The plan needs a connection to the server.';

  @override
  String get budgetTransferFrom => 'From account';

  @override
  String get budgetTransferTo => 'To account';

  @override
  String get budgetTransferChooseAccounts => 'Choose two different accounts.';

  @override
  String get budgetTransferArchived => 'Choose active accounts for a transfer.';

  @override
  String get budgetTransferCurrency =>
      'Choose accounts with the same currency. Currency exchange is not supported.';

  @override
  String budgetTransferTitle(String from, String to) {
    return 'Transfer $from → $to';
  }

  @override
  String budgetTransferTitleEmpty(String title) {
    return 'Without a title: “$title”';
  }

  @override
  String get budgetTransferDeleteTitle => 'Delete both sides of this transfer?';

  @override
  String get budgetTransferDeleteDetail =>
      'Both linked entries are deleted and both balances are recalculated.';

  @override
  String get budgetTransfers => 'Transfers';

  @override
  String get budgetTransfersOut => 'Outgoing';

  @override
  String get budgetTransfersIn => 'Incoming';

  @override
  String budgetDetailTransfer(String from, String to) {
    return '$from → $to';
  }

  @override
  String get budgetReceiptsOffline =>
      'Attaching and detaching receipts needs a connection to the server.';

  @override
  String get budgetCategories => 'Categories';

  @override
  String get budgetCategoriesHint =>
      'Tap a category for its subcategories. Drag to sort.';

  @override
  String get budgetSubcategories => 'Subcategories';

  @override
  String get budgetSubcategoriesNone => 'No subcategories';

  @override
  String get budgetSubcategoryNew => 'New subcategory';

  @override
  String get budgetSubcategoryEdit => 'Edit subcategory';

  @override
  String get budgetCategoryBuiltIn =>
      'The server names a built-in category in the language of the app. Another name would show nowhere, so it cannot be renamed.';

  @override
  String get budgetSubcategoryBuiltIn =>
      'The server names a built-in subcategory in the language of the app. Another name would show nowhere, so it cannot be renamed.';

  @override
  String get budgetCategoryDeleteDetail =>
      'Deleting only works while the category is not assigned anywhere, so entries keep their assignment. All of its subcategories go with it, though.';

  @override
  String get budgetSubcategoryDeleteDetail =>
      'Deleting only works while the subcategory is not assigned anywhere, so the entries using it stay untouched. The subcategory itself does not come back.';

  @override
  String budgetSubcategoryDeleteTitle(String name) {
    return 'Delete subcategory \"$name\"?';
  }

  @override
  String budgetSubcategoryInUse(int count) {
    return 'This subcategory is still in use ($count).';
  }

  @override
  String get budgetSubcategoryLast => 'The last subcategory can\'t be deleted.';

  @override
  String get budgetSubcategoryExists => 'This subcategory already exists.';

  @override
  String get budgetLoans => 'Loans';

  @override
  String get budgetLoansEmpty => 'No loans yet.';

  @override
  String get budgetLoansOffline => 'Loans need a connection to the server.';

  @override
  String get budgetLoanGone => 'This loan no longer exists.';

  @override
  String get budgetLoanBorrowed => 'Borrowed';

  @override
  String get budgetLoanLent => 'Lent out';

  @override
  String get budgetLoanRemainingPrincipal => 'Outstanding balance';

  @override
  String get budgetLoanOwedToYou => 'Still owed to you';

  @override
  String get budgetLoanStillToPay => 'Still to pay';

  @override
  String get budgetLoanRemainingAmount => 'Remaining';

  @override
  String budgetLoanRemainingOf(String total) {
    return 'of $total';
  }

  @override
  String get budgetLoanPaidAmount => 'Paid';

  @override
  String get budgetLoanReceivedAmount => 'Received back';

  @override
  String get budgetLoanPrincipalAmount => 'Loan amount';

  @override
  String get budgetLoanAmount => 'Total amount';

  @override
  String get budgetLoanRemainingInstallments => 'Installments left';

  @override
  String budgetLoanRemainingInstallmentsForecast(int forecast, int plan) {
    return '$forecast (plan: $plan)';
  }

  @override
  String budgetLoanInstallmentMeta(int paid, int total) {
    return '$paid of $total installments paid';
  }

  @override
  String budgetLoanNextDue(String month) {
    return 'Next: $month';
  }

  @override
  String budgetLoanProjectedEnd(String month) {
    return 'Projected end: $month';
  }

  @override
  String get budgetLoanPaidStatus => 'Paid';

  @override
  String get budgetLoanBookInstallment => 'Record payment';

  @override
  String get budgetLoanReceiveRepayment => 'Repayment received';

  @override
  String budgetLoanMonthlyRate(String amount) {
    return '$amount/month';
  }

  @override
  String budgetLoanRateFixed(String rate) {
    return '$rate fixed';
  }

  @override
  String budgetLoanRateVariable(String rate) {
    return '$rate variable';
  }

  @override
  String budgetLoanRateFixedThenVariable(
    String fixed,
    String until,
    String variable,
  ) {
    return '$fixed until $until, then $variable (forecast)';
  }

  @override
  String get budgetLoanAccount => 'Account for the installments';

  @override
  String get budgetLoanStartMonth => 'First due month';

  @override
  String get budgetLoanDueDay => 'Due day';

  @override
  String get budgetLoanInitialRepayment => 'Initial repayment % p.a.';

  @override
  String get budgetLoanInterestMode => 'Interest model';

  @override
  String get budgetLoanNotes => 'Notes';

  @override
  String budgetLoanRateInfo(
    String currency,
    String rate,
    String base,
    String amount,
  ) {
    return '1 $currency = $rate $base · remaining ≈ $amount';
  }

  @override
  String budgetLoanSummaryConverted(String currency) {
    return 'Loans in a foreign currency are converted to $currency at their fixed rate.';
  }

  @override
  String get budgetLoanTransactions => 'Payments';

  @override
  String budgetLoanInstallmentNumber(int number, int total) {
    return 'Installment $number of $total';
  }

  @override
  String get budgetLoanNoTransactions => 'No payments recorded yet.';

  @override
  String get budgetLoanSeeded => 'Added afterwards, not booked in the budget';

  @override
  String get budgetLoanDelete => 'Delete loan';

  @override
  String budgetLoanDeleteConfirm(String title) {
    return 'Delete loan \"$title\"? Payments already posted to the budget will also be removed.';
  }

  @override
  String get budgetLoanDeleted => 'Loan deleted';

  @override
  String get budgetLoanPaymentDelete => 'Delete payment';

  @override
  String get budgetLoanPaymentDeleteConfirm => 'Delete this loan payment?';

  @override
  String get budgetLoanPaymentDeleted => 'Payment deleted';

  @override
  String budgetLoanPaymentAddedOn(String date) {
    return 'Payment recorded for $date';
  }

  @override
  String get budgetLoanAlreadyPaid =>
      'This installment or the loan is paid already.';

  @override
  String get budgetLoanPaymentRateUnavailable =>
      'No exchange rate is known for the account\'s currency. Choose another account on the loan, or none.';

  @override
  String get budgetLoanOpen => 'Open loan';

  @override
  String get budgetLoanNextDueLabel => 'Next installment';

  @override
  String get budgetSubscriptions => 'Subscriptions';

  @override
  String get budgetSubscriptionsEmpty => 'No subscriptions yet';

  @override
  String get budgetSubscriptionsOffline =>
      'Subscriptions need a connection to the server.';

  @override
  String get budgetSubscriptionsSearch => 'Search subscriptions';

  @override
  String get budgetSubscriptionsNoMatch =>
      'No subscription matches the filter.';

  @override
  String get budgetSubscriptionMonthlyCost => 'Monthly cost';

  @override
  String get budgetSubscriptionRemainingBudget => 'Remaining budget';

  @override
  String get budgetSubscriptionOverBudget => 'Over budget';

  @override
  String get budgetSubscriptionRatesUnavailable => 'Exchange rates unavailable';

  @override
  String get budgetSubscriptionConversionUnavailable =>
      'Conversion unavailable';

  @override
  String budgetSubscriptionMonthlyEquivalent(String amount) {
    return '$amount per month';
  }

  @override
  String get budgetSubscriptionAll => 'All';

  @override
  String get budgetSubscriptionActive => 'Active';

  @override
  String get budgetSubscriptionDisabled => 'Disabled';

  @override
  String get budgetSubscriptionCompleted => 'Completed';

  @override
  String get budgetSubscriptionDueToday => 'Due today';

  @override
  String get budgetSubscriptionDueTomorrow => 'Due tomorrow';

  @override
  String budgetSubscriptionDueInDays(int count) {
    return 'Due in $count days';
  }

  @override
  String budgetSubscriptionOverdueDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days overdue',
      one: '$count day overdue',
    );
    return '$_temp0';
  }

  @override
  String budgetRepeatDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count days',
      one: 'Every day',
    );
    return '$_temp0';
  }

  @override
  String get budgetSubscriptionAmount => 'Amount';

  @override
  String get budgetSubscriptionNextPayment => 'Next payment';

  @override
  String get budgetSubscriptionEnd => 'Ends';

  @override
  String get budgetSubscriptionEndNever => 'Runs indefinitely';

  @override
  String budgetSubscriptionEndsOn(String date) {
    return 'Ends on $date';
  }

  @override
  String budgetSubscriptionEndsAfter(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count payments left',
      one: '$count payment left',
    );
    return '$_temp0';
  }

  @override
  String budgetSubscriptionCompletedOn(String date) {
    return 'Completed on $date';
  }

  @override
  String get budgetSubscriptionReminder => 'Payment reminder';

  @override
  String budgetSubscriptionReminderDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days before',
      one: '$count day before',
    );
    return '$_temp0';
  }

  @override
  String get budgetSubscriptionNoReminder => 'No reminder';

  @override
  String get budgetSubscriptionCategory => 'Category';

  @override
  String get budgetSubscriptionUncategorized => 'Uncategorized';

  @override
  String get budgetSubscriptionPaymentMethod => 'Payment method';

  @override
  String get budgetSubscriptionUnspecified => 'Unspecified';

  @override
  String get budgetSubscriptionWebsite => 'Website';

  @override
  String get budgetSubscriptionUsername => 'Registered under';

  @override
  String get budgetSubscriptionDescription => 'Description';

  @override
  String get budgetSubscriptionNotes => 'Notes';

  @override
  String budgetSubscriptionAccountArchived(String name) {
    return '$name archived - books without an account';
  }

  @override
  String get budgetSubscriptionCatEntertainment => 'Entertainment';

  @override
  String get budgetSubscriptionCatProductivity => 'Productivity';

  @override
  String get budgetSubscriptionCatUtilities => 'Utilities';

  @override
  String get budgetSubscriptionCatHealth => 'Health';

  @override
  String get budgetSubscriptionCatEducation => 'Education';

  @override
  String get budgetSubscriptionCatOther => 'Other';

  @override
  String get budgetSubscriptionPayCreditCard => 'Credit card';

  @override
  String get budgetSubscriptionPayDebitCard => 'Debit card';

  @override
  String get budgetSubscriptionPayPaypal => 'PayPal';

  @override
  String get budgetSubscriptionPayApplePay => 'Apple Pay';

  @override
  String get budgetSubscriptionPayGooglePay => 'Google Pay';

  @override
  String get budgetSubscriptionPayBankTransfer => 'Bank transfer';

  @override
  String get budgetSubscriptionPayOther => 'Other';

  @override
  String get budgetActionOffline => 'This needs a connection to the server.';

  @override
  String get budgetLoanNew => 'New loan';

  @override
  String get budgetLoanEdit => 'Edit loan';

  @override
  String get budgetLoanDirectionLabel => 'Loan type';

  @override
  String get budgetLoanDirectionLent => 'Lent out (paid back to me)';

  @override
  String get budgetLoanDirectionBorrowed => 'Borrowed (I pay it off)';

  @override
  String get budgetLoanLenderLabel => 'Lender';

  @override
  String get budgetLoanBorrowerLabel => 'Borrower';

  @override
  String get budgetLoanLenderPlaceholder => 'e.g. bank';

  @override
  String get budgetLoanBorrowerPlaceholder => 'e.g. Lais';

  @override
  String get budgetLoanTitleLabel => 'Loan title';

  @override
  String get budgetLoanTitlePlaceholder => 'e.g. Personal loan';

  @override
  String get budgetLoanCurrencyLabel => 'Currency';

  @override
  String get budgetLoanExchangeRateLabel => 'Exchange rate';

  @override
  String budgetLoanExchangeRateHint(String currency, String base) {
    return '1 $currency equals this amount in $base. The rate stays fixed and applies to newly booked installments.';
  }

  @override
  String get budgetLoanInterestNone => 'No interest';

  @override
  String get budgetLoanInterestFixed => 'Fixed rate';

  @override
  String get budgetLoanInterestVariable => 'Variable rate';

  @override
  String get budgetLoanInterestFixedThenVariable => 'Fixed, then variable';

  @override
  String get budgetLoanVariableRateLabel => 'Current rate % p.a.';

  @override
  String get budgetLoanFixedRateLabel => 'Fixed rate % p.a.';

  @override
  String get budgetLoanFixedPeriodLabel => 'Fixed-rate period (months)';

  @override
  String get budgetLoanFollowupRateLabel => 'Follow-up rate % p.a. (forecast)';

  @override
  String get budgetLoanVariableHint =>
      'No fixed-rate period: the payment and term apply to the current rate and change with it.';

  @override
  String budgetLoanPreviewSummary(String rate, String term, String interest) {
    return '$rate/month · Term $term · Total interest $interest';
  }

  @override
  String budgetLoanTermYearsMonths(int years, int months) {
    return '${years}y ${months}m';
  }

  @override
  String get budgetLoanInstallmentsLabel => 'Installments';

  @override
  String get budgetLoanDueDayHint =>
      'Optional: day of the month, 1 to 31. Installments marked as paid are then dated on this day instead of today. In shorter months the last day applies.';

  @override
  String get budgetLoanPaidInstallmentsLabel => 'Installments already paid';

  @override
  String get budgetLoanPaidInstallmentsHint =>
      'For a loan that is already running. These installments are recorded but not booked to the budget.';

  @override
  String get budgetLoanMoreDetails => 'More details';

  @override
  String get budgetLoanMoreDetailsHint => 'Title, account, currency and notes';

  @override
  String get budgetLoanSavedToast => 'Loan saved';

  @override
  String get budgetLoanAddedToast => 'Loan added';

  @override
  String get budgetLoanTitleInvalid => 'The title is missing or too long';

  @override
  String get budgetLoanBorrowerRequired => 'Borrower is required';

  @override
  String get budgetLoanStartMonthRequired => 'Enter the first due month';

  @override
  String get budgetLoanNotesInvalid => 'The notes are too long';

  @override
  String get budgetLoanAmountInvalid => 'Please enter a valid amount';

  @override
  String get budgetLoanInstallmentsRequired =>
      'Enter the number of installments';

  @override
  String budgetLoanInstallmentsRange(int max) {
    return 'Enter a number of installments from 1 to $max';
  }

  @override
  String get budgetLoanPrincipalRequired => 'Enter the loan amount';

  @override
  String get budgetLoanRateRequired => 'Enter a valid rate';

  @override
  String get budgetLoanRepaymentRequired => 'Enter the initial repayment rate';

  @override
  String get budgetLoanFixedPeriodRequired =>
      'Enter the fixed-rate period in months';

  @override
  String get budgetLoanPreviewInvalid =>
      'The loan does not amortize with these values.';

  @override
  String budgetLoanTermTooLong(int max) {
    return 'With these values the loan would run longer than $max months.';
  }

  @override
  String get budgetLoanCurrencyInvalid => 'Please choose a valid currency';

  @override
  String get budgetLoanExchangeRateRequired =>
      'Please enter an exchange rate greater than 0.';

  @override
  String get budgetLoanAccountNotFound =>
      'This account no longer exists. Please choose another one.';

  @override
  String get budgetLoanDueDayInvalid =>
      'Enter a day from 1 to 31, or leave it empty';

  @override
  String get budgetLoanPaidInstallmentsInvalid =>
      'Enter a whole number, 0 or more';

  @override
  String get budgetLoanPaidInstallmentsTooMany =>
      'No more installments than the loan has';

  @override
  String budgetLoanPaidInstallmentsMax(int max) {
    return 'At most $max, the loan has no more installments than that';
  }

  @override
  String get budgetLoanTermBelowPaid =>
      'The loan would then have fewer installments than are already paid';

  @override
  String get budgetLoanSaveFailed =>
      'The loan could not be saved. Please check your entries.';

  @override
  String get budgetSubscriptionNew => 'Add subscription';

  @override
  String get budgetSubscriptionAddTitle => 'New subscription';

  @override
  String get budgetSubscriptionEditTitle => 'Edit subscription';

  @override
  String get budgetSubscriptionNameLabel => 'Name';

  @override
  String get budgetSubscriptionBillingDetails => 'Billing details';

  @override
  String get budgetSubscriptionBillingCycle => 'Billing cycle';

  @override
  String get budgetSubscriptionCycleDays => 'days';

  @override
  String get budgetSubscriptionCurrency => 'Currency';

  @override
  String get budgetSubscriptionNextPaymentCompletedHint =>
      'Only applies once you include the subscription in the budget again.';

  @override
  String get budgetSubscriptionAccountHint =>
      'Every payment of this subscription is booked to this account. Change a single payment in the budget.';

  @override
  String get budgetSubscriptionAccountArchivedHint =>
      'This account is archived. The subscription books without an account until you choose another one.';

  @override
  String budgetSubscriptionAccountArchivedOption(String name) {
    return '$name (archived)';
  }

  @override
  String get budgetSubscriptionRenewalDetails => 'Renewal and reminders';

  @override
  String get budgetSubscriptionReminderDaysLabel => 'Reminder days';

  @override
  String get budgetSubscriptionEndOnDate => 'On a date';

  @override
  String get budgetSubscriptionEndAfterCount => 'After a number of payments';

  @override
  String get budgetSubscriptionEndDateLabel => 'End date';

  @override
  String get budgetSubscriptionEndCountLabel => 'Number of payments';

  @override
  String get budgetSubscriptionMoreDetailsHint =>
      'Category, payment method, colour and notes';

  @override
  String get budgetSubscriptionOrganization => 'Organization';

  @override
  String get budgetSubscriptionService => 'Service details';

  @override
  String get budgetSubscriptionVisibilityHintPrivate =>
      'Only you see this subscription and its payments.';

  @override
  String get budgetSubscriptionVisibilityHintShared =>
      'Everyone in the household sees this subscription and its payments.';

  @override
  String get budgetSubscriptionBrandColor => 'Brand color';

  @override
  String get budgetSubscriptionColorStandard => 'Default color';

  @override
  String get budgetSubscriptionUsernameHint =>
      'E-mail address or username. Not a password field - Yuvomi does not store passwords.';

  @override
  String get budgetSubscriptionEnabledLabel => 'Include in budget';

  @override
  String get budgetSubscriptionEnabledHint =>
      'Active subscriptions are included in Budget expenses.';

  @override
  String get budgetSubscriptionAddedToast => 'Subscription added.';

  @override
  String get budgetSubscriptionSavedToast => 'Subscription saved.';

  @override
  String get budgetSubscriptionFaultName =>
      'Enter a name of at most 200 characters.';

  @override
  String budgetSubscriptionFaultAmount(int digits) {
    String _temp0 = intl.Intl.pluralLogic(
      digits,
      locale: localeName,
      other:
          'Enter an amount of 0 or more with at most $digits decimal places.',
      one: 'Enter an amount of 0 or more with at most one decimal place.',
      zero: 'Enter an amount of 0 or more without decimals.',
    );
    return '$_temp0';
  }

  @override
  String budgetSubscriptionFaultRange(int min, int max) {
    return 'Enter a whole number from $min to $max.';
  }

  @override
  String budgetSubscriptionFaultTooLong(int max) {
    return 'At most $max characters.';
  }

  @override
  String get budgetSubscriptionFaultNextPayment =>
      'Enter a valid payment date.';

  @override
  String get budgetSubscriptionFaultEndDate => 'Choose an end date.';

  @override
  String get budgetSubscriptionEndBeforeNextPayment =>
      'The end date must not be before the next payment.';

  @override
  String get budgetSubscriptionOccurrenceCountTooLow =>
      'The number of payments must be greater than the number already made.';

  @override
  String get budgetSubscriptionCategoryGone =>
      'The selected category no longer exists.';

  @override
  String get budgetSubscriptionPaymentMethodGone =>
      'The selected payment method no longer exists.';

  @override
  String get budgetSubscriptionAccountGone =>
      'The selected account no longer exists.';

  @override
  String get budgetSubscriptionLogoMismatch =>
      'The file content does not match its image type.';

  @override
  String get budgetSubscriptionGone => 'This subscription no longer exists.';

  @override
  String get budgetSubscriptionSaveFailed =>
      'The subscription could not be saved.';

  @override
  String get budgetSubscriptionDelete => 'Delete subscription';

  @override
  String budgetSubscriptionDeleteConfirm(String name) {
    return 'Delete “$name”? Its expected payment in the budget is removed too.';
  }

  @override
  String budgetSubscriptionDeleted(String name) {
    return '“$name” deleted.';
  }

  @override
  String get budgetSubscriptionMarkRenewed => 'Mark as renewed';

  @override
  String budgetSubscriptionRenewedNamed(String name, String date) {
    return '“$name” paid - next payment on $date.';
  }

  @override
  String budgetSubscriptionCompletedNamed(String name) {
    return '“$name” paid and completed.';
  }

  @override
  String get budgetSubscriptionCompletedError =>
      'This subscription is completed. Another payment can only be recorded once it is active again.';

  @override
  String get budgetSubscriptionUndoStale =>
      'The payment can no longer be taken back: the subscription has changed since.';

  @override
  String get budgetSubscriptionManage =>
      'Manage categories and payment methods';

  @override
  String get budgetSubscriptionMetaTitle => 'Categories and payment methods';

  @override
  String get budgetSubscriptionPaymentMethods => 'Payment methods';

  @override
  String get budgetSubscriptionNewMethod => 'New payment method';

  @override
  String get budgetSubscriptionEditCategory => 'Edit category';

  @override
  String get budgetSubscriptionEditMethod => 'Edit payment method';

  @override
  String get budgetSubscriptionMethodRenameTitle =>
      'Rename built-in payment method?';

  @override
  String budgetSubscriptionMethodDeleteTitle(String name) {
    return 'Delete payment method \"$name\"?';
  }

  @override
  String get budgetSubscriptionCategoryDeleteDetail =>
      'A linked budget subcategory is deleted along with it, leaving the affected entries without one. Subscriptions using it are kept and only lose this category.';

  @override
  String get budgetSubscriptionMethodDeleteDetail =>
      'Subscriptions using it are kept in full, but they lose this payment method and will show none afterwards. It cannot be restored.';

  @override
  String budgetSubscriptionMetaInUse(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count subscriptions lose this assignment.',
      one: '1 subscription loses this assignment.',
    );
    return '$_temp0';
  }

  @override
  String budgetSubscriptionMetaUsage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count subscriptions',
      one: '1 subscription',
      zero: 'No subscription',
    );
    return '$_temp0';
  }

  @override
  String get budgetSubscriptionCategoryExists =>
      'A category with this name already exists.';

  @override
  String get budgetSubscriptionMethodExists =>
      'A payment method with this name already exists.';

  @override
  String get budgetSubscriptionMetaCategoryGone =>
      'This category no longer exists.';

  @override
  String get budgetSubscriptionMetaMethodGone =>
      'This payment method no longer exists.';

  @override
  String get budgetSubscriptionMethodDeleted => 'Payment method deleted';

  @override
  String get budgetSubscriptionMetaHint =>
      'Tap an entry to change it. Drag to sort.';

  @override
  String get budgetSubscriptionSettings => 'Subscription settings';

  @override
  String get budgetSubscriptionMonthlyBudget => 'Monthly subscription budget';

  @override
  String get budgetSubscriptionBaseCurrency => 'Base currency';

  @override
  String get budgetSubscriptionBudgetHint => 'Empty means no budget.';

  @override
  String get budgetSubscriptionSettingsSaved => 'Subscription settings saved.';

  @override
  String get budgetSubscriptionLogo => 'Logo';

  @override
  String get budgetSubscriptionLogoUpload => 'Logo upload';

  @override
  String get budgetSubscriptionFindLogo => 'Find logo';

  @override
  String get budgetSubscriptionLogoRemove => 'Remove logo';

  @override
  String get budgetSubscriptionLogoSearchTitle => 'Choose logo';

  @override
  String get budgetSubscriptionLogoSearchLabel => 'Website or service name';

  @override
  String get budgetSubscriptionLogoSearchPlaceholder =>
      'example.com or Spotify';

  @override
  String get budgetSubscriptionSearchLogo => 'Search';

  @override
  String get budgetSubscriptionFindLogoHint =>
      'Searches website icons and public site metadata.';

  @override
  String get budgetSubscriptionLogoSearching => 'Searching logos...';

  @override
  String get budgetSubscriptionLogoSearchEmpty => 'No supported logos found.';

  @override
  String get budgetSubscriptionLogoSearchError => 'Logos could not be loaded.';

  @override
  String get budgetSubscriptionLogoFound => 'Logo found.';

  @override
  String get budgetSubscriptionLogoTooLarge =>
      'The logo must be smaller than 500 KB.';

  @override
  String get budgetSubscriptionLogoType =>
      'Please use a PNG, JPEG or WebP image.';

  @override
  String get budgetSubscriptionUseLogo => 'Use this logo';

  @override
  String get budgetSubscriptionLogoSourceWebsite => 'From website';

  @override
  String get splitTitle => 'Shared expenses';

  @override
  String get splitOffline => 'Shared expenses need a connection to the server.';

  @override
  String get splitAllGroups => 'All groups';

  @override
  String get splitYouAreOwed => 'You are owed';

  @override
  String get splitYouOwe => 'You owe';

  @override
  String get splitBalanced => 'Settled up';

  @override
  String splitYouAreOwedInGroup(String group) {
    return '$group: You are owed';
  }

  @override
  String splitYouOweInGroup(String group) {
    return '$group: You owe';
  }

  @override
  String splitBalancedInGroup(String group) {
    return '$group: Settled up';
  }

  @override
  String splitDebtYouOwe(String name) {
    return 'You owe $name';
  }

  @override
  String splitDebtOwesYou(String name) {
    return '$name owes you';
  }

  @override
  String splitDebtOwes(String from, String to) {
    return '$from owes $to';
  }

  @override
  String get splitBalances => 'Balances';

  @override
  String get splitSimplified => 'simplified debts';

  @override
  String get splitRecentExpenses => 'Recent expenses';

  @override
  String get splitTotalsByMember => 'Paid by each person';

  @override
  String get splitTotalsByMemberHint =>
      'Laid out, with each person\'s own share below';

  @override
  String splitOwnShare(String amount) {
    return 'Own share: $amount';
  }

  @override
  String get splitTotalsByCategory => 'By category';

  @override
  String get splitActivity => 'Activity';

  @override
  String get splitNoBalances => 'Everyone is settled up.';

  @override
  String get splitNoExpenses => 'No expenses match this view.';

  @override
  String get splitNoActivity => 'No activity yet.';

  @override
  String get splitEmptyGroupsTitle => 'No expense groups yet';

  @override
  String get splitEmptyArchivedTitle => 'Nothing archived';

  @override
  String get splitGroupDefaultDescription =>
      'Shared family expenses and balances.';

  @override
  String get splitSystem => 'System';

  @override
  String get splitDate => 'Date';

  @override
  String get splitCategory => 'Category';

  @override
  String get splitMethod => 'Split method';

  @override
  String get splitParticipants => 'Participants';

  @override
  String get splitNotes => 'Notes';

  @override
  String get splitMembers => 'members';

  @override
  String get splitStatusActive => 'Active';

  @override
  String get splitStatusArchived => 'Archived';

  @override
  String get splitLoadMore => 'Load more';

  @override
  String splitPaymentDetail(String payer, String payee, String amount) {
    return '$payer to $payee: $amount';
  }

  @override
  String get splitPaymentReversed => 'Reversed';

  @override
  String get splitExpenseDeleted => 'Deleted';

  @override
  String splitReceiptsAttached(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count receipts attached',
      one: '$count receipt attached',
    );
    return '$_temp0';
  }

  @override
  String get splitRoleAdmin => 'Admin';

  @override
  String get splitRoleGuest => 'Guest';

  @override
  String get splitMethodEqual => 'Equal split';

  @override
  String get splitMethodExact => 'Exact amount';

  @override
  String get splitMethodPercentage => 'Percentage';

  @override
  String get splitMethodShares => 'Shares';

  @override
  String splitMemberCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count members',
      one: '1 member',
    );
    return '$_temp0';
  }

  @override
  String get splitGroupGone => 'This group no longer exists.';

  @override
  String splitPaidByName(String name) {
    return 'Paid by: $name';
  }

  @override
  String get splitTypeHousehold => 'Household';

  @override
  String get splitTypeCouple => 'Couple';

  @override
  String get splitTypeTravel => 'Travel';

  @override
  String get splitTypeEvent => 'Event';

  @override
  String get splitTypeShopping => 'Shopping';

  @override
  String get splitTypeGeneral => 'General';

  @override
  String get splitActGroupCreated => 'Group created';

  @override
  String get splitActGroupUpdated => 'Group updated';

  @override
  String get splitActGroupArchived => 'Group archived';

  @override
  String get splitActGroupUnarchived => 'Group restored';

  @override
  String get splitActMemberAdded => 'Member added';

  @override
  String get splitActMemberRemoved => 'Member removed';

  @override
  String get splitActGuestCreated => 'Guest created';

  @override
  String get splitActExpenseCreated => 'Expense created';

  @override
  String get splitActExpenseEdited => 'Expense edited';

  @override
  String get splitActExpenseDeleted => 'Expense deleted';

  @override
  String get splitActCommentAdded => 'Comment added';

  @override
  String get splitActPaymentRegistered => 'Payment registered';

  @override
  String get splitActRecurringCreated => 'Recurring expense created';

  @override
  String get splitActRecurringPaused => 'Recurring expense paused';

  @override
  String get splitActRecurringAutoPaused =>
      'Recurring expense paused automatically: it could not be booked';

  @override
  String get splitActRecurringResumed => 'Recurring expense resumed';

  @override
  String get splitActRecurringGenerated => 'Recurring expense generated';

  @override
  String get splitActRecurringEdited => 'Recurring expense edited';

  @override
  String get splitActRecurringDeleted => 'Recurring expense deleted';

  @override
  String get splitActPaymentReversed => 'Payment reversed';

  @override
  String get splitActLedgerRestored => 'Booking restored';

  @override
  String get splitActLedgerRemoved => 'Booking removed';

  @override
  String get splitAddExpense => 'Add expense';

  @override
  String get splitEditExpense => 'Edit expense';

  @override
  String get splitTitleLabel => 'Title';

  @override
  String get splitPaidBy => 'Paid by';

  @override
  String get splitAmount => 'Amount';

  @override
  String get splitCurrency => 'Currency';

  @override
  String get splitHintEqual => 'Everyone pays the same share.';

  @override
  String get splitHintPercentage =>
      'Enter each selected member percentage. Total must be 100%.';

  @override
  String get splitHintExact =>
      'Enter the exact amount for each selected member. Total must match the expense.';

  @override
  String get splitHintShares =>
      'Enter a whole-number share from 1 to 1,000,000 for each selected member.';

  @override
  String splitCurrentTotal(String total) {
    return 'Current total: $total';
  }

  @override
  String get splitParticipantsRequired => 'Choose at least one person.';

  @override
  String get splitSettle => 'Settle';

  @override
  String get splitRegisterPayment => 'Register payment';

  @override
  String get splitPayer => 'Payer';

  @override
  String get splitPayee => 'Payee';

  @override
  String get splitSettlementSamePerson =>
      'Payer and recipient must be two different people.';

  @override
  String get splitReversePayment => 'Reverse';

  @override
  String get splitReversePaymentConfirm => 'Reverse this payment?';

  @override
  String splitReversePaymentConfirmDetail(
    String payer,
    String payee,
    String amount,
  ) {
    return '$payer to $payee, $amount. A counter-entry cancels the payment and balances return to where they were. The payment stays in the activity, marked as reversed.';
  }

  @override
  String splitDeletedNamed(String name) {
    return '“$name” deleted.';
  }

  @override
  String splitFaultAmount(int digits) {
    String _temp0 = intl.Intl.pluralLogic(
      digits,
      locale: localeName,
      other: 'Enter an amount above 0 with at most $digits decimal places.',
      one: 'Enter an amount above 0 with at most one decimal place.',
      zero: 'Enter an amount above 0 without decimals.',
    );
    return '$_temp0';
  }

  @override
  String get splitExpenseSaved => 'Expense saved.';

  @override
  String splitExpenseDeleteTitle(String title) {
    return 'Delete “$title”?';
  }

  @override
  String get splitExpenseDeleteDetail =>
      'The expense is cancelled with a counter booking and stays in the activity as deleted.';

  @override
  String get splitPaymentSaved => 'Payment recorded.';

  @override
  String get splitPaymentReversedDone => 'Payment reversed.';

  @override
  String get splitArchivedWrite =>
      'The group is archived. Changes work again once it is restored.';

  @override
  String get splitNotOwner =>
      'Only who entered it or runs the group can change this.';

  @override
  String get splitGone => 'This no longer exists in the group.';

  @override
  String get splitRecurringTitle => 'Recurring';

  @override
  String get splitRecurringEmpty => 'No recurring expenses.';

  @override
  String get splitRecurringAdd => 'Add recurring expense';

  @override
  String get splitRecurringEdit => 'Edit recurring expense';

  @override
  String get splitRecurringNextDate => 'Next date';

  @override
  String get splitRecurringPaused => 'Paused';

  @override
  String get splitRecurringPause => 'Pause';

  @override
  String get splitRecurringResume => 'Resume';

  @override
  String get splitRecurringReasonSplitInvalid => 'The split cannot be booked.';

  @override
  String get splitRecurringReasonNotAMember =>
      'The payer or a participant is no longer in the group.';

  @override
  String get splitRecurringFailing => 'Booking failed - retrying every hour';

  @override
  String get splitRecurringMissedQuestion =>
      'Dates were missed during the pause';

  @override
  String splitRecurringMissedSkip(String date) {
    return 'Continue from $date';
  }

  @override
  String splitRecurringMissedBook(String date) {
    return 'Book missed dates from $date';
  }

  @override
  String splitRecurringMissedDetail(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dates have been missed since $date.',
      one: '$count date has been missed since $date.',
    );
    return '$_temp0';
  }

  @override
  String get splitRecurringPastQuestion => 'The date is in the past';

  @override
  String splitRecurringPastSkip(String date) {
    return 'Start from $date';
  }

  @override
  String splitRecurringPastDetail(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dates would have been due since $date.',
      one: '$count date would have been due since $date.',
    );
    return '$_temp0';
  }

  @override
  String get splitRecurringDeleteConfirm => 'Delete this recurring expense?';

  @override
  String get splitRecurringDeleteConfirmDetail =>
      'No new expenses will be created. Expenses already booked are kept.';

  @override
  String get splitRecurringEditHint =>
      'Changes apply from the next date. Expenses already booked stay as they are.';

  @override
  String splitRecurringDateBooked(String date) {
    return 'Dates up to $date are already booked. The next date must be later.';
  }

  @override
  String get splitInterval => 'Interval';

  @override
  String get splitIntervalWeekly => 'Weekly';

  @override
  String get splitIntervalMonthly => 'Monthly';

  @override
  String get splitIntervalYearly => 'Yearly';

  @override
  String get splitStatus => 'Status';

  @override
  String get splitFormerMember => 'Former member';

  @override
  String get splitRecurringSaved => 'Recurring expense saved.';

  @override
  String get splitAddGroup => 'New group';

  @override
  String get splitEditGroup => 'Edit group';

  @override
  String get splitGroupName => 'Name';

  @override
  String get splitGroupDescription => 'Description';

  @override
  String get splitGroupType => 'Type';

  @override
  String get splitDefaultSplit => 'Default split';

  @override
  String get splitDefaultSplitHint =>
      'New expenses in this group start with this split and these values.';

  @override
  String get splitDefaultSplitInvalid => 'Percentages must add up to 100.';

  @override
  String get splitArchiveGroup => 'Archive group';

  @override
  String get splitArchiveGroupConfirm => 'Archive this group?';

  @override
  String get splitDeleteGroup => 'Delete group';

  @override
  String get splitDeleteGroupConfirm =>
      'Delete this empty group? Groups with expenses must be archived.';

  @override
  String get splitDeleteGroupConfirmDetail =>
      'The member list, the default split, recurring expenses and the activity log are gone for good. A group counts as empty without expenses and settlements.';

  @override
  String get splitRestoreGroup => 'Restore';

  @override
  String get splitGroupHasHistory =>
      'The group has expenses or settlements. Archive it instead.';

  @override
  String get splitFaultGroupName => 'Enter a name of at most 200 characters.';

  @override
  String get splitReceipts => 'Receipts';

  @override
  String get splitReceiptsHint => 'Receipt or invoice for this expense.';

  @override
  String splitReceiptDocumentName(String title, String group) {
    return 'Receipt: $title ($group)';
  }

  @override
  String get splitProof => 'Payment proof';

  @override
  String get splitProofHint =>
      'One proof, for example a screenshot of the transfer.';

  @override
  String splitProofDocumentName(String group, String name) {
    return 'Payment proof $group: $name';
  }

  @override
  String get splitReceiptFolder => 'Shared expenses';

  @override
  String splitReceiptRemove(String name) {
    return 'Remove $name';
  }

  @override
  String get splitProofAdd => 'Add proof';

  @override
  String get splitReceiptPending => 'Uploaded when you save';

  @override
  String get splitProofPending => 'Uploaded when you register the payment';

  @override
  String get splitAddMember => 'Add member';

  @override
  String get splitMember => 'Member';

  @override
  String get splitRole => 'Role';

  @override
  String get splitCreateGuest => 'Create guest';

  @override
  String get splitCreateAndAddGuest => 'Create and add';

  @override
  String get splitDisplayName => 'Display name';

  @override
  String get splitUsernameOptional => 'Username (optional)';

  @override
  String get splitTemporaryPassword => 'Temporary password';

  @override
  String get splitPhone => 'Phone';

  @override
  String get splitEmail => 'Email';

  @override
  String get splitBirthDate => 'Birth date';

  @override
  String get splitGuestSyncHint =>
      'This guest is added to Family Management, Contacts, and Birthdays when provided.';

  @override
  String get splitContactsSuffix => 'Contacts';

  @override
  String get splitNoCandidates =>
      'Everyone in the household is in the group already.';

  @override
  String get splitFaultGuestName =>
      'Enter a display name of at most 128 characters.';

  @override
  String get splitEmailInUse =>
      'This email address already belongs to another account.';

  @override
  String splitMemberAdded(String name) {
    return '“$name” added.';
  }

  @override
  String get eventAttachmentAdd => 'Add attachment';

  @override
  String get eventAttachmentOther => 'Choose another attachment';

  @override
  String get eventAttachmentRemove => 'Remove attachment';

  @override
  String get eventAttachmentFormHint =>
      'Image, PDF or document. Images show in the event details.';

  @override
  String get eventAttachmentPending => 'Uploaded when saving';

  @override
  String get eventAttachmentRemoved =>
      'Removed when saving; the document stays.';

  @override
  String eventAttachmentTooLarge(int size) {
    return 'Attachment may be at most $size MB.';
  }

  @override
  String get eventAttachmentWrongType =>
      'The calendar does not take this file as an attachment.';

  @override
  String get eventAttachmentFolder => 'Calendar items';

  @override
  String eventAttachmentDocumentName(String title, String name) {
    return '$title - $name';
  }

  @override
  String eventAttachmentDocumentDescription(String title) {
    return 'Attachment uploaded for calendar event \"$title\".';
  }

  @override
  String get eventAttachmentOpen => 'Open in documents';

  @override
  String eventRepeatSummaryCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count occurrences',
      one: '$count occurrence',
    );
    return '$_temp0';
  }

  @override
  String get eventRepeatEndAfter => 'After';

  @override
  String get eventRepeatCount => 'Number of occurrences';

  @override
  String get eventRepeatCountInvalid => '1 to 9999';

  @override
  String get eventRepeatLastDayHint =>
      'The series starts on the first month end on or after the start date.';

  @override
  String get calendarSearchOpen => 'Search events';

  @override
  String get calendarSearchHint =>
      'Find an event - even when you don\'t know the date.';

  @override
  String calendarSearchCount(int count) {
    return '$count results';
  }

  @override
  String calendarSearchCountCapped(int shown, int total) {
    return '$shown of $total results';
  }

  @override
  String calendarSearchEmpty(String query) {
    return 'No events found for “$query”.';
  }

  @override
  String get calendarSearchFailed => 'Search failed. Please try again.';

  @override
  String get calendarSearchOffline =>
      'Searching needs a connection to the server.';

  @override
  String get calendarSearchClear => 'Clear search';

  @override
  String get ownCalendarsTitle => 'Calendars';

  @override
  String get ownCalendarNew => 'New calendar';

  @override
  String get ownCalendarEdit => 'Edit calendar';

  @override
  String get ownCalendarColor => 'Calendar color';

  @override
  String ownCalendarEventCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count events',
      one: '$count event',
    );
    return '$_temp0';
  }

  @override
  String get ownCalendarDefault => 'Default calendar';

  @override
  String ownCalendarDeleteTitle(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get ownCalendarDeleteDetail =>
      'Events from this calendar move to the default calendar, and its export link will stop working.';

  @override
  String get ownCalendarFeedAdminOnly =>
      'This calendar is being exported. Only an admin can delete it.';

  @override
  String ownCalendarNameInvalid(int limit) {
    return 'Give the calendar a name of at most $limit characters.';
  }

  @override
  String get ownCalendarGone => 'This calendar no longer exists.';

  @override
  String get ownCalendarOrderChanged =>
      'The calendars have changed in the meantime.';

  @override
  String get ownCalendarNotAllowed =>
      'You are not allowed to change the calendar.';

  @override
  String get ownCalendarFailed => 'That did not work. Please try again.';

  @override
  String get ownCalendarsOffline =>
      'Managing calendars needs a connection to the server.';

  @override
  String get ownCalendarsNotLoaded => 'The calendars could not be loaded.';

  @override
  String get subscriptionsTitle => 'ICS Subscriptions';

  @override
  String get subscriptionsHint =>
      'Tip: you can also use this for a country\'s public holidays not yet covered by the built-in holiday sync.';

  @override
  String get subscriptionsEmpty => 'No subscriptions yet.';

  @override
  String get subscriptionAdd => 'Add subscription';

  @override
  String get subscriptionEdit => 'Edit subscription';

  @override
  String get subscriptionUrl => 'ICS URL';

  @override
  String get subscriptionName => 'Name';

  @override
  String get subscriptionColor => 'Color';

  @override
  String get subscriptionSharedSwitch => 'Visible to everyone';

  @override
  String get subscriptionSubmit => 'Add';

  @override
  String subscriptionSyncNamed(String name) {
    return 'Sync $name now';
  }

  @override
  String get subscriptionLastSync => 'Last synced:';

  @override
  String get subscriptionNeverSynced => 'Not yet synced';

  @override
  String get subscriptionSyncError => 'Sync error';

  @override
  String get subscriptionDeleteTitle =>
      'Do you really want to delete this subscription? All associated events will also be deleted.';

  @override
  String get subscriptionDeleteDetail =>
      'This only affects events imported from that calendar; your own entries stay. The source is untouched, and subscribing again brings the events back.';

  @override
  String get subscriptionPrivate => 'Private';

  @override
  String get subscriptionShared => 'Shared';

  @override
  String get subscriptionAdded => 'Subscription added.';

  @override
  String get subscriptionSynced => 'Subscription synced.';

  @override
  String get subscriptionDeleted => 'Subscription deleted.';

  @override
  String get subscriptionUpdated => 'Subscription updated.';

  @override
  String get subscriptionGone => 'This subscription no longer exists.';

  @override
  String get subscriptionNameInvalid =>
      'Enter a name of at most 100 characters.';

  @override
  String get subscriptionUrlInvalid =>
      'Enter the full address of the calendar. It starts with https://.';

  @override
  String get subscriptionUrlScheme => 'The address must start with https://.';

  @override
  String get subscriptionPrivateAddress =>
      'This address is on a private network and is not fetched for security reasons. Use a publicly reachable address.';

  @override
  String subscriptionHttpStatus(String status) {
    return 'The address did not deliver a calendar (response $status). Check the address or try again later.';
  }

  @override
  String subscriptionTooLarge(String limit_mb) {
    return 'The calendar at this address is larger than $limit_mb MB and cannot be fetched.';
  }

  @override
  String get subscriptionNotOwner =>
      'This subscription belongs to someone else; only they can change it.';

  @override
  String get subscriptionsOffline =>
      'Subscriptions need a connection to the server.';

  @override
  String get subscriptionsNotLoaded => 'The subscriptions could not be loaded.';

  @override
  String get importTitle => 'Import calendar';

  @override
  String get importDescription =>
      'Import events from an .ics file or a shared calendar once as your own, editable events. Unlike a subscription, they are not kept in sync afterwards.';

  @override
  String get importFile => 'ICS file';

  @override
  String get importPickFile => 'Tap to choose a ICS file';

  @override
  String get importRemoveFile => 'Remove file';

  @override
  String get importUrl => 'Or feed URL';

  @override
  String get importUrlHint =>
      'Address of a shared calendar (https:// or webcal://).';

  @override
  String get importTarget => 'Target calendar';

  @override
  String get importNewCalendar => 'Create new calendar';

  @override
  String get importNewCalendarName => 'New calendar name';

  @override
  String get importAssignees => 'Assign to';

  @override
  String get importAssigneesHint =>
      'New events get these people. An event already imported with the same ID gets them added - even if its assignment was removed by hand.';

  @override
  String get importSubmit => 'Import';

  @override
  String get importNoSource => 'Please choose a file or enter a URL.';

  @override
  String get importNoCalendarName => 'Enter a name for the new calendar.';

  @override
  String importDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count events imported.',
      one: '$count event imported.',
    );
    return '$_temp0';
  }

  @override
  String importDoneSkipped(int count, int skipped) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count events imported, $skipped already existed.',
      one: '$count event imported, $skipped already existed.',
    );
    return '$_temp0';
  }

  @override
  String get importAllThere => 'No new events - all already existed.';

  @override
  String importDoneAssigned(int imported, int skipped, int assigned) {
    return 'Imported: $imported, already there: $skipped, of these now assigned: $assigned.';
  }

  @override
  String get importCalendarGone => 'The chosen calendar no longer exists.';

  @override
  String get importFileUnreadable => 'The file could not be read.';

  @override
  String get importOffline =>
      'Importing a calendar needs a connection to the server.';

  @override
  String get eventResetAction => 'Reset to original';

  @override
  String get eventResetDone => 'Changes reset.';

  @override
  String get eventResetPending =>
      'Reset. The original text returns with the next sync.';

  @override
  String get eventMoreActions => 'More actions';

  @override
  String get eventResetOffline =>
      'No connection to the server. Without one nothing can be reset.';

  @override
  String get birthdaysAdd => 'Add birthday';

  @override
  String get birthdaysSearch => 'Search birthdays';

  @override
  String get birthdaysEmptyTitle => 'No birthdays yet';

  @override
  String get birthdaysEmptyDescription =>
      'Add a birthday to keep it visible in the calendar and reminders.';

  @override
  String get birthdaysNoMatch => 'No birthday matches the search.';

  @override
  String get birthdayNewTitle => 'New birthday';

  @override
  String get birthdayEditTitle => 'Edit birthday';

  @override
  String get birthdayName => 'Name';

  @override
  String get birthdayDate => 'Birth date';

  @override
  String get birthdayDatePick => 'Choose a date';

  @override
  String get birthdayYearUnknown => 'Year unknown';

  @override
  String get birthdayNameDay => 'Name day';

  @override
  String get birthdayNameDayMonth => 'Month';

  @override
  String get birthdayNameDayDay => 'Day';

  @override
  String get birthdayNameDayClear => 'Remove name day';

  @override
  String get birthdayNameDayHint => 'Uses the same reminder as the birthday.';

  @override
  String get birthdayNameDayIncomplete =>
      'Select both the month and day of the name day.';

  @override
  String get birthdayNotes => 'Notes';

  @override
  String get birthdayNotesHint => 'Gift ideas, favorite cake, family notes…';

  @override
  String get birthdayReminder => 'Remind me';

  @override
  String get birthdayReminderNone => 'None';

  @override
  String get birthdayReminderOnDay => 'On the day';

  @override
  String get birthdayReminder1Day => '1 day before';

  @override
  String get birthdayReminder2Days => '2 days before';

  @override
  String get birthdayReminder1Week => '1 week before';

  @override
  String get birthdayReminderCustom => 'Custom';

  @override
  String get birthdayReminderAmount => 'Number';

  @override
  String get birthdayReminderUnit => 'Unit';

  @override
  String get birthdayReminderMinutes => 'Minutes';

  @override
  String get birthdayReminderHours => 'Hours';

  @override
  String get birthdayReminderDays => 'Days';

  @override
  String get birthdayReminderWeeks => 'Weeks';

  @override
  String birthdayReminderBefore(String duration) {
    return '$duration before';
  }

  @override
  String birthdayReminderAfterNoon(String duration) {
    return '$duration after midday';
  }

  @override
  String birthdayReminderAmountInvalid(int max) {
    return 'Enter a whole number from 1 to $max for the custom reminder.';
  }

  @override
  String get birthdayReminderTime =>
      'The reminder comes at noon, only for the person who added the birthday.';

  @override
  String birthdayTurnsAge(int age) {
    return 'turns $age';
  }

  @override
  String birthdayInDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'in $days days',
      one: 'tomorrow',
    );
    return '$_temp0';
  }

  @override
  String birthdayNextOn(String date) {
    return 'Next birthday on $date';
  }

  @override
  String birthdayNameDayOn(String date) {
    return 'Name day on $date';
  }

  @override
  String get birthdayMember =>
      'Member of the household. The date is also in their profile.';

  @override
  String get birthdayDeleteTitle => 'Delete birthday?';

  @override
  String get birthdayDeleteBody =>
      'The appointment in the calendar and the reminder are deleted with it.';

  @override
  String birthdayDeleteMember(String name) {
    return 'The appointment in the calendar and the reminder are deleted with it, and the date of birth disappears from $name\'s profile.';
  }

  @override
  String get birthdayGone => 'This birthday no longer exists.';

  @override
  String get birthdayCreated => 'Birthday saved.';

  @override
  String get birthdayUpdated => 'Birthday updated.';

  @override
  String get birthdayDeleted => 'Birthday deleted.';

  @override
  String get birthdayNameMissing => 'Name is required';

  @override
  String get birthdayDateMissing => 'Please choose the date of birth.';

  @override
  String get birthdayFailReadOnly => 'You may only read birthdays.';

  @override
  String get birthdayFailNoAccess => 'You no longer have access to birthdays.';

  @override
  String get birthdayOpen => 'Open birthday';

  @override
  String birthdayDurationMinutes(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String birthdayDurationHours(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String birthdayDurationDays(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String birthdayDurationWeeks(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n weeks',
      one: '1 week',
    );
    return '$_temp0';
  }

  @override
  String get birthdaysImport => 'Import from contacts';

  @override
  String get birthdaysImportTitle => 'Import birthdays from contacts';

  @override
  String get birthdaysImportIntro =>
      'Select contacts with a stored birthday to add them.';

  @override
  String get birthdaysImportAlreadyAdded => 'Already added';

  @override
  String birthdaysImportLinkSuggest(String name) {
    return 'Link to $name?';
  }

  @override
  String get birthdaysImportNoBirthday => 'Contacts without a birthday';

  @override
  String get birthdaysImportNoBirthdayHint =>
      'No birthday is stored for these contacts - please add it manually.';

  @override
  String get birthdaysImportEmpty =>
      'No contacts with a birthday found. Add birthdays directly on a contact, or bring them in via vCard import or address book sync.';

  @override
  String birthdaysImportSubmit(int count) {
    return 'Add $count';
  }

  @override
  String birthdaysImportSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count birthdays added.',
      one: '1 birthday added.',
    );
    return '$_temp0';
  }

  @override
  String get birthdaysImportNothingSelected =>
      'Please select at least one contact.';

  @override
  String get birthdaysImportSelectAll => 'Select all';

  @override
  String get birthdaysImportDeselectAll => 'Deselect all';

  @override
  String get birthdaysImportOffline =>
      'Contacts can only be taken over with a connection.';

  @override
  String get birthdayContactLink => 'Link to contact';

  @override
  String get birthdayContactNone => 'None';

  @override
  String get birthdayContactHint =>
      'Both entries then lead to each other. The date stays separate.';

  @override
  String get birthdayContact => 'Contact';

  @override
  String get birthdayContactSuggest =>
      'A contact has the same name but is not linked.';

  @override
  String get birthdayLink => 'Link';

  @override
  String get birthdayLinked => 'Linked to the contact.';

  @override
  String get birthdayFailContactTaken =>
      'This contact is already linked to another birthday.';

  @override
  String get birthdayFailContactsDenied => 'This needs access to the contacts.';

  @override
  String get birthdayFailMemberNotLinkable =>
      'A member\'s birthday cannot be linked to a contact.';

  @override
  String get birthdayFailContactMissing => 'This contact no longer exists.';

  @override
  String get todayWeather => 'Weather';

  @override
  String todayWeatherFeelsLike(
    int temp,
    int humidity,
    int wind,
    String windUnit,
  ) {
    return 'Feels like $temp° · $humidity% · Wind $wind $windUnit';
  }

  @override
  String todayWeatherHighLow(int max, int min) {
    return 'High $max°, low $min°';
  }

  @override
  String todayWeatherAsOf(String time) {
    return 'As of $time';
  }

  @override
  String get todayCountdowns => 'Key dates';

  @override
  String todayCountdownDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '$count day',
    );
    return '$_temp0';
  }

  @override
  String todayCountdownWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'about $count weeks',
      one: 'about $count week',
    );
    return '$_temp0';
  }

  @override
  String todayCountdownMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'about $count months',
      one: 'about $count month',
    );
    return '$_temp0';
  }

  @override
  String todayCountdownYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'about $count years',
      one: 'about $count year',
    );
    return '$_temp0';
  }

  @override
  String todayCountdownOverdue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: '$count day ago',
    );
    return '$_temp0';
  }

  @override
  String todayCountdownMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count more',
      one: '+$count more',
    );
    return '$_temp0';
  }

  @override
  String get ownWeatherTitle => 'My location';

  @override
  String get ownWeatherDescription =>
      'The weather on Today uses this location. If none is set, the household default location is used.';

  @override
  String get ownWeatherUseHousehold => 'Use household default';

  @override
  String get ownWeatherSourceUser => 'Own location active';

  @override
  String get ownWeatherSourceHousehold => 'Household default location active';

  @override
  String get ownWeatherSaved => 'Location saved';

  @override
  String get ownWeatherReset => 'Reset to household default';

  @override
  String get ownWeatherNone => 'No weather is set up for the household.';

  @override
  String get weatherWmo0 => 'Clear sky';

  @override
  String get weatherWmo1 => 'Mainly clear';

  @override
  String get weatherWmo2 => 'Partly cloudy';

  @override
  String get weatherWmo3 => 'Overcast';

  @override
  String get weatherWmo45 => 'Fog';

  @override
  String get weatherWmo48 => 'Icy fog';

  @override
  String get weatherWmo51 => 'Light drizzle';

  @override
  String get weatherWmo53 => 'Drizzle';

  @override
  String get weatherWmo55 => 'Heavy drizzle';

  @override
  String get weatherWmo61 => 'Light rain';

  @override
  String get weatherWmo63 => 'Rain';

  @override
  String get weatherWmo65 => 'Heavy rain';

  @override
  String get weatherWmo71 => 'Light snow';

  @override
  String get weatherWmo73 => 'Snow';

  @override
  String get weatherWmo75 => 'Heavy snow';

  @override
  String get weatherWmo77 => 'Snow grains';

  @override
  String get weatherWmo80 => 'Light showers';

  @override
  String get weatherWmo81 => 'Showers';

  @override
  String get weatherWmo82 => 'Heavy showers';

  @override
  String get weatherWmo85 => 'Light snow showers';

  @override
  String get weatherWmo86 => 'Snow showers';

  @override
  String get weatherWmo95 => 'Thunderstorm';

  @override
  String get weatherWmo96 => 'Thunderstorm with hail';

  @override
  String get weatherWmo99 => 'Severe thunderstorm';

  @override
  String get searchOpen => 'Search';

  @override
  String get searchHint =>
      'From 2 characters you find your entries in every area, even by parts of words.';

  @override
  String get searchNoResults => 'No results found.';

  @override
  String get searchFailed => 'Search is currently unavailable.';

  @override
  String searchCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '1 result',
    );
    return '$_temp0';
  }

  @override
  String get searchActivity => 'Activity';

  @override
  String get searchArchived => 'Archived';

  @override
  String get searchActivityRunning => 'Running';

  @override
  String get searchActivityCycling => 'Cycling';

  @override
  String get searchActivitySwimming => 'Swimming';

  @override
  String get searchActivityStrength => 'Strength';

  @override
  String get searchActivityYoga => 'Yoga';

  @override
  String get searchActivityWalking => 'Walking';

  @override
  String get searchActivityOther => 'Other';

  @override
  String get quickLinkAdd => 'Add quick link';

  @override
  String get quickLinkAddTitle => 'New quick link';

  @override
  String get quickLinkAdded => 'Quick link added';

  @override
  String get quickLinkColorLabel => 'Colour';

  @override
  String quickLinkDeleteConfirm(String name) {
    return 'Really delete \"$name\"?';
  }

  @override
  String get quickLinkDeleteError => 'The quick link could not be deleted.';

  @override
  String get quickLinkDeleted => 'Quick link deleted';

  @override
  String get quickLinkEditTitle => 'Edit quick link';

  @override
  String get quickLinkEmptyManage =>
      'This is where the links you want on the overview go.';

  @override
  String quickLinkErrorLimitReached(int limit) {
    return 'No more than $limit quick links fit on the overview.';
  }

  @override
  String get quickLinkErrorLinkGone => 'This quick link no longer exists.';

  @override
  String get quickLinkIconClear => 'Remove image';

  @override
  String get quickLinkIconHint =>
      'Pick a built-in icon or your own image. Without either, the first letter sits on the chosen colour.';

  @override
  String get quickLinkIconPick => 'Choose image';

  @override
  String get quickLinkIconSymbol => 'Choose icon';

  @override
  String get quickLinkLoadError => 'The quick links could not be loaded.';

  @override
  String get quickLinkManage => 'Manage';

  @override
  String get quickLinkManageTitle => 'Quick links';

  @override
  String get quickLinkNameLabel => 'Name';

  @override
  String get quickLinkNamePlaceholder => 'e.g. Jellyfin';

  @override
  String get quickLinkNameRequired => 'Please enter a name.';

  @override
  String get quickLinkNotYours => 'Someone else\'s';

  @override
  String get quickLinkOrderError => 'The order could not be saved.';

  @override
  String get quickLinkPrivateBadge => 'Visible only to me';

  @override
  String get quickLinkSaveError => 'The quick link could not be saved.';

  @override
  String get quickLinkSaved => 'Quick link saved';

  @override
  String get quickLinkUrlHint =>
      'Without http:// or https://, https:// is added for you.';

  @override
  String get quickLinkUrlInvalid => 'This address cannot be read.';

  @override
  String get quickLinkUrlLabel => 'Address';

  @override
  String get quickLinkUrlPlaceholder => 'e.g. 192.168.1.5:8096';

  @override
  String get quickLinkUrlProtocol =>
      'The address must start with http:// or https://.';

  @override
  String get quickLinkUrlRequired => 'Please enter an address.';

  @override
  String get quickLinkUrlTooLong => 'This address is too long.';

  @override
  String get quickLinkVisibilityAll => 'Everyone in the household';

  @override
  String get quickLinkVisibilityHint =>
      'A private quick link only appears on your own overview.';

  @override
  String get quickLinkVisibilityLabel => 'Visible to';

  @override
  String get quickLinkVisibilityPrivate => 'Only me';

  @override
  String get quickLinksTitle => 'Quick links';

  @override
  String get feedCalendarTitle => 'Export calendar feed';

  @override
  String get feedCalendarDescription =>
      'Subscribe to your Yuvomi calendar read-only in Apple Calendar, Google Calendar, or Thunderbird.';

  @override
  String get feedCalendarHint =>
      'Anyone who knows this link can read your visible events. Only share it with your own devices.';

  @override
  String get feedBirthdaysTitle => 'Birthday calendar export';

  @override
  String get feedBirthdaysDescription =>
      'All saved birthdays and name days as yearly all-day events, including those with reminders off. Subscribe in any calendar app that supports ICS.';

  @override
  String get feedBirthdaysHint =>
      'Anyone with this link can see every birthday and name day saved in the household, including those with reminders off. Only use it on your own devices.';

  @override
  String get feedInventoryTitle => 'Export deadlines';

  @override
  String get feedInventoryDescription =>
      'Subscribe to upcoming warranty end dates and any custom tracked dates (TÜV, service, ...) from your inventory read-only in Apple Calendar, Google Calendar, or Thunderbird.';

  @override
  String get feedInventoryHint =>
      'Anyone who knows this link can see which of your items\' deadlines are coming up. Only share it with your own devices.';

  @override
  String get feedScheduleTitle => 'Export schedule';

  @override
  String get feedScheduleDescription =>
      'Subscribe to your own upcoming shifts read-only in Apple Calendar, Google Calendar, or Thunderbird.';

  @override
  String get feedScheduleHint =>
      'Anyone who knows this link can see your own upcoming shifts. Only share it with your own devices.';

  @override
  String get feedWasteTitle => 'Waste pickup feed';

  @override
  String get feedWasteDescription =>
      'Subscribe to upcoming waste pickups in your own calendar app.';

  @override
  String get feedWasteHint =>
      'Anyone who knows this link can see upcoming waste pickups. Only share it with your own devices.';

  @override
  String get feedCycleTitle => 'Export cycle';

  @override
  String get feedCycleDescription =>
      'Subscribe to your logged and predicted periods (plus ovulation and fertile window, if tracked) read-only in Apple Calendar, Google Calendar, or Thunderbird.';

  @override
  String get feedCycleHint =>
      'Anyone who knows this link can see your cycle data. Only share it with your own devices.';

  @override
  String get feedActivate => 'Activate feed';

  @override
  String get feedCopy => 'Copy address';

  @override
  String get feedCopied => 'Address copied';

  @override
  String get feedDisableConfirm =>
      'Disable the feed? Existing subscriptions will no longer receive updates.';

  @override
  String get feedDisableConfirmDetail =>
      'The link stops delivering anything immediately. Turning it back on later creates a new address that every subscriber has to enter by hand.';

  @override
  String get feedRegenerate => 'Generate new link';

  @override
  String get feedRegenerateConfirm =>
      'Generate a new link? The old link will stop working.';

  @override
  String get feedRegenerateConfirmDetail =>
      'Devices and services using the old link stop receiving updates and, depending on the app, either keep showing their last state or show nothing until the new address is entered there.';

  @override
  String get feedSubscribe => 'Subscribe in calendar app';

  @override
  String get feedUrlLabel => 'Feed address';

  @override
  String get feedShowAssignees => 'Show assigned people in the title';

  @override
  String get feedShowAssigneesHint =>
      'Adds the assigned family members to the title of every event this feed exports - e.g. “Pool party (Mom, Dad)”. Takes effect immediately for existing subscriptions.';

  @override
  String get feedIncludeBirthdays => 'Include birthdays';

  @override
  String get feedIncludeBirthdaysHint =>
      'Turn this off when you subscribe to the separate birthday feed to avoid duplicate birthdays and name days.';

  @override
  String get feedSaved => 'Saved';

  @override
  String get feedWasteTypesLabel => 'Included types';

  @override
  String get feedWasteTypesHint =>
      'Uncheck a type to leave it out of the feed. Leaving all checked (or none) includes every type.';

  @override
  String get feedPageTitle => 'Feed subscriptions';

  @override
  String get feedPageDescription =>
      'Subscribe to appointments, birthdays, meals, deadlines, shifts, pickups and cycle read-only in your own calendar app.';

  @override
  String get feedSubscribeNone =>
      'No app on this device takes calendar subscriptions. Copy the address and add it in your calendar app.';

  @override
  String get feedRegenerateDone => 'New link created';

  @override
  String get feedDisable => 'Disable feed';

  @override
  String get healthTabPrevention => 'Prevention';

  @override
  String get preventionRecFailTypeGone => 'The chosen type no longer exists.';

  @override
  String get preventionRecEmptyTitle => 'No preventive care entries yet';

  @override
  String get preventionRecEmptyBody =>
      'Vaccinations and check-ups appear here once logged.';

  @override
  String get preventionRecAdd => 'Add preventive care';

  @override
  String get preventionRecEdit => 'Edit preventive care';

  @override
  String get preventionRecSaved => 'Entry saved.';

  @override
  String get preventionRecDeleted => 'Entry deleted.';

  @override
  String get preventionRecDueTitle => 'Due / overdue';

  @override
  String preventionRecOverdueDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Overdue by $count days',
      one: 'Overdue by $count day',
    );
    return '$_temp0';
  }

  @override
  String get preventionRecDueToday => 'Due today';

  @override
  String preventionRecDueInDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Due in $count days',
      one: 'Due in $count day',
    );
    return '$_temp0';
  }

  @override
  String get preventionRecPerson => 'Person';

  @override
  String get preventionRecLoadError =>
      'Preventive care data could not be loaded.';

  @override
  String preventionRecCareBanner(String name) {
    return 'You are recording for $name.';
  }

  @override
  String get preventionRecFieldType => 'Type';

  @override
  String get preventionRecNoType => 'No type (free text name)';

  @override
  String get preventionRecFieldName => 'Name';

  @override
  String get preventionRecFieldGivenOn => 'Date';

  @override
  String get preventionRecFieldDose => 'Dose no.';

  @override
  String preventionRecDoseShort(int value) {
    return 'Dose $value';
  }

  @override
  String get preventionRecFieldProvider => 'Provider / practice';

  @override
  String get preventionRecFieldBatch => 'Batch';

  @override
  String get preventionRecFieldNote => 'Note';

  @override
  String get preventionRecFieldInterval => 'Interval';

  @override
  String get preventionRecFieldNextDue => 'Next due date (override)';

  @override
  String get preventionRecFieldOffset => 'Reminder lead time (days)';

  @override
  String get preventionRecMoreDetails => 'More details';

  @override
  String get preventionRecRequired => 'This field is required.';

  @override
  String preventionRecPersonMe(String name) {
    return '$name · Me';
  }

  @override
  String preventionRecReadOnlyBanner(String name) {
    return 'You are viewing the data of $name and may only read it.';
  }

  @override
  String get preventionRecIntervalHint =>
      'Leave empty for the interval of the type.';

  @override
  String get preventionRecOffsetHint => 'Leave empty for 30 days before.';

  @override
  String get preventionRecDoseInvalid => 'Please enter a whole number from 1.';

  @override
  String get preventionRecOffsetInvalid =>
      'Please enter a whole number from 0 to 365.';

  @override
  String get preventionRecDeleteTitle => 'Delete entry?';

  @override
  String get preventionRecClearNextDue => 'Remove due date';

  @override
  String get healthTabActivity => 'Activity';

  @override
  String get healthActPrevWeek => 'Previous week';

  @override
  String get healthActNextWeek => 'Next week';

  @override
  String get healthActAdd => 'Log workout';

  @override
  String get healthActEdit => 'Edit';

  @override
  String get healthActNoData => 'No activities this week.';

  @override
  String get healthActLogTitle => 'Training log';

  @override
  String get healthActLoadError => 'Activities could not be loaded.';

  @override
  String get healthActSaved => 'Activity saved.';

  @override
  String get healthActDeleted => 'Activity deleted.';

  @override
  String get healthActChartTitle => 'Duration per weekday';

  @override
  String get healthActTotalCount => 'Activities';

  @override
  String get healthActTotalDuration => 'Total duration';

  @override
  String get healthActTotalDistance => 'Total distance';

  @override
  String get healthActTotalCalories => 'Calories';

  @override
  String get healthActTypeRunning => 'Running';

  @override
  String get healthActTypeCycling => 'Cycling';

  @override
  String get healthActTypeSwimming => 'Swimming';

  @override
  String get healthActTypeStrength => 'Strength';

  @override
  String get healthActTypeYoga => 'Yoga';

  @override
  String get healthActTypeWalking => 'Walking';

  @override
  String get healthActTypeOther => 'Other';

  @override
  String get healthActTypeCustom => 'Custom…';

  @override
  String get healthActFieldType => 'Type';

  @override
  String get healthActTypePlaceholder => 'Select type';

  @override
  String get healthActFieldCustomType => 'Custom type';

  @override
  String get healthActFieldPerformedAt => 'Performed on';

  @override
  String get healthActFieldDuration => 'Duration (min)';

  @override
  String get healthActFieldDistance => 'Distance (km)';

  @override
  String get healthActFieldCalories => 'Calories (kcal)';

  @override
  String get healthActFieldIntensity => 'Intensity';

  @override
  String get healthActFieldNote => 'Note';

  @override
  String get healthActIntensityNone => 'Not specified';

  @override
  String get healthActIntensityLow => 'Light';

  @override
  String get healthActIntensityModerate => 'Moderate';

  @override
  String get healthActIntensityHigh => 'High';

  @override
  String get healthActMon => 'Mon';

  @override
  String get healthActTue => 'Tue';

  @override
  String get healthActWed => 'Wed';

  @override
  String get healthActThu => 'Thu';

  @override
  String get healthActFri => 'Fri';

  @override
  String get healthActSat => 'Sat';

  @override
  String get healthActSun => 'Sun';

  @override
  String healthActMin(String value) {
    return '$value min';
  }

  @override
  String healthActKm(String value) {
    return '$value km';
  }

  @override
  String healthActKcal(String value) {
    return '$value kcal';
  }

  @override
  String get healthActDeleteTitle => 'Delete activity?';

  @override
  String get healthActNumberInvalid => 'Please enter a number from 0.';

  @override
  String get healthActWholeInvalid => 'Please enter a whole number from 0.';

  @override
  String healthActWeekRange(String from, String to) {
    return '$from – $to';
  }

  @override
  String healthActDayMinutes(String day, String minutes) {
    return '$day: $minutes';
  }

  @override
  String get healthTabLabs => 'Lab values';

  @override
  String get healthDisclaimer =>
      'For personal record-keeping only. Not a substitute for professional medical advice, diagnosis or treatment.';

  @override
  String get healthLabAdd => 'Add report';

  @override
  String get healthLabEdit => 'Edit';

  @override
  String get healthLabEmptyTitle => 'No lab results yet';

  @override
  String get healthLabEmptyBody =>
      'Lab reports with reference ranges appear here.';

  @override
  String get healthLabLoadError => 'Lab values could not be loaded.';

  @override
  String get healthLabReportsTitle => 'Reports';

  @override
  String get healthLabNoAnalytes => 'No analytes recorded for this report yet.';

  @override
  String get healthLabColAnalyte => 'Analyte';

  @override
  String get healthLabColValue => 'Value';

  @override
  String get healthLabColReference => 'Reference';

  @override
  String get healthLabColFlag => 'Flag';

  @override
  String get healthLabFlagLow => 'Low';

  @override
  String get healthLabFlagNormal => 'Normal';

  @override
  String get healthLabFlagHigh => 'High';

  @override
  String get healthLabTrendTitle => 'Trend';

  @override
  String get healthLabTrendTooFew =>
      'At least two reports are needed to show a trend.';

  @override
  String get healthLabFieldReportDate => 'Report date';

  @override
  String get healthLabFieldLabName => 'Lab';

  @override
  String get healthLabFieldNote => 'Note';

  @override
  String get healthLabDateRequired => 'Report date is required.';

  @override
  String get healthLabResultsTitle => 'Analytes';

  @override
  String get healthLabResultsNone => 'No analytes yet.';

  @override
  String get healthLabResultAnalyte => 'Analyte';

  @override
  String get healthLabResultValue => 'Value';

  @override
  String get healthLabResultUnit => 'Unit';

  @override
  String get healthLabResultRefLow => 'Reference min';

  @override
  String get healthLabResultRefHigh => 'Reference max';

  @override
  String get healthLabResultFlagPreview => 'Flag:';

  @override
  String get healthLabResultAdd => 'Add analyte';

  @override
  String get healthLabResultUpdate => 'Save analyte';

  @override
  String get healthLabResultAnalyteRequired => 'Analyte name is required.';

  @override
  String get healthLabResultValueRequired => 'Please enter a valid value.';

  @override
  String get healthLabDeleteConfirm =>
      'Really delete this report? All analytes will be deleted too.';

  @override
  String get healthLabDeleteConfirmDetail =>
      'The trend charts for these values lose their data points, including the ones where this report was the only source. This cannot be undone.';

  @override
  String get healthLabDeleted => 'Report deleted.';

  @override
  String get healthLabSaved => 'Report saved.';

  @override
  String healthLabAbnormal(int count) {
    return '$count abnormal';
  }

  @override
  String healthLabAnalyteCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count analytes',
      one: '1 analyte',
    );
    return '$_temp0';
  }

  @override
  String healthLabTrendShowFor(String name) {
    return 'Show trend for $name';
  }

  @override
  String healthLabTrendUnit(String unit) {
    return 'Unit: $unit';
  }

  @override
  String healthLabReference(String range) {
    return 'Reference $range';
  }

  @override
  String get healthLabNumberInvalid => 'Please enter a number.';

  @override
  String healthLabResultRemove(String name) {
    return 'Remove $name';
  }

  @override
  String healthLabTrendHeading(String name) {
    return 'Trend · $name';
  }

  @override
  String get healthTabFasting => 'Fasting';

  @override
  String get fastingStart => 'Start fast';

  @override
  String get fastingFinish => 'Finish fast';

  @override
  String get fastingHistory => 'History';

  @override
  String get fastingNoHistory => 'No completed fasts yet';

  @override
  String get fastingEmptyBody =>
      'Start a personal fasting timer and keep your history in view.';

  @override
  String get fastingReady => 'Ready for your next fast';

  @override
  String fastingStartedAt(String date) {
    return 'Started $date';
  }

  @override
  String fastingElapsedDays(int days) {
    return 'Day $days';
  }

  @override
  String get fastingGoalTitle => 'Your goal';

  @override
  String get fastingGoalHours => 'Goal in hours';

  @override
  String get fastingGoalHint => 'Whole hours, up to 336 (14 days).';

  @override
  String get fastingUndoEnd => 'Undo end';

  @override
  String get fastingReadOnly => 'Read-only fasting journal';

  @override
  String fastingTargetAt(String date) {
    return 'Target: $date';
  }

  @override
  String get fastingSafetyDialog =>
      'Yuvomi is a tracking tool, not a medical device or medical advice. Fasting is not appropriate for everyone. Seek professional guidance, especially during pregnancy or breastfeeding, for children and adolescents, a history of eating disorders, diabetes, relevant medicines or chronic conditions. You can end a fast at any time.';

  @override
  String get fastingSafetyTitle => 'Before you begin';

  @override
  String get fastingSaveError => 'Fasting could not be saved.';

  @override
  String get fastingLoadError => 'Fasting could not be loaded.';

  @override
  String get fastingCustom => 'Custom';

  @override
  String get fastingNoGoal => 'No goal';

  @override
  String get fastingClockElapsed => 'Elapsed';

  @override
  String get fastingClockRemaining => 'Remaining';

  @override
  String get fastingLoadMore => 'Load 10 more';

  @override
  String get fastingFinishedTitle => 'Fast finished';

  @override
  String fastingRatingValue(String value) {
    return '$value out of 5 stars';
  }

  @override
  String get fastingElapsed => 'Fasting time';

  @override
  String get fastingRemaining => 'Remaining';

  @override
  String get fastingSinceLast => 'Since your last fast';

  @override
  String get fastingNoRecord => 'No record';

  @override
  String get fastingStatsTitle => 'Statistics';

  @override
  String get fastingStatsCount => 'Total fasts';

  @override
  String get fastingStatsTotal => 'Total duration';

  @override
  String get fastingStatsAverage => 'Average';

  @override
  String get fastingStatsCurrentStreak => 'Current streak';

  @override
  String get fastingStatsLongestStreak => 'Longest streak';

  @override
  String get fastingStatsWeekly => 'Fasts in the last seven days';

  @override
  String get fastingAllTime => 'All time';

  @override
  String get fastingThisYear => 'This year';

  @override
  String get fastingLast30Days => 'Last 30 days';

  @override
  String get fastingChartLegend =>
      'Actual duration (left) and recorded goal (right); values are totals for each completion date.';

  @override
  String get fastingConflict =>
      'The entry changed in the meantime. The latest state is loaded.';

  @override
  String fastingGoalReachedOver(String time) {
    return 'Goal reached · +$time';
  }

  @override
  String fastingLineElapsed(String time) {
    return 'Fasting time: $time';
  }

  @override
  String fastingLineRemaining(String time) {
    return 'Remaining: $time';
  }

  @override
  String fastingDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String fastingHours(int count) {
    return '$count hr';
  }

  @override
  String fastingMinutes(int count) {
    return '$count min';
  }

  @override
  String get fastingConfirm => 'Confirm';

  @override
  String get fastingGoalSaved => 'Goal saved.';

  @override
  String get fastingExport => 'Export CSV';

  @override
  String get fastingEarlier => 'I started earlier';

  @override
  String get fastingBackfill => 'Add completed fast';

  @override
  String get fastingEditStart => 'Edit start';

  @override
  String get fastingDeleted => 'Fast deleted';

  @override
  String get fastingCompletedFrom => 'Completed from';

  @override
  String get fastingCompletedTo => 'Completed through';

  @override
  String get fastingWallTimeError =>
      'This local time does not exist in the recorded time zone. Choose another time.';

  @override
  String get fastingZoneMode => 'Dial information';

  @override
  String get fastingZoneTimer => 'Timer only';

  @override
  String get fastingZoneEducational => 'Educational phases';

  @override
  String get fastingZoneDetails => 'About these phases';

  @override
  String get fastingZoneMeal => 'Processing the last meal';

  @override
  String get fastingZoneStored => 'Using stored energy';

  @override
  String get fastingZoneKetones => 'Increasing use of fat and ketones';

  @override
  String get fastingZoneLater => '24+ hours: individual responses vary';

  @override
  String get fastingZoneVariability =>
      'These broad phases overlap. The transition toward greater use of fat and ketones varies, often over 12-36 hours. This timer does not measure metabolic state, and longer fasting is not necessarily better.';

  @override
  String get fastingNotifications => 'Notifications';

  @override
  String get fastingStartDate => 'Start date';

  @override
  String get fastingEndDate => 'End date';

  @override
  String get fastingNote => 'Note';

  @override
  String get fastingClockDefault => 'Default timer display';

  @override
  String get fastingClockAuto => 'Automatic (based on goal)';

  @override
  String get fastingGoalNextHint =>
      'Changing the goal updates the current fast and the default for future fasts.';

  @override
  String get fastingRemindGoalToggle => 'Notify me when I reach my goal';

  @override
  String get fastingRemindNextToggle =>
      'Remind me when it is time for the next fast';

  @override
  String get fastingReminderHint =>
      'After finishing, a reminder follows after the rest of the 24-hour cycle. No reminder for goals of 24 hours or more, or without a goal.';

  @override
  String get fastingEditTitle => 'Edit fast';

  @override
  String get fastingRating => 'How do you feel?';

  @override
  String get fastingClearRating => 'Clear rating';

  @override
  String get fastingFinishedHint =>
      'The end is saved. You can adjust the times and add a rating or note.';

  @override
  String get fastingRangeError =>
      'The end must be after the start and not in the future.';

  @override
  String get fastingSettingsTitle => 'Fasting - Settings';

  @override
  String get fastingSettingsMenu => 'Settings';

  @override
  String get fastingMore => 'More actions';

  @override
  String get fastingSettingsSaved => 'Saved';

  @override
  String get fastingOverlap => 'This fast overlaps another one.';

  @override
  String fastingZoneLine(String zone) {
    return 'Time zone: $zone';
  }

  @override
  String get fastingGoalInvalid => 'Whole hours from 1 to 336.';

  @override
  String fastingStar(int value) {
    return 'Choose $value of 5 stars';
  }

  @override
  String get fastingExportNoApp => 'No app on this device accepts the file.';

  @override
  String get fastingExportFailed => 'The fasts could not be shared.';

  @override
  String get fastingFilterRange =>
      '“Completed from” must not be after “Completed to”.';

  @override
  String get fastingFilterClear => 'Clear filter';

  @override
  String get fastingNoneInRange => 'No finished fasts in this period.';

  @override
  String get cycleTitle => 'Cycle';

  @override
  String get cycleEmptyTitle => 'No cycle data yet';

  @override
  String get cycleEmptyDesc =>
      'Log your first period to see predictions, calendar and statistics.';

  @override
  String get cycleAdd => 'Add past period';

  @override
  String get cycleLoadError => 'Cycle data could not be loaded.';

  @override
  String get cycleSaved => 'Saved.';

  @override
  String get cycleTodayTitle => 'Today';

  @override
  String get cycleTodayStartPeriod => 'Period started';

  @override
  String get cycleTodayEndPeriod => 'Period ended';

  @override
  String get cycleTodayLogDay => 'Log day';

  @override
  String get cycleTodayStartedToast => 'Period logged for today.';

  @override
  String get cycleTodayEndedToast => 'Period ended.';

  @override
  String get cycleCalendarTitle => 'Calendar';

  @override
  String get cycleCalendarPrevMonth => 'Previous month';

  @override
  String get cycleCalendarNextMonth => 'Next month';

  @override
  String get cycleWeekdayMon => 'Mon';

  @override
  String get cycleWeekdayTue => 'Tue';

  @override
  String get cycleWeekdayWed => 'Wed';

  @override
  String get cycleWeekdayThu => 'Thu';

  @override
  String get cycleWeekdayFri => 'Fri';

  @override
  String get cycleWeekdaySat => 'Sat';

  @override
  String get cycleWeekdaySun => 'Sun';

  @override
  String get cycleLegendPeriod => 'Period';

  @override
  String get cycleLegendToday => 'Today';

  @override
  String get cycleLegendLogged => 'Entry';

  @override
  String get cycleHistoryTitle => 'History';

  @override
  String get cycleHistoryOngoing => 'ongoing';

  @override
  String cycleHistoryFlowHeaviest(String value) {
    return 'Max. $value';
  }

  @override
  String get cycleFlowLabel => 'Flow';

  @override
  String get cycleFlowNone => 'None';

  @override
  String get cycleFlowSpotting => 'Spotting';

  @override
  String get cycleFlowLight => 'Light';

  @override
  String get cycleFlowMedium => 'Medium';

  @override
  String get cycleFlowHeavy => 'Heavy';

  @override
  String get cycleSymptomLabel => 'Symptoms';

  @override
  String get cycleSymptomCramps => 'Cramps';

  @override
  String get cycleSymptomHeadache => 'Headache';

  @override
  String get cycleSymptomBackache => 'Back pain';

  @override
  String get cycleSymptomBloating => 'Bloating';

  @override
  String get cycleSymptomTenderBreasts => 'Tender breasts';

  @override
  String get cycleSymptomAcne => 'Acne';

  @override
  String get cycleSymptomFatigue => 'Fatigue';

  @override
  String get cycleSymptomNausea => 'Nausea';

  @override
  String get cycleSymptomCravings => 'Cravings';

  @override
  String get cycleSymptomInsomnia => 'Insomnia';

  @override
  String get cycleSymptomConstipation => 'Constipation';

  @override
  String get cycleSymptomDiarrhea => 'Diarrhea';

  @override
  String get cycleSymptomJointPain => 'Joint pain';

  @override
  String get cycleSymptomDizziness => 'Dizziness';

  @override
  String get cycleSymptomHotFlashes => 'Hot flashes';

  @override
  String get cycleSymptomSwelling => 'Swelling';

  @override
  String get cycleSymptomLibidoChange => 'Libido change';

  @override
  String get cycleSymptomDischargeChange => 'Discharge change';

  @override
  String get cycleSymptomAppetiteChange => 'Appetite change';

  @override
  String get cycleSymptomConcentrationDifficulty => 'Difficulty concentrating';

  @override
  String get cycleIntensityMild => 'Mild';

  @override
  String get cycleIntensityModerate => 'Moderate';

  @override
  String get cycleIntensitySevere => 'Severe';

  @override
  String get cycleBbtLabel => 'Basal body temperature';

  @override
  String get cycleBbtPlaceholder => 'e.g. 36.50';

  @override
  String get cycleBbtUnitLabel => 'Unit';

  @override
  String get cycleBbtCelsius => '°C';

  @override
  String get cycleBbtFahrenheit => '°F';

  @override
  String get cycleBbtHint =>
      'Optional. With regular measurements, a temperature rise can confirm ovulation for the current cycle.';

  @override
  String get cycleMoodGreat => 'Great';

  @override
  String get cycleMoodGood => 'Good';

  @override
  String get cycleMoodNeutral => 'Neutral';

  @override
  String get cycleMoodSensitive => 'Sensitive';

  @override
  String get cycleMoodSad => 'Sad';

  @override
  String get cycleMoodIrritable => 'Irritable';

  @override
  String get cycleMoodAnxious => 'Anxious';

  @override
  String get cycleFieldStartDate => 'Start';

  @override
  String get cycleFieldEndDate => 'End (optional)';

  @override
  String get cycleFieldNote => 'Note';

  @override
  String get cyclePeriodAdd => 'Add past period';

  @override
  String get cyclePeriodEdit => 'Edit period';

  @override
  String get cyclePeriodWarningFuture =>
      'Start date is in the future - predictions are based only on past periods.';

  @override
  String get cyclePeriodWarningOverlap =>
      'Overlaps with an already logged period.';

  @override
  String get cycleDayLogTitle => 'Log day';

  @override
  String get cycleMucusLabel => 'Cervical mucus';

  @override
  String get cycleMucusHint =>
      'Optional. Changes in texture can help narrow down the fertile window.';

  @override
  String get cycleMucusNone => 'None';

  @override
  String get cycleMucusDry => 'Dry';

  @override
  String get cycleMucusSticky => 'Sticky';

  @override
  String get cycleMucusCreamy => 'Creamy';

  @override
  String get cycleMucusWatery => 'Watery';

  @override
  String get cycleMucusEggwhite => 'Egg white';

  @override
  String get cycleTestLabel => 'Tests';

  @override
  String get cycleTestLhLabel => 'LH test';

  @override
  String get cycleTestPregnancyLabel => 'Pregnancy test';

  @override
  String get cycleTestUnset => 'Not tested';

  @override
  String get cycleTestNegative => 'Negative';

  @override
  String get cycleTestPositive => 'Positive';

  @override
  String get cycleFeelingsLabel => 'Feelings';

  @override
  String get cycleIntimacyLabel => 'Intimacy';

  @override
  String get cycleIntimacyHint =>
      'Stays private even when this day is shared with the family.';

  @override
  String get cycleIntimacyNone => 'Not specified';

  @override
  String get cycleIntimacyProtected => 'Protected';

  @override
  String get cycleIntimacyUnprotected => 'Unprotected';

  @override
  String get cycleIntimacySolo => 'Solo';

  @override
  String get cycleEndBeforeStart => 'The end can\'t be before the start.';

  @override
  String get cyclePeriodDeleted => 'Period deleted.';

  @override
  String get cycleLogDeleted => 'Day entry deleted.';

  @override
  String get healthTabCycle => 'Cycle';

  @override
  String cycleDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '$count day',
    );
    return '$_temp0';
  }

  @override
  String cycleLengthDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cycle $count days',
      one: 'Cycle $count day',
    );
    return '$_temp0';
  }

  @override
  String cycleDayFormTitle(String date) {
    return 'Log day · $date';
  }

  @override
  String get cycleMoreDetails => 'More details';

  @override
  String get cycleMoreDetailsHint =>
      'Basal temperature, cervical mucus, tests, intimacy';

  @override
  String cycleTempRange(String low, String high, String unit) {
    return 'The basal temperature lies between $low and $high $unit.';
  }

  @override
  String cycleSymptomWith(String symptom, String strength) {
    return '$symptom · $strength';
  }

  @override
  String get cycleLegendIntimacy => 'Intimacy';

  @override
  String get cycleNoPeriodsYet => 'No periods recorded yet.';

  @override
  String get cyclePhaseMenstruation => 'Menstruation';

  @override
  String get cyclePhaseFollicular => 'Follicular phase';

  @override
  String get cyclePhaseFertile => 'Fertile window';

  @override
  String get cyclePhaseOvulation => 'Ovulation';

  @override
  String get cyclePhaseLuteal => 'Luteal phase';

  @override
  String get cycleStatusNextPeriod => 'Next period';

  @override
  String get cycleStatusToday => 'expected today';

  @override
  String get cycleStatusFertileWindow => 'Fertile window';

  @override
  String get cycleStatusOvulation => 'Ovulation';

  @override
  String get cycleStatusOvulationConfirmed => 'Ovulation confirmed';

  @override
  String get cycleStatusAvgCycle => 'Avg. cycle length';

  @override
  String get cycleStatusAvgPeriod => 'Avg. period length';

  @override
  String get cycleStatusCycleVariation => 'Cycle variation';

  @override
  String get cycleStatusRegular => 'Regular';

  @override
  String get cycleStatusIrregular => 'Irregular';

  @override
  String get cycleStatusNotEnoughData => 'Not enough data';

  @override
  String get cycleStatusFertilitySuppressedNote =>
      'Fertile window paused: hormonal contraception.';

  @override
  String cycleStatusNextPeriodRangeSub(String date) {
    return 'Average: $date';
  }

  @override
  String get cycleStatsSourceDefault =>
      'Default assumption (no history logged yet)';

  @override
  String get cycleTrendsTypical => 'Typical';

  @override
  String get cycleTrendsAtypical => 'Atypical';

  @override
  String get cycleLegendPredicted => 'Predicted';

  @override
  String get cycleLegendFertile => 'Fertile';

  @override
  String get cycleLegendOvulation => 'Ovulation';

  @override
  String get cycleFertilityDisclaimer =>
      'Fertile window and ovulation are estimated with the calendar method. They are not a form of contraception and no substitute for medical advice.';

  @override
  String get cycleFertilityDisclaimerConfirmed =>
      'This cycle\'s ovulation was confirmed by a temperature rise. Future cycles still rely on the calendar method; this does not replace contraception or medical advice.';

  @override
  String get cycleBubblePeriodToday => 'Period expected today - start it now?';

  @override
  String get cycleBubblePeriodStillOpen =>
      'Your period is still logged as ongoing - end it now?';

  @override
  String get cyclePregnancyTitle => 'Pregnancy';

  @override
  String cyclePregnancyWeek(String weeks, int days) {
    return 'Week $weeks + $days';
  }

  @override
  String cyclePregnancyTrimester(int n) {
    return 'Trimester $n';
  }

  @override
  String cyclePregnancyDueDate(String date) {
    return 'Due date: $date';
  }

  @override
  String get cyclePregnancyProgressLabel => 'Pregnancy progress';

  @override
  String get cyclePregnancyNoDate =>
      'Pregnancy active. Set a due date to see gestational week and countdown.';

  @override
  String get cyclePregnancyPaused => 'Cycle predictions are paused.';

  @override
  String cycleRingDayBadge(String day) {
    return 'Day $day';
  }

  @override
  String get cycleSettingsOpen => 'Settings';

  @override
  String get cycleSettingsTitle => 'Cycle settings';

  @override
  String get cycleSettingsCycleLength => 'Average cycle length';

  @override
  String get cycleSettingsPeriodLength => 'Average period length';

  @override
  String get cycleSettingsLutealLength => 'Luteal phase length';

  @override
  String get cycleSettingsDaysUnit => 'days';

  @override
  String get cycleSettingsTrackFertility => 'Show fertile window';

  @override
  String get cycleSettingsAutoHint =>
      'Leave either field empty and Yuvomi works out the value from the periods you have logged.';

  @override
  String get cycleSettingsRemindPeriodDaysBefore => 'Period reminder';

  @override
  String get cycleSettingsRemindOff => 'Off';

  @override
  String get cycleSettingsRemindSameDay => 'On the day';

  @override
  String get cycleSettingsRemindPeriodDaysBeforeHint =>
      'Notifies you before your predicted next period starts.';

  @override
  String get cycleSettingsRemindLogDaily => 'Remind me daily to log';

  @override
  String get cycleSettingsDefaultVisibility =>
      'Default visibility for new entries';

  @override
  String get cycleSettingsDefaultVisibilityHint =>
      'Applies to newly logged periods and daily entries. Still adjustable per entry.';

  @override
  String get cycleSettingsPregnancyMode => 'Pregnancy mode';

  @override
  String get cycleSettingsDueDate => 'Estimated due date';

  @override
  String get cycleSettingsPregnancyHint =>
      'In pregnancy mode, period and ovulation predictions are paused. Daily logging stays available.';

  @override
  String get cycleSettingsSaved => 'Settings saved.';

  @override
  String get cycleSettingsContraception => 'Contraception method';

  @override
  String get cycleSettingsContraceptionHint =>
      'Hormonal methods automatically pause fertile-window predictions.';

  @override
  String get cycleSettingsContraceptionUnset => 'Not specified';

  @override
  String get cycleSettingsPerimenopauseMode => 'Perimenopause mode';

  @override
  String get cycleSettingsPerimenopauseModeHint =>
      'Predictions show as a range instead of a single date; the regularity judgment is turned off.';

  @override
  String get cycleSettingsShowPms => 'Show PMS window';

  @override
  String get cycleSettingsNotifyPartner => 'Notify a partner';

  @override
  String get cycleSettingsNotifyPartnerHint =>
      'The chosen person only receives the predicted date, never symptoms, notes, or any other entries.';

  @override
  String get cycleSettingsNotifyPartnerNoEligible =>
      'No eligible household member available - only members with access to the Health module can be notified.';

  @override
  String get cycleSettingsNotifyPartnerDaysBefore => 'Partner reminder timing';

  @override
  String get cycleSaveError => 'Could not be saved.';

  @override
  String get cycleContraceptionNone => 'None';

  @override
  String get cycleContraceptionPill => 'Pill';

  @override
  String get cycleContraceptionHormonalIud => 'Hormonal IUD';

  @override
  String get cycleContraceptionCopperIud => 'Copper IUD';

  @override
  String get cycleContraceptionImplant => 'Implant';

  @override
  String get cycleContraceptionInjection => 'Injection';

  @override
  String get cycleContraceptionPatch => 'Patch';

  @override
  String get cycleContraceptionRing => 'Vaginal ring';

  @override
  String get cycleContraceptionCondom => 'Condom';

  @override
  String get cycleContraceptionOther => 'Other';

  @override
  String cycleInDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'in $count days',
      one: 'in $count day',
    );
    return '$_temp0';
  }

  @override
  String cycleOverdueDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days late',
      one: '$count day late',
    );
    return '$_temp0';
  }

  @override
  String cycleSourceHistory(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Based on your last $count periods',
      one: 'Based on your last period',
    );
    return '$_temp0';
  }

  @override
  String cycleSourceHistoryOther(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Based on the last $count periods',
      one: 'Based on the last period',
    );
    return '$_temp0';
  }

  @override
  String cycleSourceInsufficient(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Default for now - log $count more periods for a personalized prediction',
      one:
          'Default for now - log $count more period for a personalized prediction',
    );
    return '$_temp0';
  }

  @override
  String cyclePeriodOverdueHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Period is $count days overdue - start it now?',
      one: 'Period is $count day overdue - start it now?',
    );
    return '$_temp0';
  }

  @override
  String cyclePregnancyCountdown(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days to go',
      one: '$count day to go',
    );
    return '$_temp0';
  }

  @override
  String cyclePregnancyOverdue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days overdue',
      one: '$count day overdue',
    );
    return '$_temp0';
  }

  @override
  String cycleRingLabel(String phase, int day, int total) {
    return '$phase · Cycle day $day of $total';
  }

  @override
  String cycleWholeDays(int first, int last) {
    return 'Whole days from $first to $last.';
  }

  @override
  String get cycleSettingsApplyToAllHint =>
      'Sets all previously logged periods and daily entries to the visibility selected above.';

  @override
  String cycleSettingsApplyToAllValue(String visibility) {
    return 'Set all entries to $visibility';
  }

  @override
  String cycleSettingsApplyToAllConfirm(String visibility) {
    return 'Set all existing cycle entries to $visibility?';
  }

  @override
  String get cycleImportButton => 'Import';

  @override
  String get cycleImportTitle => 'Import period history';

  @override
  String get cycleImportExplainer =>
      'CSV file or pasted text: one row per period as \"start_date,end_date\" (end date optional), dates as YYYY-MM-DD or DD.MM.YYYY, separated by comma or semicolon.';

  @override
  String get cycleImportFileLabel => 'Choose CSV file';

  @override
  String get cycleImportPasteLabel => 'Or paste CSV text';

  @override
  String cycleImportResultToast(String imported, String skipped) {
    return '$imported imported, $skipped skipped.';
  }

  @override
  String get cycleImportErrorsTitle => 'These rows could not be imported:';

  @override
  String get cycleImportEmptyError => 'Please choose a CSV file or paste text.';

  @override
  String get cycleImportError => 'Import failed.';

  @override
  String get cycleFeedLink =>
      'Subscribe to the predicted cycle in your calendar';

  @override
  String cycleImportTooLarge(String limitKb) {
    return 'The text is larger than $limitKb KB. Import the periods in smaller parts.';
  }

  @override
  String get cycleImportNoRows =>
      'The file only has a header row and no periods.';

  @override
  String cycleImportTooManyRows(String limit) {
    return 'An import can hold at most $limit periods. Split the file.';
  }

  @override
  String cycleSettingsApplyToAllDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Visibility updated ($count entries).',
      one: 'Visibility updated ($count entry).',
    );
    return '$_temp0';
  }

  @override
  String get cycleTrendsTitle => 'Trends';

  @override
  String get cycleTrendsCycleLength => 'Cycle length';

  @override
  String get cycleTrendsSymptomFrequency => 'Symptom frequency';

  @override
  String get cycleTrendsSeverityTrend => 'Severity trend';

  @override
  String cycleTrendsCyclePatternSentence(
    String symptom,
    int occurred,
    int total,
    String phase,
  ) {
    return 'You logged $symptom during $phase in $occurred of $total recent cycles.';
  }

  @override
  String cycleTrendsCyclePatternDaysBefore(String symptom, int days) {
    return '$symptom often occurs $days days before your period.';
  }

  @override
  String cycleTrendsCyclePatternNone(String symptom, int total) {
    return '$symptom hasn\'t recurred in your last $total cycles.';
  }

  @override
  String cycleTrendsTypicalRangeLabel(int min, int max) {
    return 'Typical range: $min-$max days';
  }

  @override
  String get cycleTrendsSymptomTracked => 'Logged';

  @override
  String get cycleTrendsSymptomPredicted => 'Often occurs here';

  @override
  String get cycleTrendsPhaseOther => 'Other';

  @override
  String get cycleTrendsDetails => 'Details';

  @override
  String get cycleTrendsFeelingFrequency => 'Feelings frequency';

  @override
  String get cycleTrendsFlowLoad => 'Flow intensity per cycle';

  @override
  String get cycleTrendsFlowLoadCaption =>
      'Based on your flow entries - the more complete your logging, the more meaningful this is.';

  @override
  String cycleTrendsFlowLoadValue(int load, String days) {
    return '$load ($days logged)';
  }

  @override
  String get cycleTrendsHeavyBleedingHintHeavy =>
      'Your recent periods were repeatedly logged as \"heavy\" - worth mentioning at your next medical check-up.';

  @override
  String get cycleTrendsHeavyBleedingHintLong =>
      'At least one of your recent periods lasted longer than a week - worth mentioning at your next medical check-up.';

  @override
  String get cycleTrendsPainTitle => 'Pain';

  @override
  String get cycleTrendsPainCurrentCycleLabel => 'Pain days this cycle';

  @override
  String get cycleTrendsPainAvgPerCycleLabel => 'Avg. pain days per cycle';

  @override
  String get cycleTrendsPainAvgIntensityLabel => 'Avg. intensity';

  @override
  String cycleBubblePeakPainDay(String symptom) {
    return 'Today is often your strongest pain day ($symptom), based on your pattern.';
  }

  @override
  String cycleBubbleLikelySymptomsToday(String symptoms) {
    return 'Likely today: $symptoms';
  }

  @override
  String cycleBubblePmsWindow(String weekday) {
    return 'PMS window likely from $weekday';
  }

  @override
  String cycleBubbleUpcomingSymptom(String weekday, String symptom) {
    return 'Likely from $weekday: $symptom';
  }

  @override
  String get cycleCalendarLikelihoodTitle => 'Symptom patterns';

  @override
  String get cycleCalendarLikelihoodCaption =>
      'Pick a symptom to see which days it often occurs on, based on your history.';

  @override
  String get cycleLegendPms => 'PMS window (pattern)';

  @override
  String cycleTrendsChartLabel(String title, String values) {
    return '$title: $values';
  }

  @override
  String get healthTabNutrition => 'Nutrition';

  @override
  String get nutritionEmptyTitle => 'No nutrition logged yet';

  @override
  String get nutritionEmptyDesc =>
      'Log what you ate - the numbers are on the packet.';

  @override
  String get nutritionAdd => 'Log nutrition';

  @override
  String get nutritionEdit => 'Edit entry';

  @override
  String get nutritionSaved => 'Entry saved.';

  @override
  String get nutritionDeleted => 'Entry deleted.';

  @override
  String get nutritionEntriesTitle => 'Entries';

  @override
  String get nutritionTodayTitle => 'Today';

  @override
  String get nutritionTargetTitle => 'Daily target';

  @override
  String get nutritionTargetSet => 'Set target';

  @override
  String get nutritionTargetEdit => 'Edit target';

  @override
  String get nutritionTargetHint =>
      'Leave blank what you do not want to track. A 0 is a target, an empty field is not.';

  @override
  String get nutritionTargetNone => 'No daily target set yet.';

  @override
  String get nutritionTargetNoneHint =>
      'Without a target this page only shows what has added up.';

  @override
  String get nutritionTargetSaved => 'Daily target saved.';

  @override
  String nutritionOfTarget(String value, String target, String unit) {
    return '$value of $target $unit';
  }

  @override
  String nutritionNoTargetValue(String value, String unit) {
    return '$value $unit';
  }

  @override
  String get nutritionLoadError => 'Nutrition data could not be loaded.';

  @override
  String get nutritionFieldTitle => 'Name';

  @override
  String get nutritionFieldConsumedAt => 'Time';

  @override
  String get nutritionFieldMealType => 'Meal';

  @override
  String get nutritionFieldNoMealType => 'No meal';

  @override
  String get nutritionFieldNote => 'Note';

  @override
  String get nutritionMealBreakfast => 'Breakfast';

  @override
  String get nutritionMealLunch => 'Lunch';

  @override
  String get nutritionMealDinner => 'Dinner';

  @override
  String get nutritionMealSnack => 'Snack';

  @override
  String get nutritionEnergyKcal => 'Energy';

  @override
  String get nutritionFat => 'Fat';

  @override
  String get nutritionSaturatedFat => 'of which saturates';

  @override
  String get nutritionCarbs => 'Carbohydrate';

  @override
  String get nutritionSugar => 'of which sugars';

  @override
  String get nutritionProtein => 'Protein';

  @override
  String get nutritionSalt => 'Salt';

  @override
  String get nutritionFiber => 'Fibre';

  @override
  String get nutritionUnitKcal => 'kcal';

  @override
  String get nutritionUnitG => 'g';

  @override
  String get nutritionMoreDetails => 'More details';

  @override
  String get nutritionEntryGone => 'This entry no longer exists.';

  @override
  String get nutritionVisibilityPrivate => 'Only me';

  @override
  String get nutritionVisibilityAll => 'All family members';

  @override
  String nutritionFieldStep(String step) {
    return 'Enter a value in steps of $step.';
  }

  @override
  String nutritionFieldMax(String max) {
    return 'At most $max.';
  }

  @override
  String get nutritionDeleteTitle => 'Delete entry?';

  @override
  String get nutritionMoreDetailsHint => 'Fat, carbohydrate, protein, note';

  @override
  String get ownHealthTitle => 'Health';

  @override
  String get ownHealthDescription =>
      'Choose which health views appear for you.';

  @override
  String get ownHealthCycleLabel => 'Show cycle';

  @override
  String get ownHealthCycleHint =>
      'Applies to your own view only. Turning it off leaves the cycle visible for everyone else in the household.';

  @override
  String get ownHealthCycleHouseholdOff =>
      'The cycle is currently switched off for the whole household, so it appears for nobody.';

  @override
  String get ownHealthCycleSaved => 'Cycle view saved.';

  @override
  String get ownHealthCycleSettingsHint =>
      'Cycle length, contraception, reminders and pregnancy mode are set on the cycle page.';

  @override
  String get ownHealthNotifyLabel => 'Notify caregivers when something is due';

  @override
  String get ownHealthNotifyHint =>
      'A caregiver can already see what\'s due when they open the app. Turning this on also sends them a push notification naming you - off by default, since caregiving access alone does not mean a notification.';

  @override
  String get ownHealthNotifySaved => 'Notification setting saved.';

  @override
  String get ownHealthVisibilityTitle => 'Default visibility';

  @override
  String get ownHealthVisibilityHint =>
      'What new entries start as. You can still change it on every entry.';

  @override
  String get ownHealthVisibilityOther => 'Other areas';

  @override
  String get ownHealthVisibilityApply => 'Move existing entries too';

  @override
  String ownHealthVisibilityApplyHint(String area) {
    return 'Saved. Should the existing entries under $area be changed as well?';
  }

  @override
  String ownHealthVisibilityApplied(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries changed.',
      one: 'One entry changed.',
    );
    return '$_temp0';
  }

  @override
  String get ownHealthVisibilityCaregivers =>
      'Anyone allowed to record for you also sees your private entries, except the cycle diary. An admin sets this under members.';

  @override
  String get healthExportTitle => 'Export (CSV)';

  @override
  String get healthExportFrom => 'From';

  @override
  String get healthExportTo => 'To';

  @override
  String get healthExportVitals => 'Vitals';

  @override
  String get healthExportActivities => 'Activities';

  @override
  String get healthExportLabs => 'Lab results';

  @override
  String get healthExportMedsLogs => 'Dose log';

  @override
  String get cycleExportCsv => 'Export as CSV';

  @override
  String get healthExportHint =>
      'Shares the data of the chosen period as a CSV file. Without a date, everything counts.';

  @override
  String get healthExportFailed => 'The export could not be passed on.';

  @override
  String get healthExportClear => 'Clear date';

  @override
  String get healthExportNoDate => 'No date';

  @override
  String get vitalTrendTitle => 'Trend';

  @override
  String get vitalTrendWeek => 'Week';

  @override
  String get vitalTrendMonth => 'Month';

  @override
  String get vitalTrendYear => 'Year';

  @override
  String get vitalTrendPrevious => 'Previous period';

  @override
  String get vitalTrendNext => 'Next period';

  @override
  String get vitalTrendBars =>
      'Bars: systolic at the top, diastolic at the bottom';

  @override
  String get vitalTrendNoData => 'No measurements in the selected period.';

  @override
  String get vitalTrendSparse => 'Too few readings to show a trend.';

  @override
  String get adherenceTitle => 'Adherence';

  @override
  String adherencePeriod(int days) {
    return 'Last $days days';
  }

  @override
  String adherenceSummary(int taken, int planned) {
    return '$taken of $planned taken';
  }

  @override
  String get adherenceNoData => 'No planned doses in this period yet.';

  @override
  String get adherenceNotStarted => 'No dose logged yet';

  @override
  String adherenceOf(String name) {
    return 'Adherence · $name';
  }

  @override
  String vitalTrendHeading(String kind) {
    return '$kind: trend';
  }

  @override
  String get vitalTrendOffline =>
      'Offline: only the values of the last 90 days.';

  @override
  String get vitalTrendFailed => 'Trend not loaded.';

  @override
  String vitalTrendSpread(int count, String low, String high) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count readings',
      one: 'One reading',
    );
    return '$_temp0, from $low to $high';
  }

  @override
  String vitalTrendCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count readings',
      one: 'One reading',
    );
    return '$_temp0';
  }

  @override
  String get inventoryOdometerChartTitle => 'Odometer over time';

  @override
  String get housekeepingCheckIn => 'Check in';

  @override
  String get housekeepingCheckOut => 'Check out';

  @override
  String get housekeepingCheckInAgain => 'Check in again';

  @override
  String housekeepingCheckedInAt(String time) {
    return 'Checked in at $time';
  }

  @override
  String housekeepingVisitToday(String from, String to) {
    return 'Here today: $from – $to';
  }

  @override
  String housekeepingVisitRecordedAt(String time) {
    return 'Visit recorded at $time';
  }

  @override
  String get housekeepingNotHereToday => 'Not here yet today';

  @override
  String housekeepingHourly(String amount) {
    return '$amount per hour';
  }

  @override
  String get housekeepingScheduleDaily => 'Every visit';

  @override
  String get housekeepingScheduleTwiceMonthly => 'Twice a month';

  @override
  String get housekeepingScheduleMonthly => 'Monthly';

  @override
  String get housekeepingPresent => 'Currently here';

  @override
  String housekeepingPresentSince(String time) {
    return 'Here since $time';
  }

  @override
  String housekeepingPresentNames(String names) {
    return 'Currently here: $names';
  }

  @override
  String housekeepingVisitsIn(String month) {
    return 'Visits in $month';
  }

  @override
  String get housekeepingNoVisits => 'No visits yet';

  @override
  String housekeepingSince(String time) {
    return 'since $time';
  }

  @override
  String get housekeepingPending => 'Pending';

  @override
  String get housekeepingPaid => 'Paid';

  @override
  String get housekeepingNoWorkerTitle => 'No housekeeper profile';

  @override
  String get housekeepingNoWorkerHint =>
      'An admin creates the profile, with contacts, rate and payment schedule.';

  @override
  String housekeepingCheckedInNamed(String name) {
    return '$name checked in.';
  }

  @override
  String housekeepingCheckedOutNamed(String name) {
    return '$name checked out.';
  }

  @override
  String housekeepingCalendarTitle(String name) {
    return 'Housekeeping: $name';
  }

  @override
  String housekeepingPaymentTitle(String name) {
    return 'Pay $name for housekeeping';
  }

  @override
  String housekeepingPaymentDescription(String date, String amount) {
    return 'Housekeeping visit on $date. Amount due: $amount.';
  }

  @override
  String get housekeepingUnnamed => 'Housekeeper';

  @override
  String get housekeepingFailAlreadyIn =>
      'This housekeeper is already checked in.';

  @override
  String get housekeepingFailNotIn =>
      'This housekeeper is already checked out.';

  @override
  String get housekeepingFailTooLate =>
      'This check-out can no longer be taken back.';

  @override
  String get housekeepingFailReadOnly => 'You may only view housekeeping.';

  @override
  String get housekeepingFailNoAccess =>
      'You no longer have access to housekeeping.';

  @override
  String get housekeepingFailGone =>
      'This housekeeper no longer exists. The page is reloaded.';

  @override
  String get housekeepingProfileTitle => 'Housekeeper profile';

  @override
  String get housekeepingPhone => 'Phone';

  @override
  String get housekeepingEmail => 'Email';

  @override
  String get housekeepingNotes => 'Notes';

  @override
  String get housekeepingBilling => 'Billing type';

  @override
  String get housekeepingDailyRate => 'Daily rate';

  @override
  String get housekeepingHourlyRate => 'Hourly rate';

  @override
  String get housekeepingSchedule => 'Payment schedule';

  @override
  String get housekeepingFailAdminOnly =>
      'Only an admin with the administration signed in may do this (More → Administration).';

  @override
  String get housekeepingFailAmountsHidden =>
      'Only someone who may see housekeeping amounts can mark a payment.';

  @override
  String get housekeepingFailInvalid =>
      'The server does not accept these details.';

  @override
  String get housekeepingPrevMonth => 'Previous month';

  @override
  String get housekeepingNextMonth => 'Next month';

  @override
  String get housekeepingCurrentMonth => 'Current';

  @override
  String housekeepingMonthLine(int count, String pending, String paid) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count visits',
      one: '1 visit',
    );
    return '$_temp0 · pending $pending · paid $paid';
  }

  @override
  String housekeepingMonthCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count visits',
      one: '1 visit',
    );
    return '$_temp0';
  }

  @override
  String housekeepingNoVisitsInMonth(String month) {
    return 'No visits recorded in $month.';
  }

  @override
  String get housekeepingPayments => 'Payments';

  @override
  String housekeepingPaymentsOpen(String month, String total, String pending) {
    return '$month: $total, $pending of it pending';
  }

  @override
  String housekeepingPaymentsAllPaid(String month, String total) {
    return '$month: $total, all paid';
  }

  @override
  String get housekeepingReport => 'Visit report';

  @override
  String get housekeepingVisitDate => 'Visit date';

  @override
  String get housekeepingMinutesWorked => 'Minutes worked';

  @override
  String get housekeepingComputedAmount => 'Computed amount';

  @override
  String get housekeepingExtras => 'Extras';

  @override
  String get housekeepingTotal => 'Total payment';

  @override
  String get housekeepingPaymentStatus => 'Payment status';

  @override
  String get housekeepingReceipt => 'Payment receipt';

  @override
  String get housekeepingMarkPaid => 'Mark paid';

  @override
  String get housekeepingMarkPaidConfirm => 'Mark this visit as paid?';

  @override
  String get housekeepingMarkPaidDetail =>
      'Only an admin can undo this afterwards.';

  @override
  String get housekeepingMarkPaidDetailTask =>
      'The linked payment task is checked off as well. Only an admin can undo this afterwards.';

  @override
  String get housekeepingEditVisit => 'Edit visit';

  @override
  String get housekeepingDeleteVisit => 'Delete visit';

  @override
  String get housekeepingVisitSaved => 'Visit updated.';

  @override
  String housekeepingVisitPaidNamed(String date) {
    return 'Visit on $date paid.';
  }

  @override
  String housekeepingVisitDeletedNamed(String date) {
    return 'Visit on $date deleted.';
  }

  @override
  String get housekeepingSettledAdminOnly =>
      'Only an admin can change or delete it';

  @override
  String get housekeepingAmountInvalid =>
      'Please enter an amount of 0 or more.';

  @override
  String get housekeepingMinutesInvalid =>
      'Please enter the minutes as a whole number.';

  @override
  String get housekeepingTabVisits => 'Visits';

  @override
  String get housekeepingTabChores => 'Chores';

  @override
  String get housekeepingTasks => 'Cleaning tasks';

  @override
  String get housekeepingNoTasks => 'No housekeeping tasks yet.';

  @override
  String get housekeepingOverdue => 'Overdue';

  @override
  String get housekeepingDueToday => 'Due today';

  @override
  String housekeepingEveryDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Every $days days',
      one: 'Every day',
    );
    return '$_temp0';
  }

  @override
  String housekeepingCompleteTask(String name) {
    return 'Complete $name';
  }

  @override
  String housekeepingTaskDone(String name) {
    return '“$name” done.';
  }

  @override
  String get housekeepingTaskUndone => 'Completion reset';

  @override
  String get housekeepingAddTask => 'Add task';

  @override
  String get housekeepingEditTask => 'Edit task';

  @override
  String get housekeepingDeleteTask => 'Delete task';

  @override
  String get housekeepingTaskName => 'Task';

  @override
  String get housekeepingTaskNameHint => 'Example: Clean bathrooms';

  @override
  String get housekeepingTaskArea => 'Area';

  @override
  String get housekeepingTaskAreaHint => 'Example: Bathroom';

  @override
  String get housekeepingTaskFrequency => 'Frequency in days';

  @override
  String get housekeepingTaskFieldMissing => 'Please fill this in.';

  @override
  String get housekeepingTaskFrequencyInvalid =>
      'Please enter a whole number from 1.';

  @override
  String get housekeepingTaskCreated => 'Housekeeping task created.';

  @override
  String get housekeepingTaskSaved => 'Task updated';

  @override
  String housekeepingTaskDeleted(String name) {
    return '“$name” deleted.';
  }

  @override
  String get housekeepingTaskTemplates => 'Suggested chores';

  @override
  String get housekeepingTaskTemplatesHint => 'Tap one to add it.';

  @override
  String get housekeepingOwnTask => 'Add custom chore';

  @override
  String get housekeepingTemplateCleanBathrooms => 'Clean bathrooms';

  @override
  String get housekeepingTemplateCleanBathroomsArea => 'Bathrooms';

  @override
  String get housekeepingTemplateMopKitchenFloor => 'Mop kitchen floor';

  @override
  String get housekeepingTemplateMopKitchenFloorArea => 'Kitchen';

  @override
  String get housekeepingTemplateDustLivingRoom => 'Dust living room';

  @override
  String get housekeepingTemplateDustLivingRoomArea => 'Living room';

  @override
  String get housekeepingTemplateChangeBedLinens => 'Change bed linens';

  @override
  String get housekeepingTemplateChangeBedLinensArea => 'Bedrooms';

  @override
  String get housekeepingTemplateCleanRefrigerator => 'Clean refrigerator';

  @override
  String get housekeepingTemplateCleanRefrigeratorArea => 'Kitchen';

  @override
  String get housekeepingTemplateCleanWindows => 'Clean windows';

  @override
  String get housekeepingTemplateCleanWindowsArea => 'Whole house';

  @override
  String get housekeepingTemplateDeepCleanOven => 'Deep clean oven';

  @override
  String get housekeepingTemplateDeepCleanOvenArea => 'Kitchen';

  @override
  String get housekeepingTemplateWashOutdoor => 'Wash balcony/patio';

  @override
  String get housekeepingTemplateWashOutdoorArea => 'Outdoor';

  @override
  String get housekeepingSupply => 'Missing product';

  @override
  String get housekeepingSupplyName => 'Product name';

  @override
  String get housekeepingSupplyHint => 'What is missing?';

  @override
  String get housekeepingSupplyQuantity => 'Quantity (optional)';

  @override
  String get housekeepingSupplyAdd => 'Add to shopping list';

  @override
  String get housekeepingSupplyAdded => 'Added to the shopping list.';

  @override
  String get housekeepingFailNoShopping =>
      'You may not change the shopping list.';

  @override
  String get housekeepingMaintenance => 'Maintenance';

  @override
  String get housekeepingNoMaintenance => 'Nothing to repair noted yet.';

  @override
  String get housekeepingAddMaintenance => 'Add entry';

  @override
  String get housekeepingMaintenanceDescription =>
      'What is broken or needs doing?';

  @override
  String get housekeepingMaintenanceAdded => 'Entry saved.';

  @override
  String get housekeepingMaintenancePhoto => 'Photo of the entry';

  @override
  String get recipeAdd => 'Add recipe';

  @override
  String get recipeEdit => 'Edit recipe';

  @override
  String get recipesEmptyTitle => 'No recipes yet';

  @override
  String get recipesEmptyDescription =>
      'Save recipes with ingredients, notes and a link.';

  @override
  String get recipeTitlePlaceholder => 'e.g. Pasta Carbonara';

  @override
  String get recipeName => 'Name';

  @override
  String get recipeNameRequired => 'Name is required';

  @override
  String get recipeNotes => 'Notes';

  @override
  String get recipeUrl => 'Recipe link';

  @override
  String get recipeIngredients => 'Ingredients';

  @override
  String recipeTransferred(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ingredients added to $list.',
      one: '$count ingredient added to $list.',
    );
    return '$_temp0';
  }

  @override
  String recipeTransferSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count were already on it.',
      one: '$count was already on it.',
    );
    return '$_temp0';
  }

  @override
  String get recipeTransferAllPresent =>
      'All ingredients are already on the list.';

  @override
  String get recipeTransferUndone => 'Removed from the shopping list.';

  @override
  String get recipeNoIngredients => 'This recipe has no ingredients.';

  @override
  String get recipeNoLists => 'There is no shopping list yet.';

  @override
  String get recipeCreateList => 'Create new list';

  @override
  String get recipeToShopping => 'Add to shopping list';

  @override
  String get recipeWhichList => 'Which list?';

  @override
  String get recipeOpenLink => 'Open recipe link';

  @override
  String get recipeCreated => 'Recipe saved.';

  @override
  String get recipeUpdated => 'Recipe updated.';

  @override
  String get recipeDeleted => 'Recipe deleted.';

  @override
  String get recipeDuplicate => 'Duplicate';

  @override
  String get recipeDuplicated => 'Recipe duplicated.';

  @override
  String recipeCopyTitle(String title) {
    return '$title (copy)';
  }

  @override
  String get recipeEditAction => 'Edit';

  @override
  String get recipesSearch => 'Search recipes';

  @override
  String get recipesNoHitsTitle => 'No results';

  @override
  String get recipesNoHitsDescription => 'Nothing matches your search.';

  @override
  String get recipesSearchReset => 'Reset search';

  @override
  String get recipeSourceAll => 'All';

  @override
  String get recipeSourceNative => 'Native';

  @override
  String recipeFromService(String service) {
    return 'From $service. It is changed there.';
  }

  @override
  String get recipeMealNone => 'No meal';

  @override
  String get recipeMealType => 'Meal';

  @override
  String get recipeMealBreakfast => 'Breakfast';

  @override
  String get recipeMealLunch => 'Lunch';

  @override
  String get recipeMealDinner => 'Dinner';

  @override
  String get recipeMealSnack => 'Snack';

  @override
  String get recipeImage => 'Image';

  @override
  String get recipeImageRemove => 'Remove image';

  @override
  String get recipeServings => 'Servings';

  @override
  String get recipeServingsMultiple => 'Amount';

  @override
  String get recipeServingsFewer => 'Fewer servings';

  @override
  String get recipeServingsMore => 'More servings';

  @override
  String get recipeServingsLess => 'Decrease amount';

  @override
  String get recipeServingsMoreMultiple => 'Increase amount';

  @override
  String recipeServingsTimes(String value) {
    return '× $value';
  }

  @override
  String get recipeServingsHint =>
      'How many servings the amounts are for. Leave empty if unknown.';

  @override
  String get recipeServingsInvalid => 'A whole number from 1 to 99.';

  @override
  String recipeIngredientCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ingredients',
      one: '$count ingredient',
    );
    return '$_temp0';
  }

  @override
  String get recipeAddIngredient => 'Add ingredient';

  @override
  String get recipeIngredientName => 'Ingredient';

  @override
  String get recipeIngredientQuantity => 'Quantity';

  @override
  String get recipeIngredientCategory => 'Category';

  @override
  String get recipeRemoveIngredient => 'Remove ingredient';

  @override
  String get recipeFailMirrored =>
      'This recipe comes from a connected recipe source and is changed there.';

  @override
  String get recipeFailGone => 'This recipe no longer exists.';

  @override
  String get recipeFailChanged =>
      'This recipe has changed in the meantime. Check the ingredients and add them again.';

  @override
  String get recipeFailReadOnly => 'You may only view the recipes.';

  @override
  String get recipeFailNoAccess => 'You no longer have access to the recipes.';

  @override
  String get recipeFailNoShopping => 'You may not change the shopping list.';

  @override
  String get recipeFailListGone => 'This shopping list no longer exists.';

  @override
  String get recipeFailInvalid => 'The server does not accept these details.';

  @override
  String get mealsPrevWeek => 'Previous week';

  @override
  String get mealsNextWeek => 'Next week';

  @override
  String get mealsEmptyTitle => 'Nothing planned for this week yet';

  @override
  String get mealsLoadError => 'Meal plan could not be loaded.';

  @override
  String get mealsLoadErrorHint =>
      'Please check your connection and try again.';

  @override
  String mealsCookNamed(String name) {
    return 'Cook: $name';
  }

  @override
  String get mealsCook => 'Cook';

  @override
  String get mealsRecurring => 'Recurring meal';

  @override
  String get mealsWeekly => 'Weekly';

  @override
  String get mealsRepeatUntil => 'Repeat until';

  @override
  String get mealsDate => 'Date';

  @override
  String get mealsSavedRecipe => 'Saved recipe';

  @override
  String get mealsRecipeUrl => 'Recipe link';

  @override
  String get mealsOpenRecipe => 'Open recipe';

  @override
  String mealsDayRange(String from, String to) {
    return '$from - $to';
  }

  @override
  String get mealsAllOnList => 'all on the shopping list';

  @override
  String get recipePlannedThisWeek => 'Planned this week';

  @override
  String get mealsAdd => 'Add meal';

  @override
  String get mealsEditTitle => 'Edit meal';

  @override
  String get mealsName => 'Name';

  @override
  String get mealsNamePlaceholder => 'e.g. Spaghetti Bolognese';

  @override
  String get mealsNobody => 'No one';

  @override
  String get mealsSeriesHint =>
      'This meal repeats weekly. When editing or deleting you can choose between this date and the whole series.';

  @override
  String get mealsApplyTo => 'Apply change to';

  @override
  String get mealsOnlyThisDate => 'Only this date';

  @override
  String get mealsWholeSeries => 'Whole series';

  @override
  String get mealsRepeatUntilHint => 'Leave empty to repeat indefinitely.';

  @override
  String get mealsRepeatWeekly => 'Repeat weekly';

  @override
  String get mealsRepeatWeeklyHint =>
      'Yuvomi automatically adds this meal on the same weekday in future weeks.';

  @override
  String get mealsPickRecipe => 'Select recipe';

  @override
  String get mealsNoRecipe => 'No recipe';

  @override
  String get mealsNotesPlaceholder => 'Optional…';

  @override
  String get mealsUrlPlaceholder => 'https://…';

  @override
  String get mealsMoreDetails => 'More details';

  @override
  String get mealsMoreDetailsHint => 'Recipe, notes, link';

  @override
  String get mealsRepeatEndBeforeDate =>
      'The repeat end cannot be before the date.';

  @override
  String get mealsSaved => 'Meal saved.';

  @override
  String get mealsUpdated => 'Meal updated.';

  @override
  String get mealsDeleted => 'Meal deleted.';

  @override
  String get mealsDeleteSeriesTitle => 'Delete recurring meal';

  @override
  String get mealsDeleteThisAndFollowing => 'This and all following';

  @override
  String get mealsDeleteWholeSeries => 'Whole series (all weeks)';

  @override
  String get mealsSeriesEnded => 'Series ended from this date.';

  @override
  String get mealsSeriesDeleted => 'Series deleted.';

  @override
  String get mealsWeekToShopping => 'Week to the shopping list';

  @override
  String get mealsNothingToTransfer =>
      'No ingredients that are not on a list yet.';

  @override
  String get mealsSuggestionRecipe => 'Recipe';

  @override
  String get mealsSuggestions => 'Suggestions';

  @override
  String get recipePlan => 'To the meal plan';

  @override
  String recipePlanTitle(String name) {
    return 'Plan $name';
  }

  @override
  String recipePlanned(String name, String date) {
    return '$name planned for $date.';
  }

  @override
  String get mealsFailReadOnly => 'You may only view the meal plan.';

  @override
  String get mealsFailNoAccess => 'You no longer have access to the meal plan.';

  @override
  String get mealsFailGone => 'This meal no longer exists.';

  @override
  String get pantrySearch => 'Search pantry';

  @override
  String get pantrySearchNone => 'No items found.';

  @override
  String get pantryFilterNone => 'No items in this selection.';

  @override
  String get pantryEmptyTitle => 'Your pantry is still empty';

  @override
  String get pantryEmptyDescription =>
      'Record what you have at home - with quantity, storage location and best-before date.';

  @override
  String get pantryAddItem => 'Add item';

  @override
  String get pantryEditItem => 'Edit item';

  @override
  String get pantryNamePlaceholder => 'e.g. plain flour';

  @override
  String get pantryQuantity => 'Quantity';

  @override
  String get pantryUnit => 'Unit';

  @override
  String get pantryLocation => 'Storage location';

  @override
  String get pantryCategory => 'Category';

  @override
  String get pantryExpires => 'Best before';

  @override
  String get pantryExpiresHint => 'Leave empty for items that do not expire.';

  @override
  String get pantryMinQuantity => 'Minimum stock';

  @override
  String get pantryMinQuantityHint =>
      'Applies to the product as a whole: when all its batches together come to this amount or less, it counts as running low.';

  @override
  String get pantryNotes => 'Note';

  @override
  String get pantryNotesPlaceholder => 'e.g. already opened';

  @override
  String get pantryMoreDetailsHint => 'Minimum stock, notes';

  @override
  String get pantryCreated => 'Item added.';

  @override
  String get pantryUpdated => 'Item updated.';

  @override
  String get pantryDeleted => 'Item deleted.';

  @override
  String get pantryUnlocated => 'No storage location';

  @override
  String get pantryManageLocations => 'Manage storage locations';

  @override
  String get pantryManageLocationsHint =>
      'Rename, add or reorder storage locations. Items from a deleted location keep their stock.';

  @override
  String get pantryAddLocation => 'New storage location';

  @override
  String pantryLocationDeleteTitle(String name) {
    return 'Delete storage location “$name”?';
  }

  @override
  String get pantryLocationDeleteDetail =>
      'Supplies at this location are kept, but end up without a storage location and have to be reassigned. The last storage location cannot be deleted.';

  @override
  String get pantryLocationName => 'New name';

  @override
  String get pantryFilterAll => 'All';

  @override
  String get pantryFilterExpired => 'Expired';

  @override
  String get pantryFilterSoon => 'Expiring soon';

  @override
  String get pantryFilterLow => 'Running low';

  @override
  String get pantryExpiredYesterday => 'Expired yesterday';

  @override
  String pantryExpiredDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Expired $count days ago',
      one: 'Expired $count day ago',
    );
    return '$_temp0';
  }

  @override
  String get pantryExpiresToday => 'Expires today';

  @override
  String get pantryExpiresTomorrow => 'Expires tomorrow';

  @override
  String pantryExpiresDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days left',
      one: '$count day left',
    );
    return '$_temp0';
  }

  @override
  String get pantryBadgeLow => 'Running low';

  @override
  String get pantryBadgeOut => 'Out of stock';

  @override
  String pantryBestBefore(String date) {
    return 'Best before $date';
  }

  @override
  String get pantryNoBestBefore => 'No best-before date';

  @override
  String get pantryErrorHasStock =>
      'This product is in stock again and was not deleted.';

  @override
  String pantryProductTotal(String quantity) {
    return '$quantity in all';
  }

  @override
  String pantryMinimumShort(String quantity) {
    return 'min. $quantity';
  }

  @override
  String pantryProductPlaces(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count places',
      one: '$count place',
    );
    return '$_temp0';
  }

  @override
  String pantryProductBatches(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count batches',
      one: '$count batch',
    );
    return '$_temp0';
  }

  @override
  String get pantryIncrease => 'Increase quantity';

  @override
  String get pantryDecrease => 'Decrease quantity';

  @override
  String get pantryToShoppingAll => 'Add all to shopping list';

  @override
  String pantryBulkPill(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items running low',
      one: '1 item running low',
    );
    return '$_temp0';
  }

  @override
  String pantryToShoppingDone(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items added to $list.',
      one: '$count item added to $list.',
    );
    return '$_temp0';
  }

  @override
  String get pantryToShoppingNone =>
      'Everything is already on the shopping list.';

  @override
  String get pantryLocPantry => 'Pantry cupboard';

  @override
  String get pantryLocFridge => 'Fridge';

  @override
  String get pantryLocFreezer => 'Freezer';

  @override
  String get pantryLocCellar => 'Cellar';

  @override
  String get pantryLocOther => 'Other';

  @override
  String get pantryUnitPcs => 'pcs';

  @override
  String get pantryUnitPkgOne => 'pack';

  @override
  String get pantryUnitPkgOther => 'packs';

  @override
  String get pantryUnitCanOne => 'can';

  @override
  String get pantryUnitCanOther => 'cans';

  @override
  String get pantryUnitBottleOne => 'bottle';

  @override
  String get pantryUnitBottleOther => 'bottles';

  @override
  String get pantryUnitJarOne => 'jar';

  @override
  String get pantryUnitJarOther => 'jars';

  @override
  String get pantryUnitBagOne => 'bag';

  @override
  String get pantryUnitBagOther => 'bags';

  @override
  String get pantryErrorLocationGone =>
      'This storage location no longer exists.';

  @override
  String get pantryErrorLocationExists =>
      'This storage location already exists. Choose a different name.';

  @override
  String get pantryErrorLocationLast =>
      'The last storage location cannot be deleted. Add another one first.';

  @override
  String get pantryFailReadOnly => 'You may only view the pantry.';

  @override
  String get pantryFailNoAccess => 'You no longer have access to the pantry.';

  @override
  String get pantryFailGone => 'This item no longer exists.';

  @override
  String get pantryFailChanged =>
      'This item was changed in the meantime. You now see how it stands.';

  @override
  String get pantryQuantityInvalid => 'Please enter an amount of 0 or more.';

  @override
  String kitchenShoppingOpen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count open items',
      one: '$count open item',
    );
    return '$_temp0';
  }

  @override
  String kitchenPantryAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items need attention',
      one: '$count item needs attention',
    );
    return '$_temp0';
  }

  @override
  String get pantryImportAction => 'Into pantry';

  @override
  String get pantryImportTitle => 'Move into the pantry';

  @override
  String pantryImportIntro(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count purchased items will be added to the pantry. You can still adjust amount, unit and storage location here.',
      one:
          '$count purchased item will be added to the pantry. You can still adjust amount, unit and storage location here.',
    );
    return '$_temp0';
  }

  @override
  String get pantryImportAllTo => 'All to';

  @override
  String get pantryImportAllToPick => 'Choose a place …';

  @override
  String get pantryImportClear => 'Remove items from the shopping list';

  @override
  String get pantryImportApply => 'Add';

  @override
  String pantryImportDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items added to the pantry.',
      one: '$count item added to the pantry.',
    );
    return '$_temp0';
  }

  @override
  String pantryImportDoneAt(int count, String location) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items added to $location.',
      one: '$count item added to $location.',
    );
    return '$_temp0';
  }

  @override
  String get pantryImportNothing =>
      'Nothing was added to the pantry. Open “To pantry” again and check the amounts.';

  @override
  String get pantryImportQuantityInvalid => 'Please enter an amount above 0.';

  @override
  String pantryImportQuantityOf(String name) {
    return 'Amount: $name';
  }

  @override
  String recipeLinkOpen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Link $count ingredients to your pantry',
      one: 'Link $count ingredient to your pantry',
    );
    return '$_temp0';
  }

  @override
  String recipeLinkAction(String name) {
    return 'Link $name to your pantry';
  }

  @override
  String get recipeLinkBulkTitle => 'Link ingredients to your pantry';

  @override
  String get recipeLinkBulkHint =>
      'For each ingredient, pick what in your pantry it means. Yuvomi guesses nothing - only what you confirm here counts.';

  @override
  String recipeLinkTitle(String name) {
    return 'Link $name';
  }

  @override
  String get recipeLinkHint =>
      'Pick what in your pantry this ingredient means. Yuvomi guesses nothing - only what you confirm here counts.';

  @override
  String get recipeLinkLabel => 'In your pantry';

  @override
  String get recipeLinkNone => 'Not linked';

  @override
  String get recipeLinkEmpty => 'Your pantry is still empty.';

  @override
  String get recipeLinkSaved => 'Link saved.';

  @override
  String get recipeLinkCleared => 'Link removed.';

  @override
  String get recipeLinkClose => 'Close';

  @override
  String get recipeFailNoPantry => 'You may not change the pantry.';

  @override
  String get recipeFailIngredientGone =>
      'This ingredient is no longer in the recipe.';

  @override
  String get recipeFailPantryRowGone =>
      'The chosen pantry item no longer exists.';

  @override
  String get adminSignInAction => 'Sign in to the administration';

  @override
  String get barTitle => 'Bottom bar';

  @override
  String get barHint =>
      'Choose three destinations for the bottom bar between “Today” and “More”. The choice also applies in the web app.';

  @override
  String barPlace(int position) {
    return 'Position $position';
  }

  @override
  String get adminOpenWithApp => 'Open until the app locks';

  @override
  String get adminHoldWithApp =>
      'As long as the app is unlocked. The app lock opens the administration along with the app and locks it with the app.';

  @override
  String get adminStrictTitle => 'Fingerprint or face only';

  @override
  String get adminStrictHint =>
      'The lock of the device (PIN, pattern, password) then neither unlocks the administration nor confirms a booking.';

  @override
  String get adminStrictNone =>
      'This needs a fingerprint or face enrolled on the device.';

  @override
  String get adminStrictGone =>
      'No fingerprint or face is enrolled on the device any more. Enrol one, or sign the administration in with the password: then this can be turned off here.';

  @override
  String get adminHoldWithAppStrict =>
      'As long as the app is unlocked. The administration asks for a fingerprint or face on its own and locks with the app.';

  @override
  String get appLockAdminHint =>
      'If the administration is signed in, the same prompt opens it too. It stays open until the app locks.';

  @override
  String get appLockAdminHintStrict =>
      'This prompt does not open the administration: it takes a fingerprint or face only. Once open, it stays so until the app locks.';

  @override
  String get moneyHouseholdLocked =>
      'The administration shows the balances of all accounts.';

  @override
  String get moneyHouseholdManage => 'Manage';

  @override
  String get moneyHouseholdEmpty =>
      'Open an account for a child to keep their pocket money here, credited on a schedule.';

  @override
  String get rewardRedeemMember => 'Member';

  @override
  String rewardRedeemForDone(String reward, String person) {
    return 'Redeemed “$reward” for $person.';
  }

  @override
  String rewardRedeemForPending(String person) {
    return 'Request made for $person. It is waiting for approval.';
  }

  @override
  String rewardRedeemForNotParticipating(String person) {
    return '$person does not take part in the rewards; nothing was redeemed.';
  }

  @override
  String get rewardRedeemForNeedsAdmin =>
      'To redeem for somebody else, sign in to the administration first (More → Administration).';

  @override
  String taskDoneByPick(String title) {
    return 'Who did “$title”?';
  }

  @override
  String taskDoneByToast(String name) {
    return 'Done by $name.';
  }

  @override
  String get taskDoneByMenuItem => 'Done by …';

  @override
  String get housekeepingMarkUnpaid => 'Undo payment';

  @override
  String get housekeepingMarkUnpaidConfirm => 'Undo this payment?';

  @override
  String get housekeepingMarkUnpaidConfirmDetail =>
      'The visit counts as pending again. A linked payment task is reopened.';

  @override
  String housekeepingVisitUnpaidNamed(String date) {
    return 'Payment for the visit on $date undone.';
  }

  @override
  String get housekeepingSettledNeedsAdmin =>
      'For this, sign in to the administration first (More → Administration).';

  @override
  String get housekeepingAddWorker => 'Add housekeeper';

  @override
  String get housekeepingEditWorker => 'Edit housekeeper';

  @override
  String get housekeepingWorkerName => 'Name';

  @override
  String get housekeepingWorkerUsername => 'Username';

  @override
  String get housekeepingWorkerBirthDate => 'Birthday';

  @override
  String get housekeepingCalendarColor => 'Calendar color';

  @override
  String get housekeepingProfileColor => 'Profile color';

  @override
  String get housekeepingWorkerMore => 'More details';

  @override
  String get housekeepingWorkerMoreHint => 'Contact, birthday, colors, notes';

  @override
  String get housekeepingWorkerSaved => 'Housekeeper profile saved.';

  @override
  String get housekeepingNoWorkerHintAdmin =>
      'Create the profile to define contacts, rate, and payment schedule.';

  @override
  String get housekeepingWorkerUsernameHint =>
      'Leave it empty and the server picks one.';

  @override
  String get housekeepingReceiptUpload => 'Upload payment receipt';

  @override
  String get housekeepingReceiptUploadHint =>
      'Attach a payment receipt. It will appear in Documents.';

  @override
  String housekeepingReceiptDocumentName(String name, String date) {
    return 'Receipt - $name - $date';
  }

  @override
  String housekeepingReceiptDocumentDescription(String name, String date) {
    return 'Payment receipt for $name housekeeping visit on $date.';
  }

  @override
  String get housekeepingReceiptPrivate => 'Attachment present (private)';

  @override
  String get housekeepingReceiptFolder => 'Housekeeping';

  @override
  String get housekeepingReceiptDrop => 'Remove file';

  @override
  String get householdOptionsTitle => 'Household options';

  @override
  String get householdOptionsEntryHint =>
      'App name, budget, cycle, housekeeping, tasks, shift plan and event length';

  @override
  String get householdOptionsNeedsAdmin =>
      'An admin with the administration signed in sets the household options (More → Administration).';

  @override
  String get householdOptionsBudgetLabel =>
      'Enable personal budgets with shared entries';

  @override
  String get householdOptionsBudgetHint =>
      'Personal budgets let each member keep private entries and share only what belongs to the whole household.';

  @override
  String get householdOptionsBudgetSaved => 'Budget mode saved';

  @override
  String get householdOptionsCycleLabel => 'Offer the cycle in the household';

  @override
  String get householdOptionsCycleHint =>
      'Shows or hides the cycle area in the health module for all family members.';

  @override
  String get householdOptionsCycleSaved => 'Cycle setting saved.';

  @override
  String get householdOptionsPaymentTasksLabel =>
      'Create a payment task on each housekeeper check-in';

  @override
  String get householdOptionsPaymentTasksHint =>
      'When enabled, each check-in creates a task for paying the housekeeper. Completing that task marks the visit payment as paid. Only the person who checks in and the administrators can see it.';

  @override
  String get householdOptionsPaymentTasksSaved =>
      'Housekeeping payment setting saved.';

  @override
  String get householdOptionsSubtasksLabel => 'Keep subtasks expanded in Tasks';

  @override
  String get householdOptionsSubtasksHint =>
      'Choose whether task subtasks are displayed open by default.';

  @override
  String get householdOptionsSubtasksSaved => 'Subtask display setting saved.';

  @override
  String get householdOptionsTemplatesTitle => 'Quickstart templates';

  @override
  String get householdOptionsTemplatesHint =>
      'Which templates the shift-type quickstart offers. Shift types already created stay untouched either way, and can always be renamed or deleted.';

  @override
  String get householdOptionsTemplatesSaved => 'Quickstart templates saved.';

  @override
  String get householdOptionsTemplateWork => 'Work';

  @override
  String get householdOptionsTemplateSchool => 'School';

  @override
  String get householdOptionsTemplateUniversity => 'University';

  @override
  String get householdOptionsEventLengthLabel => 'Default appointment duration';

  @override
  String get householdOptionsEventLengthHint =>
      'Set how long new appointments last by default. The end time is calculated automatically when you create an event.';

  @override
  String get householdOptionsEventLengthSaved => 'Default duration saved.';

  @override
  String householdOptionsMinutes(int count) {
    return '$count min';
  }

  @override
  String get mealTypesTitle => 'Meals';

  @override
  String get mealTypesMenu => 'Adjust meals';

  @override
  String get mealTypesHousehold =>
      'Applies to the whole household. All members can change it.';

  @override
  String get mealTypesShownLabel => 'Visible meals';

  @override
  String get mealTypesShownHint =>
      'Only selected meal types are shown in the meal planner.';

  @override
  String get mealTypesSaved => 'Meal plan settings saved.';

  @override
  String get mealTypesMinOne => 'At least one meal type must be active.';

  @override
  String get mealTypeNamesLabel => 'Your own names';

  @override
  String get mealTypeNamesHint =>
      'What your household calls the four meals. Leave empty for the built-in name. The name shows in every language exactly as you type it.';

  @override
  String get mealTypeNamesSaved => 'Names saved.';

  @override
  String get mealTypeNamesSave => 'Save names';

  @override
  String get inviteInBrowser =>
      'This is an invitation link. Open it in your browser and set up your account there. Then sign in here.';

  @override
  String get calendarExportEnable => 'Enable export';

  @override
  String get calendarExportCopy => 'Copy export link';

  @override
  String get calendarExportCopied => 'Export link copied';

  @override
  String get calendarExportsTitle => 'Export calendars';

  @override
  String get calendarExportsHint =>
      'An exported calendar has its own address that calendar apps can subscribe to, read-only and without signing in. Anyone with the link sees every appointment in this calendar.';

  @override
  String get calendarExportsNeedsAdmin =>
      'Calendar exports are managed by an admin with the administration signed in (More → Administration).';

  @override
  String get calendarExportsAdminOnly =>
      'Only an admin can export calendars. Your administration has no admin rights.';

  @override
  String get immichTitle => 'Immich';

  @override
  String get immichEntry =>
      'Connect an Immich server for the photo screensaver.';

  @override
  String get immichPurpose =>
      'Show a screensaver of photos from Immich once a device has been idle; each device sets the delay under Appearance. The API key remains on the Yuvomi server.';

  @override
  String get immichServerUrl => 'Immich server URL';

  @override
  String get immichApiKey => 'API key';

  @override
  String get immichApiKeyKeep => 'Leave empty to keep the saved API key.';

  @override
  String get immichAlbumId => 'Album ID (optional)';

  @override
  String get immichAlbumHint =>
      'Leave empty to select random photos from the entire library.';

  @override
  String get immichTest => 'Test connection';

  @override
  String get immichSaved => 'Immich configuration saved.';

  @override
  String get immichSaveFailed => 'The Immich configuration could not be saved.';

  @override
  String get immichTestOk => 'Connection to Immich succeeded.';

  @override
  String get immichTestFailed =>
      'The connection to Immich could not be checked.';

  @override
  String get immichErrorUrlInvalid =>
      'The server URL is invalid. It must start with http:// or https://.';

  @override
  String get immichErrorAlbumIdInvalid =>
      'The album ID is invalid. You can find it in Immich in the album\'s address.';

  @override
  String get immichErrorApiKeyInvalid =>
      'The API key is too long. Copy the key from Immich again.';

  @override
  String get immichErrorNotConfigured =>
      'The test needs the server URL and the API key.';

  @override
  String get immichErrorApiKeyRejected =>
      'Immich refuses the API key. It may have expired, been revoked or lack a permission.';

  @override
  String immichErrorStatus(int status) {
    return 'Immich answered with an error (status $status). Check the server URL or try again later.';
  }

  @override
  String get immichErrorUnreachable =>
      'Immich cannot be reached. Check the server URL and whether Immich is running.';

  @override
  String get immichConfigured => 'The server URL and the API key are saved.';

  @override
  String get immichNotConfigured =>
      'Not set up yet: the server URL or the API key is missing.';

  @override
  String get immichNeedsAdmin =>
      'Immich is connected by an admin with the administration signed in (More → Administration).';

  @override
  String get itemListLabel => 'List';

  @override
  String shoppingItemMoved(String name, String list) {
    return 'Moved \"$name\" to \"$list\".';
  }

  @override
  String get taskCountdownToggle => 'Count down on the overview';

  @override
  String get taskCountdownHint =>
      'Shows on the overview how long there is to go. If the task repeats from completion, the countdown starts over afterwards.';

  @override
  String get taskCountdownNeedsDue =>
      'Without a due date there is nothing to count down to.';

  @override
  String get graceDaysLabel => 'Grace period in days';

  @override
  String get graceDaysHint =>
      'An expired countdown stays visible on the overview for this many days - since it sorts to the top, a long grace period pushes upcoming dates out of the visible rows.';

  @override
  String graceDaysInvalid(int max) {
    return 'Please enter a whole number between 0 and $max.';
  }

  @override
  String get graceDaysSaved => 'Grace period saved.';

  @override
  String get taskSearchHint => 'Search tasks';

  @override
  String get taskSearchClear => 'Clear search';

  @override
  String get taskFilterOpen => 'Open filters';

  @override
  String get taskFilterShow => 'Show';

  @override
  String get taskFilterDueToday => 'Due by today';

  @override
  String get taskFilterStatus => 'Status';

  @override
  String get taskFilterPerson => 'Person';

  @override
  String get taskFilterReset => 'Reset filters';

  @override
  String get taskFilterNoMatch => 'No results';

  @override
  String get taskFilterNoMatchHint =>
      'Nothing matches your search and filters.';

  @override
  String get taskSearchOpen => 'Search tasks';

  @override
  String get taskFilterTitle => 'Filters';

  @override
  String taskFiltersActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count filters active',
      one: '1 filter active',
    );
    return '$_temp0';
  }

  @override
  String get taskBulkSelect => 'Bulk select';

  @override
  String get taskBulkMarkDone => 'Mark done';

  @override
  String get taskBulkMarkOpen => 'Mark open';

  @override
  String get taskBulkArchive => 'Archive';

  @override
  String get taskBulkDelete => 'Delete';

  @override
  String get taskBulkFinish => 'Done';

  @override
  String get taskBulkStatusChanged => 'Status changed.';

  @override
  String get taskBulkArchived => 'Tasks archived.';

  @override
  String get taskBulkDeleted => 'Tasks deleted.';

  @override
  String get taskBulkTagAdd => 'Add tag';

  @override
  String get taskBulkTagRemove => 'Remove tag';

  @override
  String get taskBulkTagsLabel => 'Tags';

  @override
  String taskBulkCount(int count) {
    return '$count selected';
  }

  @override
  String taskBulkDeleteAsk(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count tasks?',
      one: 'Delete 1 task?',
    );
    return '$_temp0';
  }

  @override
  String taskBulkTagHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Applied to $count selected tasks.',
      one: 'Applied to 1 selected task.',
    );
    return '$_temp0';
  }

  @override
  String taskBulkTagsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks updated',
      one: '1 task updated',
    );
    return '$_temp0';
  }

  @override
  String taskBulkSkippedLocked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count locked tasks skipped.',
      one: '1 locked task skipped.',
    );
    return '$_temp0';
  }

  @override
  String get calendarFilters => 'Filters';

  @override
  String get calendarFiltersPeople => 'People';

  @override
  String get calendarAssignedToMe => 'Assigned to me';

  @override
  String get calendarFilterUnassigned => 'Unassigned';

  @override
  String get calendarFilterReset => 'Reset filters';

  @override
  String get calendarListEmptyFiltered =>
      'No upcoming appointment matches this filter.';

  @override
  String get calendarFiltersLayers => 'Layers';

  @override
  String get calendarToggleHolidays => 'Public Holidays';

  @override
  String get calendarToggleSchool => 'School Holidays';

  @override
  String get calendarToggleBirthdays => 'Birthdays';

  @override
  String get calendarLayerSchedule => 'Schedule';

  @override
  String get calendarLayerWaste => 'Waste collection';

  @override
  String calendarLayerEntry(String layer, String entry) {
    return '$layer: $entry';
  }

  @override
  String get mealsSaveAsRecipe => 'Save as recipe';

  @override
  String get mealsRandomize => 'Randomize plan';

  @override
  String get mealsRandomizeTitle => 'Randomize meal plan';

  @override
  String get mealsRandomizeReplace => 'Replace existing meals';

  @override
  String get mealsRandomizeWeekFull => 'The visible week is already full.';

  @override
  String get mealsRandomizeNoRecipes =>
      'No compatible recipes are available for the current week.';

  @override
  String mealsRandomizePreview(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Fills $count open meals.',
      one: 'Fills 1 open meal.',
    );
    return '$_temp0';
  }

  @override
  String mealsRandomizePreviewReplace(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Overwrites $count existing ones.',
      one: 'Overwrites 1 existing one.',
    );
    return '$_temp0';
  }

  @override
  String mealsRandomizeDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count meals planned.',
      one: '1 meal planned.',
    );
    return '$_temp0';
  }

  @override
  String get contactsSelect => 'Select';

  @override
  String get contactsSelectAll => 'Select all';

  @override
  String contactsSelected(int count) {
    return '$count selected';
  }

  @override
  String get contactsSelectFinish => 'End selection';

  @override
  String contactsDeleteSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count contacts?',
      one: 'Delete 1 contact?',
    );
    return '$_temp0';
  }

  @override
  String contactsDeletedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count contacts deleted',
      one: '1 contact deleted',
    );
    return '$_temp0';
  }

  @override
  String get contactAddToBirthdays => 'Add to birthdays';

  @override
  String get contactAddedToBirthdays => 'Added to birthdays.';

  @override
  String get contactLinkedToBirthday => 'Linked to the birthday.';

  @override
  String get contactBirthdaySuggest =>
      'A birthday has the same name but is not linked.';

  @override
  String contactBirthdaySuggestDate(String name) {
    return 'Link to $name? Same birthday, different name.';
  }

  @override
  String get budgetToSplit => 'Move to Split Expenses';

  @override
  String get splitChooseGroup => 'Which group?';

  @override
  String get budgetExpensesOnly => 'Expenses only';

  @override
  String get budgetExpensesOnlyHint =>
      'Show only expenses, hide income and balance';

  @override
  String get budgetGroupByResponsible => 'By responsible';

  @override
  String get budgetResponsibleNobody => 'Nobody responsible';

  @override
  String budgetResponsibleFilterTo(String name) {
    return 'Only entries for $name';
  }

  @override
  String get budgetClearResponsibleFilter => 'Clear responsible filter';

  @override
  String budgetFilterEmptyTitle(String filter) {
    return 'No transactions match $filter';
  }

  @override
  String get loginForgotPassword => 'Forgot password?';

  @override
  String get forgotPasswordTitle => 'Reset password';

  @override
  String get forgotPasswordIntro =>
      'Enter your username or email address. We\'ll send you a reset link.';

  @override
  String get forgotPasswordIdentifier => 'Username or email';

  @override
  String get forgotPasswordIdentifierRequired =>
      'Enter your username or email address.';

  @override
  String get forgotPasswordSubmit => 'Send link';

  @override
  String get forgotPasswordSent =>
      'If a matching account exists, a reset link has been sent.';

  @override
  String get forgotPasswordBackToLogin => 'Back to login';

  @override
  String get resetPasswordTitle => 'Set a new password';

  @override
  String get resetPasswordNew => 'New password';

  @override
  String get resetPasswordConfirm => 'Confirm password';

  @override
  String get resetPasswordSubmit => 'Save password';

  @override
  String get resetPasswordSuccess =>
      'Your password has been changed. You can now sign in.';

  @override
  String get resetPasswordMismatch => 'The passwords do not match.';

  @override
  String get resetPasswordTooShort =>
      'The password must be at least 8 characters long.';

  @override
  String get resetPasswordInvalid =>
      'This reset link is invalid or has expired - request a new one.';

  @override
  String get resetPasswordMissing =>
      'This reset link is incomplete - request a new one.';

  @override
  String get resetPasswordMinLength => 'At least 8 characters.';

  @override
  String get resetPasswordLink => 'Link from the email';

  @override
  String get resetPasswordLinkHint =>
      'Open the link from the email in your browser, or paste it here.';

  @override
  String get calendarViewWeek => 'Week';

  @override
  String get calendarViewDay => 'Day';

  @override
  String get calendarAllDayShort => 'all day';

  @override
  String calendarMoreEvents(int count) {
    return '+$count more';
  }

  @override
  String get taskViewLabel => 'View';

  @override
  String get taskViewKanban => 'Kanban';

  @override
  String get taskKanbanOpen => 'Open';

  @override
  String get taskKanbanInProgress => 'In Progress';

  @override
  String get taskKanbanDone => 'Done';

  @override
  String get taskKanbanArchiveDone => 'Archive all done';

  @override
  String get taskKanbanArchiveDoneConfirm =>
      'Archive every done task in this column?';

  @override
  String get taskKanbanArchiveDoneAction => 'Archive';

  @override
  String get taskKanbanStart => 'Start';

  @override
  String get taskKanbanFinish => 'Complete';

  @override
  String taskKanbanToDoneNamed(String title) {
    return 'Mark $title as done';
  }

  @override
  String taskKanbanToInProgressNamed(String title) {
    return 'Set $title to in progress';
  }

  @override
  String taskKanbanToOpenNamed(String title) {
    return 'Reopen $title';
  }

  @override
  String get taskViewListDue => 'List by due date';

  @override
  String get taskViewListCategory => 'List by category';

  @override
  String get budgetSubscriptionYearlyProjection => 'Yearly projection';

  @override
  String get budgetSubscriptionRenewalForecast => 'Renewal forecast';

  @override
  String budgetSubscriptionForecastPeak(String month) {
    return 'Peak month: $month';
  }

  @override
  String get budgetSubscriptionByCategory => 'By category';

  @override
  String get budgetSubscriptionByPaymentMethod => 'By payment method';

  @override
  String get budgetSubscriptionNoAnalytics => 'No spending data yet.';

  @override
  String get budgetSubscriptionSort => 'Sort';

  @override
  String get budgetSubscriptionSortDue => 'Next due date';

  @override
  String get budgetSubscriptionSortCostDesc => 'Highest monthly cost';

  @override
  String get budgetSubscriptionSortCostAsc => 'Lowest monthly cost';

  @override
  String get budgetSubscriptionSortName => 'Alphabetical';

  @override
  String get budgetSubscriptionFilters => 'Filters';

  @override
  String budgetSubscriptionFiltersActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Filters ($count active)',
      one: 'Filters ($count active)',
    );
    return '$_temp0';
  }

  @override
  String get budgetSubscriptionFilterReset => 'Reset filters';

  @override
  String get budgetSubscriptionOverBudgetAction => 'Most expensive first';

  @override
  String get budgetSubscriptionRefreshRates => 'Refresh rates';

  @override
  String budgetSubscriptionBudgetUsed(String percent) {
    return '$percent budget used';
  }

  @override
  String budgetSubscriptionFilterChip(String field, String value) {
    return '$field: $value';
  }

  @override
  String budgetSubscriptionRemoveFilter(String name) {
    return 'Remove filter $name';
  }

  @override
  String get todayFamily => 'Family';

  @override
  String get todayFamilyEveryone => 'Everyone';

  @override
  String get todayFamilyOnlyShared => 'Only shared events';

  @override
  String get todayFamilyDoneToday => 'Done for today';

  @override
  String get todayFamilyFree => 'Free today';

  @override
  String todayFamilyOpenTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks',
      one: '$count task',
    );
    return '$_temp0';
  }

  @override
  String todayFamilyTally(String open, String done) {
    return 'Tasks today: $open open, $done done';
  }

  @override
  String get todayFamilyCalm => 'No tasks assigned for today';

  @override
  String todayFamilyAnd(String names, String last) {
    return '$names and $last';
  }

  @override
  String get scheduleComparePeople => 'Compare people';

  @override
  String scheduleComparePeopleCount(int count) {
    return 'Compare people ($count)';
  }

  @override
  String get scheduleCompareEmptyTitle => 'Pick people to compare';

  @override
  String get scheduleCompareEmptyBody =>
      'Select at least one household member above to see their weekly timetables side by side.';

  @override
  String scheduleContinuesUntil(String time) {
    return '…continues until $time';
  }

  @override
  String get scheduleFreeDay => 'Free day';

  @override
  String get scheduleEntryDetailTitle => 'Shift details';

  @override
  String get calendarPrevWeek => 'Previous week';

  @override
  String get calendarNextWeek => 'Next week';

  @override
  String get calendarPrevDay => 'Previous day';

  @override
  String get calendarNextDay => 'Next day';

  @override
  String calendarMonthOpenDay(String date) {
    return 'Open day view for $date';
  }

  @override
  String scheduleCompareRange(String from, String to) {
    return '$from – $to';
  }

  @override
  String get inventoryMetricItems => 'Items';

  @override
  String get inventoryMetricValue => 'Total value';

  @override
  String get splitSearchGroups => 'Search groups';

  @override
  String get splitAllCategories => 'All categories';

  @override
  String get splitCategoryLabel => 'Category';

  @override
  String get splitCategoryFilter => 'Filter expenses by category';

  @override
  String get splitNoExpensesInCategory => 'No expenses in this category.';

  @override
  String get splitNothingFound => 'Nothing found';

  @override
  String get shoppingImportMeals => 'From the meal plan';

  @override
  String get shoppingImportMealsTitle => 'Add from the meal plan';

  @override
  String get shoppingImportMealsAction => 'Add';

  @override
  String shoppingImportMealsPreview(int count, String mealsText) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ingredients from $mealsText will be added.',
      one: '$count ingredient from $mealsText will be added.',
    );
    return '$_temp0';
  }

  @override
  String shoppingImportMealsPreviewMeals(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count meals',
      one: '$count meal',
    );
    return '$_temp0';
  }

  @override
  String shoppingImportMealsPreviewSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count are already on the list.',
      one: '$count is already on the list.',
    );
    return '$_temp0';
  }

  @override
  String get shoppingImportMealsEmpty =>
      'No meal ingredients were found in the selected range.';

  @override
  String get shoppingImportFrom => 'From';

  @override
  String get shoppingImportTo => 'To';

  @override
  String kitchenTransferTooLarge(String limit) {
    return 'That is too many ingredients at once. At most $limit can be transferred, and undone, together.';
  }

  @override
  String get pairDisplayTitle => 'Pair tablet';

  @override
  String get pairDisplayIntro =>
      'Enter the pairing code shown in the settings.';

  @override
  String get pairDisplayCodeLabel => 'Pairing code';

  @override
  String get pairDisplayCodeHint =>
      'Ten characters, upper or lower case does not matter.';

  @override
  String get pairDisplayLabelLabel => 'Name of this device';

  @override
  String get pairDisplayLabelHint =>
      'Helps you recognise later which device this is.';

  @override
  String get pairDisplaySubmit => 'Pair';

  @override
  String get pairDisplayFailed => 'This pairing code is not valid.';

  @override
  String get pairDisplayCodeRequired =>
      'Enter the pairing code shown in Settings.';

  @override
  String get pairDisplayCodeLength =>
      'The pairing code has ten characters. Check whether one is missing or extra.';

  @override
  String get pairDisplayOpen => 'Pair as a wall display';

  @override
  String get pairDisplayEnded =>
      'This tablet is no longer paired. Get a new pairing code in the administration.';

  @override
  String get pairDisplayUnpair => 'Unpair';

  @override
  String get pairDisplayUnpairTitle => 'Unpair?';

  @override
  String get pairDisplayUnpairBody =>
      'The tablet forgets the pairing and the data on this device. It stays listed in the administration until an admin removes it.';

  @override
  String pairDisplayAbout(String name) {
    return 'Wall display “$name”';
  }

  @override
  String get rewardRequestAction => 'Send request';

  @override
  String get rewardToastRequested => 'Request sent';

  @override
  String get wallEnter => 'Start wall mode';

  @override
  String get wallExit => 'Leave wall mode';

  @override
  String wallEntered(String action) {
    return 'Wall mode: a fixed programme for the wall, independent of your overview. Leave with “$action” at the bottom or with Back.';
  }

  @override
  String wallExited(String action) {
    return 'Wall mode off. Use “$action” in the page header to go back.';
  }

  @override
  String get wallWho => 'Who\'s up today';

  @override
  String wallWhoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items today',
      one: '1 item today',
    );
    return '$_temp0';
  }

  @override
  String wallWhoDoneMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count done',
      one: '+$count done',
    );
    return '$_temp0';
  }

  @override
  String wallMorePeople(int count) {
    return '+$count more';
  }

  @override
  String get wallTodayTitle => 'Today at a glance';

  @override
  String wallTodayMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count more today',
      one: '+$count more today',
    );
    return '$_temp0';
  }

  @override
  String wallUpdatedAt(String time) {
    return 'Updated $time';
  }

  @override
  String get wallAllDone => 'All done for today';

  @override
  String get wallFree => 'Free today';

  @override
  String get wallNothingElse => 'Nothing else today';

  @override
  String wallNothingElseTomorrow(String title) {
    return 'Nothing else today - tomorrow: $title';
  }

  @override
  String wallShoppingCount(int count) {
    return '$count open';
  }

  @override
  String get wallShopping => 'Shopping';

  @override
  String get wallRunning => 'in progress';

  @override
  String get wallModeLabel => 'Wall mode';

  @override
  String get wallModeHint =>
      'Turns the home screen on this device into a calm display for a wall tablet: time, today\'s schedule, who\'s up today and the weather - large enough to read from two metres away, with nothing to operate. It dims during the night hours. Applies to this device only, not to the rest of the household.';

  @override
  String wallModeOn(String page) {
    return 'Wall mode on - visible under $page.';
  }

  @override
  String get wallModeOff => 'Wall mode off.';

  @override
  String get wallNightHours => 'Night hours';

  @override
  String get wallNightHoursHint =>
      'During these hours wall mode and the screensaver dim, on the household\'s clock. Applies to this device only.';

  @override
  String get wallNightFrom => 'Dim from';

  @override
  String get wallNightUntil => 'Dim until';

  @override
  String get wallOverdue => 'overdue';

  @override
  String get wallPickup => 'Collection';

  @override
  String get wallWhoNone => 'Nobody is assigned today';

  @override
  String get wallTimerLabel => 'Kitchen timer';

  @override
  String wallTimerMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count min',
      one: '$count min',
    );
    return '$_temp0';
  }

  @override
  String get wallTimerCancel => 'Cancel timer';

  @override
  String get wallTimerAcknowledge => 'Turn timer off';

  @override
  String get wallTimerDone => 'Done';

  @override
  String wallTimerStarted(String duration) {
    return 'Kitchen timer running: $duration';
  }

  @override
  String get wallTimerCancelled => 'Kitchen timer cancelled';

  @override
  String get screensaverOffTitle => 'Photo screensaver';

  @override
  String get screensaverNeedsImmich =>
      'The screensaver starts once an admin has connected Immich. Then you set the delay, clock and photo fit for this device here.';

  @override
  String get screensaverConnectImmich => 'Connect Immich';

  @override
  String get screensaverIdleLabel => 'Start the screensaver after';

  @override
  String get screensaverIdleHint =>
      'How long this device stays untouched before the photo screensaver starts. Applies to this device only, not to the rest of the household. Takes effect once an admin has connected Immich.';

  @override
  String screensaverIdleSaved(String delay) {
    return 'Screensaver delay on this device: $delay.';
  }

  @override
  String get screensaverClockLabel => 'Show the time on the screensaver';

  @override
  String get screensaverClockHint =>
      'The current time, in the corner opposite the photo caption. Applies to this device only.';

  @override
  String get screensaverCoverLabel => 'Fill the screen with the photo';

  @override
  String get screensaverCoverHint =>
      'Photos fill the whole screen instead of fitting inside it. The edges are cropped, most of all on portrait photos. Applies to this device only.';

  @override
  String get screensaverDeviceSaved =>
      'Saved for this device. Applies the next time the screensaver starts.';

  @override
  String get wallScreensaverStart => 'Screensaver';

  @override
  String get wallScreensaverNone => 'Screensaver not available.';

  @override
  String screensaverMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String calendarTaskEntry(String title) {
    return 'Task: $title';
  }

  @override
  String get calendarTaskKind => 'Task';

  @override
  String calendarDayTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks due',
      one: '1 task due',
    );
    return '$_temp0';
  }

  @override
  String get taskStartDateLabel => 'Start date';

  @override
  String taskStartsOn(String date) {
    return 'Starts $date';
  }

  @override
  String get taskShowPlanned => 'Show scheduled';

  @override
  String get subtaskRenameTitle => 'Subtask';

  @override
  String taskDoneSubtasksOpen(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '“$title” done - $count subtasks still open.',
      one: '“$title” done - one subtask still open.',
    );
    return '$_temp0';
  }

  @override
  String get taskCheckAllSubtasks => 'Check off all';

  @override
  String taskSubtasksAllDone(String title) {
    return '“$title” and all subtasks done.';
  }

  @override
  String get eventWholeSeriesOnly =>
      'You can only change the whole series. Saving or deleting affects every occurrence.';

  @override
  String get eventWholeSeriesEditTitle => 'Edit whole series?';

  @override
  String eventWholeSeriesEditDetail(String title) {
    return 'Saving \"$title\" will change every occurrence in the series.';
  }

  @override
  String get eventWholeSeriesEditConfirm => 'Save series';

  @override
  String get eventWholeSeriesDeleteTitle => 'Delete whole series?';

  @override
  String eventWholeSeriesDeleteDetail(String title) {
    return 'Deleting \"$title\" will remove every occurrence in the series.';
  }

  @override
  String get eventWholeSeriesDeleteConfirm => 'Delete series';

  @override
  String get eventConnectedSeriesDeleteTitle => 'Delete whole series?';

  @override
  String eventConnectedSeriesDeleteDetail(String title) {
    return '\"$title\" comes from a synced calendar. Individual occurrences cannot be excluded there - the whole series is deleted, with every occurrence.';
  }

  @override
  String get eventConnectedSeriesDeleteConfirm => 'Delete series';

  @override
  String get eventSubscribedSeriesDeleteTitle => 'Delete subscribed series?';

  @override
  String eventSubscribedSeriesDeleteDetail(String title) {
    return '\"$title\" comes from a subscribed calendar. Yuvomi cannot delete anything there - the series only disappears until the next sync; to remove it for good, unsubscribe from the calendar.';
  }

  @override
  String get eventSubscribedSeriesDeleteConfirm => 'Delete anyway';

  @override
  String get calendarFiltersSources => 'Calendars';

  @override
  String get calendarScheduleBlocks => 'Show shifts as time blocks';

  @override
  String get calendarScheduleBlocksHint =>
      'Off: shifts appear as compact all-day chips in Week and Day view.';

  @override
  String get calendarFiltersDisplay => 'Display';

  @override
  String get calendarShiftLegend => 'Shift legend';

  @override
  String calendarWeekNumber(String week, String month, String year) {
    return 'W$week · $month $year';
  }

  @override
  String get calendarMonthTitles => 'Event titles';

  @override
  String get budgetSmoothed => 'Virtual budget (spread evenly per month)';

  @override
  String get budgetSmoothedHint =>
      'Distributes the amount evenly across the months - e.g. 1,200/year shows as 100/month.';

  @override
  String get budgetSmoothedBadge => 'virtual';

  @override
  String get budgetSmoothedShort => 'Virtual budget';

  @override
  String budgetSmoothedAmount(String amount) {
    return '$amount per period, spread over the months';
  }

  @override
  String get budgetLoanPaymentTypeLocked =>
      'Income or expense follows the loan type and is changed there.';

  @override
  String get budgetAmountExceedsLoan =>
      'The amount is higher than what is left of the loan';

  @override
  String get budgetAccountColor => 'Color';

  @override
  String get budgetAccountColorDefault => 'Default color';

  @override
  String get budgetColorTeal => 'Teal';

  @override
  String get budgetColorBlue => 'Blue';

  @override
  String get budgetColorViolet => 'Violet';

  @override
  String get budgetColorMagenta => 'Magenta';

  @override
  String get budgetColorOrange => 'Orange';

  @override
  String get budgetColorGreen => 'Green';

  @override
  String get budgetColorOcher => 'Ochre';

  @override
  String splitExactSharesConverted(String currency, String amount) {
    return 'Exact shares in $currency, converted from $amount.';
  }

  @override
  String splitConversionKept(String amount) {
    return 'Converted to $amount. Another amount or currency ends the conversion.';
  }

  @override
  String splitConversionEnded(String currency) {
    return 'The conversion ends: the shares now count in $currency.';
  }

  @override
  String get shiftPresetEarly => 'Early shift';

  @override
  String get shiftPresetLate => 'Late shift';

  @override
  String get shiftPresetNight => 'Night shift';

  @override
  String get shiftPresetDay => 'Day shift';

  @override
  String get shiftPresetFullDay => '24-hour shift';

  @override
  String get shiftPresetVacation => 'Vacation';

  @override
  String get shiftPresetSick => 'Sick';

  @override
  String get shiftPresetPeriod1 => 'Period 1';

  @override
  String get shiftPresetPeriod2 => 'Period 2';

  @override
  String get shiftPresetPeriod3 => 'Period 3';

  @override
  String get shiftPresetPeriod4 => 'Period 4';

  @override
  String get shiftPresetExam => 'Exam';

  @override
  String get shiftPresetLecture => 'Lecture';

  @override
  String get shiftPresetSeminar => 'Seminar';

  @override
  String get shiftPresetLab => 'Lab';

  @override
  String get shiftPresetCodeEarly => 'E';

  @override
  String get shiftPresetCodeLate => 'L';

  @override
  String get shiftPresetCodeNight => 'N';

  @override
  String get shiftPresetCodeDay => 'D';

  @override
  String get shiftPresetCodeVacation => 'V';

  @override
  String get shiftPresetCodeSick => 'S';

  @override
  String get shiftPresetCodeExam => 'EX';

  @override
  String get shiftPresetCodeLecture => 'LE';

  @override
  String get shiftPresetCodeSeminar => 'SE';

  @override
  String get shiftPresetCodeLab => 'LAB';

  @override
  String get scheduleQuickStart => 'Add typical shift types:';

  @override
  String scheduleQuickStartCreated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count shift types created.',
      one: 'One shift type created.',
    );
    return '$_temp0';
  }

  @override
  String get scheduleQuickStartNothingNew =>
      'Already set up - nothing new to create.';

  @override
  String get schedulePreset => 'Preset';

  @override
  String get schedulePresetCustom => 'Custom';

  @override
  String get schedulePresetShared => 'General';

  @override
  String get scheduleTypesEmptyTitle => 'No shift types yet';

  @override
  String get scheduleTypesEmptyDescription =>
      'Add a few common shift types to get started, or create your own.';

  @override
  String get healthVitalUnusualHigh =>
      'Unusually high. Please check the value; you can still save it.';

  @override
  String get healthVitalUnusualLow =>
      'Unusually low. Please check the value; you can still save it.';

  @override
  String get healthTabOverview => 'Overview';

  @override
  String get healthOverviewAreas => 'All categories';

  @override
  String get healthOverviewDueToday => 'Due today';

  @override
  String get healthOverviewQuick => 'Quick add';

  @override
  String get healthOverviewQuickMeds => 'Dose';

  @override
  String get healthOverviewQuickVital => 'Measurement';

  @override
  String get healthOverviewQuickActivity => 'Workout';

  @override
  String healthOverviewCycleDay(int day, String phase) {
    return 'Cycle day $day · $phase';
  }

  @override
  String healthStreakDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days in a row',
      one: '1 day in a row',
    );
    return '$_temp0';
  }

  @override
  String get documentsViewGrid => 'Grid view';

  @override
  String get documentsViewList => 'List view';

  @override
  String get documentShare => 'Share';

  @override
  String get documentPreviewEnlarge => 'Enlarge preview';

  @override
  String get documentPdfPageError => 'This page could not be displayed.';

  @override
  String documentPdfPageLabel(int n, int total) {
    return 'Page $n of $total';
  }

  @override
  String get documentPreviewLoad => 'Load preview';

  @override
  String get documentPreviewFailed => 'The preview could not be shown.';

  @override
  String get documentPreviewTextCut => 'The preview shows only the beginning.';

  @override
  String get documentShareFailed => 'The file could not be shared.';

  @override
  String get documentShareNoApp => 'No app on this device takes the file.';

  @override
  String get documentDmsOpen => 'Open in DMS';

  @override
  String get contactNickname => 'Nickname';

  @override
  String get appNameTitle => 'App name';

  @override
  String get appNameLabel => 'Application name';

  @override
  String get appNameSaved => 'Application name saved.';

  @override
  String get appNameReset => 'Reset to original';

  @override
  String get appNameHint =>
      'What your instance is called in the web app (sidebar, browser title, sign-in) and in invitations. An empty field restores the original name.';

  @override
  String get regionLabel => 'Region';

  @override
  String get regionCustom => 'Custom';

  @override
  String get regionSaved => 'Region saved.';

  @override
  String get regionHint =>
      'Sets currency, number, date and time format to match the region (e.g. Switzerland: 1\'234.50). Individually, set the currency here and date and time in “My settings”.';

  @override
  String regionHintNamed(String name, String hint) {
    return 'Currently $name. $hint';
  }

  @override
  String get weatherLocateBtn => 'Detect location';

  @override
  String get weatherLocateSuccess => 'Location detected.';

  @override
  String get weatherLocateDenied =>
      'Access to your location is not allowed. Allow it in the device settings or search for the place.';

  @override
  String get weatherLocateOff =>
      'Location is switched off on this device. Switch it on or search for the place.';

  @override
  String get weatherLocateFailed =>
      'Your location could not be detected. Search for the place.';

  @override
  String get ownWeatherFollowHint =>
      'While the app is in front or the web app\'s dashboard is open, your location follows the device.';

  @override
  String get ownWeatherFollowBlocked =>
      'Only works with Open-Meteo as the household\'s weather service or with a location of your own.';

  @override
  String get membersLastSsoAdmin =>
      'This is the last administrator linked to SSO. Link another administrator first.';

  @override
  String get membersGiveUpTitle => 'Give up your own admin role?';

  @override
  String get membersGiveUpDetail =>
      'After that you no longer set the household up: members, permissions and the household\'s settings are closed to you. The administration stays open for your own account. Only another admin can give the role back to you.';

  @override
  String get membersGiveUp => 'Give up role';

  @override
  String get membersGivenUp => 'You are no longer an admin.';

  @override
  String get immichPreview => 'Preview';

  @override
  String get immichPreviewUnavailable => 'Could not load a photo from Immich.';

  @override
  String get pantryUnitTubeOne => 'tube';

  @override
  String get pantryUnitTubeOther => 'tubes';

  @override
  String get pantryUnitRollOne => 'roll';

  @override
  String get pantryUnitRollOther => 'rolls';

  @override
  String get pantryUnitBoxOne => 'box';

  @override
  String get pantryUnitBoxOther => 'boxes';

  @override
  String get pantryUnitPortionOne => 'portion';

  @override
  String get pantryUnitPortionOther => 'portions';

  @override
  String get pantryFailUnitUnknown =>
      'The server does not know this unit yet. Choose another one, or update Yuvomi on the server.';

  @override
  String get recipeLinkHintHousehold =>
      'Pick what in your pantry this ingredient means. Yuvomi guesses nothing - only what you confirm here counts. The link holds for every recipe that names this ingredient the same way.';

  @override
  String get recipeLinkBulkHintHousehold =>
      'For each ingredient, pick what in your pantry it means. Yuvomi guesses nothing - only what you confirm here counts. The link holds for every recipe that names this ingredient the same way.';

  @override
  String get recipeFailPantryProductGone =>
      'The chosen pantry product no longer exists.';

  @override
  String pantryProductDeletedWithLinks(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$name deleted, with its $count recipe links.',
      one: '$name deleted, with its recipe link.',
    );
    return '$_temp0';
  }

  @override
  String get uploadFailTooLargeInBetween =>
      'The file is too large for the server. If Yuvomi runs behind a reverse proxy, the proxy\'s upload limit has to be at least as high as Yuvomi\'s.';

  @override
  String get uploadFailStorageChanged =>
      'The document storage was just changed. Please upload again.';

  @override
  String get passwordPasskeysWarning =>
      'Changing your password removes all your passkeys. Add them again afterwards.';

  @override
  String membersSignOutPasskeys(String name) {
    return '$name\'s passkeys are removed as well and have to be set up again afterwards.';
  }

  @override
  String get membersNewPasswordPasskeysHint =>
      'Leave empty to keep the password. A new password removes the member\'s passkeys.';

  @override
  String get reminderBell => 'Reminder';

  @override
  String get availabilityTitle => 'Availability';

  @override
  String get availabilityStateAvailable => 'Available';

  @override
  String get availabilityStateBusy => 'Busy';

  @override
  String get availabilityStateDoNotDisturb => 'Do not disturb';

  @override
  String get availabilityStateAway => 'Away';

  @override
  String get availabilityNoteLabel => 'Note (optional)';

  @override
  String get availabilityClear => 'Clear status';

  @override
  String get availabilityExpiresLabel => 'Expires';

  @override
  String get availabilityDurationHour => '1 hour';

  @override
  String get availabilityDurationFourHours => '4 hours';

  @override
  String get availabilityDurationEndOfDay => 'Until midnight';

  @override
  String get availabilityDurationTomorrow => 'Until tomorrow 8am';

  @override
  String get availabilityDurationWeek => '1 week';

  @override
  String get availabilityNone => 'No status set';

  @override
  String get availabilityFailPast =>
      'That time has already passed. Please choose another duration.';

  @override
  String get availabilityFailUnsupported =>
      'This server does not know availability.';

  @override
  String get taskDueClearReminderHint =>
      'The reminder will be removed too when you save.';

  @override
  String taskDueOthersRemoved(String title) {
    return '“$title”: other members\' reminders went with the due date.';
  }

  @override
  String taskDueOthersRemovedMany(int count) {
    return '$count tasks: other members\' reminders went with the due date.';
  }

  @override
  String get contactBirthdayLinkedHint =>
      'Comes from the Birthdays module and is changed there.';

  @override
  String get ssoHintHomeAssistant =>
      'This server signs in with Home Assistant. Sign in with Home Assistant in your browser and create a pairing code there.';

  @override
  String get ssoBesidePassword =>
      'Do you sign in with single sign-on in your browser? Then use the pairing code.';

  @override
  String get ssoBesidePasswordHomeAssistant =>
      'Do you sign in with Home Assistant in your browser? Then use the pairing code.';

  @override
  String get budgetConfirmSingleHint =>
      'This entry stands as expected and only counts once you book it.';

  @override
  String get budgetWaitsUnknown =>
      'This server books single entries at once: the entry is booked. It knows “only after confirmation” for series only.';

  @override
  String get membersHaUser => 'Home Assistant user ID';

  @override
  String get membersHaUserHint =>
      'Binds this account to a Home Assistant user, so signing in with Home Assistant finds it. You can find the ID in Home Assistant under Settings > People > Users (advanced mode). Leave empty to remove the binding.';

  @override
  String get membersHaUserInvalid =>
      'A Home Assistant user ID has exactly 32 characters, digits and the letters a to f.';

  @override
  String get membersHaUserTaken =>
      'This Home Assistant user is already linked to another member.';

  @override
  String get membersHaUserNoPassword =>
      'This account has no password, so its Home Assistant user cannot be removed. Set a password first.';

  @override
  String membersHaUserSignsOut(String name) {
    return 'Changing or removing the ID signs $name out on all devices and in all browsers.';
  }

  @override
  String get membersHaUserSignsOutOwn =>
      'Changing or removing the ID signs you out on your other devices and in all browsers. This app signs in again right away.';

  @override
  String get membersDeviceLeftTitle => 'Saved';

  @override
  String get membersDeviceLeftText =>
      'The server signed this device out with it, and the device could not sign in again. Sign in again; the data on the device stays.';

  @override
  String get taskSubtasksShow => 'Show subtasks';

  @override
  String get taskSubtasksHide => 'Hide subtasks';

  @override
  String get membersSsoOnly => 'SSO sign-in only';

  @override
  String get membersSsoOnlyHint =>
      'The account gets no password. The member can only sign in through SSO.';

  @override
  String get membersSsoOnlyEditHint =>
      'With this on, the account loses its password and only gets in through SSO; the server signs it out everywhere. To turn it off, set a new password.';

  @override
  String get membersSsoOnlyNeedsPassword =>
      'Set a new password so the account can sign in with it again.';

  @override
  String get membersSsoEmailRequired =>
      'An SSO-only account needs an email address so the first SSO sign-in can find it.';

  @override
  String get membersSsoEmailAmbiguous =>
      'Another member already has this email address. SSO could not tell the accounts apart.';

  @override
  String get membersSsoOwnTitle => 'Remove your own password?';

  @override
  String get membersSsoOwnDetail =>
      'After that you only sign in through SSO. The administration in this app opens with a password only: once it signs out here, you reach it in the web app only.';

  @override
  String get membersSsoOwnConfirm => 'Remove password';

  @override
  String get ownCalendarDeleteMove => 'Move them to';

  @override
  String get ownCalendarDeleteEvents => 'Delete the events too';

  @override
  String get ownCalendarDeleteExportNote =>
      'Its export link will stop working.';

  @override
  String get ownCalendarDeleteEventsNote =>
      'Events you could not delete one by one move to the default calendar.';

  @override
  String get pantryTakeAmount => 'Take an amount';

  @override
  String pantryTakeTitle(String name) {
    return 'Take from “$name”';
  }

  @override
  String get pantryTakeLabel => 'Amount taken';

  @override
  String pantryTakeInStock(String quantity) {
    return 'In stock: $quantity';
  }

  @override
  String get pantryTakeMoreThanStock =>
      'More than is in stock: the item goes to 0.';

  @override
  String get pantryTakeSubmit => 'Take';

  @override
  String pantryTaken(String quantity, String name) {
    return '$quantity taken from “$name”.';
  }

  @override
  String pantryTakenAll(String name, String quantity) {
    return '“$name” is used up: $quantity taken.';
  }

  @override
  String pantryTakenNothing(String name) {
    return 'Nothing was left of “$name”.';
  }

  @override
  String get pantryTakeUndone => 'Put back into the pantry.';

  @override
  String get recipeTakeFromPantry => 'Take from pantry';

  @override
  String recipeTakeDone(String items) {
    return 'Taken from the pantry: $items.';
  }

  @override
  String recipeTakeShort(String items) {
    return 'Not enough in stock, now at 0: $items.';
  }

  @override
  String recipeTakeSkipped(String items) {
    return 'Not taken, amount or unit does not fit: $items.';
  }

  @override
  String get recipeTakeNone => 'Nothing taken from the pantry.';

  @override
  String get recipeTakeUndone => 'Pantry restored.';

  @override
  String shoppingEstimatedPrice(String price) {
    return '~ $price';
  }

  @override
  String shoppingEstimatedPriceSpoken(String price) {
    return 'about $price';
  }

  @override
  String get shoppingSummaryRemaining => 'To buy';

  @override
  String get shoppingSummaryPurchased => 'In cart';

  @override
  String get shoppingSummaryTotal => 'Total';

  @override
  String get taskClearDue => 'Remove due date';

  @override
  String get taskDueCleared => 'Due date removed.';

  @override
  String get taskDueAndReminderCleared => 'Due date and reminder removed.';

  @override
  String get taskDueRestored => 'Due date set again.';

  @override
  String get householdOptionsCreatorLabel => 'Show creator in task list';

  @override
  String get householdOptionsCreatorHint =>
      'Shows who created a task next to its title in the list.';

  @override
  String get householdOptionsCreatorSaved => 'Creator display setting saved.';

  @override
  String get taskCreatedByLabel => 'Created by';

  @override
  String rewardRequestNote(String note) {
    return '“$note”';
  }

  @override
  String pantryExpiringMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count more',
      one: '+$count more',
    );
    return '$_temp0';
  }

  @override
  String get paperlessTitle => 'Paperless views';

  @override
  String get paperlessEmpty => 'This Paperless view has no documents.';

  @override
  String get paperlessNone => 'No Paperless view is linked for you.';

  @override
  String get paperlessStays =>
      'The files stay in Paperless; the app keeps no copy and shows them only while connected.';

  @override
  String get paperlessOpenExternal => 'In Paperless';

  @override
  String get paperlessMore => 'Load more documents';

  @override
  String paperlessTotal(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documents',
      one: '1 document',
    );
    return '$_temp0';
  }

  @override
  String get paperlessSourceView => 'Saved Paperless view';

  @override
  String get paperlessSourceTags => 'Tag filter';

  @override
  String get paperlessErrUnsupported =>
      'This Paperless view contains unsupported or invalid filters. Remove the folder connection and reconnect a supported view.';

  @override
  String get paperlessErrUnavailable =>
      'Paperless could not be reached or the view could not be read. Check the connection and try again.';

  @override
  String get paperlessErrGone =>
      'This folder or document is no longer available to you. Refresh the folder list.';

  @override
  String get paperlessErrChanged =>
      'This folder changed during loading. Refresh it to continue.';

  @override
  String get paperlessErrShare =>
      'Confirm sharing all current and future documents in this view with the selected audience.';

  @override
  String get paperlessErrInvalid =>
      'Check the folder name, connection and view.';

  @override
  String get paperlessErrForbidden =>
      'You do not have permission for this action.';

  @override
  String get paperlessErrPreview =>
      'This file type cannot be previewed. Download the document instead.';

  @override
  String get paperlessErrDmsForbidden =>
      'Your Paperless token cannot access this view or document. Check its permissions in Paperless.';

  @override
  String get paperlessErrToken =>
      'These views need a Paperless token of your own. Save yours under Documents › Paperless views › Settings.';

  @override
  String get paperlessErrTagsChanged =>
      'The tags have changed in Paperless. Refresh before saving again.';

  @override
  String get paperlessErrTagsRestricted =>
      'Only centrally enabled tags may be changed in Live folders. Preserve all other existing assignments.';

  @override
  String get paperlessErrTagNames =>
      'Some tag names could not be read with the current Paperless token. Check tag read permissions and whether those tags still exist in Paperless.';

  @override
  String get paperlessFieldCreated => 'Document date';

  @override
  String get paperlessFieldAdded => 'Added';

  @override
  String get paperlessFieldModified => 'Modified';

  @override
  String get paperlessFieldCorrespondent => 'Correspondent';

  @override
  String get paperlessFieldDocumentType => 'Document type';

  @override
  String get paperlessFieldTags => 'Tags';

  @override
  String get paperlessFieldSerial => 'Archive serial number';

  @override
  String get paperlessFieldFilename => 'Filename';

  @override
  String get paperlessRefresh => 'Refresh';

  @override
  String get paperlessTags => 'Tags';

  @override
  String paperlessTagsTitle(String name) {
    return 'Tags: $name';
  }

  @override
  String get paperlessTagsHint => 'Changes are saved directly in Paperless.';

  @override
  String get paperlessTagsSearch => 'Search tags';

  @override
  String get paperlessTagsEmpty => 'No tags assigned.';

  @override
  String get paperlessTagsChange => 'Change tags';

  @override
  String get paperlessTagsSaved => 'Tags saved in Paperless.';

  @override
  String get paperlessTagsForbidden =>
      'You do not have permission to change these Paperless tags.';

  @override
  String get paperlessTagsFixed => 'Not released for changes by the household';

  @override
  String get paperlessTagsUnread => 'The tags could not be read.';

  @override
  String get paperlessNeedsAdmin =>
      'This needs the administration signed in on this device (More › Administration).';

  @override
  String get paperlessAdd => 'Connect Paperless view';

  @override
  String get paperlessEdit => 'Edit Paperless folder';

  @override
  String get paperlessName => 'Folder name';

  @override
  String get paperlessAccount => 'Paperless connection';

  @override
  String get paperlessSource => 'Folder source';

  @override
  String get paperlessView => 'Saved view';

  @override
  String get paperlessNoViews =>
      'No saved views are available to this Paperless user.';

  @override
  String get paperlessTagMatch => 'Match tags';

  @override
  String get paperlessMatchAll => 'All selected tags (AND)';

  @override
  String get paperlessMatchAny => 'At least one selected tag (OR)';

  @override
  String get paperlessTagFilterHint =>
      'Choose at least one tag. Matching documents appear by themselves. The filter cannot be changed later; add a new folder for that.';

  @override
  String get paperlessVisibility => 'Who can see this folder?';

  @override
  String get paperlessShareConsent =>
      'I grant the selected audience permission to read and download all current and future documents in this view.';

  @override
  String get paperlessViewHint =>
      'Changes to this saved view in Paperless also change this folder. Files remain in Paperless. An empty filter includes every document the connection can read.';

  @override
  String get paperlessRemove => 'Disconnect folder';

  @override
  String paperlessRemoveConfirm(String name) {
    return 'Disconnect “$name”? Documents in Paperless will be kept.';
  }

  @override
  String get paperlessFolderSaved => 'Paperless folder saved.';

  @override
  String get paperlessFolderRemoved => 'Folder link removed.';

  @override
  String get paperlessNoAccounts =>
      'Set up a Paperless connection under Administration › Document management first.';

  @override
  String get paperlessSettings => 'Live-folder settings';

  @override
  String get paperlessTokenMode => 'DMS authentication';

  @override
  String get paperlessTokenModeHint =>
      'Applies to Live-folder lists, previews, downloads and tags. Yuvomi folder visibility still applies.';

  @override
  String get paperlessModeShared => 'Use the central API token for all users';

  @override
  String get paperlessModePersonal => 'Use a personal API token for each user';

  @override
  String get paperlessMyToken => 'My Paperless API token';

  @override
  String get paperlessSaveToken => 'Save my token';

  @override
  String get paperlessDeleteToken => 'Remove my token';

  @override
  String get paperlessTokenSet =>
      'A personal token is saved. Its value is never displayed.';

  @override
  String get paperlessTokenMissing => 'No personal token is saved.';

  @override
  String get paperlessTokenSaved => 'Your Paperless token is saved.';

  @override
  String get paperlessTokenRemoved => 'Your Paperless token is removed.';

  @override
  String get paperlessTokenInvalid =>
      'Enter a non-empty API token with at most 500 characters and no line breaks.';

  @override
  String get paperlessTokenSharedNote =>
      'This household reads Paperless with a shared token; one of your own is not needed.';

  @override
  String get paperlessAllowedTags => 'Available tags for Live folders';

  @override
  String get paperlessAllowedTagsHint =>
      'Choose which tags may be assigned or removed in Live folders. Other existing assignments are preserved. Individually linked documents keep their existing tag options.';

  @override
  String get paperlessAllTags => 'Allow all tags';

  @override
  String get paperlessSelectedTags => 'Allow selected tags only';

  @override
  String get paperlessDisplayFields => 'Overview fields';

  @override
  String get paperlessDisplayFieldsHint =>
      'Choose additional details for all live folders on this connection. The name is always visible.';

  @override
  String get paperlessSettingsSaved => 'Live-folder settings saved.';

  @override
  String get paperlessSettingsAdmin => 'Household settings';

  @override
  String get paperlessSettingsLoad => 'Load household settings';

  @override
  String todayDosesOpen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count doses due',
      one: '$count dose due',
    );
    return '$_temp0';
  }

  @override
  String get todayDose => 'Medication';

  @override
  String todayNextUp(String event) {
    return 'Up next: $event';
  }

  @override
  String todayDoseAt(String time) {
    return 'Medication · $time';
  }

  @override
  String todayDoseOverdue(String time) {
    return 'Medication · overdue since $time';
  }

  @override
  String todayApprovals(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count redemptions to confirm',
      one: '1 redemption to confirm',
    );
    return '$_temp0';
  }

  @override
  String get todayBudgetMonth => 'Budget this month';

  @override
  String todayBudgetLine(String balance) {
    return 'Balance $balance';
  }

  @override
  String todayBudgetRate(int percent) {
    return 'Savings rate $percent%';
  }

  @override
  String todayBudgetTop(String title, String amount) {
    return 'Largest expense: $title ($amount)';
  }

  @override
  String todayShiftOf(String name) {
    return '$name\'s shift';
  }

  @override
  String get todayAhead => 'Coming up';

  @override
  String get todayLaterTasks => 'Due later';

  @override
  String todayUndatedTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count open tasks without a date',
      one: '1 open task without a date',
    );
    return '$_temp0';
  }

  @override
  String todayLaterMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'and $count more',
      one: 'and 1 more',
    );
    return '$_temp0';
  }

  @override
  String navTasksOverdue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks overdue',
      one: '1 task overdue',
    );
    return '$_temp0';
  }

  @override
  String navBirthdaysSoon(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count birthdays within three days',
      one: '1 birthday within three days',
    );
    return '$_temp0';
  }

  @override
  String navInventoryDue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count deadlines running out',
      one: '1 deadline running out',
    );
    return '$_temp0';
  }

  @override
  String get quickCreate => 'New';

  @override
  String get quickCreateTitle => 'Quick add';

  @override
  String get quickCreateTask => 'Task';

  @override
  String get quickCreateEvent => 'Appointment';

  @override
  String get quickCreateShopping => 'Shopping item';

  @override
  String get quickCreateNote => 'Note';

  @override
  String get budgetSortLabel => 'Sort';

  @override
  String get budgetSortDate => 'By date';

  @override
  String get budgetSortAmount => 'By amount';

  @override
  String get budgetSubNone => 'No subcategory';

  @override
  String get budgetSubAll => 'All';

  @override
  String get budgetLoanSortLabel => 'Sort';

  @override
  String get budgetLoanSortStart => 'By start date';

  @override
  String get budgetLoanSortRate => 'Highest interest rate first';

  @override
  String get budgetLoanSortBalance => 'Smallest balance first';

  @override
  String get budgetLoanStatusActive => 'Active';

  @override
  String get budgetLoanStatusPaid => 'Paid';

  @override
  String get budgetLoanStatusAll => 'All';

  @override
  String get budgetLoanStatusEmpty => 'No loan in this selection.';

  @override
  String get budgetExportRange => 'CSV for a period';

  @override
  String budgetTrendDelta(String amount, String month) {
    return '$amount vs. $month';
  }

  @override
  String budgetTrendSame(String month) {
    return 'same as $month';
  }

  @override
  String budgetTrendExpenses(String text) {
    return 'Expenses $text';
  }

  @override
  String budgetTrendIncome(String text) {
    return 'Income $text';
  }

  @override
  String get vitalTrendDay => 'Day';

  @override
  String get taskFilterRecent => 'Recently used';

  @override
  String get issueForeignSeries =>
      'This task repeats in another app. Tick it off there so the series continues.';

  @override
  String get preventionIcon => 'Icon';

  @override
  String get preventionIconChoose => 'Choose icon';

  @override
  String get eventVisitTitle => 'Housekeeping visit';

  @override
  String get eventVisitHint => 'Times and tasks are kept with the visit.';

  @override
  String get twoFactorDownloadCodes => 'As a file';

  @override
  String contactPhonePreview(String value) {
    return 'Preview: $value';
  }

  @override
  String get contactPhoneImplausible =>
      'This number looks incomplete – it will still be saved.';

  @override
  String get folderUploadEachFile => 'File by file';

  @override
  String get folderUploadFileSkip => 'Is skipped';

  @override
  String folderUploadFileBoth(String name) {
    return 'Is added as “$name”';
  }

  @override
  String get searchPlaces => 'Pages';

  @override
  String get searchSettings => 'Settings';

  @override
  String get searchActions => 'Actions';

  @override
  String searchActionNew(String name) {
    return 'New: $name';
  }

  @override
  String searchInArea(String area, String page) {
    return '$area · $page';
  }

  @override
  String get newLabelContact => 'Contact';

  @override
  String get newLabelBirthday => 'Birthday';

  @override
  String get newLabelDocument => 'Document';

  @override
  String get newLabelRecipe => 'Recipe';

  @override
  String get newLabelInventory => 'Item';

  @override
  String get newLabelBudget => 'Entry';

  @override
  String cycleImportRowStart(int row, String value) {
    return 'Row $row: start “$value” is not a valid date (YYYY-MM-DD or DD.MM.YYYY).';
  }

  @override
  String cycleImportRowEnd(int row, String value) {
    return 'Row $row: end “$value” is not a valid date (YYYY-MM-DD or DD.MM.YYYY).';
  }

  @override
  String cycleImportRowOrder(int row) {
    return 'Row $row: the end lies before the start.';
  }

  @override
  String get contactLabelCell => 'Mobile';

  @override
  String get contactLabelWork => 'Work';

  @override
  String get contactLabelHome => 'Home';

  @override
  String get contactLabelFax => 'Fax';

  @override
  String get contactLabelMain => 'Main';

  @override
  String get contactLabelPager => 'Pager';

  @override
  String budgetNetWorthAsOf(String date) {
    return 'All active accounts, as of $date';
  }

  @override
  String inventoryDateRemindLine(String when) {
    return 'Reminder $when';
  }

  @override
  String inventoryFailNameTakenBy(String name) {
    return 'That is already the internal name of the category “$name”. Choose another name.';
  }

  @override
  String get wasteRhythmShortMonths =>
      'In months with fewer days the collection moves up to the last day of the month.';

  @override
  String wasteRhythmNext(String days) {
    return 'Next collections: $days';
  }

  @override
  String get wasteRhythmNextNone =>
      'No collection is due in this rhythm any more.';

  @override
  String get shareAsWasteCalendar => 'Read in as collection calendar';

  @override
  String get shareCalendarHint =>
      'A calendar file can also fill the collection days of the waste page.';

  @override
  String scheduleExtraWhole(int count) {
    return 'Change all $count days';
  }

  @override
  String scheduleExtraWholeSpan(String from, String to) {
    return '$from to $to';
  }

  @override
  String schedulePatternHiddenFrom(String day, String name) {
    return 'Hidden by “$name” from $day';
  }

  @override
  String taskRotationGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count people of the rotation are no longer active members. Applying takes them out of the rotation.',
      one: '1 person of the rotation is no longer an active member. Applying takes them out of the rotation.',
    );
    return '$_temp0';
  }

  @override
  String taskRotationGoneShort(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count no longer active',
      one: '1 no longer active',
    );
    return '$_temp0';
  }

  @override
  String get taskRepeatUnknown => 'Repeats';

  @override
  String get taskRepeatUnknownHint =>
      'The server keeps the task as repeating but names no rule. Set one here so that it is clear when it comes back.';

  @override
  String fileSizeBytes(String size) {
    return '$size B';
  }

  @override
  String fileSizeKilo(String size) {
    return '$size kB';
  }

  @override
  String fileSizeMega(String size) {
    return '$size MB';
  }

  @override
  String get wallDispAddressNote =>
      'This is the address this app reaches the server at. If the tablet reaches it another way, such as only on the home network, use its address there with /pair at the end.';

  @override
  String get pantryFailTakeUnsupported =>
      'This server cannot take out an amount yet. Change the quantity in the form, or update Yuvomi on the server.';

  @override
  String get subscriptionTooMany =>
      'The calendar has too many events or repetitions and is not imported.';

  @override
  String get recipePreparation => 'Preparation';

  @override
  String get healthMedEnded => 'Ended';

  @override
  String get caldavCalendarGone => 'The account no longer has this calendar.';

  @override
  String get serverInsecureRefused =>
      'Outside the home network the app only connects over https://, so that nobody can read your password and data.';

  @override
  String get scanOpen => 'Scan QR code';

  @override
  String get scanHint =>
      'Point the camera at the QR code. You find it in the web app under Settings → Account → Signed-in devices.';

  @override
  String get scanForeign => 'This QR code is not from Yuvomi.';

  @override
  String get scanNoCamera =>
      'This device has no camera. Enter the address and the code by hand.';

  @override
  String get scanFailed =>
      'The camera did not start. Try again, or enter the address and the code by hand.';

  @override
  String get cameraDenied =>
      'The app is not allowed to use the camera. Allow it in the settings of the device.';

  @override
  String get privacyTitle => 'Privacy policy';

  @override
  String privacyNoBrowser(String url) {
    return 'No web page can be opened here. The privacy policy is at $url.';
  }

  @override
  String mealTransferRaised(int count) {
    return 'Already on the list, amount increased: $count.';
  }

  @override
  String get mealTransferAmountsUndone =>
      'Amounts on the shopping list set back.';

  @override
  String shoppingImportMealsPreviewRaised(int count) {
    return 'Already on the list, amount will increase: $count.';
  }

  @override
  String get yearlyDayAnniversary => 'Anniversary';

  @override
  String get yearlyDayMemorial => 'Memorial day';

  @override
  String get yearlyDayOther => 'Other yearly day';

  @override
  String yearlyDayYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count years',
      one: '1 year',
    );
    return '$_temp0';
  }

  @override
  String yearlyDayNextOn(String date) {
    return 'Next time on $date';
  }

  @override
  String get yearlyDayEditTitle => 'Edit entry';

  @override
  String get yearlyDayDeleteTitle => 'Delete entry?';

  @override
  String get yearlyDayUpdated => 'Entry updated.';

  @override
  String get yearlyDayDeleted => 'Entry deleted.';

  @override
  String get yearlyDayOpen => 'Open entry';

  @override
  String get yearlyDayReminderTime =>
      'The reminder comes at noon, only for the person who added the entry.';

  @override
  String get yearlyDayDate => 'Date';

  @override
  String get yearlyDayKind => 'Kind';

  @override
  String get yearlyDayBirthday => 'Birthday';

  @override
  String get yearlyDayNewTitle => 'New entry';

  @override
  String get yearlyDayCreated => 'Entry saved.';

  @override
  String get yearlyDayPeople => 'Matters to';

  @override
  String get birthdayPeopleHint =>
      'Everyone still sees it. Used for filtering here and in the calendar. Leave empty for everyone.';

  @override
  String get yearlyDayPeopleHint =>
      'Everyone still sees the entry. For the filter here and in the calendar. Leave empty for everyone.';

  @override
  String get yearlyDayContactHint => 'Links this entry to a contact.';

  @override
  String get birthdaysOnlyMine => 'Only mine';

  @override
  String get birthdaysOnlyMineEmpty => 'No birthdays assigned to you';

  @override
  String get birthdaysOnlyMineReset => 'Show all birthdays';

  @override
  String get birthdayFailPersonMissing =>
      'Somebody you chose is no longer a member of the household.';

  @override
  String eventAnniversaryOf(String name) {
    return 'Anniversary: $name';
  }

  @override
  String eventAnniversaryYears(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Anniversary: $name ($count years)',
      one: 'Anniversary: $name ($count year)',
    );
    return '$_temp0';
  }

  @override
  String eventMemorialOf(String name) {
    return 'Memorial day: $name';
  }

  @override
  String eventMemorialYears(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Memorial day: $name ($count years)',
      one: 'Memorial day: $name ($count year)',
    );
    return '$_temp0';
  }

  @override
  String eventYearlyDayOf(String name) {
    return 'Yearly day: $name';
  }

  @override
  String eventYearlyDayYears(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Yearly day: $name ($count years)',
      one: 'Yearly day: $name ($count year)',
    );
    return '$_temp0';
  }

  @override
  String get mealsStart => 'Start time';

  @override
  String mealsUsualTime(String time) {
    return 'as usual ($time)';
  }

  @override
  String get mealsUsualTimeSet => 'Use the usual time';

  @override
  String get mealsDuration => 'Duration (minutes)';

  @override
  String get mealsDurationRead => 'Duration';

  @override
  String mealsDurationValue(int minutes) {
    return '$minutes min';
  }

  @override
  String get mealsDurationInvalid => 'Enter a duration from 1 to 1440 minutes.';

  @override
  String get mealsReminder => 'Reminder';

  @override
  String get mealsReminderSet => 'Set reminder';

  @override
  String get mealsReminderDate => 'Date';

  @override
  String get mealsReminderTime => 'Time';

  @override
  String get mealsReminderBadge => 'Reminder set';

  @override
  String get mealsReminderNote => 'Reminder note';

  @override
  String get mealsReminderNoteHint => 'e.g. Thaw the beef';

  @override
  String get mealsReminderSingle =>
      'Applies only to this planned meal, not the whole series.';

  @override
  String get mealsReminderReadOnly =>
      'Reminders belong to the Calendar. Without write access there, this setting stays unchanged.';

  @override
  String get mealsReminderUnknown =>
      'The reminder could not be loaded. It stays as it is.';

  @override
  String get mealsReminderFailed => 'The meal is saved, the reminder is not.';

  @override
  String get mealsFailDayTaken =>
      'This series already has a meal on that day. Choose another day.';

  @override
  String get feedMealsTitle => 'Meal plan feed';

  @override
  String get feedMealsDescription =>
      'Subscribe to the planned meals in your own calendar app.';

  @override
  String get feedMealsHint =>
      'Anyone who knows this link can see the meal plan, including recipes, notes and who cooks. Only share it with your own devices.';

  @override
  String get eventRepeatNthLabel => 'On a weekday of the month';

  @override
  String eventRepeatNth(String choice) {
    String _temp0 = intl.Intl.selectLogic(choice, {
      'SU1': 'On the first Sunday',
      'SU2': 'On the second Sunday',
      'SU3': 'On the third Sunday',
      'SU4': 'On the fourth Sunday',
      'SUlast': 'On the last Sunday',
      'MO1': 'On the first Monday',
      'MO2': 'On the second Monday',
      'MO3': 'On the third Monday',
      'MO4': 'On the fourth Monday',
      'MOlast': 'On the last Monday',
      'TU1': 'On the first Tuesday',
      'TU2': 'On the second Tuesday',
      'TU3': 'On the third Tuesday',
      'TU4': 'On the fourth Tuesday',
      'TUlast': 'On the last Tuesday',
      'WE1': 'On the first Wednesday',
      'WE2': 'On the second Wednesday',
      'WE3': 'On the third Wednesday',
      'WE4': 'On the fourth Wednesday',
      'WElast': 'On the last Wednesday',
      'TH1': 'On the first Thursday',
      'TH2': 'On the second Thursday',
      'TH3': 'On the third Thursday',
      'TH4': 'On the fourth Thursday',
      'THlast': 'On the last Thursday',
      'FR1': 'On the first Friday',
      'FR2': 'On the second Friday',
      'FR3': 'On the third Friday',
      'FR4': 'On the fourth Friday',
      'FRlast': 'On the last Friday',
      'SA1': 'On the first Saturday',
      'SA2': 'On the second Saturday',
      'SA3': 'On the third Saturday',
      'SA4': 'On the fourth Saturday',
      'SAlast': 'On the last Saturday',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get eventRepeatNthOrdinal => 'Occurrence';

  @override
  String get eventRepeatNthWeekday => 'Weekday';

  @override
  String eventRepeatNthFirst(String startDate, String firstDate) {
    return 'The entered date $startDate will not be a separate occurrence. The first occurrence will be $firstDate.';
  }

  @override
  String get eventMarkerToggle => 'Show as marker';

  @override
  String get eventMarkerHint =>
      'Draws a thin band in the month view instead of a slot and leaves it out of \"+N\" - only here, not at your calendar provider.';

  @override
  String get eventMarkerDetail => 'Shown as a thin marker band';

  @override
  String get eventDuplicate => 'Duplicate';

  @override
  String get eventCommentEventGone =>
      'The event is no longer visible on the server.';

  @override
  String get ownCalendarNewEventsPeople => 'People for new events';

  @override
  String get ownCalendarNewEventsVisibility => 'Visibility of new events';

  @override
  String get ownCalendarNewEventsHint =>
      'A new event in this calendar starts like this. Existing events stay as they are.';

  @override
  String get calendarWeekForm => 'How the week is shown';

  @override
  String get calendarWeekHours => 'Hours';

  @override
  String get calendarWeekBlocks => 'Blocks';

  @override
  String get calendarWeekPeople => 'People';

  @override
  String get calendarWholeFamily => 'Whole family';

  @override
  String calendarWeekOfYear(String week) {
    return 'Week $week';
  }

  @override
  String calendarOpenDayOf(String date) {
    return 'Open day view for $date';
  }

  @override
  String calendarNewEventAt(String where) {
    return 'New event, $where';
  }

  @override
  String get calendarPrevDays => 'Previous days';

  @override
  String get calendarNextDays => 'Next days';

  @override
  String get caldavEdit => 'Edit CalDAV account';

  @override
  String get caldavEditAction => 'Edit';

  @override
  String get caldavPasswordKeepHint =>
      'Leave empty to keep the saved password.';

  @override
  String get caldavUpdated => 'Account updated';

  @override
  String get caldavPasswordRequired =>
      'Enter the password again for another server or username.';

  @override
  String get caldavAccountChanged =>
      'The account was just changed elsewhere. Please save again.';

  @override
  String get holidayExtraTitle => 'Additional regions';

  @override
  String get holidayExtraHint =>
      'Add more countries or regions, each with its own color. Both holiday switches above apply to all regions.';

  @override
  String get holidayExtraEmpty => 'No additional regions added.';

  @override
  String get holidayExtraAdd => 'Add region';

  @override
  String get holidayExtraAddTitle => 'Add holiday region';

  @override
  String get holidayExtraEditTitle => 'Edit holiday region';

  @override
  String holidayExtraRemove(String region) {
    return 'Remove $region';
  }

  @override
  String get holidayExtraDuplicate => 'This region is already added.';

  @override
  String holidayExtraLimit(int max) {
    return 'You can add at most $max additional regions.';
  }

  @override
  String get holidayExtraPrimaryRequired => 'Choose a country above first.';

  @override
  String get holidayExtraCountryNone => 'Choose a country';

  @override
  String get holidayCountryRequired => 'Please select a country first.';

  @override
  String get holidaySchoolRegionHint =>
      'Without a region, only school holidays that apply in the whole country appear. Choose your region above to see its holidays.';

  @override
  String get holidaySyncIncomplete =>
      'Saved. Not all holidays could be loaded. It will be tried again automatically later.';

  @override
  String calReauthNotice(String provider) {
    return '$provider: sign-in expired. Nothing syncs until it is reconnected.';
  }

  @override
  String get calReauthLater => 'Later';

  @override
  String categoryIconNamed(String name) {
    return 'Choose icon for $name';
  }

  @override
  String get categoryIconNew => 'Choose icon for the new entry';

  @override
  String get categoryIconSaved => 'Icon changed';

  @override
  String get taskStatsRange => 'Range';

  @override
  String taskStatsDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '$count day',
    );
    return '$_temp0';
  }

  @override
  String get taskStatsPerDay => 'Completed per day';

  @override
  String taskStatsMax(int count) {
    return 'Most: $count';
  }

  @override
  String get taskStatsNone => 'Nothing completed in these days.';

  @override
  String get taskStatsLoadError => 'Statistics could not be loaded';

  @override
  String get taskStatsFiltered =>
      'The three counts follow your task list filters, the chart does not.';

  @override
  String get taskRoutinesView => 'Routines';

  @override
  String get taskRoutineToggle => 'Routine';

  @override
  String get taskRoutineHint =>
      'Moves on instead of becoming overdue, and stays out of the calendar.';

  @override
  String get taskRoutineNeverDone => 'Not done yet';

  @override
  String taskRoutineLastDone(String date, String name) {
    return 'Last done: $date by $name';
  }

  @override
  String taskRoutineLastDoneOn(String date) {
    return 'Last done: $date';
  }

  @override
  String get taskRoutinesNow => 'Needs attention';

  @override
  String get taskRoutinesLater => 'Coming up';

  @override
  String get taskRoutinesEmpty => 'No routines yet';

  @override
  String get taskRoutinesEmptyHint =>
      'Turn a repeating task into a routine, or add a new one here.';

  @override
  String taskRoutineWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Waiting for $count days',
      one: 'Waiting for $count day',
    );
    return '$_temp0';
  }

  @override
  String taskRoutineInDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'In $count days',
      one: 'In $count day',
    );
    return '$_temp0';
  }

  @override
  String get taskTemplateSave => 'Save as template';

  @override
  String get taskTemplateName => 'Template name';

  @override
  String get taskTemplateSaved => 'Template saved.';

  @override
  String get taskTemplateSavedPrivate => 'Template saved. Only you can see it.';

  @override
  String get taskTemplateNew => 'New from template';

  @override
  String get taskTemplatesEmpty => 'No templates yet';

  @override
  String get taskTemplatesEmptyHint =>
      'Open a task and choose \"Save as template\".';

  @override
  String taskTemplateSteps(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sub-steps',
      one: '1 sub-step',
    );
    return '$_temp0';
  }

  @override
  String taskTemplateDeleteAsk(String name) {
    return 'Delete the template \"$name\"?';
  }

  @override
  String get taskTemplateGone => 'This template no longer exists.';

  @override
  String get taskTemplateTooLarge =>
      'This task is too large for a template: at most 100 sub-steps, each title at most 200 characters.';

  @override
  String get taskTemplateCreated => 'Task created.';

  @override
  String get pantryPurchased => 'Purchase date';

  @override
  String get pantryBoughtToday => 'Bought today';

  @override
  String get pantryBoughtYesterday => 'Bought yesterday';

  @override
  String pantryBoughtDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Bought $count days ago',
      one: 'Bought $count day ago',
    );
    return '$_temp0';
  }

  @override
  String get pantryEditProduct => 'Edit product';

  @override
  String get pantryProductEditHint =>
      'Name, unit and category apply to all batches of this product. A new unit keeps the amounts as they are.';

  @override
  String get pantryProductUpdated => 'Product updated.';

  @override
  String get pantryMergeProduct => 'Merge into another product';

  @override
  String pantryMergeTitle(String name) {
    return 'Merge $name';
  }

  @override
  String get pantryMergeTarget => 'Merge into';

  @override
  String pantryMergeHint(String name) {
    return 'The batches and recipe links of $name move to the chosen product, which keeps its name. $name is then removed. This cannot be undone.';
  }

  @override
  String get pantryMergeAction => 'Merge';

  @override
  String pantryMerged(String name, String target) {
    return '$name merged into $target.';
  }

  @override
  String pantryProductExistsMerge(String target, String name) {
    return '$target already exists in this unit. Merge $name into it?';
  }

  @override
  String pantryDeleteProductConfirm(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $name with its $count batches?',
      one: 'Delete $name with its batch?',
    );
    return '$_temp0';
  }

  @override
  String get pantryDeleteProductDetail =>
      'Its expiry reminders and recipe links go with it.';

  @override
  String pantryProductDeletedWithBatches(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$name deleted, with its $count batches.',
      one: '$name deleted, with its batch.',
    );
    return '$_temp0';
  }

  @override
  String get pantryErrorProductUnits =>
      'The two products have different units. Change the unit of one of them first.';

  @override
  String get pantryErrorBatchesChanged =>
      'The batches of this product changed in the meantime, so it was not deleted.';

  @override
  String get pantryErrorProductExists =>
      'Another product already has this name and unit.';

  @override
  String get pantrySimilarOnly =>
      'Nothing matches exactly. These names are similar.';

  @override
  String get pantryNewCategory => 'New category';

  @override
  String get pantryNewCategoryPrompt => 'New category (also used in Shopping)';

  @override
  String get pantryImportTarget => 'Pantry row';

  @override
  String get pantryImportTargetAuto => 'Automatic';

  @override
  String get pantryImportTargetAutoHint =>
      'Adds to the fitting row at that place, otherwise as a new row';

  @override
  String get pantryImportTargetNew => 'Create a new row';

  @override
  String get pantryImportTargetNewHint =>
      'Adds a separate stock row without merging';

  @override
  String get pantryImportTargetSearch => 'Search all stock rows';

  @override
  String get pantryImportTargetNone => 'No matching stock rows found.';

  @override
  String get pantryImportTargetOtherUnit => 'Different unit';

  @override
  String pantryImportTargetUnitError(String targetUnit, String entryUnit) {
    return 'The selected row uses $targetUnit, not $entryUnit. Change the unit or create a new row.';
  }

  @override
  String get pantryImportTargetGone =>
      'The chosen pantry row no longer exists. Choose another one.';

  @override
  String get pantryImportBestBefore => 'Best before (optional)';

  @override
  String get pantryImportSplit => 'Split';

  @override
  String get pantryImportSplitHint =>
      'Keep a part elsewhere or with another best-before date';

  @override
  String get pantryImportSplitRemove => 'Remove part';

  @override
  String get shoppingPlannedStoreLabel => 'Planned shop';

  @override
  String get shoppingShopFilterLabel => 'Filter by shop';

  @override
  String get shoppingShopFilterAll => 'All shops';

  @override
  String get shoppingShopFilterNone => 'No shop';

  @override
  String get shoppingGroupByLabel => 'Group items';

  @override
  String get shoppingGroupByAisle => 'By aisle';

  @override
  String get shoppingGroupByShop => 'By shop';

  @override
  String get shoppingNoItemsForShop => 'No items for this shop.';

  @override
  String get shoppingShowAllShops => 'Show all shops';

  @override
  String get shoppingUsualTitle => 'Usually at home';

  @override
  String get shoppingUsualHint =>
      'Ingredients you usually keep at home stay off the list by default. You can still check one for a single trip.';

  @override
  String get shoppingUsualPlaceholder => 'e.g. Salt';

  @override
  String get shoppingUsualEmpty => 'No ingredients marked yet.';

  @override
  String shoppingUsualRemove(String name) {
    return 'Remove $name';
  }

  @override
  String get shoppingUsuallyAtHome => 'At home';

  @override
  String get shoppingImportMealsChoose => 'Deselect what you do not need.';

  @override
  String get shoppingImportMealsNoneChosen => 'No ingredient selected.';

  @override
  String kitchenTransferUsualSkipped(int count) {
    return '$count left out (usually at home).';
  }

  @override
  String get kitchenTransferAllUsual =>
      'Nothing to add: what is left is usually at home.';

  @override
  String get recipePreparationHint => 'One step per line';

  @override
  String get recipeNutrition => 'Nutrition per portion';

  @override
  String get recipeNutritionHint =>
      'For one portion, as stated on the pack or by the source. Leave a field empty if you do not know; 0 means none.';

  @override
  String get recipeNutritionInvalid =>
      'Enter a number from 0 to 100000, or leave the field empty.';

  @override
  String get recipeAte => 'Log as eaten';

  @override
  String recipeAteTitle(String name) {
    return 'Log $name as eaten';
  }

  @override
  String get recipeAtePortions => 'Portions eaten';

  @override
  String get recipeAtePerson => 'For whom';

  @override
  String get recipeAteMe => 'You';

  @override
  String get recipeAtePeopleUnknown =>
      'Could not load who you can log for. This entry will be logged for you.';

  @override
  String get recipeAtePortionsInvalid => 'Enter from 0.01 to 99 portions.';

  @override
  String recipeAteDone(String name) {
    return '$name logged as eaten';
  }

  @override
  String get recipeAteNeedsServings =>
      'Edit the recipe and enter how many servings it makes first.';

  @override
  String recipeAteNeedsServingsSource(String provider) {
    return 'In $provider, first enter how many servings the recipe makes.';
  }

  @override
  String get recipeCookable => 'Can cook';

  @override
  String recipeCookableCount(int count) {
    return 'Can cook ($count)';
  }

  @override
  String recipeStockIn(int count) {
    return 'In stock: $count';
  }

  @override
  String recipeStockOut(int count) {
    return 'Out of stock: $count';
  }

  @override
  String recipeStockUnknown(int count) {
    return 'Stock unknown: $count';
  }

  @override
  String get recipeStockBadgeIn => 'In stock';

  @override
  String get recipeStockBadgeOut => 'Out of stock';

  @override
  String get recipeImportUrl => 'Import from URL';

  @override
  String get recipeImport => 'Import';

  @override
  String get recipeImportLoading => 'Loading recipe…';

  @override
  String get recipeImportDone =>
      'Recipe loaded. Review the details before saving.';

  @override
  String recipeImportDuplicate(String title) {
    return 'A recipe from this link already exists: \"$title\".';
  }

  @override
  String get recipeImportInvalidUrl =>
      'Enter a valid http:// or https:// address.';

  @override
  String get recipeImportBlocked =>
      'This address points to a private or blocked network and cannot be fetched.';

  @override
  String get recipeImportNoRecipe => 'No recipe found on this page.';

  @override
  String get recipeImportNotHtml => 'This page is not an HTML document.';

  @override
  String get recipeImportTooLarge => 'This page is too large to import.';

  @override
  String recipeImportHttpStatus(String status) {
    return 'The website answered with HTTP $status.';
  }

  @override
  String get recipeImportTimeout => 'The website took too long to respond.';

  @override
  String get recipeImportUnreachable => 'The website could not be reached.';

  @override
  String get recipeImportTooMany =>
      'Too many imports in a row. Wait a few minutes.';

  @override
  String get recipeImportOffline =>
      'No connection to the server. Without a network no recipe can be loaded.';

  @override
  String get recipeImportUnanswered => 'The server did not answer. Try again.';

  @override
  String get recipeImportReplaceTitle => 'Replace your entries?';

  @override
  String get recipeImportReplaceDetail =>
      'What you have already entered will be replaced by the recipe from the website.';

  @override
  String get recipeImportReplace => 'Replace';

  @override
  String get recipeImportTruncated =>
      'The page holds more than could be imported. Compare the ingredients and preparation with the original.';

  @override
  String get budgetSeriesEndsOn => 'End on (optional)';

  @override
  String get budgetSeriesEndTitle => 'End this series on...';

  @override
  String get budgetSeriesEndOnHint =>
      'The entry on that day stays and none is created after it. Later open entries are removed; confirmed ones and those booked before today stay. Leave empty for no end.';

  @override
  String get budgetSeriesEndNone => 'No end';

  @override
  String get budgetSeriesEndClear => 'Remove the end';

  @override
  String budgetSeriesUntil(String date) {
    return 'until $date';
  }

  @override
  String get budgetSeriesSaved => 'Series saved';

  @override
  String get budgetSeriesEndNotRunning =>
      'This series is already switched off. Nothing was changed.';

  @override
  String get budgetSeriesEndEarly =>
      'The end date can\'t be before the start date.';

  @override
  String budgetSeriesEndEarlyDay(String date) {
    return 'This series starts on $date. Choose that day or a later one.';
  }

  @override
  String get budgetSplitToggle => 'Split this expense';

  @override
  String get budgetSplitToggleHint =>
      'Also creates a split expense. Nothing is saved unless both can be. Everyone in the group sees the title, amount, date and category.';

  @override
  String get budgetSplitGroup => 'Group';

  @override
  String get budgetSplitFailed =>
      'The split could not be saved, so nothing was added.';

  @override
  String get budgetSplitNotMember =>
      'You, the payer or someone in the split is not a member of this group, so nothing was added. Choose another group or check its members.';

  @override
  String get budgetSplitArchived =>
      'This group is archived, so nothing was added. Choose another group.';

  @override
  String get budgetSplitAdded => 'Entry added and split';

  @override
  String get splitExportCsv => 'Share as CSV';

  @override
  String get splitExportJson => 'Share as JSON';

  @override
  String get splitExportFailed => 'The group could not be shared.';

  @override
  String get splitIncomeAdd => 'Add as income';

  @override
  String get splitIncomeTitle => 'Add settlement as budget income?';

  @override
  String splitIncomeHint(String payer, String payee, String amount) {
    return '$payer to $payee, $amount. Confirm to add this as income in Budget, or skip to keep both ledgers separate.';
  }

  @override
  String splitIncomeEntryTitle(String payer) {
    return 'Settlement from $payer';
  }

  @override
  String splitIncomeLoadFailed(String action, String section) {
    return 'Payment saved. The step \"$action\" could not be loaded; you will find it under \"$section\".';
  }

  @override
  String get splitIncomeOwner => 'Owner';

  @override
  String splitIncomeCurrency(String currency) {
    return 'This income is booked in a different currency than $currency. Adjust the amount if needed.';
  }

  @override
  String get splitIncomeLinked => 'In Budget';

  @override
  String get splitIncomeLinkedEdited => 'In Budget (edited)';

  @override
  String splitIncomeEditedWarning(String title, String amount, String date) {
    return 'The linked Budget income “$title” ($amount, $date) was edited after it was created.';
  }

  @override
  String splitIncomeRemove(String title, String amount, String date) {
    return 'Also remove the linked Budget income “$title” ($amount, $date)';
  }

  @override
  String splitIncomeRemoveEdited(String title, String amount, String date) {
    return 'Remove the edited Budget income “$title” ($amount, $date) anyway';
  }

  @override
  String splitIncomeKept(String title, String amount, String date) {
    return 'The linked Budget income “$title” ($amount, $date) stays as it is, because you may not delete it.';
  }

  @override
  String get splitIncomeAdded => 'Added to the budget as income.';

  @override
  String get splitIncomeExists =>
      'This payment is already in the budget as income.';

  @override
  String get splitIncomeReversed => 'This payment has been reversed.';

  @override
  String get splitIncomeEdited =>
      'The income was changed in the meantime. The payment is not reversed yet, check the income and try again.';

  @override
  String get splitIncomeTied =>
      'The income now belongs to a transfer or a loan payment and cannot be removed here. The payment is not reversed yet.';

  @override
  String get splitRecurringReasonFormerMember =>
      'The payer or a participant is a former member.';

  @override
  String get budgetSubscriptionAutoRenew => 'Renews automatically';

  @override
  String get budgetSubscriptionAutoRenewHint =>
      'Each payment is booked on its due day.';

  @override
  String get budgetSubscriptionAutoRenewHintUnbooked =>
      'The payment date moves on by itself on the due day.';

  @override
  String get budgetSubscriptionBookExpense => 'Book as expense';

  @override
  String get budgetSubscriptionBookExpenseHint =>
      'Each payment appears as an expense in the budget.';

  @override
  String get budgetSubscriptionNotBooked => 'Not booked as expense';

  @override
  String get budgetSubscriptionRunning => 'Active';

  @override
  String get budgetSubscriptionRunningHint =>
      'Counts in the monthly cost and the forecast. Switch off to pause.';

  @override
  String get budgetSubscriptionNoExchangeRate =>
      'No exchange rate is known for the account\'s currency. Choose another account on the subscription, or none.';

  @override
  String get budgetSubscriptionHistorySwitch => 'Add earlier payments';

  @override
  String get budgetSubscriptionHistorySwitchHint =>
      'After saving, choose a period and check each payment before it is added.';

  @override
  String get budgetSubscriptionHistoryTitle => 'Earlier payments';

  @override
  String budgetSubscriptionHistoryIntro(String name) {
    return 'Payments of $name that were due before you entered it. Nothing is added until you confirm.';
  }

  @override
  String get budgetSubscriptionHistoryFrom => 'From';

  @override
  String get budgetSubscriptionHistoryTo => 'Until';

  @override
  String budgetSubscriptionHistoryPrice(String currency) {
    return 'Price per payment ($currency)';
  }

  @override
  String get budgetSubscriptionHistoryPriceHint =>
      'If the price changed, add one period for each price.';

  @override
  String get budgetSubscriptionHistoryPriceMissing => 'Enter the price.';

  @override
  String budgetSubscriptionHistoryDateInvalid(String date) {
    return 'Choose a date up to $date.';
  }

  @override
  String get budgetSubscriptionHistoryShow => 'Show payments';

  @override
  String budgetSubscriptionHistoryStatusLabel(String date) {
    return 'Status of the payment on $date';
  }

  @override
  String get budgetSubscriptionHistoryPaid => 'Paid';

  @override
  String get budgetSubscriptionHistoryPending => 'Not paid yet';

  @override
  String get budgetSubscriptionHistorySkip => 'Leave out';

  @override
  String get budgetSubscriptionHistoryExisting => 'Already recorded';

  @override
  String get budgetSubscriptionHistorySimilar =>
      'A matching entry is already on or near this day.';

  @override
  String get budgetSubscriptionHistoryCounted =>
      'Already counted, but not booked.';

  @override
  String budgetSubscriptionHistoryConverted(String from, String to) {
    return 'Converted from $from to $to at today\'s rate, not the rate of each day.';
  }

  @override
  String get budgetSubscriptionHistoryArchived =>
      'The account is archived: the entries are added without an account.';

  @override
  String get budgetSubscriptionHistoryBalance =>
      'Paid payments lower the balance of the account. If its starting balance already takes them into account, adjust it afterwards.';

  @override
  String budgetSubscriptionHistoryCompletes(String date) {
    return 'This completes the subscription: the payment on $date is no longer expected.';
  }

  @override
  String budgetSubscriptionHistoryEmpty(String date) {
    return 'No payment is due in this period. Payments from $date on are marked as renewed.';
  }

  @override
  String get budgetSubscriptionHistoryErrorRange =>
      'The period must start in 1900 or later and not after it ends.';

  @override
  String get budgetSubscriptionHistoryErrorNotPast =>
      'Only payments before today can be added.';

  @override
  String get budgetSubscriptionHistoryErrorTooLong =>
      'This period holds too many payments. Choose a shorter one.';

  @override
  String get budgetSubscriptionHistoryErrorTooMany =>
      'That is more payments than the subscription has left.';

  @override
  String get budgetSubscriptionHistoryErrorChanged =>
      'The subscription changed meanwhile. Check the payments again.';

  @override
  String get budgetSubscriptionHistoryErrorNotBooked =>
      'This subscription is not booked as an expense.';

  @override
  String budgetSubscriptionHistoryAdd(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count payments',
      one: 'Add $count payment',
    );
    return '$_temp0';
  }

  @override
  String budgetSubscriptionHistoryAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count payments added.',
      one: '$count payment added.',
    );
    return '$_temp0';
  }

  @override
  String budgetSubscriptionHistoryRemaining(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count payments left until the subscription ends.',
      one: '$count payment left until the subscription ends.',
    );
    return '$_temp0';
  }

  @override
  String get budgetImportTitle => 'Import CSV';

  @override
  String get budgetImportIntro =>
      'Bring in the CSV file your bank exports. Nothing is saved before you have seen the preview.';

  @override
  String get budgetImportFile => 'CSV file';

  @override
  String get budgetImportSubmit => 'Import';

  @override
  String get budgetImportDescription => 'Description';

  @override
  String get budgetImportDateFormat => 'Date format';

  @override
  String get budgetImportDecimal => 'Number format';

  @override
  String get budgetImportIdentity => 'Recognise duplicates by';

  @override
  String get budgetImportDateIso => 'Year-month-day (2026-12-31)';

  @override
  String get budgetImportDateDmy => 'Day first (31.12.2026)';

  @override
  String get budgetImportDateMdy => 'Month first (12/31/2026)';

  @override
  String get budgetImportAmountSigned => 'Amount (with + or - sign)';

  @override
  String get budgetImportDebit => 'Money out (debit)';

  @override
  String get budgetImportCredit => 'Money in (credit)';

  @override
  String get budgetImportSeparator => 'Column separator';

  @override
  String get budgetImportTab => 'Tab';

  @override
  String get budgetImportRecognised =>
      'This file format is recognised. Check the preview, then import.';

  @override
  String get budgetImportOwnExport =>
      'This is an export from Yuvomi, but not a backup. Entries typed by hand are added a second time.';

  @override
  String budgetImportSign(String column) {
    return 'Usual sign - $column';
  }

  @override
  String get budgetImportSignHint =>
      'How a normal entry is written in this column. The other sign counts as a refund or reversal.';

  @override
  String get budgetImportMappingSave => 'Save mapping as file';

  @override
  String get budgetImportMappingLoad => 'Load mapping file';

  @override
  String get budgetImportMappingInvalid => 'This is not a mapping file.';

  @override
  String get budgetImportMappingOtherFormat =>
      'This mapping belongs to a file with other columns.';

  @override
  String budgetImportMissing(String fields) {
    return 'Still to choose: $fields';
  }

  @override
  String get budgetImportPreview => 'Preview';

  @override
  String budgetImportPreviewCount(String ready, String failed) {
    return 'Ready to import: $ready, with errors: $failed';
  }

  @override
  String budgetImportResult(
    int total,
    String imported,
    String skipped,
    String failed,
  ) {
    return 'Records to import: $total; imported: $imported; skipped: $skipped; errors: $failed';
  }

  @override
  String budgetImportLogLine(String line, String reason) {
    return 'Line $line: $reason';
  }

  @override
  String get budgetImportReasonAbove => 'stands above the header row';

  @override
  String get budgetImportReasonColumns => 'wrong number of columns';

  @override
  String get budgetImportReasonDate => 'the date cannot be read';

  @override
  String get budgetImportReasonAmount => 'the amount cannot be read';

  @override
  String get budgetImportReasonTitle => 'the description is empty';

  @override
  String get budgetImportReasonCategory => 'unknown category';

  @override
  String get budgetImportReasonCurrency =>
      'different currency than the chosen account or the budget';

  @override
  String get budgetImportReasonDuplicate => 'already imported';

  @override
  String budgetImportTooLarge(String max) {
    return 'The file is too large. One import takes at most $max rows and 1 MB.';
  }

  @override
  String get budgetImportRequestTooLarge =>
      'The texts in this file are too long together for one import. Split the file and import the parts one by one.';

  @override
  String get budgetImportNoRows => 'No rows were found in this file.';

  @override
  String get budgetImportChooseFile => 'Choose a file first.';

  @override
  String get budgetImportNothing => 'No row can be imported.';

  @override
  String get budgetImportChoose => 'Please choose';

  @override
  String get budgetImportColumns => 'Map the columns';

  @override
  String get dailySummaryTitle => 'Daily summary';

  @override
  String get dailySummarySwitch => 'Send a daily summary';

  @override
  String get dailySummaryTime => 'Time';

  @override
  String get dailySummaryHint =>
      'Once a day, your events and the tasks due today. Nothing comes on an empty day. It counts for your account: this device shows it while “Reminders on this device” is on, and so do browsers with push and your own channels. The text can appear on the lock screen.';

  @override
  String get dailySummaryChannelDescription =>
      'Once a day, your events and the tasks due';

  @override
  String dailySummaryTasks(String titles) {
    return 'Tasks: $titles';
  }

  @override
  String get membersReactivate => 'Reactivate';

  @override
  String membersReactivateTitle(String name) {
    return 'Reactivate $name?';
  }

  @override
  String membersReactivateDetail(String name) {
    return '$name can sign in again as a regular member with the existing password, authenticator app or SSO link. Passkeys set up earlier work again right away. You can set a new password afterwards under Edit if needed. Sessions, API tokens, feed addresses, recovery codes, push subscriptions, personal notification channels, unsent reminders, open invitations, personal DMS tokens, outgoing care grants and paused pocket-money plans are not restored automatically.';
  }

  @override
  String membersReactivated(String name) {
    return '$name reactivated.';
  }

  @override
  String get membersAlreadyActive => 'This account is already active.';

  @override
  String get membersFormerHint =>
      'This account is deactivated. What it created is kept.';

  @override
  String get membersLayoutReset => 'Reset layout';

  @override
  String membersLayoutResetTitle(String name) {
    return 'Reset $name\'s layout?';
  }

  @override
  String membersLayoutResetDetail(String name) {
    return 'The personal overview arrangement for $name is deleted so they follow the household default again, including later changes to it. Their menu order, mobile shortcuts, and hidden modules return to standard. Access permissions are not changed.';
  }

  @override
  String membersLayoutResetDone(String name) {
    return '$name\'s layout has been reset.';
  }

  @override
  String get feedEndReaderDetail =>
      'The link stops delivering anything immediately. You have read-only access, so you cannot turn it back on yourself.';

  @override
  String get contactsFamilyNameFirst => 'Show the last name of contacts first';

  @override
  String get contactsFamilyNameFirstHint =>
      'Applies to everyone in the household, wherever a contact is shown. Stored names, the export and CardDAV stay as they are.';

  @override
  String budgetMissingRate(String amounts) {
    return 'Not included because an exchange rate is missing: $amounts';
  }

  @override
  String todayDosesOf(String name, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count doses open',
      one: '1 dose open',
    );
    return '$name: $_temp0';
  }

  @override
  String todayDoseOfAt(String medication, String time) {
    return '$medication · $time';
  }

  @override
  String todayDoseOfOverdue(String medication, String time) {
    return '$medication · overdue since $time';
  }

  @override
  String rewardNoticeWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requests are waiting for your decision.',
      one: 'A request is waiting for your decision.',
    );
    return '$_temp0';
  }

  @override
  String get rewardNoticeApproved => 'Your reward was approved.';

  @override
  String get rewardNoticeRejected => 'Your reward was rejected.';

  @override
  String get rewardNoticeWithdrawalApproved => 'Your withdrawal was approved.';

  @override
  String get rewardNoticeWithdrawalRejected => 'Your withdrawal was rejected.';

  @override
  String get rewardNoticeDepositApproved => 'Your deposit was approved.';

  @override
  String get rewardNoticeDepositRejected => 'Your deposit was rejected.';

  @override
  String get quickAddEventHint =>
      'Tip: e.g. \"Dentist Tuesday at four\" pre-fills date and time.';

  @override
  String get quickAddTaskHint =>
      'Tip: e.g. \"Pay taxes tomorrow at 9\" pre-fills due date and time.';

  @override
  String get quickAddApply => 'Apply';

  @override
  String get quickAddApplied => 'Fields filled – review before saving.';

  @override
  String quickAddAmount(String name, String quantity) {
    return '$name, $quantity';
  }

  @override
  String get quickAddAsTyped => 'Do not split, keep as typed';

  @override
  String get copyAddress => 'Copy address';

  @override
  String get addressCopied => 'Address copied';

  @override
  String copyAddressNamed(String address) {
    return 'Copy address $address';
  }

  @override
  String get screensaverIdleNever => 'Never';

  @override
  String get screensaverNightOnlyLabel => 'Start only during the night hours';

  @override
  String get screensaverNightOnlyHint =>
      'Outside the night hours the screensaver does not start by itself. You can still start it by hand. Applies to this device only.';

  @override
  String get largeTextLabel => 'Larger text';

  @override
  String get largeTextHint =>
      'Only for you, on every device where you are signed in.';

  @override
  String get eventEndWithoutTime => 'No time';

  @override
  String get eventIcsSource =>
      'From a subscribed calendar that is read-only. Changes made here stay in Yuvomi.';

  @override
  String get eventIcsEdited => 'This event was changed in Yuvomi.';

  @override
  String get searchScheduleAlias => 'School timetable';

  @override
  String get remMapReleased =>
      'Mapping updated. The existing entries stay here but no longer sync.';

  @override
  String get caldavLastFailed => 'Last run had errors';

  @override
  String get remStateUnknown => 'Unknown';

  @override
  String get remStateUnread => 'Could not load how the last sync ended.';

  @override
  String get remSyncFailed => 'Reminder sync failed';

  @override
  String get caldavRunFailed => 'CalDAV sync failed';

  @override
  String get caldavRemoteAuth =>
      'The server rejected the sign-in. Check the username and password.';

  @override
  String caldavRemoteStatus(String status) {
    return 'The server answered with status $status.';
  }

  @override
  String get caldavRemoteUnreachable =>
      'The server cannot be reached. Check the address and whether the server is running.';

  @override
  String get caldavRemoteRedirect =>
      'The server points to an unencrypted address (http). Yuvomi does not follow it, because the server is entered with https.';

  @override
  String get caldavRemoteFailed => 'The request to the server failed.';

  @override
  String get caldavCalendarUnreadable =>
      'One calendar or list could not be read. The rest of the account synced normally.';

  @override
  String get caldavNothingListed =>
      'The server listed no calendars or lists, although some are selected. Nothing was synced.';

  @override
  String todaySplitOwe(String name) {
    return 'You owe $name';
  }

  @override
  String todaySplitOwed(String name) {
    return '$name owes you';
  }

  @override
  String budgetPlanTargetOf(String amount) {
    return 'of $amount';
  }

  @override
  String budgetPlanTargetSr(String amount, String percent) {
    return 'Target $amount, $percent used';
  }

  @override
  String membersOpenTasks(int number) {
    return 'Open tasks still assigned: $number.';
  }

  @override
  String get splitMemberNoContacts =>
      'Your account may not read the contacts, so it cannot add anyone from them.';

  @override
  String get recipeIngredientQuantityExample => 'e.g. 500 g';

  @override
  String recipeRemoveIngredientNamed(String name) {
    return 'Remove $name';
  }

  @override
  String pantryStepDropped(String name) {
    return 'Your change to “$name” wasn’t confirmed. Please check the stock.';
  }

  @override
  String pantryStepUnclear(String name) {
    return 'It isn’t clear whether your change to “$name” was applied. Please check the stock.';
  }

  @override
  String get smtpTestGreeting =>
      'The server was reached but sent no greeting. Check that the port matches the encryption.';

  @override
  String smtpTestStalled(String step) {
    return 'The server was reached, but at the $step step it stopped replying or closed the connection.';
  }
}
