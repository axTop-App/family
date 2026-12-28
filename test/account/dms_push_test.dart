import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/areas/area_providers.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/documents/document_screen.dart';
import 'package:yuvomi_mobile/features/documents/documents_providers.dart';

import 'account_pages.dart';

/// An admin hands a document to a DMS from its page; one linked from a DMS
/// says so.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> open(WidgetTester tester, int id) => app.show(
    tester,
    DocumentScreen(documentId: id),
    overrides: [
      areaRowsProvider(documentsArea).overrideWith(
        (ref) => Stream.value([
          for (final row in app.server.documents) documentRow(row),
        ]),
      ),
      householdZoneProvider.overrideWith((ref) => Stream.value(null)),
      heldDocumentsProvider.overrideWith((ref) async => const <int>{}),
      documentOpenerProvider.overrideWithValue(null),
    ],
  );

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await app.settle(tester);
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Mehr'));
    await app.settle(tester);
  }

  testWidgets('a document goes to the only DMS', (tester) async {
    app.server.connectDms();
    final id = app.server.addDocument('Mietvertrag');
    await open(tester, id);

    await openMenu(tester);
    await tapText(tester, 'In DMS hochladen');
    expect(app.server.dmsChanges, ['push Paperless $id']);
    expect(
      find.text(
        'Dokument wurde zum DMS hinzugefügt und wird dort verarbeitet.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('with two accounts the person picks one', (tester) async {
    app.server
      ..connectDms()
      ..connectDms(name: 'Büro', url: 'https://papra.example.org');
    final id = app.server.addDocument('Mietvertrag');
    await open(tester, id);

    await openMenu(tester);
    await tapText(tester, 'In DMS hochladen');
    expect(find.text('In welches DMS?'), findsOneWidget);
    await tapText(tester, 'Büro');
    expect(app.server.dmsChanges, ['push Büro $id']);
  });

  testWidgets('without a DMS the page says so', (tester) async {
    final id = app.server.addDocument('Mietvertrag');
    await open(tester, id);

    await openMenu(tester);
    await tapText(tester, 'In DMS hochladen');
    expect(find.text('Noch keine DMS-Verbindung eingerichtet.'), findsOne);
  });

  testWidgets('a DMS out of reach is said', (tester) async {
    app.server
      ..connectDms()
      ..dmsDown = true;
    final id = app.server.addDocument('Mietvertrag');
    await open(tester, id);

    await openMenu(tester);
    await tapText(tester, 'In DMS hochladen');
    expect(find.text('Das DMS ist gerade nicht erreichbar.'), findsOneWidget);
  });

  testWidgets('without network the page says so', (tester) async {
    app.server.connectDms();
    final id = app.server.addDocument('Mietvertrag');
    await open(tester, id);

    app.server.offline = true;
    await openMenu(tester);
    await tapText(tester, 'In DMS hochladen');
    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
  });

  testWidgets('a linked document says so and is not offered again', (
    tester,
  ) async {
    final account = app.server.connectDms();
    final id = app.server.addDocument('Rechnung', content: const []);
    app.server.documents.single
      ..['storage_backend'] = 'dms'
      ..['dms_account_id'] = account['id'];
    await open(tester, id);

    expect(find.text('DMS'), findsOneWidget);
    expect(find.textContaining('die Datei liegt dort'), findsOneWidget);
    // The server keeps no size for it; "0 B" would be wrong.
    expect(find.text('Rechnung.pdf'), findsOneWidget);
    expect(find.text('In DMS hochladen'), findsNothing);
  });

  testWidgets('one whose account is gone says that', (tester) async {
    final id = app.server.addDocument('Rechnung');
    app.server.documents.single['storage_backend'] = 'dms';
    await open(tester, id);

    expect(find.text('DMS nicht verfügbar'), findsOneWidget);
  });
}
