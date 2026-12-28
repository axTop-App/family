import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/sync/background_sync.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/today/day_notes.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// What a run without the app keeps up to date besides lists, tasks and
/// reminders: a person who opens the app without a connection finds the
/// appointments and the notes of the day as that run left them.
void main() {
  late FakeServer server;
  late AppDatabase db;
  late MemorySessionStore store;
  late DateTime now;

  DateTime clock() => now;
  final german = lookupAppLocalizations(const Locale('de'));

  Session session(Map<String, String> modules) => Session(
    server: Uri.parse('https://yuvomi.test'),
    credential: server.credential,
    account: Account(
      user: const SessionUser(
        id: 1,
        username: 'ada',
        displayName: 'Ada',
        avatarColor: '#FF2D55',
      ),
      modules: modules,
    ),
  );

  setUpAll(initializeDateFormatting);

  setUp(() {
    now = DateTime.utc(2026, 11, 25, 12);
    server = FakeServer()..clock = clock;
    db = AppDatabase(NativeDatabase.memory());
    store = MemorySessionStore(
      session(const {
        'shopping': 'write',
        'tasks': 'write',
        'calendar': 'read',
      }),
    );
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

  test('reads the appointments and the notes of the day', () async {
    server
      ..addEvent('Zahnarzt', '2026-11-25T11:00')
      ..addWastePickup('2026-11-26', 'Gelbe Tonne');
    expect(await runInBackground(), BackgroundOutcome.synced);
    expect((await db.select(db.calendarEvents).get()).single.title, 'Zahnarzt');

    // Six hours later somebody has entered another appointment.
    now = now.add(const Duration(hours: 6));
    server.addEvent('Elternabend', '2026-11-26T19:00');
    expect(await runInBackground(), BackgroundOutcome.synced);

    expect([
      for (final e in await db.select(db.calendarEvents).get()) e.title,
    ], unorderedEquals(['Zahnarzt', 'Elternabend']));
    final notes = DayNotes.decode(await db.readMeta(dayNotesKey));
    expect(
      [for (final p in notes.pickups) (p.day, p.name)],
      [('2026-11-26', 'Gelbe Tonne')],
    );
  });

  test('does not ask for appointments the account may not read', () async {
    store.session = session(const {'shopping': 'write', 'tasks': 'write'});
    server.addEvent('Zahnarzt', '2026-11-25T11:00');

    expect(await runInBackground(), BackgroundOutcome.synced);

    expect(server.requests.where((r) => r.contains('/calendar')), isEmpty);
    expect(await db.select(db.calendarEvents).get(), isEmpty);
  });

  test('without a connection it leaves what it read before', () async {
    server.addEvent('Zahnarzt', '2026-11-25T11:00');
    await runInBackground();

    now = now.add(const Duration(hours: 6));
    server.offline = true;
    expect(await runInBackground(), BackgroundOutcome.unreachable);

    expect((await db.select(db.calendarEvents).get()).single.title, 'Zahnarzt');
  });
}
