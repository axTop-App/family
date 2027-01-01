import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/notes/note_failure.dart';
import 'package:yuvomi_mobile/core/notes/note_writer.dart';
import 'package:yuvomi_mobile/core/notes/notes.dart';

import '../support/fake_server.dart';

/// Changing notes on the server, and what every refusal sets in motion.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late AreaStore store;
  late NoteWriter writer;
  var refreshed = 0;
  var rights = 0;
  var ended = 0;

  /// Brings the device in line with the server, as a sync does.
  Future<void> pull() async {
    final api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    final catalogue = await api.get('/notes/categories');
    final answer = await api.get('/notes') as Map;
    await store.replace(notesArea, [
      ...noteCategoryRows(catalogue),
      for (final row in answer['data'] as List)
        noteRow(row as Map<String, dynamic>),
    ], idOf: noteRowId);
  }

  Future<List<Note>> held() async => notesOf(await store.read(notesArea));
  Future<List<NoteCategory>> catalogue() async =>
      noteCategoriesOf(await store.read(notesArea));
  Future<NoteCategory> category(int id) async =>
      (await catalogue()).firstWhere((c) => c.id == id);
  List<int> onServer(int noteId) => List.of(
    server.notes.firstWhere((n) => n['id'] == noteId)['category_ids']
        as List<int>,
  )..sort();
  Future<Note> note(int id) async =>
      (await held()).firstWhere((n) => n.id == id);

  late int list;
  late int wishes;
  late int rules;

  setUp(() async {
    refreshed = rights = ended = 0;
    server = FakeServer()..clock = () => DateTime.utc(2026, 11, 28, 13);
    db = AppDatabase(NativeDatabase.memory());
    store = AreaStore(db);
    writer = NoteWriter(
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
      store: store,
      refresh: () async => refreshed++,
      refreshRights: () async => rights++,
      sessionEnded: () async => ended++,
    );
    list = server.addNote(
      'Für den Urlaub:\n- [ ] Pässe\n- [x] Sonnencreme',
      title: 'Packliste',
    );
    wishes = server.addNote('- [ ] Lego', title: 'Wunschzettel', by: 4, at: 1);
    rules = server.addNote('1. Schuhe aus', by: 4, locked: true, at: 2);
    await pull();
  });

  tearDown(() => db.close());

  group('ticking', () {
    test('an entry is ticked on the server and the device holds what the '
        'server answers', () async {
      final packing = await note(list);
      final line = noteLines(packing.content)[1];

      expect(await writer.check(packing, line, true), isNull);

      expect(server.bodies['PATCH /notes/$list/check'], {
        'line': 1,
        'checked': true,
        'expect': '- [ ] Pässe',
      });
      expect(
        (await note(list)).content,
        'Für den Urlaub:\n- [x] Pässe\n- [x] Sonnencreme',
      );
      expect(refreshed, 1);
    });

    test('an entry far in is ticked since v2.104.0; before, the server says '
        'the line is none', () async {
      final id = server.addNote('- [ ] Koffer\n    - [ ] Hemd', at: 3);
      await pull();
      final far = await note(id);
      final line = noteLines(far.content)[1];

      server.version = '2.95.0';
      expect(await writer.check(far, line, true), NoteFailure.changed);
      expect((await note(id)).content, far.content);

      server.version = '2.104.0';
      expect(await writer.check(far, line, true), isNull);
      expect((await note(id)).content, '- [ ] Koffer\n    - [x] Hemd');
    });

    test('works on a note of somebody else the account may not '
        'change', () async {
      server.notesEditOthers = false;
      final theirs = await note(wishes);

      expect(
        await writer.check(theirs, noteLines(theirs.content).first, true),
        isNull,
      );
      expect((await note(wishes)).content, '- [x] Lego');
    });

    test('a text that changed in the meantime is said and read '
        'again', () async {
      final packing = await note(list);
      final line = noteLines(packing.content)[1];
      server.notes.first['content'] = 'Für den Urlaub:\n- [ ] Ausweise';

      expect(await writer.check(packing, line, true), NoteFailure.changed);
      expect(refreshed, 1);
      expect((await note(list)).content, contains('Pässe'));
    });

    test('a locked note of somebody else refuses', () async {
      server.notes[2]['content'] = '- [ ] Schuhe aus';
      await pull();
      final locked = await note(rules);

      expect(
        await writer.check(locked, noteLines(locked.content).first, true),
        NoteFailure.locked,
      );
      expect(refreshed, 1);
    });

    test('without a connection nothing changes', () async {
      final packing = await note(list);
      server.offline = true;

      expect(
        await writer.check(packing, noteLines(packing.content)[1], true),
        NoteFailure.offline,
      );
      expect((await note(list)).content, contains('- [ ] Pässe'));
      expect(refreshed, 0);
    });
  });

  group('filing', () {
    test('a new note reaches the server and the device', () async {
      const draft = NoteDraft(
        title: ' Einkauf ',
        content: ' Milch \n',
        color: '#D2DEC6',
      );

      expect(await writer.create(draft, key: 'k1'), isNull);

      expect(server.bodies['POST /notes'], {
        'title': 'Einkauf',
        'content': 'Milch',
        'color': '#D2DEC6',
        'visibility': 'all',
        'locked': false,
      });
      final created = (await held()).firstWhere((n) => n.title == 'Einkauf');
      expect(created.content, 'Milch');
      expect(created.private, isFalse);
    });

    test('a note filed as locked is locked on the server and the '
        'device', () async {
      await writer.create(
        const NoteDraft(content: 'Hausregeln', locked: true),
        key: 'k-lock',
      );

      expect(server.bodies['POST /notes']!['locked'], isTrue);
      expect(server.notes.last['locked'], 1);
      expect(
        (await held()).firstWhere((n) => n.content == 'Hausregeln').locked,
        isTrue,
      );
    });

    test('a note only for the person is filed as private', () async {
      await writer.create(
        const NoteDraft(content: 'Geschenkidee', private: true),
        key: 'k2',
      );

      expect(server.notes.last['visibility'], 'private');
      expect(
        (await held()).firstWhere((n) => n.private).content,
        'Geschenkidee',
      );
    });

    test('where no answer came, the same try again files the note '
        'once', () async {
      const draft = NoteDraft(content: 'Einmal');
      server.unanswered.add((method: 'POST', path: '/notes'));

      expect(await writer.create(draft, key: 'k3'), NoteFailure.unanswered);
      expect(refreshed, 1);
      expect(await writer.create(draft, key: 'k3'), isNull);

      expect(server.notes.where((n) => n['content'] == 'Einmal'), hasLength(1));
      expect((await held()).where((n) => n.content == 'Einmal'), hasLength(1));
    });

    test('a text the server does not take is said', () async {
      server.wrongOnPurpose = true;
      expect(
        await writer.create(NoteDraft(content: 'a' * 5001), key: 'k4'),
        NoteFailure.invalid,
      );
    });

    test('an account that may only read is told so and its rights are read '
        'again', () async {
      server.areaAccess['notes'] = 'read';

      expect(
        await writer.create(const NoteDraft(content: 'a'), key: 'k5'),
        NoteFailure.readOnly,
      );
      expect(rights, 1);
    });
  });

  group('changing', () {
    test('title, text and colour are written, who sees it only where the '
        'account decides that', () async {
      final packing = await note(list);

      expect(
        await writer.update(
          packing,
          const NoteDraft(
            title: 'Packliste Sommer',
            content: '- [ ] Pässe',
            color: '#CAD8E4',
            private: true,
          ),
          setPrivate: true,
          setLock: true,
        ),
        isNull,
      );
      final changed = await note(list);
      expect(changed.title, 'Packliste Sommer');
      expect(changed.content, '- [ ] Pässe');
      expect(changed.color, '#CAD8E4');
      expect(changed.private, isTrue);

      final theirs = await note(wishes);
      await writer.update(
        theirs,
        const NoteDraft(title: 'Wünsche', content: '- [ ] Lego'),
        setPrivate: false,
        setLock: false,
      );
      expect(
        server.bodies['PUT /notes/$wishes']!.containsKey('visibility'),
        isFalse,
      );
      expect((await note(wishes)).title, 'Wünsche');
    });

    test('who wrote a note locks it and lifts the lock again', () async {
      final packing = await note(list);

      expect(
        await writer.update(
          packing,
          NoteDraft(content: packing.content, locked: true),
          setPrivate: true,
          setLock: true,
        ),
        isNull,
      );
      expect(server.bodies['PUT /notes/$list']!['locked'], isTrue);
      expect((await note(list)).locked, isTrue);

      await writer.update(
        await note(list),
        NoteDraft(content: packing.content),
        setPrivate: true,
        setLock: true,
      );
      expect(server.bodies['PUT /notes/$list']!['locked'], isFalse);
      expect((await note(list)).locked, isFalse);
    });

    test('the lock of a note of somebody else is not sent', () async {
      final theirs = await note(wishes);

      expect(
        await writer.update(
          theirs,
          const NoteDraft(content: '- [ ] Lego Technic', locked: true),
          setPrivate: false,
          setLock: false,
        ),
        isNull,
      );
      expect(
        server.bodies['PUT /notes/$wishes']!.containsKey('locked'),
        isFalse,
      );
      final changed = await note(wishes);
      expect(changed.content, '- [ ] Lego Technic');
      expect(changed.locked, isFalse);
    });

    test('a lock on a note of somebody else is refused and the rights are '
        'read again', () async {
      final theirs = await note(wishes);

      expect(
        await writer.update(
          theirs,
          const NoteDraft(content: '- [ ] Lego', locked: true),
          setPrivate: false,
          setLock: true,
        ),
        NoteFailure.notOwner,
      );
      expect(rights, 1);
      expect((await note(wishes)).locked, isFalse);
    });

    test('a note somebody else locked in the meantime refuses, and the '
        'notes are read again', () async {
      final theirs = await note(wishes);
      server.notes.firstWhere((n) => n['id'] == wishes)['locked'] = 1;

      expect(
        await writer.update(
          theirs,
          const NoteDraft(content: 'x'),
          setPrivate: false,
          setLock: false,
        ),
        NoteFailure.locked,
      );
      expect(refreshed, 1);
      expect((await note(wishes)).content, '- [ ] Lego');
    });

    test('an emptied title is taken away', () async {
      final packing = await note(list);

      await writer.update(
        packing,
        NoteDraft(content: packing.content),
        setPrivate: true,
        setLock: true,
      );

      expect(server.bodies['PUT /notes/$list']!['title'], '');
      expect((await note(list)).title, isNull);
    });

    test('a note of somebody else the account may not change refuses and '
        'the rights are read again', () async {
      server.notesEditOthers = false;
      final theirs = await note(wishes);

      expect(
        await writer.update(
          theirs,
          const NoteDraft(content: 'x'),
          setPrivate: false,
          setLock: false,
        ),
        NoteFailure.notOwner,
      );
      expect(rights, 1);
      expect((await note(wishes)).content, '- [ ] Lego');
    });

    test('a note that is gone is taken off the device', () async {
      final packing = await note(list);
      server.notes.removeWhere((n) => n['id'] == list);

      expect(
        await writer.update(
          packing,
          const NoteDraft(content: 'x'),
          setPrivate: true,
          setLock: true,
        ),
        NoteFailure.gone,
      );
      expect((await held()).map((n) => n.id), isNot(contains(list)));
    });

    test('a sign-in that ended is passed on', () async {
      final packing = await note(list);
      server.credential = 'other';

      expect(
        await writer.update(
          packing,
          const NoteDraft(content: 'x'),
          setPrivate: true,
          setLock: true,
        ),
        NoteFailure.signedOut,
      );
      expect(ended, 1);
    });

    test('an error of the server changes nothing', () async {
      final packing = await note(list);
      server.failures.add((method: 'PUT', path: '/notes/', status: 503));

      expect(
        await writer.update(
          packing,
          const NoteDraft(content: 'x'),
          setPrivate: true,
          setLock: true,
        ),
        NoteFailure.temporary,
      );
      expect(refreshed, 0);
    });
  });

  group('pinning and deleting', () {
    test('the pin is switched and taken from the answer', () async {
      expect(await writer.togglePin(await note(list)), isNull);
      expect((await note(list)).pinned, isTrue);
      expect((await held()).first.id, list);

      expect(await writer.togglePin(await note(list)), isNull);
      expect((await note(list)).pinned, isFalse);
    });

    test('a deleted note is gone from the server and the device', () async {
      expect(await writer.delete(await note(list)), isNull);

      expect(server.notes.map((n) => n['id']), isNot(contains(list)));
      expect((await held()).map((n) => n.id), isNot(contains(list)));
      expect(refreshed, 1);
    });

    test('deleting a note somebody else deleted says so and takes it off '
        'the device', () async {
      final packing = await note(list);
      server.notes.removeWhere((n) => n['id'] == list);

      expect(await writer.delete(packing), NoteFailure.gone);
      expect((await held()).map((n) => n.id), isNot(contains(list)));
    });

    test('a note somebody else locked can be neither pinned nor '
        'deleted', () async {
      final locked = await note(rules);

      expect(await writer.togglePin(locked), NoteFailure.locked);
      expect(await writer.delete(locked), NoteFailure.locked);
      expect(server.notes, hasLength(3));
    });
  });

  group('categories at a note', () {
    late int home;
    late int trip;
    late int own;
    late int secret;

    setUp(() async {
      home = server.addNoteCategory('Haushalt', household: true);
      trip = server.addNoteCategory('Urlaub', household: true);
      own = server.addNoteCategory('Privat');
      secret = server.addNoteCategory('Geheim', owner: 4);
      await pull();
    });

    /// What the form holds of [note], with another title or choice.
    NoteDraft draft(Note note, {String? title, Set<int>? categoryIds}) {
      final held = NoteDraft.of(note);
      return NoteDraft(
        title: title ?? held.title,
        content: held.content,
        color: held.color,
        private: held.private,
        locked: held.locked,
        categoryIds: categoryIds ?? held.categoryIds,
      );
    }

    test('a new note goes out with the categories chosen, without the '
        'field where none is', () async {
      expect(
        await writer.create(
          const NoteDraft(content: 'Koffer', categoryIds: {3, 1}),
          key: 'k1',
        ),
        isNull,
      );
      expect(server.bodies['POST /notes']!['category_ids'], [home, own]);
      final filed = (await held()).firstWhere((n) => n.content == 'Koffer');
      expect(filed.categoryIds, {home, own});

      await writer.create(const NoteDraft(content: 'Ohne'), key: 'k2');
      expect(
        server.bodies['POST /notes']!.containsKey('category_ids'),
        isFalse,
      );
    });

    test('a change sends the categories only where the choice '
        'differs', () async {
      final packing = await note(list);

      await writer.update(
        packing,
        draft(packing, title: 'Liste'),
        setPrivate: true,
        setLock: true,
      );
      expect(
        server.bodies['PUT /notes/$list']!.containsKey('category_ids'),
        isFalse,
      );

      final renamed = await note(list);
      expect(
        await writer.update(
          renamed,
          draft(renamed, categoryIds: {trip, own}),
          setPrivate: true,
          setLock: true,
        ),
        isNull,
      );
      expect(server.bodies['PUT /notes/$list']!['category_ids'], [trip, own]);
      expect((await note(list)).categoryIds, {trip, own});
    });

    test('the choice replaces what the account sees and leaves the '
        'personal category of somebody else', () async {
      (server.notes.firstWhere((n) => n['id'] == wishes)['category_ids']
              as List<int>)
          .addAll([home, secret]);
      await pull();
      final wish = await note(wishes);
      expect(wish.categoryIds, {home});

      expect(await writer.categorize(wish, {own}), isNull);

      expect(onServer(wishes), [own, secret]..sort());
      expect((await note(wishes)).categoryIds, {own});
      expect(server.bodies['PUT /notes/$wishes'], {
        'category_ids': [own],
      });
    });

    test('a note of somebody else is sorted also without the right to '
        'change it, a locked one is not', () async {
      server.notesEditOthers = false;

      expect(await writer.categorize(await note(wishes), {home}), isNull);
      expect(onServer(wishes), [home]);

      expect(
        await writer.categorize(await note(rules), {home}),
        NoteFailure.locked,
      );
      expect(onServer(rules), isEmpty);
    });

    test('a category that is gone is said and the catalogue read '
        'again', () async {
      final packing = await note(list);
      server.noteCategories.removeWhere((c) => c['id'] == trip);

      expect(
        await writer.categorize(packing, {trip}),
        NoteFailure.categoryMissing,
      );
      expect(refreshed, 1);
      expect((await note(list)).categoryIds, isEmpty);
    });

    test('without a connection nothing changes', () async {
      server.offline = true;

      expect(
        await writer.categorize(await note(list), {home}),
        NoteFailure.offline,
      );
      expect((await note(list)).categoryIds, isEmpty);
    });
  });

  group('the catalogue', () {
    late int home;
    late int trip;
    late int own;
    late int work;

    setUp(() async {
      home = server.addNoteCategory('Haushalt', household: true);
      trip = server.addNoteCategory('Urlaub', household: true);
      own = server.addNoteCategory('Privat');
      work = server.addNoteCategory('Arbeit');
      server.addNoteCategory('Geheim', owner: 4);
      (server.notes.firstWhere((n) => n['id'] == list)['category_ids']
              as List<int>)
          .addAll([home, own]);
      await pull();
    });

    Future<List<String>> names() async => [
      for (final c in await catalogue()) c.name,
    ];

    test('a new personal one stands at the end and comes back', () async {
      final filed = await writer.createCategory(
        ' Ideen ',
        household: false,
        key: 'c1',
      );

      expect(filed.failure, isNull);
      expect(filed.category!.name, 'Ideen');
      expect(filed.category!.household, isFalse);
      expect(await names(), [
        'Haushalt',
        'Urlaub',
        'Privat',
        'Arbeit',
        'Ideen',
      ]);
      expect(server.bodies['POST /notes/categories'], {
        'name': 'Ideen',
        'scope': 'personal',
      });
      expect(refreshed, 1);
    });

    test('the same try sent again files one category', () async {
      await writer.createCategory('Ideen', household: false, key: 'c1');
      final again = await writer.createCategory(
        'Ideen',
        household: false,
        key: 'c1',
      );

      expect(again.failure, isNull);
      expect(
        server.noteCategories.where((c) => c['name'] == 'Ideen'),
        hasLength(1),
      );
    });

    test('a name that is taken among the own ones is said, the same name '
        'as one of the household is not', () async {
      final taken = await writer.createCategory(
        'privat',
        household: false,
        key: 'c1',
      );
      expect(taken.failure, NoteFailure.nameTaken);
      expect(taken.category, isNull);

      final twin = await writer.createCategory(
        'Haushalt',
        household: false,
        key: 'c2',
      );
      expect(twin.failure, isNull);
      expect(twin.category!.household, isFalse);
    });

    test('one of the household needs the right for them', () async {
      final refused = await writer.createCategory(
        'Garten',
        household: true,
        key: 'c1',
      );
      expect(refused.failure, NoteFailure.householdRefused);
      expect(refreshed, 1);

      server.notesManageHousehold = true;
      final filed = await writer.createCategory(
        'Garten',
        household: true,
        key: 'c2',
      );
      expect(filed.failure, isNull);
      expect(filed.category!.household, isTrue);
      expect(await names(), [
        'Haushalt',
        'Urlaub',
        'Garten',
        'Privat',
        'Arbeit',
      ]);
    });

    test('a new name stands in the catalogue and at the notes', () async {
      expect(
        await writer.renameCategory(await category(own), ' Meins '),
        isNull,
      );

      expect((await category(own)).name, 'Meins');
      expect(
        [for (final c in (await note(list)).categories) c.name],
        ['Haushalt', 'Meins'],
      );
      expect(server.bodies['PUT /notes/categories/$own'], {'name': 'Meins'});
    });

    test('a name another own category carries is said and nothing '
        'renamed', () async {
      expect(
        await writer.renameCategory(await category(own), 'ARBEIT'),
        NoteFailure.nameTaken,
      );
      expect((await category(own)).name, 'Privat');
    });

    test('one of the household is renamed only with the right', () async {
      expect(
        await writer.renameCategory(await category(home), 'Zuhause'),
        NoteFailure.householdRefused,
      );
      expect((await category(home)).name, 'Haushalt');

      server.notesManageHousehold = true;
      expect(
        await writer.renameCategory(await category(home), 'Zuhause'),
        isNull,
      );
      expect((await category(home)).name, 'Zuhause');
    });

    test('a category deleted elsewhere is said and leaves the device, also '
        'at the notes', () async {
      final gone = await category(own);
      server.noteCategories.removeWhere((c) => c['id'] == own);

      expect(
        await writer.renameCategory(gone, 'Meins'),
        NoteFailure.categoryGone,
      );
      expect(await names(), ['Haushalt', 'Urlaub', 'Arbeit']);
      expect((await note(list)).categoryIds, {home});
    });

    test('a new order of the own ones is what the server answers and '
        'leaves the notes', () async {
      expect(await writer.reorderCategories([work, own]), isNull);

      expect(await names(), ['Haushalt', 'Urlaub', 'Arbeit', 'Privat']);
      expect(server.bodies['PATCH /notes/categories/reorder'], {
        'order': [work, own],
      });
      expect(await held(), hasLength(3));
      expect(
        canManageHouseholdCategories(await store.read(notesArea)),
        isFalse,
      );
    });

    test('those of the household are ordered only with the right', () async {
      expect(
        await writer.reorderCategories([trip, home]),
        NoteFailure.householdRefused,
      );
      expect(await names(), ['Haushalt', 'Urlaub', 'Privat', 'Arbeit']);

      server.notesManageHousehold = true;
      expect(await writer.reorderCategories([trip, home]), isNull);
      expect(await names(), ['Urlaub', 'Haushalt', 'Privat', 'Arbeit']);
    });

    test('a deleted one is gone from the server, the catalogue and the '
        'notes', () async {
      expect(await writer.deleteCategory(await category(own)), isNull);

      expect(server.noteCategories.map((c) => c['id']), isNot(contains(own)));
      expect(await names(), ['Haushalt', 'Urlaub', 'Arbeit']);
      expect((await note(list)).categoryIds, {home});
      expect(onServer(list), [home]);
    });

    test('one of the household stays without the right', () async {
      expect(
        await writer.deleteCategory(await category(home)),
        NoteFailure.householdRefused,
      );
      expect(await names(), contains('Haushalt'));
      expect((await note(list)).categoryIds, {home, own});
    });

    test('without a connection and with the right to read only nothing '
        'changes', () async {
      server.offline = true;
      expect(
        (await writer.createCategory(
          'Neu',
          household: false,
          key: 'c1',
        )).failure,
        NoteFailure.offline,
      );
      expect(
        await writer.deleteCategory(await category(own)),
        NoteFailure.offline,
      );

      server
        ..offline = false
        ..areaAccess['notes'] = 'read';
      expect(
        await writer.renameCategory(await category(own), 'Meins'),
        NoteFailure.readOnly,
      );
      expect(rights, 1);
      expect(await names(), ['Haushalt', 'Urlaub', 'Privat', 'Arbeit']);
    });
  });
}
