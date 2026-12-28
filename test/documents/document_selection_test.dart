import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/documents/document_writer.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/features/documents/document_selection.dart';
import 'package:yuvomi_mobile/features/documents/documents_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// Choosing several documents in the list, the head that goes with it, and
/// what the app says afterwards.
void main() {
  setUpAll(initializeDateFormatting);

  final today = DateTime.utc(2026, 11, 28);
  const folders = [DocumentFolder(id: 1, name: 'Versicherungen')];
  const police = HouseholdDocument(
    id: 1,
    name: 'Haftpflicht Police',
    originalName: 'police.pdf',
    category: 'insurance',
    folderId: 1,
    createdBy: 1,
  );
  const pass = HouseholdDocument(
    id: 2,
    name: 'Impfpass',
    originalName: 'impfpass.png',
    category: 'medical',
    createdBy: 1,
  );
  const theirs = HouseholdDocument(
    id: 3,
    name: 'Zeugnis',
    originalName: 'zeugnis.pdf',
    category: 'school',
    createdBy: 4,
  );

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    String locale = 'de',
    PreferredSizeWidget? bar,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(appBar: bar, body: child),
      ),
    );
    await tester.pump();
  }

  group('the list', () {
    late DocumentSelection selection;
    late List<HouseholdDocument> opened;

    setUp(() {
      selection = DocumentSelection();
      opened = [];
    });

    Widget list({bool mayChoose = true}) => DocumentsList(
      documents: const [police, pass, theirs],
      folders: folders,
      today: today,
      selection: mayChoose ? selection : null,
      manageable: mayChoose ? const {1, 2} : const {},
      onOpen: opened.add,
    );

    testWidgets('a long press begins to choose, with that document', (
      tester,
    ) async {
      await show(tester, list());

      await tester.longPress(find.text('Impfpass'));
      await tester.pump();

      expect(selection.active, isTrue);
      expect(selection.ids, {2});
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.radio_button_unchecked), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });

    testWidgets('while choosing, a tap chooses and takes back, and opens '
        'nothing', (tester) async {
      await show(tester, list());
      selection.start(2);
      await tester.pump();

      await tester.tap(find.text('Haftpflicht Police'));
      await tester.pump();
      expect(selection.ids, {1, 2});

      await tester.tap(find.text('Impfpass'));
      await tester.pump();
      expect(selection.ids, {1});
      expect(opened, isEmpty);
    });

    testWidgets('a document of somebody else cannot be chosen', (tester) async {
      await show(tester, list());

      // Nothing listens for the long press: it ends as a tap.
      await tester.longPress(find.text('Zeugnis'));
      await tester.pump();
      expect(selection.active, isFalse);
      opened.clear();

      selection.start();
      await tester.pump();
      await tester.tap(find.text('Zeugnis'));
      await tester.pump();

      expect(selection.ids, isEmpty);
      expect(opened, isEmpty);
      // The two that can be chosen show the circle, this one its file.
      expect(find.byIcon(Icons.radio_button_unchecked), findsNWidgets(2));
      expect(find.byIcon(Icons.picture_as_pdf_outlined), findsNothing);
      expect(find.byIcon(Icons.insert_drive_file_outlined), findsOneWidget);
    });

    testWidgets('"all" means what the list shows under its filters, and '
        'once more takes them back', (tester) async {
      await show(tester, list());
      selection.start();
      await tester.pump();
      expect(selection.onOffer, unorderedEquals([1, 2]));

      await tester.enterText(find.byType(TextField), 'impf');
      await tester.pump();
      selection.toggleAll();
      await tester.pump();

      expect(selection.ids, {2});
      expect(selection.all, isTrue);

      selection.toggleAll();
      expect(selection.ids, isEmpty);
    });

    testWidgets('ending it leaves the list as it was', (tester) async {
      await show(tester, list());
      selection.start(1);
      await tester.pump();

      selection.stop();
      await tester.pump();

      expect(selection.ids, isEmpty);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      await tester.tap(find.text('Impfpass'));
      expect(opened.single.id, 2);
    });

    testWidgets('an account that may only read chooses nothing', (
      tester,
    ) async {
      await show(tester, list(mayChoose: false));

      await tester.longPress(find.text('Impfpass'));
      await tester.pump();

      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.radio_button_unchecked), findsNothing);
      expect(find.byIcon(Icons.chevron_right), findsNWidgets(3));
    });
  });

  group('the head', () {
    late List<BulkAction> actions;
    late int all;
    late int closed;

    setUp(() {
      actions = [];
      all = closed = 0;
    });

    DocumentSelectionBar bar({
      int count = 2,
      bool archive = false,
      bool allChosen = false,
      bool busy = false,
    }) => DocumentSelectionBar(
      count: count,
      archive: archive,
      allChosen: allChosen,
      busy: busy,
      onAction: actions.add,
      onAll: () => all++,
      onClose: () => closed++,
    );

    testWidgets('says how many are chosen and moves, archives and deletes '
        'them', (tester) async {
      await show(tester, const SizedBox(), bar: bar());

      expect(find.text('2 ausgewählt'), findsOneWidget);
      await tester.tap(find.byTooltip('Verschieben'));
      await tester.tap(find.byTooltip('Archivieren'));
      await tester.tap(find.byTooltip('Löschen'));
      expect(actions, [BulkAction.move, BulkAction.archive, BulkAction.delete]);

      await tester.tap(find.byTooltip('Auswahl beenden'));
      expect(closed, 1);
    });

    testWidgets('does nothing while nothing is chosen, but offers '
        'everything', (tester) async {
      await show(tester, const SizedBox(), bar: bar(count: 0));

      await tester.tap(find.byTooltip('Verschieben'));
      await tester.tap(find.byTooltip('Löschen'));
      expect(actions, isEmpty);

      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alle auswählen'));
      await tester.pumpAndSettle();
      expect(all, 1);
    });

    testWidgets('in the archive it brings back instead of putting '
        'aside', (tester) async {
      await show(
        tester,
        const SizedBox(),
        bar: bar(archive: true, allChosen: true),
      );

      expect(find.byTooltip('Archivieren'), findsNothing);
      await tester.tap(find.byTooltip('Wiederherstellen'));
      expect(actions, [BulkAction.restore]);

      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      expect(find.text('Keine auswählen'), findsOneWidget);
    });

    testWidgets('while it writes nothing else can be started', (tester) async {
      await show(tester, const SizedBox(), bar: bar(busy: true));

      expect(find.byTooltip('Verschieben'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byTooltip('Auswahl beenden'));
      expect(closed, 0);
    });
  });

  testWidgets('asking for the folder names "no folder" and every path', (
    tester,
  ) async {
    final answers = <({int? folderId})?>[];
    await show(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => answers.add(
            await askDocumentFolder(context, const [
              (id: 1, path: 'Versicherungen'),
              (id: 2, path: 'Versicherungen · Auto'),
            ]),
          ),
          child: const Text('auf'),
        ),
      ),
    );

    await tester.tap(find.text('auf'));
    await tester.pumpAndSettle();
    expect(find.text('Verschieben nach'), findsOneWidget);
    expect(find.text('Versicherungen'), findsOneWidget);
    await tester.tap(find.text('Versicherungen · Auto'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('auf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ohne Ordner'));
    await tester.pumpAndSettle();

    expect(answers, [(folderId: 2), (folderId: null)]);
  });

  test('afterwards the app says how many it were and why not all', () {
    final de = lookupAppLocalizations(const Locale('de'));
    final en = lookupAppLocalizations(const Locale('en'));
    const all = (done: 3, total: 3, failure: null);
    const part = (done: 2, total: 3, failure: DocumentWriteFailure.gone);
    const none = (done: 0, total: 3, failure: DocumentWriteFailure.offline);

    expect(
      bulkOutcomeText(de, BulkAction.move, all),
      '3 Dokumente verschoben.',
    );
    expect(
      bulkOutcomeText(de, BulkAction.archive, (
        done: 1,
        total: 1,
        failure: null,
      )),
      '1 Dokument archiviert.',
    );
    expect(
      bulkOutcomeText(de, BulkAction.restore, all),
      '3 Dokumente wiederhergestellt.',
    );
    expect(
      bulkOutcomeText(de, BulkAction.delete, all),
      '3 Dokumente gelöscht.',
    );
    expect(
      bulkOutcomeText(de, BulkAction.move, part),
      '2 von 3 verschoben. Das Dokument gibt es nicht mehr.',
    );
    expect(bulkOutcomeText(de, BulkAction.delete, none), de.noteFailOffline);
    expect(bulkOutcomeText(en, BulkAction.move, all), '3 documents moved.');
    expect(
      bulkOutcomeText(en, BulkAction.delete, part),
      startsWith('2 of 3 deleted. '),
    );
  });
}
