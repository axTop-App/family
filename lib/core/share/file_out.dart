import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'page_out.dart';

/// Gives a file the app makes out of the app.
abstract interface class FileOut {
  /// Hands [bytes] as a file called [fileName] of the kind [mime] to the
  /// share menu of the system.
  Future<OutOutcome> shareFile(String fileName, List<int> bytes, String mime);
}

/// Writes the file into the cache of the app, into the folder the Android
/// side gives other apps one file of at a time (`export/`), and hands it
/// over. What lay there before is removed: one file at a time.
class DeviceFileOut implements FileOut {
  DeviceFileOut({
    Future<Directory> Function()? cache,
    this.channel = const MethodChannel('yuvomi/files'),
  }) : cache = cache ?? getTemporaryDirectory;

  final Future<Directory> Function() cache;
  final MethodChannel channel;

  @override
  Future<OutOutcome> shareFile(
    String fileName,
    List<int> bytes,
    String mime,
  ) async {
    final File file;
    try {
      final directory = Directory('${(await cache()).path}/export');
      if (await directory.exists()) await directory.delete(recursive: true);
      await directory.create(recursive: true);
      file = File('${directory.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);
    } on FileSystemException {
      return OutOutcome.failed;
    }
    try {
      await channel.invokeMethod<bool>('send', {
        'path': file.path,
        'mime': mime,
      });
      return OutOutcome.done;
    } on PlatformException catch (error) {
      return error.code == 'no_app' ? OutOutcome.noApp : OutOutcome.failed;
    } on MissingPluginException {
      return OutOutcome.noApp;
    }
  }
}

/// How the app hands files out; a test puts its own in.
final fileOutProvider = Provider<FileOut>((ref) => DeviceFileOut());
