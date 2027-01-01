import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/documents/folder_upload.dart';

/// What uploading a folder of the device would do, before anything is sent.
void main() {
  const stamp = '2026-12-02 21-30';
  const types = {'application/pdf', 'text/plain', 'image/png'};

  TreeFile file(String path, {int? size = 100, String? mime}) =>
      TreeFile(path: path, uri: 'content://tree/$path', size: size, mime: mime);

  HouseholdDocument document(int id, String fileName, {int? folder}) =>
      HouseholdDocument(
        id: id,
        name: fileName,
        originalName: fileName,
        category: 'other',
        folderId: folder,
        createdBy: 1,
      );

  FolderUploadPlan plan(
    List<TreeFile> files, {
    List<DocumentFolder> folders = const [],
    List<HouseholdDocument> documents = const [],
    int? target,
    int? maxSize = 5000,
    Set<String>? allowed = types,
    Set<String> duplicate = const {},
    bool keepBoth = false,
    Set<String> done = const {},
    Set<int> own = const {},
  }) => planFolderUpload(
    files,
    folders: folders,
    documents: documents,
    targetFolderId: target,
    maxSize: maxSize,
    types: allowed,
    stamp: stamp,
    duplicate: duplicate,
    keepBoth: keepBoth,
    done: done,
    own: own,
  );

  String told(PlannedFile file) =>
      '${file.path} ${file.action.name}'
      '${file.reason == null ? '' : ' ${file.reason!.name}'}';

  /// The plan lists its files by path, so a test asks for one by its path.
  PlannedFile at(FolderUploadPlan made, String path) =>
      made.files.singleWhere((file) => file.path == path);

  group('a folder with what lies in it', () {
    test('becomes folders, parents first, and its files go into them', () {
      final made = plan([
        file('Steuer/2026/Belege/quittung.png'),
        file('Steuer/bescheid.pdf'),
        file('Steuer/2026/beleg.pdf'),
        file('Steuer/2025/alt.txt'),
      ]);

      expect(made.rootName, 'Steuer');
      expect(
        [
          for (final folder in made.folders)
            '${folder.key} <${folder.parentRef}',
        ],
        [
          'Steuer <root',
          'Steuer/2025 <plan:Steuer',
          'Steuer/2026 <plan:Steuer',
          'Steuer/2026/Belege <plan:Steuer/2026',
        ],
      );
      expect(made.folders.every((folder) => folder.create), isTrue);
      expect(made.folderConflicts, isEmpty);
      expect(
        {for (final file in made.files) file.path: file.folderRef},
        {
          'Steuer/2026/Belege/quittung.png': 'plan:Steuer/2026/Belege',
          'Steuer/bescheid.pdf': 'plan:Steuer',
          'Steuer/2026/beleg.pdf': 'plan:Steuer/2026',
          'Steuer/2025/alt.txt': 'plan:Steuer/2025',
        },
      );
      expect(made.uploads, hasLength(4));
      expect(made.hasWork, isTrue);
    });

    test('sends the files in the order of their paths, whatever order the '
        'device gave them in', () {
      final planned = plan([
        file('Steuer/notiz-10.txt'),
        file('Steuer/2026/beleg.pdf'),
        file('Steuer/Bescheid.pdf'),
        file('Steuer/notiz-02.txt'),
      ]);

      expect(planned.uploads.map((f) => f.path), [
        'Steuer/2026/beleg.pdf',
        'Steuer/Bescheid.pdf',
        'Steuer/notiz-02.txt',
        'Steuer/notiz-10.txt',
      ]);
    });

    test('names each document after its file, without the ending', () {
      final made = plan([file('Steuer/Bescheid 2026.final.pdf')]);

      expect(made.files.single.name, 'Bescheid 2026.final');
      expect(made.files.single.fileName, 'Bescheid 2026.final.pdf');
    });

    test('goes under the folder the person chose', () {
      const folders = [
        DocumentFolder(id: 1, name: 'Versicherungen'),
        DocumentFolder(id: 2, name: 'Auto', parentId: 1),
      ];
      final made = plan(
        [file('Steuer/bescheid.pdf')],
        folders: folders,
        target: 2,
      );

      expect(made.folders.single.parentRef, 'id:2');
      expect(made.folders.single.depth, 1);
      expect(made.files.single.depth, 2);
    });
  });

  group('what cannot go', () {
    test('says why: nothing in it, its kind, its size, a name too long', () {
      final long = 'n' * 201;
      final made = plan([
        file('Steuer/leer.pdf', size: 0),
        file('Steuer/film.mp4', mime: 'video/mp4'),
        file('Steuer/gross.pdf', size: 5001),
        file('Steuer/$long.pdf'),
        file('Steuer/gut.pdf', size: 5000),
      ]);

      expect(
        [for (final file in made.files) told(file)],
        [
          'Steuer/film.mp4 reject type',
          'Steuer/gross.pdf reject tooLarge',
          'Steuer/gut.pdf upload',
          'Steuer/leer.pdf reject empty',
          'Steuer/$long.pdf reject nameTooLong',
        ],
      );
      expect(made.rejected, hasLength(4));
    });

    test('files the folder all the same', () {
      final made = plan([file('Steuer/Filme/film.mp4')]);

      expect(
        [for (final folder in made.folders) folder.key],
        ['Steuer', 'Steuer/Filme'],
      );
      expect(made.uploads, isEmpty);
      expect(made.hasWork, isTrue);
    });

    test('a path the app does not file under, and then no folder for it', () {
      final long = 'o' * 201;
      final made = plan([
        file('allein.pdf'),
        file('Steuer/../geheim.pdf'),
        file('Steuer//doppelt.pdf'),
        file(r'Steuer\quer.pdf'),
        file('Steuer/  /leer.pdf'),
        file('Steuer/.pdf'),
        file('$long/tief.pdf'),
      ]);

      expect(
        {for (final file in made.files) file.path: file.reason},
        {
          'allein.pdf': TreeReject.unsafePath,
          'Steuer/../geheim.pdf': TreeReject.unsafePath,
          'Steuer//doppelt.pdf': TreeReject.unsafePath,
          r'Steuer\quer.pdf': TreeReject.unsafePath,
          'Steuer/  /leer.pdf': TreeReject.unsafePath,
          'Steuer/.pdf': TreeReject.unsafePath,
          '$long/tief.pdf': TreeReject.nameTooLong,
        },
      );
      expect(made.folders, isEmpty);
      expect(made.hasWork, isFalse);
    });

    test('lies deeper than folders go, counted from the target', () {
      const folders = [
        DocumentFolder(id: 1, name: 'A'),
        DocumentFolder(id: 2, name: 'B', parentId: 1),
        DocumentFolder(id: 3, name: 'C', parentId: 2),
      ];
      final files = [
        file('Steuer/oben.pdf'),
        file('Steuer/2026/mitte.pdf'),
        file('Steuer/2026/Belege/unten.pdf'),
      ];

      final under = plan(files, folders: folders, target: 3);
      expect(
        [for (final file in under.files) told(file)],
        [
          'Steuer/2026/Belege/unten.pdf reject tooDeep',
          'Steuer/2026/mitte.pdf upload',
          'Steuer/oben.pdf upload',
        ],
      );
      expect(
        [for (final folder in under.folders) folder.key],
        ['Steuer', 'Steuer/2026'],
      );

      final top = plan([
        file('1/2/3/4/5/geht.pdf'),
        file('1/2/3/4/5/6/nicht.pdf'),
      ]);
      expect(at(top, '1/2/3/4/5/geht.pdf').action, TreeFileAction.upload);
      expect(at(top, '1/2/3/4/5/6/nicht.pdf').reason, TreeReject.tooDeep);
    });

    test('without knowing what the server takes, kind and size pass', () {
      final made = plan(
        [
          file('Steuer/film.mp4', size: 9999999),
          file('Steuer/ohne.pdf', size: null),
        ],
        maxSize: null,
        allowed: null,
      );

      expect(made.uploads, hasLength(2));
    });
  });

  group('a folder of that name is there', () {
    const folders = [
      DocumentFolder(id: 1, name: 'Steuer'),
      DocumentFolder(id: 2, name: '2026', parentId: 1),
      DocumentFolder(id: 3, name: 'steuer'),
      DocumentFolder(id: 4, name: 'Steuer', parentId: 3),
    ];
    final files = [
      file('Steuer/bescheid.pdf'),
      file('Steuer/2026/beleg.pdf'),
      file('Steuer/2027/neu.pdf'),
    ];

    test('it is used, and so is the one inside it', () {
      final made = plan(files, folders: folders);

      expect(
        [
          for (final folder in made.folders)
            '${folder.key} ${folder.create ? 'neu' : folder.id}',
        ],
        ['Steuer 1', 'Steuer/2026 2', 'Steuer/2027 neu'],
      );
      expect(
        [for (final folder in made.folderConflicts) folder.key],
        ['Steuer', 'Steuer/2026'],
      );
      expect(at(made, 'Steuer/2026/beleg.pdf').folderRef, 'id:2');
      expect(at(made, 'Steuer/2027/neu.pdf').folderRef, 'plan:Steuer/2027');
      expect(made.folders.last.parentRef, 'id:1');
    });

    test('or a new one is filed next to it, and nothing in a new one '
        'meets anything', () {
      final made = plan(files, folders: folders, duplicate: {'Steuer'});

      expect(made.folders.first.name, 'Steuer - $stamp');
      expect(made.folders.first.create, isTrue);
      expect(made.folders.first.conflict, isTrue);
      expect(
        [for (final folder in made.folderConflicts) folder.key],
        ['Steuer'],
      );
      expect(made.folders[1].create, isTrue);
      expect(made.folders[1].parentRef, 'plan:Steuer');
    });

    test('one deeper can be filed anew while the one above is used', () {
      final made = plan(files, folders: folders, duplicate: {'Steuer/2026'});

      expect(made.folders.first.id, 1);
      expect(made.folders[1].name, '2026 - $stamp');
      expect(made.folders[1].parentRef, 'id:1');
      expect(at(made, 'Steuer/2026/beleg.pdf').folderRef, 'plan:Steuer/2026');
    });

    test('the dated name avoids one that is taken and stays short '
        'enough', () {
      final long = 'L' * 200;
      final made = plan(
        [file('Steuer/a.pdf')],
        folders: [
          ...folders,
          const DocumentFolder(id: 9, name: 'Steuer - $stamp'),
        ],
        duplicate: {'Steuer'},
      );
      expect(made.folders.single.name, 'Steuer - $stamp (2)');

      final cut = plan(
        [file('$long/a.pdf')],
        folders: [DocumentFolder(id: 5, name: long)],
        duplicate: {long},
      );
      expect(cut.folders.single.name, hasLength(200));
      expect(cut.folders.single.name, endsWith(' - $stamp'));
    });

    test('names count as written: another case is another folder', () {
      final made = plan([file('STEUER/a.pdf')], folders: folders);

      expect(made.folders.single.create, isTrue);
      expect(made.folderConflicts, isEmpty);
    });

    test('a folder this form filed itself is used without asking', () {
      final made = plan(files, folders: folders, own: {1, 2});

      expect(made.folderConflicts, isEmpty);
      expect(made.folders.first.id, 1);
    });
  });

  group('a document with that file name is there', () {
    const folders = [DocumentFolder(id: 1, name: 'Steuer')];
    final documents = [
      document(10, 'Bescheid.PDF', folder: 1),
      document(11, 'lose.pdf'),
    ];
    final files = [file('Steuer/bescheid.pdf'), file('Steuer/lose.pdf')];

    test('the file is left out, whatever the case of the name', () {
      final made = plan(files, folders: folders, documents: documents);

      expect(
        [for (final file in made.files) told(file)],
        ['Steuer/bescheid.pdf skip', 'Steuer/lose.pdf upload'],
      );
      expect(made.fileConflicts, 1);
      expect(made.skipped.single.conflict, isTrue);
    });

    test('or it is filed next to it under a dated name', () {
      final made = plan(
        files,
        folders: folders,
        documents: documents,
        keepBoth: true,
      );

      expect(made.files.first.action, TreeFileAction.upload);
      expect(made.files.first.fileName, 'bescheid - $stamp.pdf');
      expect(made.files.first.name, 'bescheid - $stamp');
      expect(made.fileConflicts, 1);
    });

    test('one file can be chosen about by itself, against the choice for '
        'all', () {
      final both = [
        document(10, 'Bescheid.PDF', folder: 1),
        document(12, 'lose.pdf', folder: 1),
      ];
      // All are left out, this one is added.
      final one = planFolderUpload(
        files,
        folders: folders,
        documents: both,
        maxSize: 5000,
        types: types,
        stamp: stamp,
        keepBothFor: const {'Steuer/lose.pdf': true},
      );
      expect(
        [for (final file in one.files) told(file)],
        ['Steuer/bescheid.pdf skip', 'Steuer/lose.pdf upload'],
      );
      expect(one.files.last.fileName, 'lose - $stamp.pdf');
      expect(
        [for (final file in one.conflictFiles) file.path],
        ['Steuer/bescheid.pdf', 'Steuer/lose.pdf'],
      );

      // All are added, this one is left out.
      final other = planFolderUpload(
        files,
        folders: folders,
        documents: both,
        maxSize: 5000,
        types: types,
        stamp: stamp,
        keepBoth: true,
        keepBothFor: const {'Steuer/lose.pdf': false},
      );
      expect(
        [for (final file in other.files) file.action],
        [TreeFileAction.upload, TreeFileAction.skip],
      );
    });

    test('in a folder that is filed anew nothing is there', () {
      final made = plan(
        files,
        folders: folders,
        documents: documents,
        duplicate: {'Steuer'},
      );

      expect(made.uploads, hasLength(2));
      expect(made.fileConflicts, 0);
    });

    test('two files of one name in the chosen folder: the second is the '
        'one that is there', () {
      final made = plan([file('Steuer/a.PDF'), file('Steuer /a.pdf')]);

      expect(
        [for (final file in made.files) file.action],
        [TreeFileAction.upload, TreeFileAction.skip],
      );
    });

    test('what this form filed already is neither sent nor asked about', () {
      final made = plan(
        files,
        folders: folders,
        documents: [...documents, document(12, 'lose.pdf', folder: 1)],
        keepBoth: true,
        done: {'Steuer/lose.pdf'},
        own: {1},
      );

      expect(
        [for (final file in made.files) told(file)],
        ['Steuer/bescheid.pdf upload', 'Steuer/lose.pdf done'],
      );
      expect(made.fileConflicts, 1);
    });
  });

  test('date and time go into a name without anything a name may not '
      'hold', () {
    expect(folderUploadStamp(DateTime(2026, 12, 2, 21, 30)), stamp);
    // A phone somewhere else names it by the clock of the household.
    expect(
      folderUploadStamp(
        DateTime.utc(2026, 12, 2, 20, 30),
        zone: 'Europe/Berlin',
      ),
      stamp,
    );
    expect(folderUploadStamp(DateTime(2027, 1, 5, 7, 4)), '2027-01-05 07-04');
  });

  test('what the Android side writes about a file is read, and nothing '
      'else', () {
    final read = TreeFile.of({
      'path': 'Steuer/a.pdf',
      'uri': 'content://x/1',
      'mime': 'application/pdf',
      'size': 12,
    });
    expect(read?.path, 'Steuer/a.pdf');
    expect(read?.size, 12);
    expect(read?.mime, 'application/pdf');
    expect(TreeFile.of({'path': 'a', 'uri': 'u', 'size': -1})?.size, isNull);
    expect(TreeFile.of({'path': 'a', 'uri': ''}), isNull);
    expect(TreeFile.of('a'), isNull);
  });
}
