import '../api/api_exception.dart';

/// Why a request for pocket money, or taking one back, did not go through.
enum MoneyFailure {
  /// No connection came about. Nothing was sent.
  offline,

  /// The request was sent and no answer came back, or an earlier try with
  /// the same key is still at work. Whether it took effect is not known.
  unanswered,

  /// The server cannot right now, or too many requests came.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read the rewards, not write them.
  readOnly,

  /// The account may not read the rewards at all, or not any more.
  noAccess,

  /// The balance does not cover the withdrawal.
  insufficientFunds,

  /// The server keeps no account for the person, or not any more.
  noAccount,

  /// The server does not take the amount as it is.
  invalid,

  /// Somebody decided the request before it could be taken back.
  alreadyDecided,

  /// The server does not know the request any more.
  gone,

  /// Refused for a reason the app does not know.
  refused,

  /// Taking one's withdrawal back: more than ten minutes went by.
  undoExpired,
}

MoneyFailure moneyFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? MoneyFailure.unanswered
          : MoneyFailure.offline;
    case ApiErrorKind.protocol:
      return MoneyFailure.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      return MoneyFailure.temporary;
    case ApiErrorKind.unauthorized:
      return MoneyFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => MoneyFailure.readOnly,
        'module_access_denied' => MoneyFailure.noAccess,
        _ => MoneyFailure.refused,
      };
    case ApiErrorKind.notFound || ApiErrorKind.rejected:
      return switch (error.reason) {
        'insufficient_funds' => MoneyFailure.insufficientFunds,
        'no_money_account' => MoneyFailure.noAccount,
        'rewards_redemption_decided' => MoneyFailure.alreadyDecided,
        'rewards_redemption_not_found' => MoneyFailure.gone,
        'rewards_reopen_expired' => MoneyFailure.undoExpired,
        'idempotency_in_progress' => MoneyFailure.unanswered,
        'idempotency_key_reused' => MoneyFailure.refused,
        'validation' || 'currency_mismatch' => MoneyFailure.invalid,
        // The refusals of an amount come as 400 without a reason.
        null when error.statusCode == 400 => MoneyFailure.invalid,
        _ => MoneyFailure.refused,
      };
  }
}

/// Whether the same request may be sent again as it is: nothing about it
/// was refused.
bool moneyMayTryAgain(MoneyFailure failure) => const {
  MoneyFailure.offline,
  MoneyFailure.unanswered,
  MoneyFailure.temporary,
}.contains(failure);
