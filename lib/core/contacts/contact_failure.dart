import '../api/api_exception.dart';

/// Why a change to a contact or to a category did not go through.
enum ContactFailureKind {
  /// No connection came about. Nothing was sent.
  offline,

  /// The request was sent and no answer came back.
  unanswered,

  /// The server cannot right now.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read contacts, not write them.
  readOnly,

  /// The account may not read contacts at all, or not any more.
  noAccess,

  /// The contact is deleted.
  gone,

  /// The category that was to be changed is deleted.
  categoryGone,

  /// The category chosen for the contact is deleted.
  categoryMissing,

  /// The contact belongs to a member of the household and stays.
  memberContact,

  /// The e-mail addresses of a member are not the device's to change.
  emailProtected,

  /// Another category has that name.
  nameTaken,

  /// Contacts still stand in the category.
  inUse,

  /// The household keeps at least one category.
  lastCategory,

  /// The server does not take what was entered.
  invalid,

  /// Refused for a reason the app does not know.
  refused,
}

class ContactFailure {
  const ContactFailure(this.kind, {this.count});

  final ContactFailureKind kind;

  /// With [ContactFailureKind.inUse]: how many contacts stand in the
  /// category, where the server says.
  final int? count;

  @override
  bool operator ==(Object other) =>
      other is ContactFailure && other.kind == kind && other.count == count;

  @override
  int get hashCode => Object.hash(kind, count);

  @override
  String toString() => 'ContactFailure(${kind.name}, $count)';
}

/// The reason of the server for a key that was sent before with another
/// body.
const keyReusedReason = 'idempotency_key_reused';

ContactFailure contactFailureOf(ApiException error) {
  ContactFailure of(ContactFailureKind kind) => ContactFailure(kind);
  switch (error.kind) {
    case ApiErrorKind.network:
      return of(
        error.maybeDelivered
            ? ContactFailureKind.unanswered
            : ContactFailureKind.offline,
      );
    case ApiErrorKind.protocol:
      return of(ContactFailureKind.unanswered);
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      return of(ContactFailureKind.temporary);
    case ApiErrorKind.unauthorized:
      return of(ContactFailureKind.signedOut);
    case ApiErrorKind.forbidden:
      return of(switch (error.reason) {
        'module_read_only' => ContactFailureKind.readOnly,
        'module_access_denied' => ContactFailureKind.noAccess,
        'family_member_contact' => ContactFailureKind.memberContact,
        'contact_email_protected' => ContactFailureKind.emailProtected,
        _ => ContactFailureKind.refused,
      });
    case ApiErrorKind.notFound:
      return of(
        error.reason == 'contacts_category_not_found'
            ? ContactFailureKind.categoryGone
            : ContactFailureKind.gone,
      );
    case ApiErrorKind.rejected:
      return switch (error.reason) {
        'contacts_selected_category_not_found' => of(
          ContactFailureKind.categoryMissing,
        ),
        'category_exists' => of(ContactFailureKind.nameTaken),
        'category_in_use' => ContactFailure(
          ContactFailureKind.inUse,
          count: error.count,
        ),
        'category_last' => of(ContactFailureKind.lastCategory),
        _ => of(
          error.statusCode == 400
              ? ContactFailureKind.invalid
              : ContactFailureKind.refused,
        ),
      };
  }
}
