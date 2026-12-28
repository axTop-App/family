// What another app shared with this one: read from where the Android side
// put it down, and formed into what the areas take.

import 'dart:convert';
import 'dart:io';

/// What the server takes: the name of an item, the title of a task and of
/// a note.
const shareNameMax = 200;

/// What the server takes: the notes of an item, the description of a task,
/// the content of a note.
const shareTextMax = 5000;

/// The address of an item's link, at most.
const shareUrlMax = 2000;

final _shareId = RegExp(r'^[A-Za-z0-9-]{1,64}$');

/// The id in a link `yuvomi://share/<id>`, with which `ShareActivity`
/// starts the app; `null` for every other link.
String? shareIdOf(Uri uri) {
  if (uri.scheme != 'yuvomi' || uri.host != 'share') return null;
  final segments = uri.pathSegments;
  if (segments.length != 1 || !_shareId.hasMatch(segments.single)) return null;
  return segments.single;
}

/// A file somebody shared, copied into the cache of the app.
class SharedFile {
  const SharedFile({
    required this.path,
    required this.name,
    required this.size,
    this.mime,
  });

  final String path;

  /// The name the file had where it came from; empty when nothing told.
  final String name;
  final int size;
  final String? mime;

  /// What the Android side wrote about a file it put down; `null` where
  /// it is not that, or the file is not there.
  static SharedFile? of(Object? described) {
    if (described is! Map<String, dynamic>) return null;
    final path = described['path'];
    final name = described['name'];
    final mime = described['mime'];
    if (path is! String || !File(path).existsSync()) return null;
    return SharedFile(
      path: path,
      name: name is String ? name.trim() : '',
      size: File(path).lengthSync(),
      mime: mime is String && mime.isNotEmpty ? mime : null,
    );
  }
}

/// The files a person chose in one go, as the Android side put them down.
class DroppedFiles {
  const DroppedFiles({
    this.files = const [],
    this.tooLarge = 0,
    this.unreadable = 0,
    this.leftOut = 0,
  });

  final List<SharedFile> files;

  /// How many were larger than the app takes at all.
  final int tooLarge;

  /// How many could not be read.
  final int unreadable;

  /// How many came on top of the most the app takes at once.
  final int leftOut;
}

class SharedContent {
  const SharedContent({
    this.text = '',
    this.subject = '',
    this.file,
    this.tooLarge = false,
  });

  final String text;
  final String subject;
  final SharedFile? file;

  /// A file came along that is larger than the app takes at all.
  final bool tooLarge;

  /// Whether this is about a file rather than about text.
  bool get isFile => file != null || tooLarge;

  static Directory _directory(Directory cache) =>
      Directory('${cache.path}/share');

