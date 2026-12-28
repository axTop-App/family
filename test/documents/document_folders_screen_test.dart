import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/documents/document_folders.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/documents/folder_writer.dart';
import 'package:yuvomi_mobile/features/documents/document_folders_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The page of the folders of the documents, the sheet of one folder and
/// what it asks before it deletes.
void main() {
  const insurance = DocumentFolder(id: 1, name: 'Versicherungen');
  const car = DocumentFolder(id: 2, name: 'Auto', parentId: 1);
  const house = DocumentFolder(id: 3, name: 'Haus');
  const folders = [insurance, car, house];

  Future<void> pump(WidgetTester tester, Widget home, String locale) =>
      tester.pumpWidget(
        MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      );

  group('the page', () {
    Future<void> show(
      WidgetTester tester, {
      List<DocumentFolder> of = folders,
      bool canWrite = true,
      List<DocumentFolder>? opened,
      List<int>? created,
      String locale = 'de',
    }) async {
      await pump(
        tester,
        Scaffold(
          body: DocumentFoldersView(
            tree: folderTree(of),
            counts: const {1: 1, 2: 3},
            onOpen: canWrite ? (folder) => opened?.add(folder) : null,
            onNew: canWrite ? () => created?.add(1) : null,
          ),
        ),
        locale,
      );
      await tester.pump();
    }

    testWidgets('shows the tree with the documents of each folder and opens '
        'one at a tap', (tester) async {
      final opened = <DocumentFolder>[];
      await show(tester, opened: opened);

      double top(String name) => tester.getTopLeft(find.text(name)).dy;
      double left(String name) => tester.getTopLeft(find.text(name)).dx;
      expect(top('Haus'), lessThan(top('Versicherungen')));
      expect(top('Versicherungen'), lessThan(top('Auto')));
      expect(left('Auto'), greaterThan(left('Versicherungen')));
      expect(left('Haus'), left('Versicherungen'));
      expect(find.text('1 Dokument'), findsOneWidget);
      expect(find.text('3 Dokumente'), findsOneWidget);
      expect(find.text('Keine Dokumente'), findsOneWidget);

      await tester.tap(find.text('Auto'));
      expect(opened.single.id, 2);
    });

    testWidgets('without folders offers to file the first', (tester) async {
      final created = <int>[];
      await show(tester, of: const [], created: created);

      expect(find.text('Noch keine Ordner'), findsOneWidget);
      await tester.tap(find.text('Neuer Ordner'));
      expect(created, [1]);
    });

    testWidgets('without folders offers nothing to an account that may only '
        'read', (tester) async {
      await show(tester, of: const [], canWrite: false);

      expect(find.text('Noch keine Ordner'), findsOneWidget);
      expect(find.text('Neuer Ordner'), findsNothing);
    });

    testWidgets('an account that may only read sees the folders and opens '
        'none', (tester) async {
      final opened = <DocumentFolder>[];
      await show(tester, canWrite: false, opened: opened);

      expect(find.text('Versicherungen'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
      await tester.tap(find.text('Auto'));
      expect(opened, isEmpty);
    });

    testWidgets('counts in English too', (tester) async {
      await show(tester, locale: 'en');

      expect(find.text('1 document'), findsOneWidget);
      expect(find.text('3 documents'), findsOneWidget);
      expect(find.text('No documents'), findsOneWidget);
    });
  });

  group('the sheet', () {
    const impactEmpty = FolderDeleteImpact(
      folders: 2,
      documents: 0,
      canDeleteDocuments: true,
      snapshot: 's',
    );

    Future<void> open(
      WidgetTester tester, {
      DocumentFolder? folder,
      List<DocumentFolder> among = folders,
      List<(String, int?)>? saved,
      FolderFailure? answer,
      FolderDeleteImpact? impact,
      FolderFailure? impactFailure,
      List<bool>? deleted,
      FolderFailure? deleteAnswer,
    }) async {
      await pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (context) => FolderSheet(
                  folder: folder,
                  folders: among,
                  onSave: (name, parentId) async {
                    saved?.add((name, parentId));
                    return answer;
                  },
                  onImpact: folder == null
                      ? null
                      : () async => (impact: impact, failure: impactFailure),
                  onDelete: folder == null
                      ? null
                      : (impact, withDocuments) async {
                          deleted?.add(withDocuments);
                          return deleteAnswer;
                        },
                ),
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
        'de',
      );
      await tester.tap(find.text('öffnen'));
      await tester.pumpAndSettle();
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
    }

    /// The places the sheet offers, as it names them.
    Future<List<String>> places(WidgetTester tester) async {
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      final items = tester.widgetList<DropdownMenuItem<int>>(
        find.byType(DropdownMenuItem<int>),
      );
      final names = {for (final item in items) (((item.child as Text).data)!)}
          .toList();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      return names;
    }

    testWidgets('files a new folder at the top', (tester) async {
      final saved = <(String, int?)>[];
      await open(tester, saved: saved);
      expect(find.text('Neuer Ordner'), findsOneWidget);
      expect(find.text('Löschen'), findsNothing);
      expect(find.text('Oberste Ebene'), findsOneWidget);

      await save(tester);
      expect(find.text('Der Name fehlt.'), findsOneWidget);
      expect(saved, isEmpty);

      await tester.enterText(find.byType(TextField), ' Schule ');
      await save(tester);

      expect(saved.single, ('Schule', null));
      expect(find.text('Neuer Ordner'), findsNothing);
    });

    testWidgets('files a new folder in the one that was chosen', (
      tester,
    ) async {
      final saved = <(String, int?)>[];
      await open(tester, saved: saved);

      await tester.enterText(find.byType(TextField), 'TÜV');
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Versicherungen · Auto').last);
      await tester.pumpAndSettle();
      await save(tester);

      expect(saved.single, ('TÜV', 2));
    });

    testWidgets('offers every folder above the fifth level to a new one', (
      tester,
    ) async {
      await open(
        tester,
        among: const [
          DocumentFolder(id: 1, name: 'E1'),
          DocumentFolder(id: 2, name: 'E2', parentId: 1),
          DocumentFolder(id: 3, name: 'E3', parentId: 2),
          DocumentFolder(id: 4, name: 'E4', parentId: 3),
          DocumentFolder(id: 5, name: 'E5', parentId: 4),
        ],
      );

      expect(await places(tester), [
        'Oberste Ebene',
        'E1',
        'E1 · E2',
        'E1 · E2 · E3',
        'E1 · E2 · E3 · E4',
      ]);
    });

    testWidgets('offers a folder neither itself nor what is under it', (
      tester,
    ) async {
      await open(tester, folder: insurance);
      expect(find.text('Ordner ändern'), findsOneWidget);

      expect(await places(tester), ['Oberste Ebene', 'Haus']);
    });

    testWidgets('sends the name and the place of a folder as they stand', (
      tester,
    ) async {
      final saved = <(String, int?)>[];
      await open(tester, folder: car, saved: saved);
      expect(find.text('Versicherungen'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Fahrzeuge');
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Haus').last);
      await tester.pumpAndSettle();
      await save(tester);

      expect(saved.single, ('Fahrzeuge', 3));
    });

    testWidgets('says a name that is taken at the name and stays', (
      tester,
    ) async {
      await open(
        tester,
        folder: car,
        answer: const FolderFailure(FolderFailureKind.nameTaken),
      );
      await save(tester);

      expect(
        find.text('Dort gibt es schon einen Ordner mit diesem Namen.'),
        findsOneWidget,
      );
      expect(find.text('Ordner ändern'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Auto'), findsOneWidget);
    });

    testWidgets('says a place that is gone or too deep at the place', (
      tester,
    ) async {
      await open(
        tester,
        folder: car,
        answer: const FolderFailure(FolderFailureKind.parentMissing),
      );
      await save(tester);
      expect(
        find.text('Diesen Ordner gibt es nicht mehr. Wähle einen anderen.'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      await open(
        tester,
        folder: car,
        answer: const FolderFailure(FolderFailureKind.tooDeep),
      );
      await save(tester);
      expect(
        find.text('Ordner lassen sich höchstens fünf Ebenen tief schachteln.'),
        findsOneWidget,
      );
      expect(find.text('Ordner ändern'), findsOneWidget);
    });

    testWidgets('says what else stood in the way and keeps what was '
        'entered', (tester) async {
      await open(
        tester,
        answer: const FolderFailure(FolderFailureKind.offline),
      );
      await tester.enterText(find.byType(TextField), 'Schule');
      await save(tester);

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Schule'), findsOneWidget);
    });

    testWidgets('deletes an empty folder after naming what is under it', (
      tester,
    ) async {
      final deleted = <bool>[];
      await open(
        tester,
        folder: insurance,
        impact: impactEmpty,
        deleted: deleted,
      );

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Ordner „Versicherungen“ löschen?'), findsOneWidget);
      expect(find.text('Ein Unterordner wird mit gelöscht.'), findsOneWidget);
      expect(find.text('Ordner und Dokumente löschen'), findsNothing);

      await tester.tap(find.widgetWithText(FilledButton, 'Löschen'));
      await tester.pumpAndSettle();

      expect(deleted, [false]);
      expect(find.text('Ordner ändern'), findsNothing);
    });

    testWidgets('deletes nothing where the person gives up', (tester) async {
      final deleted = <bool>[];
      await open(tester, folder: house, impact: impactEmpty, deleted: deleted);

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      expect(deleted, isEmpty);
      expect(find.text('Ordner ändern'), findsOneWidget);
    });

    testWidgets('lets the person keep the documents of a folder or delete '
        'them along', (tester) async {
      const impact = FolderDeleteImpact(
        folders: 2,
        documents: 2,
        canDeleteDocuments: true,
        linked: {'tasks': 2, 'budget': 1},
        snapshot: 's',
      );
      final deleted = <bool>[];
      await open(tester, folder: insurance, impact: impact, deleted: deleted);

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Im Ordner liegen 2 Dokumente. Ein Unterordner wird mit gelöscht.',
        ),
        findsOneWidget,
      );
      expect(find.text('Aufgaben: 2 · Budget: 1'), findsOneWidget);
      expect(
        find.text('Du darfst nicht alle Dokumente in diesem Ordner löschen.'),
        findsNothing,
      );
      await tester.tap(find.text('Nur Ordner löschen, Dokumente behalten'));
      await tester.pumpAndSettle();
      expect(deleted, [false]);

      await tester.pumpWidget(const SizedBox());
      await open(tester, folder: insurance, impact: impact, deleted: deleted);
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ordner und Dokumente löschen'));
      await tester.pumpAndSettle();
      expect(deleted, [false, true]);
    });

    testWidgets('does not offer to delete documents that are somebody '
        'else\'s', (tester) async {
      final deleted = <bool>[];
      await open(
        tester,
        folder: house,
        impact: const FolderDeleteImpact(
          folders: 1,
          documents: 1,
          canDeleteDocuments: false,
        ),
        deleted: deleted,
      );

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Im Ordner liegt ein Dokument.'), findsOneWidget);
      expect(
        find.text('Du darfst nicht alle Dokumente in diesem Ordner löschen.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Ordner und Dokumente löschen'));
      await tester.pumpAndSettle();
      expect(deleted, isEmpty);

      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(deleted, isEmpty);
      expect(find.text('Ordner ändern'), findsOneWidget);
    });

    testWidgets('asks nothing where the preview is not to be had', (
      tester,
    ) async {
      final deleted = <bool>[];
      await open(
        tester,
        folder: house,
        impactFailure: const FolderFailure(FolderFailureKind.offline),
        deleted: deleted,
      );

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('Ordner „Haus“ löschen?'), findsNothing);
      expect(deleted, isEmpty);
    });

    testWidgets('says what the server refused about the deletion and '
        'stays', (tester) async {
      await open(
        tester,
        folder: house,
        impact: impactEmpty,
        deleteAnswer: const FolderFailure(
          FolderFailureKind.partial,
          deleted: 2,
          failed: 1,
        ),
      );

      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Löschen'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Dokumente gelöscht: 2. Nicht gelöscht: 1. Der Ordner blieb '
          'erhalten.',
        ),
        findsOneWidget,
      );
      expect(find.text('Ordner ändern'), findsOneWidget);
    });
  });

  test('every refusal has its words in both languages', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l = lookupAppLocalizations(locale);
      final texts = {
        for (final kind in FolderFailureKind.values)
          folderFailureText(l, FolderFailure(kind)),
      };
      // Reading and seeing are told apart, and so is everything else.
      expect(texts, hasLength(FolderFailureKind.values.length));
      for (final module in folderLinkedModules) {
        expect(folderLinkedName(l, module), isNot(module));
      }
    }
  });
}
