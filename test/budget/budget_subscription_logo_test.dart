import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_writer.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_source.dart';
import 'package:yuvomi_mobile/core/documents/folder_upload.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/budget_subscription_form_screen.dart';
import 'package:yuvomi_mobile/features/documents/documents_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// A PNG of one pixel.
const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlE'
    'QVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
const _png = 'data:image/png;base64,$_pngBase64';

/// An ICO of one pixel, as a website's favicon.
final _ico =
    'data:image/x-icon;base64,${base64Encode([
      0, 0, 1, 0, 1, 0, 1, 1, 0, 0, 1, 0, 32, 0, 48, 0, 0, 0, 22, 0, 0, 0, //
      40, 0, 0, 0, 1, 0, 0, 0, 2, 0, 0, 0, 1, 0, 32, 0, 0, 0, 0, 0, 4, 0, //
      0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, //
      255, 0, 0, 0, 0, //
    ])}';

const _svg = 'data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=';

class _Source implements DocumentSource {
  SourcedDocuments answer = const SourcedDocuments();
  final asked = <String>[];

  @override
  Future<SourcedDocuments> pick(
    List<String> types, {
    int max = documentPickMax,
  }) async {
    asked.add('pick ${types.join(',')} $max');
    return answer;
  }

  @override
  Future<SourcedDocuments> photo() => throw UnimplementedError();

  @override
  Future<SourcedTree?> tree() => throw UnimplementedError();

  @override
  Future<FetchedFile> fetch(TreeFile file) => throw UnimplementedError();
}

