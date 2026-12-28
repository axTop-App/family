import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/images/jpeg_encoder.dart';
import 'package:yuvomi_mobile/core/images/square_photo.dart';

/// From a picture to the square photo the app sends.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// A picture of [width] by [height]: red on the left half, blue on the
  /// right one.
  Future<ui.Image> halves(int width, int height) {
    final pixels = Uint8List(width * height * 4);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final at = (y * width + x) * 4;
        pixels[at] = x < width / 2 ? 255 : 0;
        pixels[at + 2] = x < width / 2 ? 0 : 255;
        pixels[at + 3] = 255;
      }
    }
    return _imageOf(pixels, width, height);
  }

  group('the square part of a picture', () {
    ui.Rect part({
      double zoom = 1,
      ui.Offset center = const ui.Offset(200, 100),
    }) => squareCropOf(width: 400, height: 200, zoom: zoom, center: center);

    test('is as wide as the shorter side and lies where it is put', () {
      expect(part(), const ui.Rect.fromLTWH(100, 0, 200, 200));
      expect(
        part(center: const ui.Offset(150, 100)),
        const ui.Rect.fromLTWH(50, 0, 200, 200),
      );
      expect(
        squareCropOf(
          width: 200,
          height: 400,
          zoom: 1,
          center: const ui.Offset(100, 300),
        ),
        const ui.Rect.fromLTWH(0, 200, 200, 200),
      );
    });

    test('gets smaller as the picture is enlarged', () {
      expect(part(zoom: 2), const ui.Rect.fromLTWH(150, 50, 100, 100));
      expect(part(zoom: 4), const ui.Rect.fromLTWH(175, 75, 50, 50));
    });

    test('never reaches over the edge', () {
      expect(
        part(center: const ui.Offset(-50, 500)),
        const ui.Rect.fromLTWH(0, 0, 200, 200),
      );
      expect(
        part(zoom: 2, center: const ui.Offset(390, 190)),
        const ui.Rect.fromLTWH(300, 100, 100, 100),
      );
    });

    test('is not enlarged beyond what the page allows, nor made smaller '
        'than the picture', () {
      expect(part(zoom: 9), part(zoom: squareCropMaxZoom));
      expect(part(zoom: 0.2), part());
    });
  });

  test('the part is drawn as a square of the pixels asked for', () async {
    final image = await halves(40, 20);
    addTearDown(image.dispose);

    // The right half of the picture: all blue.
    final right = await renderSquare(
      image,
      const ui.Rect.fromLTWH(20, 0, 20, 20),
      size: 8,
    );
    // The middle: red on the left, blue on the right.
    final middle = await renderSquare(
      image,
      const ui.Rect.fromLTWH(10, 0, 20, 20),
      size: 8,
    );

    expect(right, hasLength(8 * 8 * 4));
    List<int> pixel(Uint8List pixels, int x, int y) =>
        pixels.sublist((y * 8 + x) * 4, (y * 8 + x) * 4 + 4);
    expect(pixel(right!, 1, 4), [0, 0, 255, 255]);
    expect(pixel(right, 6, 4), [0, 0, 255, 255]);
    expect(pixel(middle!, 1, 4), [255, 0, 0, 255]);
    expect(pixel(middle, 6, 4), [0, 0, 255, 255]);
  });

  test('what shines through stands on white', () async {
    final image = await _imageOf(Uint8List(4 * 4 * 4), 4, 4);
    addTearDown(image.dispose);

    final drawn = await renderSquare(
      image,
      const ui.Rect.fromLTWH(0, 0, 4, 4),
      size: 2,
    );

    expect(drawn, List.filled(2 * 2 * 4, 255));
  });

  group('reading a picture', () {
    test('a picture is read, a large one made smaller', () async {
      final source = await halves(40, 20);
      final png = (await source.toByteData(format: ui.ImageByteFormat.png))!
          .buffer
          .asUint8List();
      source.dispose();

      final whole = await decodeForCrop(png);
      final small = await decodeForCrop(png, maxSide: 10);

      expect((whole!.width, whole.height), (40, 20));
      expect((small!.width, small.height), (10, 5));
      whole.dispose();
      small.dispose();
    });

    test('what is no picture is none', () async {
      expect(await decodeForCrop(Uint8List(0)), isNull);
      expect(
        await decodeForCrop(Uint8List.fromList(utf8.encode('%PDF-1.7 …'))),
        isNull,
      );
    });
  });

  test('a JPEG is sent as the server takes a photo', () {
    expect(
      jpegDataUrl(Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0])),
      'data:image/jpeg;base64,/9j/4A==',
    );
  });

  group('the Android side writes the JPEG', () {
    const channel = MethodChannel('yuvomi/files');
    final calls = <MethodCall>[];
    Object? Function(MethodCall call)? answer;

    setUp(() {
      calls.clear();
      answer = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return answer?.call(call);
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('with the pixels, their measures and the quality of the web '
        'app', () async {
      answer = (_) => Uint8List.fromList([0xff, 0xd8, 0xff]);

      final written = await const DeviceJpegEncoder().encode(
        Uint8List(2 * 3 * 4),
        2,
        3,
      );

      expect(written, [0xff, 0xd8, 0xff]);
      expect(calls.single.method, 'jpeg');
      final sent = calls.single.arguments as Map;
      expect((sent['width'], sent['height'], sent['quality']), (2, 3, 88));
      expect(sent['pixels'], hasLength(24));
    });

    test('nothing comes of pixels that do not fit their measures, of a '
        'refusal or of an empty answer', () async {
      const encoder = DeviceJpegEncoder();

      expect(await encoder.encode(Uint8List(5), 2, 3), isNull);
      expect(calls, isEmpty);

      answer = (_) => throw PlatformException(code: 'unreadable');
      expect(await encoder.encode(Uint8List(24), 2, 3), isNull);

      answer = (_) => Uint8List(0);
      expect(await encoder.encode(Uint8List(24), 2, 3), isNull);

      answer = (_) => null;
      expect(await encoder.encode(Uint8List(24), 2, 3), isNull);
    });

    test('nothing comes of it where no Android side answers', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);

      expect(
        await const DeviceJpegEncoder().encode(Uint8List(24), 2, 3),
        isNull,
      );
    });
  });
}

Future<ui.Image> _imageOf(Uint8List pixels, int width, int height) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: width,
    height: height,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  final frame = await codec.getNextFrame();
  codec.dispose();
  descriptor.dispose();
  buffer.dispose();
  return frame.image;
}
