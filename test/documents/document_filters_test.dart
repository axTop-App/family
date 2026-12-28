import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/documents/document_filters.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';

/// The filters of the list besides the search, what they offer, and the
/// order of the documents.
void main() {
  const paths = {1: 'Versicherungen', 2: 'Versicherungen · Auto'};
  final police = HouseholdDocument(
    id: 1,
    name: 'Haftpflicht',
    originalName: 'police.pdf',
    category: 'insurance',
    folderId: 1,
    fileSize: 500,
    updatedAt: DateTime.utc(2026, 11, 1),
    expiresAt: DateTime.utc(2026, 12, 20),
  );
  final car = HouseholdDocument(
    id: 2,
    name: 'Autoversicherung',
    originalName: 'auto.pdf',
    category: 'insurance',
    folderId: 2,
    fileSize: 900,
    subjectId: 4,
    subjectName: 'Kind',
    updatedAt: DateTime.utc(2026, 11, 20),
    expiresAt: DateTime.utc(2026, 11, 10),
  );
  final report = HouseholdDocument(
    id: 3,
    name: 'Zeugnis',
    originalName: 'zeugnis.pdf',
    category: 'school',
    fileSize: 100,
    subjectId: 4,
    subjectName: 'Kind',
    updatedAt: DateTime.utc(2026, 11, 10),
  );
  final pass = HouseholdDocument(
    id: 4,
    name: 'ausweis',
    originalName: 'ausweis.png',
    category: 'identity',
    subjectId: 1,
    subjectName: 'Dev',
  );
  final all = [police, car, report, pass];
  const expiring = {1, 2};

  List<int> ids(Iterable<HouseholdDocument> documents) => [
    for (final document in documents) document.id,
  ];

  group('the filter', () {
    test('lets everything through where nothing is chosen', () {
      expect(ids(const DocumentFilter().apply(all, paths, expiring)), [
        1,
        2,
        3,
        4,
      ]);
    });

    test('narrows by category and by person', () {
      expect(
        ids(const DocumentFilter(category: 'insurance').apply(all, paths, {})),
        [1, 2],
      );
      expect(ids(const DocumentFilter(personId: 4).apply(all, paths, {})), [
        2,
        3,
      ]);
      expect(
        ids(
          const DocumentFilter(
            category: 'insurance',
            personId: 4,
          ).apply(all, paths, {}),
        ),
        [2],
      );
    });

    test('goes together with the search and with what runs out', () {
      expect(
        ids(
          const DocumentFilter(
            query: 'auto',
            category: 'insurance',
          ).apply(all, paths, expiring),
        ),
        [2],
      );
      expect(
        ids(
          const DocumentFilter(
            personId: 4,
            onlyExpiring: true,
          ).apply(all, paths, expiring),
        ),
        [2],
      );
    });
  });

  group('what there is to choose from', () {
    test('names the categories that occur, in the order of the form', () {
      expect(categoryChoices(all, paths, expiring, const DocumentFilter()), [
        (category: 'school', count: 1),
        (category: 'identity', count: 1),
        (category: 'insurance', count: 2),
      ]);
    });

    test('counts a category under the other filters, not under itself', () {
      expect(
        categoryChoices(
          all,
          paths,
          expiring,
          const DocumentFilter(category: 'school', personId: 4),
        ),
        [
          (category: 'school', count: 1),
          (category: 'identity', count: 0),
          (category: 'insurance', count: 1),
        ],
      );
    });

    test('keeps the chosen category on offer where nothing has it', () {
      final offered = categoryChoices(
        [report],
        paths,
        expiring,
        const DocumentFilter(category: 'taxes'),
      );

      expect(offered, [
        (category: 'school', count: 1),
        (category: 'taxes', count: 0),
      ]);
    });

    test('names the persons by name, counted under the other filters', () {
      expect(
        personChoices(
          all,
          paths,
          expiring,
          const DocumentFilter(category: 'insurance', personId: 1),
        ),
        [(id: 1, name: 'Dev', count: 0), (id: 4, name: 'Kind', count: 1)],
      );
    });

    test('offers no person where no document is about anybody', () {
      expect(
        personChoices([police], paths, expiring, const DocumentFilter()),
        isEmpty,
      );
    });
  });

  group('the order', () {
    test('goes by name unless told otherwise, whatever the case', () {
      expect(ids(const DocumentOrder().apply(all)), [4, 2, 1, 3]);
      expect(ids(const DocumentOrder(DocumentSort.name, false).apply(all)), [
        3,
        1,
        2,
        4,
      ]);
    });

    test('starts each kind in its usual direction', () {
      expect(const DocumentOrder(DocumentSort.name).ascending, isTrue);
      expect(const DocumentOrder(DocumentSort.expiring).ascending, isTrue);
      expect(const DocumentOrder(DocumentSort.updated).ascending, isFalse);
      expect(const DocumentOrder(DocumentSort.size).ascending, isFalse);
    });

    test('puts the latest change first, and what never changed last', () {
      expect(ids(const DocumentOrder(DocumentSort.updated).apply(all)), [
        2,
        3,
        1,
        4,
      ]);
      expect(ids(const DocumentOrder(DocumentSort.updated, true).apply(all)), [
        4,
        1,
        3,
        2,
      ]);
    });

    test('puts the largest file first', () {
      expect(ids(const DocumentOrder(DocumentSort.size).apply(all)), [
        2,
        1,
        3,
        4,
      ]);
    });

    test('keeps what does not run out at the end in both directions, by '
        'name', () {
      expect(ids(const DocumentOrder(DocumentSort.expiring).apply(all)), [
        2,
        1,
        4,
        3,
      ]);
      expect(
        ids(const DocumentOrder(DocumentSort.expiring, false).apply(all)),
        [1, 2, 4, 3],
      );
    });

    test('is kept as text and read back', () {
      for (final sort in DocumentSort.values) {
        for (final ascending in [true, false]) {
          final order = DocumentOrder(sort, ascending);
          expect(DocumentOrder.parse(order.text), order);
        }
      }
      expect(const DocumentOrder(DocumentSort.size).text, 'size:desc');
      expect(
        DocumentOrder.parse('size'),
        const DocumentOrder(DocumentSort.size),
      );
      expect(DocumentOrder.parse(null), const DocumentOrder());
      expect(DocumentOrder.parse('colour:up'), const DocumentOrder());
    });
  });

  test('a row tells when the document last changed', () {
    final document = HouseholdDocument.fromRow({
      'id': 1,
      'name': 'Police',
      'original_name': 'police.pdf',
      'updated_at': '2026-12-02T19:49:47Z',
    });

    expect(document!.updatedAt, DateTime.utc(2026, 12, 2, 19, 49, 47));
  });
}
