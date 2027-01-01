import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/notes/notes.dart';

/// How the rows of the notes are read, ordered and searched, what counts as
/// an entry of a checklist and what an account may do with a note.
void main() {
  Map<String, dynamic> row(
    int id,
    String content, {
    String? title,
    int pinned = 0,
    String at = '2026-11-28T11:00:00Z',
    int by = 1,
    bool private = false,
    int locked = 0,
    List<String> categories = const [],
  }) => {
    'id': id,
    'title': title,
    'content': content,
    'color': '#4FC3F7',
    'pinned': pinned,
    'created_by': by,
    'creator_name': 'Person $by',
    'creator_avatar': 'data:image/png;base64,AAAA',
    'updated_at': at,
    'visibility': private ? 'private' : 'all',
    'locked': locked,
    'categories': [
      for (final (index, name) in categories.indexed)
        {
          'id': index + 1,
          'name': name,
          'scope': 'household',
          'owner_user_id': null,
          'sort_order': index,
        },
    ],
  };

  test('a row is read into a note and kept without the picture', () {
    final kept = noteRow(
      row(
        7,
        'Text',
        title: ' Titel ',
        pinned: 1,
        private: true,
        locked: 1,
        categories: ['Haushalt'],
      ),
    );
    expect(kept.containsKey('creator_avatar'), isFalse);
    expect(noteRowId(kept), '7');
    final note = Note.fromRow(kept)!;
    expect(note.title, 'Titel');
    expect((note.pinned, note.private, note.locked), (true, true, true));
    expect(note.categories, [
      const NoteCategory(id: 1, name: 'Haushalt', household: true),
    ]);
    expect(note.categoryIds, {1});
    expect(note.updatedAt, DateTime.utc(2026, 11, 28, 11));
    expect(note.creatorName, 'Person 1');
  });

  test('rows the app cannot read are left out', () {
    final notes = notesOf([
      {'id': 'x', 'content': 'a'},
      {'id': 2, 'content': null},
      row(3, 'bleibt'),
    ]);
    expect([for (final n in notes) n.id], [3]);
  });

  test('the pinned notes come first, then the one changed last', () {
    final notes = notesOf([
      row(1, 'alt, angepinnt', pinned: 1, at: '2026-11-01T08:00:00Z'),
      row(2, 'neu', at: '2026-11-28T10:00:00Z'),
      row(3, 'neuer', at: '2026-11-28T11:00:00Z'),
    ]);
    expect([for (final n in notes) n.id], [1, 3, 2]);
  });

  test('the search looks into title, text and categories, whatever the '
      'case', () {
    final notes = notesOf([
      row(1, 'Name: Gast\nPasswort: sommer', title: 'WLAN Gäste'),
      row(2, '- [ ] Pässe', title: 'Packliste', categories: ['Urlaub']),
      row(3, 'Schuhe aus'),
    ]);
    List<int> found(String query) => [
      for (final n in searchNotes(notes, query)) n.id,
    ];
    expect(found('pass'), [1]);
    expect(found('PACK'), [2]);
    expect(found('urlaub'), [2]);
    expect(found('  '), hasLength(3));
    expect(found('gibt es nicht'), isEmpty);
  });

  group('a tick written on the device', () {
    const text = 'Vor dem Urlaub:\n- [ ] Pass\r\n  * [X] Karte\n\nEnde';

    test('changes the sign in the box and nothing else', () {
      expect(
        noteWithCheck(text, 1, true),
        'Vor dem Urlaub:\n- [x] Pass\r\n  * [X] Karte\n\nEnde',
      );
      expect(
        noteWithCheck(text, 2, false),
        'Vor dem Urlaub:\n- [ ] Pass\r\n  * [ ] Karte\n\nEnde',
      );
    });

    test('leaves an entry that already stands so as it is written', () {
      expect(noteWithCheck(text, 1, false), text);
      expect(noteWithCheck(text, 2, true), text);
    });

    test('is none for a line that is no entry and for one that is not '
        'there', () {
      expect(noteWithCheck(text, 0, true), isNull);
      expect(noteWithCheck(text, 3, true), isNull);
      expect(noteWithCheck(text, 4, true), isNull);
      expect(noteWithCheck(text, 5, true), isNull);
      expect(noteWithCheck(text, -1, true), isNull);
      expect(noteWithCheck('', 0, true), isNull);
    });

    test('counts the lines as the list of lines does', () {
      for (final line in noteLines(text)) {
        final ticked = noteWithCheck(text, line.index, true);
        expect(ticked == null, line.checked == null, reason: line.raw);
      }
      expect(noteWithCheck('- [ ] nur eine', 0, true), '- [x] nur eine');
      expect(noteWithCheck('a\r- [ ] b\r', 1, true), 'a\r- [x] b\r');
    });
  });

  group('who wrote the notes', () {
    Map<String, dynamic> by(int id, int? user, String? name, {String? color}) =>
        {
          ...row(id, 'Text'),
          'created_by': user,
          'creator_name': name,
          'creator_color': color,
        };

    test('a note names the colour of who wrote it', () {
      final note = Note.fromRow(by(1, 4, 'Kind', color: '#34C759'))!;
      expect(
        (note.createdBy, note.creatorName, note.creatorColor),
        (4, 'Kind', '#34C759'),
      );
    });

    test('everybody stands once, by name, and two accounts of one name '
        'stay two', () {
      final notes = notesOf([
        by(1, 4, 'Kind', color: '#34C759'),
        by(2, 1, 'dev Admin', color: '#FF2D55'),
        by(3, 4, 'Kind', color: '#34C759'),
        by(4, 7, 'Kind'),
        by(5, null, 'Gast'),
        by(6, null, null),
      ]);

      expect(noteCreators(notes), const [
        NoteCreator(key: 1, name: 'dev Admin', color: '#FF2D55'),
        NoteCreator(key: 'Gast', name: 'Gast'),
        NoteCreator(key: 4, name: 'Kind', color: '#34C759'),
        NoteCreator(key: 7, name: 'Kind'),
      ]);
    });

    test('the filter leaves the notes of one writer, all where nobody is '
        'chosen', () {
      final notes = notesOf([
        by(1, 4, 'Kind'),
        by(2, 1, 'Dev Admin'),
        by(3, 4, 'Kind'),
        by(4, null, 'Gast'),
        by(5, null, null),
      ]);
      List<int> ids(Object? creator) =>
          [for (final n in notesByCreator(notes, creator)) n.id]..sort();

      expect(ids(null), [1, 2, 3, 4, 5]);
      expect(ids(4), [1, 3]);
      expect(ids(1), [2]);
      expect(ids('Gast'), [4]);
      expect(ids(99), isEmpty);
    });
  });

  test('an entry of a checklist is a list sign, a box and a text, '
      'however far in it stands', () {
    final lines = noteLines(
      'Für den Urlaub:\r\n- [ ] Pässe\n   * [x] Sonnencreme\r+ [X]  Kabel\n'
      '\t  - [ ] weit eingerückt\n- [ ]\n-[ ] ohne Abstand\n',
    );
    expect(
      [for (final l in lines) (l.index, l.checked, l.text)],
      [
        (0, null, 'Für den Urlaub:'),
        (1, false, 'Pässe'),
        (2, true, 'Sonnencreme'),
        (3, true, 'Kabel'),
        (4, false, 'weit eingerückt'),
        (5, null, '- [ ]'),
        (6, null, '-[ ] ohne Abstand'),
        (7, null, ''),
      ],
    );
    expect(lines[2].raw, '   * [x] Sonnencreme');
    expect(
      [
        for (final l in lines)
          if (deepChecklistLine(l.raw)) l.index,
      ],
      [4],
    );
  });

  test('a note has an entry only a newer server ticks where one stands more '
      'than three spaces in', () {
    expect(hasDeepChecklistLine('- [ ] a\n   - [ ] b\n      - c'), isFalse);
    expect(hasDeepChecklistLine('- [ ] a\r\n    - [ ] b'), isTrue);
    expect(hasDeepChecklistLine('\t- [x] a'), isTrue);
  });

  test('ticking an entry further in changes nothing but its box', () {
    expect(
      noteWithCheck('- [ ] a\n\t- [ ] b\n', 1, true),
      '- [ ] a\n\t- [x] b\n',
    );
  });

  group('what the account may do', () {
    final own = Note.fromRow(row(1, 'a'))!;
    final ownLocked = Note.fromRow(row(2, 'a', locked: 1))!;
    final foreign = Note.fromRow(row(3, 'a', by: 4))!;
    final foreignLocked = Note.fromRow(row(4, 'a', by: 4, locked: 1))!;

    (bool, bool, bool, bool) rights(
      Note note, {
      String access = 'write',
      bool editOthers = true,
    }) {
      final r = noteRights(
        note,
        userId: 1,
        access: access,
        editOthers: editOthers,
      );
      return (r.canCheck, r.canEdit, r.canSetPrivate, r.canSetLock);
    }

    test('everything with its own notes, locked or not', () {
      expect(rights(own), (true, true, true, true));
      expect(rights(ownLocked, editOthers: false), (true, true, true, true));
    });

    test('change those of others where it may, never who sees them or '
        'whether they are locked', () {
      expect(rights(foreign), (true, true, false, false));
    });

    test('only tick those of others where it may not change them', () {
      expect(rights(foreign, editOthers: false), (true, false, false, false));
    });

    test('nothing with a note somebody else locked', () {
      expect(rights(foreignLocked), (false, false, false, false));
    });

    test('nothing with the right to read only', () {
      expect(rights(own, access: 'read'), (false, false, false, false));
    });
  });

  test('a draft needs a text of at most 5000 signs and a title of at most '
      '200', () {
    expect(const NoteDraft(content: ' \n ').fault, NoteDraftFault.empty);
    expect(NoteDraft(content: 'a' * 5001).fault, NoteDraftFault.tooLong);
    expect(
      NoteDraft(content: 'a', title: 't' * 201).fault,
      NoteDraftFault.titleTooLong,
    );
    expect(NoteDraft(content: ' ${'a' * 5000} ').fault, isNull);
  });
}
