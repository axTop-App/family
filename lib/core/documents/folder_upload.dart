// A folder of the device on its way to become folders and documents: what
// would happen with each of its files, worked out before anything is sent.
// The rules are those of the web app, so that both file a folder alike.

import '../time/household_time.dart';
import 'document_folders.dart';
import 'document_types.dart';
import 'documents.dart';

/// The most files of one folder the app takes in one go.
const treeFileMax = 200;

/// A file in the folder the person chose.
class TreeFile {
  const TreeFile({required this.path, required this.uri, this.size, this.mime});

  /// Where it lies, from the chosen folder on: "Steuer/2026/beleg.pdf".
  final String path;

  /// How the Android side finds it again.
  final String uri;

  /// In bytes; `null` where the device does not tell.
  final int? size;
  final String? mime;

  /// What the Android side wrote about a file; `null` where it is not that.
  static TreeFile? of(Object? described) {
    if (described is! Map<String, dynamic>) return null;
    final path = described['path'];
    final uri = described['uri'];
    final size = described['size'];
    final mime = described['mime'];
    if (path is! String || uri is! String || uri.isEmpty) return null;
    return TreeFile(
      path: path,
      uri: uri,
      size: size is int && size >= 0 ? size : null,
      mime: mime is String && mime.isNotEmpty ? mime : null,
    );
  }
}

/// Why a file of the folder is not sent at all.
enum TreeReject {
  /// The path is not one the app files under.
  unsafePath,

  /// A name on the way is longer than the server takes.
  nameTooLong,

  /// It lies deeper than folders may be nested.
  tooDeep,

  /// The file holds nothing.
  empty,

  /// The server does not take files of this kind.
  type,

  /// The file is larger than the server or the app takes.
  tooLarge,
}

/// What happens with a file of the folder.
enum TreeFileAction {
  upload,

  /// A document with that file name lies there already.
  skip,

  /// It cannot be filed, see [PlannedFile.reason].
  reject,

  /// Filed earlier from this form.
  done,
}

/// A folder the upload needs.
class PlannedFolder {
  const PlannedFolder({
    required this.key,
    required this.name,
    required this.parentRef,
    required this.ref,
    this.id,
    this.conflict = false,
  });

  /// Its path in the chosen folder: "Steuer/2026".
  final String key;

  /// What it is called on the server.
  final String name;

  /// Where it lies: `root`, `id:<n>` for a folder that exists, `plan:<key>`
  /// for one this upload files.
  final String parentRef;

  /// What it is itself, said the same way.
  final String ref;

  /// The folder that is used; `null` for one that is filed.
  final int? id;

  /// A folder of that name was there, and the person could choose.
  final bool conflict;

  bool get create => id == null;

  /// 1 for the chosen folder itself.
  int get depth => key.split('/').length;
}

/// A file of the folder and what happens with it.
class PlannedFile {
  PlannedFile({
    required this.file,
    required this.path,
    required this.folderRef,
    required this.name,
    required this.fileName,
    required this.action,
    this.reason,
    this.conflict = false,
  });

  final TreeFile file;

  /// Its path with the names as they are filed.
  final String path;

  /// The folder it goes into, said like [PlannedFolder.ref].
  final String folderRef;

  /// What the document is called.
  final String name;

  /// The file name it is filed under.
  final String fileName;
  final TreeFileAction action;
  final TreeReject? reason;

  /// A document with that file name was there already.
  final bool conflict;

  /// 2 for a file directly in the chosen folder.
  int get depth => path.split('/').length;
}

/// What happens when the folder is uploaded.
class FolderUploadPlan {
  const FolderUploadPlan({
    required this.rootName,
    required this.folders,
    required this.files,
  });

  /// The name of the chosen folder.
  final String rootName;

  /// Parents before what lies in them.
  final List<PlannedFolder> folders;
  final List<PlannedFile> files;

  Iterable<PlannedFile> _with(TreeFileAction action) =>
      files.where((file) => file.action == action);

  List<PlannedFile> get uploads => _with(TreeFileAction.upload).toList();
  List<PlannedFile> get skipped => _with(TreeFileAction.skip).toList();
  List<PlannedFile> get rejected => _with(TreeFileAction.reject).toList();
  List<PlannedFolder> get creates => [
    for (final folder in folders)
      if (folder.create) folder,
  ];

  /// The folders the person may choose about.
  List<PlannedFolder> get folderConflicts => [
    for (final folder in folders)
      if (folder.conflict) folder,
  ];

  /// The files that met a document of their name.
  List<PlannedFile> get conflictFiles => [
    for (final file in files)
      if (file.conflict) file,
  ];

  /// How many files met a document of their name.
  int get fileConflicts => files.where((file) => file.conflict).length;

  /// Whether there is anything to send.
  bool get hasWork => uploads.isNotEmpty || creates.isNotEmpty;
}

