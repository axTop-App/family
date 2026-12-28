import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/money/money.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Keeping the pocket money up to date: it is read with the rewards and
/// goes with them.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late SyncEngine engine;
  late DateTime now;

  const ada = 1;
  const ben = 2;
  const withRewards = {'shopping', 'tasks', 'calendar', 'rewards'};

  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime.utc(2026, 11, 28, 14);
    server = FakeServer()..clock = () => now;
    db = AppDatabase(NativeDatabase.memory());
    engine = SyncEngine(
      db: db,
      queue: OutboxQueue(db),
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
      clock: () => now,
    )..readableModules = withRewards;
    server
      ..openMoneyAccount(
        ada,
        plan: {
          'amount_minor': 200,
          'frequency': 'weekly',
          'next_run_date': '2026-11-30',
        },
      )
      ..bookMoney(ada, 500, reason: 'Taschengeld November', by: ben);
  });

  tearDown(() => db.close());

  Future<MoneyBook> book() async =>
      MoneyBook.of(await AreaStore(db).read(moneyArea));
  Future<bool> loaded() async =>
      await db.readMeta(AreaStore.readAtKey(moneyArea)) != null;
  int asked(String request) =>
      server.requests.where((r) => r.startsWith(request)).length;

  test(
    'account, plan, requests and entries are on the device after a sync',
    () async {
      server.addMoneyRequest(ada, 'withdrawal', 200, note: 'Kiosk');
      await engine.run(fresh: true);

      final held = await book();
      expect((held.account!.balance, held.account!.plan!.amount), (500, 200));
      expect(
        [for (final r in held.open) (r.kind, r.amount, r.note)],
        [(MoneyRequestKind.withdrawal, 200, 'Kiosk')],
      );
      expect(
        [for (final e in held.entries) (e.delta, e.reason, e.actor)],
        [(500, 'Taschengeld November', 'Ben')],
      );
      expect(await loaded(), isTrue);
    },
  );

  test(
    'what an admin books and decides elsewhere shows after the next read',
    () async {
      final request = server.addMoneyRequest(ada, 'withdrawal', 400);
      await engine.run(fresh: true);

      server
        ..decideMoneyRequest(request, fulfill: true, by: ben)
        ..bookMoney(ada, 200, allowanceDate: '2026-11-30');
      await engine.run(fresh: true);

      final held = await book();
      expect(held.account!.balance, 300);
      expect(held.open, isEmpty);
      expect(
        (held.decided.single.state, held.decided.single.decidedBy),
        (MoneyRequestState.accepted, 'Ben'),
      );
      expect({
        for (final e in held.entries) e.kind,
      }, containsAll([MoneyEntryKind.allowance, MoneyEntryKind.withdrawal]));
    },
  );

  test('a rejected request leaves the balance alone', () async {
    final request = server.addMoneyRequest(ada, 'withdrawal', 400);
    server.decideMoneyRequest(request, fulfill: false, by: ben);
    await engine.run(fresh: true);
    final held = await book();
    expect(held.account!.balance, 500);
    expect(held.decided.single.state, MoneyRequestState.rejected);
  });

  test('requests for rewards are not among those for money', () async {
    server
      ..setParticipant(ada, true)
      ..addBonus(ada, 28);
    final reward = server.addReward('Länger aufbleiben', 20);
    server.addRedemption(ada, reward);
    await engine.run(fresh: true);
    final held = await book();
    expect(held.open, isEmpty);
    expect(await db.select(db.rewardRequests).get(), hasLength(1));
  });

  test('an account without pocket money holds nothing, and asks for neither '
      'requests nor entries', () async {
    server.closeMoneyAccount(ada);
    await engine.run(fresh: true);
    expect((await book()).account, isNull);
    expect(await loaded(), isTrue);
    expect(asked('GET /rewards/money/ledger'), 0);
  });

  test(
    'a closed account is gone from the device after the next read',
    () async {
      await engine.run(fresh: true);
      expect((await book()).account, isNotNull);
      server.closeMoneyAccount(ada);
      await engine.run(fresh: true);
      final held = await book();
      expect(held.account, isNull);
      expect(held.entries, isEmpty);
    },
  );

  test('it is read at the pace of the rewards: not again within two '
      'minutes, again after them', () async {
    await engine.run(fresh: true);
    final first = asked('GET /rewards/money');
    now = now.add(const Duration(minutes: 1));
    await engine.run();
    expect(asked('GET /rewards/money'), first);
    now = now.add(const Duration(minutes: 2));
    await engine.run();
    expect(asked('GET /rewards/money'), greaterThan(first));
  });

  test(
    'a failing read keeps what the device holds, and the rest is read',
    () async {
      await engine.run(fresh: true);
      server
        ..bookMoney(ada, 400, by: ben)
        ..moneyBroken = true
        ..setParticipant(ada, true)
        ..addBonus(ada, 28);
      await engine.run(fresh: true);
      expect((await book()).account!.balance, 500);
      expect((await db.select(db.rewardStandings).getSingle()).balance, 28);

      server.moneyBroken = false;
      await engine.run(fresh: true);
      expect((await book()).account!.balance, 900);
    },
  );

  test('without the right nothing is asked and nothing is held', () async {
    engine.readableModules = const {'shopping', 'tasks'};
    await engine.run(fresh: true);
    expect(asked('GET /rewards/money'), 0);
    expect((await book()).account, isNull);
    expect(await loaded(), isFalse);
  });

  test(
    'a right that is taken away takes the pocket money off the device',
    () async {
      await engine.run(fresh: true);
      expect((await book()).account, isNotNull);

      // The server refuses first; the device learns of its rights after.
      server.rewards = 'none';
      final report = await engine.run(fresh: true);
      expect(report.forbiddenModules, contains('rewards'));
      expect((await book()).account, isNull);
      expect(await loaded(), isFalse);
    },
  );

  test('a module the account lost is forgotten without asking', () async {
    await engine.run(fresh: true);
    engine.readableModules = const {'shopping', 'tasks'};
    await engine.run(fresh: true);
    expect((await book()).account, isNull);
    expect(await loaded(), isFalse);
  });

  test('a run in the background reads the pocket money along', () async {
    final store = MemorySessionStore(
      Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        account: const Account(
          user: SessionUser(
            id: ada,
            username: 'ada',
            displayName: 'Ada',
            avatarColor: '#FF2D55',
          ),
          modules: {'shopping': 'write', 'tasks': 'write', 'rewards': 'write'},
        ),
      ),
    );
    final outcome = await runBackgroundSync(
      store: store,
      db: db,
      notifier: FakeNotifier(),
      jobs: FakeJobs(),
      httpClient: server.client,
      clock: () => now,
      texts: () => lookupAppLocalizations(const Locale('de')),
    );
    expect(outcome, BackgroundOutcome.synced);
    expect((await book()).account!.balance, 500);
  });
}
