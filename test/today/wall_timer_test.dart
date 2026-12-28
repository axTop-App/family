import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/today/wall_timer.dart';

/// The kitchen timer of the wall as one number, as `wall-timer.js` of the
/// web app.
void main() {
  final now = DateTime.utc(2026, 12, 20, 12);

  test('none, running with what is left, run out', () {
    expect(wallTimerState(null, now), isA<TimerIdle>());
    final running = wallTimerState(now.add(const Duration(minutes: 5)), now);
    expect((running as TimerRunning).left, const Duration(minutes: 5));
    expect(wallTimerState(now, now), isA<TimerDone>());
    expect(
      wallTimerState(now.subtract(const Duration(hours: 3)), now),
      isA<TimerDone>(),
    );
  });

  test('mm:ss, rounded up', () {
    expect(formatWallTimer(const Duration(minutes: 5)), '05:00');
    expect(formatWallTimer(const Duration(minutes: 4, seconds: 59)), '04:59');
    expect(formatWallTimer(const Duration(milliseconds: 400)), '00:01');
    expect(formatWallTimer(const Duration(milliseconds: 59001)), '01:00');
    expect(formatWallTimer(const Duration(minutes: 30)), '30:00');
    expect(formatWallTimer(Duration.zero), '00:00');
  });

  test('the five lengths of the web app', () {
    expect(wallTimerPresets, [3, 5, 10, 15, 30]);
  });
}
