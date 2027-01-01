import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../images/jpeg_encoder.dart';
import 'document_opener.dart';
import 'document_preview.dart';
import 'documents.dart';
import 'pdf_pages.dart';

/// Makes a picture small: [bytes] as a picture at most [width] pixels wide,
/// or `null` for what is no picture.
typedef ShrinkImage = Future<Uint8List?> Function(Uint8List bytes, int width);

/// How wide a thumbnail is, in pixels: a card on a phone, with room.
const thumbWidth = 480;

/// [bytes] at most [width] wide, turned as its EXIF says, written as a
/// JPEG by [jpeg] and as a PNG where that fails.
Future<Uint8List?> shrinkImage(
  Uint8List bytes,
  int width, {
  JpegEncoder jpeg = const DeviceJpegEncoder(),
}) async {
  ui.ImmutableBuffer? buffer;
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    codec = await descriptor.instantiateCodec(
      // A small picture stays as it is.
      targetWidth: descriptor.width > width ? width : null,
    );
    image = (await codec.getNextFrame()).image;
    final pixels = await image.toByteData();
    if (pixels != null) {
      final written = await jpeg.encode(
        pixels.buffer.asUint8List(pixels.offsetInBytes, pixels.lengthInBytes),
        image.width,
        image.height,
        quality: 82,
      );
      if (written != null) return written;
    }
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    return png?.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
  } catch (_) {
    // Not a picture the device can read.
    return null;
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer?.dispose();
  }
}

/// Where the cards of the documents get their pictures.
abstract interface class ThumbSource {
  /// Whether it is known what the thumbnail of [document] is.
  bool knows(HouseholdDocument document);

  /// The thumbnail of [document] where it is known and there is one.
  Uint8List? peek(HouseholdDocument document);

  /// The thumbnail of [document], or `null` for none.
  Future<Uint8List?> load(HouseholdDocument document);

  /// Nobody waits for the thumbnail of [document] any more: where its turn
  /// has not come, it is not made.
  void release(HouseholdDocument document);
}

/// The thumbnails of documents: made when asked for, a few at a time, and
/// kept in memory while the account is signed in.
class DocumentThumbs implements ThumbSource {
  DocumentThumbs({
    required this.opener,
    required this.pdf,
    required this.files,
    required this.shrink,
    this.width = thumbWidth,
    this.capacity = 120,
    this.atOnce = 2,
  });

  final DocumentOpener opener;
  final PdfPages pdf;
  final PreviewFiles files;
  final ShrinkImage shrink;
  final int width;

  /// How many thumbnails are kept.
  final int capacity;

  /// How many are made at the same time; the rest wait their turn.
  final int atOnce;

  // By key, the last one asked for last. `null` stands for "has none".
  final _known = <String, Uint8List?>{};
  final _loading = <String, Future<Uint8List?>>{};
  final _waiting = Queue<Completer<void>>();

  // Asked for and given up before their turn came.
  final _dropped = <String>{};
  var _running = 0;

  @override
  bool knows(HouseholdDocument document) =>
      _known.containsKey(thumbKeyOf(document));

  @override
  Uint8List? peek(HouseholdDocument document) => _known[thumbKeyOf(document)];

  @override
  Future<Uint8List?> load(HouseholdDocument document) {
    final key = thumbKeyOf(document);
    if (_known.containsKey(key)) {
      final thumb = _known.remove(key);
      _known[key] = thumb;
      return Future.value(thumb);
    }
    _dropped.remove(key);
    // A block: what `remove` answers is this very future, and a future
    // handed back from `whenComplete` is waited for.
    return _loading[key] ??= _queued(document, key).whenComplete(() {
      _loading.remove(key);
    });
  }

  @override
  void release(HouseholdDocument document) {
    final key = thumbKeyOf(document);
    if (_loading.containsKey(key)) _dropped.add(key);
  }

  Future<Uint8List?> _queued(HouseholdDocument document, String key) async {
    if (_running >= atOnce) {
      // The one that ends hands its place on.
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    } else {
      _running++;
    }
    try {
      if (_dropped.remove(key)) return null;
      final made = await _make(document);
      _dropped.remove(key);
      if (made.keep) _remember(key, made.bytes);
      return made.bytes;
    } finally {
      if (_waiting.isNotEmpty) {
        _waiting.removeFirst().complete();
      } else {
        _running--;
      }
    }
  }

  void _remember(String key, Uint8List? thumb) {
    _known.remove(key);
    _known[key] = thumb;
    while (_known.length > capacity) {
      _known.remove(_known.keys.first);
    }
  }

  /// [keep] is whether the answer stands: what failed for want of a
  /// connection is tried again when asked again.
  Future<({Uint8List? bytes, bool keep})> _make(
    HouseholdDocument document,
  ) async {
    if (hasServerThumb(document)) {
      final got = await opener.thumbnail(document);
      final bytes = got.bytes;
      if (bytes == null) return (bytes: null, keep: !got.offline);
      return (bytes: await shrink(bytes, width), keep: true);
    }
    final kind = thumbKindOf(document);
    if (kind == null) return (bytes: null, keep: true);
    final got = await opener.preview(document);
    final bytes = got.bytes;
    if (bytes == null) {
      final failure = got.failure;
      return (
        bytes: null,
        keep:
            failure != DocumentFailure.offline &&
            failure != DocumentFailure.temporary,
      );
    }
    if (kind == PreviewKind.image) {
      return (bytes: await shrink(bytes, width), keep: true);
    }
    final held = got.file;
    File? parked;
    try {
      final file = held ?? (parked = await files.park(bytes));
      final page = await pdf.render(file.path, 0, width);
      return (bytes: page?.png, keep: true);
    } on FileSystemException {
      return (bytes: null, keep: false);
    } finally {
      if (parked != null) await files.drop(parked);
    }
  }
}
