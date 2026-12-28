// The documents of the household as the device shows them: rows of the
// server read into folders and documents, the path of a folder, their order
// and the search, and what runs out.

import '../areas/day_keys.dart';

/// The name of the area, on the server and in the rows on the device.
const documentsArea = 'documents';

/// How many days ahead a document counts as running out soon. The web
/// app's number.
const documentAlertDays = 30;

/// What stands between the folders of a path.
const folderPathSeparator = ' · ';

// What the device does not show.
const _notKept = [
  'external_meta',
  'storage_key',
  'creator_color',
  'subject_color',
];

/// What tells one row of the area apart: a folder or a document.
String? documentRowId(Map<String, dynamic> row) {
  final id = row['id'];
  if (id is! int) return null;
  return row.containsKey('original_name') ? '$id' : 'folder:$id';
}

/// A document as the device keeps it.
Map<String, dynamic> documentRow(Map<String, dynamic> row) {
  final kept = {...row};
  _notKept.forEach(kept.remove);
  return kept;
}

class DocumentFolder {
  const DocumentFolder({required this.id, required this.name, this.parentId});

  final int id;
  final String name;
  final int? parentId;

  static DocumentFolder? fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final name = _text(row['name']);
    if (row.containsKey('original_name') || id is! int || name == null) {
      return null;
    }
    final parent = row['parent_id'];
    return DocumentFolder(
      id: id,
      name: name,
      parentId: parent is int ? parent : null,
    );
  }
}

class HouseholdDocument {
  const HouseholdDocument({
    required this.id,
    required this.name,
    required this.originalName,
    this.description,
    this.category = 'other',
    this.visibility = 'family',
    this.allowedMemberIds = const [],
    this.archived = false,
    this.mimeType,
    this.fileSize,
    this.folderId,
    this.createdBy,
    this.creatorName,
    this.createdAt,
    this.updatedAt,
    this.expiresAt,
    this.reminderDays,
    this.subjectId,
    this.subjectName,
    this.dms = DmsLink.none,
    this.backend = 'local',
    this.dmsProvider,
    this.externalUrl,
  });

  final int id;
  final String name;

  /// The name of the file as it was uploaded.
  final String originalName;
  final String? description;
  final String category;

  /// `family`, `restricted` or `private`.
  final String visibility;

  /// Who besides the person who uploaded it sees a `restricted` document.
  final List<int> allowedMemberIds;

  /// Put aside: not in the list of the area, only in its archive.
  final bool archived;
  final String? mimeType;

  /// In bytes.
  final int? fileSize;
  final int? folderId;
  final int? createdBy;
  final String? creatorName;
  final DateTime? createdAt;

  /// When something about it last changed.
  final DateTime? updatedAt;
  final DateTime? expiresAt;

  /// How many days before [expiresAt] the server reminds; `null` for not
  /// at all.
  final int? reminderDays;

  /// Whom the document is about.
  final int? subjectId;
  final String? subjectName;

  /// Whether the document is linked from a DMS.
  final DmsLink dms;

  /// Where the server keeps the file: `local`, `dms`, or a storage of a
  /// third party (`webdav`, `gdrive`).
  final String backend;

  /// The kind of DMS a linked document comes from (`paperless`, `papra`).
  final String? dmsProvider;

  /// The page of the document in its DMS, for a browser. Only for a
  /// document from a DMS, and only an address of the web.
  final Uri? externalUrl;

  /// A row of `/documents`, or `null` for one the app cannot read.
  static HouseholdDocument? fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final name = _text(row['name']);
    final original = _text(row['original_name']);
    if (id is! int || name == null || !row.containsKey('original_name')) {
      return null;
    }
    final size = row['file_size'];
    final folder = row['folder_id'];
    final createdBy = row['created_by'];
    final created = row['created_at'];
    final updated = row['updated_at'];
    final allowed = row['allowed_member_ids'];
    final reminder = row['expiry_reminder_days'];
    final subject = row['subject_user_id'];
    return HouseholdDocument(
      id: id,
      name: name,
      originalName: original ?? name,
      description: _text(row['description']),
      category: _text(row['category']) ?? 'other',
      visibility: _text(row['visibility']) ?? 'family',
      allowedMemberIds: allowed is List
          ? allowed.whereType<int>().toList()
          : const [],
      archived: row['status'] == 'archived',
      mimeType: _text(row['mime_type']),
      fileSize: size is int ? size : null,
      folderId: folder is int ? folder : null,
      createdBy: createdBy is int ? createdBy : null,
      creatorName: _text(row['creator_name']),
      createdAt: created is String ? DateTime.tryParse(created) : null,
      updatedAt: updated is String ? DateTime.tryParse(updated) : null,
      expiresAt: parseDayKey(row['expires_at']),
      reminderDays: reminder is int ? reminder : null,
      subjectId: subject is int ? subject : null,
      subjectName: _text(row['subject_name']),
      dms: row['storage_backend'] != 'dms'
          ? DmsLink.none
          : row['dms_account_id'] is int
          ? DmsLink.linked
          : DmsLink.accountGone,
      // As the web app reads it: older rows name only the provider.
      backend:
          _text(row['storage_backend']) ??
          (row['storage_provider'] == 'external' ? 'dms' : 'local'),
      dmsProvider: _text(row['dms_provider']),
      externalUrl: row['storage_backend'] == 'dms'
          ? webAddress(row['external_url'])
          : null,
    );
  }
}

