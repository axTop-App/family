import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/budget/budget_stats_screen.dart';

import '../support/fake_server.dart';

/// How the budget is read: its rows, its months and what a sync keeps.
void main() {
  group('Zeilen', () {
    test('an entry reads its amount in cents, its marks and what it '
        'hides', () {
      final rent = BudgetEntry.fromJson({
        'id': 6,
        'title': 'Miete',
        'amount': -900,
        'date': '2026-12-03',
        'category': 'housing',
        'subcategory': 'rent_mortgage',
        'is_pending': 0,
        'is_recurring': 0,
        'recurrence_parent_id': 2,
        'recurrence_interval': 'monthly',
        'recurrence_interval_count': 1,
        'account_id': 1,
        'attachments': [],
      })!;
      expect(rent.cents, -90000);
      expect(rent.series, isTrue);
      expect(rent.pending, isFalse);
      expect(rent.attachments, 0);

      // Floating point: 54.37 is not exact, the cents are.
      expect(BudgetEntry.fromJson(_entry(-54.37))!.cents, -5437);
      expect(BudgetEntry.fromJson(_entry(19.99))!.cents, 1999);

      final hidden = BudgetEntry.fromJson({
        ..._entry(-45),
        'title': '',
        'category': '__private__',
        'details_hidden': true,
        'attachments': null,
      })!;
      expect(hidden.detailsHidden, isTrue);
      expect(hidden.attachments, isNull);

      final expected = BudgetEntry.fromJson({
        ..._entry(-12.99),
        'id': null,
        'expected': true,
        'subscription_id': 1,
        'is_pending': 1,
      })!;
      expect(expected.id, isNull);
      expect(expected.expected, isTrue);
      expect(expected.pending, isTrue);

      expect(BudgetEntry.fromJson({..._entry(1), 'amount': 'x'}), isNull);
      expect(BudgetEntry.fromJson({..._entry(1), 'date': null}), isNull);
    });

    test('the rows keep categories, accounts, entries and the sum with '
        'its view; an expected payment has an id of its own', () {
      final rows = budgetRows(
        categories: [
          {
            'key': 'housing',
            'type': 'expense',
            'label': 'Wohnen / Zuhause',
            'subcategories': [
              {'key': 'rent_mortgage', 'label': 'Miete / Kreditrate'},
            ],
          },
        ],
        accounts: [
          {'id': 1, 'name': 'Girokonto', 'current_balance': 1000},
        ],
        entries: [
          {..._entry(-900), 'id': 6},
          {
            ..._entry(-12.99),
            'id': null,
            'expected': true,
            'subscription_id': 1,
            'date': '2026-12-28',
          },
        ],
        summary: {'month': '2026-12', 'income': 0, 'expenses': -900},
        scope: BudgetScope.household,
      );
      expect(
        [for (final row in rows) budgetRowId(row)],
        ['c:housing', 'a:1', 'w', 'e:6', 'x:1:2026-12-28', 's'],
      );
      // The whole account, so that its page reads without a connection.
      expect(
        rows[1].keys,
        unorderedEquals(['kind', 'id', 'name', 'current_balance']),
      );
      expect(rows[2], {'kind': 'worth'});

      final held = budgetHeldOf(rows);
      expect(held.categories['housing']!.label, 'Wohnen / Zuhause');
      expect(
        held.categories['housing']!.subcategories['rent_mortgage'],
        'Miete / Kreditrate',
      );
      expect(held.accounts, {1: 'Girokonto'});
      expect(held.month!.month, '2026-12');
      expect(held.month!.scope, BudgetScope.household);
      expect(held.month!.summary.expenses, -90000);
      expect(held.month!.entries, hasLength(2));
      expect(budgetHeldOf(const []).month, isNull);
    });

    test('months and stretches go across years', () {
      expect(budgetMonthShift('2026-12', 1), '2027-01');
      expect(budgetMonthShift('2026-01', -1), '2025-12');
      expect(budgetMonthShift('2026-05', -17), '2024-12');
      expect(budgetMonthOf(DateTime(2026, 3, 31)), '2026-03');
      // From the 31st of January into February, not into March.
      expect(
        budgetAnchorShift(BudgetRange.month, DateTime(2026, 1, 31), 1),
        DateTime(2026, 2),
      );
      expect(
        budgetAnchorShift(BudgetRange.week, DateTime(2026, 12, 28), 1),
        DateTime(2027, 1, 4),
      );
      expect(
        budgetAnchorShift(BudgetRange.year, DateTime(2026, 12, 12), -1),
        DateTime(2025),
      );
    });

    test('months that start on another day: up to the 15th they carry the '
        'month they start in, from the 16th the one they end in', () {
      expect(budgetMonthOf(DateTime(2026, 10, 6), 6), '2026-10');
      expect(budgetMonthOf(DateTime(2026, 11, 5), 6), '2026-10');
      expect(budgetMonthDays('2026-10', 6), (
        first: DateTime(2026, 10, 6),
        last: DateTime(2026, 11, 5),
      ));
      expect(budgetMonthOf(DateTime(2026, 12, 26), 27), '2026-12');
      expect(budgetMonthOf(DateTime(2026, 12, 27), 27), '2027-01');
      expect(budgetMonthDays('2027-01', 27), (
        first: DateTime(2026, 12, 27),
        last: DateTime(2027, 1, 26),
      ));
      // The first keeps to the calendar.
      expect(budgetMonthDays('2028-02'), (
        first: DateTime(2028, 2),
        last: DateTime(2028, 2, 29),
      ));
      // Every day lies in the month it is counted to.
      for (final start in [1, 2, 15, 16, 28]) {
        for (var ahead = 0; ahead < 400; ahead++) {
          final day = DateTime(2027, 1, 1 + ahead);
          final days = budgetMonthDays(budgetMonthOf(day, start), start);
          expect(day.isBefore(days.first), isFalse, reason: '$day, $start');
          expect(day.isAfter(days.last), isFalse, reason: '$day, $start');
        }
      }
    });

    test('the start day comes with the answer; an older server names none', () {
      expect(budgetStartDayOf({'from': '2026-12-27', 'to': '2027-01-26'}), 27);
      expect(budgetStartDayOf(null), 1);
      expect(budgetStartDayOf({'from': 'x'}), 1);
    });

    test('a step from the running month is one month, whatever the start', () {
      final now = DateTime(2026, 12, 28);
      expect(
        budgetAnchorShift(BudgetRange.month, now, -1, 27),
        DateTime(2026, 11, 27),
      );
      expect(
        budgetAnchorShift(BudgetRange.month, now, 1, 27),
        DateTime(2027, 1, 27),
      );
      expect(
        budgetAnchorShift(BudgetRange.year, now, -1, 27),
        DateTime(2025, 12, 27),
      );
    });
  });

  group('Abgleich', () {
    late FakeServer server;
    late AppDatabase db;
    late SyncEngine engine;
    late AreaStore store;
    final now = DateTime.utc(2026, 12, 12, 12);

    setUp(() {
      chosenAppLanguage = 'de';
      server = FakeServer()..clock = () => now;
      db = AppDatabase(NativeDatabase.memory());
      store = AreaStore(db);
      engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        clock: () => now,
      )..readableModules = const {'shopping', 'tasks', 'budget'};
      server
        ..budgetAccounts.add({'id': 1, 'name': 'Girokonto'})
        ..addBudgetEntry(
          'Gehalt',
          2500,
          '2026-12-01',
          category: 'Erwerbseinkommen',
        )
        ..addBudgetEntry('Miete', -900, '2026-12-03', category: 'housing')
        ..addBudgetEntry('Strom', -80, '2026-12-20', pending: true)
        ..addBudgetEntry('Miete', -900, '2026-11-03', category: 'housing')
        ..addBudgetEntry(
          'Geheim',
          -30,
          '2026-12-05',
          owner: 2,
          visibility: 'private',
        )
        ..addBudgetEntry(
          'Geschenk',
          -45,
          '2026-12-06',
          owner: 2,
          visibility: 'shared_amount',
        );
    });

    tearDown(() {
      chosenAppLanguage = null;
      return db.close();
    });

    Future<BudgetHeld> held() async =>
        budgetHeldOf(await store.read(budgetArea));

    test('a run reads the running month with its sum, the categories in '
        'the language of the app and the names of the accounts', () async {
      await engine.run();

      final budget = await held();
      expect(budget.month!.month, '2026-12');
      expect(budget.month!.scope, isNull);
      expect(
        [for (final e in budget.month!.entries) e.title],
        ['Strom', 'Geschenk', 'Geheim', 'Miete', 'Gehalt'],
      );
      expect(budget.month!.summary.income, 250000);
      expect(budget.month!.summary.pendingCount, 1);
      expect(budget.categories['housing']!.label, 'Wohnen / Zuhause');
      expect(budget.accounts, {1: 'Girokonto'});
      expect(server.queries['GET /budget'], isEmpty);
      expect(server.queries['GET /budget/categories'], {'lang': 'de'});
      expect(await db.readMeta(budgetModeKey), 'shared');
      expect(await store.watchLoaded(budgetArea).first, isTrue);
    });

    test('where each member keeps an own budget, a run reads the view the '
        'person chose, "Meine" at first', () async {
      server.budgetMode = 'personal';
      server.userId = 1;
      await engine.run();
      // The preferences are read before the areas.
      expect(server.queries['GET /budget'], {'scope': 'mine'});
      expect((await held()).month!.entries.map((e) => e.title), [
        'Strom',
        'Miete',
        'Gehalt',
      ]);

      await db.writeMeta(budgetScopeKey, 'household');
      await engine.run(fresh: true);
      expect(server.queries['GET /budget'], {'scope': 'household'});
      expect(server.queries['GET /budget/summary'], {'scope': 'household'});
      final budget = await held();
      expect(budget.month!.scope, BudgetScope.household);
      final shown = budget.month!.entries;
      expect(shown.where((e) => e.title == 'Geheim'), isEmpty);
      expect(shown.singleWhere((e) => e.detailsHidden).cents, -4500);
    });

    test('without the right the device forgets the budget', () async {
      await engine.run();
      expect((await held()).month, isNotNull);

      server.areaAccess['budget'] = 'none';
      await engine.run(fresh: true);
      expect(await store.read(budgetArea), isEmpty);
      expect(await store.watchLoaded(budgetArea).first, isFalse);

      server.areaAccess['budget'] = 'write';
      await engine.run(fresh: true);
      engine.readableModules = const {'shopping', 'tasks'};
      await engine.run(fresh: true);
      expect(await store.read(budgetArea), isEmpty);
    });
  });
}

Map<String, dynamic> _entry(num amount) => {
  'id': 1,
  'title': 'X',
  'amount': amount,
  'date': '2026-12-10',
  'category': 'food',
};
