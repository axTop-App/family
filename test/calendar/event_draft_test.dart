import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/event_draft.dart';
import 'package:yuvomi_mobile/core/calendar/event_scope.dart';
import 'package:yuvomi_mobile/core/calendar/repeat.dart';

import '../support/events.dart';
import '../support/zones.dart';

void main() {
  const berlin = 'Europe/Berlin';
  final atHome = deviceAt(berlin);
  final inLisbon = deviceAt('Europe/Lisbon');

  DateTime at(int year, int month, int day, [int hour = 0, int minute = 0]) =>
      DateTime.utc(year, month, day, hour, minute);

  EventDraft draft({
    String title = 'Zahnarzt',
    DateTime? start,
    DateTime? end,
    bool allDay = false,
    Repeat repeat = const NoRepeat(),
    String location = '',
    String description = '',
    List<int> assignees = const [],
    String visibility = 'all',
    int? calendarId,
  }) => EventDraft(
    title: title,
    start: start ?? at(2026, 12, 3, 9),
    end: end,
    allDay: allDay,
    repeat: repeat,
    location: location,
    description: description,
    assignees: assignees,
    visibility: visibility,
    calendarId: calendarId,
  );

  Map<String, dynamic> created(EventDraft after, {Device? device}) => eventBody(
    before: null,
    after: after,
    scope: EventScope.single,
    zone: berlin,
    device: device ?? atHome,
  );

  Map<String, dynamic> changed(
    EventDraft before,
    EventDraft after, {
    EventScope scope = EventScope.single,
    Device? device,
    String? seriesStart,
    String? seriesEnd,
    String? seriesZone,
  }) => eventBody(
    before: before,
    after: after,
    scope: scope,
    zone: berlin,
    device: device ?? atHome,
    series: seriesStart == null
        ? null
        : (start: seriesStart, end: seriesEnd, zone: seriesZone),
  );

  group('Termin anlegen', () {
    test('on a chosen day the form proposes nine to ten', () {
      final proposed = newEventDraft(
        day: '2026-12-03',
        now: at(2026, 11, 25, 14, 20),
      );
      expect(proposed.start, at(2026, 12, 3, 9));
      expect(proposed.end, at(2026, 12, 3, 10));
      expect(proposed.allDay, isFalse);
      expect(proposed.visibility, 'all');
      expect(proposed.assignees, isEmpty);
      expect(proposed.repeat, const NoRepeat());
    });

    test('today it proposes the next full hour', () {
      final proposed = newEventDraft(
        day: '2026-11-25',
        now: at(2026, 11, 25, 14, 20),
      );
      expect(proposed.start, at(2026, 11, 25, 15));
      expect(proposed.end, at(2026, 11, 25, 16));
    });

    test('late at night the next full hour is tomorrow', () {
      final proposed = newEventDraft(
        day: '2026-11-25',
        now: at(2026, 11, 25, 23, 20),
      );
      expect(proposed.start, at(2026, 11, 26, 0));
      expect(proposed.end, at(2026, 11, 26, 1));
    });

    test('without a title it cannot be saved', () {
      expect(problemsOf(draft(title: '')), {DraftProblem.titleMissing});
      expect(problemsOf(draft(title: '   ')), {DraftProblem.titleMissing});
      expect(problemsOf(draft()), isEmpty);
    });

    test('with nothing but a title the server is sent title and time, and '
        'chooses the rest itself', () {
      final proposed = newEventDraft(
        day: '2026-12-03',
        now: at(2026, 11, 25, 14, 20),
      ).copyWith(title: ' Zahnarzt ');
      expect(created(proposed), {
        'title': 'Zahnarzt',
        'start_datetime': '2026-12-03T09:00',
        'end_datetime': '2026-12-03T10:00',
        'all_day': false,
      });
    });

    test('everything a person entered goes along', () {
      expect(
        created(
          draft(
            end: at(2026, 12, 3, 10),
            location: 'Praxis Dr. Weiß',
            description: 'Karte mitnehmen',
            assignees: [2, 1],
            visibility: 'assignees',
            calendarId: 2,
            repeat: const RuleRepeat(RepeatFreq.weekly, until: '2027-01-07'),
          ),
        ),
        {
          'title': 'Zahnarzt',
          'start_datetime': '2026-12-03T09:00',
          'end_datetime': '2026-12-03T10:00',
          'all_day': false,
          'location': 'Praxis Dr. Weiß',
          'description': 'Karte mitnehmen',
          'assigned_to': [2, 1],
          'visibility': 'assignees',
          'local_calendar_id': 2,
          'recurrence_rule': 'FREQ=WEEKLY;UNTIL=20270107',
        },
      );
    });
  });

  group('Beginn und Ende', () {
    test('the end moves with the start, so the length stays', () {
      final before = draft(
        start: at(2026, 12, 3, 15),
        end: at(2026, 12, 3, 16, 30),
      );
      final after = withStart(before, at(2026, 12, 3, 17));
      expect(after.start, at(2026, 12, 3, 17));
      expect(after.end, at(2026, 12, 3, 18, 30));

      final nextDay = withStart(before, at(2026, 12, 4, 23));
      expect(nextDay.end, at(2026, 12, 5, 0, 30));
    });

    test('without an end there is nothing to move', () {
      final after = withStart(draft(), at(2026, 12, 4, 8));
      expect(after.start, at(2026, 12, 4, 8));
      expect(after.end, isNull);
    });

    test('an end before the start cannot be saved', () {
      final wrong = draft(start: at(2026, 12, 3, 10), end: at(2026, 12, 3, 9));
      expect(problemsOf(wrong), {DraftProblem.endBeforeStart});
      // An end at the start is an appointment of no length.
      expect(problemsOf(draft(end: at(2026, 12, 3, 9))), isEmpty);
    });

    test('removing the end clears it on the server', () {
      final before = draft(end: at(2026, 12, 3, 10));
      expect(changed(before, before.withEnd(null)), {
        'start_datetime': '2026-12-03T09:00',
        'end_datetime': null,
      });
    });
  });

  group('Ganztägige Termine', () {
    test('one day goes to the server as that day, without a time', () {
      final day = draft(start: at(2026, 11, 27), allDay: true);
      expect(created(day), {
        'title': 'Zahnarzt',
        'start_datetime': '2026-11-27',
        'all_day': true,
      });
    });

    test('several days go with their last day, which counts', () {
      final days = draft(
        title: 'Urlaub',
        start: at(2026, 11, 28),
        end: at(2026, 12, 2),
        allDay: true,
      );
      expect(created(days)['start_datetime'], '2026-11-28');
      expect(created(days)['end_datetime'], '2026-12-02');
    });

    test('whole days stand on their dates wherever the device is', () {
      final day = draft(start: at(2026, 11, 27), allDay: true);
      expect(created(day, device: inLisbon)['start_datetime'], '2026-11-27');
    });

    test('a last day before the first cannot be saved', () {
      final wrong = draft(
        start: at(2026, 12, 2),
        end: at(2026, 11, 28),
        allDay: true,
      );
      expect(problemsOf(wrong), {DraftProblem.endBeforeStart});
    });

    test('turning "all day" on keeps the days the appointment touched', () {
      final oneDay = withAllDay(
        draft(start: at(2026, 12, 3, 9), end: at(2026, 12, 3, 10)),
        true,
      );
      expect(oneDay.allDay, isTrue);
      expect(oneDay.start, at(2026, 12, 3));
      expect(oneDay.end, isNull);

      final overnight = withAllDay(
        draft(start: at(2026, 12, 3, 22), end: at(2026, 12, 4, 2)),
        true,
      );
      expect(overnight.start, at(2026, 12, 3));
      expect(overnight.end, at(2026, 12, 4));
    });

    test('turning it off proposes nine to ten on the first day', () {
      final timed = withAllDay(
        draft(start: at(2026, 11, 27), allDay: true),
        false,
      );
      expect(timed.allDay, isFalse);
      expect(timed.start, at(2026, 11, 27, 9));
      expect(timed.end, at(2026, 11, 27, 10));

      final several = withAllDay(
        draft(start: at(2026, 11, 28), end: at(2026, 12, 2), allDay: true),
        false,
      );
      expect(several.start, at(2026, 11, 28, 9));
      expect(several.end, at(2026, 12, 2, 10));
    });

    test('from whole days to a time the server is told both', () {
      final before = draft(start: at(2026, 11, 27), allDay: true);
      expect(changed(before, withAllDay(before, false)), {
        'all_day': false,
        'start_datetime': '2026-11-27T09:00',
        'end_datetime': '2026-11-27T10:00',
      });
    });
  });

  group('Uhrzeiten im Formular', () {
    test('a device at home sends what its clock shows', () {
      final evening = draft(start: at(2026, 12, 3, 19));
      expect(created(evening)['start_datetime'], '2026-12-03T19:00');
    });

    test('a device in another zone sends the time of the household', () {
      final evening = draft(
        start: at(2026, 12, 3, 18),
        end: at(2026, 12, 3, 19, 30),
      );
      final body = created(evening, device: inLisbon);
      expect(body['start_datetime'], '2026-12-03T19:00');
      expect(body['end_datetime'], '2026-12-03T20:30');
    });

    test('late in the evening there, it is the next day at home', () {
      final late = draft(start: at(2026, 11, 30, 23, 30));
      expect(
        created(late, device: inLisbon)['start_datetime'],
        '2026-12-01T00:30',
      );
    });

    test('as long as the household\'s zone is not known the device\'s '
        'counts', () {
      final evening = draft(start: at(2026, 12, 3, 18));
      final body = eventBody(
        before: null,
        after: evening,
        scope: EventScope.single,
        device: inLisbon,
      );
      expect(body['start_datetime'], '2026-12-03T18:00');
    });

    test('in summer the hour between the zones is the same hour', () {
      final summer = draft(start: at(2026, 7, 10, 18));
      expect(
        created(summer, device: inLisbon)['start_datetime'],
        '2026-07-10T19:00',
      );
    });
  });

  group('Termin bearbeiten', () {
    final stored = draft(
      start: at(2026, 12, 3, 9),
      end: at(2026, 12, 3, 10),
      location: 'Praxis',
      description: 'Karte mitnehmen',
      assignees: [1],
    );

    test('only a changed title goes to the server', () {
      expect(changed(stored, stored.copyWith(title: 'Zahnärztin')), {
        'title': 'Zahnärztin',
      });
    });

    test('an emptied place is cleared', () {
      expect(changed(stored, stored.copyWith(location: '  ')), {
        'location': null,
      });
      expect(changed(stored, stored.copyWith(description: '')), {
        'description': null,
      });
    });

    test('nothing changed sends nothing', () {
      expect(changed(stored, stored), isEmpty);
      expect(changed(stored, stored.copyWith(title: ' Zahnarzt ')), isEmpty);
    });

    test('start and end go together, and only when the time changed', () {
      final moved = withStart(stored, at(2026, 12, 4, 14));
      expect(changed(stored, moved), {
        'start_datetime': '2026-12-04T14:00',
        'end_datetime': '2026-12-04T15:00',
      });
      expect(changed(stored, stored.withEnd(at(2026, 12, 3, 11))), {
        'start_datetime': '2026-12-03T09:00',
        'end_datetime': '2026-12-03T11:00',
      });
    });

    test('people, visibility and calendar go when they changed', () {
      expect(changed(stored, stored.copyWith(assignees: [1, 2])), {
        'assigned_to': [1, 2],
      });
      expect(changed(stored, stored.copyWith(assignees: [])), {
        'assigned_to': null,
      });
      expect(changed(stored, stored.copyWith(visibility: 'private')), {
        'visibility': 'private',
      });
      final filed = stored.withCalendar(1);
      expect(changed(filed, filed.withCalendar(2)), {'local_calendar_id': 2});
      // Where the form did not know the calendar, it does not send one.
      expect(changed(filed, filed.withCalendar(null)), isEmpty);
    });

    test('an imported appointment keeps the instant it came with when '
        'only its title changes', () {
      final row = event(
        'Import UTC',
        '2026-11-30T17:00:00Z',
        end: '2026-11-30T18:00:00Z',
      );
      final before = draftOf(row, zone: berlin, device: atHome)!;
      expect(before.start, at(2026, 11, 30, 18));
      expect(changed(before, before.copyWith(title: 'Import')), {
        'title': 'Import',
      });
    });

    test('a repetition that was added, changed or removed goes as a rule', () {
      expect(
        changed(
          stored,
          stored.copyWith(repeat: const RuleRepeat(RepeatFreq.weekly)),
        ),
        {'recurrence_rule': 'FREQ=WEEKLY'},
      );
      final weekly = stored.copyWith(
        repeat: const RuleRepeat(RepeatFreq.weekly),
      );
      expect(
        changed(
          weekly,
          weekly.copyWith(repeat: const NoRepeat()),
          scope: EventScope.all,
        ),
        {'recurrence_rule': null},
      );
    });
  });

  group('Angaben je Umfang', () {
    final weekly = draft(
      title: 'Chor',
      start: at(2026, 12, 14, 18),
      end: at(2026, 12, 14, 19),
      repeat: const RuleRepeat(RepeatFreq.weekly),
    ).withCalendar(1);
    final everything = weekly
        .copyWith(
          title: 'Chor im Dom',
          repeat: const RuleRepeat(RepeatFreq.weekly, interval: 2),
        )
        .withCalendar(2);

    test('one occurrence takes neither a repetition nor a calendar', () {
      expect(changed(weekly, everything, scope: EventScope.thisOnly), {
        'title': 'Chor im Dom',
      });
    });

    test('this and all following take a repetition, no calendar', () {
      expect(changed(weekly, everything, scope: EventScope.following), {
        'title': 'Chor im Dom',
        'recurrence_rule': 'FREQ=WEEKLY;INTERVAL=2',
      });
    });

    test('all occurrences take everything', () {
      expect(changed(weekly, everything, scope: EventScope.all), {
        'title': 'Chor im Dom',
        'local_calendar_id': 2,
        'recurrence_rule': 'FREQ=WEEKLY;INTERVAL=2',
      });
    });

    test('a foreign rule is never sent, whatever else changes', () {
      const web = ForeignRepeat('FREQ=MONTHLY;BYDAY=MO');
      final series = weekly.copyWith(repeat: web);
      for (final scope in EventScope.values) {
        expect(
          changed(series, series.copyWith(location: 'Dom'), scope: scope),
          {'location': 'Dom'},
          reason: scope.name,
        );
      }
      expect(
        created(series).containsKey('recurrence_rule'),
        isTrue,
        reason: 'a new series is sent with the rule it has',
      );
    });
  });

  group('Ein Wochentag im Monat', () {
    // Every third Thursday; the start of the series lies before the first.
    const nth = RuleRepeat(RepeatFreq.monthly, nth: MonthWeekday(3, 'TH'));
    final occurrence = draft(
      title: 'Stammtisch',
      start: at(2027, 3, 18, 19),
      end: at(2027, 3, 18, 21),
      repeat: nth,
    );
    Map<String, dynamic> all(
      EventDraft after, {
      String seriesStart = '2027-01-01T19:00',
      EventDraft? before,
    }) => changed(
      before ?? occurrence,
      after,
      scope: EventScope.all,
      seriesStart: seriesStart,
    );

    test('another one goes on from the first occurrence', () {
      expect(
        all(
          occurrence.copyWith(
            repeat: nth.copyWith(nth: () => const MonthWeekday(1, 'MO')),
          ),
        ),
        {
          'start_datetime': '2027-01-21T19:00',
          'end_datetime': '2027-01-21T21:00',
          'recurrence_rule': 'FREQ=MONTHLY;BYDAY=1MO',
        },
      );
    });

    test('an occurrence moved within its month keeps the month of the '
        'series', () {
      expect(
        all(
          withStart(occurrence, at(2027, 3, 9, 19)).copyWith(
            repeat: nth.copyWith(nth: () => const MonthWeekday(2, 'TU')),
          ),
        ),
        {
          'start_datetime': '2027-01-12T19:00',
          'end_datetime': '2027-01-12T21:00',
          'recurrence_rule': 'FREQ=MONTHLY;BYDAY=2TU',
        },
      );
    });

    test('another time of day leaves the day of the series', () {
      expect(all(withStart(occurrence, at(2027, 3, 18, 20))), {
        'start_datetime': '2027-01-01T20:00',
        'end_datetime': '2027-01-01T22:00',
      });
    });

    test('a title alone sends no start', () {
      expect(all(occurrence.copyWith(title: 'Runde')), {'title': 'Runde'});
    });
  });

  test('a thin band is sent where it is one, and where it changes', () {
    expect(created(draft()).containsKey('is_marker'), isFalse);
    expect(created(draft().copyWith(marker: true))['is_marker'], isTrue);
    expect(changed(draft().copyWith(marker: true), draft()), {
      'is_marker': false,
    });
  });

  group('Alle Termine einer Serie', () {
    // The series began on Monday, 7 December, at six in the evening.
    const seriesStart = '2026-12-07T18:00';
    final occurrence = draft(
      title: 'Chor',
      start: at(2027, 1, 4, 18),
      end: at(2027, 1, 4, 19),
      repeat: const RuleRepeat(RepeatFreq.weekly),
    );

    test('a new time of one occurrence is the new time of the series', () {
      expect(
        changed(
          occurrence,
          withStart(occurrence, at(2027, 1, 4, 17)),
          scope: EventScope.all,
          seriesStart: seriesStart,
        ),
        {
          'start_datetime': '2026-12-07T17:00',
          'end_datetime': '2026-12-07T18:00',
        },
      );
    });

    test('an occurrence moved by a day moves the series by a day', () {
      expect(
        changed(
          occurrence,
          withStart(occurrence, at(2027, 1, 5, 18)),
          scope: EventScope.all,
          seriesStart: seriesStart,
        ),
        {
          'start_datetime': '2026-12-08T18:00',
          'end_datetime': '2026-12-08T19:00',
        },
      );
    });

    test('the length the form shows is the length of every occurrence', () {
      expect(
        changed(
          occurrence,
          occurrence.withEnd(at(2027, 1, 4, 20, 30)),
          scope: EventScope.all,
          seriesStart: seriesStart,
        ),
        {
          'start_datetime': '2026-12-07T18:00',
          'end_datetime': '2026-12-07T20:30',
        },
      );
      expect(
        changed(
          occurrence,
          occurrence.withEnd(null),
          scope: EventScope.all,
          seriesStart: seriesStart,
        ),
        {'start_datetime': '2026-12-07T18:00', 'end_datetime': null},
      );
    });

    test('whole days move by days and keep how many they are', () {
      final days = draft(
        title: 'Ferien',
        start: at(2027, 2, 10),
        end: at(2027, 2, 12),
        allDay: true,
        repeat: const RuleRepeat(RepeatFreq.yearly),
      );
      expect(
        changed(
          days,
          withStart(days, at(2027, 2, 11)),
          scope: EventScope.all,
          seriesStart: '2026-02-10',
        ),
        {'start_datetime': '2026-02-11', 'end_datetime': '2026-02-13'},
      );
    });

    test('an occurrence in winter does not shift a series that began in '
        'summer by an hour', () {
      final winter = draft(
        title: 'Chor',
        start: at(2026, 12, 7, 18),
        end: at(2026, 12, 7, 19),
        repeat: const RuleRepeat(RepeatFreq.weekly),
      );
      expect(
        changed(
          winter,
          withStart(winter, at(2026, 12, 7, 19)),
          scope: EventScope.all,
          seriesStart: '2026-07-06T18:00',
        ),
        {
          'start_datetime': '2026-07-06T19:00',
          'end_datetime': '2026-07-06T20:00',
        },
      );
    });

    test('a device in another zone moves the series in the household\'s '
        'time', () {
      // Six in the evening at home shows as five in Lisbon.
      final shown = draft(
        title: 'Chor',
        start: at(2027, 1, 4, 17),
        end: at(2027, 1, 4, 18),
        repeat: const RuleRepeat(RepeatFreq.weekly),
      );
      expect(
        changed(
          shown,
          withStart(shown, at(2027, 1, 4, 18)),
          scope: EventScope.all,
          device: inLisbon,
          seriesStart: seriesStart,
        ),
        {
          'start_datetime': '2026-12-07T19:00',
          'end_datetime': '2026-12-07T20:00',
        },
      );
    });

    test('other fields need no start of the series; a moved time does', () {
      expect(
        changed(
          occurrence,
          occurrence.copyWith(location: 'Dom'),
          scope: EventScope.all,
        ),
        {'location': 'Dom'},
      );
      expect(
        () => changed(
          occurrence,
          withStart(occurrence, at(2027, 1, 4, 17)),
          scope: EventScope.all,
        ),
        throwsArgumentError,
      );
    });
  });

  group('the draft of an appointment the device holds', () {
    test('shows its times on the clock of the device', () {
      final row = event(
        'Elternabend',
        '2026-11-26T19:00',
        end: '2026-11-26T20:30',
        location: 'Schule, Raum 12',
        description: 'Bitte pünktlich',
        visibility: 'assignees',
      );
      final atHomeDraft = draftOf(row, zone: berlin, device: atHome)!;
      expect(atHomeDraft.title, 'Elternabend');
      expect(atHomeDraft.start, at(2026, 11, 26, 19));
      expect(atHomeDraft.end, at(2026, 11, 26, 20, 30));
      expect(atHomeDraft.location, 'Schule, Raum 12');
      expect(atHomeDraft.description, 'Bitte pünktlich');
      expect(atHomeDraft.visibility, 'assignees');

      final away = draftOf(row, zone: berlin, device: inLisbon)!;
      expect(away.start, at(2026, 11, 26, 18));
      expect(away.end, at(2026, 11, 26, 19, 30));
    });

    test('shows whole days as days, the last one included', () {
      final holiday = draftOf(
        event('Urlaub', '2026-11-28', end: '2026-12-02', allDay: true),
        zone: berlin,
        device: inLisbon,
      )!;
      expect(holiday.allDay, isTrue);
      expect(holiday.start, at(2026, 11, 28));
      expect(holiday.end, at(2026, 12, 2));

      final oneDay = draftOf(
        event('Wandertag', '2026-11-27', allDay: true),
        zone: berlin,
      )!;
      expect(oneDay.end, isNull);
    });

    test('names its repetition and puts the primary person first', () {
      final row = event(
        'Schwimmen',
        '2026-11-24T16:00',
        recurrenceRule: 'FREQ=WEEKLY',
        assignees: [
          (id: 1, name: 'Ada', color: '#FF2D55'),
          (id: 2, name: 'Ben', color: '#0A84FF'),
        ],
      );
      expect(
        draftOf(row, zone: berlin)!.repeat,
        const RuleRepeat(RepeatFreq.weekly),
      );
      expect(draftOf(row, zone: berlin)!.assignees, [1, 2]);
      expect(draftOf(row, zone: berlin, primaryAssignee: 2)!.assignees, [2, 1]);
      expect(draftOf(row, zone: berlin, primaryAssignee: 9)!.assignees, [1, 2]);
      expect(draftOf(row, zone: berlin, calendarId: 3)!.calendarId, 3);
    });

    test('saved unchanged, it sends nothing', () {
      final row = event(
        'Elternabend',
        '2026-11-26T19:00',
        end: '2026-11-26T20:30',
        location: 'Schule',
      );
      final before = draftOf(row, zone: berlin, device: inLisbon)!;
      expect(changed(before, before, device: inLisbon), isEmpty);
    });

    test('there is none of an appointment whose start cannot be read', () {
      expect(draftOf(event('Kaputt', 'irgendwann'), zone: berlin), isNull);
    });
  });

  group('Wiederholung wählen', () {
    test('a last day before the start cannot be saved', () {
      final wrong = draft(
        start: at(2026, 12, 8, 7),
        repeat: const RuleRepeat(RepeatFreq.daily, until: '2026-12-01'),
      );
      expect(problemsOf(wrong), {DraftProblem.repeatEndsBeforeStart});
      final onTheDay = draft(
        start: at(2026, 12, 8, 7),
        repeat: const RuleRepeat(RepeatFreq.daily, until: '2026-12-08'),
      );
      expect(problemsOf(onTheDay), isEmpty);
    });
  });
}
