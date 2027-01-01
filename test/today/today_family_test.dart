import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/availability/availability.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/health.dart';
import 'package:yuvomi_mobile/core/health/health_held.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/core/today/day_notes.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_providers.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart';
import 'package:yuvomi_mobile/features/today/availability_dialog.dart';
import 'package:yuvomi_mobile/features/today/today_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/events.dart';
import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

class _Noon extends ClockNotifier {
  @override
  DateTime build() => DateTime(2026, 12, 19, 12);
}

var _nextTaskId = 1;

TaskRow _task(String title, String due, List<int> assignees) => TaskRow(
  id: _nextTaskId++,
  title: title,
  category: 'misc',
  priority: 'none',
  status: 'open',
  dueDate: due,
  assigneeIds: jsonEncode(assignees),
  isRecurring: false,
  recurrenceFromCompletion: false,
  rotationPool: '[]',
  points: 0,
  visibility: 'all',
  locked: false,
  countdown: false,
  isRoutine: false,
  tags: '[]',
  externalSource: 'local',
  pendingDelete: false,
);

MemberRow _member(int id, String name) =>
    MemberRow(id: id, displayName: name, avatarColor: '#0A84FF');

/// The household of the throwaway server, as measured on 19.12.2026.
final _household = [
  _member(1, 'Ada'),
  _member(2, 'Ben'),
  _member(6, 'Clara'),
  _member(7, 'Dora'),
  _member(8, 'Emil'),
];

({int id, String name, String color}) _as(int id) =>
    (id: id, name: 'P$id', color: '#000000');

