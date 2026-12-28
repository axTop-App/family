import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import '../today/weather_follow.dart';
import 'device_place.dart';
import 'own_account.dart';

/// Where the weather of the household comes from, as `weather_source` of
/// `/preferences` names it.
enum WeatherSource {
  /// Nobody set a place up.
  none,

  /// An admin saved a place in the settings.
  saved,

  /// The server's own configuration names one.
  server,
}

/// A place the server's weather service knows.
class WeatherPlace {
  const WeatherPlace({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.region,
    this.country,
  });

  static WeatherPlace? of(Object? row) {
    if (row is! Map<String, dynamic>) return null;
    final name = row['name'];
    final latitude = _number(row['latitude']);
    final longitude = _number(row['longitude']);
    if (name is! String || latitude == null || longitude == null) return null;
    return WeatherPlace(
      name: name,
      latitude: latitude,
      longitude: longitude,
      region: row['admin1'] as String?,
      country: row['country'] as String?,
    );
  }

  final String name;
  final double latitude;
  final double longitude;

  /// The state or province it lies in.
  final String? region;
  final String? country;

  /// What tells it apart from places of the same name.
  String get where => [?region, ?country].join(', ');

  @override
  bool operator ==(Object other) =>
      other is WeatherPlace &&
      other.name == name &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(name, latitude, longitude);
}

double? _number(Object? value) => switch (value) {
  final num number => number.toDouble(),
  final String text => double.tryParse(text),
  _ => null,
};

/// The place of the account's own weather, `weather_user` of
/// `/preferences`, and the household's it falls back to.
class OwnWeather {
  const OwnWeather({
    this.city,
    this.latitude,
    this.longitude,
    this.householdCity,
    this.configured = false,
    this.imperial = false,
    this.follows = false,
    this.canFollow = false,
  });

  factory OwnWeather.of(Map<String, dynamic> data) {
    final own = data['weather_user'];
    final user = own is Map<String, dynamic> ? own : const <String, dynamic>{};
    final source = data['weather_source'];
    final city = user['city'];
    final household = data['weather_city'];
    final provider = data['weather_provider'];
    final latitude = _number(user['lat']);
    final longitude = _number(user['lon']);
    return OwnWeather(
      city: city is String && city.isNotEmpty ? city : null,
      latitude: latitude,
      longitude: longitude,
      householdCity: household is String && household.isNotEmpty
          ? household
          : null,
      configured:
          provider != null ||
          (source is Map<String, dynamic> && source['source'] != 'none'),
      imperial: (user['units'] ?? data['weather_units']) == 'imperial',
      follows: followsDevice(data),
      canFollow:
          provider == 'open-meteo' ||
          (provider == null && latitude != null && longitude != null),
    );
  }

  final String? city;
  final double? latitude;
  final double? longitude;
  final String? householdCity;

  /// Whether the household has a weather provider at all.
  final bool configured;

  /// Whether the weather counts in °F and mph: the account's own units,
  /// else the household's.
  final bool imperial;

  /// Whether the place follows the device: the account's own choice, else
  /// the household's.
  final bool follows;

  /// Whether following can be switched on, by the web app's rule: the
  /// household uses Open-Meteo, or it names no provider and the account
  /// has a place of its own.
  final bool canFollow;

  /// Whether a place of the account's own counts.
  bool get own => latitude != null && longitude != null;

  /// The own place in degrees, as the web app writes one without a name.
  String? get coordinates => own
      ? '${latitude!.toStringAsFixed(2)}, ${longitude!.toStringAsFixed(2)}'
      : null;
}

/// The weather settings of the household.
class WeatherSetup {
  const WeatherSetup({
    this.latitude,
    this.longitude,
    this.city = '',
    this.imperial = false,
    this.autoLocate = false,
    this.source = WeatherSource.none,
    this.sourcePlace,
  });

  factory WeatherSetup.of(Map<String, dynamic> data) {
    final source = data['weather_source'];
    final from = source is Map<String, dynamic> ? source : const {};
    final latitude = _number(from['lat']);
    final longitude = _number(from['lon']);
    final city = from['city'];
    return WeatherSetup(
      latitude: _number(data['weather_lat']),
      longitude: _number(data['weather_lon']),
      city: data['weather_city'] as String? ?? '',
      imperial: data['weather_units'] == 'imperial',
      autoLocate: data['weather_auto_locate'] == true,
      source: switch (from['source']) {
        'db' when from['provider'] == 'open-meteo' => WeatherSource.saved,
        'env' => WeatherSource.server,
        _ => WeatherSource.none,
      },
      sourcePlace: city is String && city.isNotEmpty
          ? city
          : latitude != null && longitude != null
          ? '$latitude, $longitude'
          : null,
    );
  }

  final double? latitude;
  final double? longitude;
  final String city;
  final bool imperial;

  /// Whether the place of every account follows its device, where the
  /// account did not choose for itself.
  final bool autoLocate;
  final WeatherSource source;

  /// The place the weather is for now, as the source names it.
  final String? sourcePlace;

  bool get hasPlace => latitude != null && longitude != null;

  /// With [place], a place that was searched for, or [position], where
  /// the device is: that one has no name.
  WeatherSetup copyWith({
    WeatherPlace? place,
    DevicePosition? position,
    bool? imperial,
    bool? autoLocate,
  }) => WeatherSetup(
    latitude: position?.latitude ?? place?.latitude ?? latitude,
    longitude: position?.longitude ?? place?.longitude ?? longitude,
    city: position != null ? '' : place?.name ?? city,
    imperial: imperial ?? this.imperial,
    autoLocate: autoLocate ?? this.autoLocate,
    source: source,
    sourcePlace: sourcePlace,
  );

