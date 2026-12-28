import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/paperless_folders.dart';
import 'package:yuvomi_mobile/core/documents/pdf_pages.dart';
import 'package:yuvomi_mobile/core/share/file_out.dart';
import 'package:yuvomi_mobile/core/share/page_out.dart';
import 'package:yuvomi_mobile/features/documents/paperless_folders_screen.dart';

import '../account/account_pages.dart';
import '../support/leave_page.dart';

/// A picture of one pixel.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

class _Pdf implements PdfPages {
  final asked = <String>[];

  @override
  Future<PdfPage?> render(String path, int page, int width) async {
    asked.add(path);
    return PdfPage(png: _png, pages: 1, width: 100, height: 141);
  }
}

/// Lays nothing down: a widget test has no time for files.
class _Files extends PreviewFiles {
  @override
  Future<File> park(Uint8List bytes) async => File('/parked.pdf');

  @override
  Future<void> drop(File file) async {}
}

class _Out implements FileOut {
  final shared = <String>[];
  var outcome = OutOutcome.done;

  @override
  Future<OutOutcome> shareFile(
    String fileName,
    List<int> bytes,
    String mime,
  ) async {
    shared.add('$fileName $mime ${bytes.length}');
    return outcome;
  }
}

/// The Paperless folders, what stands in one, a document of it, the form of
/// a folder and the settings.
void main() {
  late AccountPages app;
  late _Pdf pdf;
  late _Out out;

  const ben = 2;

  setUpAll(initializeDateFormatting);

  setUp(() {
    app = AccountPages();
    pdf = _Pdf();
    out = _Out();
  });

  Future<void> member() async {
    await app.db.close();
    app = AccountPages(role: 'member');
    app.server.role = 'member';
  }

  Map<String, dynamic> document(
    int id,
    String title, {
    String? filename,
    List<int> tags = const [],
    Map<String, Object?>? display,
    bool url = true,
  }) => {
    'id': '$id',
    'title': title,
    'filename': filename ?? '$id.pdf',
    'created': '2026-11-15T00:00:00Z',
    'url': url ? 'https://paperless.example.org/documents/$id/details' : null,
    'tags': tags,
    'display': ?display,
  };

  Future<void> show(WidgetTester tester, {bool signedOut = false}) async {
    for (final (id, name) in const [(1, 'Ada'), (2, 'Ben')]) {
      await app.db
          .into(app.db.members)
          .insert(
            MembersCompanion.insert(
              id: Value(id),
              displayName: name,
              avatarColor: '#0A84FF',
            ),
          );
    }
    await app.show(
      tester,
      const PaperlessFoldersScreen(),
      signedOut: signedOut,
      overrides: [
        pdfPagesProvider.overrideWithValue(pdf),
        previewFilesProvider.overrideWithValue(_Files()),
        fileOutProvider.overrideWithValue(out),
      ],
      routes: {
        '/more/documents/paperless/:id': (_, state) => PaperlessFolderScreen(
          folderId: int.parse(state.pathParameters['id']!),
          folder: state.extra as PaperlessFolder?,
        ),
        '/more/admin': (_, _) =>
            const Scaffold(body: Text('Seite der Verwaltung')),
      },
    );
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.tap(what);
    await app.settle(tester);
  }

  Finder key(String name) => find.byKey(ValueKey(name));

  /// Opens the dialog with the tags. A circle turns behind it as long as it
  /// stands, so there is no waiting for the page to rest.
  Future<void> openTags(WidgetTester tester) async {
    await tester.tap(key('paperless tags change'));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> tick(WidgetTester tester, int tag) async {
    await tester.tap(key('paperless tag $tag'));
    await tester.pump();
  }

  Future<void> choose(WidgetTester tester, String field, String text) async {
    await tap(tester, key(field));
    await tap(tester, find.text(text).last);
  }

  bool selected(WidgetTester tester, String chip) =>
      tester.widget<FilterChip>(key(chip)).selected;

  group('the folders', () {
    testWidgets('come by name with where they come from', (tester) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder('Steuer')
        ..addPaperlessFolder(
          'Arzt',
          tagFilter: {
            'match': 'any',
            'tag_ids': [3],
          },
        );
      await show(tester);

      expect(
        [
          for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
            '${(tile.title! as Text).data}: ${(tile.subtitle! as Text).data}',
        ],
        ['Arzt: Tag-Filter', 'Steuer: Gespeicherte Paperless-Ansicht'],
      );
    });

    testWidgets('are not there: the page says so', (tester) async {
      await show(tester);
      expect(
        find.text('Für dich ist keine Paperless-Ansicht eingebunden.'),
        findsOneWidget,
      );
    });

    testWidgets('cannot be read: it says why, and trying again helps', (
      tester,
    ) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder('Steuer');
      app.server.offline = true;
      await show(tester, signedOut: true);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);

      app.server.offline = false;
      await tap(tester, find.text('Erneut versuchen'));
      expect(find.text('Steuer'), findsOneWidget);
    });

    testWidgets('refresh shows one that is new', (tester) async {
      app.server.connectDms();
      await show(tester);
      app.server.addPaperlessFolder('Steuer');

      await tap(tester, find.byTooltip('Aktualisieren'));
      expect(find.text('Steuer'), findsOneWidget);
    });

    testWidgets('of somebody else have no menu, and a member adds none', (
      tester,
    ) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder('Meiner')
        ..addPaperlessFolder('Bens', createdBy: ben);
      await show(tester);
      expect(key('paperless menu 1'), findsOneWidget);
      expect(key('paperless menu 2'), findsNothing);
      expect(key('paperless add'), findsOneWidget);
    });

    testWidgets('for a member there is only looking', (tester) async {
      await member();
      app.server
        ..connectDms()
        ..addPaperlessFolder('Bens', createdBy: ben);
      await show(tester);
      expect(find.text('Bens'), findsOneWidget);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      expect(key('paperless add'), findsNothing);
    });

    testWidgets('taking one away asks first and leaves the documents', (
      tester,
    ) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder('Steuer');
      await show(tester);

      await tap(tester, key('paperless menu 1'));
      await tap(tester, find.text('Ordnerverbindung entfernen'));
      expect(
        find.textContaining('Die Dokumente in Paperless bleiben erhalten.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Abbrechen'));
      expect(app.server.paperlessFolders, hasLength(1));

      await tap(tester, key('paperless menu 1'));
      await tap(tester, find.text('Ordnerverbindung entfernen'));
      await tap(tester, find.text('Ordnerverbindung entfernen').last);
      expect(app.server.paperlessFolders, isEmpty);
      expect(find.text('Ordnerverbindung entfernt.'), findsOneWidget);
      expect(find.text('Steuer'), findsNothing);
    });

    testWidgets('one already gone is said to be gone', (tester) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder('Steuer');
      await show(tester);
      app.server.paperlessFolders.clear();

      await tap(tester, key('paperless menu 1'));
      await tap(tester, find.text('Ordnerverbindung entfernen'));
      await tap(tester, find.text('Ordnerverbindung entfernen').last);
      expect(find.textContaining('nicht mehr verfügbar'), findsOneWidget);
    });

    testWidgets('are read anew also for whoever left before one was taken away '
        'or changed', (tester) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder('Steuer')
        ..addPaperlessFolder('Auto');
      await show(tester);
      // The documents under this page hold on to the list.
      final kept = app.container.listen(paperlessFoldersProvider, (_, _) {});
      addTearDown(kept.close);
      List<String> names() => [
        for (final folder in kept.read().value!) folder.name,
      ];
      void back() =>
          tester.state<NavigatorState>(find.byType(Navigator).last).pop();
      expect(names(), ['Auto', 'Steuer']);

      await tap(tester, key('paperless menu 2'));
      await tap(tester, find.text('Paperless-Ordner bearbeiten'));
      await tester.enterText(find.byType(TextField).first, 'Wagen');
      await leaveDuring(
        tester,
        app.server,
        'PUT',
        () => tester.tap(find.text('Speichern')),
        leave: back,
      );
      expect(names(), ['Steuer', 'Wagen']);
      expect(find.text('Wagen'), findsOneWidget);

      await tap(tester, key('paperless menu 1'));
      await tap(tester, find.text('Ordnerverbindung entfernen'));
      await leaveDuring(
        tester,
        app.server,
        'DELETE',
        () => tester.tap(find.text('Ordnerverbindung entfernen').last),
      );
      expect(names(), ['Wagen']);
    });

    testWidgets('leaving the page while one is taken away is no accident', (
      tester,
    ) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder('Steuer');
      await show(tester);
      await tap(tester, key('paperless menu 1'));
      await tap(tester, find.text('Ordnerverbindung entfernen'));
      await leaveDuring(tester, app.server, 'DELETE', () async {
        await tester.tap(find.text('Ordnerverbindung entfernen').last);
      });
      expect(find.text('anderswo'), findsOneWidget);
      expect(find.byType(PaperlessFoldersScreen), findsNothing);
      expect(app.server.paperlessFolders, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  group('one folder', () {
    testWidgets('shows count, picture and the fields the household chose', (
      tester,
    ) async {
      app.server
        ..connectDms()
        ..paperlessDisplayFields = ['created', 'correspondent']
        ..dmsThumbnails.add('7')
        ..addPaperlessFolder(
          'Steuer',
          documents: [
            document(
              7,
              'Bescheid',
              display: {'created': '2026-03-01', 'correspondent': 'Finanzamt'},
            ),
            document(8, 'Beleg', display: {'created': null}),
          ],
        );
      await show(tester);
      await tap(tester, find.text('Steuer'));

      expect(find.widgetWithText(AppBar, 'Steuer'), findsOneWidget);
      expect(find.text('2 Dokumente'), findsOneWidget);
      expect(
        find.text('Dokumentdatum: 01.03.2026\nKorrespondent: Finanzamt'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: key('paperless document 7'),
          matching: find.byType(Image),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: key('paperless document 8'),
          matching: find.byIcon(Icons.description_outlined),
        ),
        findsOneWidget,
      );
    });

    testWidgets('without documents says so', (tester) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder('Leer');
      await show(tester);
      await tap(tester, find.text('Leer'));
      expect(
        find.text('Diese Paperless-Ansicht enthält keine Dokumente.'),
        findsOneWidget,
      );
    });

    testWidgets('with 60 comes in two pages, and what is there stays when '
        'the second fails', (tester) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder(
          'Steuer',
          documents: [for (var i = 1; i <= 60; i++) document(i, 'Beleg $i')],
        );
      await show(tester);
      await tap(tester, find.text('Steuer'));
      expect(find.text('60 Dokumente'), findsOneWidget);

      final list = find.descendant(
        of: key('paperless documents'),
        matching: find.byType(Scrollable),
      );
      Future<void> down(Finder to) async {
        await tester.scrollUntilVisible(to, 600, scrollable: list.first);
        await app.settle(tester);
      }

      app.server.refusals.add((
        method: 'GET',
        path: '/documents/dms/paperless/folders/1/documents',
        status: 502,
        reason: 'paperless_unavailable',
      ));
      await down(key('paperless more'));
      await tap(tester, key('paperless more'));
      await down(key('paperless more'));
      expect(find.text('Beleg 50'), findsOneWidget);
      expect(
        find.textContaining('Paperless ist nicht erreichbar'),
        findsOneWidget,
      );

      await tap(tester, key('paperless more'));
      await down(find.text('Beleg 60'));
      expect(find.text('Beleg 60'), findsOneWidget);
      expect(key('paperless more'), findsNothing);
      expect(find.textContaining('nicht erreichbar'), findsNothing);
    });

    testWidgets('that cannot be read anew are asked for again, not the next '
        'page', (tester) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder('Steuer', documents: [document(7, 'Bescheid')]);
      await show(tester);
      await tap(tester, find.text('Steuer'));
      expect(key('paperless more'), findsNothing);

      app.server.refusals.add((
        method: 'GET',
        path: '/documents/dms/paperless/folders/1/documents',
        status: 502,
        reason: 'paperless_unavailable',
      ));
      await tap(tester, find.byTooltip('Aktualisieren'));
      expect(find.text('Bescheid'), findsOneWidget);
      expect(find.textContaining('nicht erreichbar'), findsOneWidget);
      expect(find.text('Weitere Dokumente laden'), findsNothing);

      app.server.paperlessDocuments[1]!.add(document(8, 'Quittung'));
      await tap(tester, find.text('Erneut versuchen'));
      expect(find.text('Quittung'), findsOneWidget);
      expect(find.text('2 Dokumente'), findsOneWidget);
      expect(find.textContaining('nicht erreichbar'), findsNothing);
      expect(key('paperless more'), findsNothing);
    });

    testWidgets('stand there once, also when one was added in Paperless '
        'between two pages', (tester) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder(
          'Steuer',
          documents: [for (var i = 1; i <= 51; i++) document(i, 'Beleg $i')],
        );
      await show(tester);
      await tap(tester, find.text('Steuer'));
      app.server.paperlessDocuments[1]!.insert(0, document(99, 'Neu'));

      final list = find.descendant(
        of: key('paperless documents'),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        key('paperless more'),
        600,
        scrollable: list.first,
      );
      await tap(tester, key('paperless more'));
      await tester.scrollUntilVisible(
        find.text('Beleg 51'),
        600,
        scrollable: list.first,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Beleg 50'), findsOneWidget);
    });

    testWidgets('cannot be read without a token of one\'s own', (tester) async {
      app.server
        ..connectDms()
        ..paperlessTokenMode = 'personal'
        ..addPaperlessFolder('Steuer', documents: [document(7, 'Bescheid')]);
      await show(tester);
      await tap(tester, find.text('Steuer'));
      expect(find.textContaining('eigenen Paperless-Token'), findsOneWidget);

      app.server.paperlessPersonalToken = true;
      await tap(tester, find.text('Erneut versuchen'));
      expect(find.text('Bescheid'), findsOneWidget);
    });
  });

  group('a document', () {
    Future<void> open(WidgetTester tester, Map<String, dynamic> row) async {
      app.server
        ..connectDms()
        ..paperlessTags.addAll({3: 'Steuer', 5: 'Arzt'})
        ..paperlessDisplayFields = ['created']
        ..addPaperlessFolder('Steuer', documents: [row]);
      await show(tester);
      await tap(tester, find.text('Steuer'));
      await tap(tester, find.text(row['title'] as String));
    }

    testWidgets('shows its preview once somebody asks', (tester) async {
      await open(
        tester,
        document(7, 'Bescheid', display: {'created': '2026-03-01'}),
      );
      expect(find.text('7.pdf'), findsOneWidget);
      expect(find.text('Dokumentdatum: 01.03.2026'), findsOneWidget);
      expect(pdf.asked, isEmpty);

      await tap(tester, find.text('Vorschau laden'));
      expect(pdf.asked, ['/parked.pdf']);
    });

    testWidgets('of a type without a preview says so', (tester) async {
      app.server.paperlessTypes['7'] = 'application/zip';
      await open(tester, document(7, 'Archiv', filename: 'archiv.zip'));
      await tap(tester, find.text('Vorschau laden'));
      expect(
        find.textContaining('Für diesen Dateityp gibt es keine Vorschau'),
        findsOneWidget,
      );
    });

    testWidgets('is handed on, and it says where that did not work', (
      tester,
    ) async {
      await open(tester, document(7, 'Bescheid', filename: 'bescheid.pdf'));

      await tap(tester, key('paperless share'));
      expect(out.shared, ['bescheid.pdf application/pdf 4']);
      expect(find.byType(SnackBar), findsNothing);

      out.outcome = OutOutcome.noApp;
      await tap(tester, key('paperless share'));
      expect(
        find.text('Auf diesem Gerät nimmt keine App die Datei an.'),
        findsOneWidget,
      );
      out.outcome = OutOutcome.failed;
      await tap(tester, key('paperless share'));
      expect(
        find.text('Die Datei ließ sich nicht weitergeben.'),
        findsOneWidget,
      );
      app.server.offline = true;
      await tap(tester, key('paperless share'));
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(out.shared, hasLength(3));
    });

    testWidgets('opens in Paperless, or says that nothing took it', (
      tester,
    ) async {
      final launched = <Object?>[];
      Object answer = true;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        (call) async {
          if (call.method == 'launch') {
            launched.add((call.arguments as Map)['url']);
          }
          return answer;
        },
      );
      await open(tester, document(7, 'Bescheid'));

      await tap(tester, key('paperless open'));
      expect(launched, ['https://paperless.example.org/documents/7/details']);
      expect(find.byType(SnackBar), findsNothing);

      answer = false;
      await tap(tester, key('paperless open'));
      expect(find.text('Die Datei ließ sich nicht öffnen.'), findsOneWidget);
    });

    testWidgets('without an address has no way to Paperless', (tester) async {
      await open(tester, document(7, 'Bescheid', url: false));
      expect(key('paperless open'), findsNothing);
    });

    testWidgets('gets other tags, and the folder is read anew', (tester) async {
      await open(tester, document(7, 'Bescheid', tags: [3]));
      expect(find.widgetWithText(Chip, 'Steuer'), findsOneWidget);

      await openTags(tester);
      expect(find.text('Tags: Bescheid'), findsOneWidget);
      await tick(tester, 5);
      app.server.requests.clear();
      await tap(tester, key('paperless tags save'));

      expect(app.server.paperlessDocuments[1]!.single['tags'], [3, 5]);
      expect(find.text('Tags in Paperless gespeichert.'), findsOneWidget);
      expect(find.widgetWithText(Chip, 'Arzt'), findsOneWidget);
      expect(
        app.server.requests,
        contains('GET /documents/dms/paperless/folders/1/documents'),
      );
    });

    testWidgets('that leaves the folder with its tag shows the tags it has '
        'now', (tester) async {
      final account = app.server.connectDms()['id'] as int;
      app.server
        ..paperlessTags.addAll({3: 'Steuer', 5: 'Arzt'})
        ..dmsDocuments[account] = [
          document(7, 'Bescheid', tags: [3, 5]),
          document(8, 'Quittung', tags: [3]),
        ]
        ..addPaperlessFolder(
          'Steuer',
          account: account,
          tagFilter: {
            'match': 'all',
            'tag_ids': [3],
          },
        );
      app.server.paperlessDocuments.clear();
      await show(tester);
      await tap(tester, find.text('Steuer'));
      await tap(tester, find.text('Bescheid'));
      expect(find.widgetWithText(Chip, 'Steuer'), findsOneWidget);

      await openTags(tester);
      await tick(tester, 3);
      await tap(tester, key('paperless tags save'));
      expect(find.text('Tags in Paperless gespeichert.'), findsOneWidget);
      expect(find.widgetWithText(Chip, 'Steuer'), findsNothing);
      expect(find.widgetWithText(Chip, 'Arzt'), findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await app.settle(tester);
      expect(find.text('1 Dokument'), findsOneWidget);
      expect(find.text('Bescheid'), findsNothing);
    });

    testWidgets('with nothing changed in the dialog sends nothing', (
      tester,
    ) async {
      await open(tester, document(7, 'Bescheid', tags: [3]));
      await openTags(tester);
      await tap(tester, key('paperless tags save'));
      await openTags(tester);
      await tick(tester, 5);
      await tap(tester, find.text('Abbrechen'));
      expect(app.server.requests.where((r) => r.startsWith('PUT')), isEmpty);
    });

    testWidgets('whose tags changed meanwhile keeps those and shows them', (
      tester,
    ) async {
      await open(tester, document(7, 'Bescheid', tags: [3]));
      await openTags(tester);
      await tick(tester, 3);
      app.server.paperlessDocuments[1]!.single['tags'] = [3, 5];
      await tap(tester, key('paperless tags save'));

      expect(find.textContaining('zwischenzeitlich in Paperless'), findsOne);
      expect(app.server.paperlessDocuments[1]!.single['tags'], [3, 5]);
      expect(find.widgetWithText(Chip, 'Arzt'), findsOneWidget);
    });

    testWidgets('of a folder somebody else made keeps its tags', (
      tester,
    ) async {
      app.server
        ..connectDms()
        ..paperlessTags[3] = 'Steuer'
        ..addPaperlessFolder(
          'Bens',
          createdBy: ben,
          documents: [
            document(7, 'Bescheid', tags: [3]),
          ],
        );
      await show(tester);
      await tap(tester, find.text('Bens'));
      await tap(tester, find.text('Bescheid'));
      await tap(tester, key('paperless tags change'));
      expect(
        find.text(
          'Du hast keine Berechtigung, diese Paperless-Tags zu ändern.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('without the administration signed in says where to', (
      tester,
    ) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder('Steuer', documents: [document(7, 'Bescheid')]);
      await show(tester, signedOut: true);
      await tap(tester, find.text('Steuer'));
      await tap(tester, find.text('Bescheid'));
      expect(find.text('Keine Tags zugewiesen.'), findsOneWidget);
      await tap(tester, key('paperless tags change'));
      expect(find.textContaining('Mehr › Verwaltung'), findsOneWidget);
    });

    testWidgets('whose tags cannot be read says so', (tester) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder('Steuer', documents: [document(7, 'Bescheid')])
        ..refusals.add((
          method: 'GET',
          path: '/documents/dms/paperless/folders/1/documents/7/tags',
          status: 502,
          reason: 'paperless_tag_names_unavailable',
        ));
      await show(tester);
      await tap(tester, find.text('Steuer'));
      await tap(tester, find.text('Bescheid'));
      expect(find.text('Die Tags ließen sich nicht lesen.'), findsOneWidget);
    });

    testWidgets('many tags can be searched', (tester) async {
      app.server.paperlessTags.addAll({
        for (var i = 10; i < 20; i++) i: 'Jahr 20$i',
      });
      await open(tester, document(7, 'Bescheid'));
      await openTags(tester);
      expect(key('paperless tag 12'), findsOneWidget);
      await tester.enterText(key('paperless tags search'), 'arz');
      await tester.pump();
      expect(key('paperless tag 5'), findsOneWidget);
      expect(key('paperless tag 12'), findsNothing);
      await tap(tester, find.text('Abbrechen'));
    });
  });

  group('the form of a folder', () {
    setUp(() {
      app.server
        ..paperlessViews.addAll({7: 'Steuer 2026', 9: 'Eingang'})
        ..paperlessTags.addAll({3: 'Steuer', 5: 'Arzt'});
    });

    testWidgets('makes one from a view, for oneself', (tester) async {
      app.server.connectDms();
      await show(tester);
      await tap(tester, key('paperless add'));
      // The first by name is chosen.
      await choose(tester, 'paperless view 9', 'Steuer 2026');
      await tester.enterText(key('paperless folder name'), 'Steuer');
      expect(key('paperless consent'), findsNothing);
      await tap(tester, key('paperless folder save'));

      expect(find.text('Paperless-Ordner gespeichert.'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Steuer'), findsOneWidget);
      final made = app.server.paperlessFolders.single;
      expect(made['view_id'], 7);
      expect(made['visibility'], 'private');
    });

    testWidgets('makes one from tags for chosen people, once they agreed', (
      tester,
    ) async {
      app.server.connectDms();
      await show(tester);
      await tap(tester, key('paperless add'));
      await tester.enterText(key('paperless folder name'), 'Arzt');
      await tap(tester, find.text('Tag-Filter'));
      await tap(tester, key('paperless filter tag 5'));
      await tap(tester, key('paperless filter tag 3'));
      await tap(tester, key('paperless filter tag 3'));
      await choose(
        tester,
        'paperless match true',
        'Mindestens eines der gewählten Tags (ODER)',
      );
      await choose(
        tester,
        'paperless visibility private',
        'Ausgewählte Mitglieder',
      );
      // Oneself is not to choose.
      expect(key('paperless member 1'), findsNothing);
      await tap(tester, key('paperless member 2'));
      await tap(tester, key('paperless folder save'));
      expect(find.textContaining('Bestätige die Freigabe'), findsOneWidget);
      expect(app.server.paperlessFolders, isEmpty);

      await tap(tester, key('paperless consent'));
      await tap(tester, key('paperless folder save'));
      final made = app.server.paperlessFolders.single;
      expect(made['tag_filter'], {
        'match': 'any',
        'tag_ids': [5],
      });
      expect(made['allowed_member_ids'], [ben]);
    });

    testWidgets('sends nothing without a name', (tester) async {
      app.server.connectDms();
      await show(tester);
      await tap(tester, key('paperless add'));
      await tap(tester, key('paperless folder save'));
      expect(
        find.text('Prüfe Ordnername, Verbindung und Ansicht.'),
        findsOneWidget,
      );
      expect(app.server.paperlessFolders, isEmpty);
    });

    testWidgets('changes name and sharing, and asks for consent only where '
        'more people get to read', (tester) async {
      app.server
        ..connectDms()
        ..addPaperlessFolder('Steuer', view: 7, visibility: 'private');
      await show(tester);
      await tap(tester, key('paperless menu 1'));
      await tap(tester, find.text('Paperless-Ordner bearbeiten'));
      expect(find.text('Ordnerquelle'), findsNothing);
      await tester.enterText(key('paperless folder name'), 'Finanzamt');
      expect(key('paperless consent'), findsNothing);
      await choose(tester, 'paperless visibility private', 'Haushalt');
      await tap(tester, key('paperless consent'));
      await tap(tester, key('paperless folder save'));

      final row = app.server.paperlessFolders.single;
      expect(row['name'], 'Finanzamt');
      expect(row['visibility'], 'family');
      expect(row['view_id'], 7);
      expect(find.widgetWithText(ListTile, 'Finanzamt'), findsOneWidget);
    });

    testWidgets('without a connection to Paperless says where to make one', (
      tester,
    ) async {
      await show(tester);
      await tap(tester, key('paperless add'));
      expect(
        find.textContaining('Verwaltung › Dokumentenmanagement'),
        findsOneWidget,
      );
    });

    testWidgets('a Paperless without views says so, tags still work', (
      tester,
    ) async {
      app.server
        ..paperlessViews.clear()
        ..connectDms();
      await show(tester);
      await tap(tester, key('paperless add'));
      expect(find.textContaining('keine gespeicherten Ansichten'), findsOne);
      await tap(tester, find.text('Tag-Filter'));
      expect(key('paperless filter tag 3'), findsOneWidget);
    });

    testWidgets('another connection brings its own views and tags', (
      tester,
    ) async {
      app.server
        ..connectDms(name: 'Archiv')
        ..connectDms(name: 'Büro');
      await show(tester);
      await tap(tester, key('paperless add'));
      app.server.paperlessViews
        ..clear()
        ..[4] = 'Nur im Büro';
      await choose(tester, 'paperless account 1', 'Büro');
      expect(key('paperless view 4'), findsOneWidget);
      await tester.enterText(key('paperless folder name'), 'B');
      await tap(tester, key('paperless folder save'));
      expect(app.server.paperlessFolders.single['account_id'], 2);
    });

    testWidgets('a view the server cannot follow is refused with the reason, '
        'and what was entered stays', (tester) async {
      app.server
        ..connectDms()
        ..paperlessUnknownRules.add(9);
      await show(tester);
      await tap(tester, key('paperless add'));
      await tester.enterText(key('paperless folder name'), 'Eingang');
      await tap(tester, key('paperless folder save'));
      expect(find.textContaining('nicht unterstützte'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Eingang'), findsOneWidget);
    });

    testWidgets('without the administration signed in says where to', (
      tester,
    ) async {
      app.server.connectDms();
      await show(tester, signedOut: true);
      await tap(tester, key('paperless add'));
      expect(find.textContaining('Mehr › Verwaltung'), findsOneWidget);
      // Not that this Paperless had no views: nobody asked it.
      expect(find.textContaining('keine gespeicherten'), findsNothing);

      await tap(tester, find.text('Verwaltung anmelden'));
      expect(find.text('Seite der Verwaltung'), findsOneWidget);
    });

    testWidgets('without a connection it says so, not that Paperless were not '
        'set up, and tries again', (tester) async {
      app.server.connectDms();
      await show(tester);
      app.server.offline = true;
      await tap(tester, key('paperless add'));
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.textContaining('Richte zuerst'), findsNothing);

      app.server.offline = false;
      await tap(tester, find.text('Erneut versuchen').last);
      expect(key('paperless view 9'), findsOneWidget);
      expect(find.text('Erneut versuchen'), findsNothing);
    });

    testWidgets('a Paperless that does not answer is asked again', (
      tester,
    ) async {
      app.server
        ..connectDms()
        ..refusals.add((
          method: 'GET',
          path: '/documents/dms/paperless/saved-views',
          status: 502,
          reason: 'paperless_unavailable',
        ));
      await show(tester);
      await tap(tester, key('paperless add'));
      expect(find.textContaining('Paperless ist nicht erreichbar'), findsOne);
      expect(find.textContaining('keine gespeicherten'), findsNothing);

      await tap(tester, find.text('Erneut versuchen'));
      expect(key('paperless view 9'), findsOneWidget);
    });
  });

  group('the settings', () {
    Future<void> open(WidgetTester tester) async {
      await show(tester);
      await tap(tester, key('paperless settings'));
    }

    testWidgets('with a shared token there is nothing to enter', (
      tester,
    ) async {
      await member();
      app.server.connectDms(name: 'Archiv');
      await open(tester);
      expect(find.text('Archiv'), findsOneWidget);
      expect(find.textContaining('gemeinsamen Token'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(key('paperless settings load'), findsNothing);
    });

    testWidgets('the own token is saved, never shown, and removed', (
      tester,
    ) async {
      await member();
      app.server
        ..connectDms()
        ..paperlessTokenMode = 'personal';
      await open(tester);
      expect(
        find.text('Es ist kein persönlicher Token gespeichert.'),
        findsOneWidget,
      );
      expect(key('paperless token remove 1'), findsNothing);

      await tap(tester, key('paperless token save 1'));
      expect(find.textContaining('nicht leeren API-Token'), findsOneWidget);

      await tester.enterText(key('paperless token field 1'), 'geheim-1');
      await tap(tester, key('paperless token save 1'));
      expect(app.server.paperlessTokenSaved, 'geheim-1');
      expect(find.text('Dein Paperless-Token ist gespeichert.'), findsOne);
      expect(find.text('geheim-1'), findsNothing);
      expect(find.textContaining('Sein Wert wird nicht angezeigt'), findsOne);

      await tap(tester, key('paperless token remove 1'));
      expect(app.server.paperlessTokenSaved, isNull);
      expect(find.text('Dein Paperless-Token ist entfernt.'), findsOneWidget);
    });

    testWidgets('a token the server refuses stays to be corrected', (
      tester,
    ) async {
      await member();
      app.server
        ..connectDms()
        ..paperlessTokenMode = 'personal'
        ..refusals.add((
          method: 'PUT',
          path: '/documents/dms/paperless/live-settings/1/token',
          status: 400,
          reason: 'paperless_personal_token_invalid',
        ));
      await open(tester);
      await tester.enterText(key('paperless token field 1'), 'falsch');
      await tap(tester, key('paperless token save 1'));
      expect(find.textContaining('nicht leeren API-Token'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(key('paperless token field 1'))
            .controller!
            .text,
        'falsch',
      );
    });

    testWidgets('an admin sets how the household reads the connection', (
      tester,
    ) async {
      app.server
        ..connectDms()
        ..paperlessTags.addAll({3: 'Steuer', 5: 'Arzt'})
        ..paperlessDisplayFields = ['created'];
      await open(tester);
      await tap(tester, key('paperless settings load'));
      expect(selected(tester, 'paperless field created'), isTrue);

      await choose(
        tester,
        'paperless mode false',
        'Persönlichen API-Token je Benutzer verwenden',
      );
      await tap(tester, key('paperless field created'));
      await tap(tester, key('paperless field tags'));
      await choose(
        tester,
        'paperless all tags true',
        'Nur ausgewählte Tags zulassen',
      );
      await tap(tester, key('paperless allowed 5'));
      await tap(tester, key('paperless settings save 1'));

      expect(app.server.paperlessTokenMode, 'personal');
      expect(app.server.paperlessDisplayFields, ['tags']);
      expect(app.server.paperlessAllowedTags, [5]);
      expect(
        find.text('Live-Ordner Einstellungen gespeichert.'),
        findsOneWidget,
      );
      // What stands there afterwards is what the server keeps.
      expect(selected(tester, 'paperless allowed 5'), isTrue);
      expect(selected(tester, 'paperless allowed 3'), isFalse);
      expect(key('paperless token field 1'), findsOneWidget);
    });

    testWidgets('changed by somebody else meanwhile, they are read anew', (
      tester,
    ) async {
      app.server
        ..connectDms()
        ..paperlessDisplayFields = ['created'];
      await open(tester);
      await tap(tester, key('paperless settings load'));
      app.server
        ..paperlessRevision = 4
        ..paperlessDisplayFields = ['added'];

      await tap(tester, key('paperless field tags'));
      await tap(tester, key('paperless settings save 1'));

      expect(app.server.paperlessDisplayFields, ['added']);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(selected(tester, 'paperless field added'), isTrue);
      expect(selected(tester, 'paperless field tags'), isFalse);
    });

    testWidgets('that cannot be read say why, and can be read again', (
      tester,
    ) async {
      app.server.connectDms();
      await show(tester);
      app.server.offline = true;
      await tap(tester, key('paperless settings'));
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      app.server.offline = false;
      await tap(tester, find.text('Erneut versuchen'));
      expect(find.text('Paperless'), findsOneWidget);
    });

    testWidgets('without the administration signed in says where to', (
      tester,
    ) async {
      app.server.connectDms();
      await show(tester, signedOut: true);
      await tap(tester, key('paperless settings'));
      await tap(tester, key('paperless settings load'));
      expect(find.textContaining('Mehr › Verwaltung'), findsOneWidget);
    });
  });
}
