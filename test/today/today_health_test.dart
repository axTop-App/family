import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/health.dart';
import 'package:yuvomi_mobile/core/health/health_held.dart';
import 'package:yuvomi_mobile/core/health/health_overview.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/health/cycle_parts.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart'
    show membersProvider;
import 'package:yuvomi_mobile/features/today/today_health.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

/// The doses "Today" names: the own ones that are still open.
void main() {
  final now = DateTime.utc(2026, 11, 28, 13, 54);

  Map<String, dynamic> schedule(int id, String time) => {
    'id': id,
    'time_of_day': time,
    'days_mask': null,
    'dose_qty': 1,
    'start_date': null,
    'end_date': null,
    'active': 1,
  };

  Map<String, dynamic> med(
    int id,
    String name, {
    int user = 1,
    List<Map<String, dynamic>> schedules = const [],
    List<Map<String, dynamic>> logs = const [],
  }) => {
    'id': id,
    'user_id': user,
    'name': name,
    'prn': 0,
    'schedules': schedules,
    'logs': logs,
  };

  test('only the own doses that are neither taken nor skipped, the '
      'overdue ones first', () {
    final medications = medicationsOf([
      med(
        1,
        'Zink',
        schedules: [schedule(1, '08:00'), schedule(2, '20:00')],
        logs: [
          {
            'id': 1,
            'schedule_id': 1,
            'scheduled_at': '2026-11-28T08:00:00Z',
            'status': 'taken',
            'taken_at': '2026-11-28T08:05:00Z',
          },
        ],
      ),
      med(2, 'Eisen', schedules: [schedule(3, '12:00')]),
      med(3, 'Fremd', user: 2, schedules: [schedule(4, '09:00')]),
    ]);

    final open = openDosesOf(medications, 1, now);
    expect(
      [for (final dose in open) (dose.medication.name, dose.state)],
      [('Eisen', DoseState.overdue), ('Zink', DoseState.open)],
    );
    expect(openDosesOf(medications, 2, now).single.medication.name, 'Fremd');
    expect(openDosesOf(medications, 9, now), isEmpty);
  });

  Future<void> show(
    WidgetTester tester, {
    bool onlyMine = false,
    String health = 'write',
  }) async {
    final held = HealthHeld([
      careRow(const [2, 3, 9]),
      med(1, 'Zink', schedules: [schedule(1, '20:00')]),
      med(
        2,
        'Eisen',
        user: 2,
        schedules: [schedule(2, '12:00'), schedule(3, '21:00')],
      ),
      med(3, 'Saft', user: 4, schedules: [schedule(4, '21:00')]),
      med(4, 'Tropfen', user: 5, schedules: [schedule(5, '21:00')]),
      med(5, 'Salbe', user: 9, schedules: [schedule(6, '21:00')]),
    ]);
    MemberRow member(int id, String name) =>
        MemberRow(id: id, displayName: name, avatarColor: '#FF2D55');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            MemorySessionStore(
              Session(
                server: Uri.parse('https://yuvomi.test'),
                credential: 'secret',
                account: Account(
                  user: const SessionUser(
                    id: 1,
                    username: 'ada',
                    displayName: 'Ada',
                    avatarColor: '#FF2D55',
                  ),
                  modules: {'health': health},
                ),
              ),
            ),
          ),
          householdZoneProvider.overrideWith((ref) => Stream.value(null)),
          healthHeldProvider.overrideWithValue(held),
          cycleShownProvider.overrideWith((ref) => Stream.value(false)),
          todayHealthProvider.overrideWith(
            (ref, key) async => const HealthStatuses(),
          ),
          membersProvider.overrideWith(
            (ref) => Stream.value([
              member(1, 'Ada'),
              member(5, 'Eva'),
              member(3, 'Cara'),
              member(2, 'Ben'),
            ]),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => ListView(
                children: todayHealthTiles(
                  context,
                  ref,
                  clock: now,
                  onlyMine: onlyMine,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the open doses of whom the account cares for have a row each, '
      'below the own', (tester) async {
    await show(tester);
    expect(find.text('Zink'), findsOne);
    expect(find.text('Ben: 2 Dosen offen'), findsOne);
    expect(find.text('Eisen · überfällig seit 12:00'), findsOne);
    expect(
      tester.getTopLeft(find.text('Zink')).dy,
      lessThan(tester.getTopLeft(find.text('Ben: 2 Dosen offen')).dy),
    );
    // Nothing open, not in the account's care, not in the household.
    expect(find.textContaining('Cara'), findsNothing);
    expect(find.textContaining('Eva'), findsNothing);
    expect(find.textContaining('Salbe'), findsNothing);
  });

  testWidgets('"mine" leaves them out, and so does an account that may not '
      'read health', (tester) async {
    await show(tester, onlyMine: true);
    expect(find.text('Zink'), findsOne);
    expect(find.textContaining('Ben'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await show(tester, health: 'none');
    expect(find.byType(ListTile), findsNothing);
  });
}
