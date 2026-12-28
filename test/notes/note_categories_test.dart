import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/notes/note_failure.dart';
import 'package:yuvomi_mobile/core/notes/notes.dart';

/// How the categories of the notes are read and kept beside the notes, what
/// the list offers to filter by, and what a refusal of the server means.
void main() {
  Map<String, dynamic> category(
    int id,
    String name, {
    bool household = false,
    int place = 0,
  }) => {
    'id': id,
    'name': name,
    'scope': household ? 'household' : 'personal',
    'owner_user_id': household ? null : 1,
    'sort_order': place,
  };

  Map<String, dynamic> note(
    int id, {
    List<Map<String, dynamic>> categories = const [],
    int by = 1,
    int locked = 0,
  }) => {
    'id': id,
    'title': 'Notiz $id',
    'content': 'Text',
    'pinned': 0,
    'created_by': by,
    'updated_at': '2026-11-28T11:0$id:00Z',
    'visibility': 'all',
    'locked': locked,
    'categories': categories,
  };

  final home = category(1, 'Haushalt', household: true);
  final trip = category(3, 'Urlaub', household: true, place: 1);
  final own = category(2, 'Privat');

  test('the answer of the server becomes the rights row and one row per '
      'category, each with its own key', () {
    final rows = noteCategoryRows({
      'data': [
        home,
        own,
        {'name': 'ohne Nummer'},
      ],
      'meta': {'can_manage_household': true},
    });

    expect(
      [for (final row in rows) noteRowId(row)],
      ['category-rights', 'category:1', 'category:2'],
    );
    expect(rows.every(isNoteCategoryRow), isTrue);
    expect(canManageHouseholdCategories(rows), isTrue);
    expect(
      canManageHouseholdCategories(noteCategoryRows({'data': <Object>[]})),
      isFalse,
    );
    expect(canManageHouseholdCategories(noteCategoryRows(null)), isFalse);
  });

  test('the catalogue names those of the household first, then by place, '
      'name and number', () {
    final rows = [
      noteRow(note(1)),
      noteCategoryRow(category(7, 'beta', place: 1)),
      noteCategoryRow(category(6, 'Alpha', place: 1)),
      noteCategoryRow(own),
      noteCategoryRow(trip),
      noteCategoryRow(home),
      noteCategoryRow({'id': 9, 'name': '  '}),
    ];

    expect(
      [for (final c in noteCategoriesOf(rows)) c.name],
      ['Haushalt', 'Urlaub', 'Privat', 'Alpha', 'beta'],
    );
    expect(noteCategoriesOf(rows).first.household, isTrue);
    expect(noteCategoriesOf(rows)[2].household, isFalse);
  });

  test('a category is not a note, and a note with the number of a category '
      'keeps its own key', () {
    final rows = [
      noteCategoryRightsRow(manageHousehold: false),
      noteCategoryRow(home),
      noteRow(note(1, categories: [home])),
    ];

    expect([for (final n in notesOf(rows)) n.id], [1]);
    expect({for (final row in rows) noteRowId(row)}, hasLength(3));
    expect(Note.fromRow(noteCategoryRow(home)), isNull);
  });

  test('a note names its categories with number and kind, without those '
      'the app cannot read', () {
    final read = Note.fromRow(
      noteRow(
        note(
          1,
          categories: [
            home,
            own,
            {'id': 'x', 'name': 'kaputt'},
          ],
        ),
      ),
    )!;

    expect(read.categories, [
      const NoteCategory(id: 1, name: 'Haushalt', household: true),
      const NoteCategory(id: 2, name: 'Privat'),
    ]);
    expect(read.categoryIds, {1, 2});
    expect(NoteDraft.of(read).categoryIds, {1, 2});
  });

  group('the filter', () {
    final notes = notesOf([
      noteRow(note(1, categories: [home, own])),
      noteRow(note(2, categories: [home])),
      noteRow(note(3)),
    ]);
    final catalogue = noteCategoriesOf([
      noteCategoryRow(home),
      noteCategoryRow(trip),
      noteCategoryRow(own),
    ]);

    test('shows the notes that carry every category chosen', () {
      List<int> ids(Set<int> chosen) =>
          [for (final n in notesWithCategories(notes, chosen)) n.id]..sort();

      expect(ids({}), [1, 2, 3]);
      expect(ids({1}), [1, 2]);
      expect(ids({1, 2}), [1]);
      expect(ids({3}), isEmpty);
    });

    test('offers the categories a note carries, and one chosen as long as '
        'it is in the catalogue', () {
      List<String> offered(Set<int> chosen) => [
        for (final c in filterCategories(catalogue, notes, chosen)) c.name,
      ];

      expect(offered({}), ['Haushalt', 'Privat']);
      expect(offered({3}), ['Haushalt', 'Urlaub', 'Privat']);
      expect(offered({99}), ['Haushalt', 'Privat']);
      expect(filterCategories(catalogue, const [], const {}), isEmpty);
    });
  });

  test('an account that may write sorts every note into categories but one '
      'somebody else locked', () {
    bool may(Map<String, dynamic> row, {String access = 'write'}) => noteRights(
      Note.fromRow(noteRow(row))!,
      userId: 1,
      access: access,
      editOthers: false,
    ).canCategorize;

    expect(may(note(1)), isTrue);
    expect(may(note(2, locked: 1)), isTrue);
    expect(may(note(3, by: 4)), isTrue);
    expect(may(note(4, by: 4, locked: 1)), isFalse);
    expect(may(note(1), access: 'read'), isFalse);
  });

  group('a refusal', () {
    ApiException refusal(int status, [String? reason]) => ApiException(
      switch (status) {
        403 => ApiErrorKind.forbidden,
        404 => ApiErrorKind.notFound,
        _ => ApiErrorKind.rejected,
      },
      statusCode: status,
      reason: reason,
    );

    test('names a name that is taken, a category that is gone and one of '
        'the chosen ones that is gone', () {
      expect(
        noteFailureOf(refusal(409, 'category_exists')),
        NoteFailure.nameTaken,
      );
      expect(
        noteFailureOf(refusal(404, 'notes_category_not_found')),
        NoteFailure.categoryGone,
      );
      expect(
        noteFailureOf(refusal(400, 'notes_selected_category_not_found')),
        NoteFailure.categoryMissing,
      );
      expect(noteFailureOf(refusal(404)), NoteFailure.gone);
    });

    test('without a reason means the categories of the household, for a '
        'category only', () {
      expect(noteCategoryFailureOf(refusal(403)), NoteFailure.householdRefused);
      expect(
        noteCategoryFailureOf(refusal(403, 'module_read_only')),
        NoteFailure.readOnly,
      );
      expect(noteFailureOf(refusal(403)), isNot(NoteFailure.householdRefused));
    });
  });
}
