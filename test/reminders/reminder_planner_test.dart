import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_planner.dart';
import 'package:yuvomi_mobile/core/reminders/server_reminder.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

final now = DateTime.utc(2026, 11, 25, 12);
final german = lookupAppLocalizations(const Locale('de'));
final english = lookupAppLocalizations(const Locale('en'));

ServerReminder reminder(
  int id, {
  required Duration at,
  String kind = 'task',
  int entity = 100,
  String title = 'Müll rausbringen',
}) => ServerReminder(
  id: id,
  entityType: kind,
  entityId: entity,
  firesAt: now.add(at),
  title: title,
);

/// The row the device holds for [r] in the given state.
PlannedReminderRow held(
  ServerReminder r, {
  String state = ReminderState.planned,
  DateTime? snoozedUntil,
  AppLocalizations? l,
}) => plannedRow(r, l ?? german, state: state, snoozedUntil: snoozedUntil);

List<PlanStep> steps({
  List<ServerReminder> upcoming = const [],
  List<ServerReminder> pending = const [],
  List<PlannedReminderRow> plan = const [],
  Set<int> closedTaskIds = const {},
  AppLocalizations? l,
  bool enabled = true,
  DateTime? at,
}) => planReminders(
  upcoming: upcoming,
  pending: pending,
  plan: plan,
  closedTaskIds: closedTaskIds,
  now: at ?? now,
  l: l ?? german,
  enabled: enabled,
);

/// Short names for what the planner asks for, to compare whole results.
List<String> named(List<PlanStep> steps) => [
  for (final step in steps)
    switch (step) {
      Plan(:final row, :final replaces) =>
        '${replaces ? 'replan' : 'plan'} ${row.id}',
      ShowNow(:final row) => 'show ${row.id}',
      Remove(:final id) => 'remove $id',
      MarkShown(:final id) => 'shown $id',
      Forget(:final id) => 'forget $id',
    },
];