/// Date and time of [moment] as they go into a name, by the clock of the
/// household in [zone]: "2026-12-02 21-30".
String folderUploadStamp(DateTime moment, {String? zone}) {
  final at = wallClockAt(moment, zone: zone);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${at.year}-${two(at.month)}-${two(at.day)} '
      '${two(at.hour)}-${two(at.minute)}';
}

String _fit(String base, String suffix) {
  final room = folderNameMax - suffix.length;
  final kept = base.length > room
      ? base.substring(0, room < 1 ? 1 : room)
      : base;
  return '$kept$suffix';
}

String _stampedFolder(String name, String stamp, Set<String> taken) {
  final names = {for (final name in taken) name.trim()};
  final dated = _fit(name, ' - $stamp');
  if (!names.contains(dated.trim())) return dated;
  for (var copy = 2; ; copy++) {
    final next = _fit(name, ' - $stamp ($copy)');
    if (!names.contains(next.trim())) return next;
  }
}

final _ending = RegExp(r'\.[^.]+$');

({String base, String ending}) _split(String name) {
  final dot = name.lastIndexOf('.');
  if (dot <= 0) return (base: name, ending: '');
  return (base: name.substring(0, dot), ending: name.substring(dot));
}

String _stampedFile(String name, String stamp, Set<String> taken) {
  final (:base, :ending) = _split(name);
  final names = {for (final name in taken) name.toLowerCase()};
  final dated = _fit(base, ' - $stamp$ending');
  if (!names.contains(dated.toLowerCase())) return dated;
  for (var copy = 2; ; copy++) {
    final next = _fit(base, ' - $stamp ($copy)$ending');
    if (!names.contains(next.toLowerCase())) return next;
  }
}

String _folderRef(int? id) => id == null ? 'root' : 'id:$id';

/// How many folders lead to [id], itself counted.
int _depthOf(List<DocumentFolder> folders, int id) {
  final byId = {for (final folder in folders) folder.id: folder};
  var depth = 0;
  final seen = <int>{};
  DocumentFolder? at = byId[id];
  while (at != null && seen.add(at.id)) {
    depth++;
    at = byId[at.parentId];
  }
  return depth;
}

