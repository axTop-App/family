import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_draft.dart';
import 'package:yuvomi_mobile/core/budget/budget_writer.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/budget_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

BudgetEntry _side(Map<String, dynamic> more) => BudgetEntry.fromJson({
  'id': 7,
  'title': 'Rücklage',
  'amount': -100,
  'date': '2026-12-15',
  'category': 'financial_other',
  'subcategory': 'saving',
  'account_id': 1,
  'transfer_entry_id': 8,
  'transfer_account_id': 2,
  ...more,
})!;

/// What a transfer carries besides its accounts: the category of the side
/// that leaves, who sees it, and the rhythm of its series.
void main() {
  setUpAll(initializeDateFormatting);

  group('Was der Server bekommt', () {
    test('the category goes with its subcategory, who sees it only in a '
        'budget of one\'s own', () {
      final draft = BudgetDraft.of(_side({}));
      expect(
        (draft.category, draft.subcategory),
        ('financial_other', 'saving'),
      );
      final body = budgetTransferBody(
        draft,
        fallbackTitle: 'x',
        personal: false,
        create: false,
      );
      expect(body['category'], 'financial_other');
      expect(body['subcategory'], 'saving');
      expect(body.containsKey('visibility'), isFalse);

      // A category without subcategories names an empty one: without it
      // the server would check the old subcategory against the new one.
      final plain = budgetTransferBody(
        draft.copyWith(category: 'food', subcategory: () => null),
        fallbackTitle: 'x',
        personal: true,
        create: false,
      );
      expect(plain['category'], 'food');
      expect(plain['subcategory'], '');
      expect(plain['visibility'], 'shared');
    });

    test('read from the side that arrives the category is not the '
        'transfer\'s and stays out', () {
      final arriving = BudgetDraft.of(
        _side({
          'id': 8,
          'amount': 100,
          'category': 'Geschenke & Transfers',
          'subcategory': '',
          'account_id': 2,
          'transfer_entry_id': 7,
          'transfer_account_id': 1,
        }),
      );
      expect(arriving.category, '');
      expect((arriving.accountId, arriving.toAccountId), (1, 2));
      final body = budgetTransferBody(
        arriving,
        fallbackTitle: 'x',
        personal: false,
        create: false,
      );
      expect(body.containsKey('category'), isFalse);
      expect(body.containsKey('subcategory'), isFalse);
    });

    test('an occurrence shows the rhythm read with it', () {
      final occurrence = _side({'recurrence_parent_id': 5});
      // The columns of an occurrence carry the defaults.
      expect(BudgetDraft.of(occurrence).repeat, isFalse);
      final draft = BudgetDraft.of(
        occurrence,
        rhythm: const BudgetRhythm(interval: 'weekly', count: 2, confirm: true),
      );
      expect(draft.repeat, isTrue);
      expect(
        (draft.interval, draft.count, draft.confirm),
        ('weekly', '2', true),
      );
      // A transfer of its own has no rhythm, whatever comes along.
      expect(
        BudgetDraft.of(
          _side({}),
          rhythm: const BudgetRhythm(
            interval: 'weekly',
            count: 2,
            confirm: true,
          ),
        ).repeat,
        isFalse,
      );
    });

    test('the series gets what differs, the pair together, the rhythm '
        'where it differs, and the day only from the first entry', () {
      final occurrence = _side({'recurrence_parent_id': 5});
      const rhythm = BudgetRhythm(
        interval: 'monthly',
        count: 1,
        confirm: false,
      );
      final before = BudgetDraft.of(occurrence, rhythm: rhythm);
      Map<String, Object?> body(BudgetDraft after, {BudgetEntry? entry}) =>
          budgetTransferSeriesBody(
            entry ?? occurrence,
            before,
            after,
            fallbackTitle: 'x',
            personal: false,
          );
      expect(body(before), isEmpty);
      expect(body(before.copyWith(amount: '60')), {'amount': 60});
      expect(body(before.copyWith(subcategory: () => 'loans_interest')), {
        'category': 'financial_other',
        'subcategory': 'loans_interest',
      });
      expect(body(before.copyWith(count: '2')), {
        'recurrence_interval': 'monthly',
        'recurrence_interval_count': 2,
        'recurrence_confirm': false,
      });
      expect(
        body(before.copyWith(confirm: true))['recurrence_confirm'],
        isTrue,
      );
      // The day of an occurrence is its own.
      expect(body(before.copyWith(date: '2026-12-20')), isEmpty);
      final start = _side({'is_recurring': 1, 'date': '2026-11-15'});
      final first = BudgetDraft.of(start, rhythm: rhythm);
      expect(
        budgetTransferSeriesBody(
          start,
          first,
          first.copyWith(date: '2026-11-20'),
          fallbackTitle: 'x',
          personal: false,
        ),
        {'date': '2026-11-20'},
      );
    });
  });

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late SyncEngine engine;
  late int giro;
  late int sparbuch;
  late int single;
  late int start;
  late int coming;

  setUp(() async {
    chosenAppLanguage = 'de';
    server = FakeServer()..clock = () => _now;
    // What the web app proposes for a transfer; "saving" is not the first.
    server.budgetCategories.add({
      'key': 'financial_other',
      'type': 'expense',
      'labels': {
        'de': 'Finanzdienstleistungen und Sonstiges',
        'en': 'Financial services and other',
      },
      'subcategories': [
        {
          'key': 'loans_interest',
          'labels': {'de': 'Kredite / Zinsen', 'en': 'Loans / Interest'},
        },
        {
          'key': 'saving',
          'labels': {'de': 'Sparen', 'en': 'Saving'},
        },
      ],
    });
    db = AppDatabase(NativeDatabase.memory());
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: api,
      clock: () => _now,
    )..readableModules = const {'shopping', 'tasks', 'budget'};
    giro = server.addBudgetAccount('Giro', starting: 1000);
    sparbuch = server.addBudgetAccount('Sparbuch', type: 'savings');
    single = server.addBudgetTransfer(
      'Rücklage',
      100,
      '2026-12-10',
      from: giro,
      to: sparbuch,
    );
    // A monthly series: its first entry in November, one occurrence past
    // and one to come.
    start = server.addBudgetTransfer(
      'Dauerauftrag',
      50,
      '2026-11-15',
      from: giro,
      to: sparbuch,
      recurring: true,
    );
    server.addBudgetTransfer(
      'Dauerauftrag',
      50,
      '2026-12-05',
      from: giro,
      to: sparbuch,
      parent: start,
    );
    coming = server.addBudgetTransfer(
      'Dauerauftrag',
      50,
      '2026-12-15',
      from: giro,
      to: sparbuch,
      parent: start,
    );
    await engine.run();
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  BudgetWriter writer() => BudgetWriter(
    api: api,
    refresh: () async {},
    refreshRights: () async {},
    sessionEnded: () async {},
  );

  Map<String, dynamic> row(int id) =>
      server.budgetEntries.firstWhere((e) => e['id'] == id);

  int partner(int id) => row(id)['transfer_entry_id'] as int;

  group('Server', () {
    test('a transfer reads as its side that leaves, from either side, with '
        'the rhythm of its series', () async {
      final reader = BudgetReader(api);
      final one = await reader.transfer(partner(single));
      expect(one.entry.id, single);
      expect(one.entry.cents, -10000);
      expect(one.entry.transfer, isTrue);
      expect(
        (one.entry.accountId, one.entry.transferAccountId),
        (giro, sparbuch),
      );
      expect(one.entry.category, 'financial_other');
      expect(one.rhythm, isNull);

      row(start)['recurrence_interval_count'] = 3;
      final part = await reader.transfer(partner(coming));
      expect(part.entry.id, coming);
      expect(part.entry.occurrence, isTrue);
      expect(part.rhythm!.interval, 'monthly');
      expect(part.rhythm!.count, 3);
      expect(part.rhythm!.confirm, isFalse);

      expect(
        () => reader.transfer(9999),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.notFound,
          ),
        ),
      );
    });

    test('the test server keeps the rules measured: the pair, the rhythm '
        'only through the series, no ending there', () async {
      final w = writer();
      // A category alone meets the subcategory the transfer had.
      expect(
        await w.updateTransfer(single, {'category': 'housing'}),
        BudgetWriteFailure.refused,
      );
      expect(
        await w.updateTransfer(single, {
          'category': 'housing',
          'subcategory': '',
        }),
        isNull,
      );
      expect(row(single)['category'], 'housing');
      expect(row(single)['subcategory'], 'rent_mortgage');
      // The side that arrives keeps its own category.
      expect(row(partner(single))['category'], 'Geschenke & Transfers');
      expect(
        await w.updateTransfer(single, {
          'category': 'Erwerbseinkommen',
          'subcategory': '',
        }),
        BudgetWriteFailure.refused,
      );

      expect(
        await w.updateTransfer(coming, {'recurrence_interval_count': 2}),
        BudgetWriteFailure.refused,
      );
      expect(
        await w.updateTransfer(coming, {
          'recurrence_interval_count': 2,
          'recurrence_confirm': true,
        }, series: true),
        isNull,
      );
      expect(row(start)['recurrence_interval_count'], 2);
      expect(row(partner(start))['recurrence_interval_count'], 2);
      // What is to come waits; what is past stays booked.
      expect(row(coming)['is_pending'], 1);
      expect(row(start)['is_pending'], 0);
      expect(
        await w.updateTransfer(coming, {'is_recurring': false}, series: true),
        BudgetWriteFailure.refused,
      );
      // The start of the series moves, but not before its first month.
      expect(
        await w.updateTransfer(start, {'date': '2026-11-20'}, series: true),
        isNull,
      );
      expect(
        (await BudgetReader(api).transfer(start)).entry.date,
        '2026-11-15',
      );
      expect(
        await w.updateTransfer(start, {'date': '2026-10-20'}, series: true),
        BudgetWriteFailure.refused,
      );
    });
  });

  group('Oberfläche', () {
    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 3400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      Future<void> sync() async {
        try {
          await engine.run(fresh: true);
        } on Exception {
          return;
        }
      }

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: const BudgetMonthView(),
              floatingActionButton: Builder(
                builder: (context) => FloatingActionButton(
                  onPressed: () => context.push('/more/budget/new'),
                  child: const Icon(Icons.add),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/more/budget/new',
            builder: (context, state) => const BudgetFormScreen(),
          ),
          GoRoute(
            path: '/more/budget/edit',
            builder: (context, state) => BudgetFormScreen.of(state.extra),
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
            budgetRefreshProvider.overrideWithValue(sync),
            budgetMayWriteProvider.overrideWithValue(true),
            budgetMeProvider.overrideWithValue(1),
            budgetWriterProvider.overrideWithValue(
              BudgetWriter(
                api: api,
                refresh: sync,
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

    Future<void> edit(WidgetTester tester, Finder entry) async {
      await tester.tap(entry);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
    }

    Future<void> choose(WidgetTester tester, String field, String item) async {
      final dropdown = find.ancestor(
        of: find.text(field),
        matching: find.byWidgetPredicate((w) => w is DropdownButtonFormField),
      );
      await tester.ensureVisible(dropdown.first);
      await tester.pumpAndSettle();
      await tester.tap(dropdown.first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(item).last);
      await tester.pumpAndSettle();
    }

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
    }

    Iterable<MapEntry<String, Map<String, dynamic>>> sent(String end) =>
        server.bodies.entries.where(
          (e) =>
              e.key.startsWith('PUT /budget/transfers/') && e.key.endsWith(end),
        );

    testWidgets('a new transfer proposes what the web app does and sends '
        'the pair', (tester) async {
      await pump(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Umbuchung'));
      await tester.pumpAndSettle();
      expect(find.text('Finanzdienstleistungen und Sonstiges'), findsOne);
      expect(find.text('Sparen'), findsOne);
      // Where everybody shares one budget nobody chooses who sees it.
      expect(find.text('Sichtbar für'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '25');
      await save(tester);
      final body = server.bodies['POST /budget/transfers']!;
      expect(body['category'], 'financial_other');
      expect(body['subcategory'], 'saving');
      expect(body.containsKey('visibility'), isFalse);
    });

    testWidgets('changed from the side that arrives, the form shows the '
        'side that leaves and files its new category', (tester) async {
      await pump(tester);
      await edit(tester, find.text('Rücklage').last);
      expect(find.text('Von Konto'), findsOne);
      expect(find.text('Finanzdienstleistungen und Sonstiges'), findsOne);
      expect(find.text('Sparen'), findsOne);
      // A transfer of its own has no rhythm to show.
      expect(find.text('Serie'), findsNothing);
      expect(find.text('Wiederkehrend'), findsNothing);

      await choose(tester, 'Kategorie', 'Wohnen / Zuhause');
      await save(tester);
      final body = sent('/$single').followedBy(sent('/${partner(single)}'));
      expect(body.single.value['category'], 'housing');
      expect(body.single.value['subcategory'], 'rent_mortgage');
      expect(row(single)['category'], 'housing');
      expect(row(partner(single))['category'], 'Geschenke & Transfers');
    });

    testWidgets('an occurrence shows the rhythm of its series, and a rhythm '
        'changed there is the series\' without a question', (tester) async {
      await pump(tester);
      await edit(tester, find.text('Dauerauftrag').first);
      expect(find.text('Serie'), findsOne);
      // The series does not end in the form.
      expect(find.text('Wiederkehrend'), findsNothing);
      expect(find.text('Virtuelles Budget'), findsNothing);
      expect(
        find.text('Ein geänderter Rhythmus gilt ab heute für die ganze Serie.'),
        findsOne,
      );
      final count = find.widgetWithText(TextField, 'Alle');
      expect(tester.widget<TextField>(count).controller!.text, '1');
      expect(find.text('Monate'), findsOne);

      await tester.enterText(count, '2');
      await save(tester);
      expect(find.text('Nur diese Buchung'), findsNothing);
      expect(sent('/series').single.value, {
        'recurrence_interval': 'monthly',
        'recurrence_interval_count': 2,
        'recurrence_confirm': false,
      });
      expect(row(start)['recurrence_interval_count'], 2);
    });

    testWidgets('"Erst nach Bestätigung buchen" of the series makes what is '
        'to come wait', (tester) async {
      await pump(tester);
      await edit(tester, find.text('Dauerauftrag').first);
      final confirm = find.widgetWithText(
        SwitchListTile,
        'Erst nach Bestätigung buchen',
      );
      await tester.ensureVisible(confirm);
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      await save(tester);
      expect(sent('/series').single.value['recurrence_confirm'], isTrue);
      expect(row(start)['recurrence_confirm'], 1);
      expect(row(coming)['is_pending'], 1);
    });

    testWidgets('without a rhythm changed, saving an occurrence asks as '
        'before', (tester) async {
      await pump(tester);
      await edit(tester, find.text('Dauerauftrag').first);
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '70');
      await save(tester);
      await tester.tap(find.text('Alle künftigen Buchungen ändern'));
      await tester.pumpAndSettle();
      expect(sent('/series').single.value, {'amount': 70});
    });

    testWidgets('without a connection "Bearbeiten" at a transfer says only '
        'that', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Rücklage').first);
      await tester.pumpAndSettle();
      server.offline = true;
      await tester.tap(find.text('Bearbeiten'));
      await tester.pumpAndSettle();
      expect(find.text('Ohne Verbindung zum Server geht das nicht.'), findsOne);
      expect(find.text('Von Konto'), findsNothing);
      server.offline = false;
    });

    testWidgets('in a budget of one\'s own a new transfer is one\'s own at '
        'first, and who sees it is sent', (tester) async {
      server.budgetMode = 'personal';
      await engine.run(fresh: true);
      await pump(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Umbuchung'));
      await tester.pumpAndSettle();
      expect(find.text('Sichtbar für'), findsOne);
      expect(find.text('Nur ich'), findsOne);
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '25');
      await choose(tester, 'Sichtbar für', 'Alle im Haushalt');
      await save(tester);
      expect(server.bodies['POST /budget/transfers']!['visibility'], 'shared');

      // Changed afterwards, it goes along too.
      await edit(tester, find.text('Rücklage').first);
      await choose(tester, 'Sichtbar für', 'Nur ich');
      await save(tester);
      expect(sent('/$single').single.value['visibility'], 'private');
      expect(row(single)['visibility'], 'private');
      expect(row(partner(single))['visibility'], 'private');
    });
  });
}
