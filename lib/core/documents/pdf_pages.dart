import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// One page of a PDF as a picture.
class PdfPage {
  const PdfPage({
    required this.png,
    required this.pages,
    required this.width,
    required this.height,
  });

  final Uint8List png;

  /// How many pages the PDF has.
  final int pages;

  /// The size of the picture in pixels.
  final int width;
  final int height;
}

/// Draws pages of a PDF.
abstract interface class PdfPages {
  /// The page [page] (from 0) of the PDF at [path], [width] pixels wide;
  /// `null` for a PDF that cannot be read (damaged, locked with a
  /// password) and where the device cannot draw one.
  Future<PdfPage?> render(String path, int page, int width);
}

/// Asks the side of the system, which has it built in.
class DevicePdfPages implements PdfPages {
  const DevicePdfPages({this.channel = const MethodChannel('yuvomi/files')});

  final MethodChannel channel;

  @override
  Future<PdfPage?> render(String path, int page, int width) async {
    if (path.isEmpty || page < 0 || width <= 0) return null;
    try {
      final answer = await channel.invokeMapMethod<String, Object?>('pdfPage', {
        'path': path,
        'page': page,
        'width': width,
      });
      final png = answer?['png'];
      final pages = answer?['pages'];
      final drawnWidth = answer?['width'];
      final drawnHeight = answer?['height'];
      if (png is! Uint8List ||
          png.isEmpty ||
          pages is! int ||
          drawnWidth is! int ||
          drawnHeight is! int) {
        return null;
      }
      return PdfPage(
        png: png,
        pages: pages,
        width: drawnWidth,
        height: drawnHeight,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

/// How the app draws PDF pages; a test puts its own in.
final pdfPagesProvider = Provider<PdfPages>((ref) => const DevicePdfPages());

/// Files that exist only while something is being shown: [PdfPages] reads
/// a file, and a PDF that came from the server lies nowhere. They lie in a
/// folder of their own in the cache of the app and go when done with.
class PreviewFiles {
  PreviewFiles({Future<Directory> Function()? cache})
    : _cache = cache ?? getTemporaryDirectory;

  final Future<Directory> Function() _cache;
  Future<Directory>? _ready;
  var _count = 0;

  /// The folder, emptied once of what an earlier run of the app left.
  Future<Directory> _folder() => _ready ??= () async {
    final folder = Directory(p.join((await _cache()).path, 'preview'));
    if (await folder.exists()) await folder.delete(recursive: true);
    return folder.create(recursive: true);
  }();

  /// Lays [bytes] down as a file of its own.
  Future<File> park(Uint8List bytes) async {
    final folder = await _folder();
    final file = File(p.join(folder.path, '${_count++}.pdf'));
    return file.writeAsBytes(bytes, flush: true);
  }

  /// Takes [file] away again.
  Future<void> drop(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // The cache is the system's to clear.
    }
  }
}

/// One for the app: its files count on.
final previewFilesProvider = Provider<PreviewFiles>((ref) => PreviewFiles());
