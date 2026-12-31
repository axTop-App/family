import 'package:yuvomi_mobile/core/account/household_region.dart';
import 'package:yuvomi_mobile/core/time/household_time.dart' show zoneNamed;

/// The date formats a household chooses from, in the order of the server.
const dateFormatChoices = [
  'mdy', 'dmy', 'ymd', 'mdy_dot', 'dmy_dot', 'dmy_slash', 'dmy_dash', //
  'ymd_dot', 'ymd_slash',
];

final _colour = RegExp(r'^#[0-9a-fA-F]{6}$');
final _region = RegExp(r'^[a-z]{2,3}(-[A-Z][a-z]{3})?-[A-Z]{2}$');
final _country = RegExp(r'^[A-Z]{2}$');
final _part = RegExp(r'^[A-Z]{2}-[A-Z0-9-]{1,10}$');

/// What the server says against the first wrong value of
/// `PUT /preferences`, `null` where all of them are fine. The order is that
/// of its own list (`server/settings/registry.ts`), the sentences too.
String? settingsRefusal(Map<String, dynamic> body) {
  for (final MapEntry(key: field, value: check) in _checks.entries) {
    if (!body.containsKey(field)) continue;
    if (check(field, body[field]) case final sentence?) return sentence;
  }
  return null;
}

typedef _Check = String? Function(String field, Object? value);

/// A number as JavaScript makes it of anything.
num? _number(Object? value) => switch (value) {
  null => 0,
  final num value => value,
  final bool value => value ? 1 : 0,
  final String text when text.trim().isEmpty => 0,
  final String text => num.tryParse(text.trim()),
  _ => null,
};

String? _list(String field, Object? value) =>
    value is List ? null : '$field must be an array.';

_Check _flag([String end = '']) =>
    (field, value) => value is bool ? null : '$field must be a boolean$end';

String? _flagOrNull(String field, Object? value) =>
    value is bool? ? null : '$field must be a boolean.';

String? _widgets(String field, Object? value) =>
    value is List? ? null : '$field must be an array.';

_Check _choice(String name, List<String> allowed) =>
    (_, value) => allowed.contains(value)
    ? null
    : 'Invalid $name. Allowed: ${allowed.join(', ')}';

_Check _whole(num low, num high) => (field, value) {
  final number = _number(value);
  final fits =
      number != null &&
      number == number.truncate() &&
      number >= low &&
      number <= high;
  return fits ? null : '$field must be an integer between $low and $high';
};

_Check _within(String name, num most) => (_, value) {
  if (value == null) return null;
  final number = value is num ? value : num.tryParse('$value');
  return number != null && number.abs() <= most
      ? null
      : 'Invalid $name (-$most to $most).';
};

_Check _hex(String example) =>
    (field, value) => _colour.hasMatch('$value')
    ? null
    : '$field must be a valid hex color (e.g. $example).';

_Check _target(String expected, List<String> kinds) => (field, value) {
  if (value is! String?) return '$field must be a string.';
  final target = (value ?? '').trim();
  if (target.length > 500) return '$field may be at most 500 characters long.';
  final fits =
      target.isEmpty ||
      kinds.contains('google') && RegExp('^google:.').hasMatch(target) ||
      RegExp('^(${kinds.join('|')}):0*[1-9][0-9]*\\|.').hasMatch(target) &&
          !target.startsWith('google:');
  return fits ? null : '$field: expected $expected.';
};

String? _mealTypes(String field, Object? value) {
  if (value is! List) return '$field must be an array.';
  return value.any(const ['breakfast', 'lunch', 'dinner', 'snack'].contains)
      ? null
      : 'At least one meal type must be active.';
}

String? _mealNames(String field, Object? value) {
  if (value == null) return null;
  if (value is! Map) return '$field must be an object.';
  for (final MapEntry(key: slot, value: name) in value.entries) {
    if (name is! String?) return '$field.$slot must be a string.';
    if ((name ?? '').trim().length > 40) {
      return '$field.$slot may be at most 40 characters long.';
    }
  }
  return null;
}

String? _reminders(String field, Object? value) {
  const allowed = [0, 15, 60, 1440, 2880, 10080, 20160];
  if (value is! List) return '$field must be an array.';
  final minutes = value.map(_number).toSet();
  if (!minutes.every(allowed.contains)) {
    return '$field: allowed offsets (minutes): ${allowed.join(', ')}.';
  }
  return minutes.length > 5 ? '$field may hold at most 5 reminders.' : null;
}

