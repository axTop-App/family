// The folders of the documents as a tree: their order, what lies under one,
// and where one may go. The rules are the server's, so that the app offers
// nothing the server refuses.

import 'documents.dart';

/// How many levels the tree may have.
const maxFolderDepth = 5;

/// The longest name of a folder.
const folderNameMax = 200;

/// A folder at its place in the tree; [depth] is 0 at the top.
typedef FolderNode = ({DocumentFolder folder, int depth});

int _byName(DocumentFolder a, DocumentFolder b) {
  final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return byName != 0 ? byName : a.id.compareTo(b.id);
}

/// [folders] in the order of the tree: siblings by name, each folder
/// followed by what lies in it. A folder whose parent is missing stands at
/// the top, and so does one of a ring, rather than not at all.
List<FolderNode> folderTree(List<DocumentFolder> folders) {
  final known = {for (final folder in folders) folder.id};
  final children = <int?, List<DocumentFolder>>{};
  for (final folder in folders) {
    final parent = folder.parentId;
    final under = parent != folder.id && known.contains(parent) ? parent : null;
    children.putIfAbsent(under, () => []).add(folder);
  }
  for (final siblings in children.values) {
    siblings.sort(_byName);
  }
  final tree = <FolderNode>[];
  final seen = <int>{};
  void walk(int? parent, int depth) {
    for (final folder in children[parent] ?? const <DocumentFolder>[]) {
      if (!seen.add(folder.id)) continue;
      tree.add((folder: folder, depth: depth));
      walk(folder.id, depth + 1);
    }
  }

  walk(null, 0);
  // What hangs in a ring is under no top.
  for (final folder in [...folders]..sort(_byName)) {
    if (!seen.add(folder.id)) continue;
    tree.add((folder: folder, depth: 0));
    walk(folder.id, 1);
  }
  return tree;
}

/// The folder [id] and everything under it.
Set<int> folderSubtree(List<DocumentFolder> folders, int id) {
  final branch = {id};
  final queue = [id];
  while (queue.isNotEmpty) {
    final at = queue.removeLast();
    for (final folder in folders) {
      if (folder.parentId == at && branch.add(folder.id)) queue.add(folder.id);
    }
  }
  return branch;
}

/// How many levels the branch of [id] has, itself counted.
int _height(List<DocumentFolder> folders, int id) {
  var height = 0;
  var level = {id};
  final seen = {id};
  while (level.isNotEmpty) {
    height++;
    level = {
      for (final folder in folders)
        if (level.contains(folder.parentId) && seen.add(folder.id)) folder.id,
    };
  }
  return height;
}

/// The folders a folder may lie in, in the order of the tree: for a new one
/// every folder above the last level, for the folder [moving] not itself,
/// nothing under it, and nothing that would push its branch below the last
/// level.
List<DocumentFolder> folderTargets(
  List<DocumentFolder> folders, {
  int? moving,
}) {
  final branch = moving == null
      ? const <int>{}
      : folderSubtree(folders, moving);
  final height = moving == null ? 1 : _height(folders, moving);
  return [
    for (final node in folderTree(folders))
      if (!branch.contains(node.folder.id) &&
          node.depth + 1 + height <= maxFolderDepth)
        node.folder,
  ];
}

/// How many of [documents] lie directly in each folder, by its id.
Map<int, int> folderDocumentCounts(List<HouseholdDocument> documents) {
  final counts = <int, int>{};
  for (final document in documents) {
    final folder = document.folderId;
    if (folder != null) counts[folder] = (counts[folder] ?? 0) + 1;
  }
  return counts;
}
