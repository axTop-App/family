import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../db/database.dart';
import 'reward_writer.dart';

/// The longest note the server keeps with a request.
const maxRewardNoteLength = 500;

/// What the question "redeem this?" knows and does, without a screen: the
/// reward, the note, whether a request is on its way and what came back.
///
/// One attempt is one request on the server, however often it is confirmed:
/// the first confirmation makes a key and fixes the note, and every further
/// one sends the same key with the same content.
class RedeemAttempt extends ChangeNotifier {
  RedeemAttempt({
    required this.writer,
    required this.item,
    String Function()? newKey,
  }) : _newKey = newKey ?? const Uuid().v4;

  final RewardWriter writer;
  final RewardItemRow item;
  final String Function() _newKey;

  String _note = '';
  String? _key;
  String? _sentNote;
  Future<RedeemOutcome>? _running;
  RedeemOutcome? _outcome;

  /// The note as the person wrote it. Once a request was sent it is what
  /// was sent, and can no longer be changed.
  String get note => _note;

  set note(String value) {
    if (noteFixed) return;
    _note = value.length > maxRewardNoteLength
        ? value.substring(0, maxRewardNoteLength)
        : value;
  }

  /// The key of this attempt; `null` until it is confirmed the first time.
  String? get key => _key;

  /// Whether the note is fixed: the server takes the same key only with
  /// the same content.
  bool get noteFixed => _key != null;

  /// Whether a request is on its way right now.
  bool get sending => _running != null;

  /// What the last confirmation came to; `null` before the first answer
  /// and while a request is on its way.
  RedeemOutcome? get outcome => _outcome;

  /// The person's points once the request is filed.
  int balanceAfter(int balance) => balance - item.cost;

  /// Sends the request, or sends it again. A confirmation that comes while
  /// one is on its way joins that one.
  Future<RedeemOutcome> confirm() {
    final running = _running;
    if (running != null) return running;
    final key = _key ??= _newKey();
    final trimmed = _note.trim();
    final note = _sentNote ??= trimmed;
    final sent = writer
        .redeem(itemId: item.id, key: key, note: note.isEmpty ? null : note)
        .then((outcome) {
          _running = null;
          _outcome = outcome;
          notifyListeners();
          return outcome;
        });
    _running = sent;
    _outcome = null;
    notifyListeners();
    return sent;
  }
}
