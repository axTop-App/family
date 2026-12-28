import '../db/database.dart';

// What an entry of the history and a request say, worked out from what the
// server keeps. The screens put it into words; nothing here knows a
// language.

/// What happened, as far as the app can tell.
enum EntryKind {
  /// Points for a task that was finished.
  taskDone,

  /// A finished task was opened again and its points taken back.
  taskReopened,

  /// Points an admin gave by hand.
  bonus,

  /// Points an admin took by hand.
  adjustment,

  /// A reward was requested; its points went at once.
  redeemed,

  /// A request was rejected or taken back and its points came back.
  pointsBack,

  /// A kind of entry the app does not know.
  other,
}

class EntryText {
  const EntryText(this.kind, {this.subject, this.fullPoints, this.daysLate});

  final EntryKind kind;

  /// What the server names as the reason: the title of the task, the name
  /// of the reward or the text of a bonus. `null` where it names none, or
  /// where the account may not know it; the kind then stands for it.
  final String? subject;

  /// Only for a task that was finished late and earned less: what it is
  /// worth in full, and by how many days it was late.
  final int? fullPoints;
  final int? daysLate;

  bool get lateCut => fullPoints != null && daysLate != null;
}

EntryText entryTextOf(RewardEntryRow entry) {
  final reason = entry.reason?.trim();
  final subject = reason == null || reason.isEmpty ? null : reason;
  final kind = switch (entry.type) {
    'earn' => EntryKind.taskDone,
    'bonus' => EntryKind.bonus,
    'adjust' => EntryKind.adjustment,
    'redeem' => EntryKind.redeemed,
    // Two things are booked as a reversal: a task opened again takes points
    // away, a request that fell through gives them back.
    'reversal' when entry.requestId != null && entry.delta > 0 =>
      EntryKind.pointsBack,
    'reversal' when entry.requestId == null && entry.delta < 0 =>
      EntryKind.taskReopened,
    _ => EntryKind.other,
  };
  final base = entry.basePoints;
  final days = entry.decayDays;
  final cut =
      kind == EntryKind.taskDone &&
      base != null &&
      days != null &&
      days > 0 &&
      base > entry.delta;
  return EntryText(
    kind,
    subject: subject,
    fullPoints: cut ? base : null,
    daysLate: cut ? days : null,
  );
}

/// How far a request got.
enum RequestState {
  /// Waiting for an admin.
  open,

  /// Agreed to, or redeemed at once.
  fulfilled,

  /// Refused by an admin; the points are back.
  rejected,

  /// Refused because no unit of the reward was left; the points are back.
  rejectedSoldOut,

  /// Taken back by the person; the points are back.
  cancelled,

  /// A state the app does not know. It counts as decided: nothing is
  /// offered at it.
  unknown,
}

RequestState requestStateOf(String status, String? decisionReason) =>
    switch (status) {
      'pending' => RequestState.open,
      'fulfilled' => RequestState.fulfilled,
      'rejected' when decisionReason == 'out_of_stock' =>
        RequestState.rejectedSoldOut,
      'rejected' => RequestState.rejected,
      'cancelled' => RequestState.cancelled,
      _ => RequestState.unknown,
    };

/// Whether the points of a request are with the person again.
bool pointsReturned(RequestState state) => const {
  RequestState.rejected,
  RequestState.rejectedSoldOut,
  RequestState.cancelled,
}.contains(state);
