import 'dart:ui';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_repository.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// A run without the app keeps the rewards up to date as well: a person who
/// opens the app without a connection finds points and requests as that run
/// left them.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late MemorySessionStore store;
  late DateTime now;

  const ada = 1;
  const ben = 2;

  DateTime clock() => now;
  final german = lookupAppLocalizations(const Locale('de'));

  Session session(Map<String, String> modules) => Session(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    account: Account(
      user: const SessionUser(
        id: ada,
        username: 'ada',
        displayName: 'Ada',
        avatarColor: '#FF2D55',
      ),
      modules: modules,
    ),
  );

  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime.utc(2026, 11, 26, 12);
    server = FakeServer()..clock = clock;
    db = AppDatabase(NativeDatabase.memory());
    store = MemorySessionStore(
      session(const {
        'shopping': 'write',
        'tasks': 'write',
        'calendar': 'write',
        'rewards': 'write',
      }),
    );
    server
      ..setParticipant(ada, true)
      ..addBonus(ada, 28);
  });

  tearDown(() => db.close());

  Future<BackgroundOutcome> runInBackground() => runBackgroundSync(
    store: store,
    db: db,
    notifier: FakeNotifier(),
    jobs: FakeJobs(),
    httpClient: server.client,
    clock: clock,
    texts: () => german,
  );

  Future<int?> balance() async =>
      (await db.select(db.rewardStandings).getSingleOrNull())?.balance;

  test('a bonus given elsewhere and a request decided elsewhere are on the '
      'device after a run in the background', () async {
    final reward = server.addReward('Länger aufbleiben', 20);
    final request = server.addRedemption(ada, reward);
    expect(await runInBackground(), BackgroundOutcome.synced);
    expect(await balance(), 8);
    expect((await db.select(db.rewardRequests).getSingle()).status, 'pending');

    // Six hours later an admin has rejected the request and given a bonus.
    now = now.add(const Duration(hours: 6));
    server
      ..decideRedemption(request, fulfill: false, by: ben)
      ..addBonus(ada, 10, reason: 'Fürs Helfen', by: ben);
    expect(await runInBackground(), BackgroundOutcome.synced);

    expect(await balance(), 38);
    final held = await db.select(db.rewardRequests).getSingle();
    expect((held.status, held.decidedByName), ('rejected', 'Ben'));
    final entries = await (db.select(
      db.rewardEntries,
    )..orderBy([(e) => OrderingTerm.desc(e.id)])).get();
    expect(
      [for (final e in entries.take(2)) (e.type, e.delta, e.reason)],
      [('bonus', 10, 'Fürs Helfen'), ('reversal', 20, 'Länger aufbleiben')],
    );
  });

  test('a task ticked off without a connection earns its points with the '
      'run that sends it', () async {
    final task = server.addTask('Müll rausbringen');
    server.tasks[task]!['points'] = 7;
    await runInBackground();
    final local = await db.select(db.tasks).getSingle();
    await TasksRepository(
      db: db,
      queue: OutboxQueue(db),
      onChanged: () {},
    ).setStatus(local.id, TaskStatus.done);
    expect(await balance(), 28);

    // A minute later, long before the rewards would be read again.
    now = now.add(const Duration(minutes: 1));
    expect(await runInBackground(), BackgroundOutcome.synced);

    expect(server.tasks[task]!['status'], 'done');
    expect(await balance(), 35);
  });

  test('does not ask for rewards the account may not read', () async {
    store.session = session(const {'shopping': 'write', 'tasks': 'write'});

    expect(await runInBackground(), BackgroundOutcome.synced);

    expect(server.requests.where((r) => r.contains('/rewards')), isEmpty);
    expect(await balance(), isNull);
  });

  test('a failed read of the rewards does not fail the run, so the '
      'reminders are planned all the same', () async {
    await runInBackground();
    now = now.add(const Duration(hours: 6));
    server
      ..addBonus(ada, 10)
      ..failures.add((
        method: 'GET',
        path: RegExp(r'^/rewards/overview$'),
        status: 500,
      ));

    expect(await runInBackground(), BackgroundOutcome.synced);

    expect(await balance(), 28);
  });

  test('without a connection it leaves what it read before', () async {
    await runInBackground();

    now = now.add(const Duration(hours: 6));
    server.offline = true;
    expect(await runInBackground(), BackgroundOutcome.unreachable);

    expect(await balance(), 28);
  });
}
