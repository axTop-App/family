import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/repeat.dart';

void main() {
  group('the rules the app writes', () {
    test('are those of the web app\'s form', () {
      expect(ruleOf(const NoRepeat()), isNull);
      expect(ruleOf(const RuleRepeat(RepeatFreq.daily)), 'FREQ=DAILY');
      expect(
        ruleOf(const RuleRepeat(RepeatFreq.weekly, interval: 2)),
        'FREQ=WEEKLY;INTERVAL=2',
      );
      expect(
        ruleOf(
          const RuleRepeat(
            RepeatFreq.weekly,
            interval: 2,
            days: ['MO', 'TH'],
            count: 6,
          ),
        ),
        'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH;COUNT=6',
      );
      expect(
        ruleOf(
          const RuleRepeat(
            RepeatFreq.monthly,
            lastDay: true,
            until: '2027-06-30',
          ),
        ),
        'FREQ=MONTHLY;BYMONTHDAY=-1;UNTIL=20270630',
      );
      expect(
        ruleOf(const RuleRepeat(RepeatFreq.yearly, interval: 99)),
        'FREQ=YEARLY;INTERVAL=99',
      );
    });

    test('carry weekdays only weekly and the month end only monthly', () {
      expect(
        ruleOf(const RuleRepeat(RepeatFreq.daily, days: ['MO'])),
        'FREQ=DAILY',
      );
      expect(
        ruleOf(const RuleRepeat(RepeatFreq.weekly, lastDay: true)),
        'FREQ=WEEKLY',
      );
    });

    test('end on a plain day, or after a number, never both', () {
      expect(
        ruleOf(const RuleRepeat(RepeatFreq.daily, until: '2026-12-20')),
        'FREQ=DAILY;UNTIL=20261220',
      );
      expect(
        ruleOf(
          const RuleRepeat(RepeatFreq.daily, until: '2026-12-20', count: 3),
        ),
        'FREQ=DAILY;COUNT=3',
      );
    });

    test('are read back as what was chosen', () {
      for (final repeat in [
        for (final freq in RepeatFreq.values)
          for (final interval in [1, 3])
            for (final end in [(null, null), ('2026-12-20', null), (null, 12)])
              RuleRepeat(
                freq,
                interval: interval,
                until: end.$1,
                count: end.$2,
              ),
        const RuleRepeat(RepeatFreq.weekly, days: ['MO', 'WE', 'FR']),
        const RuleRepeat(RepeatFreq.monthly, interval: 2, lastDay: true),
      ]) {
        expect(repeatOf(ruleOf(repeat)), repeat, reason: '$repeat');
      }
      expect(repeatOf(null), const NoRepeat());
      expect(repeatOf(''), const NoRepeat());
    });
  });

  group('a stored rule', () {
    test('with an interval of one, an end with a time of day or days out of '
        'order is still one of the app\'s own', () {
      expect(
        repeatOf('FREQ=WEEKLY;INTERVAL=1'),
        const RuleRepeat(RepeatFreq.weekly),
      );
      expect(
        repeatOf('FREQ=DAILY;UNTIL=20261220T225959Z'),
        const RuleRepeat(RepeatFreq.daily, until: '2026-12-20'),
      );
      expect(
        repeatOf('UNTIL=20261220;FREQ=MONTHLY'),
        const RuleRepeat(RepeatFreq.monthly, until: '2026-12-20'),
      );
      expect(
        repeatOf('FREQ=WEEKLY;BYDAY=FR,MO'),
        const RuleRepeat(RepeatFreq.weekly, days: ['MO', 'FR']),
      );
    });

    test('from a connected calendar carry the name of their line and are '
        'read without it, as in the web app', () {
      expect(
        repeatOf('RRULE:FREQ=WEEKLY;BYDAY=WE'),
        const RuleRepeat(RepeatFreq.weekly, days: ['WE']),
      );
      expect(
        repeatOf('rrule:FREQ=DAILY;COUNT=3'),
        const RuleRepeat(RepeatFreq.daily, count: 3),
      );
      // What the form cannot show stays word for word, with its name.
      expect(
        repeatOf('RRULE:FREQ=MONTHLY;BYDAY=2TU,3TU'),
        const ForeignRepeat('RRULE:FREQ=MONTHLY;BYDAY=2TU,3TU'),
      );
    });

    test('names a weekday of the month, in either way of writing', () {
      const third = RuleRepeat(RepeatFreq.monthly, nth: MonthWeekday(3, 'SU'));
      expect(ruleOf(third), 'FREQ=MONTHLY;BYDAY=3SU');
      for (final rule in [
        'FREQ=MONTHLY;BYDAY=3SU',
        'FREQ=MONTHLY;BYDAY=+3SU',
        'FREQ=MONTHLY;BYDAY=SU;BYSETPOS=3',
      ]) {
        expect(repeatOf(rule), third, reason: rule);
      }
      const last = RuleRepeat(
        RepeatFreq.monthly,
        interval: 2,
        nth: MonthWeekday(-1, 'FR'),
        count: 4,
      );
      expect(ruleOf(last), 'FREQ=MONTHLY;INTERVAL=2;BYDAY=-1FR;COUNT=4');
      expect(repeatOf(ruleOf(last)), last);
    });

    test('the form cannot show is foreign and stays as it is', () {
      for (final rule in [
        'FREQ=MONTHLY;BYDAY=MO',
        'FREQ=MONTHLY;BYDAY=5MO',
        'FREQ=MONTHLY;BYDAY=-2MO',
        'FREQ=MONTHLY;BYDAY=MO;BYSETPOS=5',
        'FREQ=MONTHLY;BYDAY=2MO;BYSETPOS=1',
        'FREQ=MONTHLY;BYDAY=2MO;BYMONTHDAY=-1',
        'FREQ=WEEKLY;BYDAY=2MO',
        'FREQ=WEEKLY;BYDAY=MO;BYSETPOS=1',
        'FREQ=MONTHLY;BYMONTHDAY=15',
        'FREQ=WEEKLY;BYMONTHDAY=-1',
        'FREQ=WEEKLY;BYDAY=MO,MO',
        'FREQ=DAILY;COUNT=3;UNTIL=20270101',
        'FREQ=DAILY;COUNT=0',
        'FREQ=DAILY;COUNT=12345',
        'FREQ=DAILY;INTERVAL=0',
        'FREQ=DAILY;INTERVAL=100',
        'FREQ=YEARLY;BYMONTH=3',
        'FREQ=HOURLY',
        'FREQ=DAILY;UNTIL=morgen',
        'FREQ=DAILY;FREQ=WEEKLY',
        'nonsense',
      ]) {
        expect(repeatOf(rule), ForeignRepeat(rule), reason: rule);
        expect(ruleOf(repeatOf(rule)), rule, reason: rule);
      }
    });
  });

  group('a weekday of the month', () {
    test('is proposed by the day; a fifth is the last', () {
      expect(monthWeekdayOf('2026-12-17'), const MonthWeekday(3, 'TH'));
      expect(monthWeekdayOf('2026-12-31'), const MonthWeekday(-1, 'TH'));
      expect(monthWeekdayOf('2026-12-25'), const MonthWeekday(4, 'FR'));
      expect(
        monthWeekdayOf('2026-12-25', preferLast: true),
        const MonthWeekday(-1, 'FR'),
      );
      expect(monthWeekdayOf('2026-02-30'), isNull);
    });

    test('falls on a day of every month, past the end of the year too', () {
      expect(
        monthWeekdayIn(2027, 2, const MonthWeekday(1, 'MO')),
        '2027-02-01',
      );
      expect(
        monthWeekdayIn(2027, 2, const MonthWeekday(-1, 'SU')),
        '2027-02-28',
      );
      expect(
        monthWeekdayIn(2026, 14, const MonthWeekday(4, 'SA')),
        '2027-02-27',
      );
      expect(
        monthWeekdayIn(2026, 12, const MonthWeekday(-1, 'TH')),
        '2026-12-31',
      );
    });

    test('begins in the month of the start, else an interval later', () {
      const third = MonthWeekday(3, 'TH');
      expect(firstMonthWeekday('2027-01-01', third), '2027-01-21');
      expect(firstMonthWeekday('2027-01-21', third), '2027-01-21');
      expect(firstMonthWeekday('2027-01-22', third), '2027-02-18');
      expect(firstMonthWeekday('2027-01-22', third, 3), '2027-04-15');
    });

    test('moves along with a start that met it, and only then', () {
      const third = MonthWeekday(3, 'TH');
      expect(
        followedMonthWeekday(third, '2026-12-17', '2026-12-08'),
        const MonthWeekday(2, 'TU'),
      );
      // Meant differently from the start: stays.
      expect(followedMonthWeekday(third, '2026-12-16', '2026-12-08'), third);
      // The last stays the last where the new day is one.
      expect(
        followedMonthWeekday(
          const MonthWeekday(-1, 'TH'),
          '2026-12-31',
          '2026-12-25',
        ),
        const MonthWeekday(-1, 'FR'),
      );
    });
  });

  group('the weekdays of a weekly rule', () {
    // 17.12.2026 is a Thursday.
    test('show the weekday of the start while none is chosen', () {
      expect(shownRepeatDays(const [], '2026-12-17'), ['TH']);
      expect(shownRepeatDays(const ['MO'], '2026-12-17'), ['MO']);
    });

    test('a tap changes what is shown, and none left is the start again', () {
      var days = tappedRepeatDays(const [], '2026-12-17', 'MO');
      expect(days, ['MO', 'TH']);
      days = tappedRepeatDays(days, '2026-12-17', 'TH');
      expect(days, ['MO']);
      days = tappedRepeatDays(days, '2026-12-17', 'MO');
      expect(days, isEmpty);
      expect(ruleOf(RuleRepeat(RepeatFreq.weekly, days: days)), 'FREQ=WEEKLY');
      // A tap on the shown start day alone leaves nothing chosen.
      expect(tappedRepeatDays(const [], '2026-12-17', 'TH'), isEmpty);
    });
  });

  group('a series that ends before it starts', () {
    test('is one whose last day lies before the first', () {
      const daily = RuleRepeat(RepeatFreq.daily, until: '2026-12-01');
      expect(endsBeforeStart(daily, '2026-12-02'), isTrue);
      // An end on the first day is a series of one occurrence.
      expect(endsBeforeStart(daily, '2026-12-01'), isFalse);
      expect(endsBeforeStart(daily, '2026-11-30'), isFalse);
    });

    test('is never one without an end day, or a foreign one', () {
      expect(
        endsBeforeStart(const RuleRepeat(RepeatFreq.weekly), '2026-12-02'),
        isFalse,
      );
      expect(
        endsBeforeStart(
          const RuleRepeat(RepeatFreq.weekly, count: 2),
          '2026-12-02',
        ),
        isFalse,
      );
      expect(endsBeforeStart(const NoRepeat(), '2026-12-02'), isFalse);
      expect(
        endsBeforeStart(
          const ForeignRepeat('FREQ=DAILY;COUNT=2;UNTIL=20200101'),
          '2026-12-02',
        ),
        isFalse,
      );
    });
  });
}