void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;

  setUp(() {
    server = FakeServer()..userId = 2;
    db = AppDatabase(NativeDatabase.memory());
  });

  Future<void> show(
    WidgetTester tester, {
    List<MemberRow>? members,
    Map<String, String> modules = const {
      'calendar': 'read',
      'tasks': 'write',
      'contacts': 'read',
    },
    HealthHeld? health,
  }) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            MemorySessionStore(
              Session(
                server: Uri.parse('https://yuvomi.test'),
                credential: server.credential,
                account: Account(
                  user: const SessionUser(
                    id: 2,
                    username: 'ben',
                    displayName: 'Ben',
                    avatarColor: '#34C759',
                  ),
                  modules: modules,
                ),
              ),
            ),
          ),
          databaseProvider.overrideWithValue(db),
          if (health != null) healthHeldProvider.overrideWithValue(health),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          clockProvider.overrideWith(_Noon.new),
          placedEventsProvider.overrideWithValue(
            placeEvents([
              event(
                'Elternabend',
                '2026-12-22T19:00',
                end: '2026-12-22T21:00',
                assignees: [_as(1), _as(2)],
              ),
              event(
                'Zahnarzt Ben',
                '2026-12-23T09:00',
                end: '2026-12-23T10:00',
                assignees: [_as(2)],
              ),
              event(
                'Arzt',
                '2026-12-19T08:00',
                end: '2026-12-19T09:00',
                assignees: [_as(7)],
              ),
              event('Telefonat', '2026-12-19T18:00', assignees: [_as(6)]),
            ]),
          ),
          membersProvider.overrideWith(
            (ref) => Stream.value(members ?? _household),
          ),
          allTasksProvider.overrideWith(
            (ref) => Stream.value([
              _task('Rechnung prüfen', '2026-12-17', [2]),
              _task('Fenster putzen', '2026-12-19', [1]),
            ]),
          ),
          dayNotesProvider.overrideWith(
            (ref) => Stream.value(
              const DayNotes(
                shifts: [Shift(day: '2026-12-19', name: 'Spätschicht')],
              ),
            ),
          ),
        ],
        child: MaterialApp.router(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const TodayScreen()),
            ],
          ),
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    });
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pumpAndSettle();
  }

  String status(WidgetTester tester, String key) => tester
      .widget<Text>(
        find
            .descendant(
              of: find.byKey(ValueKey(key)),
              matching: find.byType(Text),
            )
            .last,
      )
      .data!;

  testWidgets('what each member has ahead today, the evening together and '
      'the tally of the day', (tester) async {
    await show(tester);
    expect(find.text('Familie'), findsOne);
    expect(status(tester, 'today family shared'), 'Di. · Elternabend');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('today family shared')),
        matching: find.text('Ada und Ben'),
      ),
      findsOne,
    );
    expect(status(tester, 'today family 1'), '1 Aufgabe');
    // Ben is signed in: his shift too.
    expect(status(tester, 'today family 2'), 'Spätschicht · 1 Aufgabe');
    expect(status(tester, 'today family 6'), '18:00 Telefonat');
    expect(status(tester, 'today family 7'), 'Für heute durch');
    expect(status(tester, 'today family 8'), 'Heute frei');
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('today family tally')))
          .data,
      'Aufgaben heute: 2 offen, 0 erledigt',
    );
    // The tally is read on its own, not with the header "Familie".
    expect(
      tester.getSemantics(find.byKey(const ValueKey('today family tally'))),
      isSemantics(label: 'Aufgaben heute: 2 offen, 0 erledigt'),
    );
  });

  testWidgets('"Mine" leaves the section out', (tester) async {
    await show(tester);
    await tester.tap(find.text('Meine'));
    await tester.pumpAndSettle();
    expect(find.text('Familie'), findsNothing);
  });

  testWidgets('and the doses of those one cares for', (tester) async {
    await show(
      tester,
      modules: const {'health': 'read', 'contacts': 'read'},
      health: HealthHeld([
        careRow(const [6]),
        {
          'id': 1,
          'user_id': 6,
          'name': 'Saft',
          'active': 1,
          'prn': 0,
          'visibility': 'private',
          'schedules': [
            {
              'id': 1,
              'medication_id': 1,
              'time_of_day': '21:00',
              'days_mask': 127,
              'active': 1,
            },
          ],
          'logs': const <Object>[],
        },
      ]),
    );
    final doses = find.byKey(const ValueKey('today doses of 6'));
    expect(doses, findsOne);
    await tester.tap(find.text('Meine'));
    await tester.pumpAndSettle();
    expect(doses, findsNothing);
  });

  testWidgets('no section in a household of one, nor without the right to '
      'read contacts', (tester) async {
    await show(tester, members: [_member(2, 'Ben')]);
    expect(find.text('Familie'), findsNothing);
  });

  testWidgets('without the right to read contacts, no section', (tester) async {
    await show(
      tester,
      modules: const {'calendar': 'read', 'tasks': 'write', 'contacts': 'none'},
    );
    expect(find.text('Familie'), findsNothing);
    expect(find.text('Rechnung prüfen'), findsOne);
  });

  group('the availability of the members', () {
    final noon = DateTime(2026, 12, 19, 12);
    DateTime inHours(int hours) => noon.add(Duration(hours: hours));

    /// What the server keeps, and what the device has read of it.
    Future<void> statuses(WidgetTester tester, void Function() set) async {
      server
        ..clock = (() => noon.toUtc())
        ..availabilityRoute = true;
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

    Finder dot(int member) => find.byKey(ValueKey('today family dot $member'));
    final dialog = find.byType(AvailabilityDialog);

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();
    }

    testWidgets('a status stands first in the line, in place of appointment '
        'and shift, with a dot on the picture; one that ran out is gone', (
      tester,
    ) async {
      await statuses(tester, () {
        server
          ..setAvailability(2, 'busy', note: 'Im Meeting', until: inHours(1))
          ..setAvailability(6, 'away', until: inHours(20))
          ..setAvailability(8, 'available', until: inHours(-1));
      });
      await show(tester);

      expect(
        status(tester, 'today family 2'),
        'Beschäftigt: Im Meeting · 1 Aufgabe',
      );
      expect(status(tester, 'today family 6'), 'Abwesend');
      expect(status(tester, 'today family 8'), 'Heute frei');
      expect(status(tester, 'today family 1'), '1 Aufgabe');
      expect(dot(2), findsOne);
      expect(dot(6), findsOne);
      expect(dot(8), findsNothing);
      expect(dot(1), findsNothing);
      // Only the own row says it can be changed.
      expect(find.byIcon(Icons.edit_outlined), findsOne);
    });

    testWidgets('the own row opens the dialog; saving sends state, note and '
        'time, and the row follows', (tester) async {
      await statuses(tester, () {});
      await show(tester);

      // Somebody else's row opens nothing.
      await tester.tap(find.byKey(const ValueKey('today family 1')));
      await settle(tester);
      expect(dialog, findsNothing);

      await tester.tap(find.byKey(const ValueKey('today family 2')));
      await settle(tester);
      expect(dialog, findsOne);
      expect(find.text('Verfügbarkeit'), findsOne);
      // Nothing set: nothing to clear.
      expect(find.text('Status löschen'), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('availability do_not_disturb')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('availability note')),
        'Lerne',
      );
      await tester.tap(find.byKey(const ValueKey('availability duration')));
      await settle(tester);
      await tester.tap(find.text('4 Stunden').last);
      await settle(tester);
      await tester.tap(find.text('Speichern'));
      await settle(tester);

      expect(server.bodies['PUT /availability'], {
        'state': 'do_not_disturb',
        'note': 'Lerne',
        'expires_at': availabilityStamp(inHours(4)),
      });
      expect(dialog, findsNothing);
      expect(
        status(tester, 'today family 2'),
        'Nicht stören: Lerne · 1 Aufgabe',
      );
      expect(dot(2), findsOne);
    });

    testWidgets('"Status löschen" takes it away and the day is back', (
      tester,
    ) async {
      await statuses(tester, () {
        server.setAvailability(
          2,
          'busy',
          note: 'Im Meeting',
          until: inHours(1),
        );
      });
      await show(tester);

      await tester.tap(find.byKey(const ValueKey('today family 2')));
      await settle(tester);
      // The dialog starts from what stands.
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('availability note')))
            .controller!
            .text,
        'Im Meeting',
      );
      await tester.tap(find.text('Status löschen'));
      await settle(tester);

      expect(server.availability, isEmpty);
      expect(dialog, findsNothing);
      expect(status(tester, 'today family 2'), 'Spätschicht · 1 Aufgabe');
      expect(dot(2), findsNothing);
    });

    testWidgets('without a connection the dialog says so and stays open', (
      tester,
    ) async {
      await statuses(tester, () {});
      await show(tester);
      server.offline = true;

      await tester.tap(find.byKey(const ValueKey('today family 2')));
      await settle(tester);
      await tester.tap(find.text('Speichern'));
      await settle(tester);

      expect(dialog, findsOne);
      expect(find.text('Das geht nur mit Verbindung.'), findsOne);
      expect(server.availability, isEmpty);
    });

    testWidgets('a server before v2.98.0: no status, and the own row opens '
        'nothing', (tester) async {
      server.availabilityRoute = false;
      await show(tester);

      expect(status(tester, 'today family 2'), 'Spätschicht · 1 Aufgabe');
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      await tester.tap(find.byKey(const ValueKey('today family 2')));
      await settle(tester);
      expect(dialog, findsNothing);
    });
  });
}