/// Works out what uploading [files] does: which folders it files and which
/// it uses, which files go where and which do not go.
///
/// [folders] and [documents] are what the device knows, archived documents
/// too. The chosen folder goes into [targetFolderId], or to the top.
/// [maxSize] and [types] are what the server takes, where known. [stamp]
/// goes into the name of what is filed next to something of its name. A
/// folder whose path is in [duplicate] is filed anew although one of its
/// name is there; without that the one there is used. [keepBoth] files a
/// file next to a document of its file name instead of leaving it out;
/// [keepBothFor] says so for single files, by their path, and counts
/// before [keepBoth].
/// [done] names the paths this form has filed already, [own] the folders
/// it filed.
FolderUploadPlan planFolderUpload(
  List<TreeFile> files, {
  required List<DocumentFolder> folders,
  required List<HouseholdDocument> documents,
  int? targetFolderId,
  int? maxSize,
  Set<String>? types,
  required String stamp,
  Set<String> duplicate = const {},
  bool keepBoth = false,
  Map<String, bool> keepBothFor = const {},
  Set<String> done = const {},
  Set<int> own = const {},
}) {
  final baseRef = _folderRef(targetFolderId);
  final targetDepth = targetFolderId == null
      ? 0
      : _depthOf(folders, targetFolderId);
  final keys = <String>{};
  var rootName = '';

  // First every file for itself: where it would go, and whether it can.
  final drafts =
      <
        ({
          TreeFile file,
          String path,
          String? directory,
          String name,
          String fileName,
          TreeReject? reason,
        })
      >[];
  // In the order the preview lists them, whatever order the device gave.
  final byPath = [...files]
    ..sort((a, b) {
      final order = a.path.toLowerCase().compareTo(b.path.toLowerCase());
      return order != 0 ? order : a.path.compareTo(b.path);
    });
  for (final file in byPath) {
    final raw = file.path;
    final parts = raw.split('/');
    final last = parts.last.trim();
    // Without its ending; a name that is nothing but an ending is none.
    final lastBase = last.replaceFirst(_ending, '');
    ({
      TreeFile file,
      String path,
      String? directory,
      String name,
      String fileName,
      TreeReject? reason,
    })
    reject(TreeReject reason) => (
      file: file,
      path: raw,
      directory: null,
      name: lastBase.trim(),
      fileName: last,
      reason: reason,
    );
    if (raw.contains(r'\') ||
        raw.startsWith('/') ||
        parts.length < 2 ||
        parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
      drafts.add(reject(TreeReject.unsafePath));
      continue;
    }
    final folderParts = [
      for (final part in parts.sublist(0, parts.length - 1)) part.trim(),
    ];
    final name = lastBase.trim();
    if (folderParts.any((part) => part.isEmpty) ||
        last.isEmpty ||
        name.isEmpty) {
      drafts.add(reject(TreeReject.unsafePath));
      continue;
    }
    if (rootName.isEmpty) rootName = folderParts.first;
    if (folderParts.any((part) => part.length > folderNameMax)) {
      drafts.add(reject(TreeReject.nameTooLong));
      continue;
    }
    if (targetDepth + folderParts.length > maxFolderDepth) {
      drafts.add(reject(TreeReject.tooDeep));
      continue;
    }
    // From here on its folders are filed, whatever becomes of the file.
    for (var depth = 1; depth <= folderParts.length; depth++) {
      keys.add(folderParts.sublist(0, depth).join('/'));
    }
    final directory = folderParts.join('/');
    final path = [...folderParts, last].join('/');
    TreeReject? reason;
    final size = file.size;
    if (last.length > folderNameMax) {
      reason = TreeReject.nameTooLong;
    } else if (size != null && size <= 0) {
      reason = TreeReject.empty;
    } else if (types != null &&
        !types.contains(uploadTypeOf(last, file.mime))) {
      reason = TreeReject.type;
    } else if (maxSize != null && size != null && size > maxSize) {
      reason = TreeReject.tooLarge;
    }
    drafts.add((
      file: file,
      path: path,
      directory: reason == null ? directory : null,
      name: name,
      fileName: last,
      reason: reason,
    ));
  }

  // Then the folders, parents first.
  final children = <String, List<DocumentFolder>>{};
  for (final folder in folders) {
    children.putIfAbsent(_folderRef(folder.parentId), () => []).add(folder);
  }
  final takenFolders = {
    for (final MapEntry(key: ref, value: inside) in children.entries)
      ref: {for (final folder in inside) folder.name},
  };
  final ordered = keys.toList()
    ..sort((a, b) {
      final byDepth = a.split('/').length.compareTo(b.split('/').length);
      return byDepth != 0 ? byDepth : a.compareTo(b);
    });
  final planned = <PlannedFolder>[];
  final refs = <String, String>{};
  for (final key in ordered) {
    final parts = key.split('/');
    final parentKey = parts.sublist(0, parts.length - 1).join('/');
    final source = parts.last;
    final parentRef = parentKey.isEmpty ? baseRef : refs[parentKey]!;
    DocumentFolder? existing;
    for (final folder in children[parentRef] ?? const <DocumentFolder>[]) {
      if (folder.name.trim() == source) {
        existing = folder;
        break;
      }
    }
    final taken = takenFolders.putIfAbsent(parentRef, () => {});
    final PlannedFolder item;
    if (existing != null && !duplicate.contains(key)) {
      item = PlannedFolder(
        key: key,
        name: existing.name,
        parentRef: parentRef,
        ref: 'id:${existing.id}',
        id: existing.id,
        conflict: !own.contains(existing.id),
      );
    } else {
      item = PlannedFolder(
        key: key,
        name: existing == null ? source : _stampedFolder(source, stamp, taken),
        parentRef: parentRef,
        ref: 'plan:$key',
        conflict: existing != null,
      );
      taken.add(item.name);
    }
    planned.add(item);
    refs[key] = item.ref;
  }

  // Then the files against what lies in their folders.
  final takenFiles = <String, Set<String>>{};
  for (final document in documents) {
    takenFiles
        .putIfAbsent(_folderRef(document.folderId), () => {})
        .add(document.originalName);
  }
  final result = <PlannedFile>[];
  for (final draft in drafts) {
    final directory = draft.directory;
    if (draft.reason != null || directory == null) {
      result.add(
        PlannedFile(
          file: draft.file,
          path: draft.path,
          folderRef: baseRef,
          name: draft.name,
          fileName: draft.fileName,
          action: TreeFileAction.reject,
          reason: draft.reason,
        ),
      );
      continue;
    }
    final ref = refs[directory]!;
    if (done.contains(draft.path)) {
      result.add(
        PlannedFile(
          file: draft.file,
          path: draft.path,
          folderRef: ref,
          name: draft.name,
          fileName: draft.fileName,
          action: TreeFileAction.done,
        ),
      );
      continue;
    }
    final taken = takenFiles.putIfAbsent(ref, () => {});
    final lower = draft.fileName.toLowerCase();
    final conflict = taken.any((name) => name.toLowerCase() == lower);
    var name = draft.name;
    var fileName = draft.fileName;
    // The choice about this one file, else the one about all of them.
    final both = keepBothFor[draft.path] ?? keepBoth;
    if (conflict && both) {
      fileName = _stampedFile(draft.fileName, stamp, taken);
      name = _split(fileName).base;
    }
    if (!conflict || both) taken.add(fileName);
    result.add(
      PlannedFile(
        file: draft.file,
        path: draft.path,
        folderRef: ref,
        name: name,
        fileName: fileName,
        action: conflict && !both ? TreeFileAction.skip : TreeFileAction.upload,
        conflict: conflict,
      ),
    );
  }

  return FolderUploadPlan(rootName: rootName, folders: planned, files: result);
}
