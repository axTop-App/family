import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../share/shared_content.dart';
import 'folder_upload.dart';

/// Why there is no file although the person chose one.
enum DocumentSourceFailure {
  /// Nothing on the device takes a photo, or lets a file be chosen.
  noApp,

  /// The person did not allow the app the camera.
  denied,

  /// The file is larger than the app takes at all.
  tooLarge,

  /// The file could not be read.
  unreadable,
}

/// The most files the app takes in one go: each is copied into its cache
/// first.
const documentPickMax = 25;

/// The largest file the app takes at all, in bytes; the Android side cuts
/// off there when it copies.
const documentAppMaxSize = 30 * 1024 * 1024;

/// What came of asking the person for files: the files, or why there is
/// none; neither where they gave up.
class SourcedDocuments {
  const SourcedDocuments({
    this.files = const [],
    this.skipped = 0,
    this.leftOut = 0,
    this.failure,
  });

  final List<SharedFile> files;

  /// How many of the chosen files are missing because they are too large
  /// for the app or could not be read.
  final int skipped;

  /// How many came on top of [documentPickMax].
  final int leftOut;
  final DocumentSourceFailure? failure;
}

/// A folder the person chose, with the files in it and under it. Nothing
/// of them is copied yet.
class SourcedTree {
  const SourcedTree({
    this.name = '',
    this.files = const [],
    this.more = false,
    this.failure,
  });

  /// What the folder is called.
  final String name;
  final List<TreeFile> files;

  /// It holds more files than [treeFileMax]; the rest is not listed.
  final bool more;
  final DocumentSourceFailure? failure;
}

/// One file of a chosen folder, copied into the cache of the app, or why
/// not.
typedef FetchedFile = ({SharedFile? file, DocumentSourceFailure? failure});

/// Where a new document comes from: a file the person chooses, or a photo
/// they take.
abstract interface class DocumentSource {
  /// Lets the person choose files of the [types] (MIME types; every kind
  /// where empty), at most [max] of them.
  Future<SourcedDocuments> pick(List<String> types, {int max});

  /// Lets the person take a photo.
  Future<SourcedDocuments> photo();

  /// Lets the person choose a folder and lists the files in it and under
  /// it; `null` where they gave up.
  Future<SourcedTree?> tree();

  /// Gets one file of a chosen folder into the cache of the app. Whoever
  /// asks removes the copy.
  Future<FetchedFile> fetch(TreeFile file);
}

/// Asks the side of the system (`MainActivity.kt`, `DeviceFiles.swift`),
/// which opens its file chooser or the camera and puts the result down in the cache of the app, where
/// shared files go as well.
class DeviceDocumentSource implements DocumentSource {
  DeviceDocumentSource({
    required this.cache,
    this.channel = const MethodChannel('yuvomi/files'),
  });

  /// The cache of the app.
  final Future<Directory> Function() cache;
  final MethodChannel channel;

  @override
  Future<SourcedDocuments> pick(
    List<String> types, {
    int max = documentPickMax,
  }) => _ask('pick', {'types': types, 'max': max});

  @override
  Future<SourcedDocuments> photo() => _ask('photo', null);

  @override
  Future<SourcedTree?> tree() async {
    final String? listed;
    try {
      listed = await channel.invokeMethod<String>('tree', {'max': treeFileMax});
    } on PlatformException catch (error) {
      return SourcedTree(
        failure: error.code == 'no_app'
            ? DocumentSourceFailure.noApp
            : DocumentSourceFailure.unreadable,
      );
    } on MissingPluginException {
      return const SourcedTree(failure: DocumentSourceFailure.noApp);
    }
    if (listed == null) return null;
    const unreadable = SourcedTree(failure: DocumentSourceFailure.unreadable);
    final Object? decoded;
    try {
      decoded = jsonDecode(listed);
    } on FormatException {
      return unreadable;
    }
    if (decoded is! Map<String, dynamic>) return unreadable;
    final name = decoded['name'];
    final files = decoded['files'];
    if (files is! List) return unreadable;
    return SourcedTree(
      name: name is String ? name : '',
      files: [for (final file in files) ?TreeFile.of(file)],
      more: decoded['more'] == true,
    );
  }

  @override
  Future<FetchedFile> fetch(TreeFile file) async {
    final String? path;
    try {
      path = await channel.invokeMethod<String>('fetch', {'uri': file.uri});
    } on PlatformException catch (error) {
      return (
        file: null,
        failure: error.code == 'too_large'
            ? DocumentSourceFailure.tooLarge
            : DocumentSourceFailure.unreadable,
      );
    } on MissingPluginException {
      return (file: null, failure: DocumentSourceFailure.unreadable);
    }
    if (path == null || !File(path).existsSync()) {
      return (file: null, failure: DocumentSourceFailure.unreadable);
    }
    return (
      file: SharedFile(
        path: path,
        name: file.path.split('/').last,
        size: File(path).lengthSync(),
        mime: file.mime,
      ),
      failure: null,
    );
  }

  Future<SourcedDocuments> _ask(String method, Object? arguments) async {
    final String? id;
    try {
      id = await channel.invokeMethod<String>(method, arguments);
    } on PlatformException catch (error) {
      return SourcedDocuments(
        failure: switch (error.code) {
          'no_app' => DocumentSourceFailure.noApp,
          'denied' => DocumentSourceFailure.denied,
          _ => DocumentSourceFailure.unreadable,
        },
      );
    } on MissingPluginException {
      return const SourcedDocuments(failure: DocumentSourceFailure.noApp);
    }
    if (id == null) return const SourcedDocuments();
    final dropped = await SharedContent.readFiles(await cache(), id);
    if (dropped == null || dropped.files.isEmpty) {
      return SourcedDocuments(
        failure: dropped != null && dropped.tooLarge > 0
            ? DocumentSourceFailure.tooLarge
            : DocumentSourceFailure.unreadable,
      );
    }
    return SourcedDocuments(
      files: dropped.files,
      skipped: dropped.tooLarge + dropped.unreadable,
      leftOut: dropped.leftOut,
    );
  }
}
