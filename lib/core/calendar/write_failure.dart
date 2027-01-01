import '../api/api_exception.dart';

// Why a change to an appointment did not go through. The server names many
// cases; the app knows a few things to do about them, and this sorts the
// one into the other.

enum WriteFailure {
  /// No connection came about. Nothing was sent; the form keeps what was
  /// entered and the person tries again.
  offline,

  /// The request was sent and no answer came back. Whether it took effect
  /// is not known.
  unanswered,

  /// The server answered that it cannot right now.
  temporary,

  /// Too many requests in a short time.
  rateLimited,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read the calendar, not write it.
  readOnly,

  /// The account may only change what it created or is assigned to.
  notOwner,

  /// The account may not read the calendar at all, or not any more.
  noAccess,

  /// The server refuses the account this for a reason the app does not
  /// know.
  forbidden,

  /// The appointment or its series is no longer there.
  gone,

  /// The occurrence the device asked about is no longer one of the series:
  /// somebody changed the series in the meantime.
  stale,

  /// The change would cut changed occurrences loose from their series, and
  /// the server asks whether that is meant.
  needsConfirmation,

  /// The end lies before the start.
  endBeforeStart,

  /// The repetition comes to no occurrence, or ends before it starts.
  repeatEmpty,

  /// The calendar that was chosen no longer exists.
  calendarGone,

  /// Adding an attachment needs the right to write documents.
  attachmentUploadRefused,

  /// The attachment is filed as a document the account may not see, or the
  /// account may not read documents.
  attachmentChangeRefused,

  /// The attachment is larger than the server takes.
  attachmentTooLarge,

  /// The chosen file could not be read on the device; nothing was sent.
  attachmentUnreadable,

  /// The series changed in every round while the copies of an attachment
  /// were uploaded. Nothing is saved; saving again helps.
  seriesChanged,

  /// The appointment is a changed occurrence of a series in a synced
  /// calendar. There it is part of the series, so the server deletes it with
  /// the series only. Nothing was deleted.
  foreignOccurrence,

  /// The storage of the documents was changed while an attachment was
  /// uploaded. Nothing is saved; saving again helps.
  storageChanged,

  /// The server did not take what was entered, for any other reason.
  refused,
}

const _staleReasons = {
  'invalid_recurrence_id',
  'malformed_recurrence_id',
  'ambiguous_recurrence_id',
  'calendar_occurrence_route_required',
};

const _emptyRepeatReasons = {
  'calendar_series_ends_before_start',
  'calendar_series_no_occurrence',
  'empty_successor_series',
};

WriteFailure writeFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? WriteFailure.unanswered
          : WriteFailure.offline;
    case ApiErrorKind.server || ApiErrorKind.protocol:
      return WriteFailure.temporary;
    case ApiErrorKind.rateLimited:
      return WriteFailure.rateLimited;
    case ApiErrorKind.unauthorized:
      return WriteFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => WriteFailure.readOnly,
        'not_owner' => WriteFailure.notOwner,
        'module_access_denied' => WriteFailure.noAccess,
        'ATTACHMENT_UPLOAD_REFUSED' => WriteFailure.attachmentUploadRefused,
        'ATTACHMENT_CHANGE_REFUSED' => WriteFailure.attachmentChangeRefused,
        _ => WriteFailure.forbidden,
      };
    case ApiErrorKind.notFound:
      return WriteFailure.gone;
    case ApiErrorKind.rejected:
      if (error.statusCode == 413) return WriteFailure.attachmentTooLarge;
      if (error.conflict == 'calendar_override_orphans') {
        return WriteFailure.needsConfirmation;
      }
      if (error.storageCode == storageConfigChanged) {
        return WriteFailure.storageChanged;
      }
      final reason = error.reason;
      if (reason == 'calendar_series_changed') {
        return WriteFailure.seriesChanged;
      }
      if (reason == 'calendar_end_before_start') {
        return WriteFailure.endBeforeStart;
      }
      if (_staleReasons.contains(reason)) return WriteFailure.stale;
      if (_emptyRepeatReasons.contains(reason)) return WriteFailure.repeatEmpty;
      if (reason == 'calendar_foreign_series_occurrence') {
        return WriteFailure.foreignOccurrence;
      }
      if (reason == 'calendar_selected_calendar_not_found') {
        return WriteFailure.calendarGone;
      }
      return WriteFailure.refused;
  }
}

/// Whether the account's rights on the device are out of date and have to
/// be read again.
bool rightsAreStale(WriteFailure failure) => const {
  WriteFailure.readOnly,
  WriteFailure.notOwner,
  WriteFailure.noAccess,
  WriteFailure.forbidden,
  WriteFailure.attachmentUploadRefused,
}.contains(failure);

/// Whether the device holds something the server no longer has, so that the
/// appointments have to be read again and the form has nothing left to
/// offer.
bool stateIsStale(WriteFailure failure) =>
    failure == WriteFailure.gone || failure == WriteFailure.stale;
