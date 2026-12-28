import '../api/api_exception.dart';

/// Why a change to a note did not go through.
enum NoteFailure {
  /// No connection came about. Nothing was sent.
  offline,

  /// The request was sent and no answer came back.
  unanswered,

  /// The server cannot right now.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read notes, not write them.
  readOnly,

  /// The account may not read notes at all, or not any more.
  noAccess,

  /// The note is somebody else's and the account may only change its own.
  notOwner,

  /// The note is locked for everybody but who wrote it.
  locked,

  /// The note is deleted, or private now.
  gone,

  /// The text is no longer what the device holds.
  changed,

  /// The server does not take the text or the title as they are.
  invalid,

  /// A category with this name is there already, among those of the
  /// household or among the personal ones.
  nameTaken,

  /// The category is deleted.
  categoryGone,

  /// One of the categories chosen for a note is deleted.
  categoryMissing,

  /// The account may not manage the categories of the household.
  householdRefused,

  /// Refused for a reason the app does not know.
  refused,
}

NoteFailure noteFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? NoteFailure.unanswered
          : NoteFailure.offline;
    case ApiErrorKind.protocol:
      return NoteFailure.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      return NoteFailure.temporary;
    case ApiErrorKind.unauthorized:
      return NoteFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => NoteFailure.readOnly,
        'module_access_denied' => NoteFailure.noAccess,
        'not_owner' => NoteFailure.notOwner,
        'note_locked' => NoteFailure.locked,
        _ => NoteFailure.refused,
      };
    case ApiErrorKind.notFound:
      return error.reason == 'notes_category_not_found'
          ? NoteFailure.categoryGone
          : NoteFailure.gone;
    case ApiErrorKind.rejected:
      if (error.reason == 'category_exists') return NoteFailure.nameTaken;
      if (error.reason == 'notes_selected_category_not_found') {
        return NoteFailure.categoryMissing;
      }
      if (const {
        'stale',
        'out_of_range',
        'not_a_checklist_line',
      }.contains(error.reason)) {
        return NoteFailure.changed;
      }
      return error.statusCode == 400
          ? NoteFailure.invalid
          : NoteFailure.refused;
  }
}

/// Why a change to a category did not go through. The routes of the
/// categories refuse an account that may not manage those of the household
/// with 403 and no reason.
NoteFailure noteCategoryFailureOf(ApiException error) =>
    error.kind == ApiErrorKind.forbidden && error.reason == null
    ? NoteFailure.householdRefused
    : noteFailureOf(error);
