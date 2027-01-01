import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/documents/document_source.dart';
import 'package:yuvomi_mobile/core/documents/folder_upload.dart';
import 'package:yuvomi_mobile/core/housekeeping/housekeeping.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/features/documents/documents_providers.dart';
import 'package:yuvomi_mobile/features/housekeeping/housekeeping_screen.dart';

import '../account/account_pages.dart';

/// Where the receipt comes from in a test: the file that was put down.
class _Source implements DocumentSource {
  _Source(this.file);

  final SharedFile file;
  int asked = 0;

  @override
  Future<SourcedDocuments> pick(List<String> types, {int max = 25}) async {
    asked++;
    return SourcedDocuments(files: [file]);
  }

  @override
  Future<SourcedDocuments> photo() async {
    asked++;
    return SourcedDocuments(files: [file]);
  }

  @override
  Future<SourcedTree?> tree() => throw UnimplementedError();

  @override
  Future<FetchedFile> fetch(TreeFile file) => throw UnimplementedError();
}

/// The payment receipt of a visit, filed in "Besuch bearbeiten" as the
/// web app does, as measured on 19.12.2026.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  final now = DateTime.now();
  final eight = DateTime(now.year, now.month, now.day, 8, 15);
  final noon = DateTime(now.year, now.month, now.day, 12, 30);
  final day = numericDate(eight);

  late AccountPages app;
  late Directory root;
  late _Source source;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('yuvomi-hk-receipt');
    final file = File('${root.path}/bon.pdf')
      ..writeAsBytesSync('%PDF-1.4 Beleg'.codeUnits);
    source = _Source(
      SharedFile(
        path: file.path,
        name: 'bon.pdf',
        size: file.lengthSync(),
        mime: 'application/pdf',
      ),
    );
  });

  tearDown(() async {
    if (root.existsSync()) await root.delete(recursive: true);
  });

  test('a receipt the account may not see is held as such', () {
    final visit = HousekeepingVisit.of({
      'id': 3,
      'worker_id': 1,
      'check_in': '2026-12-19T07:00:00Z',
      'receipt_document_id': null,
      'has_receipt': true,
    })!;
    expect(visit.hasReceipt, isTrue);
    expect(visit.receiptHidden, isTrue);
    final seen = HousekeepingVisit.of({
      'id': 3,
      'worker_id': 1,
      'check_in': '2026-12-19T07:00:00Z',
      'receipt_document_id': 5,
      'receipt_document_name': 'Beleg',
      'has_receipt': true,
    })!;
    expect(seen.receiptHidden, isFalse);
  });

  Future<void> show(
    WidgetTester tester, {
    Map<String, String> modules = const {
      'housekeeping': 'write',
      'documents': 'write',
    },
    void Function(Map<String, dynamic> visit)? change,
  }) async {
    app = AccountPages(modules: modules, role: 'member');
    // What the server says when the app reads the account again.
    app.server.areaAccess.addAll(modules);
    final maria = app.server.addHousekeeper('Maria');
    app.server.addHousekeepingVisit(maria, eight, checkOut: noon);
    change?.call(app.server.housekeepingVisits.single);
    await tester.runAsync(() async {
      final api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: app.server.credential,
        httpClient: app.server.client,
      );
      await AreaStore(app.db).replace(
        housekeepingArea,
        await readHousekeepingRows(api),
        idOf: housekeepingRowId,
      );
      await app.db.writeMeta(
        AreaStore.readAtKey(housekeepingArea),
        DateTime.now().toUtc().toIso8601String(),
      );
    });
    await app.show(
      tester,
      const HousekeepingScreen(),
      overrides: [
        documentSourceProvider.overrideWithValue(source),
        documentDropCacheProvider.overrideWithValue(() async => root),
      ],
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  Finder key(String name) => find.byKey(ValueKey('housekeeping $name'));
  Map<String, dynamic> visit() => app.server.housekeepingVisits.single;

  Future<void> openForm(WidgetTester tester) async {
    await tester.tap(key('visit 1'));
    await app.settle(tester);
    await tester.tap(key('edit'));
    await app.settle(tester);
  }

  /// Runs what is sent while the form waits for it: the file is read for
  /// real, and the form turns a wheel meanwhile.
  Future<void> saveForm(WidgetTester tester) async {
    await tester.tap(key('visit save'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await app.settle(tester);
  }

  testWidgets('a photo is filed in the folder of the help and hangs at the '
      'visit', (tester) async {
    await show(tester);
    await openForm(tester);
    expect(
      find.text(
        'Füge einen Zahlungsbeleg hinzu. Er erscheint anschließend in '
        'Dokumente.',
      ),
      findsOneWidget,
    );

    await tester.tap(key('receipt upload'));
    await app.settle(tester);
    await tester.tap(find.text('Foto aufnehmen'));
    await app.settle(tester);
    expect(find.text('bon.pdf'), findsOneWidget);
    await saveForm(tester);

    expect(find.text('Besuch aktualisiert.'), findsOneWidget);
    final filed = app.server.documents.single;
    expect(filed['name'], 'Beleg - Maria - $day');
    expect(
      filed['description'],
      'Zahlungsbeleg für den Besuch von Maria am $day.',
    );
    expect(filed['category'], 'finance');
    expect(filed['folder_name'], 'Haushaltshilfe');
    expect(
      app.server.housekeepingEdits.single['receipt_document_id'],
      filed['id'],
    );
    expect(visit()['receipt_document_id'], filed['id']);

    await tester.tap(key('visit 1'));
    await app.settle(tester);
    expect(find.text('Beleg - Maria - $day'), findsOneWidget);
  });

  testWidgets('without a file the receipt stays as it is', (tester) async {
    await show(
      tester,
      change: (v) => v
        ..['receipt_document_id'] = 7
        ..['receipt_document_name'] = 'Alter Beleg',
    );
    await openForm(tester);
    expect(find.text('Alter Beleg'), findsOneWidget);

    await tester.enterText(key('visit extras'), '5');
    await saveForm(tester);

    expect(find.text('Besuch aktualisiert.'), findsOneWidget);
    expect(
      app.server.housekeepingEdits.single,
      isNot(contains('receipt_document_id')),
    );
    expect(visit()['receipt_document_id'], 7);
    expect(app.server.documents, isEmpty);
  });

  testWidgets('a chosen file can be put back', (tester) async {
    await show(tester);
    await openForm(tester);
    await tester.tap(key('receipt upload'));
    await app.settle(tester);
    await tester.tap(find.text('Datei hochladen'));
    await app.settle(tester);
    expect(find.text('bon.pdf'), findsOneWidget);

    await tester.tap(find.byTooltip('Datei abwählen'));
    await app.settle(tester);
    expect(find.text('bon.pdf'), findsNothing);
    expect(key('receipt upload'), findsOneWidget);
  });

  testWidgets('a file the server does not take keeps the form open', (
    tester,
  ) async {
    await show(tester);
    app.server.documentMaxSize = 4;
    await openForm(tester);
    await tester.tap(key('receipt upload'));
    await app.settle(tester);
    await tester.tap(find.text('Foto aufnehmen'));
    await app.settle(tester);
    await saveForm(tester);

    expect(key('receipt error'), findsOneWidget);
    expect(key('visit form'), findsOneWidget);
    expect(app.server.housekeepingEdits, isEmpty);
    expect(app.server.documents, isEmpty);
    expect(visit()['receipt_document_id'], isNull);
  });

  testWidgets('a visit refused stays in the form, and saved again does not '
      'file the receipt twice', (tester) async {
    await show(tester);
    await openForm(tester);
    await tester.enterText(key('visit extras'), '5');
    await tester.tap(key('receipt upload'));
    await app.settle(tester);
    await tester.tap(find.text('Datei hochladen'));
    await app.settle(tester);
    final failure = (
      method: 'PUT',
      path: RegExp(r'^/housekeeping/visits/\d+$'),
      status: 500,
    );
    app.server.failures.add(failure);
    await saveForm(tester);

    expect(key('visit form'), findsOneWidget);
    expect(key('visit error'), findsOneWidget);
    expect(tester.widget<TextField>(key('visit extras')).controller!.text, '5');
    expect(app.server.documents, hasLength(1));

    app.server.failures.clear();
    await saveForm(tester);
    expect(key('visit form'), findsNothing);
    expect(find.text('Besuch aktualisiert.'), findsOneWidget);
    expect(app.server.documents, hasLength(1));
    expect(
      app.server.requests.where((r) => r.startsWith('POST /documents')),
      hasLength(1),
    );
    expect(visit()['receipt_document_id'], isNotNull);
  });

  testWidgets('a form closed while it sends still tells what came of it', (
    tester,
  ) async {
    await show(tester);
    await openForm(tester);
    await tester.enterText(key('visit extras'), '5');
    await tester.tap(key('visit save'));
    Navigator.of(tester.element(key('visit form'))).pop();
    await app.settle(tester);
    expect(key('visit form'), findsNothing);
    expect(find.text('Besuch aktualisiert.'), findsOneWidget);
  });

  testWidgets('a receipt the account may not see stays as it is', (
    tester,
  ) async {
    await show(
      tester,
      change: (v) => v
        ..['receipt_document_id'] = 9
        ..['receipt_hidden'] = true,
    );
    await tester.tap(key('visit 1'));
    await app.settle(tester);
    expect(find.text('Anhang vorhanden (privat)'), findsOneWidget);

    await tester.tap(key('edit'));
    await app.settle(tester);
    expect(key('receipt private'), findsOneWidget);
    expect(key('receipt upload'), findsNothing);
  });

  testWidgets('without the right to write documents no upload', (tester) async {
    await show(
      tester,
      modules: const {'housekeeping': 'write', 'documents': 'read'},
    );
    await openForm(tester);

    expect(key('receipt upload'), findsNothing);
    expect(find.textContaining('Füge einen Zahlungsbeleg hinzu'), findsNothing);
  });
}
