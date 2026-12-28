import 'dart:io';

import 'package:flutter/services.dart';

import 'contacts.dart';
import 'vcard.dart';

/// What became of handing the vCard of a contact to another app.
enum CardOutcome {
  /// Another app has it now, or the person is choosing one.
  done,

  /// Nothing on the device takes a vCard.
  noApp,

  /// The vCard could not be written or handed over.
  failed,
}

/// Gives a contact out of the app as a vCard.
abstract interface class ContactCardOut {
  /// Hands the vCard of [contact] to the share menu of the system.
  Future<CardOutcome> share(Contact contact);

  /// Opens the vCard of [contact] with the app of the device that takes
  /// vCards: its own contacts.
  Future<CardOutcome> toPhone(Contact contact);
}

/// Hands a file of a kind to the app of the device that opens it.
typedef CardOpener = Future<CardOutcome> Function(String path, String mime);

/// Writes the vCard into the cache of the app, into a folder the Android
/// side gives other apps one file of at a time, and hands it over.
class DeviceContactCardOut implements ContactCardOut {
  DeviceContactCardOut({
    required this.cache,
    required this.open,
    this.channel = const MethodChannel('yuvomi/files'),
  });

  /// The cache of the app.
  final Future<Directory> Function() cache;
  final CardOpener open;
  final MethodChannel channel;

  /// The vCard of [contact] as a file called like it. What lay there
  /// before is removed: one card at a time.
  Future<File?> _write(Contact contact) async {
    try {
      final directory = Directory('${(await cache()).path}/vcard');
      if (await directory.exists()) await directory.delete(recursive: true);
      await directory.create(recursive: true);
      final file = File('${directory.path}/${vcardFileName(contact)}');
      await file.writeAsString(writeVCard(contact), flush: true);
      return file;
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<CardOutcome> share(Contact contact) async {
    final file = await _write(contact);
    if (file == null) return CardOutcome.failed;
    try {
      await channel.invokeMethod<bool>('send', {
        'path': file.path,
        'mime': vcardMime,
      });
      return CardOutcome.done;
    } on PlatformException catch (error) {
      return error.code == 'no_app' ? CardOutcome.noApp : CardOutcome.failed;
    } on MissingPluginException {
      return CardOutcome.noApp;
    }
  }

  @override
  Future<CardOutcome> toPhone(Contact contact) async {
    final file = await _write(contact);
    if (file == null) return CardOutcome.failed;
    return open(file.path, vcardMime);
  }
}
