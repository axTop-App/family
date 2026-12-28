import 'dart:io';

import 'package:flutter/services.dart';

const _channel = MethodChannel('yuvomi/network');

/// Whether the device has any network at all, as the system says. Without
/// one a request need not be tried: over a connection that was still open
/// it would only fail when its time is up. Where nothing answers (a run in
/// the background) the request is tried.
Future<bool> deviceHasNetwork() async {
  // Only the phones have the other end of the channel.
  if (!Platform.isAndroid && !Platform.isIOS) return true;
  try {
    return await _channel.invokeMethod<bool>('any') ?? true;
  } on MissingPluginException {
    return true;
  } on PlatformException {
    return true;
  }
}
