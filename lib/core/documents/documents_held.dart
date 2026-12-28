import '../areas/area_held.dart';
import 'documents.dart';

/// What the device holds of the documents, read once.
class DocumentsHeld extends AreaHeld {
  DocumentsHeld(super.rows);

  /// Nothing: before the device has read the documents.
  static final empty = DocumentsHeld(const []);

  late final List<DocumentFolder> folders = documentFoldersOf(rows);

  /// Every document, archived or not, by name.
  late final List<HouseholdDocument> all = allDocumentsOf(rows);

  /// The documents of the area: those that are not archived.
  late final List<HouseholdDocument> current = [
    for (final document in all)
      if (!document.archived) document,
  ];

  /// The documents that were put aside.
  late final List<HouseholdDocument> archived = [
    for (final document in all)
      if (document.archived) document,
  ];

  /// The path of every folder by its id.
  late final Map<int, String> paths = folderPaths(folders);

  late final Map<int, HouseholdDocument> _byId = {
    for (final document in all) document.id: document,
  };

  /// The document [id], archived or not.
  HouseholdDocument? document(int id) => _byId[id];
}

final documentsHeldProvider = areaHeldProvider(
  documentsArea,
  DocumentsHeld.new,
);
