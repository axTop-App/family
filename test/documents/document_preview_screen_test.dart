import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/documents/document_opener.dart';
import 'package:yuvomi_mobile/core/documents/document_preview.dart';
import 'package:yuvomi_mobile/core/documents/document_thumbs.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/documents/pdf_pages.dart';
import 'package:yuvomi_mobile/core/share/page_out.dart';
import 'package:yuvomi_mobile/features/documents/document_preview.dart';
import 'package:yuvomi_mobile/features/documents/document_screen.dart';
import 'package:yuvomi_mobile/features/documents/document_selection.dart';
import 'package:yuvomi_mobile/features/documents/documents_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// A picture of one pixel.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

class _Pages implements PdfPages {
  final asked = <({String path, int page, int width})>[];
  var unreadable = false;
  var total = 3;

  @override
  Future<PdfPage?> render(String path, int page, int width) async {
    asked.add((path: path, page: page, width: width));
    if (unreadable) return null;
    return PdfPage(png: _png, pages: total, width: 100, height: 141);
  }
}

/// Lays nothing down: a widget test has no time for files.
class _Files extends PreviewFiles {
  final parked = <String>[];
  final dropped = <String>[];

  @override
  Future<File> park(Uint8List bytes) async {
    final file = File('/parked/${parked.length}.pdf');
    parked.add(file.path);
    return file;
  }

  @override
  Future<void> drop(File file) async => dropped.add(file.path);
}

class _Thumbs implements ThumbSource {
  final known = <int, Uint8List?>{};
  final asked = <int>[];
  final released = <int>[];
  final waiting = <int, Completer<Uint8List?>>{};

  @override
  bool knows(HouseholdDocument document) => known.containsKey(document.id);

  @override
  Uint8List? peek(HouseholdDocument document) => known[document.id];

  @override
  Future<Uint8List?> load(HouseholdDocument document) {
    asked.add(document.id);
    return (waiting[document.id] = Completer<Uint8List?>()).future;
  }

  @override
  void release(HouseholdDocument document) => released.add(document.id);

  void arrive(int id, [Uint8List? picture]) {
    known[id] = picture ?? _png;
    waiting.remove(id)!.complete(picture ?? _png);
  }
}