  @override
  bool operator ==(Object other) =>
      other is WeatherSetup &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.city == city &&
      other.imperial == imperial &&
      other.autoLocate == autoLocate &&
      other.source == source &&
      other.sourcePlace == sourcePlace;

  @override
  int get hashCode => Object.hash(
    latitude,
    longitude,
    city,
    imperial,
    autoLocate,
    source,
    sourcePlace,
  );
}

/// Why a search for a place found nothing to choose.
enum WeatherSearchFailure {
  /// The name is shorter than two characters.
  tooShort,

  /// The server's weather service did not answer.
  unavailable,
}

class WeatherSearchException implements Exception {
  const WeatherSearchException(this.failure);

  final WeatherSearchFailure failure;
}

/// Reads and sets the place of the household's weather. Every device reads
/// it and searches places; only the session of an admin sets it (measured:
/// 403 `device_credential` for a device, 403 `admin_required` for a
/// member).
class WeatherLocationService {
  WeatherLocationService(this._ref);

  final Ref _ref;

  Future<Object?> _get(String path, [Map<String, dynamic>? query]) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    try {
      return await api.get(path, query: query);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const AccountException(AccountFailure.ended);
      }
      if (e.reason == 'name_too_short') {
        throw const WeatherSearchException(WeatherSearchFailure.tooShort);
      }
      throw AccountException.of(e);
    }
  }

  Future<Object?> _put(Map<String, dynamic> body) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    try {
      return await api.put('/preferences', body: body);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const AccountException(AccountFailure.ended);
      }
      throw AccountException.of(e);
    }
  }

  /// The account's own place and the household's. The device keeps
  /// whether the place follows it, for the sync in front.
  Future<OwnWeather> readOwn() async {
    final answer = await _get('/preferences');
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final own = OwnWeather.of(data is Map<String, dynamic> ? data : const {});
    await _ref
        .read(databaseProvider)
        .writeMeta(weatherFollowKey, own.follows ? '1' : '');
    return own;
  }

  /// Makes [place] the account's own; every account may for itself. Its
  /// units and whether it follows the device stay (measured: the server
  /// keeps what a request does not name).
  Future<OwnWeather> saveOwn(WeatherPlace place) async {
    await _put({
      'weather_user': {
        'lat': place.latitude,
        'lon': place.longitude,
        'city': place.name,
      },
    });
    return readOwn();
  }

  /// Makes where the device is the account's own place. It has no name,
  /// as when the web app's overview follows the browser. With [follow]
  /// the place follows the device from now on.
  Future<OwnWeather> locateOwn(
    DevicePosition position, {
    bool follow = false,
  }) async {
    await _put({
      'weather_user': {
        'lat': position.latitude,
        'lon': position.longitude,
        'city': null,
        if (follow) 'auto_locate': true,
      },
    });
    await notePlaceAsked(_ref.read(databaseProvider), DateTime.now());
    return readOwn();
  }

  /// The units of the account's own weather.
  Future<OwnWeather> saveOwnUnits({required bool imperial}) async {
    await _put({
      'weather_user': {'units': imperial ? 'imperial' : 'metric'},
    });
    return readOwn();
  }

  /// Whether the account's own place follows the device.
  Future<OwnWeather> saveOwnFollow({required bool follow}) async {
    await _put({
      'weather_user': {'auto_locate': follow},
    });
    return readOwn();
  }

  /// Lets the household's place, units and following count again, as the
  /// web app does.
  Future<OwnWeather> resetOwn() async {
    await _put({
      'weather_user': {
        'lat': null,
        'lon': null,
        'city': null,
        'units': null,
        'auto_locate': null,
      },
    });
    return readOwn();
  }

  Future<WeatherSetup> read() async {
    final answer = await _get('/preferences');
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return WeatherSetup.of(data is Map<String, dynamic> ? data : const {});
  }

  /// The places called like [name], named in [language] where the service
  /// can.
  Future<List<WeatherPlace>> search(String name, String language) async {
    if (name.trim().length < 2) {
      throw const WeatherSearchException(WeatherSearchFailure.tooShort);
    }
    final answer = await _get('/weather/geocode', {
      'name': name.trim(),
      'lang': language,
    });
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! List) {
      throw const WeatherSearchException(WeatherSearchFailure.unavailable);
    }
    return [for (final row in data) ?WeatherPlace.of(row)];
  }

  /// Saves [setup] with the administration and switches Open-Meteo on, as
  /// the web app does; answers what counts afterwards.
  Future<WeatherSetup> save(WeatherSetup setup) async {
    await _ref
        .read(ownAccountProvider)
        .administered(
          (api) => api.put(
            '/preferences',
            body: {
              'weather_lat': setup.latitude,
              'weather_lon': setup.longitude,
              'weather_city': setup.city,
              'weather_units': setup.imperial ? 'imperial' : 'metric',
              'weather_provider': 'open-meteo',
              'weather_auto_locate': setup.autoLocate,
            },
          ),
        );
    return read();
  }

  /// Removes the place saved here, so that no weather or the server's own
  /// counts; answers what counts afterwards.
  Future<WeatherSetup> remove() async {
    await _ref
        .read(ownAccountProvider)
        .administered(
          (api) => api.put(
            '/preferences',
            body: {
              'weather_provider': null,
              'weather_lat': null,
              'weather_lon': null,
              'weather_city': '',
            },
          ),
        );
    return read();
  }
}

final weatherLocationProvider = Provider<WeatherLocationService>(
  WeatherLocationService.new,
);