void main() {
  setUpAll(initializeDateFormatting);

  group('Plan nachführen', () {
    test('a new reminder on the server is planned for its time', () {
      final r = reminder(1, at: const Duration(hours: 5));

      final result = steps(upcoming: [r]);

      expect(named(result), ['plan 1']);
      final row = (result.single as Plan).row;
      expect(row.firesAt, now.add(const Duration(hours: 5)));
      expect(row.state, ReminderState.planned);
      expect((row.title, row.body), ('Aufgaben', 'Müll rausbringen'));
      expect((row.channel, row.target, row.locale), ('tasks', '/tasks', 'de'));
    });

    test('nothing changes while the plan matches the server', () {
      final r = reminder(1, at: const Duration(hours: 5));
      expect(steps(upcoming: [r], plan: [held(r)]), isEmpty);
    });

    test('a moved reminder fires at the new time, not the old one', () {
      // The server replaces the reminders of a thing and hands out new ids.
      final before = reminder(1, at: const Duration(hours: 5));
      final after = reminder(2, at: const Duration(hours: 8));

      final result = steps(upcoming: [after], plan: [held(before)]);

      expect(named(result), ['remove 1', 'plan 2']);
    });

    test('a reminder that kept its id but not its time is planned anew', () {
      final before = reminder(1, at: const Duration(hours: 5));
      final after = reminder(1, at: const Duration(hours: 8));

      final result = steps(upcoming: [after], plan: [held(before)]);

      expect(named(result), ['replan 1']);
      expect(
        (result.single as Plan).row.firesAt,
        now.add(const Duration(hours: 8)),
      );
    });

    test('a reminder that is gone on the server does not fire', () {
      // Somebody else finished or deleted the task.
      final gone = reminder(1, at: const Duration(hours: 5));
      final kept = reminder(2, at: const Duration(hours: 6), entity: 101);

      final result = steps(upcoming: [kept], plan: [held(gone), held(kept)]);

      expect(named(result), ['remove 1']);
    });

    test('a task finished on the device is not planned', () {
      // The server has not heard of it yet and still lists the reminder.
      final r = reminder(1, at: const Duration(hours: 5));

      expect(steps(upcoming: [r], closedTaskIds: {100}), isEmpty);
      expect(
        named(steps(upcoming: [r], plan: [held(r)], closedTaskIds: {100})),
        ['remove 1'],
      );
      // Only tasks are told apart by the task list.
      final event = reminder(2, at: const Duration(hours: 5), kind: 'event');
      expect(named(steps(upcoming: [event], closedTaskIds: {100})), ['plan 2']);
    });

    test('a task that was reopened is planned again', () {
      final r = reminder(1, at: const Duration(hours: 5));
      expect(named(steps(upcoming: [r])), ['plan 1']);
    });

    test('another app language plans the same reminders with new words', () {
      final r = reminder(1, at: const Duration(hours: 5));

      final result = steps(upcoming: [r], plan: [held(r)], l: english);

      expect(named(result), ['replan 1']);
      final row = (result.single as Plan).row;
      expect((row.title, row.locale), ('Tasks', 'en'));
    });

    test('a new title on the server reaches the planned notification', () {
      final before = reminder(1, at: const Duration(hours: 5));
      final after = reminder(1, at: const Duration(hours: 5), title: 'Biomüll');

      final result = steps(upcoming: [after], plan: [held(before)]);

      expect(named(result), ['replan 1']);
      expect((result.single as Plan).row.body, 'Biomüll');
    });

    test('a reminder whose time has come counts as shown', () {
      // The system fired it while the app was closed.
      final r = reminder(1, at: const Duration(minutes: -10));

      expect(named(steps(pending: [r], plan: [held(r)])), ['shown 1']);
    });

    test('turned off: everything planned is removed, nothing new planned', () {
      final planned = reminder(1, at: const Duration(hours: 5));
      final snoozed = reminder(2, at: const Duration(hours: -1));
      final shown = reminder(3, at: const Duration(hours: -2));
      final fresh = reminder(4, at: const Duration(hours: 7));

      final result = steps(
        upcoming: [planned, fresh],
        pending: [snoozed, shown],
        plan: [
          held(planned),
          held(
            snoozed,
            state: ReminderState.snoozed,
            snoozedUntil: now.add(const Duration(minutes: 30)),
          ),
          held(shown, state: ReminderState.shown),
        ],
        enabled: false,
      );

      expect(named(result), ['remove 1', 'remove 2']);
    });
  });

  group('Obergrenze des Plans', () {
    final sixty = [
      for (var i = 1; i <= 60; i++)
        reminder(
          i,
          at: Duration(hours: i),
          entity: 100 + i,
        ),
    ];

    test('of more than 50 the 50 earliest are planned', () {
      // The server's order does not matter.
      final result = steps(upcoming: sixty.reversed.toList());

      expect(named(result), [for (var i = 1; i <= 50; i++) 'plan $i']);
    });

    test('the others move up once earlier ones fired or fell away', () {
      final plan = [for (final r in sixty.take(50)) held(r)];
      // Two hours later: 1 and 2 fired, 3 was dismissed in the web app.
      final later = now.add(const Duration(hours: 2, minutes: 5));

      final result = steps(
        upcoming: sixty.skip(3).toList(),
        pending: sixty.take(2).toList(),
        plan: plan,
        at: later,
      );

      expect(named(result), [
        'shown 1',
        'shown 2',
        'remove 3',
        'plan 51',
        'plan 52',
        'plan 53',
      ]);
    });

    test('an earlier reminder pushes the latest one out', () {
      final plan = [for (final r in sixty.take(50)) held(r)];
      final early = reminder(99, at: const Duration(minutes: 30), entity: 999);

      final result = steps(upcoming: [...sixty, early], plan: plan);

      expect(named(result), ['plan 99', 'remove 50']);
    });

    test('a snoozed reminder takes one of the 50 places', () {
      final snoozed = reminder(99, at: const Duration(hours: -1), entity: 999);

      final result = steps(
        upcoming: sixty,
        pending: [snoozed],
        plan: [
          held(
            snoozed,
            state: ReminderState.snoozed,
            snoozedUntil: now.add(const Duration(minutes: 20)),
          ),
        ],
      );

      expect(named(result), [for (var i = 1; i <= 49; i++) 'plan $i']);
    });
  });

  group('Verpasste Erinnerungen nachholen', () {
    test('a reminder that became due before the device knew shows now', () {
      final r = reminder(1, at: const Duration(minutes: -20));

      final result = steps(pending: [r]);

      expect(named(result), ['show 1']);
      expect((result.single as ShowNow).row.state, ReminderState.shown);
    });

    test('after the first sign-in only the last 24 hours show', () {
      final result = steps(
        pending: [
          reminder(1, at: const Duration(days: -3)),
          reminder(2, at: const Duration(hours: -25), entity: 101),
          reminder(3, at: const Duration(hours: -23), entity: 102),
          reminder(4, at: const Duration(minutes: -5), entity: 103),
        ],
      );

      expect(named(result), ['show 3', 'show 4']);
    });

    test('what already appeared does not appear again', () {
      final r = reminder(1, at: const Duration(hours: -2));

      for (final state in [ReminderState.shown, ReminderState.dismissed]) {
        expect(
          steps(
            pending: [r],
            plan: [held(r, state: state)],
          ),
          isEmpty,
        );
      }
    });

    test('a task that counts as done on the device is skipped', () {
      // The server keeps a due reminder in the list although its task is
      // done, until somebody dismisses it.
      final r = reminder(1, at: const Duration(hours: -2));

      expect(steps(pending: [r], closedTaskIds: {100}), isEmpty);
    });

    test('a reminder shown long ago is forgotten, but never shown again', () {
      final r = reminder(1, at: const Duration(hours: -30));

      final result = steps(
        pending: [r],
        plan: [held(r, state: ReminderState.shown)],
      );

      expect(named(result), ['forget 1']);
      // Without the row it is older than what gets caught up.
      expect(steps(pending: [r]), isEmpty);
    });

    test('a shown reminder that was dismissed elsewhere leaves the tray', () {
      final r = reminder(1, at: const Duration(hours: -2));

      expect(named(steps(plan: [held(r, state: ReminderState.shown)])), [
        'remove 1',
      ]);
      // Answered on this device, the server has caught up: nothing visible.
      expect(named(steps(plan: [held(r, state: ReminderState.dismissed)])), [
        'forget 1',
      ]);
    });

    test('a reminder that turned due while the answer travelled shows', () {
      // Listed as upcoming, but its time has passed by the time it is read.
      final r = reminder(1, at: const Duration(seconds: -1));

      expect(named(steps(upcoming: [r])), ['show 1']);
    });
  });

  group('Aktion „Später“', () {
    final r = reminder(1, at: const Duration(minutes: -10));
    final snoozed = held(
      r,
      state: ReminderState.snoozed,
      snoozedUntil: now.add(const Duration(minutes: 50)),
    );

    test('it stays planned for an hour later while it is still due', () {
      // The server was not told, so the web app still lists it.
      expect(steps(pending: [r], plan: [snoozed]), isEmpty);
    });

    test('once the hour is over it counts as shown', () {
      final later = now.add(const Duration(minutes: 51));

      expect(named(steps(pending: [r], plan: [snoozed], at: later)), [
        'shown 1',
      ]);
    });

    test('it does not come back when the task was finished meanwhile', () {
      final result = steps(pending: [r], plan: [snoozed], closedTaskIds: {100});

      expect(named(result), ['remove 1']);
    });

    test('it does not come back when it was dismissed in the web app', () {
      expect(named(steps(plan: [snoozed])), ['remove 1']);
    });

    test('another app language rewords it for the same later time', () {
      final result = steps(pending: [r], plan: [snoozed], l: english);

      expect(named(result), ['replan 1']);
      final row = (result.single as Plan).row;
      expect(row.state, ReminderState.snoozed);
      expect(row.snoozedUntil, snoozed.snoozedUntil);
      expect(row.title, 'Tasks');
    });
  });
}
