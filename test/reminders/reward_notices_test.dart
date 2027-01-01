import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/auth_controller.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_answers.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_notifier.dart';
import 'package:yuvomi_mobile/core/reminders/reward_notices.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Requests for rewards and pocket money: what the device says of them by
/// itself.
void main() {
  setUpAll(initializeDateFormatting);

  final german = lookupAppLocalizations(const Locale('de'));

  group('what is new', () {
    OwnRequest request(int id, String status, {String? by = 'Mama'}) =>
        (id: id, kind: 'reward', status: status, decidedBy: by);

    RewardNews news(
      RewardsSeen? seen,
      List<OwnRequest> own, {
      int waiting = 0,
    }) => rewardNews(seen: seen, waiting: waiting, own: own, myName: 'Ada');

    test('nothing the first time; then each outcome once', () {
      final first = news(null, [
        request(1, 'pending', by: null),
        request(2, 'rejected'),
      ], waiting: 2);
      expect(first.decided, isEmpty);
      expect(first.waiting, isNull);

      final kept = RewardsSeen.decode(first.seen.encode())!;
      final second = news(kept, [
        request(1, 'fulfilled'),
        request(2, 'rejected'),
        // Asked for and decided between two looks.
        request(3, 'rejected'),
      ], waiting: 2);
      expect([for (final r in second.decided) r.id], [1, 3]);
      expect(second.waiting, isNull);
      expect(news(second.seen, second.decided).decided, isEmpty);
    });

    test('a decision taken back and taken again is no news, another one '
        'is', () {
      var seen = news(const RewardsSeen(), [request(1, 'fulfilled')]).seen;
      final back = news(seen, [request(1, 'pending', by: null)]);
      expect(back.decided, isEmpty);
      seen = back.seen;
      expect(news(seen, [request(1, 'fulfilled')]).decided, isEmpty);
      expect(news(seen, [request(1, 'rejected')]).decided, hasLength(1));
    });

    test('not what the person decided, withdrew, or what nobody decided', () {
      expect(
        news(const RewardsSeen(), [
          request(1, 'fulfilled', by: 'Ada'),
          request(2, 'cancelled'),
          request(3, 'fulfilled', by: null),
        ]).decided,
        isEmpty,
      );
    });

    test('more that wait are said, fewer are not', () {
      const seen = RewardsSeen(waiting: 2);
      expect(news(seen, const [], waiting: 3).waiting, 3);
      expect(news(seen, const [], waiting: 2).waiting, isNull);
      expect(news(seen, const [], waiting: 1).waiting, isNull);
    });

    test('what cannot be read counts as not known', () {
      expect(RewardsSeen.decode(null), isNull);
      expect(RewardsSeen.decode('kaputt'), isNull);
      expect(RewardsSeen.decode('[]'), isNull);
    });
  });

  test('each outcome has its sentence', () {
    String say(String kind, String status) => rewardDecisionNotice(german, (
      id: 1,
      kind: kind,
      status: status,
      decidedBy: 'Mama',
    ), DateTime(2026)).body;
    expect(say('reward', 'fulfilled'), 'Deine Prämie wurde freigegeben.');
    expect(say('reward', 'rejected'), 'Deine Prämie wurde abgelehnt.');
    expect(
      say('withdrawal', 'fulfilled'),
      'Deine Auszahlung wurde freigegeben.',
    );
    expect(say('withdrawal', 'rejected'), 'Deine Auszahlung wurde abgelehnt.');
    expect(say('deposit', 'fulfilled'), 'Deine Einzahlung wurde freigegeben.');
    expect(say('deposit', 'rejected'), 'Deine Einzahlung wurde abgelehnt.');
  });

  group('on the device', () {
    const ada = 1;
    const ben = 2;
    late FakeServer server;
    late AppDatabase db;
    late FakeNotifier notifier;
    late MemorySessionStore store;
    late DateTime now;
    late int reward;

    void signIn({String role = 'member'}) => store = MemorySessionStore(
      Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        account: Account(
          user: SessionUser(
            id: ada,
            username: 'ada',
            displayName: 'Ada',
            avatarColor: '#FF2D55',
            role: role,
          ),
          modules: const {'rewards': 'write', 'tasks': 'write'},
        ),
      ),
    );

    setUp(() {
      now = DateTime.utc(2026, 11, 26, 12);
      server = FakeServer()..clock = () => now;
      db = AppDatabase(NativeDatabase.memory());
      notifier = FakeNotifier();
      server
        ..setParticipant(ada, true)
        ..setParticipant(ben, true)
        ..addBonus(ada, 90)
        ..addBonus(ben, 90);
      reward = server.addReward('Länger aufbleiben', 20);
      signIn();
    });

    tearDown(() => db.close());

    Future<void> run() async {
      now = now.add(const Duration(hours: 6));
      expect(
        await runBackgroundSync(
          store: store,
          db: db,
          notifier: notifier,
          jobs: FakeJobs(),
          httpClient: server.client,
          clock: () => now,
          texts: () => german,
        ),
        BackgroundOutcome.synced,
      );
    }

    List<String> said() => [for (final n in notifier.visible.values) n.body];

    test('a decision reaches who asked, once, and opens the rewards', () async {
      final request = server.addRedemption(ada, reward);
      await run();
      expect(said(), isEmpty);
      server.decideRedemption(request, fulfill: true, by: ben);
      await run();
      expect(said(), ['Deine Prämie wurde freigegeben.']);
      final notice = notifier.visible.values.single;
      expect(notice.title, 'Belohnungen');
      expect((notice.completable, notice.postponable), (false, false));
      expect(
        reminderDestination(ReminderPayload.decode(notice.payload)!),
        '/more/rewards',
      );
      notifier.visible.clear();
      await run();
      expect(said(), isEmpty);
    });

    test('what the person decided on themselves is no news', () async {
      signIn(role: 'admin');
      final request = server.addRedemption(ada, reward);
      await run();
      server.decideRedemption(request, fulfill: true, by: ada);
      await run();
      expect(said(), isEmpty);
    });

    test('a request for money that is decided too', () async {
      server.openMoneyAccount(ada);
      final request = server.addMoneyRequest(ada, 'deposit', 500);
      await run();
      server.decideMoneyRequest(request, fulfill: false, by: ben);
      await run();
      expect(said(), ['Deine Einzahlung wurde abgelehnt.']);
    });

    test('who decides hears that others wait, not of the own request; once '
        'all are decided the notification goes', () async {
      signIn(role: 'admin');
      await run();
      server.addRedemption(ada, reward);
      await run();
      expect(said(), isEmpty);
      final first = server.addRedemption(ben, reward);
      await run();
      expect(said(), ['Eine Anfrage wartet auf deine Entscheidung.']);
      expect(
        reminderDestination(
          ReminderPayload.decode(notifier.visible.values.single.payload)!,
        ),
        '/more/rewards?tab=requests',
      );
      final second = server.addRedemption(ben, reward);
      await run();
      expect(said(), ['2 Anfragen warten auf deine Entscheidung.']);
      server
        ..decideRedemption(first, fulfill: true, by: ben)
        ..decideRedemption(second, fulfill: true, by: ben);
      await run();
      expect(said(), isEmpty);
    });

    test('a member is told of no request of others', () async {
      await run();
      server.addRedemption(ben, reward);
      await run();
      expect(said(), isEmpty);
    });

    test('the running app passes on whose account it is and whether it '
        'decides', () async {
      signIn(role: 'admin');
      final c = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          sessionStoreProvider.overrideWithValue(store),
          reminderNotifierProvider.overrideWithValue(notifier),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
        ],
      );
      addTearDown(c.dispose);
      await c.read(authProvider.future);
      final service = c.read(reminderServiceProvider);
      expect((service.me, service.name, service.decides), (ada, 'Ada', true));
    });

    test('with the reminders off nothing is said, and nothing afterwards of '
        'what came meanwhile', () async {
      final request = server.addRedemption(ada, reward);
      await run();
      await store.setRemindersEnabled(false);
      server.decideRedemption(request, fulfill: true, by: ben);
      await run();
      expect(said(), isEmpty);
      await store.setRemindersEnabled(true);
      await run();
      expect(said(), isEmpty);
    });
  });
}
