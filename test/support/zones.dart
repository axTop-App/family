import 'package:timezone/timezone.dart' as tz;
import 'package:yuvomi_mobile/core/calendar/event_draft.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/time/household_time.dart';

/// The clock of a device that stands in the zone called [name].
DeviceClock deviceIn(String name) {
  final location = zoneNamed(name)!;
  return (instant) => tz.TZDateTime.from(instant, location);
}

/// A device that stands in the zone called [name]: what its clock shows,
/// and when it shows a given time.
Device deviceAt(String name) => Device(
  clock: deviceIn(name),
  instant: (wall) => wallTimeInstant(
    wall.year,
    wall.month,
    wall.day,
    hour: wall.hour,
    minute: wall.minute,
    zone: name,
  ),
);
