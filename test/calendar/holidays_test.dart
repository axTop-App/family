import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/holidays.dart';

/// How the holidays of the household are read and put to their days.
void main() {
  Map<String, dynamic> row(
    String name,
    String from, {
    String? to,
    String type = 'public',
    int id = 1,
    Object? color = '#FF3B30',
  }) => {
    'id': id,
    'type': type,
    'start_date': from,
    'end_date': to ?? from,
    'name': name,
    'color': color,
  };

  final christmas = row('1. Weihnachtsfeiertag', '2026-12-25', id: 27);
  final winter = row(
    'Weihnachtsferien',
    '2026-12-23',
    to: '2027-01-06',
    type: 'school',
    id: 34,
    color: '#34C759',
  );

  test('a row is read with its name, its days, its kind and its colour', () {
    final holiday = Holiday.fromRow(winter)!;

    expect(holiday.name, 'Weihnachtsferien');
    expect(holiday.first, DateTime.utc(2026, 12, 23));
    expect(holiday.last, DateTime.utc(2027, 1, 6));
    expect(holiday.school, isTrue);
    expect(holiday.color, '#34C759');
    expect(Holiday.fromRow(christmas)!.school, isFalse);
  });

  test('a kind the app does not know counts as a public holiday, a colour '
      'that is none is left out', () {
    final holiday = Holiday.fromRow(
      row('Brückentag', '2027-05-07', type: 'bridge', color: null),
    )!;

    expect(holiday.school, isFalse);
    expect(holiday.color, isNull);
  });

  test('a row without a name, without a day or that ends before it starts '
      'is none', () {
    expect(Holiday.fromRow(row(' ', '2026-12-25')), isNull);
    expect(Holiday.fromRow({...christmas, 'name': null}), isNull);
    expect(Holiday.fromRow(row('A', '2026-02-31')), isNull);
    expect(Holiday.fromRow(row('A', '2026-12-25', to: '2026-12-24')), isNull);
    expect(Holiday.fromRow({...christmas}..remove('end_date')), isNull);
    expect(Holiday.fromRow({...christmas}..remove('type')), isNull);
    // A day of the schedule and a kind of shift are none either.
    expect(Holiday.fromRow({'user_id': 1, 'date_key': '2026-12-25'}), isNull);
    expect(Holiday.fromRow({'id': 2, 'name': 'Frühschicht'}), isNull);
  });

  test('the key holds through a new number of the server and tells kind, '
      'days and name apart', () {
    expect(
      holidayRowId(christmas),
      'holiday:public|2026-12-25|2026-12-25|1. Weihnachtsfeiertag',
    );
    expect(holidayRowId({...christmas, 'id': 161}), holidayRowId(christmas));
    expect({
      holidayRowId(christmas),
      holidayRowId(winter),
      holidayRowId(row('Heiligabend', '2026-12-25')),
      holidayRowId(row('1. Weihnachtsfeiertag', '2027-12-25')),
    }, hasLength(4));
    expect(isHolidayRowId(holidayRowId(christmas)!), isTrue);
    expect(isHolidayRowId('member:4'), isFalse);
    expect(holidayRowId({'id': 4, 'name': 'A'}), isNull);
  });

  test('the device keeps a row without the number of the server', () {
    expect(holidayRow(christmas), {...christmas}..remove('id'));
    expect(christmas['id'], 27, reason: 'the row read stays as it was');
  });

  test('school holidays cover each of their days and none besides', () {
    final all = holidaysOf([winter]);

    for (final day in [
      DateTime.utc(2026, 12, 23),
      DateTime.utc(2026, 12, 31),
      DateTime.utc(2027, 1, 6),
    ]) {
      expect(holidaysOn(all, day).single.name, 'Weihnachtsferien');
    }
    expect(holidaysOn(all, DateTime.utc(2026, 12, 22)), isEmpty);
    expect(holidaysOn(all, DateTime.utc(2027, 1, 7)), isEmpty);
  });

  test('on a day the public holidays come before the school holidays, each '
      'kind as the server ordered it', () {
    final all = holidaysOf([
      winter,
      row('Schulfrei', '2026-12-25', type: 'school'),
      christmas,
      row('Zweiter Name', '2026-12-25'),
      {'id': 4, 'name': 'Frühschicht', 'fields': <Object>[]},
    ]);

    expect(
      [for (final h in holidaysOn(all, DateTime.utc(2026, 12, 25))) h.name],
      [
        '1. Weihnachtsfeiertag',
        'Zweiter Name',
        'Weihnachtsferien',
        'Schulfrei',
      ],
    );
    // The hour of the day asked for does not matter.
    expect(holidaysOn(all, DateTime.utc(2026, 12, 25, 18)), hasLength(4));
  });
}
