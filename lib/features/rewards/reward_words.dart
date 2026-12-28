import '../../core/rewards/reward_failure.dart';
import '../../core/rewards/reward_texts.dart';
import '../../l10n/app_localizations.dart';

// Points, entries, requests and refusals in the words of the app.

/// "28 Punkte", "1 Punkt", and a balance below zero with a real minus.
String pointsText(AppLocalizations l, int points) =>
    points < 0 ? '−${l.rewardPoints(-points)}' : l.rewardPoints(points);

/// The points of an entry with their sign: "+7", "−20".
String deltaText(int delta) => delta > 0
    ? '+$delta'
    : delta < 0
    ? '−${-delta}'
    : '0';

/// What an entry of the history is about: what the server names, said as
/// what it was, or the kind of entry where it names nothing.
String entryLine(AppLocalizations l, EntryText text) {
  final subject = text.subject;
  if (subject == null) return l.rewardEntryKind(text.kind.name);
  return switch (text.kind) {
    EntryKind.taskReopened => l.rewardEntryReopened(subject),
    EntryKind.pointsBack => l.rewardEntryPointsBack(subject),
    _ => subject,
  };
}

/// "statt 5, 2 Tage zu spät" for a task that earned less; `null` otherwise.
String? lateLine(AppLocalizations l, EntryText text) =>
    text.lateCut ? l.rewardEntryLate(text.fullPoints!, text.daysLate!) : null;

String requestStateText(AppLocalizations l, RequestState state) =>
    l.rewardRequestState(state.name);

/// Why redeeming did not go through.
String redeemFailureText(AppLocalizations l, RewardFailure failure) =>
    switch (failure) {
      RewardFailure.unanswered => l.rewardRedeemUnanswered,
      RewardFailure.refused => l.rewardRedeemRefused,
      _ => l.rewardFailure(failure.name),
    };

/// Why taking a request back did not go through.
String withdrawFailureText(AppLocalizations l, RewardFailure failure) =>
    switch (failure) {
      RewardFailure.unanswered => l.rewardWithdrawUnanswered,
      _ => l.rewardFailure(failure.name),
    };

/// A moment as the server writes it (UTC with `Z`), on this device's clock.
DateTime? momentOfStamp(String? stamp) =>
    stamp == null ? null : DateTime.tryParse(stamp)?.toLocal();
