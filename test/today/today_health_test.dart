import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/health/health.dart';
import 'package:yuvomi_mobile/features/today/today_health.dart';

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

    final open = openOwnDoses(medications, 1, now);
    expect(
      [for (final dose in open) (dose.medication.name, dose.state)],
      [('Eisen', DoseState.overdue), ('Zink', DoseState.open)],
    );
    expect(openOwnDoses(medications, 2, now).single.medication.name, 'Fremd');
    expect(openOwnDoses(medications, 9, now), isEmpty);
  });
}
