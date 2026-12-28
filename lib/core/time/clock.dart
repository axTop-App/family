import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The time on the device, moving on with every minute and whenever the app
/// comes back to the front. A screen that depends on the day or the hour
/// watches this instead of reading the clock once, so that it follows
/// midnight and the end of an appointment without anything being loaded.
final clockProvider = NotifierProvider<ClockNotifier, DateTime>(
  ClockNotifier.new,
);

class ClockNotifier extends Notifier<DateTime> {
  Timer? _timer;
  AppLifecycleListener? _lifecycle;

  @override
  DateTime build() {
    ref.onDispose(() {
      _timer?.cancel();
      _lifecycle?.dispose();
    });
    _lifecycle = AppLifecycleListener(onResume: _tick);
    _arm();
    return DateTime.now();
  }

  /// Wakes up just after the next full minute.
  void _arm() {
    final now = DateTime.now();
    _timer = Timer(Duration(seconds: 60 - now.second, milliseconds: 50), _tick);
  }

  void _tick() {
    _timer?.cancel();
    state = DateTime.now();
    _arm();
  }
}
