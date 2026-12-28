import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/calendar_window.dart';

void main() {
  (String, String) window(int year, int month, int day) {
    final w = calendarWindowAt(DateTime(year, month, day, 14, 30));
    return (w.from, w.to);
  }

  group('the days the device keeps appointments for', () {
    test('run from the first of last month to the end of the twelfth month '
        'ahead', () {
      expect(window(2026, 6, 15), ('2026-05-01', '2027-06-30'));
      expect(window(2026, 11, 25), ('2026-10-01', '2027-11-30'));
    });

    test('start in the year before in January', () {
      expect(window(2026, 1, 10), ('2025-12-01', '2027-01-31'));
    });

    test('end a year on in December', () {
      expect(window(2026, 12, 31), ('2026-11-01', '2027-12-31'));
    });

    test('end on the 29th of February of a leap year', () {
      expect(window(2027, 2, 10), ('2027-01-01', '2028-02-29'));
      expect(window(2028, 3, 31), ('2028-02-01', '2029-03-31'));
    });

    test('are the same all month and move on with the next one', () {
      expect(window(2026, 11, 1), window(2026, 11, 30));
      expect(window(2026, 12, 1), ('2026-11-01', '2027-12-31'));
    });
  });

  test('a month runs from its first to its last day', () {
    expect('${monthWindow(2026, 2)}', '2026-02-01..2026-02-28');
    expect('${monthWindow(2028, 2)}', '2028-02-01..2028-02-29');
    expect('${monthWindow(2026, 12)}', '2026-12-01..2026-12-31');
  });

  test('a window knows its days and the months it holds as a whole', () {
    const w = CalendarWindow('2026-10-01', '2027-11-30');
    expect(w.contains('2026-10-01'), isTrue);
    expect(w.contains('2027-11-30'), isTrue);
    expect(w.contains('2026-09-30'), isFalse);
    expect(w.contains('2027-12-01'), isFalse);
    expect(w.holdsMonthOf('2026-10-17'), isTrue);
    expect(w.holdsMonthOf('2027-11-02'), isTrue);
    expect(w.holdsMonthOf('2026-09-30'), isFalse);
    expect(w.holdsMonthOf('2027-12-01'), isFalse);
  });

  test('days are counted across months and years', () {
    expect(shiftDay('2026-11-30', 1), '2026-12-01');
    expect(shiftDay('2027-01-01', -1), '2026-12-31');
    expect(shiftDay('2028-02-28', 1), '2028-02-29');
  });
}
