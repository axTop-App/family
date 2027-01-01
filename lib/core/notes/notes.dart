// The notes of the household as the device shows them: a row of the server
// read into a note, their order, the search, the lines of a checklist and
// what the account may do with a note.

import 'note_categories.dart';

export 'note_categories.dart';

/// The name of the area, on the server and in the rows on the device.
const notesArea = 'notes';

const noteTitleMax = 200;
const noteContentMax = 5000;

/// The colours the web app offers for a note, the first for a new one.
const noteColors = [
  '#EFE3BE',
  '#E7D2A9',
  '#D2DEC6',
  '#C7DED9',
  '#CAD8E4',
  '#D8D0E2',
  '#EBD1C2',
  '#FBFAF7',
];

/// What tells one row of the area apart: a note by its number, a category
/// and the rights row by their own keys.
String? noteRowId(Map<String, dynamic> row) {
  if (isNoteCategoryRow(row)) return noteCategoryRowKey(row);
  final id = row['id'];
  return id is int ? '$id' : null;
}

/// A note as the device keeps it: without the picture of who wrote it.
Map<String, dynamic> noteRow(Map<String, dynamic> row) =>
    {...row}..remove('creator_avatar');

class Note {
  const Note({
    required this.id,
    required this.content,
    this.title,
    this.color,
    this.pinned = false,
    this.private = false,
    this.locked = false,
    this.createdBy,
    this.creatorName,
    this.creatorColor,
    this.updatedAt,
    this.categories = const [],
  });

  final int id;
  final String? title;
  final String content;
  final String? color;
  final bool pinned;

  /// Only who wrote it sees it.
  final bool private;

  /// Only who wrote it changes it.
  final bool locked;
  final int? createdBy;
  final String? creatorName;

  /// The colour of who wrote it, as the household shows the person.
  final String? creatorColor;
  final DateTime? updatedAt;

  /// Its categories as far as the account sees them, in the order of the
  /// server.
  final List<NoteCategory> categories;

  /// The numbers of [categories].
  Set<int> get categoryIds => {for (final category in categories) category.id};

  /// A row of `/notes`, or `null` for one the app cannot read and for a
  /// row of the area that is no note.
  static Note? fromRow(Map<String, dynamic> row) {
    if (isNoteCategoryRow(row)) return null;
    final id = row['id'];
    final content = row['content'];
    if (id is! int || content is! String) return null;
    final createdBy = row['created_by'];
    final updated = row['updated_at'];
    final categories = row['categories'];
    return Note(
      id: id,
      title: _text(row['title']),
      content: content,
      color: _text(row['color']),
      pinned: _flag(row['pinned']),
      private: row['visibility'] == 'private',
      locked: _flag(row['locked']),
      createdBy: createdBy is int ? createdBy : null,
      creatorName: _text(row['creator_name']),
      creatorColor: _text(row['creator_color']),
      updatedAt: updated is String ? DateTime.tryParse(updated) : null,
      categories: [
        if (categories is List)
          for (final category in categories) ?NoteCategory.fromRow(category),
      ],
    );
  }
}

