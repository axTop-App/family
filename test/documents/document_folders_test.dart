import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/documents/document_folders.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';

/// The folders as a tree, and where a folder may go.
void main() {
  DocumentFolder folder(int id, String name, [int? parent]) =>
      DocumentFolder(id: id, name: name, parentId: parent);
  List<String> shown(List<DocumentFolder> folders) => [
    for (final node in folderTree(folders))
      '${'  ' * node.depth}${node.folder.name}',
  ];
  List<String> targets(List<DocumentFolder> folders, {int? moving}) => [
    for (final target in folderTargets(folders, moving: moving)) target.name,
  ];

  // Versicherungen > Auto > Rechnungen, Haus, and a chain five levels deep.
  final insurance = folder(1, 'Versicherungen');
  final car = folder(2, 'Auto', 1);
  final bills = folder(3, 'Rechnungen', 2);
  final house = folder(4, 'Haus');
  final chain = [
    folder(10, 'E1'),
    folder(11, 'E2', 10),
    folder(12, 'E3', 11),
    folder(13, 'E4', 12),
    folder(14, 'E5', 13),
  ];

  group('the tree', () {
    test('siblings stand by name whatever their case, each folder followed '
        'by what lies in it', () {
      expect(
        shown([
          car,
          folder(5, 'haus'),
          insurance,
          folder(6, 'Zeugnisse'),
          folder(7, 'Altes', 1),
          bills,
        ]),
        [
          'haus',
          'Versicherungen',
          '  Altes',
          '  Auto',
          '    Rechnungen',
          'Zeugnisse',
        ],
      );
    });

    test('a folder whose parent is missing stands at the top', () {
      expect(shown([folder(8, 'Waise', 99), house]), ['Haus', 'Waise']);
    });

    test('folders in a ring are shown once each', () {
      expect(shown([folder(1, 'A', 2), folder(2, 'B', 1), house]), [
        'Haus',
        'A',
        '  B',
      ]);
    });

    test('a folder that names itself as its parent stands at the top', () {
      expect(shown([folder(1, 'Selbst', 1)]), ['Selbst']);
    });
  });

  test('the branch of a folder is itself and everything under it', () {
    final folders = [insurance, car, bills, house];
    expect(folderSubtree(folders, 1), {1, 2, 3});
    expect(folderSubtree(folders, 2), {2, 3});
    expect(folderSubtree(folders, 4), {4});
    expect(folderSubtree(folders, 99), {99});
  });

  group('where a folder may lie', () {
    test('a new one in every folder above the fifth level', () {
      expect(targets([...chain, house]), ['E1', 'E2', 'E3', 'E4', 'Haus']);
    });

    test('not in itself and in nothing under it', () {
      expect(targets([insurance, car, bills, house], moving: 1), ['Haus']);
      expect(targets([insurance, car, bills, house], moving: 2), [
        'Haus',
        'Versicherungen',
      ]);
    });

    test('the branch that moves counts with all its levels', () {
      // Versicherungen is three levels high: it fits under E1 and E2 only.
      expect(targets([insurance, car, bills, ...chain], moving: 1), [
        'E1',
        'E2',
      ]);
      // A single folder fits under everything but the fifth level.
      expect(targets([house, ...chain], moving: 4), ['E1', 'E2', 'E3', 'E4']);
    });
  });

  test('the documents of a folder are those directly in it', () {
    HouseholdDocument document(int id, int? folder) => HouseholdDocument(
      id: id,
      name: 'D$id',
      originalName: 'd',
      folderId: folder,
    );
    expect(
      folderDocumentCounts([
        document(1, 1),
        document(2, 1),
        document(3, 2),
        document(4, null),
      ]),
      {1: 2, 2: 1},
    );
  });
}
