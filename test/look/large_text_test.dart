import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/large_text.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/main.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Larger text, the account's own choice.
void main() {
  setUpAll(initializeDateFormatting);

  test('text grows by a quarter, titles keep their size, and no size '
      'overtakes a larger one', () {
    const larger = LargerText(TextScaler.noScaling);
    expect(larger.scale(16), 20);
    expect(larger.scale(12), 15);
    expect(larger.scale(28), 28);
    expect(larger.scale(57), 57);
    for (var size = 8.0; size < 60; size += 0.5) {
      expect(larger.scale(size), lessThanOrEqualTo(larger.scale(size + 0.5)));
      expect(larger.scale(size), greaterThanOrEqualTo(size));
    }
  });

  test('it comes on top of the size the device has set', () {
    const larger = LargerText(TextScaler.linear(1.2));
    expect(larger.scale(16), closeTo(24, 0.001));
    expect(larger.scale(40), closeTo(48, 0.001));
    expect(larger, const LargerText(TextScaler.linear(1.2)));
    expect(larger, isNot(const LargerText(TextScaler.noScaling)));
  });

  testWidgets('applies to everything below where it is on', (tester) async {
    late double size;
    Widget app({required bool on}) => MaterialApp(
      builder: (context, child) => LargeTextScope(on: on, child: child!),
      home: Builder(
        builder: (context) {
          size = MediaQuery.textScalerOf(context).scale(16);
          return const SizedBox();
        },
      ),
    );
    await tester.pumpWidget(app(on: false));
    expect(size, 16);
    await tester.pumpWidget(app(on: true));
    expect(size, 20);
  });

  testWidgets('the app itself wears it, beside the formats of the household', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.writeMeta(largeTextKey, '1');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          sessionStoreProvider.overrideWithValue(MemorySessionStore()),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          httpClientFactoryProvider.overrideWithValue(
            () => FakeServer().client,
          ),
        ],
        child: const YuvomiApp(),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final page = tester.element(find.byType(Scaffold).first);
    expect(MediaQuery.textScalerOf(page).scale(16), 20);
    expect(MediaQuery.alwaysUse24HourFormatOf(page), isTrue);

    await db.writeMeta(largeTextKey, '0');
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(MediaQuery.textScalerOf(page).scale(16), 16);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  group('the sync', () {
    late FakeServer server;
    late AppDatabase db;
    late SyncEngine engine;

    setUp(() {
      server = FakeServer();
      db = AppDatabase(NativeDatabase.memory());
      engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
      )..readableModules = const {'tasks'};
    });

    test('follows the account, and signing out takes it back', () async {
      final c = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      addTearDown(() async {
        c.dispose();
        await db.close();
      });
      final seen = <bool?>[];
      c.listen(largeTextProvider, (_, next) {
        if (next.hasValue) seen.add(next.value);
      });
      Future<void> rest() =>
          Future<void>.delayed(const Duration(milliseconds: 50));

      server.largeText = true;
      await engine.run();
      await rest();
      expect(seen.last, isTrue);

      server.largeText = false;
      await engine.run(fresh: true);
      await rest();
      expect(seen.last, isFalse);

      server.largeText = true;
      await engine.run(fresh: true);
      await rest();
      await db.wipe();
      await rest();
      expect(seen.last, isNull);
    });

    test('a server that does not name it has no such choice', () async {
      addTearDown(db.close);
      await db.writeMeta(largeTextKey, '1');
      server.version = '2.95.0';
      await engine.run(fresh: true);
      expect(await db.readMeta(largeTextKey), '');
    });
  });
}
