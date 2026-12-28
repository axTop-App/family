import 'dart:math' as math;

import 'package:clock/clock.dart' as system;
import 'package:timezone/data/latest_all.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

// Yuvomi keeps due dates and most appointments as wall-clock time of the
// household, without a zone. What moment that is depends on the household's
// time zone, not on where the device happens to be.

var _zonesLoaded = false;

/// The zone called [name], or `null` when there is no such zone or no name.
/// The zone data is loaded when it is first asked for, so no entry point of
/// the app has to think of it.
///
/// It is the full set of names: the smaller sets of the package leave out
/// `UTC`, zones that keep the same time as another (`Europe/Stockholm`) and
/// names a place had before (`Asia/Calcutta`), and a server may give any of
/// them as the zone of the household.
tz.Location? zoneNamed(String? name) {
  if (name == null || name.isEmpty) return null;
  if (!_zonesLoaded) {
    zones.initializeTimeZones();
    _zonesLoaded = true;
  }
  try {
    return tz.getLocation(name);
  } on tz.LocationNotFoundException {
    return null;
  }
}

/// Names a zone had before. The places are offered under their name of
/// today; a household that keeps the old one is understood all the same.
const _former = {
  'Africa/Asmera', 'Africa/Timbuktu', 'America/Argentina/ComodRivadavia', //
  'America/Atka', 'America/Buenos_Aires', 'America/Catamarca',
  'America/Coral_Harbour', 'America/Cordoba', 'America/Ensenada',
  'America/Fort_Wayne', 'America/Godthab', 'America/Indianapolis',
  'America/Jujuy', 'America/Knox_IN', 'America/Louisville',
  'America/Mendoza', 'America/Montreal', 'America/Nipigon',
  'America/Pangnirtung', 'America/Porto_Acre', 'America/Rainy_River',
  'America/Rosario', 'America/Santa_Isabel', 'America/Shiprock',
  'America/Thunder_Bay', 'America/Virgin', 'America/Yellowknife',
  'Antarctica/South_Pole', 'Asia/Ashkhabad', 'Asia/Calcutta',
  'Asia/Choibalsan', 'Asia/Chongqing', 'Asia/Chungking', 'Asia/Dacca',
  'Asia/Harbin', 'Asia/Istanbul', 'Asia/Kashgar', 'Asia/Katmandu',
  'Asia/Macao', 'Asia/Rangoon', 'Asia/Saigon', 'Asia/Tel_Aviv',
  'Asia/Thimbu', 'Asia/Ujung_Pandang', 'Asia/Ulan_Bator',
  'Atlantic/Faeroe', 'Atlantic/Jan_Mayen', 'Australia/ACT',
  'Australia/Canberra', 'Australia/Currie', 'Australia/LHI',
  'Australia/NSW', 'Australia/North', 'Australia/Queensland',
  'Australia/South', 'Australia/Tasmania', 'Australia/Victoria',
  'Australia/West', 'Australia/Yancowinna', 'Europe/Belfast',
  'Europe/Kiev', 'Europe/Nicosia', 'Europe/Tiraspol', 'Europe/Uzhgorod',
  'Europe/Zaporozhye', 'Pacific/Enderbury', 'Pacific/Johnston',
  'Pacific/Ponape', 'Pacific/Samoa', 'Pacific/Truk', 'Pacific/Yap',
};

/// The names of the zones a household can choose, sorted: the zones of
/// places, and `UTC`.
List<String> zoneNames() {
  zoneNamed('UTC');
  const regions = {
    'Africa', 'America', 'Antarctica', 'Arctic', 'Asia', 'Atlantic', //
    'Australia', 'Europe', 'Indian', 'Pacific',
  };
  return [
    for (final name in tz.timeZoneDatabase.locations.keys)
      if (name == 'UTC' ||
          regions.contains(name.split('/').first) && !_former.contains(name))
        name,
  ]..sort();
}

/// The moment at which a clock in [zone] shows the given date and time, in
/// UTC. Where [zone] is not known, the device's own zone stands in, which is
/// right for every device that is at home.
///
/// A time the clocks skip is moved on by the gap; of a time they show twice
/// the one counts that the same two steps of the web app arrive at
/// (`wallTimeToInstantMs`).
DateTime wallTimeInstant(
  int year,
  int month,
  int day, {
  int hour = 0,
  int minute = 0,
  int second = 0,
  String? zone,
}) {
  final location = zoneNamed(zone);
  if (location == null) {
    return DateTime(year, month, day, hour, minute, second).toUtc();
  }

  final naive = DateTime.utc(
    year,
    month,
    day,
    hour,
    minute,
    second,
  ).millisecondsSinceEpoch;
  int offsetAt(int moment) => location.timeZone(moment).offset.inMilliseconds;

  final first = offsetAt(naive);
  final guessA = naive - first;
  final after = offsetAt(guessA);
  if (after == first) return _utc(guessA);
  final guessB = naive - after;
  if (offsetAt(guessB) == after) return _utc(guessB);
  return _utc(math.max(guessA, guessB));
}

/// What a clock in [zone] shows at [instant]: the other direction of
/// [wallTimeInstant]. The answer carries the day and the time as its fields
/// and is marked as UTC only so that sums with it know no clock change.
/// Where [zone] is not known, the device's own zone stands in.
DateTime wallClockAt(DateTime instant, {String? zone}) {
  final location = zoneNamed(zone);
  final DateTime clock = location == null
      ? instant.toLocal()
      : tz.TZDateTime.from(instant, location);
  return DateTime.utc(
    clock.year,
    clock.month,
    clock.day,
    clock.hour,
    clock.minute,
    clock.second,
  );
}

DateTime _utc(int milliseconds) =>
    DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true);

/// At least [atLeast] whole numbers separated by [separator], or `null`.
List<int>? wholeNumbers(String? text, String separator, int atLeast) {
  if (text == null) return null;
  final parts = [for (final p in text.split(separator)) int.tryParse(p)];
  if (parts.length < atLeast || parts.contains(null)) return null;
  return parts.cast<int>();
}

/// "Today" as the household's calendar shows it.
DateTime householdToday(String? zone, [DateTime? now]) =>
    wallClockAt(now ?? system.clock.now(), zone: zone);
