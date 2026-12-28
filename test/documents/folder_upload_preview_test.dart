import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/documents/document_uploader.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/documents/folder_upload.dart';
import 'package:yuvomi_mobile/core/documents/folder_writer.dart';
import 'package:yuvomi_mobile/features/documents/folder_upload_preview.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// What the form shows of a folder that is to be uploaded.
void main() {
  setUpAll(initializeDateFormatting);

  const stamp = '2026-12-02 21-30';
  const types = {'application/pdf', 'text/plain'};

  TreeFile file(String path, {int? size = 100}) =>
      TreeFile(path: path, uri: 'content://tree/$path', size: size);

  final files = [
    file('Steuer/bescheid.pdf'),
    file('Steuer/2026/beleg.pdf'),
    file('Steuer/2026/leer.pdf', size: 0),
    file('Steuer/film.mp4'),
  ];
  const existing = [
    DocumentFolder(id: 1, name: 'Steuer'),
    DocumentFolder(id: 2, name: '2026', parentId: 1),
  ];
  const there = HouseholdDocument(
    id: 7,
    name: 'bescheid',
    originalName: 'Bescheid.pdf',
    category: 'taxes',
    folderId: 1,
    createdBy: 1,
  );

  FolderUploadPlan plan({
    List<DocumentFolder> folders = const [],
    List<HouseholdDocument> documents = const [],
    Set<String> duplicate = const {},
    bool keepBoth = false,
    Set<String> done = const {},
  }) => planFolderUpload(
    files,
    folders: folders,
    documents: documents,
    maxSize: 5 * 1024 * 1024,
    types: types,
    stamp: stamp,
    duplicate: duplicate,
    keepBoth: keepBoth,
    done: done,
  );

  late List<(String, bool)> merges;
  late List<bool> both;

  setUp(() {
    merges = [];
    both = [];
  });

  Future<void> show(
    WidgetTester tester,
    FolderUploadPlan plan, {
    Map<String, TreeFailure> failed = const {},
    bool more = false,
    int? maxSize = 5 * 1024 * 1024,
    bool keepBoth = false,
    String? sending,
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: FolderUploadPreview(
              plan: plan,
              failed: failed,
              more: more,
              maxSize: maxSize,
              keepBoth: keepBoth,
              sending: sending,
              onMerge: (key, merge) => merges.add((key, merge)),
              onKeepBoth: both.add,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  String? under(WidgetTester tester, String title) {
    final tile = tester.widget<ListTile>(
      find
          .ancestor(of: find.text(title), matching: find.byType(ListTile))
          .first,
    );
    return (tile.subtitle as Text?)?.data;
  }

  testWidgets('names the folder, counts what happens, and says of each '
      'folder and file what becomes of it', (tester) async {
    await show(tester, plan());

    expect(find.text('Ordner „Steuer“'), findsOneWidget);
    expect(
      find.text('2 Dateien · 2 neue Ordner · 2 gehen nicht'),
      findsOneWidget,
    );
    expect(under(tester, 'Steuer'), 'Wird angelegt');
    expect(under(tester, '2026'), 'Wird angelegt');
    expect(under(tester, 'bescheid.pdf'), 'Wird hochgeladen');
    expect(under(tester, 'beleg.pdf'), 'Wird hochgeladen');
    // No choices where nothing is there already.
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.text('Vorhandene Ordner'), findsNothing);
    expect(
      find.text(
        'Jede Datei darf höchstens 5,0 MB groß sein. Leere Ordner werden '
        'nicht angelegt.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('lists what cannot go apart, each with its reason', (
    tester,
  ) async {
    await show(tester, plan());

    expect(find.text('Gehen nicht (2)'), findsOneWidget);
    expect(under(tester, 'Steuer/2026/leer.pdf'), 'Die Datei ist leer.');
    expect(
      under(tester, 'Steuer/film.mp4'),
      'Diese Art von Datei nimmt der Server nicht.',
    );
  });

  testWidgets('a folder that is there is used unless the person switches '
      'that off', (tester) async {
    await show(tester, plan(folders: existing));

    expect(find.text('2 Dateien · 2 gehen nicht'), findsOneWidget);
    expect(under(tester, 'Steuer'), 'Gibt es schon, wird mitbenutzt');
    expect(find.text('Vorhandene Ordner'), findsOneWidget);
    expect(find.text('Steuer · 2026'), findsOneWidget);
    expect(find.text('Mitbenutzen'), findsNWidgets(2));

    await tester.tap(find.byType(Switch).first);
    expect(merges, [('Steuer', false)]);
  });

  testWidgets('a folder filed next to the one that is there shows its '
      'dated name and can be switched back', (tester) async {
    await show(tester, plan(folders: existing, duplicate: {'Steuer'}));

    expect(find.text('Steuer - $stamp'), findsOneWidget);
    expect(find.text('Daneben neu: Steuer - $stamp'), findsOneWidget);
    // What lies in a new folder meets nothing.
    expect(find.byType(Switch), findsOneWidget);

    await tester.tap(find.byType(Switch));
    expect(merges, [('Steuer', true)]);
  });

  testWidgets('a file that is there is left out, or filed next to it', (
    tester,
  ) async {
    await show(tester, plan(folders: existing, documents: const [there]));

    expect(
      under(tester, 'bescheid.pdf'),
      'Gibt es dort schon, wird übersprungen',
    );
    expect(
      find.text('1 Datei · 1 übersprungen · 2 gehen nicht'),
      findsOneWidget,
    );
    expect(find.text('Vorhandene Dateien überspringen'), findsOneWidget);
    expect(
      find.textContaining('Eine Datei gibt es am Ziel schon.'),
      findsOneWidget,
    );

    await tester.tap(find.byType(Switch).last);
    expect(both, [true]);

    await show(
      tester,
      plan(folders: existing, documents: const [there], keepBoth: true),
      keepBoth: true,
    );
    expect(under(tester, 'bescheid - $stamp.pdf'), 'Wird hochgeladen');
    await tester.tap(find.byType(Switch).last);
    expect(both, [true, false]);
  });

  testWidgets('after a run it says what is filed and why the rest is '
      'not', (tester) async {
    await show(
      tester,
      plan(done: {'Steuer/bescheid.pdf'}),
      failed: const {
        'Steuer/2026': TreeFailure(folder: FolderFailureKind.nameTaken),
        'Steuer/2026/beleg.pdf': TreeFailure(),
      },
    );

    expect(under(tester, 'bescheid.pdf'), 'Hochgeladen');
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
    expect(under(tester, '2026'), contains('Namen'));
    expect(
      under(tester, 'beleg.pdf'),
      'Der Ordner darüber wurde nicht angelegt.',
    );
  });

  testWidgets('a file the server refused says so with the limit', (
    tester,
  ) async {
    await show(
      tester,
      plan(),
      failed: const {
        'Steuer/bescheid.pdf': TreeFailure(
          file: DocumentUploadFailure.tooLarge,
          maxSize: 5 * 1024 * 1024,
        ),
      },
    );

    expect(under(tester, 'bescheid.pdf'), contains('5,0 MB'));
  });

  testWidgets('shows which one is on its way, and that files are missing '
      'from a very large folder', (tester) async {
    await show(
      tester,
      plan(),
      sending: 'Steuer/2026/beleg.pdf',
      more: true,
      maxSize: null,
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      find.text(
        'Der Ordner enthält mehr als 200 Dateien. Die übrigen fehlen hier.',
      ),
      findsOneWidget,
    );
    expect(find.text('Leere Ordner werden nicht angelegt.'), findsOneWidget);
  });

  testWidgets('says all of it in English too', (tester) async {
    await show(
      tester,
      plan(folders: existing, documents: const [there]),
      locale: 'en',
    );

    expect(find.text('Folder “Steuer”'), findsOneWidget);
    expect(find.text('1 file · 1 skipped · 2 cannot go'), findsOneWidget);
    expect(under(tester, 'Steuer'), 'Exists already, will be used');
    expect(under(tester, 'beleg.pdf'), 'Will be uploaded');
    expect(under(tester, 'bescheid.pdf'), 'Is there already, will be skipped');
    expect(find.text('Existing folders'), findsOneWidget);
    expect(find.text('Skip existing files'), findsOneWidget);
    expect(find.text('Cannot go (2)'), findsOneWidget);
    expect(
      under(tester, 'Steuer/film.mp4'),
      'The server does not take this kind of file.',
    );
  });
}
