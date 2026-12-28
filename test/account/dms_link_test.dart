import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/features/documents/dms_link_screen.dart';

import '../support/leave_page.dart';
import 'account_pages.dart';

/// An admin searches a DMS and links a hit as a document.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  /// What was opened outside the app, and whether something took it.
  final opened = <Uri>[];
  var takes = true;

  Future<void> show(WidgetTester tester, {String locale = 'de'}) {
    opened.clear();
    takes = true;
    return app.show(
      tester,
      DmsLinkScreen(
        openLink: (address) async {
          opened.add(address);
          return takes;
        },
      ),
      locale: locale,
    );
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final found = find.text(text).last;
    await tester.ensureVisible(found);
    await tester.tap(found);
    await app.settle(tester);
  }

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump(const Duration(milliseconds: 350));
    await app.settle(tester);
  }

  void paperless() {
    final account = app.server.connectDms();
    app.server.dmsDocuments[account['id'] as int] = [
      {
        'id': 7,
        'title': 'Mietvertrag',
        'filename': 'mietvertrag.pdf',
        'created': '2026-03-01T00:00:00Z',
        'url': 'https://paperless.example.org/documents/7/details',
      },
      {
        'id': 8,
        'title': 'Stromrechnung',
        'filename': 'strom.pdf',
        'created': '2026-11-15T00:00:00Z',
        'url': 'https://paperless.example.org/documents/8/details',
      },
    ];
    app.server.dmsThumbnails.add('7');
  }

  testWidgets('without a DMS account the page says so', (tester) async {
    await show(tester);

    expect(find.text('Aus DMS verlinken'), findsOneWidget);
    expect(find.text('Noch keine DMS-Verbindung eingerichtet.'), findsOne);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('the page lists what the DMS gives, with picture and day', (
    tester,
  ) async {
    paperless();
    await show(tester);

    expect(app.server.dmsChanges, ['search Paperless ""']);
    expect(find.text('Mietvertrag'), findsOneWidget);
    expect(find.text('mietvertrag.pdf · 1. März 2026'), findsOneWidget);
    expect(find.text('Stromrechnung'), findsOneWidget);
    expect(find.textContaining('asn:123'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Verlinken'), findsNWidgets(2));
  });

  testWidgets('typing searches once it rests', (tester) async {
    paperless();
    await show(tester);

    await search(tester, 'strom');
    expect(app.server.dmsChanges.last, 'search Paperless "strom"');
    expect(find.text('Mietvertrag'), findsNothing);
    expect(find.text('Stromrechnung'), findsOneWidget);

    await search(tester, 'nichts');
    expect(find.text('Keine Treffer im DMS.'), findsOneWidget);
  });

  testWidgets('linking makes a document, asks for a sync and closes', (
    tester,
  ) async {
    paperless();
    await show(tester);

    await tapText(tester, 'Verlinken');
    expect(app.server.dmsChanges.last, 'link Paperless 8');
    final linked = app.server.documents.single;
    expect(linked['name'], 'Stromrechnung');
    expect(linked['storage_backend'], 'dms');
    // On the device at once: a sync would read the documents only later.
    final kept = await tester.runAsync(
      () => AreaStore(app.db).read(documentsArea),
    );
    expect(kept!.single['name'], 'Stromrechnung');
    expect(kept.single['storage_key'], isNull);
    // The answer of the server names neither; the page of the document
    // shows picture, tags and who put it there all the same.
    expect(kept.single['dms_provider'], 'paperless');
    expect(kept.single['creator_name'], 'Ada');
    expect(app.syncs, 1);
    expect(app.left, isTrue);
    expect(find.text('Aus DMS verlinkt.'), findsOneWidget);
  });

  testWidgets('a hit is looked at in large, and linked from there', (
    tester,
  ) async {
    paperless();
    await show(tester);

    await tapText(tester, 'Mietvertrag');
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.text('Verlinken'), findsOneWidget);
    await tapText(tester, 'Im DMS öffnen');
    expect(opened, [
      Uri.parse('https://paperless.example.org/documents/7/details'),
    ]);

    await tester.tap(find.byType(BackButton));
    await app.settle(tester);
    expect(find.text('Aus DMS verlinken'), findsOneWidget);
    expect(app.server.documents, isEmpty);

    await tapText(tester, 'Mietvertrag');
    await tapText(tester, 'Verlinken');
    expect(app.server.dmsChanges.last, 'link Paperless 7');
    expect(app.server.documents.single['name'], 'Mietvertrag');
    expect(app.left, isTrue);
    expect(find.text('Aus DMS verlinkt.'), findsOneWidget);
  });

  testWidgets('a hit without a picture opens in the DMS', (tester) async {
    paperless();
    await show(tester);

    await tapText(tester, 'Stromrechnung');
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(opened, [
      Uri.parse('https://paperless.example.org/documents/8/details'),
    ]);

    takes = false;
    await tapText(tester, 'Stromrechnung');
    expect(
      find.text('Auf diesem Gerät kann nichts diesen Link öffnen.'),
      findsOneWidget,
    );
  });

  testWidgets('a document linked already is named; the page stays', (
    tester,
  ) async {
    paperless();
    await show(tester);
    await tapText(tester, 'Verlinken');
    await tapText(tester, 'open');

    await tapText(tester, 'Verlinken');
    expect(find.text('Dieses DMS-Dokument ist schon verknüpft.'), findsOne);
    expect(app.left, isFalse);
    expect(app.server.documents, hasLength(1));
  });

  testWidgets('a DMS out of reach is said, with a way to try again', (
    tester,
  ) async {
    paperless();
    app.server.dmsDown = true;
    await show(tester);

    expect(find.text('Das DMS ist gerade nicht erreichbar.'), findsOneWidget);
    app.server.dmsDown = false;
    await tapText(tester, 'Erneut versuchen');
    expect(find.text('Mietvertrag'), findsOneWidget);
  });

  testWidgets('a hit linked while the page is left lies on the device', (
    tester,
  ) async {
    paperless();
    await show(tester);
    final before = app.syncs;
    await leaveDuring(
      tester,
      app.server,
      'POST',
      () => tester.tap(find.text('Verlinken').first),
    );
    final rows = await tester.runAsync(
      () => AreaStore(app.db).read(documentsArea),
    );
    expect(documentsOf(rows!).map((d) => d.name), ['Mietvertrag']);
    expect(app.syncs, before + 1);
  });

  testWidgets('with two accounts the person picks one', (tester) async {
    paperless();
    final papra = app.server.connectDms(
      name: 'Büro',
      url: 'https://papra.example.org',
      provider: 'papra',
    );
    app.server.dmsDocuments[papra['id'] as int] = [
      {'id': 'p1', 'title': 'Angebot', 'filename': 'angebot.pdf'},
    ];
    await show(tester);

    // By name: Büro first, a Papra without pictures and without the hint.
    expect(find.text('DMS-Konto'), findsOneWidget);
    expect(find.text('Angebot'), findsOneWidget);
    expect(find.textContaining('asn:123'), findsNothing);
    expect(find.byType(Image), findsNothing);

    await tapText(tester, 'Büro');
    await tapText(tester, 'Paperless');
    expect(find.text('Mietvertrag'), findsOneWidget);
    expect(find.text('Angebot'), findsNothing);
  });

  testWidgets('without network a search says so', (tester) async {
    paperless();
    await show(tester);

    app.server.offline = true;
    await search(tester, 'miet');
    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    app.server.offline = false;
    await tapText(tester, 'Erneut versuchen');
    expect(find.text('Mietvertrag'), findsOneWidget);
  });

  testWidgets('in English', (tester) async {
    paperless();
    await show(tester, locale: 'en');

    expect(find.text('Link from DMS'), findsOneWidget);
    expect(find.text('Link'), findsNWidgets(2));
  });
}