String? _ownWeather(String field, Object? value) {
  if (value is! Map) return '$field must be an object.';
  return _within('latitude', 90)('lat', value['lat']) ??
      _within('longitude', 180)('lon', value['lon']) ??
      (value['units'] == null
          ? null
          : _choice('unit', ['metric', 'imperial'])('units', value['units'])) ??
      _flagOrNull('$field.auto_locate', value['auto_locate']);
}

final _checks = <String, _Check>{
  // These two the server looks at before all others.
  'schedule_hidden_templates': _list,
  'timezone_hint_dismissed': (field, value) =>
      value is bool ? null : '$field must be true or false.',
  'visible_meal_types': _mealTypes,
  'meal_type_names': _mealNames,
  'currency': _choice('currency', householdCurrencies),
  'date_format': _choice('date format', dateFormatChoices),
  'time_format': _choice('time format', ['24h', '12h']),
  'week_start': _choice('week start', ['monday', 'sunday', 'saturday']),
  'budget_mode': _choice('budget mode', ['shared', 'personal']),
  'region': (_, value) =>
      value == null || value == 'custom' || _region.hasMatch('$value')
      ? null
      : 'Invalid region.',
  'timezone': (_, value) =>
      value == null ||
          value == '' ||
          value is String && zoneNamed(value) != null
      ? null
      : 'Invalid time zone. Expected an IANA zone such as "Europe/Berlin".',
  'language': (field, value) => value == null || value == ''
      ? null
      : _choice('language', dataLanguages.keys.toList())(field, value),
  'app_name': (_, value) => '${value ?? ''}'.trim().length > 100
      ? 'Application name may be at most 100 characters long.'
      : null,
  'dashboard_widgets': _widgets,
  'dashboard_widgets_phone': _widgets,
  'dashboard_today_glance': _flagOrNull,
  'dashboard_widgets_default': _widgets,
  'dashboard_today_glance_default': _flagOrNull,
  'disabled_modules': _list,
  'hidden_modules': _list,
  'module_order': _list,
  'mobile_nav_order': _list,
  'housekeeping_payment_tasks': _flag(),
  'calendar_default_duration': _whole(5, 1440),
  'calendar_default_reminders': _reminders,
  'calendar_default_target': _target(
    '"google:<id>", "caldav:<accountId>|<url>" or '
    '"outlook:<accountId>|<calendarId>"',
    ['google', 'caldav', 'outlook'],
  ),
  'tasks_default_target': _target('"caldav:<accountId>|<url>"', [
    'caldav',
    'outlook',
  ]),
  'tasks_default_visibility': (field, value) =>
      const ['all', 'assignees', 'private'].contains(value)
      ? null
      : '$field must be "all", "assignees" or "private".',
  'tasks_default_locked': _flag('.'),
  'health_cycle_enabled': _flag(),
  'health_cycle_enabled_user': _flag(),
  'health_prevention_notify_caregivers': _flag(),
  'rewards_require_approval': _flag(),
  'tasks_subtasks_expanded': _flag(),
  'tasks_show_creator': _flag(),
  'tasks_default_points': _whole(0, 10000),
  'tasks_late_decay_enabled': _flag(),
  'countdown_grace_days': _whole(0, 90),
  'budget_month_start': (field, value) =>
      value is int && value >= 1 && value <= 28
      ? null
      : '$field must be a whole number from 1 to 28.',
  'weather_provider': (field, value) => value == null
      ? null
      : _choice('provider', ['open-meteo', 'openweathermap'])(field, value),
  'weather_lat': _within('latitude', 90),
  'weather_lon': _within('longitude', 180),
  'weather_units': _choice('unit', ['metric', 'imperial']),
  'weather_auto_locate': _flag('.'),
  'weather_user': _ownWeather,
  'holiday_country': (_, value) => value == null || _country.hasMatch('$value')
      ? null
      : 'Invalid country code (2 capital letters, e.g. DE).',
  'holiday_subdivision': (_, value) => value == null || _part.hasMatch('$value')
      ? null
      : 'Invalid region code (e.g. DE-BY).',
  'holiday_group': (_, value) =>
      value == null || value == '' || _part.hasMatch('$value')
      ? null
      : 'Invalid group code (e.g. CH-BE-VS).',
  'holiday_show_public': _flag('.'),
  'holiday_show_school': _flag('.'),
  'holiday_public_color': _hex('#FF3B30'),
  'holiday_school_color': _hex('#34C759'),
};
