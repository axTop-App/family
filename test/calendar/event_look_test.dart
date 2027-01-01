import 'dart:ui';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/features/calendar/event_look.dart';
import 'package:yuvomi_mobile/features/calendar/event_tile.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/events.dart';
import '../support/zones.dart';

void main() {
  final de = lookupAppLocalizations(const Locale('de'));
  final en = lookupAppLocalizations(const Locale('en'));
  const ada = (id: 1, name: 'Ada', color: '#FF2D55');
  const ben = (id: 2, name: 'Ben', color: '#0A84FF');

  setUpAll(initializeDateFormatting);

  test('an end without a time names its day only', () {
    final span = eventSpan(
      start: '2026-11-25T18:00',
      end: '2026-11-27',
      allDay: false,
      zone: 'Europe/Berlin',
      clock: deviceAt('Europe/Berlin').clock,
    )!;
    expect(eventWhen(de, span), [
      'Mi., 25. Nov., 18:00 –',
      'Fr., 27. Nov. 2026',
    ]);
    expect(dayRangeLabel('de', span), '25. Nov. 18:00 – 27. Nov.');
  });

  test('an appointment of a subscription says where it comes from', () {
    final e = event('Spiel', '2026-11-25T18:00');
    expect(icsSourceHint(de, e), isNull);
    expect(icsSourceHint(de, null), isNull);
    final subscribed = e.copyWith(externalSource: 'ics');
    expect(icsSourceHint(de, subscribed), de.eventIcsSource);
    expect(
      icsSourceHint(de, subscribed.copyWith(userModified: const Value(true))),
      '${de.eventIcsSource} ${de.eventIcsEdited}',
    );
  });

  group('the colour of an appointment', () {
    test('is its own colour, also when it is assigned to somebody', () {
      final e = event(
        'Elternabend',
        '2026-11-26T19:00',
        color: '#E11D48',
        sourceColor: '#111111',
        assignees: [ada],
      );
      expect(eventColor(e), '#E11D48');
    });

    test('is the colour of the first assigned person without one', () {
      final e = event(
        'Elternabend',
        '2026-11-26T19:00',
        sourceColor: '#111111',
        assignees: [ben, ada],
      );
      expect(eventColor(e), '#0A84FF');
    });

    test('is the colour of the calendar it comes from otherwise', () {
      expect(
        eventColor(
          event(
            'Müllabfuhr',
            '2026-11-26',
            sourceColor: '#111111',
            localCalendarColor: '#222222',
          ),
        ),
        '#111111',
      );
      expect(
        eventColor(
          event('Zahnarzt', '2026-11-26', localCalendarColor: '#222222'),
        ),
        '#222222',
      );
    });

    test('is left to the app with no colour, person or calendar colour', () {
      expect(eventColor(event('Zahnarzt', '2026-11-25T11:00')), isNull);
      expect(
        eventColor(event('Zahnarzt', '2026-11-25T11:00', color: ' ')),
        isNull,
      );
    });
  });

  group('the people of an appointment', () {
    test('come in the order of the server, the primary one first', () {
      final people = assigneesOf(
        event('Elternabend', '2026-11-26T19:00', assignees: [ben, ada]),
      );
      expect(
        [for (final p in people) (p.id, p.name, p.color)],
        [(2, 'Ben', '#0A84FF'), (1, 'Ada', '#FF2D55')],
      );
    });

    test('are nobody for an appointment without any', () {
      expect(assigneesOf(event('Zahnarzt', '2026-11-25T11:00')), isEmpty);
    });
  });

  group('birthdays and name days', () {
    final hilde = event(
      'Geburtstag: Oma Hilde',
      '2026-11-26',
      allDay: true,
      birthdayName: 'Oma Hilde',
      birthdayDate: '1950-11-26',
      birthdayKind: 'birthday',
    );

    test('name the person and the age reached on that day', () {
      expect(eventTitle(de, hilde, '2026-11-26'), 'Oma Hilde wird 76');
      expect(eventTitle(de, hilde, '2027-11-26'), 'Oma Hilde wird 77');
    });

    test('are named in the language of the app, not of the household', () {
      expect(eventTitle(en, hilde, '2026-11-26'), 'Oma Hilde turns 76');
    });

    test('name the person alone when the year of birth is not known', () {
      final unknown = event(
        'Geburtstag: Onkel Jo',
        '2026-11-26',
        allDay: true,
        birthdayName: 'Onkel Jo',
        birthdayKind: 'birthday',
      );
      expect(eventTitle(de, unknown, '2026-11-26'), 'Geburtstag von Onkel Jo');
      expect(eventTitle(en, unknown, '2026-11-26'), "Onkel Jo's birthday");
    });

    test('call an anniversary and a memorial day what they are', () {
      String titled(AppLocalizations l, String kind, [String? since]) =>
          eventTitle(
            l,
            event(
              'x',
              '2027-01-12',
              allDay: true,
              birthdayName: 'Opa Karl',
              birthdayDate: since,
              birthdayKind: kind,
            ),
            '2027-01-12',
          );
      expect(
        titled(de, 'anniversary', '2017-01-12'),
        'Jahrestag: Opa Karl (10 Jahre)',
      );
      expect(
        titled(de, 'memorial', '2026-01-12'),
        'Gedenktag: Opa Karl (1 Jahr)',
      );
      expect(
        titled(de, 'other', '2020-01-12'),
        'Jährlicher Tag: Opa Karl (7 Jahre)',
      );
      expect(titled(de, 'memorial'), 'Gedenktag: Opa Karl');
      expect(titled(de, 'anniversary', '2027-01-12'), 'Jahrestag: Opa Karl');
      expect(titled(en, 'other'), 'Yearly day: Opa Karl');
    });

    test('call a name day a name day', () {
      final nameDay = event(
        'Namenstag: Hilde',
        '2026-11-17',
        allDay: true,
        birthdayName: 'Hilde',
        birthdayDate: '1950-11-26',
        birthdayKind: 'name_day',
      );
      expect(eventTitle(de, nameDay, '2026-11-17'), 'Namenstag von Hilde');
      expect(eventTitle(en, nameDay, '2026-11-17'), "Hilde's name day");
    });

    test('leave every other appointment its title', () {
      expect(
        eventTitle(de, event('Zahnarzt', '2026-11-25T11:00'), '2026-11-25'),
        'Zahnarzt',
      );
    });
  });

  test('an appointment its source called off is cancelled', () {
    expect(
      isCancelled(
        event('Training', '2026-11-25T18:00', providerStatus: 'CANCELLED'),
      ),
      isTrue,
    );
    expect(
      isCancelled(
        event('Training', '2026-11-25T18:00', providerStatus: 'TENTATIVE'),
      ),
      isFalse,
    );
    expect(isCancelled(event('Training', '2026-11-25T18:00')), isFalse);
  });

  group('the time a line shows', () {
    final inBerlin = deviceIn('Europe/Berlin');
    EventSpan span(String start, {String? end, bool allDay = false}) =>
        eventSpan(
          start: start,
          end: end,
          allDay: allDay,
          zone: 'Europe/Berlin',
          clock: inBerlin,
        )!;

    test('in German', () {
      final night = span('2026-11-25T22:00', end: '2026-11-27T02:00');
      expect(
        [
          timeOnDayLabel(
            de,
            timeOnDay(span('2026-11-27', allDay: true), '2026-11-27'),
          ),
          timeOnDayLabel(
            de,
            timeOnDay(
              span('2026-11-26T19:00', end: '2026-11-26T20:30'),
              '2026-11-26',
            ),
          ),
          timeOnDayLabel(de, timeOnDay(span('2026-11-25T11:00'), '2026-11-25')),
          timeOnDayLabel(de, timeOnDay(night, '2026-11-25')),
          timeOnDayLabel(de, timeOnDay(night, '2026-11-26')),
          timeOnDayLabel(de, timeOnDay(night, '2026-11-27')),
        ],
        [
          'Ganztägig',
          '19:00 – 20:30',
          '11:00',
          'ab 22:00',
          'Ganztägig',
          'bis 02:00',
        ],
      );
    });

    test('in English', () {
      final night = span('2026-11-25T22:00', end: '2026-11-26T02:00');
      expect(
        [
          timeOnDayLabel(
            en,
            timeOnDay(span('2026-11-27', allDay: true), '2026-11-27'),
          ),
          timeOnDayLabel(en, timeOnDay(night, '2026-11-25')),
          timeOnDayLabel(en, timeOnDay(night, '2026-11-26')),
        ],
        ['All day', 'from 22:00', 'until 02:00'],
      );
    });
  });

  group('when an appointment takes place, on its own page', () {
    final inBerlin = deviceIn('Europe/Berlin');
    EventSpan span(String start, {String? end, bool allDay = false}) =>
        eventSpan(
          start: start,
          end: end,
          allDay: allDay,
          zone: 'Europe/Berlin',
          clock: inBerlin,
        )!;

    test('names the day and the time', () {
      expect(eventWhen(de, span('2026-11-26T19:00', end: '2026-11-26T20:30')), [
        'Donnerstag, 26. November 2026',
        '19:00 – 20:30',
      ]);
      expect(eventWhen(de, span('2026-11-25T11:00')), [
        'Mittwoch, 25. November 2026',
        '11:00',
      ]);
      expect(eventWhen(de, span('2026-11-27', allDay: true)), [
        'Freitag, 27. November 2026',
        'Ganztägig',
      ]);
    });

    test('names the first and the last day of a longer one', () {
      expect(
        eventWhen(de, span('2026-11-28', end: '2026-12-02', allDay: true)),
        ['Sa., 28. Nov. – Mi., 2. Dez. 2026', 'Ganztägig'],
      );
      expect(eventWhen(de, span('2026-11-25T22:00', end: '2026-11-26T02:00')), [
        'Mi., 25. Nov., 22:00 –',
        'Do., 26. Nov. 2026, 02:00',
      ]);
    });

    test('in English', () {
      expect(eventWhen(en, span('2026-11-26T19:00', end: '2026-11-26T20:30')), [
        'Thursday, November 26, 2026',
        '19:00 – 20:30',
      ]);
    });
  });
}
