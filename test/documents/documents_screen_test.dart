import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_providers.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_files.dart';
import 'package:yuvomi_mobile/core/documents/document_filters.dart';
import 'package:yuvomi_mobile/core/documents/document_opener.dart';
import 'package:yuvomi_mobile/core/documents/document_writer.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/documents/document_screen.dart';
import 'package:yuvomi_mobile/features/documents/document_selection.dart';
import 'package:yuvomi_mobile/features/documents/documents_providers.dart';
import 'package:yuvomi_mobile/features/documents/documents_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

/// What the list of the documents and one document show, and what opening
/// a file leads to.
void main() {
  setUpAll(initializeDateFormatting);

  final today = DateTime.utc(2026, 11, 28);
  const folders = [
    DocumentFolder(id: 1, name: 'Versicherungen'),
    DocumentFolder(id: 2, name: 'Auto', parentId: 1),
  ];
  final police = HouseholdDocument(
    id: 1,
    name: 'Haftpflicht Police',
    originalName: 'Haftpflicht Überblick 2026.pdf',
    description: 'Privathaftpflicht, Nummer HV-99',
    category: 'insurance',
    mimeType: 'application/pdf',
    fileSize: 193,
    folderId: 1,
    creatorName: 'Dev Admin',
    createdAt: DateTime.utc(2026, 11, 28, 12, 26),
    expiresAt: DateTime.utc(2026, 12, 20),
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
  const tax = HouseholdDocument(
    id: 3,
    name: 'Steuernummer',
    originalName: 'steuer.txt',
    category: 'taxes',
    visibility: 'private',
    mimeType: 'text/plain',
  );
  final licence = HouseholdDocument(
    id: 7,
    name: 'KFZ Schein',
    originalName: 'kfz.pdf',
    category: 'vehicle',
    mimeType: 'application/pdf',
    folderId: 2,
    expiresAt: DateTime.utc(2026, 11, 10),
  );
  final household = [police, pass, licence, tax];
  const vaccination = HouseholdDocument(
    id: 8,
    name: 'Impfung',
    originalName: 'impfung.pdf',
    category: 'medical',
    fileSize: 100,
    subjectId: 4,
    subjectName: 'Kind',
  );
  const report = HouseholdDocument(
    id: 9,
    name: 'Zeugnis',
    originalName: 'zeugnis.pdf',
    category: 'school',
    subjectId: 4,
    subjectName: 'Kind',
  );

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    String locale = 'de',
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );
    await tester.pump();
  }

  group('the list', () {
    Widget list(
      List<HouseholdDocument> documents, {
      Set<int> onDevice = const {},
      List<HouseholdDocument>? opened,
      DocumentOrder order = const DocumentOrder(),
    }) => DocumentsList(
      documents: documents,
      folders: folders,
      today: today,
      onDevice: onDevice,
      order: order,
      onOpen: (document) => opened?.add(document),
    );

    testWidgets('shows the documents by folder, with category, person, what '
        'runs out and their signs', (tester) async {
      final opened = <HouseholdDocument>[];
      await show(tester, list(household, onDevice: {2}, opened: opened));

      final tops = [
        for (final header in [
          'Ohne Ordner',
          'Versicherungen',
          'Versicherungen · Auto',
        ])
          tester.getTopLeft(find.text(header)).dy,
      ];
      expect(tops, [...tops]..sort());
      expect(find.text('Gesundheit · Kind'), findsOneWidget);
      expect(find.text('läuft ab in 22 Tagen'), findsOneWidget);
      expect(find.text('abgelaufen am 10. Nov. 2026'), findsOneWidget);
      expect(find.byIcon(Icons.visibility_off), findsOneWidget);
      expect(find.byIcon(Icons.offline_pin_outlined), findsOneWidget);

      await tester.tap(find.text('Impfpass'));
      expect(opened.single.id, 2);
    });

    testWidgets('searches in the description and says where nothing is '
        'found', (tester) async {
      await show(tester, list(household));

      await tester.enterText(find.byType(TextField), 'hv-99');
      await tester.pump();
      expect(find.text('Haftpflicht Police'), findsOneWidget);
      expect(find.text('Impfpass'), findsNothing);

      await tester.enterText(find.byType(TextField), 'gibtsnicht');
      await tester.pump();
      expect(find.text('Nichts gefunden'), findsOneWidget);
    });

    testWidgets('the filter counts what runs out and shows only '
        'that', (tester) async {
      await show(tester, list(household));

      await tester.tap(find.text('Läuft bald ab (2)'));
      await tester.pump();

      expect(find.text('Haftpflicht Police'), findsOneWidget);
      expect(find.text('KFZ Schein'), findsOneWidget);
      expect(find.text('Impfpass'), findsNothing);
      expect(find.text('Ohne Ordner'), findsNothing);
    });

    testWidgets('there is no filter where nothing runs out', (tester) async {
      await show(tester, list(const [pass, tax]));

      expect(find.textContaining('Läuft bald ab'), findsNothing);
    });

    testWidgets('offers the categories that occur with how many there are, '
        'shows only the chosen one and takes it back', (tester) async {
      await show(tester, list([...household, vaccination]));

      await tester.tap(find.text('Kategorie'));
      await tester.pumpAndSettle();
      for (final (name, count) in [
        ('Gesundheit', '2'),
        ('Versicherung', '1'),
        ('Fahrzeug', '1'),
        ('Steuern', '1'),
      ]) {
        expect(
          find.widgetWithText(ListTile, name).last,
          findsOneWidget,
          reason: name,
        );
        expect(
          find.descendant(
            of: find.widgetWithText(ListTile, name).last,
            matching: find.text(count),
          ),
          findsOneWidget,
          reason: name,
        );
      }
      expect(find.text('Schule'), findsNothing);
      await tester.tap(find.text('Gesundheit').last);
      await tester.pumpAndSettle();

      expect(find.text('Impfpass'), findsOneWidget);
      expect(find.text('Impfung'), findsOneWidget);
      expect(find.text('Haftpflicht Police'), findsNothing);
      expect(find.text('Kategorie'), findsNothing);

      await tester.tap(find.widgetWithText(FilterChip, 'Gesundheit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alle'));
      await tester.pumpAndSettle();

      expect(find.text('Haftpflicht Police'), findsOneWidget);
      expect(find.text('Kategorie'), findsOneWidget);
    });

    testWidgets('filters by the person a document is about, together with '
        'the search', (tester) async {
      await show(tester, list([...household, vaccination, report]));

      await tester.tap(find.text('Person'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Kind').last,
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Kind').last);
      await tester.pumpAndSettle();

      expect(find.text('Impfung'), findsOneWidget);
      expect(find.text('Zeugnis'), findsOneWidget);
      expect(find.text('Impfpass'), findsNothing);

      await tester.enterText(find.byType(TextField), 'zeug');
      await tester.pump();
      expect(find.text('Impfung'), findsNothing);

      await tester.enterText(find.byType(TextField), 'nirgends');
      await tester.pump();
      expect(find.text('Nichts gefunden'), findsOneWidget);
    });

    testWidgets('offers no person where no document is about '
        'anybody', (tester) async {
      await show(tester, list([police, tax]));

      expect(find.text('Person'), findsNothing);
      expect(find.text('Kategorie'), findsOneWidget);
    });

    testWidgets('offers no category where there is only one', (tester) async {
      await show(tester, list([police]));

      expect(find.text('Kategorie'), findsNothing);
    });

    testWidgets('puts the documents of a folder in the order that was '
        'chosen', (tester) async {
      double top(String name) => tester.getTopLeft(find.text(name)).dy;
      await show(tester, list(const [pass, tax]));
      expect(top('Impfpass'), lessThan(top('Steuernummer')));

      await show(
        tester,
        list(const [
          pass,
          tax,
        ], order: const DocumentOrder(DocumentSort.name, false)),
      );
      expect(top('Steuernummer'), lessThan(top('Impfpass')));

      await show(
        tester,
        list([
          ...household,
          vaccination,
        ], order: const DocumentOrder(DocumentSort.size)),
      );
      expect(top('Ohne Ordner'), lessThan(top('Versicherungen')));
      expect(top('Impfpass'), lessThan(top('Impfung')));
    });

    testWidgets('the sheet chooses what to order by and the direction, and '
        'a new kind starts the way it is usually read', (tester) async {
      final chosen = <DocumentOrder>[];
      await show(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showDocumentOrderSheet(
              context,
              order: const DocumentOrder(),
              onChanged: chosen.add,
            ),
            child: const Text('auf'),
          ),
        ),
      );
      await tester.tap(find.text('auf'));
      await tester.pumpAndSettle();

      for (final text in ['Name', 'Zuletzt geändert', 'Größe', 'Ablauf']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      await tester.tap(find.text('Größe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aufsteigend'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aufsteigend'));
      await tester.pumpAndSettle();

      expect(chosen, const [
        DocumentOrder(DocumentSort.size, false),
        DocumentOrder(DocumentSort.size, true),
      ]);
      expect(find.text('Absteigend'), findsOneWidget);
    });

    testWidgets('says that there are no documents and offers nothing to an '
        'account that may only read', (tester) async {
      await show(tester, list(const []));

      expect(find.text('Noch keine Dokumente'), findsOneWidget);
      expect(find.text('Hochladen'), findsNothing);
      expect(find.textContaining('Web-App'), findsNothing);
    });

    testWidgets('offers to upload the first to an account that may '
        'write', (tester) async {
      var uploads = 0;
      await show(
        tester,
        DocumentsList(
          documents: const [],
          folders: folders,
          today: today,
          onOpen: (_) {},
          onUpload: () => uploads++,
        ),
      );

      await tester.tap(find.text('Hochladen'));
      expect(uploads, 1);
    });

    testWidgets('the archive shows what was put aside without saying what '
        'runs out', (tester) async {
      final opened = <HouseholdDocument>[];
      await show(
        tester,
        DocumentsList(
          documents: [licence],
          folders: folders,
          today: today,
          archive: true,
          onOpen: opened.add,
        ),
      );

      expect(find.text('KFZ Schein'), findsOneWidget);
      expect(find.byType(FilterChip), findsNothing);
      expect(find.textContaining('abgelaufen'), findsNothing);
      await tester.tap(find.text('KFZ Schein'));
      expect(opened.single.id, 7);
    });

    testWidgets('an empty archive says so', (tester) async {
      await show(
        tester,
        DocumentsList(
          documents: const [],
          folders: folders,
          today: today,
          archive: true,
          onOpen: (_) {},
        ),
      );

      expect(find.text('Nichts archiviert'), findsOneWidget);
    });

    testWidgets('asks where a new document comes from', (tester) async {
      DocumentSourceKind? chosen;
      await show(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                chosen = await showDocumentSourceSheet(context),
            child: const Text('los'),
          ),
        ),
      );

      await tester.tap(find.text('los'));
      await tester.pumpAndSettle();
      expect(find.text('Datei wählen'), findsOneWidget);
      await tester.tap(find.text('Foto aufnehmen'));
      await tester.pumpAndSettle();
      expect(chosen, DocumentSourceKind.photo);

      await tester.tap(find.text('los'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ordner wählen'));
      await tester.pumpAndSettle();
      expect(chosen, DocumentSourceKind.folder);
    });

    testWidgets('says the same in English', (tester) async {
      await show(tester, list(household), locale: 'en');

      expect(find.text('No folder'), findsOneWidget);
      expect(find.text('Medical · Kind'), findsOneWidget);
      expect(find.text('expires in 22 days'), findsOneWidget);
      expect(find.text('expired on Nov 10, 2026'), findsOneWidget);
      expect(find.text('Expiring soon (2)'), findsOneWidget);
    });
  });

  group('the page of a document', () {
    late AppDatabase db;
    late Directory root;
    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      root = await Directory.systemTemp.createTemp('yuvomi-document-page');
    });
    tearDown(() async {
      await db.close();
      await root.delete(recursive: true);
    });

    Map<String, dynamic> row(
      int id,
      String name, {
      int by = 1,
      bool archived = false,
    }) => {
      'id': id,
      'name': name,
      'original_name': '$name.pdf',
      'mime_type': 'application/pdf',
      'created_by': by,
      'status': archived ? 'archived' : 'active',
      'expires_at': '2026-11-10',
    };
    final rows = [
      row(1, 'Meins'),
      row(4, 'Zeugnis', by: 4),
      row(5, 'Alter Vertrag', archived: true),
    ];

    Future<void> open(
      WidgetTester tester,
      int id, {
      String access = 'write',
    }) async {
      final files = DocumentFiles(() async => root);
      final writer = DocumentWriter(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: 'secret',
        ),
        store: AreaStore(db),
        files: files,
        refresh: () async {},
        refreshRights: () async {},
        sessionEnded: () async {},
      );
      final session = Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: 'secret',
        account: Account(
          user: const SessionUser(
            id: 1,
            username: 'dev',
            displayName: 'Dev Admin',
            avatarColor: '#FF2D55',
          ),
          modules: {'documents': access},
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
            areaRowsProvider(documentsArea)
                .overrideWith((ref) => Stream.value(rows)),
            householdZoneProvider.overrideWith((ref) => Stream.value(null)),
            heldDocumentsProvider.overrideWith((ref) async => const <int>{}),
            documentFilesProvider.overrideWithValue(files),
            documentOpenerProvider.overrideWithValue(null),
            documentWriterProvider.overrideWithValue(writer),
          ],
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: DocumentScreen(documentId: id),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
    }

    testWidgets('offers changing, archiving and deleting at a document the '
        'account uploaded', (tester) async {
      await open(tester, 1);

      expect(find.text('Meins'), findsOneWidget);
      expect(find.byTooltip('Dokument ändern'), findsOneWidget);
      await openMenu(tester);
      expect(find.text('Archivieren'), findsOneWidget);
      expect(find.text('Löschen'), findsOneWidget);
      expect(find.text('In der Web-App öffnen'), findsNothing);
      // The DMS is for admins.
      expect(find.text('In DMS hochladen'), findsNothing);
    });

    testWidgets('offers none of it at a document of somebody else', (
      tester,
    ) async {
      await open(tester, 4);

      expect(find.text('Zeugnis'), findsOneWidget);
      expect(find.byTooltip('Dokument ändern'), findsNothing);
      expect(find.byTooltip('Mehr'), findsNothing);
      expect(find.text('Archivieren'), findsNothing);
      expect(find.text('Löschen'), findsNothing);
    });

    testWidgets('offers none of it to an account that may only read', (
      tester,
    ) async {
      await open(tester, 1, access: 'read');

      expect(find.byTooltip('Dokument ändern'), findsNothing);
      expect(find.byTooltip('Mehr'), findsNothing);
      expect(find.text('Archivieren'), findsNothing);
      expect(find.text('Löschen'), findsNothing);
    });

    testWidgets('an archived document says so, warns of nothing and can be '
        'brought back', (tester) async {
      await open(tester, 5);

      expect(find.text('Archiviert'), findsOneWidget);
      expect(find.text('Dieses Dokument steht nur im Archiv.'), findsOneWidget);
      await openMenu(tester);
      expect(find.text('Wiederherstellen'), findsOneWidget);
      expect(find.text('Archivieren'), findsNothing);
    });

    testWidgets('asks before it deletes', (tester) async {
      await open(tester, 1);

      await openMenu(tester);
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();

      expect(find.text('Dokument löschen?'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(find.text('Meins'), findsOneWidget);
    });
  });

  group('one document', () {
    final file = File('/tmp/yuvomi-test/1/police.pdf');

    Widget view(
      HouseholdDocument document, {
      bool onDevice = false,
      Future<FetchedDocument> Function()? fetch,
      OpenFile? open,
      Future<void> Function()? remove,
      String? folder,
    }) => DocumentView(
      document: document,
      folderPath: folder,
      today: today,
      onDevice: onDevice,
      fetch: fetch ?? () async => (file: file, failure: null),
      open: open ?? (path, mime) async => OpenOutcome.opened,
      removeFile: remove ?? () async {},
    );

    testWidgets('shows what the device holds of it', (tester) async {
      await show(tester, view(police, folder: 'Versicherungen'));

      expect(find.text('Haftpflicht Police'), findsOneWidget);
      expect(find.text('Versicherung'), findsOneWidget);
      expect(
        find.text('Haftpflicht Überblick 2026.pdf · 193 B'),
        findsOneWidget,
      );
      expect(find.text('Versicherungen'), findsOneWidget);
      expect(find.text('Haushalt'), findsOneWidget);
      expect(find.text('20. Dez. 2026'), findsOneWidget);
      expect(find.text('Dev Admin, 28. Nov. 2026'), findsOneWidget);
      expect(find.text('Privathaftpflicht, Nummer HV-99'), findsOneWidget);
      expect(find.text('Auf dem Gerät'), findsNothing);
    });

    testWidgets('leaves out what is empty and names the size in '
        'megabytes', (tester) async {
      await show(tester, view(pass));

      expect(find.text('impfpass.png · 1,5 MB'), findsOneWidget);
      expect(find.text('Kind'), findsOneWidget);
      expect(find.text('Ordner'), findsNothing);
      expect(find.text('Läuft ab am'), findsNothing);
      expect(find.text('Beschreibung'), findsNothing);
      expect(find.text('Hochgeladen'), findsNothing);
    });

    testWidgets('gets the file and hands it to another app with its '
        'type', (tester) async {
      final handed = <(String, String?)>[];
      await show(
        tester,
        view(
          police,
          open: (path, mime) async {
            handed.add((path, mime));
            return OpenOutcome.opened;
          },
        ),
      );

      await tester.tap(find.text('Öffnen'));
      await tester.pumpAndSettle();

      expect(handed.single, (file.path, 'application/pdf'));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('shows that it is loading until the file is '
        'there', (tester) async {
      final loaded = Completer<FetchedDocument>();
      await show(tester, view(police, fetch: () => loaded.future));

      await tester.tap(find.text('Öffnen'));
      await tester.pump();
      expect(find.text('Wird geladen …'), findsOneWidget);

      loaded.complete((file: file, failure: null));
      await tester.pumpAndSettle();
      expect(find.text('Öffnen'), findsOneWidget);
    });

    testWidgets('opens nothing once the person has left the '
        'page', (tester) async {
      final loaded = Completer<FetchedDocument>();
      var opened = 0;
      await show(
        tester,
        view(
          police,
          fetch: () => loaded.future,
          open: (path, mime) async {
            opened++;
            return OpenOutcome.opened;
          },
        ),
      );
      await tester.tap(find.text('Öffnen'));
      await tester.pump();

      await tester.pumpWidget(const SizedBox());
      loaded.complete((file: file, failure: null));
      await tester.pump();

      expect(opened, 0);
    });

    testWidgets('says why there is no file', (tester) async {
      var opened = 0;
      await show(
        tester,
        view(
          police,
          fetch: () async => (file: null, failure: DocumentFailure.offline),
          open: (path, mime) async {
            opened++;
            return OpenOutcome.opened;
          },
        ),
      );

      await tester.tap(find.text('Öffnen'));
      await tester.pumpAndSettle();

      expect(
        find.text('Zum Laden der Datei braucht es eine Verbindung.'),
        findsOneWidget,
      );
      expect(opened, 0);
    });

    testWidgets('says that nothing on the device shows the '
        'type', (tester) async {
      await show(
        tester,
        view(police, open: (path, mime) async => OpenOutcome.noApp),
      );

      await tester.tap(find.text('Öffnen'));
      await tester.pumpAndSettle();

      expect(
        find.text('Auf diesem Gerät kann nichts diesen Dateityp anzeigen.'),
        findsOneWidget,
      );
    });

    testWidgets('says that the file is on the device and removes it when '
        'asked', (tester) async {
      var removed = 0;
      await show(
        tester,
        view(police, onDevice: true, remove: () async => removed++),
      );
      expect(find.text('Auf dem Gerät'), findsOneWidget);

      await tester.tap(find.byTooltip('Vom Gerät entfernen'));
      await tester.pumpAndSettle();

      expect(removed, 1);
      expect(find.text('Vom Gerät entfernt.'), findsOneWidget);
    });

    testWidgets('names every failure in English', (tester) async {
      for (final failure in DocumentFailure.values) {
        await show(
          tester,
          view(police, fetch: () async => (file: null, failure: failure)),
          locale: 'en',
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.byType(SnackBar), findsOneWidget, reason: failure.name);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });
}