  /// What was put down under [id]; `null` when there is nothing to read.
  static Future<SharedContent?> read(Directory cache, String id) async {
    if (!_shareId.hasMatch(id)) return null;
    try {
      final file = File('${_directory(cache).path}/$id.json');
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      final text = decoded['text'];
      final subject = decoded['subject'];
      final sharedFile = SharedFile.of(decoded['file']);
      final content = SharedContent(
        text: text is String ? text.trim() : '',
        subject: subject is String ? subject.trim() : '',
        file: sharedFile,
        tooLarge: decoded['too_large'] == true,
      );
      if (!content.isFile && content.text.isEmpty) return null;
      return content;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// The files that were put down under [id]: the list a choice of several
  /// leaves, or the one file of a photo. `null` when there is nothing to
  /// read.
  static Future<DroppedFiles?> readFiles(Directory cache, String id) async {
    if (!_shareId.hasMatch(id)) return null;
    try {
      final file = File('${_directory(cache).path}/$id.json');
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      int count(String key) => switch (decoded[key]) {
        final int number when number > 0 => number,
        _ => 0,
      };
      final listed = decoded['files'];
      final described = listed is List ? listed : [decoded['file']];
      final files = [for (final one in described) ?SharedFile.of(one)];
      return DroppedFiles(
        files: files,
        tooLarge: count('too_large') + (decoded['too_large'] == true ? 1 : 0),
        // What was described and is not there counts as not readable.
        unreadable:
            count('unreadable') +
            described.where((one) => one != null).length -
            files.length,
        leftOut: count('left_out'),
      );
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Removes the [files] once they have done their part, and nothing that
  /// something else on its way put down beside them.
  static Future<void> forget(Iterable<SharedFile> files) async {
    for (final file in files) {
      final note = file.path.replaceFirst(RegExp(r'(-\d+)?\.bin$'), '.json');
      for (final path in {file.path, note}) {
        try {
          await File(path).delete();
        } on FileSystemException {
          // Gone already, or Android cleared the cache.
        }
      }
    }
  }

  /// Removes everything that was shared and is still lying around.
  static Future<void> discard(Directory cache) async {
    try {
      final directory = _directory(cache);
      if (await directory.exists()) await directory.delete(recursive: true);
    } on FileSystemException {
      // Android clears the cache when it needs the room.
    }
  }
}

final _link = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);

/// The first web address in [text], without what usually follows a link
/// at the end of a sentence.
String? firstLink(String text) {
  final match = _link.firstMatch(text);
  if (match == null) return null;
  final link = match.group(0)!.replaceFirst(RegExp(r'[.,;:!?)\]]+$'), '');
  final uri = Uri.tryParse(link);
  if (uri == null || uri.host.isEmpty) return null;
  return link;
}

String _firstLine(String text) {
  for (final line in text.split('\n')) {
    if (line.trim().isNotEmpty) return line.trim();
  }
  return '';
}

String _cut(String text, int max) =>
    text.length <= max ? text : text.substring(0, max).trimRight();

/// An item for a shopping list out of shared text.
typedef SharedItem = ({String name, String? url, String? notes, bool cut});

/// The first line is the name, without the link, which goes to the item
/// as its link. A link alone is named by where it leads. Where the name
/// does not hold all of the text, the text is kept as the notes.
SharedItem shoppingItemOf(String text) {
  final clean = text.trim();
  final link = firstLink(clean);
  final url = link != null && link.length <= shareUrlMax ? link : null;
  final withoutLink = url == null
      ? clean
      : clean.replaceFirst(url, ' ').replaceAll(RegExp(r'[ \t]+'), ' ').trim();
  var line = _firstLine(withoutLink);
  if (line.isEmpty && url != null) line = Uri.parse(url).host;
  final name = _cut(line, shareNameMax);
  final more = withoutLink.isNotEmpty && withoutLink != name;
  return (
    name: name,
    url: url,
    notes: more ? _cut(withoutLink, shareTextMax) : null,
    cut: withoutLink.length > shareTextMax,
  );
}

/// A task out of shared text.
typedef SharedTask = ({String title, String? description, bool cut});

/// The first line is the title; text that is more than its title is kept
/// whole as the description.
SharedTask taskOf(String text) {
  final clean = text.trim();
  final title = _cut(_firstLine(clean), shareNameMax);
  return (
    title: title,
    description: clean == title ? null : _cut(clean, shareTextMax),
    cut: clean.length > shareTextMax,
  );
}

/// A note out of shared text.
typedef SharedNote = ({String title, String content, bool cut});

SharedNote noteOf(String text, {String subject = ''}) {
  final clean = text.trim();
  return (
    title: _cut(subject.trim(), shareNameMax),
    content: _cut(clean, shareTextMax),
    cut: clean.length > shareTextMax,
  );
}

/// The name a document starts with: the name of the file without its
/// ending.
String documentNameOf(String fileName) {
  final name = fileName.trim();
  final dot = name.lastIndexOf('.');
  return _cut(dot > 0 ? name.substring(0, dot) : name, shareNameMax);
}
