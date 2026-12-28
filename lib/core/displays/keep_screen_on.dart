import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import '../today/wall_mode.dart';

/// Keeps the screen of the device on, or lets it go dark again as the
/// system decides.
typedef ScreenKeeper = Future<void> Function(bool on);

const _channel = MethodChannel('yuvomi/files');

/// The screen of a wall display stays on while the app is in front; the
/// system only holds the flag for a window that is shown. Where the channel
/// is missing, as in tests, nothing happens.
Future<void> deviceScreenKeeper(bool on) async {
  try {
    await _channel.invokeMethod<void>('keepScreenOn', {'on': on});
  } on MissingPluginException {
    // No Android around it.
  } on PlatformException {
    // The screen goes dark as usual; nothing else depends on it.
  }
}

final screenKeeperProvider = Provider<ScreenKeeper>(
  (ref) => deviceScreenKeeper,
);

/// Follows the sign-in: on for a wall display, off for anybody else.
final keepScreenOnProvider = Provider<bool>((ref) {
  // A wall display, and any device while its wall is in front.
  final on = ref.watch(isDisplayProvider) || ref.watch(wallShowsProvider);
  unawaited(ref.read(screenKeeperProvider)(on));
  return on;
});
