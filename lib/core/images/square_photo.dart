import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// The side of a photo as the app sends it, in pixels: what the web app
/// sends as well.
const squarePhotoSide = 256;

/// How far a picture can be enlarged when its square part is chosen.
const squareCropMaxZoom = 4.0;

/// Reads [bytes] as a picture, made smaller where a side is longer than
/// [maxSide], so that a photo of a camera does not fill the memory; `null`
/// for what is no picture. Whoever asks disposes of the picture.
Future<ui.Image?> decodeForCrop(Uint8List bytes, {int maxSide = 2048}) async {
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  try {
    buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    final longer = math.max(descriptor.width, descriptor.height);
    if (longer <= 0) return null;
    final shrink = longer > maxSide ? maxSide / longer : 1.0;
    codec = await descriptor.instantiateCodec(
      targetWidth: math.max(1, (descriptor.width * shrink).round()),
      targetHeight: math.max(1, (descriptor.height * shrink).round()),
    );
    return (await codec.getNextFrame()).image;
  } catch (_) {
    // Whatever the decoder holds against it: it is no picture to the app.
    return null;
  } finally {
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}

/// The square part of a picture of [width] by [height] that is seen when
/// it is enlarged [zoom] times and [center] lies in the middle, moved
/// where it would reach over the edge. At a zoom of one it is as wide as
/// the shorter side.
ui.Rect squareCropOf({
  required double width,
  required double height,
  required double zoom,
  required ui.Offset center,
}) {
  final side =
      math.min(width, height) / zoom.clamp(1.0, squareCropMaxZoom).toDouble();
  final half = side / 2;
  return ui.Rect.fromCenter(
    center: ui.Offset(
      center.dx.clamp(half, math.max(half, width - half)).toDouble(),
      center.dy.clamp(half, math.max(half, height - half)).toDouble(),
    ),
    width: side,
    height: side,
  );
}

/// Draws the part [source] of [image] as a square of [size] pixels, on
/// white where the picture lets something shine through, and answers its
/// pixels: four bytes each, red, green, blue and alpha, row by row. `null`
/// where that fails.
Future<Uint8List?> renderSquare(
  ui.Image image,
  ui.Rect source, {
  int size = squarePhotoSide,
}) async {
  final recorder = ui.PictureRecorder();
  final target = ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble());
  ui.Canvas(recorder, target)
    ..drawRect(target, ui.Paint()..color = const ui.Color(0xFFFFFFFF))
    ..drawImageRect(
      image,
      source,
      target,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
  final picture = recorder.endRecording();
  ui.Image? drawn;
  try {
    drawn = await picture.toImage(size, size);
    final data = await drawn.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data?.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } catch (_) {
    return null;
  } finally {
    drawn?.dispose();
    picture.dispose();
  }
}

/// [bytes] of a JPEG as the server takes a photo.
String jpegDataUrl(Uint8List bytes) =>
    'data:image/jpeg;base64,${base64Encode(bytes)}';
