import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/cycle.dart' show cycleShownKey;
import 'package:yuvomi_mobile/core/health/health_privacy.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/share/file_out.dart';
import 'package:yuvomi_mobile/core/share/page_out.dart';
import 'package:yuvomi_mobile/features/health/health_export_screen.dart';
import 'package:yuvomi_mobile/features/more/own_health_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

Session _session(
  FakeServer server,
  String access, {
  Map<String, String> capabilities = const {},
}) => Session(
  server: Uri.parse('https://yuvomi.test'),
  credential: server.credential,
  account: Account(
    user: const SessionUser(
      id: 2,
      username: 'ben',
      displayName: 'Ben',
      avatarColor: '#34C759',
    ),
    modules: {'health': access},
    capabilities: capabilities,
  ),
);

class _Out implements FileOut {
  final shared = <(String, String)>[];

  @override
  Future<OutOutcome> shareFile(
    String fileName,
    List<int> bytes,
    String mime,
  ) async {
    shared.add((fileName, mime));
    return OutOutcome.done;
  }
}

/// The own health settings and the export, as the web app's sheet
/// "Gesundheit" and its dialog "Export (CSV)" have them.
void main() {
  setUpAll(() => initializeDateFormatting('de'));

  test('the names the server gives an export', () {
    expect(
      healthExportName('vitals', '2026-09-15', '2026-12-13'),
      'health-vitals-2026-09-15_2026-12-13.csv',
    );
    expect(
      healthExportName('meds-logs', null, '2026-12-13'),
      'health-meds-logs.csv',
    );
    expect(healthExportName('cycle', null, null), 'health-cycle.csv');
    final settings = const HealthOwnSettings().withPreferences({
      'health_cycle_enabled': false,
      'health_cycle_enabled_user': true,
      'health_cycle_effective': false,
    });
    expect(settings.cycleHousehold, isFalse);
    expect(settings.cycleOwn, isTrue);
    expect(settings.cycleShown, isFalse);
    expect(settings.notifyCaregivers, isFalse);
    expect(settings.visibilityOf('vital:bp'), 'private');
  });

  group('own health settings and export', () {
    late FakeServer server;
    late AppDatabase db;
    late _Out out;

    setUp(() {
      server = FakeServer()
        ..userId = 2
        ..clock = (() => DateTime.utc(2026, 12, 13, 9));
      server.healthVitals.addAll([
        {'id': 1, 'user_id': 2, 'type': 'bp', 'visibility': 'private'},
        {'id': 2, 'user_id': 2, 'type': 'bp', 'visibility': 'private'},
        {'id': 3, 'user_id': 2, 'type': 'weight', 'visibility': 'private'},
        {'id': 4, 'user_id': 1, 'type': 'bp', 'visibility': 'private'},
      ]);
      server.nutritionEntries.add({
        'id': 1,
        'user_id': 2,
        'title': 'Brot',
        'consumed_at': '2026-12-13T08:00',
        'visibility': 'private',
      });
      server.healthVisibilityDefaults['labs'] = 'family';
      db = AppDatabase(NativeDatabase.memory());
      out = _Out();
    });

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();
    }

    Future<void> show(
      WidgetTester tester, {
      String access = 'write',
      Map<String, String> capabilities = const {},
      Widget page = const OwnHealthScreen(),
    }) async {
      tester.view
        ..physicalSize = const Size(800, 3200)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        routes: [GoRoute(path: '/', builder: (context, state) => page)],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(
                _session(server, access, capabilities: capabilities),
              ),
            ),
            databaseProvider.overrideWithValue(db),
            httpClientFactoryProvider.overrideWithValue(() => server.client),
            reminderNotifierProvider.overrideWithValue(FakeNotifier()),
            backgroundJobsProvider.overrideWithValue(FakeJobs()),
            fileOutProvider.overrideWithValue(out),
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
      await settle(tester);
    }

    Finder inside(String key, Finder matching) =>
        find.descendant(of: find.byKey(ValueKey(key)), matching: matching);

    Future<void> choose(WidgetTester tester, String scope, String label) async {
      await tester.tap(
        inside('own health $scope', find.byType(DropdownButton<String>)),
      );
      await settle(tester);
      await tester.tap(find.text(label).last);
      await settle(tester);
    }

    testWidgets('a default is saved and the entries there follow on asking', (
      tester,
    ) async {
      await show(tester);
      expect(find.text('Zyklus anzeigen'), findsOneWidget);
      expect(find.text('Betreuende Personen benachrichtigen'), findsOneWidget);
      expect(find.text('Standard-Sichtbarkeit'), findsOneWidget);
      // Nine measurements and six other parts.
      expect(find.byType(DropdownButton<String>), findsNWidgets(15));
      expect(inside('own health labs', find.text('Familie')), findsOneWidget);
      expect(
        inside('own health vital:bp', find.text('Privat')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('own health apply')), findsNothing);

      await choose(tester, 'vital:bp', 'Familie');
      expect(
        server.visibilityBodies.single,
        'PUT {"defaults":{"vital:bp":"family"}}',
      );
      expect(server.healthVisibilityDefaults['vital:bp'], 'family');
      expect(
        find.text(
          'Gespeichert. Sollen die vorhandenen Einträge unter Blutdruck auch '
          'umgestellt werden?',
        ),
        findsOneWidget,
      );
      // Right below the row just changed, not at the end of the page.
      final question = tester.getTopLeft(
        find.byKey(const ValueKey('own health apply')),
      );
      expect(
        question.dy,
        greaterThan(
          tester
              .getTopLeft(find.byKey(const ValueKey('own health vital:bp')))
              .dy,
        ),
      );
      expect(
        question.dy,
        lessThan(
          tester
              .getTopLeft(
                find.byKey(const ValueKey('own health vital:glucose')),
              )
              .dy,
        ),
      );
      await tester.tap(find.text('Bestehende Einträge mitziehen'));
      await settle(tester);
      expect(
        server.visibilityBodies.last,
        'PATCH {"scope":"vital:bp","visibility":"family"}',
      );
      expect(find.text('2 Einträge umgestellt.'), findsOneWidget);
      expect(find.byKey(const ValueKey('own health apply')), findsNothing);
      expect(server.healthVitals.map((row) => row['visibility']), [
        'family',
        'family',
        'private',
        'private',
      ]);

      // Nutrition writes its own word for the household.
      await choose(tester, 'nutrition', 'Familie');
      await tester.tap(find.text('Bestehende Einträge mitziehen'));
      await settle(tester);
      expect(find.text('Ein Eintrag umgestellt.'), findsOneWidget);
      expect(server.nutritionEntries.single['visibility'], 'all');

      // Back to private: no row kept, and a new question.
      await choose(tester, 'labs', 'Privat');
      expect(server.healthVisibilityDefaults.containsKey('labs'), isFalse);
      expect(find.textContaining('Einträge unter Laborwerte'), findsOneWidget);
    });

    testWidgets('the cycle switch follows at once; the household may stop it', (
      tester,
    ) async {
      await show(tester);
      expect(
        find.text(
          'Zykluslänge, Verhütung, Erinnerungen und Schwangerschafts-Modus '
          'stellst du auf der Zyklusseite ein.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('own health cycle')));
      await settle(tester);
      expect(server.cycleOwn, isFalse);
      expect(server.cycleShown, isFalse);
      expect(await db.readMeta(cycleShownKey), '0');
      expect(find.text('Zyklus-Ansicht gespeichert.'), findsOneWidget);
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('own health cycle')),
            )
            .value,
        isFalse,
      );

      await tester.tap(find.byKey(const ValueKey('own health notify')));
      await settle(tester);
      expect(server.notifyCaregivers, isTrue);
      expect(
        find.text('Benachrichtigungs-Einstellung gespeichert.'),
        findsOneWidget,
      );
    });

    testWidgets('with the household\'s cycle off the switch says why', (
      tester,
    ) async {
      server
        ..cycleHousehold = false
        ..cycleShown = false;
      await show(tester);
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('own health cycle')),
            )
            .onChanged,
        isNull,
      );
      expect(
        find.textContaining('für den ganzen Haushalt abgeschaltet'),
        findsOneWidget,
      );
      expect(
        find.textContaining('stellst du auf der Zyklusseite ein'),
        findsNothing,
      );
    });

    testWidgets('read only: the defaults stand, the switches still go', (
      tester,
    ) async {
      server.areaAccess['health'] = 'read';
      await show(tester, access: 'read');
      expect(
        tester
            .widget<DropdownButton<String>>(
              inside(
                'own health vital:bp',
                find.byType(DropdownButton<String>),
              ),
            )
            .onChanged,
        isNull,
      );
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('own health notify')),
            )
            .onChanged,
        isNotNull,
      );
    });

    testWidgets('a refused default stays as it was saved', (tester) async {
      await show(tester);
      // Taken away since the account was read.
      server.areaAccess['health'] = 'read';
      await choose(tester, 'vital:weight', 'Familie');
      expect(
        inside('own health vital:weight', find.text('Privat')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('own health apply')), findsNothing);
      expect(
        server.healthVisibilityDefaults.containsKey('vital:weight'),
        isFalse,
      );
    });

    testWidgets('fasting only for who may fast', (tester) async {
      server.fastingAllowed = false;
      await show(tester, capabilities: const {'health_use_fasting': 'none'});
      expect(find.byKey(const ValueKey('own health fasting')), findsNothing);
      expect(find.byType(DropdownButton<String>), findsNWidgets(14));
    });

    testWidgets('without a connection the page says so and tries again', (
      tester,
    ) async {
      server.offline = true;
      await show(tester);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('Standard-Sichtbarkeit'), findsOneWidget);
    });

    testWidgets('the export shares a part of the person for the period', (
      tester,
    ) async {
      await show(
        tester,
        page: HealthExportScreen(
          args: HealthExportArgs(person: 1, today: DateTime(2026, 12, 13, 9)),
        ),
      );
      expect(find.text('15.09.2026'), findsOneWidget);
      expect(find.text('13.12.2026'), findsOneWidget);
      for (final label in [
        'Vitalwerte',
        'Aktivitäten',
        'Laborwerte',
        'Einnahmeprotokoll',
        'Nährwerte',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      await tester.tap(find.text('Vitalwerte'));
      await settle(tester);
      expect(
        server.healthExports.single,
        'vitals ${jsonEncode({'user_id': '1', 'from': '2026-09-15', 'to': '2026-12-13'})}',
      );
      expect(out.shared.single, (
        'health-vitals-2026-09-15_2026-12-13.csv',
        'text/csv',
      ));

      // Without the start: everything up to the end.
      await tester.tap(find.byKey(const ValueKey('health export clear from')));
      await settle(tester);
      expect(find.text('Kein Datum'), findsOneWidget);
      await tester.tap(find.text('Einnahmeprotokoll'));
      await settle(tester);
      expect(
        server.healthExports.last,
        'meds-logs ${jsonEncode({'user_id': '1', 'to': '2026-12-13'})}',
      );
      expect(out.shared.last.$1, 'health-meds-logs.csv');

      server.offline = true;
      await tester.tap(find.text('Nährwerte'));
      await settle(tester);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(out.shared, hasLength(2));
    });
  });
}
