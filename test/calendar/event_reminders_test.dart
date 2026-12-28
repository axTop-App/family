import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/event_draft.dart';
import 'package:yuvomi_mobile/core/calendar/event_reminders.dart';
import 'package:yuvomi_mobile/core/calendar/event_scope.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_choice.dart';

import '../support/zones.dart';

void main() {
  const berlin = 'Europe/Berlin';
  final atHome = deviceAt(berlin);
  final inLisbon = deviceAt('Europe/Lisbon');

  const atStart = LeadReminder(Duration.zero);
  const min15 = LeadReminder(Duration(minutes: 15));
  const hour1 = LeadReminder(Duration(hours: 1));
  const day1 = LeadReminder(Duration(days: 1));

  // Ten in the morning in Berlin on 10 December is nine in UTC.
  final start = DateTime.utc(2026, 12, 10, 9);

  EventReminderChange change({
    EventScope scope = EventScope.single,
    required List<DateTime>? stored,
    required List<ReminderChoice> choices,
    bool touched = true,
    DateTime? anchor,
  }) => eventReminderChange(
    scope: scope,
    stored: stored,
    choices: choices,
    touched: touched,
    anchor: anchor ?? start,
  );

  List<DateTime> sent(EventReminderChange change) =>
      (change as SetEventReminders).at;
  List<int> offsets(EventReminderChange change) =>
      (change as OffsetEventReminders).minutes;

  group('Erinnerungen am Termin wählen', () {
    test('a lead time is sent as the moment it comes to', () {
      expect(sent(change(stored: const [], choices: const [min15])), [
        DateTime.utc(2026, 12, 10, 8, 45),
      ]);
    });

    test('two reminders are sent together, the earliest first', () {
      expect(sent(change(stored: const [], choices: const [hour1, day1])), [
        DateTime.utc(2026, 12, 9, 9),
        DateTime.utc(2026, 12, 10, 8),
      ]);
    });

    test('five are the most there can be', () {
      final five = [
        for (final lead in reminderLeads.take(5)) LeadReminder(lead),
      ];
      expect(
        reminderProblem(
          scope: EventScope.single,
          touched: true,
          choices: five,
          anchor: start,
        ),
        isNull,
      );
      expect(
        reminderProblem(
          scope: EventScope.single,
          touched: true,
          choices: [...five, LeadReminder(reminderLeads[5])],
          anchor: start,
        ),
        ReminderProblem.tooMany,
      );
      expect(maxEventReminders, 5);
    });

    test('a new appointment without a reminder sends none', () {
      expect(
        change(stored: const [], choices: const [], touched: false),
        isA<KeepEventReminders>(),
      );
    });

    test('taking the only one away sends an empty list', () {
      final stored = [DateTime.utc(2026, 12, 10, 8, 45)];
      expect(sent(change(stored: stored, choices: const [])), isEmpty);
    });

    test('nothing changed sends nothing', () {
      final stored = [
        DateTime.utc(2026, 12, 9, 9),
        DateTime.utc(2026, 12, 10, 8, 45),
      ];
      final shown = reminderChoices(stored, start);
      expect(shown, const [day1, min15]);
      expect(
        change(stored: stored, choices: shown, touched: false),
        isA<KeepEventReminders>(),
      );
      // Also when the person picked the same again.
      expect(
        change(stored: stored, choices: shown.reversed.toList()),
        isA<KeepEventReminders>(),
      );
    });

    test('the same moment chosen twice is one reminder', () {
      expect(
        sent(
          change(
            stored: const [],
            choices: [min15, MomentReminder(DateTime.utc(2026, 12, 10, 8, 45))],
          ),
        ),
        hasLength(1),
      );
    });
  });

  group('Zeitpunkt der Erinnerung zeigen', () {
    test('an appointment with a time counts from its start in the '
        'household', () {
      final anchor = reminderAnchor(
        start: '2026-12-10T10:00',
        allDay: false,
        zone: berlin,
      );
      expect(anchor, start);
      expect(reminderMoments(const [hour1], anchor!), [
        DateTime.utc(2026, 12, 10, 8),
      ]);
    });

    test('an appointment of whole days counts from nine in the morning in '
        'the household', () {
      final anchor = reminderAnchor(
        start: '2026-12-16',
        allDay: true,
        zone: berlin,
      );
      expect(anchor, DateTime.utc(2026, 12, 16, 8));
      expect(reminderMoments(const [hour1], anchor!), [
        DateTime.utc(2026, 12, 16, 7),
      ]);
      // In summer nine in Berlin is seven in UTC.
      expect(
        reminderAnchor(start: '2026-07-10', allDay: true, zone: berlin),
        DateTime.utc(2026, 7, 10, 7),
      );
    });

    test('an imported appointment counts from the instant it carries', () {
      expect(
        reminderAnchor(
          start: '2026-11-30T17:00:00Z',
          allDay: false,
          zone: berlin,
        ),
        DateTime.utc(2026, 11, 30, 17),
      );
      expect(
        reminderAnchor(start: 'irgendwann', allDay: false, zone: berlin),
        isNull,
      );
    });

    test('what the form shows counts from the same moments', () {
      final timed = EventDraft(
        title: 'Zahnarzt',
        start: DateTime.utc(2026, 12, 10, 10),
      );
      expect(draftAnchor(timed, zone: berlin, device: atHome), start);
      // Nine in Lisbon is ten in Berlin: the same appointment.
      final away = EventDraft(
        title: 'Zahnarzt',
        start: DateTime.utc(2026, 12, 10, 9),
      );
      expect(draftAnchor(away, zone: berlin, device: inLisbon), start);

      final wholeDay = EventDraft(
        title: 'Ferien',
        start: DateTime.utc(2026, 12, 16),
        allDay: true,
      );
      for (final device in [atHome, inLisbon]) {
        expect(
          draftAnchor(wholeDay, zone: berlin, device: device),
          DateTime.utc(2026, 12, 16, 8),
        );
      }
    });

    test('a lead time the web app made up shows as a moment of its own', () {
      final ninetyMinutes = DateTime.utc(2026, 12, 10, 7, 30);
      expect(reminderChoices([ninetyMinutes], start), [
        MomentReminder(ninetyMinutes),
      ]);
    });

    test('a reminder after the start shows as a moment of its own', () {
      final after = DateTime.utc(2026, 12, 10, 12);
      expect(reminderChoices([after], start), [MomentReminder(after)]);
    });

    test('stored reminders show the earliest first, each once', () {
      expect(
        reminderChoices([
          DateTime.utc(2026, 12, 10, 9),
          DateTime.utc(2026, 12, 9, 9),
          DateTime.utc(2026, 12, 10, 9),
        ], start),
        const [day1, atStart],
      );
    });
  });

  group('Erinnerungen folgen dem Beginn', () {
    final moved = DateTime.utc(2026, 12, 10, 13);

    test('a lead time keeps its distance when the start moves, though '
        'nobody touched it', () {
      final stored = [DateTime.utc(2026, 12, 10, 8)];
      expect(
        sent(
          change(
            stored: stored,
            choices: reminderChoices(stored, start),
            touched: false,
            anchor: moved,
          ),
        ),
        [DateTime.utc(2026, 12, 10, 12)],
      );
    });

    test('reminders set in the web app move with an appointment that is '
        'moved by a week', () {
      final stored = [
        DateTime.utc(2026, 12, 9, 9),
        DateTime.utc(2026, 12, 10, 8, 45),
      ];
      expect(
        sent(
          change(
            stored: stored,
            choices: reminderChoices(stored, start),
            touched: false,
            anchor: start.add(const Duration(days: 7)),
          ),
        ),
        [DateTime.utc(2026, 12, 16, 9), DateTime.utc(2026, 12, 17, 8, 45)],
      );
    });

    test('a moment of its own stays where it is', () {
      final own = DateTime.utc(2026, 12, 10, 7, 30);
      expect(
        change(
          stored: [own],
          choices: reminderChoices([own], start),
          touched: false,
          anchor: moved,
        ),
        isA<KeepEventReminders>(),
      );
    });

    test('of a lead time and a moment of its own only the lead time moves', () {
      final own = DateTime.utc(2026, 12, 10, 7, 30);
      final stored = [own, DateTime.utc(2026, 12, 10, 8)];
      expect(
        sent(
          change(
            stored: stored,
            choices: reminderChoices(stored, start),
            touched: false,
            anchor: moved,
          ),
        ),
        [own, DateTime.utc(2026, 12, 10, 12)],
      );
    });

    test('reminders the device could not read are left to the server '
        'until they are read', () {
      expect(
        change(stored: null, choices: const [], touched: false, anchor: moved),
        isA<KeepEventReminders>(),
      );
    });
  });

  group('Erinnerungen an Serien', () {
    test('all occurrences replace the list of the series, counted from its '
        'first start', () {
      final firstStart = DateTime.utc(2026, 12, 7, 17);
      expect(
        sent(
          change(
            scope: EventScope.all,
            stored: const [],
            choices: const [min15],
            anchor: firstStart,
          ),
        ),
        [DateTime.utc(2026, 12, 7, 16, 45)],
      );
    });

    test('one occurrence takes lead times in minutes, the longest first', () {
      expect(
        offsets(
          change(
            scope: EventScope.thisOnly,
            stored: const [],
            choices: const [min15, day1, hour1],
          ),
        ),
        [1440, 60, 15],
      );
    });

    test('one occurrence takes a moment of its own as its distance', () {
      expect(
        offsets(
          change(
            scope: EventScope.thisOnly,
            stored: const [],
            choices: [MomentReminder(DateTime.utc(2026, 12, 10, 7, 30))],
          ),
        ),
        [90],
      );
    });

    test('left alone, one occurrence and this and all following send '
        'nothing: the server keeps or inherits them', () {
      for (final scope in [EventScope.thisOnly, EventScope.following]) {
        expect(
          change(
            scope: scope,
            stored: [DateTime.utc(2026, 12, 10, 8)],
            choices: const [hour1],
            touched: false,
            anchor: start.add(const Duration(hours: 2)),
          ),
          isA<KeepEventReminders>(),
          reason: scope.name,
        );
      }
    });

    test('this and all following take lead times, and an empty list when '
        'all were taken away', () {
      expect(
        offsets(
          change(
            scope: EventScope.following,
            stored: const [],
            choices: const [hour1],
          ),
        ),
        [60],
      );
      expect(
        offsets(
          change(
            scope: EventScope.following,
            stored: const [],
            choices: const [],
          ),
        ),
        isEmpty,
      );
    });

    test('a moment after the start cannot be chosen where lead times go', () {
      final after = [MomentReminder(DateTime.utc(2026, 12, 10, 10))];
      for (final scope in [EventScope.thisOnly, EventScope.following]) {
        expect(
          reminderProblem(
            scope: scope,
            touched: true,
            choices: after,
            anchor: start,
          ),
          ReminderProblem.afterStart,
          reason: scope.name,
        );
      }
      // A single appointment and a series keep moments, wherever they lie.
      for (final scope in [EventScope.single, EventScope.all]) {
        expect(
          reminderProblem(
            scope: scope,
            touched: true,
            choices: after,
            anchor: start,
          ),
          isNull,
          reason: scope.name,
        );
      }
      // The start itself is the latest there is.
      expect(
        reminderProblem(
          scope: EventScope.thisOnly,
          touched: true,
          choices: const [atStart],
          anchor: start,
        ),
        isNull,
      );
    });

    test('the same lead times as the series cannot be set at one '
        'occurrence: the server would remind of nothing', () {
      ReminderProblem? problem(
        List<ReminderChoice> choices,
        List<int> series, {
        EventScope scope = EventScope.thisOnly,
        bool touched = true,
      }) => reminderProblem(
        scope: scope,
        touched: touched,
        choices: choices,
        anchor: start,
        seriesLeads: series,
      );

      expect(problem(const [min15], [15]), ReminderProblem.sameAsSeries);
      expect(
        problem(const [hour1, min15], [15, 60]),
        ReminderProblem.sameAsSeries,
      );
      // A moment of its own a quarter of an hour before is the same thing.
      expect(
        problem([MomentReminder(DateTime.utc(2026, 12, 10, 8, 45))], [15]),
        ReminderProblem.sameAsSeries,
      );
      expect(problem(const [hour1], [15]), isNull);
      expect(problem(const [min15, hour1], [15]), isNull);
      expect(problem(const [min15], const []), isNull);
      // None at the occurrence where the series has none is no reminder
      // either way.
      expect(problem(const [], const []), isNull);
      expect(problem(const [], [15]), isNull);
      // Left alone nothing is sent, so nothing can go wrong.
      expect(problem(const [min15], [15], touched: false), isNull);
      // A series of its own gets them at its own first start.
      expect(problem(const [min15], [15], scope: EventScope.following), isNull);
    });
  });

  test('a moment goes to the server as UTC to the second', () {
    expect(
      remindAtStamp(DateTime.utc(2026, 12, 10, 8, 45)),
      '2026-12-10T08:45:00Z',
    );
    expect(
      remindAtStamp(DateTime.utc(2026, 12, 10, 8, 45, 30, 250)),
      '2026-12-10T08:45:30Z',
    );
  });
}