/// The preview on the page of a document, handing the file on, and the
/// grid of cards with thumbnails.
void main() {
  setUpAll(initializeDateFormatting);

  final today = DateTime.utc(2026, 12, 20);

  Future<void> pumpApp(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );
    // The preview asks after the first frame; its answer needs another.
    await tester.pump();
    await tester.pump();
  }

  group('the page of a document', () {
    late _Pages pages;
    late _Files files;
    late int loads;
    late int shares;

    setUp(() {
      pages = _Pages();
      files = _Files();
      loads = 0;
      shares = 0;
    });

    HouseholdDocument doc({
      String name = 'Zeugnis',
      String file = 'zeugnis.jpg',
      String? mime = 'image/jpeg',
      int? size = 2000,
      DateTime? updated,
    }) => HouseholdDocument(
      id: 7,
      name: name,
      originalName: file,
      mimeType: mime,
      fileSize: size,
      updatedAt: updated,
    );

    Widget page(
      HouseholdDocument document, {
      bool held = false,
      FetchedBytes? got,
      bool preview = true,
      DocumentShared? shared,
      bool share = true,
    }) => DocumentView(
      document: document,
      today: today,
      onDevice: held,
      fetch: () async => (file: null, failure: DocumentFailure.offline),
      removeFile: () async {},
      preview: !preview
          ? null
          : DocumentPreviewSource(
              load: () async {
                loads++;
                return got ?? (bytes: _png, file: null, failure: null);
              },
              pdf: pages,
              files: files,
            ),
      share: !share
          ? null
          : () async {
              shares++;
              return shared ?? (outcome: OutOutcome.done, failure: null);
            },
    );

    final picture = find.byKey(const ValueKey('preview picture'));
    final loadButton = find.byKey(const ValueKey('preview load'));
    final failed = find.byKey(const ValueKey('preview failed'));

    testWidgets('a picture stands there by itself', (tester) async {
      await pumpApp(tester, page(doc()));

      expect(loads, 1);
      expect(picture, findsOneWidget);
      expect(
        find.descendant(of: picture, matching: find.byType(Image)),
        findsOneWidget,
      );
      expect(loadButton, findsNothing);
      expect(find.text('Öffnen'), findsOneWidget);
    });

    testWidgets('a tap opens the picture over the whole screen, to zoom '
        'into', (tester) async {
      await pumpApp(tester, page(doc()));

      await tester.tap(picture);
      await tester.pumpAndSettle();

      expect(find.byType(DocumentViewerScreen), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Zeugnis'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Teilen'));
      await tester.pump();
      expect(shares, 1);
    });

    testWidgets('of a PDF the first page, and how many there are', (
      tester,
    ) async {
      await pumpApp(
        tester,
        page(doc(file: 'police.pdf', mime: 'application/pdf')),
      );

      expect(files.parked, ['/parked/0.pdf']);
      expect(pages.asked.single.path, '/parked/0.pdf');
      expect(pages.asked.single.page, 0);
      expect(pages.asked.single.width, greaterThanOrEqualTo(600));
      expect(picture, findsOneWidget);
      expect(find.text('Seite 1 von 3'), findsOneWidget);
      expect(files.dropped, isEmpty);
    });

    testWidgets('a tap opens the PDF with all its pages, each drawn when '
        'it appears', (tester) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpApp(
        tester,
        page(doc(file: 'police.pdf', mime: 'application/pdf')),
      );

      await tester.tap(picture);
      await tester.pumpAndSettle();

      for (var index = 0; index < 3; index++) {
        expect(find.byKey(ValueKey('pdf page $index')), findsOneWidget);
      }
      // The first was drawn already; the others from the same file.
      expect(pages.asked.map((a) => a.page), [0, 1, 2]);
      expect(pages.asked.map((a) => a.path).toSet(), {'/parked/0.pdf'});
      expect(files.dropped, isEmpty);
    });

    testWidgets('the file laid down for a PDF goes with the page', (
      tester,
    ) async {
      await pumpApp(
        tester,
        page(doc(file: 'police.pdf', mime: 'application/pdf')),
      );

      await pumpApp(tester, const SizedBox());

      expect(files.dropped, ['/parked/0.pdf']);
    });

    testWidgets('a PDF on the device is drawn from where it lies and '
        'stays there', (tester) async {
      await pumpApp(
        tester,
        page(
          doc(file: 'police.pdf', mime: 'application/pdf'),
          held: true,
          got: (bytes: _png, file: File('/held/7/police.pdf'), failure: null),
        ),
      );

      expect(pages.asked.single.path, '/held/7/police.pdf');
      expect(files.parked, isEmpty);
      await pumpApp(tester, const SizedBox());
      expect(files.dropped, isEmpty);
    });

    testWidgets('a PDF that cannot be read says so and leaves nothing '
        'behind', (tester) async {
      pages.unreadable = true;
      await pumpApp(
        tester,
        page(doc(file: 'police.pdf', mime: 'application/pdf')),
      );

      expect(picture, findsNothing);
      expect(failed, findsOneWidget);
      expect(
        find.text('Die Vorschau ließ sich nicht anzeigen.'),
        findsOneWidget,
      );
      expect(files.dropped, ['/parked/0.pdf']);
      expect(find.text('Öffnen'), findsOneWidget);
    });

    testWidgets('of a text the beginning', (tester) async {
      await pumpApp(
        tester,
        page(
          doc(file: 'notiz.txt', mime: 'text/plain; charset=utf-8'),
          got: (
            bytes: Uint8List.fromList(utf8.encode('Grüße aus Köln')),
            file: null,
            failure: null,
          ),
        ),
      );

      expect(find.text('Grüße aus Köln'), findsOneWidget);
      expect(find.text('Die Vorschau zeigt nur den Anfang.'), findsNothing);
      expect(picture, findsNothing);
    });

    testWidgets('a long text is cut and says so', (tester) async {
      await pumpApp(
        tester,
        page(
          doc(file: 'liste.csv', mime: 'text/csv'),
          got: (
            bytes: Uint8List.fromList(
              utf8.encode('a' * (previewTextChars + 5)),
            ),
            file: null,
            failure: null,
          ),
        ),
      );

      final shown = tester.widget<SelectableText>(
        find.byKey(const ValueKey('preview text')),
      );
      expect(shown.data, hasLength(previewTextChars));
      expect(find.text('Die Vorschau zeigt nur den Anfang.'), findsOneWidget);
    });

    testWidgets('a large file waits to be asked for', (tester) async {
      await pumpApp(tester, page(doc(size: previewMaxBytes + 1)));

      expect(loads, 0);
      expect(loadButton, findsOneWidget);
      expect(find.text('Vorschau laden'), findsOneWidget);

      await tester.tap(loadButton);
      await tester.pump();
      await tester.pump();

      expect(loads, 1);
      expect(picture, findsOneWidget);
      expect(loadButton, findsNothing);
    });

    testWidgets('so does one of unknown size, as from a DMS', (tester) async {
      await pumpApp(tester, page(doc(size: 0)));

      expect(loads, 0);
      expect(loadButton, findsOneWidget);
    });

    testWidgets('a large file on the device stands there by itself', (
      tester,
    ) async {
      await pumpApp(tester, page(doc(size: previewMaxBytes * 2), held: true));

      expect(loads, 1);
      expect(picture, findsOneWidget);
    });

    testWidgets('without a connection it says why there is none', (
      tester,
    ) async {
      await pumpApp(
        tester,
        page(
          doc(),
          got: (bytes: null, file: null, failure: DocumentFailure.offline),
        ),
      );

      expect(failed, findsOneWidget);
      expect(
        find.text('Zum Laden der Datei braucht es eine Verbindung.'),
        findsOneWidget,
      );
      expect(picture, findsNothing);
      expect(find.text('Öffnen'), findsOneWidget);
    });

    testWidgets('a file the app cannot show has no preview and is not '
        'loaded', (tester) async {
      await pumpApp(
        tester,
        page(
          doc(
            file: 'brief.docx',
            mime:
                'application/vnd.openxmlformats-officedocument'
                '.wordprocessingml.document',
          ),
        ),
      );

      expect(loads, 0);
      expect(picture, findsNothing);
      expect(loadButton, findsNothing);
      expect(failed, findsNothing);
      expect(find.text('Öffnen'), findsOneWidget);
    });

    testWidgets('nothing to load with, no preview', (tester) async {
      await pumpApp(tester, page(doc(), preview: false));

      expect(picture, findsNothing);
      expect(loadButton, findsNothing);
    });

    testWidgets('a replaced file is loaded anew', (tester) async {
      await pumpApp(tester, page(doc(updated: DateTime.utc(2026, 12, 1))));
      expect(loads, 1);

      await pumpApp(tester, page(doc(updated: DateTime.utc(2026, 12, 20))));

      expect(loads, 2);
      expect(picture, findsOneWidget);
    });

    group('handing the file on', () {
      final button = find.byKey(const ValueKey('document share'));

      testWidgets('"Teilen" stands beside "Öffnen" and hands it to the '
          'system', (tester) async {
        await pumpApp(tester, page(doc()));
        expect(find.text('Teilen'), findsOneWidget);

        await tester.tap(button);
        await tester.pump();
        await tester.pump();

        expect(shares, 1);
        expect(find.byType(SnackBar), findsNothing);
      });

      testWidgets('says when the file cannot be had', (tester) async {
        await pumpApp(
          tester,
          page(
            doc(),
            shared: (outcome: null, failure: DocumentFailure.offline),
          ),
        );

        await tester.tap(button);
        await tester.pump();
        await tester.pump();

        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.text(
              'Zum Laden der Datei braucht es eine Verbindung.',
            ),
          ),
          findsOneWidget,
        );
      });

      testWidgets('says when no app takes it', (tester) async {
        await pumpApp(
          tester,
          page(doc(), shared: (outcome: OutOutcome.noApp, failure: null)),
        );

        await tester.tap(button);
        await tester.pump();
        await tester.pump();

        expect(
          find.text('Auf diesem Gerät nimmt keine App die Datei an.'),
          findsOneWidget,
        );
      });

      testWidgets('says when it did not work', (tester) async {
        await pumpApp(
          tester,
          page(doc(), shared: (outcome: OutOutcome.failed, failure: null)),
        );

        await tester.tap(button);
        await tester.pump();
        await tester.pump();

        expect(
          find.text('Die Datei ließ sich nicht weitergeben.'),
          findsOneWidget,
        );
      });

      testWidgets('is not offered while nobody is signed in', (tester) async {
        await pumpApp(tester, page(doc(), share: false));

        expect(button, findsNothing);
        expect(find.text('Öffnen'), findsOneWidget);
      });
    });
  });

  group('the grid', () {
    const folders = [DocumentFolder(id: 1, name: 'Versicherungen')];
    final police = HouseholdDocument(
      id: 1,
      name: 'Haftpflicht Police',
      originalName: 'police.pdf',
      category: 'insurance',
      mimeType: 'application/pdf',
      fileSize: 193,
      folderId: 1,
      expiresAt: DateTime.utc(2026, 12, 28),
    );
    const pass = HouseholdDocument(
      id: 2,
      name: 'Impfpass',
      originalName: 'impfpass.png',
      category: 'medical',
      mimeType: 'image/png',
      fileSize: 1572864,
      subjectName: 'Kind',
    );
    const sheet = HouseholdDocument(
      id: 3,
      name: 'Haushaltsbuch',
      originalName: 'buch.xlsx',
      category: 'finance',
      visibility: 'private',
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      fileSize: 4000,
    );
    const theirs = HouseholdDocument(
      id: 4,
      name: 'Zeugnis',
      originalName: 'zeugnis.jpg',
      category: 'school',
      mimeType: 'image/jpeg',
      fileSize: 5000,
    );

    late _Thumbs thumbs;
    late DocumentSelection selection;
    late List<int> opened;

    setUp(() {
      thumbs = _Thumbs();
      selection = DocumentSelection();
      opened = [];
    });

    Widget list({
      bool grid = true,
      List<HouseholdDocument>? documents,
      Set<int> onDevice = const {},
    }) => ListenableBuilder(
      listenable: selection,
      builder: (context, _) => DocumentsList(
        documents: documents ?? [police, pass, sheet, theirs],
        folders: folders,
        today: today,
        onDevice: onDevice,
        selection: selection,
        manageable: const {1, 2, 3},
        onOpen: (document) => opened.add(document.id),
        grid: grid,
        thumbs: thumbs,
      ),
    );

    Finder card(int id) => find.byKey(ValueKey('document card $id'));
    Finder thumb(int id) => find.byKey(ValueKey('document thumb $id'));

    testWidgets('the list has no pictures and asks for none', (tester) async {
      await pumpApp(tester, list(grid: false));

      expect(find.text('Impfpass'), findsOneWidget);
      expect(card(2), findsNothing);
      expect(thumbs.asked, isEmpty);
    });

    testWidgets('every document is a card, under its folder as in the '
        'list', (tester) async {
      await pumpApp(tester, list());

      for (final id in [1, 2, 3, 4]) {
        expect(card(id), findsOneWidget);
      }
      expect(find.text('Versicherungen'), findsOneWidget);
      expect(find.text('Ohne Ordner'), findsOneWidget);
      expect(find.text('Haftpflicht Police'), findsOneWidget);
      expect(find.text('Gesundheit · Kind'), findsOneWidget);
      // What runs out says so on the card too.
      expect(
        find.descendant(of: card(1), matching: find.textContaining('8 Tag')),
        findsOneWidget,
      );
      // The search and the filters stay.
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('pictures and PDFs are asked for, the rest shows its '
        'sign', (tester) async {
      await pumpApp(tester, list());

      expect(thumbs.asked.toSet(), {1, 2, 4});
      expect(thumb(2), findsNothing);
      expect(
        find.descendant(
          of: card(3),
          matching: find.byIcon(documentIcon(sheet.mimeType)),
        ),
        findsOneWidget,
      );

      thumbs.arrive(2);
      await tester.pump();
      await tester.pump();

      expect(thumb(2), findsOneWidget);
      expect(thumb(1), findsNothing);
      expect(
        find.descendant(
          of: card(2),
          matching: find.byIcon(documentIcon(pass.mimeType)),
        ),
        findsNothing,
      );
    });

    testWidgets('a document without a thumbnail keeps its sign', (
      tester,
    ) async {
      await pumpApp(tester, list());

      thumbs.known[1] = null;
      thumbs.waiting.remove(1)!.complete(null);
      await tester.pump();
      await tester.pump();

      expect(thumb(1), findsNothing);
      expect(
        find.descendant(
          of: card(1),
          matching: find.byIcon(documentIcon(police.mimeType)),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a picture that is there already is not asked for again', (
      tester,
    ) async {
      thumbs.known[2] = _png;

      await pumpApp(tester, list());

      expect(thumb(2), findsOneWidget);
      expect(thumbs.asked, isNot(contains(2)));
    });

    testWidgets('only the cards in view ask', (tester) async {
      final many = [
        for (var id = 1; id <= 80; id++)
          HouseholdDocument(
            id: id,
            name: 'Foto $id',
            originalName: 'foto$id.jpg',
            mimeType: 'image/jpeg',
            fileSize: 3000,
          ),
      ];

      await pumpApp(tester, list(documents: many));

      expect(thumbs.asked, isNotEmpty);
      expect(thumbs.asked.length, lessThan(30));
      expect(card(80), findsNothing);
    });

    testWidgets('a card that goes gives up its turn', (tester) async {
      await pumpApp(tester, list());

      await pumpApp(tester, list(documents: [police]));

      expect(thumbs.released.toSet(), {2, 4});
    });

    testWidgets('a tap opens the document', (tester) async {
      await pumpApp(tester, list());

      await tester.tap(card(2));
      await tester.pump();

      expect(opened, [2]);
      expect(selection.active, isFalse);
    });

    testWidgets('a long press begins to choose, a tap then chooses and '
        'takes back', (tester) async {
      await pumpApp(tester, list());

      await tester.longPress(card(2));
      await tester.pump();
      expect(selection.active, isTrue);
      expect(selection.ids, {2});
      expect(
        find.descendant(of: card(2), matching: find.byIcon(Icons.check_circle)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: card(1),
          matching: find.byIcon(Icons.radio_button_unchecked),
        ),
        findsOneWidget,
      );

      await tester.tap(card(1));
      await tester.pump();
      await tester.tap(card(2));
      await tester.pump();

      expect(selection.ids, {1});
      expect(opened, isEmpty);
    });

    testWidgets('a document of somebody else cannot be chosen', (tester) async {
      await pumpApp(tester, list());

      selection.start(1);
      await tester.pump();
      await tester.tap(card(4));
      await tester.pump();

      expect(selection.ids, {1});
      expect(opened, isEmpty);
      expect(
        find.descendant(
          of: card(4),
          matching: find.byIcon(Icons.radio_button_unchecked),
        ),
        findsNothing,
      );
    });

    testWidgets('a card says what is private and what lies on the '
        'device', (tester) async {
      await pumpApp(tester, list(onDevice: const {2}));

      expect(
        find.descendant(
          of: card(3),
          matching: find.byIcon(Icons.visibility_off),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: card(2),
          matching: find.byIcon(Icons.offline_pin_outlined),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: card(1),
          matching: find.byIcon(Icons.offline_pin_outlined),
        ),
        findsNothing,
      );
    });

    testWidgets('large type does not break a card', (tester) async {
      // Tall enough for the second folder below the search field, which
      // grows with the type.
      tester.view
        ..physicalSize = const Size(800, 700)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(800, 700),
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(body: list()),
          ),
        ),
      );
      await tester.pump();

      expect(card(1), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
