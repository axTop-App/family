import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/prevention.dart';
import 'package:yuvomi_mobile/core/health/prevention_types.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/health/health_screen.dart';
import 'package:yuvomi_mobile/features/health/prevention_form_screen.dart';
import 'package:yuvomi_mobile/features/health/prevention_pane.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

Session _session(FakeServer server, String access) => Session(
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
  ),
);

Map<String, dynamic> _type(int id, String name, int? months) => {
  'id': id,
  'name': name,
  'kind': 'vaccination',
  'default_interval_months': months,
  'icon': 'syringe',
  'sort_order': 0,
};

Map<String, dynamic> _record(
  int id,
  String givenOn, {
  int? type,
  String? name,
  int user = 2,
  String visibility = 'private',
  int? dose,
  String? provider,
  String? batch,
  String? note,
}) => {
  'id': id,
  'user_id': user,
  'type_id': type,
  'name': name,
  'given_on': givenOn,
  'dose_number': dose,
  'batch': batch,
  'provider': provider,
  'note': note,
  'interval_months': null,
  'next_due_on': null,
  'reminder_offset_days': null,
  'visibility': visibility,
  'created_by': user,
};

/// Vaccinations and check-ups in the health area, as the web app's tab
/// "Vorsorge" has them.
void main() {
  final l = AppLocalizationsDe();

  group('prevention', () {
    test('entries group by kind, the latest first; due by days', () {
      const types = {1: PreventionType(id: 1, name: 'Tetanus', kind: 'x')};
      final records = [
        PreventionRecord.of(_record(1, '2017-01-10', type: 1))!,
        PreventionRecord.of(_record(4, '2025-11-02', name: 'Hautscreening'))!,
        PreventionRecord.of(_record(6, '2024-03-01', type: 1))!,
        PreventionRecord.of(_record(7, '2026-01-01', type: 9, name: 'Alt'))!,
      ];
      final groups = preventionGroups(records, types);
      expect(
        [for (final g in groups) g.title],
        ['Alt', 'Hautscreening', 'Tetanus'],
      );
      expect([for (final r in groups.last.records) r.id], [6, 1]);
      final due = preventionDueOrder([
        for (final (name, left) in [('Tetanus', 28), ('Grippe', -73)])
          PreventionDue(typeName: name, dueOn: '2027-01-10', daysLeft: left),
      ]);
      expect([for (final d in due) d.typeName], ['Grippe', 'Tetanus']);
      expect(preventionDueText(l, -73), 'Seit 73 Tagen überfällig');
      expect(preventionDueText(l, -1), 'Seit 1 Tag überfällig');
      expect(preventionDueText(l, 0), 'Heute fällig');
      expect(preventionDueText(l, 7), 'Fällig in 7 Tagen');
    });

    test('a new entry leaves out what is empty, a changed one clears it', () {
      const draft = PreventionDraft(
        name: ' Hautscreening ',
        givenOn: '2026-12-13',
        provider: ' ',
        note: 'Alles gut',
      );
      expect(draft.body(existing: false, forUser: 5), {
        'type_id': null,
        'name': 'Hautscreening',
        'given_on': '2026-12-13',
        'next_due_on': null,
        'note': 'Alles gut',
        'user_id': 5,
      });
      const typed = PreventionDraft(
        typeId: 1,
        name: 'Hautscreening',
        givenOn: '2026-12-13',
        doseNumber: 2,
        visibility: 'family',
      );
      expect(typed.body(existing: true, forUser: 5), {
        'type_id': 1,
        'given_on': '2026-12-13',
        'next_due_on': null,
        'dose_number': 2,
        'provider': null,
        'batch': null,
        'note': null,
        'interval_months': null,
        'reminder_offset_days': null,
        'visibility': 'family',
      });
    });

    testWidgets('the health page has the part only where it is given', (
      tester,
    ) async {
      Future<void> show(Widget? prevention) => tester.pumpWidget(
        MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: HealthView(
              medications: const [],
              vitals: const [],
              now: DateTime(2026, 12, 13, 9),
              userId: 2,
              access: 'write',
              prevention: prevention,
            ),
          ),
        ),
      );
      await show(null);
      expect(find.text('Vorsorge'), findsNothing);
      await show(const Text('Teil Vorsorge'));
      await tester.tap(find.text('Vorsorge'));
      await tester.pumpAndSettle();
      expect(find.text('Teil Vorsorge'), findsOneWidget);
    });
  });

  group('prevention pane', () {
    late FakeServer server;
    late AppDatabase db;

    setUp(() {
      server = FakeServer()
        ..userId = 2
        ..clock = (() => DateTime.utc(2026, 12, 13, 12));
      server.preventionTypes.addAll([
        _type(1, 'Tetanus', 120),
        _type(2, 'Zahnarzt-Kontrolle', 6),
        _type(4, 'Grippe', 12),
      ]);
      server.preventionRecords.addAll([
        _record(
          1,
          '2017-01-10',
          type: 1,
          dose: 3,
          provider: 'Dr. Weiß',
          batch: 'AB123',
        ),
        _record(2, '2026-06-20', type: 2),
        _record(4, '2025-11-02', name: 'Hautscreening'),
        _record(5, '2025-10-01', type: 4, visibility: 'family'),
        _record(8, '2026-02-01', type: 4, user: 1),
        _record(9, '2025-05-05', type: 1, user: 1, visibility: 'family'),
      ]);
      db = AppDatabase(NativeDatabase.memory());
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
      Set<int> cared = const {},
    }) async {
      tester.view
        ..physicalSize = const Size(800, 3000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: ListView(
                children: [
                  PreventionPane(
                    userId: 2,
                    access: access,
                    today: DateTime(2026, 12, 13),
                    cared: cared,
                    names: const {1: 'Ada', 2: 'Ben'},
                  ),
                ],
              ),
            ),
          ),
          GoRoute(
            path: '/more/health/prevention/new',
            builder: (context, state) => PreventionFormScreen(
              args: state.extra! as PreventionFormArgs,
              today: DateTime(2026, 12, 13),
            ),
          ),
          GoRoute(
            path: '/more/health/prevention/edit',
            builder: (context, state) =>
                PreventionFormScreen(args: state.extra! as PreventionFormArgs),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(
              MemorySessionStore(_session(server, access)),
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
      await settle(tester);
    }

    Finder inside(String key, Finder matching) =>
        find.descendant(of: find.byKey(ValueKey(key)), matching: matching);

    testWidgets('what is due comes first, then the entries by kind', (
      tester,
    ) async {
      await show(tester);
      expect(find.text('Fällig / überfällig'), findsOneWidget);
      expect(
        inside('prevention due 4', find.text('Seit 73 Tagen überfällig')),
        findsOneWidget,
      );
      expect(
        inside('prevention due 2', find.text('Fällig in 7 Tagen')),
        findsOneWidget,
      );
      expect(inside('prevention due 2', find.text('20.12.')), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('prevention due 4'))).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const ValueKey('prevention due 2'))).dy,
        ),
      );
      expect(
        inside('prevention record 1', find.text('Dosis 3 · Dr. Weiß · AB123')),
        findsOneWidget,
      );
      expect(inside('prevention record 1', find.text('10.01.2017')), findsOne);
      expect(find.text('Hautscreening'), findsOneWidget);
      // Ada's entries are not on Ben's page.
      expect(find.byKey(const ValueKey('prevention record 8')), findsNothing);
    });

    testWidgets('an entry with a free name is filed', (tester) async {
      await show(tester);
      server.preventionRecords.clear();
      await tester.tap(find.byKey(const ValueKey('prevention add')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('prevention save')));
      await settle(tester);
      expect(find.text('Dieses Feld ist erforderlich.'), findsOneWidget);
      expect(server.preventionBodies, isEmpty);

      await tester.enterText(
        find.byKey(const ValueKey('prevention name')),
        'Hautscreening',
      );
      await tester.enterText(
        find.byKey(const ValueKey('prevention provider')),
        'Praxis Lind',
      );
      await tester.tap(find.byKey(const ValueKey('prevention save')));
      await settle(tester);
      expect(server.preventionBodies, hasLength(1));
      expect(jsonDecode(server.preventionBodies.single.substring(5)), {
        'type_id': null,
        'name': 'Hautscreening',
        'given_on': '2026-12-13',
        'next_due_on': null,
        'provider': 'Praxis Lind',
      });
      expect(find.text('Eintrag gespeichert.'), findsOneWidget);
      expect(find.text('Hautscreening'), findsOneWidget);
      expect(find.text('Praxis Lind'), findsOneWidget);
    });

    testWidgets('a changed entry clears what was emptied; delete asks', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('prevention record 1')));
      await settle(tester);
      expect(find.text('Vorsorge bearbeiten'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('prevention batch')),
        '',
      );
      await tester.enterText(
        find.byKey(const ValueKey('prevention dose')),
        '4',
      );
      await tester.tap(find.byKey(const ValueKey('prevention save')));
      await settle(tester);
      final sent = server.preventionBodies.single;
      expect(sent, startsWith('PATCH 1 '));
      final body = jsonDecode(sent.substring(8)) as Map;
      expect(body['batch'], isNull);
      expect(body.containsKey('batch'), isTrue);
      expect(body['dose_number'], 4);
      expect(body['type_id'], 1);
      expect(body.containsKey('user_id'), isFalse);
      expect(find.text('Dosis 4 · Dr. Weiß'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('prevention record 1')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('prevention delete')));
      await settle(tester);
      expect(find.text('Eintrag löschen?'), findsOneWidget);
      expect(find.text('Tetanus, 10.01.2017'), findsOneWidget);
      await tester.tap(find.text('Löschen').last);
      await settle(tester);
      expect(server.preventionBodies.last, 'DELETE 1');
      expect(find.text('Eintrag gelöscht.'), findsOneWidget);
      expect(find.byKey(const ValueKey('prevention record 1')), findsNothing);
    });

    testWidgets('another member: only what is shared, only to read', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.text('Ben · Ich'));
      await settle(tester);
      await tester.tap(find.text('Ada').last);
      await settle(tester);
      expect(
        find.text('Du siehst die Daten von Ada und darfst sie nur lesen.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('prevention record 9')), findsOne);
      expect(find.byKey(const ValueKey('prevention record 8')), findsNothing);
      expect(find.byKey(const ValueKey('prevention add')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('prevention record 9')));
      await settle(tester);
      expect(find.text('Vorsorge bearbeiten'), findsNothing);
    });

    testWidgets('for a person in care the entry goes to that person', (
      tester,
    ) async {
      server.healthCared.add(1);
      await show(tester, cared: const {1});
      await tester.tap(find.text('Ben · Ich'));
      await settle(tester);
      await tester.tap(find.text('Ada').last);
      await settle(tester);
      expect(find.text('Du trägst für Ada ein.'), findsOneWidget);
      expect(find.byKey(const ValueKey('prevention record 8')), findsOne);
      await tester.tap(find.byKey(const ValueKey('prevention add')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('prevention type null 3')));
      await settle(tester);
      await tester.tap(find.text('Grippe').last);
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('prevention save')));
      await settle(tester);
      final body = jsonDecode(server.preventionBodies.single.substring(5));
      expect(body, containsPair('user_id', 1));
      expect(body, containsPair('type_id', 4));
      expect(body.containsKey('name'), isFalse);
      expect(server.preventionRecords.last['user_id'], 1);
    });

    testWidgets('a kind deleted meanwhile leaves its name in the form', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.byKey(const ValueKey('prevention add')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('prevention type null 3')));
      await settle(tester);
      await tester.tap(find.text('Zahnarzt-Kontrolle').last);
      await settle(tester);
      server.preventionTypes.removeWhere((t) => t['id'] == 2);
      await tester.tap(find.byKey(const ValueKey('prevention save')));
      await settle(tester);
      expect(find.text('Die gewählte Art gibt es nicht mehr.'), findsOne);
      expect(find.text('Keine Art (freier Name)'), findsOneWidget);
      final name = tester.widget<TextField>(
        find.byKey(const ValueKey('prevention name')),
      );
      expect(name.controller!.text, 'Zahnarzt-Kontrolle');
      await tester.tap(find.byKey(const ValueKey('prevention save')));
      await settle(tester);
      expect(
        jsonDecode(server.preventionBodies.last.substring(5)),
        containsPair('name', 'Zahnarzt-Kontrolle'),
      );
      expect(find.text('Eintrag gespeichert.'), findsOneWidget);
    });

    testWidgets('without a connection the part says so and tries again', (
      tester,
    ) async {
      server.offline = true;
      await show(tester);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      server.offline = false;
      await tester.tap(find.text('Erneut versuchen'));
      await settle(tester);
      expect(find.text('Fällig / überfällig'), findsOneWidget);
    });

    testWidgets('with the right to read only nothing is offered to write', (
      tester,
    ) async {
      server.areaAccess['health'] = 'read';
      await show(tester, access: 'read');
      expect(find.byKey(const ValueKey('prevention add')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('prevention record 1')));
      await settle(tester);
      expect(find.text('Vorsorge bearbeiten'), findsNothing);
      expect(find.text('Fällig / überfällig'), findsOneWidget);
    });
  });
}
