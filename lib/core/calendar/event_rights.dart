import '../auth/session.dart';
import '../db/database.dart';
import 'event_draft.dart';

// Whether the app offers to change and to delete an appointment. The page
// of an appointment decides this from what the device holds, so that it
// offers nothing without a connection that leads nowhere with one. The
// server stays the one that decides.

/// Why an appointment is not the app's to change.
enum EventLock {
  /// A birthday or a name day. It comes from the birthdays of the household
  /// and is changed there.
  birthday,

  /// The account may read the calendar, not write it.
  readOnly,

  /// The account may only change what it created or is assigned to, and
  /// this is neither.
  notOwner,
}

/// Whether [session]'s account can set [row] back to what its feed says:
/// an appointment of a subscription the account set up (its events count as
/// created by whoever did), changed in Yuvomi. From a device nobody counts
/// as an admin.
bool canResetEvent(CalendarEventRow row, Session? session) =>
    row.externalSource == 'ics' &&
    row.userModified == true &&
    eventLock(row, session) == null &&
    row.createdBy == session?.account.user.id;

/// `null` when [session]'s account can change and delete [row] in the app;
/// otherwise the reason why not. What is true of the appointment itself
/// comes first, because it tells a person where else to go.
EventLock? eventLock(CalendarEventRow row, Session? session) {
  if (row.birthdayName != null || row.birthdayKind != null) {
    return EventLock.birthday;
  }
  if (session == null || !session.canWrite('calendar')) {
    return EventLock.readOnly;
  }
  if (!session.mayEditOthers('calendar')) {
    final me = session.account.user.id;
    if (row.createdBy != me && !assigneeIdsOf(row).contains(me)) {
      return EventLock.notOwner;
    }
  }
  return null;
}

/// Where a series comes from that can only be changed as a whole.
enum SeriesOrigin {
  /// One of Yuvomi's own, for which the server offers no changed
  /// occurrences (one with a sync target before it was written there, a
  /// generated one). The web app may still take it apart.
  own,

  /// From a connected calendar (CalDAV, Google, Apple, Outlook), or an own
  /// one written into it: a changed occurrence would come back with the
  /// next sync.
  connected,

  /// From a subscription, where Yuvomi can delete nothing for good.
  subscribed,
}

/// `null` where [row] is no series or the server lets single occurrences
/// of it be changed; otherwise where the series comes from, by what the
/// device holds of it. Saving and deleting then reach every occurrence, as
/// in the web app (`requiresWholeSeriesConfirmation`,
/// `isExternalRecurringSeries`).
SeriesOrigin? wholeSeriesOnly(CalendarEventRow row) {
  if (row.recurrenceRule == null || row.canOverrideOccurrence == true) {
    return null;
  }
  return switch (row.externalSource) {
    'local' => SeriesOrigin.own,
    'ics' => SeriesOrigin.subscribed,
    _ => SeriesOrigin.connected,
  };
}
