import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/bar_order.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/availability/availability.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/area_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/widgets/icon_tile.dart';
import 'package:yuvomi_mobile/core/widgets/row_group.dart';
import 'package:yuvomi_mobile/core/widgets/sync_status.dart';
import 'package:yuvomi_mobile/features/more/more_screen.dart';
import 'package:yuvomi_mobile/features/today/availability_dialog.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// "More" as the web app's sheet: the search, then the areas by section,
/// the account after them.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  late FakeServer server;
  late AppDatabase db;

  setUp(() {
    server = FakeServer();
    db = AppDatabase(NativeDatabase.memory());
  });

  Future<void> show(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(800, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (context, state) => const MoreScreen()),
        GoRoute(
          path: '/search',
          builder: (context, state) =>
              const Scaffold(body: Text('Seite der Suche')),
        ),
        GoRoute(
          path: '/shopping',
          builder: (context, state) =>
              const Scaffold(body: Text('Seite der Küche')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            MemorySessionStore(
              Session(
                server: Uri.parse('https://yuvomi.test'),
                credential: server.credential,
                account: const Account(
                  user: SessionUser(
                    id: 2,
                    username: 'ben',
                    displayName: 'Ben',
                    avatarColor: '#34C759',
                  ),
                  modules: {
                    // In the bar, as long as nothing else is chosen.
                    'calendar': 'write',
                    'tasks': 'write',
                    'shopping': 'write',
                    'notes': 'write',
                    'schedule': 'write',
                    'documents': 'write',
                    'inventory': 'write',
                    'contacts': 'write',
                    'budget': 'write',
                  },
                ),
                disabledModules: const {'birthdays'},
              ),
            ),
          ),
          databaseProvider.overrideWithValue(db),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
        ],
        child: MaterialApp.router(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    });
    await tester.pumpAndSettle();
  }

  testWidgets('the areas come first, by section; a section of one entry '
      'has no name', (tester) async {
    await show(tester);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;

    expect(find.text('Planen'), findsOneWidget);
    expect(find.text('Haushalt'), findsOneWidget);
    // Contacts and the budget stand alone in their sections.
    expect(find.text('Menschen'), findsNothing);
    expect(find.text('Finanzen'), findsNothing);
    expect(find.text('Kontakte'), findsOneWidget);
    expect(find.text('Budget'), findsOneWidget);

    expect(top('Suchen'), lessThan(top('Notizen')));
    expect(top('Notizen'), lessThan(top('Dokumente')));
    expect(top('Dokumente'), lessThan(top('Kontakte')));
    expect(top('Kontakte'), lessThan(top('Budget')));
    expect(top('Budget'), lessThan(top('Eigene Einstellungen')));

    // The sync stands in the header now, the reminders in the own settings.
    expect(find.byType(SyncStatusButton), findsOneWidget);
    expect(find.text('Jetzt abgleichen'), findsNothing);
    expect(find.text('Erinnerungen an diesem Gerät'), findsNothing);
  });

  testWidgets('each area wears the colour of its kind on a tile, what '
      'belongs to the account a quiet one', (tester) async {
    await show(tester);
    IconTile tile(String text) => tester.widget<IconTile>(
      find.descendant(
        of: find.ancestor(of: find.text(text), matching: find.byType(ListTile)),
        matching: find.byType(IconTile),
      ),
    );

    expect(tile('Notizen').color, AreaKind.records.light);
    expect(tile('Schichtplan').color, AreaKind.time.light);
    expect(tile('Kontakte').color, AreaKind.people.light);
    expect(tile('Budget').color, AreaKind.money.light);
    expect(tile('Eigene Einstellungen').color, isNull);
    expect(tile('Verwaltung').color, isNull);
  });

  testWidgets('the rows of a group lie on one surface, a line between each '
      'two', (tester) async {
    await show(tester);
    final group = find.ancestor(
      of: find.text('Notizen'),
      matching: find.byType(RowGroup),
    );
    expect(group, findsOneWidget);
    expect(
      find.descendant(of: group, matching: find.text('Schichtplan')),
      findsOneWidget,
    );
    final rows = find.descendant(of: group, matching: find.byType(ListTile));
    expect(
      find.descendant(of: group, matching: find.byType(Divider)),
      findsNWidgets(rows.evaluate().length - 1),
    );
    // One row alone has no line.
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('Budget'),
          matching: find.byType(RowGroup),
        ),
        matching: find.byType(Divider),
      ),
      findsNothing,
    );
  });

  testWidgets('large type on a narrow phone breaks no row', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await show(tester);
    tester.view.physicalSize = const Size(360, 6000);
    await tester.pumpAndSettle();

    expect(find.text('Notizen'), findsOneWidget);
    expect(find.text('Eigene Einstellungen'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what stands in the bar is not on "More"; the calendar, the '
      'tasks and the kitchen are, where they are not in the bar', (
    tester,
  ) async {
    await db.writeMeta(barOrderKey, '["notes","contacts","budget"]');
    await show(tester);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;

    for (final gone in ['Notizen', 'Kontakte', 'Budget']) {
      expect(find.text(gone), findsNothing);
    }
    expect(find.text('Planen'), findsOneWidget);
    expect(top('Kalender'), lessThan(top('Aufgaben')));
    expect(top('Aufgaben'), lessThan(top('Schichtplan')));
    // The kitchen as one entry, with its parts.
    expect(find.text('Küche'), findsOneWidget);
    expect(find.text('Einkauf'), findsOneWidget);
    expect(top('Schichtplan'), lessThan(top('Küche')));
    expect(top('Küche'), lessThan(top('Dokumente')));

    await tester.tap(find.text('Küche'));
    await tester.pumpAndSettle();
    expect(find.text('Seite der Küche'), findsOneWidget);
  });

  testWidgets('the field opens the search', (tester) async {
    await show(tester);
    await tester.tap(find.text('Suchen'));
    await tester.pumpAndSettle();
    expect(find.text('Seite der Suche'), findsOneWidget);
  });

  testWidgets('what the server refused stands above the areas', (tester) async {
    await db
        .into(db.syncIssues)
        .insert(
          SyncIssuesCompanion.insert(
            entity: 'task',
            op: 'update',
            subject: 'Steuern abgeben',
            reason: const Value('403'),
          ),
        );
    await show(tester);
    expect(find.textContaining('Steuern abgeben'), findsOneWidget);
    final issue = tester.getTopLeft(find.textContaining('Steuern abgeben')).dy;
    expect(tester.getTopLeft(find.text('Suchen')).dy, lessThan(issue));
    expect(issue, lessThan(tester.getTopLeft(find.text('Notizen')).dy));
  });

  group('the own availability', () {
    final row = find.byKey(const ValueKey('more availability'));

    /// What the server keeps, and what the device has read of it.
    Future<void> statuses(WidgetTester tester, void Function() set) async {
      server.availabilityRoute = true;
      set();
      await tester.runAsync(() async {
        await AreaStore(db).replace(
          availabilityArea,
          server.availability.values.toList(),
          idOf: (row) => '${row['user_id']}',
        );
        await db.writeMeta(
          AreaStore.readAtKey(availabilityArea),
          DateTime.now().toIso8601String(),
        );
      });
    }

    testWidgets('the account names the own status and opens the dialog', (
      tester,
    ) async {
      await statuses(tester, () {
        server.setAvailability(
          2,
          'busy',
          note: 'Im Meeting',
          until: DateTime.now().add(const Duration(hours: 1)),
        );
      });
      await show(tester);

      expect(row, findsOne);
      expect(
        find.descendant(
          of: row,
          matching: find.textContaining('Beschäftigt: Im Meeting · bis '),
        ),
        findsOne,
      );

      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(AvailabilityDialog), findsOne);
      expect(find.text('Status löschen'), findsOne);
    });

    testWidgets('without one it says so', (tester) async {
      await statuses(tester, () {});
      await show(tester);

      expect(
        find.descendant(of: row, matching: find.text('Kein Status gesetzt')),
        findsOne,
      );
    });

    testWidgets('a server before v2.98.0 has no such row', (tester) async {
      await show(tester);

      expect(find.text('Angemeldete Geräte'), findsOne);
      expect(row, findsNothing);
    });
  });
}
