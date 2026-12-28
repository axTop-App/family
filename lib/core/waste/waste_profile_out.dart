import 'dart:io';

import 'package:flutter/services.dart';

/// What became of handing a mapping profile to another app.
enum ProfileOutcome {
  /// Another app has it now, or the person is choosing one.
  done,

  /// Nothing on the device takes such a file.
  noApp,

  /// The file could not be written or handed over.
  failed,
}

/// Gives a mapping profile out of the app as a file.
abstract interface class WasteProfileOut {
  /// Hands [text] as a file called [fileName] to the share menu of the
  /// system.
  Future<ProfileOutcome> share(String fileName, String text);
}

/// Writes the profile into the cache of the app, into a folder the
/// Android side gives other apps one file of at a time, and hands it over.
class DeviceWasteProfileOut implements WasteProfileOut {
  DeviceWasteProfileOut({
    required this.cache,
    this.channel = const MethodChannel('yuvomi/files'),
  });

  /// The cache of the app.
  final Future<Directory> Function() cache;
  final MethodChannel channel;

  @override
  Future<ProfileOutcome> share(String fileName, String text) async {
    final File file;
    try {
      final directory = Directory('${(await cache()).path}/export');
      // What lay there before is removed: one file at a time.
      if (await directory.exists()) await directory.delete(recursive: true);
      await directory.create(recursive: true);
      file = File('${directory.path}/$fileName');
      await file.writeAsString(text, flush: true);
    } on FileSystemException {
      return ProfileOutcome.failed;
    }
    try {
      await channel.invokeMethod<bool>('send', {
        'path': file.path,
        'mime': 'application/json',
      });
      return ProfileOutcome.done;
    } on PlatformException catch (error) {
      return error.code == 'no_app'
          ? ProfileOutcome.noApp
          : ProfileOutcome.failed;
    } on MissingPluginException {
      return ProfileOutcome.noApp;
    }
  }
}