/// Where a document stands with a DMS.
enum DmsLink {
  /// Kept by the household itself.
  none,

  /// Linked from a DMS; the file comes from there.
  linked,

  /// Linked from a DMS account that was removed: the file is out of reach.
  accountGone,
}

/// [value] as an address a browser opens: `http` or `https` with a host.
/// Anything else (`javascript:`, `data:`, a path) is none, as in the web
/// app.
Uri? webAddress(Object? value) {
  final text = _text(value);
  if (text == null ||
      !RegExp(r'^https?://', caseSensitive: false).hasMatch(text)) {
    return null;
  }
  final uri = Uri.tryParse(text);
  return uri == null || uri.host.isEmpty ? null : uri;
}

String? _text(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

List<DocumentFolder> documentFoldersOf(List<Map<String, dynamic>> rows) => [
  for (final row in rows) ?DocumentFolder.fromRow(row),
];

/// Every document among [rows], archived or not, by name. Rows the app
/// cannot read are left out.
List<HouseholdDocument> allDocumentsOf(List<Map<String, dynamic>> rows) =>
    [for (final row in rows) ?HouseholdDocument.fromRow(row)]..sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });

/// The documents of the area: those among [rows] that are not archived.
List<HouseholdDocument> documentsOf(List<Map<String, dynamic>> rows) => [
  for (final document in allDocumentsOf(rows))
    if (!document.archived) document,
];

/// The documents among [rows] that were put aside.
List<HouseholdDocument> archivedDocumentsOf(List<Map<String, dynamic>> rows) =>
    [
      for (final document in allDocumentsOf(rows))
        if (document.archived) document,
    ];

/// Whether an account may change, archive and delete [document]: with the
/// right to write ([access] `write`), and only what it uploaded itself.
/// The server lets an admin do more, but a device never counts as one.
bool mayManageDocument(
  HouseholdDocument document, {
  required int? userId,
  required String access,
}) => access == 'write' && userId != null && document.createdBy == userId;

/// The document [id] among [rows], archived or not.
HouseholdDocument? documentOf(List<Map<String, dynamic>> rows, int id) {
  for (final row in rows) {
    final document = HouseholdDocument.fromRow(row);
    if (document != null && document.id == id) return document;
  }
  return null;
}

/// The path of every folder by its id: "Versicherungen · Auto". A folder
/// whose parents run in a circle or are missing starts where they end.
Map<int, String> folderPaths(List<DocumentFolder> folders) {
  final byId = {for (final folder in folders) folder.id: folder};
  String pathOf(DocumentFolder folder) {
    final names = <String>[];
    final seen = <int>{};
    DocumentFolder? at = folder;
    while (at != null && seen.add(at.id)) {
      names.insert(0, at.name);
      at = byId[at.parentId];
    }
    return names.join(folderPathSeparator);
  }

  return {for (final folder in folders) folder.id: pathOf(folder)};
}

/// The documents of one folder. [path] is `null` for those in none, or in
/// one the device does not know.
typedef DocumentGroup = ({String? path, List<HouseholdDocument> documents});

/// [documents] by folder: first those in none, then by path.
List<DocumentGroup> documentGroups(
  List<HouseholdDocument> documents,
  Map<int, String> paths,
) {
  final byPath = <String, List<HouseholdDocument>>{};
  final loose = <HouseholdDocument>[];
  for (final document in documents) {
    final path = paths[document.folderId];
    (path == null ? loose : byPath.putIfAbsent(path, () => [])).add(document);
  }
  final ordered = byPath.keys.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return [
    if (loose.isNotEmpty) (path: null, documents: loose),
    for (final path in ordered) (path: path, documents: byPath[path]!),
  ];
}

/// The documents whose name, file name, description, folder or person
/// contain [query].
List<HouseholdDocument> searchDocuments(
  List<HouseholdDocument> documents,
  Map<int, String> paths,
  String query,
) {
  final wanted = query.trim().toLowerCase();
  if (wanted.isEmpty) return documents;
  bool has(String? text) => text != null && text.toLowerCase().contains(wanted);
  return [
    for (final document in documents)
      if (has(document.name) ||
          has(document.originalName) ||
          has(document.description) ||
          has(paths[document.folderId]) ||
          has(document.subjectName))
        document,
  ];
}

enum ExpiryState { expired, soon }

/// That a document has run out or does so soon.
class Expiry {
  const Expiry({required this.day, required this.days, required this.state});

  final DateTime day;

  /// Whole days from today; negative once it has passed.
  final int days;
  final ExpiryState state;
}

/// What there is to say about when [document] runs out, seen from [today];
/// `null` where it does not, or not within thirty days.
Expiry? expiryOf(HouseholdDocument document, DateTime today) {
  final day = document.expiresAt;
  if (day == null) return null;
  final days = daysBetween(today, day);
  if (days > documentAlertDays) return null;
  return Expiry(
    day: day,
    days: days,
    state: days < 0 ? ExpiryState.expired : ExpiryState.soon,
  );
}
