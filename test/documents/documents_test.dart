import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:yuvomi_mobile/core/documents/document_files.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/features/documents/documents_screen.dart'
    show documentIcon;

/// Reading the rows of the documents, the paths of folders, the order, the
/// search and what runs out.
void main() {
  test('what was put aside counts for neither the list nor what runs '
      'out', () {
    final rows = [
      {
        'id': 1,
        'name': 'KFZ Schein',
        'original_name': 'kfz.pdf',
        'expires_at': '2026-11-10',
        'status': 'active',
      },
      {
        'id': 5,
        'name': 'Alter Vertrag',
        'original_name': 'vertrag.pdf',
        'expires_at': '2026-11-01',
        'status': 'archived',
      },
    ];
    final today = DateTime.utc(2026, 11, 28);

    final listed = documentsOf(rows);
    expect(listed.map((d) => d.id), [1]);
    expect(listed.where((d) => expiryOf(d, today) != null).map((d) => d.id), [
      1,
    ]);
    expect(archivedDocumentsOf(rows).single.id, 5);
    expect(documentOf(rows, 5)!.archived, isTrue);
  });

  final today = DateTime.utc(2026, 11, 28);

  Map<String, dynamic> folder(int id, String name, [int? parent]) => {
    'id': id,
    'name': name,
    'parent_id': parent,
  };

  Map<String, dynamic> doc(
    int id,
    String name, {
    int? folder,
    String? expires,
    Map<String, dynamic> more = const {},
  }) => {
    'id': id,
    'name': name,
    'original_name': '$name.pdf',
    'mime_type': 'application/pdf',
    'file_size': 193,
    'category': 'other',
    'visibility': 'family',
    'folder_id': folder,
    'expires_at': expires,
    ...more,
  };

  test('the files of an office have their own signs', () {
    const open = 'application/vnd.oasis.opendocument';
    expect(documentIcon('$open.spreadsheet'), Icons.table_chart_outlined);
    expect(documentIcon('$open.presentation'), Icons.slideshow_outlined);
    expect(documentIcon('$open.text'), Icons.insert_drive_file_outlined);
  });

  group('rows', () {
    test('a folder and a document are told apart, also where their numbers '
        'are the same', () {
      expect(documentRowId(folder(1, 'Versicherungen')), 'folder:1');
      expect(documentRowId(doc(1, 'Police')), '1');
      expect(HouseholdDocument.fromRow(folder(1, 'Versicherungen')), isNull);
      expect(DocumentFolder.fromRow(doc(1, 'Police')), isNull);
    });

    test('the device keeps a document without what it does not show', () {
      final kept = documentRow({
        ...doc(1, 'Police'),
        'external_meta': {'big': 'x'},
        'storage_key': 'abc',
        'creator_color': '#fff',
        'subject_color': '#000',
      });

      expect(kept.keys, isNot(contains('external_meta')));
      expect(kept.keys, isNot(contains('storage_key')));
      expect(kept['name'], 'Police');
    });

    test('a document is read with what it carries', () {
      final police = HouseholdDocument.fromRow(
        doc(
          1,
          'Police',
          folder: 2,
          expires: '2026-12-20',
          more: {
            'description': ' Nummer HV-99 ',
            'category': 'insurance',
            'visibility': 'private',
            'creator_name': 'Dev Admin',
            'created_at': '2026-11-28T12:26:19Z',
            'subject_name': 'Kind',
          },
        ),
      )!;

      expect(police.originalName, 'Police.pdf');
      expect(police.description, 'Nummer HV-99');
      expect(police.category, 'insurance');
      expect(police.visibility, 'private');
      expect(police.fileSize, 193);
      expect(police.folderId, 2);
      expect(police.expiresAt, DateTime.utc(2026, 12, 20));
      expect(police.createdAt, DateTime.utc(2026, 11, 28, 12, 26, 19));
      expect(police.subjectName, 'Kind');
    });
  });

  group('folders', () {
    test('the path of a folder names its parents', () {
      final paths = folderPaths(
        documentFoldersOf([
          folder(1, 'Versicherungen'),
          folder(2, 'Auto', 1),
          folder(3, 'Alt', 2),
        ]),
      );

      expect(paths, {
        1: 'Versicherungen',
        2: 'Versicherungen · Auto',
        3: 'Versicherungen · Auto · Alt',
      });
    });

    test('parents that run in a circle or are missing end the path', () {
      final paths = folderPaths(
        documentFoldersOf([
          folder(1, 'A', 2),
          folder(2, 'B', 1),
          folder(3, 'C', 99),
        ]),
      );

      expect(paths[1], 'B · A');
      expect(paths[2], 'A · B');
      expect(paths[3], 'C');
    });
  });

  group('order and search', () {
    final rows = [
      folder(1, 'Versicherungen'),
      folder(2, 'Auto', 1),
      folder(3, 'arbeit'),
      doc(1, 'Police', folder: 1, more: {'description': 'Nummer HV-99'}),
      doc(2, 'impfpass', more: {'subject_name': 'Kind'}),
      doc(3, 'KFZ Schein', folder: 2),
      doc(4, 'Zeugnis', more: {'original_name': 'scan_0042.pdf'}),
      doc(5, 'Vertrag', folder: 3),
      doc(6, 'Verwaist', folder: 77),
    ];
    final documents = documentsOf(rows);
    final paths = folderPaths(documentFoldersOf(rows));

    test('the documents come by folder: first those in none or in one the '
        'device does not know, then by path; in each by name', () {
      final groups = documentGroups(documents, paths);

      expect(
        [for (final g in groups) g.path],
        [null, 'arbeit', 'Versicherungen', 'Versicherungen · Auto'],
      );
      expect(
        [for (final d in groups.first.documents) d.name],
        ['impfpass', 'Verwaist', 'Zeugnis'],
      );
    });

    test('the search looks at name, file name, description, folder and '
        'person', () {
      String names(String query) =>
          searchDocuments(documents, paths, query).map((d) => d.name).join(',');

      expect(names('hv-99'), 'Police');
      expect(names('0042'), 'Zeugnis');
      expect(names('auto'), 'KFZ Schein');
      expect(names('kind'), 'impfpass');
      expect(names(' POLICE '), 'Police');
      expect(names('nichts'), '');
      expect(searchDocuments(documents, paths, ''), documents);
    });
  });

  group('what runs out', () {
    Expiry? of(String? day) =>
        expiryOf(HouseholdDocument.fromRow(doc(1, 'P', expires: day))!, today);

    test('in twenty-two days: soon', () {
      final expiry = of('2026-12-20')!;

      expect(expiry.state, ExpiryState.soon);
      expect(expiry.days, 22);
    });

    test('today and in thirty days still count as soon', () {
      expect(of('2026-11-28')!.days, 0);
      expect(of('2026-12-28')!.state, ExpiryState.soon);
    });

    test('before today: expired', () {
      final expiry = of('2026-11-10')!;

      expect(expiry.state, ExpiryState.expired);
      expect(expiry.days, -18);
    });

    test('in more than thirty days, or never: nothing', () {
      expect(of('2026-12-29'), isNull);
      expect(of(null), isNull);
    });
  });

  group('the name of a file', () {
    test('stays as it is where nothing speaks against it', () {
      expect(
        safeFileName('Haftpflicht Überblick 2026.pdf'),
        'Haftpflicht Überblick 2026.pdf',
      );
    });

    test('cannot lead out of its directory or hide', () {
      expect(safeFileName('../../etc/passwd'), '_.._etc_passwd');
      expect(safeFileName(r'C:\Users\x.pdf'), 'C__Users_x.pdf');
      expect(safeFileName('.versteckt'), 'versteckt');
      expect(safeFileName(' ..'), 'document');
      expect(safeFileName('. .'), 'document');
      expect(safeFileName('  '), 'document');
      expect(safeFileName('halb.part'), 'halb.part_');
    });

    test('is cut where it is too long, and keeps its ending', () {
      final name = safeFileName('${'x' * 300}.pdf');
      final umlauts = safeFileName('${'ü' * 300}.pdf');

      expect(name.length, 200);
      expect(name, endsWith('.pdf'));
      expect(utf8.encode(umlauts).length, lessThanOrEqualTo(200));
      expect(umlauts, endsWith('.pdf'));
    });
  });
}