String? _text(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

bool _flag(Object? value) => value == true || value == 1;

/// The notes among [rows]: the pinned ones first, then the one changed
/// last. Rows the app cannot read are left out.
List<Note> notesOf(List<Map<String, dynamic>> rows) {
  final notes = [for (final row in rows) ?Note.fromRow(row)];
  final never = DateTime.utc(0);
  notes.sort((a, b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    final byChange = (b.updatedAt ?? never).compareTo(a.updatedAt ?? never);
    return byChange != 0 ? byChange : b.id.compareTo(a.id);
  });
  return notes;
}

/// The notes whose title, text or categories contain [query].
List<Note> searchNotes(List<Note> notes, String query) {
  final wanted = query.trim().toLowerCase();
  if (wanted.isEmpty) return notes;
  bool has(String? text) => text != null && text.toLowerCase().contains(wanted);
  return [
    for (final note in notes)
      if (has(note.title) ||
          has(note.content) ||
          note.categories.any((category) => has(category.name)))
        note,
  ];
}

/// The notes that carry every one of the categories [chosen]; all of them
/// where none is chosen.
List<Note> notesWithCategories(List<Note> notes, Set<int> chosen) =>
    chosen.isEmpty
    ? notes
    : [
        for (final note in notes)
          if (note.categoryIds.containsAll(chosen)) note,
      ];

/// Somebody who wrote one of the notes the account sees.
class NoteCreator {
  const NoteCreator({required this.key, required this.name, this.color});

  /// The number of the account; the name where the server names none.
  final Object key;
  final String name;
  final String? color;

  @override
  bool operator ==(Object other) =>
      other is NoteCreator &&
      other.key == key &&
      other.name == name &&
      other.color == color;

  @override
  int get hashCode => Object.hash(key, name, color);

  @override
  String toString() => 'NoteCreator($key, $name, $color)';
}

/// What tells the writers of two notes apart; `null` for a note without a
/// name on it.
Object? noteCreatorKey(Note note) =>
    note.creatorName == null ? null : (note.createdBy ?? note.creatorName);

/// Who wrote [notes], everybody once, by name. Two accounts of the same
/// name stay two.
List<NoteCreator> noteCreators(List<Note> notes) {
  final found = <Object, NoteCreator>{};
  for (final note in notes) {
    final key = noteCreatorKey(note);
    if (key == null) continue;
    found.putIfAbsent(
      key,
      () => NoteCreator(
        key: key,
        name: note.creatorName!,
        color: note.creatorColor,
      ),
    );
  }
  return found.values.toList()..sort((a, b) {
    final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
    return byName != 0 ? byName : '${a.key}'.compareTo('${b.key}');
  });
}

/// The notes [creator] wrote; all of them where nobody is chosen.
List<Note> notesByCreator(List<Note> notes, Object? creator) => creator == null
    ? notes
    : [
        for (final note in notes)
          if (noteCreatorKey(note) == creator) note,
      ];

/// What the list offers to filter by: the categories of [catalogue] that
/// one of [notes] carries, and those [chosen] as long as there are such.
List<NoteCategory> filterCategories(
  List<NoteCategory> catalogue,
  List<Note> notes,
  Set<int> chosen,
) {
  final used = {for (final note in notes) ...note.categoryIds};
  return [
    for (final category in catalogue)
      if (used.contains(category.id) || chosen.contains(category.id)) category,
  ];
}

/// One line of a note: text, or an entry of a checklist.
class NoteLine {
  const NoteLine({
    required this.index,
    required this.raw,
    required this.text,
    this.checked,
  });

  /// The number of the line as the server counts it, from 0.
  final int index;

  /// The line as it is written, which the server wants named when it is
  /// ticked.
  final String raw;

  /// What the line says: all of it, or what follows the box.
  final String text;

  /// `null` for a line that is no entry of a checklist.
  final bool? checked;
}

// The rule of the web app (`public/shared/markdown-checklist.ts`).
/// An entry of a checklist: the rule the server writes a tick back by. The
/// room in front says how deep it stands.
final noteChecklistLine = RegExp(r'^[ \t]*[-*+]\s+\[([ xX])\]\s+(.*)$');

/// The entries every server ticks. One set further in is an entry only since
/// v2.104.0; before, the server answers that the line is none.
final _shallowEntry = RegExp(r'^ {0,3}[-*+]');

/// Whether ticking the line [raw] of a checklist takes v2.104.0.
bool deepChecklistLine(String raw) =>
    noteChecklistLine.hasMatch(raw) && !_shallowEntry.hasMatch(raw);

/// Whether [content] has an entry only a newer server ticks.
bool hasDeepChecklistLine(String content) =>
    content.split(noteLineEnd).any(deepChecklistLine);

/// Where a line of a note ends, as the server counts the lines.
final noteLineEnd = RegExp(r'\r\n|\n|\r');

List<NoteLine> noteLines(String content) {
  final lines = content.split(noteLineEnd);
  return [
    for (final (index, raw) in lines.indexed)
      if (noteChecklistLine.firstMatch(raw) case final match?)
        NoteLine(
          index: index,
          raw: raw,
          text: match[2]!,
          checked: match[1] != ' ',
        )
      else
        NoteLine(index: index, raw: raw, text: raw),
  ];
}

// The same rule cut in three, so that the sign in the box can change
// without the rest of the line being written anew.
final _checklistParts = RegExp(r'^([ \t]*[-*+]\s+\[)([ xX])(\]\s+.*)$');

/// [content] with the entry of a checklist in line [index] ticked or
/// cleared, written as the server writes it: nothing but the sign in the
/// box changes, and every line keeps its end. The text as it is where the
/// entry already stands so; `null` where the line is no entry.
String? noteWithCheck(String content, int index, bool checked) {
  if (index < 0) return null;
  var start = 0;
  var line = 0;
  int? end;
  for (final match in noteLineEnd.allMatches(content)) {
    if (line == index) {
      end = match.start;
      break;
    }
    start = match.end;
    line++;
  }
  if (line != index) return null;
  final stop = end ?? content.length;
  final parts = _checklistParts.firstMatch(content.substring(start, stop));
  if (parts == null) return null;
  if ((parts[2] != ' ') == checked) return content;
  return content.replaceRange(
    start,
    stop,
    '${parts[1]}${checked ? 'x' : ' '}${parts[3]}',
  );
}

/// What the account may do with a note. The server decides; this only says
/// what is worth offering.
class NoteRights {
  const NoteRights({
    this.canCheck = false,
    this.canEdit = false,
    this.canSetPrivate = false,
    this.canSetLock = false,
    this.canCategorize = false,
  });

  /// Tick entries of its checklist.
  final bool canCheck;

  /// Change, pin and delete it.
  final bool canEdit;

  /// Decide who sees it.
  final bool canSetPrivate;

  /// Lock it against changes by others, and lift that again.
  final bool canSetLock;

  /// Say which categories it belongs to. Open to everybody who may write,
  /// like ticking: it only sorts the note, it does not rewrite it.
  final bool canCategorize;
}

/// [access] is the account's right on the notes (`write`, `read`, `none`),
/// [editOthers] whether it may change what others wrote. A device never
/// counts as admin, so a lock holds for every account but the writer's.
NoteRights noteRights(
  Note note, {
  required int userId,
  required String access,
  required bool editOthers,
}) {
  if (access != 'write') return const NoteRights();
  final own = note.createdBy == userId;
  return NoteRights(
    canCheck: own || !note.locked,
    canEdit: own || (editOthers && !note.locked),
    canSetPrivate: own,
    canSetLock: own,
    canCategorize: own || !note.locked,
  );
}

/// What a form holds of a note.
class NoteDraft {
  const NoteDraft({
    this.title = '',
    this.content = '',
    this.color,
    this.private = false,
    this.locked = false,
    this.categoryIds = const {},
  });

  factory NoteDraft.of(Note note) => NoteDraft(
    title: note.title ?? '',
    content: note.content,
    color: note.color,
    private: note.private,
    locked: note.locked,
    categoryIds: note.categoryIds,
  );

  final String title;
  final String content;

  /// `null` leaves the colour to the server.
  final String? color;
  final bool private;

  /// Only who wrote it changes it, ticks its entries, pins or deletes it.
  final bool locked;

  /// The categories it belongs to, of those the account sees.
  final Set<int> categoryIds;

  /// Why the draft cannot be saved, or `null`.
  NoteDraftFault? get fault {
    if (content.trim().isEmpty) return NoteDraftFault.empty;
    if (content.trim().length > noteContentMax) return NoteDraftFault.tooLong;
    if (title.trim().length > noteTitleMax) return NoteDraftFault.titleTooLong;
    return null;
  }
}

enum NoteDraftFault { empty, tooLong, titleTooLong }
