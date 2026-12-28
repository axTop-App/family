import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/documents/document_opener.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/documents/document_screen.dart';
import 'package:yuvomi_mobile/features/documents/paperless_folders_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

/// The way from a document linked from a DMS to its page there.
void main() {
  setUpAll(initializeDateFormatting);

  Map<String, dynamic> row(Object? url, {String backend = 'dms'}) => {
    'id': 5,
    'name': 'Stromrechnung 2026',
    'original_name': 'strom-2026.pdf',
    'mime_type': 'application/pdf',
    'storage_backend': backend,
    'dms_account_id': backend == 'dms' ? 1 : null,
    'dms_provider': backend == 'dms' ? 'paperless' : null,
    'external_url': url,
  };
  const page = 'https://paperless.example/documents/11/details';

  group('the address', () {
    Uri? of(Object? url, {String backend = 'dms'}) =>
        HouseholdDocument.fromRow(row(url, backend: backend))!.externalUrl;

    test('is the one of the row, for a document from a DMS', () {
      expect(of(page), Uri.parse(page));
      expect(
        of('http://192.168.1.20:8000/documents/11/details'),
        Uri.parse('http://192.168.1.20:8000/documents/11/details'),
      );
      // The scheme counts however it is written.
      expect(of('HTTPS://paperless.example/x')?.host, 'paperless.example');
    });

    test('is none for anything a browser should not be handed', () {
      expect(of('javascript:alert(1)'), isNull);
      expect(of('data:text/html,<script>alert(1)</script>'), isNull);
      expect(of('file:///etc/passwd'), isNull);
      expect(of('intent://scan/#Intent;scheme=zxing;end'), isNull);
      expect(of('/documents/11/details'), isNull);
      expect(of('paperless.example/documents/11'), isNull);
      expect(of('https://'), isNull);
      expect(of(''), isNull);
      expect(of(null), isNull);
      expect(of(11), isNull);
    });

    test('is none for a document the server keeps itself', () {
      expect(of(page, backend: 'local'), isNull);
      expect(of(page, backend: 'webdav'), isNull);
    });

    test('stays when the DMS account is gone, as in the web app', () {
      final gone = HouseholdDocument.fromRow(
        row(page)..['dms_account_id'] = null,
      )!;
      expect(gone.dms, DmsLink.accountGone);
      expect(gone.externalUrl, Uri.parse(page));
    });
  });

  group('the page of a document', () {
    final opened = <Uri>[];
    var takes = true;
    var throws = false;

    setUp(() {
      opened.clear();
      takes = true;
      throws = false;
    });

    Future<void> show(
      WidgetTester tester,
      HouseholdDocument document, {
      bool onDevice = false,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
            // No server to ask for the tags of the document.
            paperlessFoldersServiceProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: DocumentView(
                document: document,
                today: DateTime.utc(2026, 12, 20),
                onDevice: onDevice,
                fetch: () async =>
                    (file: null, failure: DocumentFailure.offline),
                removeFile: () async {},
                openLink: (address) async {
                  opened.add(address);
                  if (throws) throw StateError('no activity');
                  return takes;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    final button = find.byKey(const ValueKey('document dms open'));

    testWidgets('"Im DMS öffnen" hands the address to the browser', (
      tester,
    ) async {
      await show(tester, HouseholdDocument.fromRow(row(page))!);
      expect(find.text('Im DMS öffnen'), findsOneWidget);

      await tester.tap(button);
      await tester.pump();

      expect(opened, [Uri.parse(page)]);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('says when nothing on the device opens it', (tester) async {
      takes = false;
      await show(tester, HouseholdDocument.fromRow(row(page))!);

      await tester.tap(button);
      await tester.pump();

      expect(
        find.text('Auf diesem Gerät kann nichts diesen Link öffnen.'),
        findsOneWidget,
      );
    });

    testWidgets('says so too when the system answers with an error', (
      tester,
    ) async {
      throws = true;
      await show(tester, HouseholdDocument.fromRow(row(page))!);

      await tester.tap(button);
      await tester.pump();

      expect(opened, hasLength(1));
      expect(
        find.text('Auf diesem Gerät kann nichts diesen Link öffnen.'),
        findsOneWidget,
      );
    });

    testWidgets('once the DMS is disconnected only that is left, or what the '
        'device holds', (tester) async {
      final gone = HouseholdDocument.fromRow(
        row(page)..['dms_account_id'] = null,
      )!;
      await show(tester, gone);
      expect(find.text('DMS nicht verfügbar'), findsOneWidget);
      expect(find.text('Öffnen'), findsNothing);
      expect(button, findsOneWidget);

      await show(tester, gone, onDevice: true);
      expect(find.text('Öffnen'), findsOneWidget);
    });

    testWidgets('is not offered without an address of the web', (tester) async {
      await show(
        tester,
        HouseholdDocument.fromRow(row('javascript:alert(1)'))!,
      );

      expect(button, findsNothing);
      expect(find.text('Im DMS öffnen'), findsNothing);
      // It is still marked as coming from a DMS.
      expect(find.byIcon(Icons.archive_outlined), findsOneWidget);
    });

    testWidgets('is not offered at a document the server keeps itself', (
      tester,
    ) async {
      await show(
        tester,
        HouseholdDocument.fromRow(row(page, backend: 'local'))!,
      );

      expect(button, findsNothing);
    });
  });
}
