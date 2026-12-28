import '../account/device_place.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../db/database.dart';
import 'weather_pull.dart';

/// `1` while the weather of the account follows the device: its own
/// `auto_locate`, else the household's `weather_auto_locate`, as the sync
/// and "Mein Standort" read them from `/preferences`.
const weatherFollowKey = 'weather_follow';

/// Whether `/preferences` ([data]) lets the weather of the account follow
/// the device, by the web app's rule.
bool followsDevice(Map<String, dynamic> data) {
  final own = data['weather_user'];
  final choice = own is Map<String, dynamic> ? own['auto_locate'] : null;
  return (choice ?? data['weather_auto_locate']) == true;
}

/// When the app last asked the device where it is for the weather.
const weatherFollowedAtKey = 'weather_followed_at';

/// As often as the web app's overview follows the browser.
const weatherFollowEvery = Duration(minutes: 30);

/// Notes that the device was asked where it is at [now].
Future<void> notePlaceAsked(AppDatabase db, DateTime now) =>
    db.writeMeta(weatherFollowedAtKey, now.toUtc().toIso8601String());

/// Whether it is time to follow the device: the weather of the account
/// follows it, and it was last asked [weatherFollowEvery] ago. Notes the
/// try, so that the next one waits as long.
Future<bool> placeFollowDue(AppDatabase db, DateTime now) async {
  if (await db.readMeta(weatherFollowKey) != '1') return false;
  final last = DateTime.tryParse(await db.readMeta(weatherFollowedAtKey) ?? '');
  if (last != null &&
      !now.isBefore(last) &&
      now.difference(last) < weatherFollowEvery) {
    return false;
  }
  await notePlaceAsked(db, now);
  return true;
}

/// Makes where the device is the account's own place of the weather and
/// reads the weather again, as the web app's overview does while it is
/// open. The place loses its name, which belonged to the old one. Never
/// asks for the permission; says whether the place was sent.
Future<bool> followPlace({
  required ApiClient api,
  required AppDatabase db,
  required DevicePlace place,
  required DateTime now,
}) async {
  final DevicePosition position;
  try {
    position = await place.locate(ask: false);
  } on DevicePlaceException {
    return false;
  }
  try {
    await api.put(
      '/preferences',
      body: {
        'weather_user': {
          'lat': position.latitude,
          'lon': position.longitude,
          'city': null,
        },
      },
    );
    await pullWeather(api, db, now);
  } on ApiException {
    return false;
  }
  return true;
}
