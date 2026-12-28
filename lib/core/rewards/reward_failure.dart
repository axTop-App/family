import '../api/api_exception.dart';

// Why redeeming a reward or taking a request back did not go through. The
// server names the case; the app knows a few things to do about each, and
// this sorts the one into the other. It stands next to `writeFailureOf` of
// the calendar and shares nothing with it but the exception.

enum RewardFailure {
  /// No connection came about. Nothing was sent and nothing changed.
  offline,

  /// The request was sent and no answer came back, or the server says an
  /// earlier try with the same key is still at work. Whether it took effect
  /// is not known.
  unanswered,

  /// The server answered that it cannot right now.
  temporary,

  /// Too many requests in a short time.
  rateLimited,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read the rewards, not write them.
  readOnly,

  /// The account may not read the rewards at all, or not any more.
  noAccess,

  /// The server refuses the account this for a reason the app does not
  /// know.
  forbidden,

  /// The points are not enough, or not any more.
  tooFewPoints,

  /// No unit of the reward is left.
  soldOut,

  /// The reward is deleted or switched off.
  rewardGone,

  /// The account does not take part in the rewards, or not any more.
  notParticipating,

  /// Somebody decided the request before it could be taken back.
  alreadyDecided,

  /// The server does not know the request any more.
  requestGone,

  /// Taking one's withdrawal back: more than ten minutes went by.
  undoExpired,

  /// The server did not take the request, for any other reason.
  refused,
}

RewardFailure rewardFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? RewardFailure.unanswered
          : RewardFailure.offline;
    case ApiErrorKind.protocol:
      // An answer came that cannot be read: what the request did is open.
      return RewardFailure.unanswered;
    case ApiErrorKind.server:
      return RewardFailure.temporary;
    case ApiErrorKind.rateLimited:
      return RewardFailure.rateLimited;
    case ApiErrorKind.unauthorized:
      return RewardFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => RewardFailure.readOnly,
        'module_access_denied' => RewardFailure.noAccess,
        _ => RewardFailure.forbidden,
      };
    case ApiErrorKind.notFound || ApiErrorKind.rejected:
      return switch (error.reason) {
        // `insufficient_points` comes when taking a withdrawal back.
        'rewards_insufficient_points' ||
        'insufficient_points' => RewardFailure.tooFewPoints,
        'rewards_reopen_expired' => RewardFailure.undoExpired,
        'out_of_stock' => RewardFailure.soldOut,
        'rewards_reward_not_found' => RewardFailure.rewardGone,
        'rewards_not_participating' => RewardFailure.notParticipating,
        'rewards_redemption_decided' => RewardFailure.alreadyDecided,
        'rewards_redemption_not_found' => RewardFailure.requestGone,
        'idempotency_in_progress' => RewardFailure.unanswered,
        _ => RewardFailure.refused,
      };
  }
}

/// Whether it is still open what the request did on the server. The note
/// that says so stays on the device until the rewards are read again, and
/// until then nothing else is redeemed.
bool outcomeIsOpen(RewardFailure failure) => const {
  RewardFailure.unanswered,
  RewardFailure.temporary,
  RewardFailure.rateLimited,
}.contains(failure);

/// Whether the same request may be sent again as it is: nothing about it
/// was refused.
bool mayTryAgain(RewardFailure failure) =>
    failure == RewardFailure.offline || outcomeIsOpen(failure);

/// Whether the account's rights on the device are out of date and have to
/// be read again.
bool rewardRightsAreStale(RewardFailure failure) => const {
  RewardFailure.readOnly,
  RewardFailure.noAccess,
  RewardFailure.forbidden,
}.contains(failure);

/// Whether what the device holds of the rewards is behind the server, or
/// may be, so that it has to be read again.
bool rewardsAreStale(RewardFailure failure) => const {
  RewardFailure.unanswered,
  RewardFailure.tooFewPoints,
  RewardFailure.soldOut,
  RewardFailure.rewardGone,
  RewardFailure.notParticipating,
  RewardFailure.alreadyDecided,
  RewardFailure.requestGone,
  RewardFailure.undoExpired,
  RewardFailure.refused,
}.contains(failure);
