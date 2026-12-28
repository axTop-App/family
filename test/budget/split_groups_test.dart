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
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/split_expenses_screen.dart';
import 'package:yuvomi_mobile/features/budget/split_group_form_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';
import '../support/split_seed.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// Managing the groups of the shared expenses: filing, changing with the
/// default split, archiving, restoring and deleting.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late BudgetWriter writer;

  setUp(() {
    chosenAppLanguage = 'de';
    server = FakeServer()..clock = () => _now;
    db = AppDatabase(NativeDatabase.memory());
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    writer = BudgetWriter(
      api: api,
      refresh: () async {},
      refreshRights: () async {},
      sessionEnded: () async {},
    );
    seedSplit(server);
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  group('Entwurf', () {
    test('a new group goes without a default split', () {
      final draft = SplitGroupDraft.fresh('EUR')
          .copyWith(name: ' Ausflug ', type: 'event');
      expect(draft.fault, isNull);
      expect(draft.body(), {
        'name': 'Ausflug',
        'description': null,
        'type': 'event',
        'default_currency': 'EUR',
      });
      expect(SplitGroupDraft.fresh('EUR').fault, SplitGroupFault.name);
    });

    test('the default split is checked as the web app checks it', () {
      const group = SplitGroup(
        id: 1,
        name: 'WG',
        type: 'household',
        defaultMethod: 'percentage',
        defaultConfig: {1: '40', 2: '60.5'},
      );
      final draft = SplitGroupDraft.of(group, [2, 1]);
      expect([draft.valueOf(2), draft.valueOf(1)], ['60,5', '40']);
      expect(draft.percentTotal, 10050);
      expect(draft.fault, SplitGroupFault.defaults);
      final whole = draft.withValue(2, '60');
      expect(whole.fault, isNull);
      expect(whole.body(edit: true), {
        'name': 'WG',
        'description': null,
        'type': 'household',
        'default_currency': 'EUR',
        'default_split_method': 'percentage',
        'default_split_config': [
          {'user_id': 2, 'percentage': '60.00'},
          {'user_id': 1, 'percentage': '40.00'},
        ],
      });

      final shares = whole.copyWith(method: 'shares');
      expect(shares.fault, isNull);
      expect(shares.body(edit: true)['default_split_config'], isEmpty);
      expect(shares.withValue(1, '0').fault, SplitGroupFault.defaults);
      expect(shares.withValue(1, '1000000').fault, isNull);
      expect(shares.withValue(1, '1000001').fault, SplitGroupFault.defaults);
      expect(
        shares.withValue(1, '2').body(edit: true)['default_split_config'],
        [
          {'user_id': 1, 'shares': 2},
        ],
      );
      expect(
        whole
            .copyWith(method: 'equal')
            .body(edit: true)['default_split_config'],
        isEmpty,
      );
      expect(draft == SplitGroupDraft.of(group, [2, 1]), isTrue);
      expect(whole == draft, isFalse);
    });
  });

  group('Writer', () {
    test('files, archives, restores and deletes groups', () async {
      final made = await writer.saveSplitGroup(
        body: {'name': 'Ausflug', 'type': 'event'},
        key: 'k',
      );
      expect(made, (failure: null, id: 4));
      expect(
        await writer.saveSplitGroup(id: 4, body: {'name': 'Zoo'}, key: 'k2'),
        (failure: null, id: 4),
      );
      expect(await writer.archiveSplitGroup(4), isNull);
      expect(server.splitGroups.last['status'], 'archived');
      expect(await writer.archiveSplitGroup(4, restore: true), isNull);
      expect(server.splitWrites.last.path, 'groups/4/unarchive');
      expect(await writer.deleteSplitGroup(1), BudgetWriteFailure.history);
      expect(await writer.deleteSplitGroup(4), isNull);
      expect(await writer.deleteSplitGroup(4), isNull);
      server.splitGroups.first['member_role'] = 'guest';
      expect(await writer.archiveSplitGroup(2), BudgetWriteFailure.notOwner);
    });
  });

  group('Seiten', () {
    Future<void> pump(
      WidgetTester tester, {
      bool mayWrite = true,
      String at = '/more/budget/split/1',
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: '/more/budget/split',
        routes: [
          GoRoute(
            path: '/more/budget/split',
            builder: (context, state) => const SplitExpensesScreen(),
            routes: [
              GoRoute(
                path: 'group',
                builder: (context, state) => const SplitGroupFormScreen(),
              ),
              GoRoute(
                path: ':groupId/edit',
                builder: (context, state) =>
                    SplitGroupFormScreen(group: state.extra as SplitGroup?),
              ),
              GoRoute(
                path: ':groupId',
                builder: (context, state) => SplitGroupScreen(
                  groupId: int.parse(state.pathParameters['groupId']!),
                ),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
            splitReaderProvider.overrideWithValue(SplitReader(api)),
            clockProvider.overrideWith(_FixedClock.new),
            budgetMeProvider.overrideWithValue(2),
            budgetMayWriteProvider.overrideWithValue(mayWrite),
            budgetWriterProvider.overrideWithValue(writer),
            budgetHeldProvider.overrideWithValue(const BudgetHeld()),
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
      if (at != '/more/budget/split') {
        router.push(at);
        await tester.pumpAndSettle();
      }
    }

    Finder field(String label) =>
        find.ancestor(of: find.text(label), matching: find.byType(TextField));

    Future<void> menu(WidgetTester tester, String item) async {
      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    testWidgets('a new group is filed and opened', (tester) async {
      await pump(tester, at: '/more/budget/split');
      await tester.tap(find.byTooltip('Neue Gruppe'));
      await tester.pumpAndSettle();
      expect(find.text('Standard-Aufteilung'), findsNothing);
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(
        find.text('Gib einen Namen mit höchstens 200 Zeichen ein.'),
        findsOneWidget,
      );
      await tester.enterText(field('Name'), 'Ausflug');
      await tester.tap(find.text('Allgemein'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Event').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(server.splitWrites.single.body, {
        'name': 'Ausflug',
        'description': null,
        'type': 'event',
        'default_currency': 'EUR',
      });
      expect(find.widgetWithText(AppBar, 'Ausflug'), findsOneWidget);
      expect(find.byTooltip('Mehr'), findsOneWidget);
    });

    testWidgets('a default share the server would refuse names what '
        'fits', (tester) async {
      await pump(tester);
      await menu(tester, 'Gruppe bearbeiten');
      await tester.tap(find.text('Gleich'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anteile').last);
      await tester.pumpAndSettle();
      final values = find.descendant(
        of: find.byType(Row),
        matching: find.byType(TextField),
      );
      await tester.enterText(values.first, '1000001');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.textContaining('von 1 bis 1.000.000'), findsWidgets);
      expect(find.textContaining('Prozentwerte'), findsNothing);
      expect(server.splitWrites, isEmpty);
    });

    testWidgets('the default split must add up', (tester) async {
      await pump(tester);
      await menu(tester, 'Gruppe bearbeiten');
      expect(find.text('Gruppe bearbeiten'), findsOneWidget);
      expect(find.text('WG'), findsOneWidget);
      await tester.tap(find.text('Gleich'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Prozent').last);
      await tester.pumpAndSettle();
      final values = find.descendant(
        of: find.byType(Row),
        matching: find.byType(TextField),
      );
      await tester.enterText(values.first, '40');
      await tester.enterText(values.last, '50');
      await tester.pump();
      expect(find.text('Aktuelle Summe: 90 %'), findsOneWidget);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Prozentwerte müssen zusammen 100 ergeben. Aktuelle Summe: 90 %',
        ),
        findsOneWidget,
      );
      expect(server.splitWrites, isEmpty);

      await tester.enterText(values.last, '60');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final sent = server.splitWrites.single;
      expect(sent.method, 'PATCH');
      expect(sent.body['default_split_config'], [
        {'user_id': 2, 'percentage': '40.00'},
        {'user_id': 1, 'percentage': '60.00'},
      ]);
      expect(find.widgetWithText(AppBar, 'WG'), findsOneWidget);
    });

    testWidgets('archiving asks, restoring brings writing back', (
      tester,
    ) async {
      await pump(tester);
      await menu(tester, 'Gruppe archivieren');
      expect(find.text('Diese Gruppe archivieren?'), findsOneWidget);
      await tester.tap(find.text('Gruppe archivieren').last);
      await tester.pumpAndSettle();
      expect(server.splitWrites.single.path, 'groups/1/archive');
      expect(find.text('Haushalt · Archiviert'), findsOneWidget);
      expect(find.byTooltip('Ausgabe hinzufügen'), findsNothing);
      expect(find.byTooltip('Mehr'), findsNothing);

      await tester.tap(find.text('Wiederherstellen'));
      await tester.pumpAndSettle();
      expect(server.splitWrites.last.path, 'groups/1/unarchive');
      expect(find.text('Wiederherstellen'), findsNothing);
      expect(find.byTooltip('Ausgabe hinzufügen'), findsOneWidget);
    });

    testWidgets('a group with expenses is only archived, an empty one goes', (
      tester,
    ) async {
      await pump(tester);
      await menu(tester, 'Gruppe löschen');
      expect(
        find.text(
          'Diese leere Gruppe löschen? Gruppen mit Ausgaben müssen archiviert '
          'werden.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Gruppe löschen').last);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Die Gruppe hat Ausgaben oder Ausgleiche. Archiviere sie '
          'stattdessen.',
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(AppBar, 'WG'), findsOneWidget);

      await tester.tap(find.byTooltip('Zurück'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Urlaub Lissabon'));
      await tester.pumpAndSettle();
      await menu(tester, 'Gruppe löschen');
      await tester.tap(find.text('Gruppe löschen').last);
      await tester.pumpAndSettle();
      expect(find.text('„Urlaub Lissabon“ gelöscht.'), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Gemeinsame Ausgaben'), findsOne);
      expect(find.text('Urlaub Lissabon'), findsNothing);
    });

    testWidgets('only who runs the group gets the menu', (tester) async {
      server.splitGroups[1]['member_role'] = 'guest';
      await pump(tester);
      expect(find.byTooltip('Mehr'), findsNothing);
    });

    testWidgets('read-only offers no new group and no menu', (tester) async {
      await pump(tester, mayWrite: false);
      expect(find.byTooltip('Mehr'), findsNothing);
      await tester.tap(find.byTooltip('Zurück'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Neue Gruppe'), findsNothing);
    });
  });
}
