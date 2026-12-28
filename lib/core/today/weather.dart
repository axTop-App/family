import 'dart:convert';

// The weather of the household, or of the account's own place, as
// `GET /weather` gives it. The server asks the provider at most every half
// hour; the device keeps the last answer, so that "Today" shows it without
// a connection for the rest of that day.

/// Where the device keeps the last weather.
const weatherKey = 'today_weather';

/// One day of the weather: today with its high and low, or one of the days
/// after.
class WeatherDay {
  const WeatherDay({
    required this.date,
    this.low,
    this.high,
    this.icon,
    this.description,
  });

  /// `YYYY-MM-DD` as the place of the weather counts.
  final String date;
  final int? low;
  final int? high;

  /// A Lucide name with Open-Meteo.
  final String? icon;

  /// `wmo.<code>` with Open-Meteo, the provider's own sentence otherwise.
  final String? description;

  static WeatherDay? of(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final date = json['date'];
    if (date is! String || !_dayPattern.hasMatch(date)) return null;
    return WeatherDay(
      date: date,
      low: _whole(json['temp_min'] ?? json['low']),
      high: _whole(json['temp_max'] ?? json['high']),
      icon: _text(json['icon']),
      description: _text(json['desc']),
    );
  }

  Map<String, dynamic> toJson() => {
    'date': date,
    'low': low,
    'high': high,
    'icon': icon,
    'desc': description,
  };
}

/// The weather as the server last gave it.
class Weather {
  const Weather({
    required this.readAt,
    this.provider,
    this.city,
    this.imperial = false,
    this.temperature,
    this.feelsLike,
    this.humidity,
    this.wind,
    this.icon,
    this.description,
    this.today,
    this.forecast = const [],
  });

  /// When the device read it.
  final DateTime readAt;
  final String? provider;
  final String? city;
  final bool imperial;
  final int? temperature;
  final int? feelsLike;
  final int? humidity;
  final int? wind;
  final String? icon;
  final String? description;
  final WeatherDay? today;
  final List<WeatherDay> forecast;

  /// Whether the server rounds the provider's codes to Lucide names and
  /// WMO codes; the old OpenWeatherMap answers with its own.
  bool get openMeteo => provider == 'open-meteo';

  /// The `data` of an answer of `GET /weather`; `null` where it is none.
  static Weather? of(Object? data, DateTime readAt) {
    if (data is! Map<String, dynamic>) return null;
    final current = data['current'];
    if (current is! Map<String, dynamic>) return null;
    final forecast = data['forecast'];
    return Weather(
      readAt: readAt,
      provider: _text(data['provider']),
      city: _text(data['city']),
      imperial: data['units'] == 'imperial',
      temperature: _whole(current['temp']),
      feelsLike: _whole(current['feels_like']),
      humidity: _whole(current['humidity']),
      wind: _whole(current['wind_speed']),
      icon: _text(current['icon']),
      description: _text(current['desc']),
      today: WeatherDay.of(data['today']),
      forecast: [
        if (forecast is List)
          for (final day in forecast) ?WeatherDay.of(day),
      ],
    );
  }

  String encode() => jsonEncode({
    'readAt': readAt.toUtc().toIso8601String(),
    'provider': provider,
    'city': city,
    'units': imperial ? 'imperial' : 'metric',
    'current': {
      'temp': temperature,
      'feels_like': feelsLike,
      'humidity': humidity,
      'wind_speed': wind,
      'icon': icon,
      'desc': description,
    },
    'today': today?.toJson(),
    'forecast': [for (final day in forecast) day.toJson()],
  });

  /// What [encode] wrote; `null` for anything else.
  static Weather? decode(String? stored) {
    if (stored == null) return null;
    final Object? json;
    try {
      json = jsonDecode(stored);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, dynamic>) return null;
    final readAt = DateTime.tryParse('${json['readAt']}');
    return readAt == null ? null : Weather.of(json, readAt);
  }
}

/// What `GET /weather` said: the weather, or that the household has none
/// set up ([configured] `false`), or that the provider failed this time.
({Weather? weather, bool configured}) weatherOfAnswer(
  Object? answer,
  DateTime readAt,
) {
  final body = answer is Map<String, dynamic> ? answer : const {};
  final weather = Weather.of(body['data'], readAt);
  return (
    weather: weather,
    configured: weather != null || body['reason'] != 'not_configured',
  );
}

/// The WMO code of a description of Open-Meteo, `wmo.61` → 61.
int? wmoCode(String? description) {
  if (description == null || !description.startsWith('wmo.')) return null;
  return int.tryParse(description.substring(4));
}

final _dayPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

String? _text(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

int? _whole(Object? value) => switch (value) {
  final int whole => whole,
  final double number when number.isFinite => number.round(),
  _ => null,
};
