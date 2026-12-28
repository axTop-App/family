import 'package:flutter/services.dart';

/// Writes pixels as a JPEG. Flutter itself writes only PNG, which is
/// several times as large for a photo.
abstract interface class JpegEncoder {
  /// The picture of [width] by [height] in [rgba] (four bytes a pixel, row
  /// by row) as a JPEG; `null` where that fails.
  Future<Uint8List?> encode(
    Uint8List rgba,
    int width,
    int height, {
    int quality,
  });
}

/// How good a photo is written: what the web app takes.
const jpegPhotoQuality = 88;

/// Asks the side of the system, which has it built in.
class DeviceJpegEncoder implements JpegEncoder {
  const DeviceJpegEncoder({this.channel = const MethodChannel('yuvomi/files')});

  final MethodChannel channel;

  @override
  Future<Uint8List?> encode(
    Uint8List rgba,
    int width,
    int height, {
    int quality = jpegPhotoQuality,
  }) async {
    if (width <= 0 || height <= 0 || rgba.length != width * height * 4) {
      return null;
    }
    try {
      final written = await channel.invokeMethod<Uint8List>('jpeg', {
        'pixels': rgba,
        'width': width,
        'height': height,
        'quality': quality,
      });
      return written == null || written.isEmpty ? null : written;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
