import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/time/household_time.dart';

void main() {
  const berlin = 'Europe/Berlin';

  test('a wall-clock time with seconds is that second in the zone', () {
    expect(
      wallTimeInstant(
        2026,
        11,
        30,
        hour: 12,
        minute: 0,
        second: 45,
        zone: berlin,
      ),
      DateTime.utc(2026, 11, 30, 11, 0, 45),
    );
    expect(
      wallTimeInstant(
        2026,
        7,
        10,
        hour: 18,
        minute: 30,
        second: 5,
        zone: berlin,
      ),
      DateTime.utc(2026, 7, 10, 16, 30, 5),
    );
  });

  test('without a time it is the start of the day in the zone', () {
    expect(
      wallTimeInstant(2026, 11, 27, zone: berlin),
      DateTime.utc(2026, 11, 26, 23),
    );
  });

  test('an unknown zone is the zone of the device', () {
    expect(
      wallTimeInstant(2026, 11, 27, hour: 18, zone: 'Mars/Olympus_Mons'),
      DateTime(2026, 11, 27, 18).toUtc(),
    );
    expect(zoneNamed(null), isNull);
    expect(zoneNamed(''), isNull);
    expect(zoneNamed(berlin), isNotNull);
  });

  test('a server may name any zone there is: UTC, a place that shares its '
      'time with another, a name of before', () {
    // A server in a container without a zone of its own says `UTC`.
    for (final (zone, utc) in [
      ('UTC', DateTime.utc(2026, 11, 27, 18)),
      ('Europe/Stockholm', DateTime.utc(2026, 11, 27, 17)),
      ('Europe/Amsterdam', DateTime.utc(2026, 11, 27, 17)),
      ('Europe/Kiev', DateTime.utc(2026, 11, 27, 16)),
      ('Asia/Calcutta', DateTime.utc(2026, 11, 27, 12, 30)),
      ('US/Eastern', DateTime.utc(2026, 11, 27, 23)),
    ]) {
      expect(zoneNamed(zone), isNotNull, reason: zone);
      expect(wallTimeInstant(2026, 11, 27, hour: 18, zone: zone), utc);
      expect(
        wallClockAt(utc, zone: zone),
        DateTime.utc(2026, 11, 27, 18),
        reason: zone,
      );
    }
  });

  test('to choose from are the places and UTC, each under its name of '
      'today', () {
    final names = zoneNames();
    expect(names, containsAll(['UTC', 'Europe/Stockholm', 'Asia/Kolkata']));
    expect(names, isNot(contains('Asia/Calcutta')));
    expect(names, isNot(contains('US/Eastern')));
    expect(names, orderedEquals([...names]..sort()));
  });

  group('what a clock in a zone shows at a moment', () {
    const lisbon = 'Europe/Lisbon';

    test('in winter and in summer', () {
      expect(
        wallClockAt(DateTime.utc(2026, 11, 30, 18), zone: berlin),
        DateTime.utc(2026, 11, 30, 19),
      );
      expect(
        wallClockAt(DateTime.utc(2026, 7, 10, 16, 30, 5), zone: berlin),
        DateTime.utc(2026, 7, 10, 18, 30, 5),
      );
      expect(
        wallClockAt(DateTime.utc(2026, 11, 30, 18), zone: lisbon),
        DateTime.utc(2026, 11, 30, 18),
      );
      expect(
        wallClockAt(DateTime.utc(2026, 7, 10, 16, 30), zone: lisbon),
        DateTime.utc(2026, 7, 10, 17, 30),
      );
    });

    test('on the next day where the zone is already past midnight', () {
      // Half past eleven at night in Lisbon is half past midnight in Berlin.
      final moment = wallTimeInstant(
        2026,
        11,
        30,
        hour: 23,
        minute: 30,
        zone: lisbon,
      );
      expect(
        wallClockAt(moment, zone: berlin),
        DateTime.utc(2026, 12, 1, 0, 30),
      );
    });

    test('there and back is the same moment', () {
      for (final moment in [
        DateTime.utc(2026, 11, 25, 12, 15),
        DateTime.utc(2026, 7, 1, 22, 59),
        DateTime.utc(2027, 3, 28, 0, 59),
        DateTime.utc(2027, 3, 28, 1, 0),
        DateTime.utc(2027, 10, 31, 2, 30),
      ]) {
        for (final zone in [berlin, lisbon, 'America/New_York']) {
          final wall = wallClockAt(moment, zone: zone);
          expect(
            wallTimeInstant(
              wall.year,
              wall.month,
              wall.day,
              hour: wall.hour,
              minute: wall.minute,
              second: wall.second,
              zone: zone,
            ),
            moment,
            reason: '$moment in $zone',
          );
        }
      }
    });

    test('an unknown zone is the zone of the device', () {
      final moment = DateTime.utc(2026, 11, 27, 17, 5);
      final local = moment.toLocal();
      for (final zone in [null, '', 'Mars/Olympus_Mons']) {
        expect(
          wallClockAt(moment, zone: zone),
          DateTime.utc(
            local.year,
            local.month,
            local.day,
            local.hour,
            local.minute,
          ),
        );
      }
    });
  });

  test('whole numbers are read or refused as a whole', () {
    expect(wholeNumbers('2026-11-27', '-', 3), [2026, 11, 27]);
    expect(wholeNumbers('18:00:30', ':', 2), [18, 0, 30]);
    expect(wholeNumbers('18', ':', 2), isNull);
    expect(wholeNumbers('18:xx', ':', 2), isNull);
    expect(wholeNumbers(null, ':', 2), isNull);
  });
}
