import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_files.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_photos.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/rewards/rewards_reader.dart';
import 'package:yuvomi_mobile/core/widgets/no_access.dart';
import 'package:yuvomi_mobile/features/rewards/bonus_sheet.dart';
import 'package:yuvomi_mobile/features/rewards/rewards_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/fake_vault.dart';
import '../support/memory_session_store.dart';

Future<Directory> _nowhere() async =>
    throw const FileSystemException('no storage in a test');

/// The three tabs of the rewards, with what a sync brought from the server.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late GoRouter router;

  /// What the page opened in the browser.
  late List<String> opened;

  const ada = 1;
  const ben = 2;
  final noon = DateTime.utc(2026, 12, 23, 12);

  setUpAll(initializeDateFormatting);

  setUp(() {
    server = FakeServer()..clock = () => noon;
    db = AppDatabase(NativeDatabase.memory());
    opened = [];
  });

  /// Ada has 28 points, Ben 103; staying up costs 20, the cinema 50.
  ({int late, int cinema}) household() {
    server
      ..setParticipant(ada, true)
      ..setParticipant(ben, true)
      ..addBonus(ada, 28, reason: 'Rasen gemäht')
      ..addBonus(ben, 103);
    return (
      late: server.addReward('Länger aufbleiben', 20),
      cinema: server.addReward('Kinoabend', 50, icon: '🎬'),
    );
  }

  /// Lets a sync and the page after it come to an end.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
  }

  /// Signs [person] in and opens the rewards at [query] on top of the home
  /// page, as the menu does.
  Future<void> open(
    WidgetTester tester, {
    int person = ada,
    String query = '',
    bool display = false,
    String language = 'de',
  }) async {
    server.userId = person;
    tester.view
      ..physicalSize = const Size(800, 1800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, (
      call,
    ) async {
      if (call.method == 'launch') opened.add((call.arguments as Map)['url']);
      return true;
    });
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Startseite')),
          routes: [
            GoRoute(
              path: 'more/rewards',
              builder: (_, state) => RewardsScreen(
                tab: state.uri.queryParameters['tab'],
                person: int.tryParse(state.uri.queryParameters['person'] ?? ''),
              ),
              routes: [
                GoRoute(
                  path: ':page',
                  builder: (_, state) => Scaffold(
                    appBar: AppBar(),
                    body: Text('Seite ${state.pathParameters['page']}'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
    final name = server.members.firstWhere((m) => m['id'] == person);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            MemorySessionStore(
              Session(
                server: Uri.parse('https://yuvomi.test'),
                credential: server.credential,
                display: display,
                account: Account(
                  user: SessionUser(
                    id: person,
                    username: 'wer',
                    displayName: name['display_name'] as String,
                    avatarColor: name['avatar_color'] as String,
                    role: server.role,
                  ),
                  modules: {'rewards': server.rewards},
                ),
              ),
            ),
          ),
          databaseProvider.overrideWithValue(db),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          adminVaultProvider.overrideWithValue(FakeVault()),
          // A sync also tidies the files the device keeps; here are none.
          documentFilesProvider.overrideWithValue(DocumentFiles(_nowhere)),
          inventoryPhotosProvider.overrideWithValue(InventoryPhotos(_nowhere)),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: Locale(language),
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
      await db.close();
    });
    await settle(tester);
    unawaited(router.push('/more/rewards$query'));
    await settle(tester);
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await settle(tester);
  }

  Future<void> pullDown(WidgetTester tester) async {
    await tester.fling(find.byType(Scrollable).last, const Offset(0, 500), 900);
    await settle(tester);
  }

  /// The texts of the page from top to bottom.
  List<String> texts(WidgetTester tester, Finder within) => [
    for (final element
        in find.descendant(of: within, matching: find.byType(Text)).evaluate())
      ?(element.widget as Text).data,
  ];

  group('the overview', () {
    testWidgets('shows the own points, the next reward and the others', (
      tester,
    ) async {
      household();
      await open(tester);

      expect(find.text('Dein Punktestand'), findsOneWidget);
      expect(find.text('28 Punkte'), findsOneWidget);
      expect(find.text('Nächstes Ziel: Kinoabend'), findsOneWidget);
      expect(find.text('noch 22 Punkte'), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        0.56,
      );
      expect(find.text('Punktestände'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Ben'), findsOneWidget);
      expect(find.widgetWithText(ListTile, '103 Punkte'), findsOneWidget);
      // Herself is not among the others.
      expect(find.widgetWithText(ListTile, 'Ada'), findsNothing);
    });

    testWidgets('says when the points are enough for every reward', (
      tester,
    ) async {
      household();
      await open(tester, person: ben);

      expect(
        find.text(
          'Deine Punkte reichen für jede Prämie. Du kannst jetzt einlösen.',
        ),
        findsOneWidget,
      );
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('who does not take part is told so, and who decides it', (
      tester,
    ) async {
      server
        ..setParticipant(ben, true)
        ..addBonus(ben, 5);
      await open(tester);

      expect(
        find.text(
          'Du nimmst am Punktesystem nicht teil. Wer teilnimmt, legt ein '
          'Admin fest.',
        ),
        findsOneWidget,
      );
      expect(find.text('Belohnungen einrichten'), findsNothing);
      expect(find.text('Dein Punktestand'), findsNothing);
      expect(find.widgetWithText(ListTile, 'Ben'), findsOneWidget);
    });

    testWidgets('where nobody takes part an admin gets the way to set it up', (
      tester,
    ) async {
      server.role = 'admin';
      await open(tester);

      expect(find.text('Noch sammelt niemand Punkte'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      await tap(tester, find.text('Belohnungen einrichten'));
      expect(find.text('Seite setup'), findsOneWidget);
    });

    testWidgets('a tap on somebody leads to their history', (tester) async {
      household();
      await open(tester);

      await tap(tester, find.widgetWithText(ListTile, 'Ben'));

      expect(find.text('+103'), findsOneWidget);
      expect(find.text('+28'), findsNothing);
      ChoiceChip chip(String name) =>
          tester.widget(find.widgetWithText(ChoiceChip, name));
      expect(chip('Ben').selected, isTrue);
      expect(chip('Ada').selected, isFalse);
    });

    testWidgets('an admin sees how many requests wait, and gets to them', (
      tester,
    ) async {
      final rewards = household();
      server
        ..role = 'admin'
        ..addRedemption(ben, rewards.late)
        ..addRedemption(ben, rewards.cinema);
      await open(tester);

      await tap(tester, find.text('Im Haushalt sind 2 Anfragen offen'));
      expect(find.text('Seite requests'), findsOneWidget);
    });

    testWidgets('a member is not told of the requests of others', (
      tester,
    ) async {
      final rewards = household();
      server.addRedemption(ben, rewards.late);
      await open(tester);

      expect(find.textContaining('Im Haushalt'), findsNothing);
      expect(find.text('Offene Anfragen'), findsNothing);
    });

    testWidgets('who has pocket money sees it and gets to its page', (
      tester,
    ) async {
      household();
      server
        ..openMoneyAccount(ada)
        ..bookMoney(ada, 1250);
      await open(tester);

      expect(find.text('Taschengeld'), findsOneWidget);
      expect(find.textContaining('12,50'), findsOneWidget);
      await tap(tester, find.text('Taschengeld'));
      expect(find.text('Seite money'), findsOneWidget);
    });
  });

  group('the own requests', () {
    testWidgets('an open one is taken back and brought back again', (
      tester,
    ) async {
      final rewards = household();
      final id = server.addRedemption(ada, rewards.late, note: 'Am Samstag');
      await open(tester);

      expect(find.text('8 Punkte'), findsOneWidget);
      expect(find.text('Offene Anfragen'), findsOneWidget);
      expect(find.text('Länger aufbleiben'), findsWidgets);
      expect(find.text('„Am Samstag“'), findsOneWidget);
      expect(
        find.text('offen · Wartet auf die Zustimmung eines Admins.'),
        findsOneWidget,
      );
      expect(find.textContaining('20 Punkte · angefragt '), findsOneWidget);

      await tester.tap(find.text('Zurückziehen'));
      await settle(tester);
      expect(server.redemptions[id]!['status'], 'cancelled');
      expect(
        find.text('Anfrage zurückgezogen. Die Punkte sind zurück.'),
        findsOneWidget,
      );
      expect(find.text('28 Punkte'), findsOneWidget);
      expect(find.text('Offene Anfragen'), findsNothing);
      expect(find.text('Entschiedene Anfragen (1)'), findsOneWidget);

      await tap(tester, find.text('Rückgängig'));
      expect(server.redemptions[id]!['status'], 'pending');
      expect(find.text('Die Anfrage ist wieder offen.'), findsOneWidget);
      expect(find.text('8 Punkte'), findsOneWidget);
    });

    testWidgets('the decided ones are folded, each with how it went', (
      tester,
    ) async {
      final rewards = household();
      server.addBonus(ada, 200);
      final last = server.addReward('Eis essen', 10, quantity: 1);
      final done = server.addRedemption(ada, rewards.cinema);
      final no = server.addRedemption(ada, rewards.late);
      final gone = server.addRedemption(ada, last);
      server
        ..decideRedemption(done, fulfill: true, by: ben)
        ..decideRedemption(no, fulfill: false, by: ben)
        ..decideRedemption(server.addRedemption(ben, last), fulfill: true)
        ..decideRedemption(gone, fulfill: true, by: ben);
      await open(tester);

      expect(find.textContaining('eingelöst · Ben'), findsNothing);
      await tap(tester, find.text('Entschiedene Anfragen (3)'));

      expect(find.textContaining('eingelöst · Ben · '), findsOneWidget);
      expect(find.textContaining('abgelehnt · Ben · '), findsOneWidget);
      expect(
        find.textContaining('abgelehnt: vergriffen · Ben · '),
        findsOneWidget,
      );
      // The two rejected ones gave the points back.
      expect(find.text('Die Punkte sind zurück.'), findsNWidgets(2));
      expect(find.text('Zurückziehen'), findsNothing);
    });

    testWidgets('one decided meanwhile is not taken back', (tester) async {
      final rewards = household();
      final id = server.addRedemption(ada, rewards.late);
      await open(tester);
      server.decideRedemption(id, fulfill: true, by: ben);

      await tap(tester, find.text('Zurückziehen'));

      expect(server.redemptions[id]!['status'], 'fulfilled');
      expect(find.text('Rückgängig'), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Entschiedene Anfragen (1)'), findsOneWidget);
    });

    testWidgets('without a connection nothing changes, and it says so', (
      tester,
    ) async {
      final rewards = household();
      final id = server.addRedemption(ada, rewards.late);
      await open(tester);
      server.offline = true;

      await tap(tester, find.text('Zurückziehen'));

      expect(server.redemptions[id]!['status'], 'pending');
      expect(
        find.text('Dafür ist eine Verbindung nötig. Es wurde nichts geändert.'),
        findsOneWidget,
      );
      expect(find.text('Zurückziehen'), findsOneWidget);
    });

    testWidgets('one that never arrived is said to have been lost', (
      tester,
    ) async {
      final rewards = household();
      final id = server.addRedemption(ada, rewards.late);
      await open(tester);
      server.dropped.add((method: 'PATCH', path: '/rewards/redemptions/$id'));

      await tap(tester, find.text('Zurückziehen'));

      expect(
        find.text(
          'Das Zurückziehen ist nicht angekommen. Versuch es noch einmal.',
        ),
        findsOneWidget,
      );
      expect(find.text('Zurückziehen'), findsOneWidget);
    });

    testWidgets('while one is not settled nothing else is offered, and the '
        'notice checks', (tester) async {
      final rewards = household();
      server.addRedemption(ada, rewards.late);
      await open(tester);
      await db.writeMeta(rewardsUnsettledKey, 'key-1');
      await tester.pumpAndSettle();

      expect(find.text('Zurückziehen'), findsNothing);
      await tap(tester, find.text('Jetzt prüfen'));

      expect(find.text('Jetzt prüfen'), findsNothing);
      expect(find.text('Zurückziehen'), findsOneWidget);
    });
  });

  group('the history', () {
    testWidgets('begins with the own entries and names what they are', (
      tester,
    ) async {
      final rewards = household();
      server
        ..decideRedemption(
          server.addRedemption(ada, rewards.late, note: 'Am Samstag'),
          fulfill: false,
        )
        ..addBonus(ada, -3);
      await open(tester, query: '?tab=history');

      final lines = texts(tester, find.byType(RewardsScreen));
      expect(lines, containsAllInOrder(['+20', '−20', '+28']));
      expect(find.text('−3'), findsOneWidget);
      expect(find.text('Korrektur'), findsOneWidget);
      expect(find.text('Punkte zurück: Länger aufbleiben'), findsOneWidget);
      expect(find.text('Rasen gemäht'), findsOneWidget);
      // Which request it came from.
      expect(find.textContaining('„Am Samstag“'), findsWidgets);
      expect(find.text('+103'), findsNothing);
      // Her own entries need no name.
      expect(find.textContaining('Ada · '), findsNothing);
    });

    testWidgets('of everybody names the person at each entry', (tester) async {
      household();
      await open(tester, query: '?tab=history');

      await tap(tester, find.widgetWithText(ChoiceChip, 'Alle'));

      expect(find.textContaining('Ada · '), findsOneWidget);
      expect(find.textContaining('Ben · '), findsOneWidget);
    });

    testWidgets('begins with everybody for who does not take part', (
      tester,
    ) async {
      server
        ..setParticipant(ben, true)
        ..addBonus(ben, 5);
      await open(tester, query: '?tab=history');

      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Alle'))
            .selected,
        isTrue,
      );
      expect(find.text('+5'), findsOneWidget);
    });

    testWidgets('opens with the person of the link', (tester) async {
      household();
      await open(tester, query: '?tab=history&person=$ben');

      expect(find.text('+103'), findsOneWidget);
      expect(find.text('+28'), findsNothing);
    });

    testWidgets('without an entry it says so', (tester) async {
      server.setParticipant(ada, true);
      await open(tester, query: '?tab=history');

      expect(find.text('Noch keine Buchungen'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Ada'), findsOneWidget);
    });

    testWidgets('where the server keeps more it leads to the web app', (
      tester,
    ) async {
      server.setParticipant(ada, true);
      for (var i = 0; i <= rewardEntryLimit; i++) {
        server.addBonus(ada, 1);
      }
      await open(tester, query: '?tab=history');
      await tester.scrollUntilVisible(
        find.text('In der Web-App öffnen'),
        20000,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Ältere Buchungen stehen in der Web-App.'),
        findsOneWidget,
      );
      await tap(tester, find.text('In der Web-App öffnen'));
      expect(opened, ['https://yuvomi.test/rewards']);
    });
  });

  group('the page', () {
    testWidgets('gives an admin points by hand and the pages to administer', (
      tester,
    ) async {
      household();
      server.role = 'admin';
      await open(tester);

      await tap(tester, find.text('Bonus vergeben'));
      expect(find.byType(BonusSheet), findsOneWidget);
      expect(tester.widget<BonusSheet>(find.byType(BonusSheet)).person, isNull);
      router.pop();
      await settle(tester);

      // On the history the sheet begins with the person shown there.
      await tap(tester, find.widgetWithText(ListTile, 'Ben'));
      await tap(tester, find.text('Bonus vergeben'));
      expect(tester.widget<BonusSheet>(find.byType(BonusSheet)).person, ben);
      router.pop();
      await settle(tester);

      await tap(tester, find.text('Prämien'));
      await tap(tester, find.text('Prämien verwalten'));
      expect(find.text('Seite catalog'), findsOneWidget);
      router.pop();
      await settle(tester);

      for (final (entry, page) in const [
        ('Anfragen entscheiden', 'requests'),
        ('Taschengeld verwalten', 'accounts'),
        ('Belohnungen einrichten', 'setup'),
      ]) {
        await tap(tester, find.byTooltip('Mehr'));
        await tap(tester, find.text(entry).last);
        expect(find.text('Seite $page'), findsOneWidget);
        router.pop();
        await settle(tester);
      }
    });

    testWidgets('offers a member none of it', (tester) async {
      household();
      await open(tester);

      expect(find.byTooltip('Mehr'), findsNothing);
      expect(find.text('Bonus vergeben'), findsNothing);
      await tap(tester, find.text('Prämien'));
      expect(find.text('Kinoabend'), findsOneWidget);
      expect(find.text('Prämien verwalten'), findsNothing);
    });

    testWidgets('says that this account only reads, and offers nothing', (
      tester,
    ) async {
      final rewards = household();
      server
        ..rewards = 'read'
        ..addRedemption(ada, rewards.late);
      await open(tester);

      expect(
        find.text(
          'Dieses Konto darf die Belohnungen nur lesen. Einlösen und '
          'Zurückziehen sind hier nicht möglich.',
        ),
        findsOneWidget,
      );
      expect(find.text('Offene Anfragen'), findsOneWidget);
      expect(find.text('Zurückziehen'), findsNothing);
    });

    testWidgets('without the right there is nothing to see', (tester) async {
      household();
      server.rewards = 'none';
      await open(tester);

      expect(find.byType(NoAccessState), findsOneWidget);
      expect(find.text('Übersicht'), findsNothing);
    });

    testWidgets('closes when the right is taken away meanwhile', (
      tester,
    ) async {
      household();
      await open(tester);
      server.rewards = 'none';

      await pullDown(tester);
      await settle(tester);

      expect(find.byType(RewardsScreen), findsNothing);
      expect(find.text('Startseite'), findsOneWidget);
    });

    testWidgets('before anything was read it says so instead of showing empty '
        'lists', (tester) async {
      household();
      server.offline = true;
      await open(tester);

      expect(find.text('Noch nicht geladen'), findsOneWidget);
      expect(find.text('Noch sammelt niemand Punkte'), findsNothing);

      server.offline = false;
      await pullDown(tester);
      expect(find.text('28 Punkte'), findsOneWidget);
    });

    testWidgets('pulling down brings what is new', (tester) async {
      household();
      await open(tester);
      server.addBonus(ada, 5);

      await pullDown(tester);

      expect(find.text('33 Punkte'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('says when a sync got through but the rewards did not', (
      tester,
    ) async {
      household();
      await open(tester);
      server
        ..addBonus(ada, 5)
        ..failures.add((method: 'GET', path: '/rewards/overview', status: 500));

      await pullDown(tester);

      expect(find.text('28 Punkte'), findsOneWidget);
      expect(
        find.text(
          'Die Belohnungen konnten nicht geladen werden. Du siehst den '
          'letzten Stand.',
        ),
        findsOneWidget,
      );
    });
  });
}
