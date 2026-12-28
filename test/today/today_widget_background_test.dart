import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/features/today/today_widget.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';
import 'today_widget_test.dart' show RecordingSink;

/// After a run without the app the widget shows what that run left on the
/// device.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late MemorySessionStore store;
  late RecordingSink sink;
  late DateTime now;

  final german = lookupAppLocalizations(const Locale('de'));

  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime.utc(2026, 11, 26, 12);
    server = FakeServer()..clock = () => now;
    db = AppDatabase(NativeDatabase.memory());
    sink = RecordingSink();
    store = MemorySessionStore(
      Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        account: const Account(
          user: SessionUser(
            id: 1,
            username: 'ada',
            displayName: 'Ada',
            avatarColor: '#FF2D55',
          ),
          modules: {'shopping': 'write', 'tasks': 'write'},
        ),
      ),
    );
  });

  tearDown(() => db.close());

  Future<BackgroundOutcome> run() async {
    final outcome = await runBackgroundSync(
      store: store,
      db: db,
      notifier: FakeNotifier(),
      jobs: FakeJobs(),
      httpClient: server.client,
      clock: () => now,
      texts: () => german,
    );
    await todayWidgetAfterBackground(
      outcome: outcome,
      store: store,
      db: db,
      sink: sink,
      clock: () => now,
      texts: () => german,
    );
    return outcome;
  }

  test(
    'a task created elsewhere for today is in the widget after the run',
    () async {
      final id = server.addTask('Müll rausbringen');
      server.tasks[id]!['due_date'] = '2026-11-26';
      expect(await run(), BackgroundOutcome.synced);
      expect(sink.shown.single!.today.day, '2026-11-26');
      expect(sink.shown.single!.today.lines, ['• Müll rausbringen']);
    },
  );

  test('without a connection the widget is still put down: the day may '
      'have turned', () async {
    final id = server.addTask('Müll rausbringen');
    server.tasks[id]!['due_date'] = '2026-11-26';
    await run();
    now = now.add(const Duration(days: 1));
    server.offline = true;
    expect(await run(), BackgroundOutcome.unreachable);
    final last = sink.shown.last!;
    expect(last.today.day, '2026-11-27');
    // Open since yesterday: overdue, and still there.
    expect(last.today.lines, ['• Müll rausbringen']);
  });

  test('a sign-in the server ended leaves the widget without anything of '
      'the household', () async {
    server.credential = 'another';
    expect(await run(), BackgroundOutcome.sessionEnded);
    expect(sink.shown, [null]);
  });

  test(
    'with nobody signed in the widget shows nothing of the household',
    () async {
      await store.clear();
      expect(await run(), BackgroundOutcome.signedOut);
      expect(sink.shown, [null]);
    },
  );
}