/// The logo of a subscription: uploaded, found on the web, taken away;
/// and drawn as an ICO too.
void main() {
  setUpAll(initializeDateFormatting);

  group('Bild', () {
    test('a logo the app can draw: PNG, JPEG, WebP, GIF and ICO, not SVG', () {
      expect(budgetSubscriptionLogoBytes(_png), isNotNull);
      expect(budgetSubscriptionLogoBytes(_ico), isNotNull);
      expect(
        budgetSubscriptionLogoBytes(
          'data:image/vnd.microsoft.icon;base64,AAABAA==',
        ),
        isNotNull,
      );
      expect(budgetSubscriptionLogoBytes(_svg), isNull);
      expect(budgetSubscriptionLogoBytes('https://x.example/a.png'), isNull);
      // Measured: what the server offers for a page with an empty icon.
      expect(budgetSubscriptionLogoBytes('data:image/x-icon;base64,'), isNull);
    });

    test('an upload is told by its first bytes and its size', () {
      final png = base64Decode(_pngBase64);
      expect(budgetSubscriptionLogoOf(png).data, _png);
      final webp = [...utf8.encode('RIFF'), 0, 0, 0, 0, ...utf8.encode('WEBP')];
      expect(
        budgetSubscriptionLogoOf(webp).data,
        startsWith('data:image/webp'),
      );
      expect(
        budgetSubscriptionLogoOf([0xFF, 0xD8, 0xFF, 0xE0]).data,
        startsWith('data:image/jpeg'),
      );
      expect(
        budgetSubscriptionLogoOf(utf8.encode('<svg></svg>')).reason,
        'subscription_logo_type',
      );
      expect(
        budgetSubscriptionLogoOf([...png, ...List.filled(500000, 0)]).reason,
        'subscription_logo_too_large',
      );
    });
  });

  group('Formular', () {
    late FakeServer server;
    late AppDatabase db;
    late ApiClient api;
    late _Source source;
    late Directory cache;
    late int netflix;

    setUp(() {
      chosenAppLanguage = 'de';
      server = FakeServer()..clock = () => _now;
      db = AppDatabase(NativeDatabase.memory());
      api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
      source = _Source();
      cache = Directory.systemTemp.createTempSync('logo');
      netflix = server.addBudgetSubscription(
        'Netflix',
        13.99,
        '2026-12-20',
        extra: {'website_url': 'https://netflix.com'},
      );
      server.budgetSubscriptionLogos['https://netflix.com'] = [
        {
          'content_type': 'image/x-icon',
          'logo_data': _ico,
          'source': 'website',
        },
        {
          'content_type': 'image/svg+xml',
          'logo_data': _svg,
          'source': 'website',
        },
        {'content_type': 'image/png', 'logo_data': _png, 'source': 'website'},
      ];
      server.budgetSubscriptionLogos['Kino'] = [
        {
          'content_type': 'image/svg+xml',
          'logo_data': _svg,
          'source': 'website',
        },
      ];
    });

    tearDown(() {
      chosenAppLanguage = null;
      cache.deleteSync(recursive: true);
      return db.close();
    });

    Future<void> pump(WidgetTester tester, {int? id}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      Future<void> refresh() async {}
      final router = GoRouter(
        initialLocation: '/edit',
        routes: [
          GoRoute(
            path: '/edit',
            builder: (context, state) =>
                BudgetSubscriptionFormScreen(subscriptionId: id ?? netflix),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
            budgetReaderProvider.overrideWithValue(BudgetReader(api)),
            clockProvider.overrideWith(_FixedClock.new),
            budgetRefreshProvider.overrideWithValue(refresh),
            budgetMayWriteProvider.overrideWithValue(true),
            budgetMeProvider.overrideWithValue(1),
            documentSourceProvider.overrideWithValue(source),
            budgetWriterProvider.overrideWithValue(
              BudgetWriter(
                api: api,
                refresh: refresh,
                refreshRights: () async {},
                sessionEnded: () async {},
              ),
            ),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
    }

    /// Lets the person choose a file with [bytes].
    Future<void> upload(WidgetTester tester, List<int> bytes) async {
      final file = File('${cache.path}/logo.bin');
      await tester.runAsync(() async {
        file.writeAsBytesSync(bytes);
        source.answer = SourcedDocuments(
          files: [
            SharedFile(path: file.path, name: 'logo', size: bytes.length),
          ],
        );
        await tester.tap(find.text('Logo hochladen'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
    }

    testWidgets('a logo found on the website is taken and saved with the '
        'form; SVG is left out', (tester) async {
      await pump(tester);
      expect(find.text('Logo entfernen'), findsNothing);
      await tester.tap(find.text('Logo finden'));
      await tester.pumpAndSettle();
      expect(find.text('Logo auswählen'), findsOne);
      expect(
        find.text(
          'Durchsucht Website-Icons und öffentliche Website-Metadaten.',
        ),
        findsOne,
      );
      // The website of the subscription is the first query.
      expect(find.text('https://netflix.com'), findsOne);
      await tester.tap(find.text('Suchen'));
      await tester.pumpAndSettle();
      expect(server.budgetSubscriptionLogoSearches, ['https://netflix.com']);
      expect(find.bySemanticsLabel('Dieses Logo verwenden'), findsNWidgets(2));
      expect(find.text('Von der Website'), findsNWidgets(2));

      await tester.tap(find.bySemanticsLabel('Dieses Logo verwenden').first);
      await tester.pumpAndSettle();
      expect(find.text('Logo gefunden.'), findsOne);
      expect(find.text('Logo entfernen'), findsOne);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.budgetSubscriptionSaves.single['logo_data'], _ico);
    });

    testWidgets('only what the app cannot draw is nothing found', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('Logo finden'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Kino');
      await tester.tap(find.text('Suchen'));
      await tester.pumpAndSettle();
      expect(find.text('Keine unterstützten Logos gefunden.'), findsOne);

      await tester.enterText(find.byType(TextField), 'gibt es nicht');
      await tester.tap(find.text('Suchen'));
      await tester.pumpAndSettle();
      expect(find.text('Keine unterstützten Logos gefunden.'), findsOne);
    });

    testWidgets('the search without a connection says so and tries again', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.text('Logo finden'));
      await tester.pumpAndSettle();
      server.offline = true;
      await tester.tap(find.text('Suchen'));
      await tester.pumpAndSettle();
      expect(find.text('Die Abos brauchen Verbindung zum Server.'), findsOne);
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await tester.pumpAndSettle();
      expect(find.text('Von der Website'), findsNWidgets(2));
    });

    testWidgets('an upload goes unchanged; too large or no picture is said '
        'at the logo; the logo can be taken away', (tester) async {
      server.budgetSubscriptions.single['logo_data'] = _svg;
      await pump(tester);
      expect(find.text('Logo entfernen'), findsOne);

      await upload(tester, utf8.encode('<svg></svg>'));
      expect(source.asked.single, 'pick image/png,image/jpeg,image/webp 1');
      expect(
        find.text('Bitte ein PNG-, JPEG- oder WebP-Bild verwenden.'),
        findsOne,
      );

      await upload(tester, List.filled(500001, 0x89));
      expect(find.text('Das Logo muss kleiner als 500 KB sein.'), findsOne);

      await upload(tester, base64Decode(_pngBase64));
      expect(find.text('Das Logo muss kleiner als 500 KB sein.'), findsNothing);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.budgetSubscriptionSaves.single['logo_data'], _png);
    });

    testWidgets('taken away, the logo goes as none', (tester) async {
      server.budgetSubscriptions.single['logo_data'] = _png;
      await pump(tester);
      await tester.tap(find.text('Logo entfernen'));
      await tester.pump();
      expect(find.text('Logo entfernen'), findsNothing);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.budgetSubscriptionSaves.single['logo_data'], isNull);
    });

    testWidgets('a changed logo alone asks before leaving', (tester) async {
      server.budgetSubscriptions.single['logo_data'] = _png;
      await pump(tester);
      await tester.tap(find.text('Logo entfernen'));
      await tester.pump();
      await Navigator.of(tester.element(find.text('Logo finden'))).maybePop();
      await tester.pumpAndSettle();
      expect(find.text('Eingaben verwerfen?'), findsOne);
    });

    testWidgets('a picture the server finds not to be one stands at the '
        'logo', (tester) async {
      await pump(tester);
      server.budgetSubscriptionRefusal = 'subscriptions_logo_content_mismatch';
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text('Der Inhalt der Datei passt nicht zu ihrem Bildtyp.'),
        findsOne,
      );
    });
  });
}
