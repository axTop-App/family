import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';

// The kitchen timer of the wall, as `public/components/wall-timer.js` of the
// web app: started by hand, minutes, no date and no server. What is kept is
// one number, when it ends; everything else follows from it.

/// The lengths to choose, in minutes: five buttons, no keypad, as in the
/// web app. Two metres away a keypad is no use.
const wallTimerPresets = [3, 5, 10, 15, 30];

/// When the kitchen timer ends; `null` while none runs. Kept on the device
/// beside the wall mode, so it outlasts a restart.
class WallTimer extends AsyncNotifier<DateTime?> {
  @override
  Future<DateTime?> build() async {
    final endsAt = await ref.read(sessionStoreProvider).wallTimer();
    return endsAt == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(endsAt, isUtc: true);
  }

  /// Starts one over [minutes] from [now].
  Future<void> start(int minutes, DateTime now) async {
    final ends = now.toUtc().add(Duration(minutes: minutes));
    state = AsyncData(ends);
    await ref
        .read(sessionStoreProvider)
        .setWallTimer(ends.millisecondsSinceEpoch);
  }

  /// A minute more: 6 minutes are 5 and one tap. Where the time is up just
  /// as the tap comes, the minute counts from [now].
  Future<DateTime?> extend(DateTime now) async {
    final ends = state.value;
    if (ends == null) return null;
    final from = ends.isAfter(now) ? ends : now.toUtc();
    final later = from.add(const Duration(minutes: 1));
    state = AsyncData(later);
    await ref
        .read(sessionStoreProvider)
        .setWallTimer(later.millisecondsSinceEpoch);
    return later;
  }

  /// Ends it: cancelled and turned off go the same way.
  Future<void> clear() async {
    state = const AsyncData(null);
    await ref.read(sessionStoreProvider).setWallTimer(null);
  }
}

final wallTimerProvider = AsyncNotifierProvider<WallTimer, DateTime?>(
  WallTimer.new,
);

/// How often it rings once the time is up, until somebody turns it off:
/// three tones are easily missed across the kitchen.
const chimeEvery = 10;

/// What the timer shows.
sealed class WallTimerState {
  const WallTimerState();
}

/// None runs: the buttons stand there.
class TimerIdle extends WallTimerState {
  const TimerIdle();
}

/// It runs, with [left] to go.
class TimerRunning extends WallTimerState {
  const TimerRunning(this.left);
  final Duration left;
}

/// It ran out and nobody turned it off yet.
class TimerDone extends WallTimerState {
  const TimerDone();
}

/// The state of a timer that ends at [ends], at [now].
WallTimerState wallTimerState(DateTime? ends, DateTime now) {
  if (ends == null) return const TimerIdle();
  final left = ends.difference(now);
  return left > Duration.zero ? TimerRunning(left) : const TimerDone();
}

/// `mm:ss`, rounded up: 0.4 seconds left still read as `00:01`.
String formatWallTimer(Duration left) {
  final total = left <= Duration.zero ? 0 : (left.inMilliseconds + 999) ~/ 1000;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(total ~/ 60)}:${two(total % 60)}';
}

/// Plays three short tones, as the web app's `chime`.
typedef Chime = Future<void> Function();

const _channel = MethodChannel('yuvomi/files');

/// The tones through Android's tone generator; no tone is better than an
/// error on the wall.
Future<void> deviceChime() async {
  try {
    await _channel.invokeMethod<void>('chime');
  } on Object {
    // Nothing to tell the wall.
  }
}

final chimeProvider = Provider<Chime>((ref) => deviceChime);

/// The time the seconds of the timer count by; tests set their own.
typedef TimerNow = DateTime Function();

final timerNowProvider = Provider<TimerNow>((ref) => DateTime.now);
