import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Why no QR code could be read.
enum QrScanFailure {
  /// The app may not use the camera.
  denied,

  /// The device has no camera.
  noCamera,

  /// The camera did not start.
  failed,
}

class QrScanException implements Exception {
  const QrScanException(this.failure);

  final QrScanFailure failure;

  @override
  String toString() => 'QrScanException(${failure.name})';
}

/// Reads a QR code with the camera of the device.
abstract interface class QrScanner {
  /// The text of the code, or `null` when the person gave up. [hint] and
  /// [cancel] are the texts of the page that shows the camera.
  Future<String?> scan({required String hint, required String cancel});
}

/// The camera page of the app (see `ScanActivity.kt` and
/// `QrScanner.swift`).
class DeviceQrScanner implements QrScanner {
  const DeviceQrScanner({this.channel = const MethodChannel('yuvomi/scan')});

  final MethodChannel channel;

  @override
  Future<String?> scan({required String hint, required String cancel}) async {
    try {
      return await channel.invokeMethod<String>('scan', {
        'hint': hint,
        'cancel': cancel,
      });
    } on PlatformException catch (error) {
      throw QrScanException(switch (error.code) {
        'denied' => QrScanFailure.denied,
        'no_camera' => QrScanFailure.noCamera,
        _ => QrScanFailure.failed,
      });
    } on MissingPluginException {
      throw const QrScanException(QrScanFailure.failed);
    }
  }
}

/// How the app reads a QR code; a test puts its own in.
final qrScannerProvider = Provider<QrScanner>((ref) => const DeviceQrScanner());
