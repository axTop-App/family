import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/features/tasks/task_reminder.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

void main() {
  const berlin = 'Europe/Berlin';

  group('when a task is due', () {
    test('is wall-clock time of the household, in winter and in summer', () {
      expect(
        dueInstant(dueDate: '2026-11-27', dueTime: '18:00', zone: berlin),
        DateTime.utc(2026, 11, 27, 17),
      );
      expect(
        dueInstant(dueDate: '2026-07-10', dueTime: '18:00', zone: berlin),
        DateTime.utc(2026, 7, 10, 16),
      );
    });

    test('is 23:59:59 for a task without a time', () {
      expect(
        dueInstant(dueDate: '2026-11-27', zone: berlin),
        DateTime.utc(2026, 11, 27, 22, 59, 59),
      );
    });

    test('does not depend on the zone of the device', () {
      expect(
        dueInstant(dueDate: '2026-11-27', dueTime: '18:00', zone: berlin),
        dueInstant(
          dueDate: '2026-11-27',
          dueTime: '17:00',
          zone: 'Europe/Lisbon',
        ),
      );
    });

    test('falls back to the device for an unknown or missing zone', () {
      final onDevice = DateTime(2026, 11, 27, 18).toUtc();
      for (final zone in ['Mars/Olympus_Mons', '', null]) {
        expect(
          dueInstant(dueDate: '2026-11-27', dueTime: '18:00', zone: zone),
          onDevice,
          reason: '$zone',
        );
      }
    });

    test('moves a time the clocks skip on by the gap', () {
      // 28 March 2027: the clocks in Berlin go from 02:00 to 03:00.
      expect(
        dueInstant(dueDate: '2027-03-28', dueTime: '02:30', zone: berlin),
        DateTime.utc(2027, 3, 28, 1, 30),
      );
    });

    test('takes the later one of a time the clocks show twice', () {
      // 25 October 2026: 02:30 comes twice in Berlin.
      expect(
        dueInstant(dueDate: '2026-10-25', dueTime: '02:30', zone: berlin),
        DateTime.utc(2026, 10, 25, 1, 30),
      );
    });

    test('is unknown without a readable date', () {
      expect(dueInstant(dueDate: null, zone: berlin), isNull);
      expect(dueInstant(dueDate: 'bald', zone: berlin), isNull);
    });
  });

  group('choice and moment', () {
    final due = DateTime.utc(2026, 11, 27, 17);

    test('each lead time maps to its moment and back', () {
      expect(reminderLeads, hasLength(7));
      for (final lead in reminderLeads) {
        final moment = momentOf(LeadReminder(lead), due);
        expect(moment, due.subtract(lead), reason: '$lead');
        expect(
          choiceFor(due: due, remindAt: moment),
          LeadReminder(lead),
          reason: '$lead',
        );
      }
    });

    test('each lead time has a name of its own in the texts', () {
      expect(reminderLeads.map(reminderLeadKey), [
        'atDue',
        'min15',
        'hour1',
        'day1',
        'day2',
        'week1',
        'week2',
      ]);
      final de = lookupAppLocalizations(const Locale('de'));
      final en = lookupAppLocalizations(const Locale('en'));
      expect(
        [
          for (final lead in reminderLeads)
            de.taskReminderLead(reminderLeadKey(lead)),
        ],
        [
          'Zur Fälligkeit',
          '15 Minuten vorher',
          '1 Stunde vorher',
          '1 Tag vorher',
          '2 Tage vorher',
          '1 Woche vorher',
          '2 Wochen vorher',
        ],
      );
      expect(en.taskReminderLead('week2'), '2 weeks before');
    });

    test('no reminder is no moment', () {
      expect(momentOf(const NoReminder(), due), isNull);
      expect(choiceFor(due: due, remindAt: null), const NoReminder());
    });

    test('a lead time the app does not offer is a moment of its own', () {
      final ninetyMinutes = due.subtract(const Duration(minutes: 90));
      expect(
        choiceFor(due: due, remindAt: ninetyMinutes),
        MomentReminder(ninetyMinutes),
      );
    });

    test('a reminder after the task is due is a moment of its own', () {
      final after = due.add(const Duration(days: 2));
      expect(choiceFor(due: due, remindAt: after), MomentReminder(after));
    });

    test('a distance that rounds to no minute counts as due', () {
      const atDue = LeadReminder(Duration.zero);
      for (final seconds in [20, -20, 29, -30]) {
        expect(
          choiceFor(
            due: due,
            remindAt: due.subtract(Duration(seconds: seconds)),
          ),
          atDue,
          reason: '$seconds s before',
        );
      }
      // Half a minute before rounds up to a minute, as in the web app.
      final halfBefore = due.subtract(const Duration(seconds: 30));
      expect(
        choiceFor(due: due, remindAt: halfBefore),
        MomentReminder(halfBefore),
      );
    });

    test('a reminder at a task without a due date is a moment', () {
      final at = DateTime.utc(2026, 11, 26, 10);
      expect(choiceFor(due: null, remindAt: at), MomentReminder(at));
      expect(momentOf(const LeadReminder(Duration(hours: 1)), null), isNull);
    });

    test('a moment stays what it is whatever the task is due', () {
      final at = DateTime.utc(2026, 11, 26, 7);
      expect(momentOf(MomentReminder(at), due), at);
      expect(momentOf(MomentReminder(at), null), at);
    });

    test('what is over can no longer be chosen', () {
      // Due in ten minutes.
      final now = due.subtract(const Duration(minutes: 10));
      final ahead = [
        for (final lead in reminderLeads)
          if (isStillAhead(momentOf(LeadReminder(lead), due), now)) lead,
      ];
      expect(ahead, [Duration.zero]);
      expect(isStillAhead(now, now), isFalse);
      expect(isStillAhead(null, now), isFalse);
    });
  });

  group('what a save sends', () {
    final due = DateTime.utc(2026, 11, 27, 17);
    final later = DateTime.utc(2026, 11, 30, 17);
    const quarter = LeadReminder(Duration(minutes: 15));
    const dayBefore = LeadReminder(Duration(days: 1));

    ReminderChange decide({
      bool known = true,
      DateTime? stored,
      ReminderChoice? choice,
      bool touched = false,
      DateTime? dueBefore,
      DateTime? dueAfter,
      bool mayWrite = true,
    }) => reminderChangeOnSave(
      known: known,
      stored: stored,
      choice: choice,
      touched: touched,
      dueBefore: dueBefore,
      dueAfter: dueAfter,
      mayWrite: mayWrite,
    );

    Matcher sets(DateTime at) =>
        isA<SetReminder>().having((s) => s.at, 'at', at);
    final keeps = isA<KeepReminder>();
    final clears = isA<ClearReminder>();

    test('a lead time chosen is set to its moment', () {
      expect(
        decide(choice: quarter, touched: true, dueBefore: due, dueAfter: due),
        sets(DateTime.utc(2026, 11, 27, 16, 45)),
      );
    });

    test('a new task with a reminder sets it', () {
      expect(
        decide(choice: quarter, touched: true, dueAfter: due),
        sets(DateTime.utc(2026, 11, 27, 16, 45)),
      );
    });

    test('a moment of its own is set as it is', () {
      final morning = DateTime.utc(2026, 11, 27, 7);
      expect(
        decide(
          choice: MomentReminder(morning),
          touched: true,
          dueBefore: due,
          dueAfter: due,
        ),
        sets(morning),
      );
    });

    test('"none" removes a reminder that is there', () {
      expect(
        decide(
          stored: due.subtract(const Duration(hours: 1)),
          choice: const NoReminder(),
          touched: true,
          dueBefore: due,
          dueAfter: due,
        ),
        clears,
      );
    });

    test('a task without a due date sends nothing', () {
      expect(decide(choice: const NoReminder()), keeps);
    });

    test('a save that leaves the reminder alone sends nothing', () {
      final stored = due.subtract(const Duration(minutes: 15));
      expect(
        decide(stored: stored, choice: quarter, dueBefore: due, dueAfter: due),
        keeps,
      );
      // Chosen again as it was.
      expect(
        decide(
          stored: stored,
          choice: quarter,
          touched: true,
          dueBefore: due,
          dueAfter: due,
        ),
        keeps,
      );
      expect(
        decide(
          choice: const NoReminder(),
          touched: true,
          dueBefore: due,
          dueAfter: due,
        ),
        keeps,
      );
    });

    test('a lead time follows a due moment that moved', () {
      expect(
        decide(
          stored: due.subtract(const Duration(days: 1)),
          choice: dayBefore,
          dueBefore: due,
          dueAfter: later,
        ),
        sets(DateTime.utc(2026, 11, 29, 17)),
      );
    });

    test('a moment of its own stays when the due moment moves', () {
      final morning = DateTime.utc(2026, 11, 27, 7);
      expect(
        decide(
          stored: morning,
          choice: MomentReminder(morning),
          dueBefore: due,
          dueAfter: later,
        ),
        keeps,
      );
    });

    test('a task that loses its due date loses its reminder', () {
      expect(
        decide(
          stored: due.subtract(const Duration(days: 1)),
          choice: dayBefore,
          dueBefore: due,
        ),
        clears,
      );
      // Nothing to remove where there was none.
      expect(decide(choice: const NoReminder(), dueBefore: due), keeps);
    });

    test('a lead time that ends up in the past is set all the same', () {
      final earlier = DateTime.utc(2026, 11, 20, 17);
      expect(
        decide(
          stored: due.subtract(const Duration(days: 14)),
          choice: const LeadReminder(Duration(days: 14)),
          dueBefore: due,
          dueAfter: earlier,
        ),
        sets(DateTime.utc(2026, 11, 6, 17)),
      );
    });

    test('an unknown reminder is left alone unless asked', () {
      expect(decide(known: false, dueBefore: due, dueAfter: due), keeps);
      expect(decide(known: false, dueBefore: due, dueAfter: later), keeps);
      expect(decide(known: false), keeps);
      expect(
        decide(
          known: false,
          choice: quarter,
          touched: true,
          dueBefore: due,
          dueAfter: due,
        ),
        sets(DateTime.utc(2026, 11, 27, 16, 45)),
      );
      expect(
        decide(
          known: false,
          choice: const NoReminder(),
          touched: true,
          dueBefore: due,
          dueAfter: due,
        ),
        clears,
      );
    });

    test('an unknown reminder goes with the due date', () {
      expect(decide(known: false, dueBefore: due), clears);
    });

    test('a reminder somebody set without a due date stays', () {
      final stored = DateTime.utc(2026, 11, 27, 7);
      expect(decide(stored: stored, choice: MomentReminder(stored)), keeps);
    });

    test('without the right to write nothing is sent', () {
      final stored = due.subtract(const Duration(days: 1));
      expect(
        decide(
          stored: stored,
          choice: quarter,
          touched: true,
          dueBefore: due,
          dueAfter: due,
          mayWrite: false,
        ),
        keeps,
      );
      expect(
        decide(
          stored: stored,
          choice: dayBefore,
          dueBefore: due,
          mayWrite: false,
        ),
        keeps,
      );
      expect(
        decide(
          stored: stored,
          choice: dayBefore,
          dueBefore: due,
          dueAfter: later,
          mayWrite: false,
        ),
        keeps,
      );
    });
  });

  group('whether the form shows the reminder', () {
    ReminderRowMode mode({
      String calendar = 'write',
      bool editable = true,
      bool dueDate = true,
      bool reminder = false,
    }) => reminderRowMode(
      calendarAccess: calendar,
      taskEditable: editable,
      hasDueDate: dueDate,
      hasReminder: reminder,
    );

    test('a task with a due date offers it', () {
      expect(mode(), ReminderRowMode.editable);
      expect(mode(reminder: true), ReminderRowMode.editable);
    });

    test('a task without a due date does not', () {
      expect(mode(dueDate: false), ReminderRowMode.hidden);
    });

    test('a reminder that is there shows also without a due date', () {
      expect(mode(dueDate: false, reminder: true), ReminderRowMode.editable);
    });

    test('a read-only calendar shows a reminder and locks it', () {
      expect(mode(calendar: 'read', reminder: true), ReminderRowMode.readOnly);
    });

    test('a read-only calendar without a reminder shows nothing', () {
      expect(mode(calendar: 'read'), ReminderRowMode.hidden);
    });

    test('no right to the calendar shows nothing', () {
      expect(mode(calendar: 'none'), ReminderRowMode.hidden);
      expect(mode(calendar: 'none', reminder: true), ReminderRowMode.hidden);
    });

    test("a task the person may not edit shows their reminder locked", () {
      expect(mode(editable: false, reminder: true), ReminderRowMode.readOnly);
      expect(mode(editable: false), ReminderRowMode.hidden);
    });
  });

  group('what the form says below the reminder', () {
    ReminderHint? hint({
      bool reminder = true,
      bool waiting = false,
      bool silent = false,
    }) => reminderHint(
      hasReminder: reminder,
      waiting: waiting,
      deviceSilent: silent,
    );

    test('nothing when all is as expected', () {
      expect(hint(), isNull);
    });

    test('each thing on its own', () {
      expect(hint(waiting: true), ReminderHint.waiting);
      expect(hint(silent: true), ReminderHint.deviceSilent);
    });

    test('the most pressing one first', () {
      expect(hint(waiting: true, silent: true), ReminderHint.waiting);
    });

    test('nothing without a reminder', () {
      expect(hint(reminder: false, waiting: true, silent: true), isNull);
    });
  });
}
