import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import '../sync/sync_controller.dart';
import 'health_failure.dart';

/// The measurements whose visibility is chosen one by one, in the web app's
/// order (`VITAL_METRICS`).
const healthVitalScopes = [
  'bp',
  'glucose',
  'weight',
  'height',
  'head_circumference',
  'spo2',
  'temp',
  'sleep',
  'mood',
];

/// The other parts with a visibility of their own; `fasting` only for
/// those who may fast.
const healthAreaScopes = [
  'meds',
  'labs',
  'activities',
  'prevention',
  'nutrition',
  'fasting',
];

/// The key of a measurement's visibility, as the server names it.
String vitalScope(String type) => 'vital:$type';

/// What the export offers, in the web app's order and with nutrition.
const healthExportAreas = [
  'vitals',
  'activities',
  'labs',
  'meds-logs',
  'nutrition',
];

/// The file name the server gives an export (`exportFilename`): the range
/// only where both ends are given.
String healthExportName(String area, String? from, String? to) =>
    'health-$area${from != null && to != null ? '-${from}_$to' : ''}.csv';

/// What the page "Gesundheit" of the own settings shows.
class HealthOwnSettings {
  const HealthOwnSettings({
    this.cycleHousehold = true,
    this.cycleOwn = true,
    this.cycleShown = true,
    this.notifyCaregivers = false,
    this.defaults = const {},
  });

  /// Whether the household keeps the cycle at all (an admin's choice).
  final bool cycleHousehold;

  /// Whether the account wants to see it.
  final bool cycleOwn;

  /// What the two make together (`health_cycle_effective`).
  final bool cycleShown;
  final bool notifyCaregivers;

  /// The parts that differ from private, as `scope: family`.
  final Map<String, String> defaults;

  /// `family` or `private` for [scope].
  String visibilityOf(String scope) =>
      defaults[scope] == 'family' ? 'family' : 'private';

  HealthOwnSettings withPreferences(Object? data) {
    bool flag(String key, bool fallback) =>
        data is Map && data[key] is bool ? data[key] as bool : fallback;
    return HealthOwnSettings(
      cycleHousehold: flag('health_cycle_enabled', cycleHousehold),
      cycleOwn: flag('health_cycle_enabled_user', cycleOwn),
      cycleShown: flag('health_cycle_effective', cycleShown),
      notifyCaregivers: flag(
        'health_prevention_notify_caregivers',
        notifyCaregivers,
      ),
      defaults: defaults,
    );
  }

  HealthOwnSettings withDefaults(Map<String, String> defaults) =>
      HealthOwnSettings(
        cycleHousehold: cycleHousehold,
        cycleOwn: cycleOwn,
        cycleShown: cycleShown,
        notifyCaregivers: notifyCaregivers,
        defaults: defaults,
      );
}

/// Thrown when the server did not do what was asked.
class HealthPrivacyException implements Exception {
  const HealthPrivacyException(this.failure);

  final HealthFailure failure;

  @override
  String toString() => 'HealthPrivacyException($failure)';
}

/// The own settings of health and its export. Only with a connection.
class HealthPrivacyClient {
  HealthPrivacyClient({
    required this.api,
    required this.sessionEnded,
    required this.refreshRights,
  });

  final ApiClient api;
  final Future<void> Function() sessionEnded;
  final Future<void> Function() refreshRights;

  /// The account's settings and its defaults.
  Future<HealthOwnSettings> settings() => _call(() async {
    final preferences = await api.get('/preferences');
    final defaults = await api.get('/health/visibility-defaults');
    return const HealthOwnSettings()
        .withPreferences(_data(preferences))
        .withDefaults(_defaultsOf(_data(defaults)));
  });

  /// Sets the own preference [key] and answers the settings it leaves.
  Future<HealthOwnSettings> savePreference(
    HealthOwnSettings settings,
    String key,
    bool value,
  ) => _call(() async {
    final answer = await api.put('/preferences', body: {key: value});
    return settings.withPreferences(_data(answer));
  });

  /// Sets what new entries of [scope] start as; answers all defaults.
  Future<Map<String, String>> setDefault(String scope, String visibility) =>
      _call(() async {
        final answer = await api.put(
          '/health/visibility-defaults',
          body: {
            'defaults': {scope: visibility},
          },
        );
        return _defaultsOf(_data(answer));
      });

  /// Sets the own entries of [scope] there are to [visibility]; answers
  /// how many were changed.
  Future<int> apply(String scope, String visibility) => _call(() async {
    final answer = await api.patch(
      '/health/visibility-defaults/apply',
      body: {'scope': scope, 'visibility': visibility},
    );
    final data = _data(answer);
    return data is Map && data['updated'] is int ? data['updated'] as int : 0;
  });

  /// The CSV file of [area] for [userId], between the days [from] and [to]
  /// where given.
  Future<List<int>> export(
    String area, {
    required int userId,
    String? from,
    String? to,
  }) => _call(
    () => api.getBytes(
      '/health/export/$area',
      query: {'user_id': '$userId', 'from': ?from, 'to': ?to},
    ),
  );

  static Object? _data(Object? answer) => answer is Map ? answer['data'] : null;

  static Map<String, String> _defaultsOf(Object? data) {
    final defaults = data is Map ? data['defaults'] : null;
    return {
      if (defaults is Map)
        for (final MapEntry(:key, :value) in defaults.entries)
          if (key is String && value == 'family') key: 'family',
    };
  }

  Future<T> _call<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiException catch (e) {
      final failure = healthFailureOf(e);
      switch (failure) {
        case HealthFailure.signedOut:
          await sessionEnded();
        case HealthFailure.readOnly || HealthFailure.noAccess:
          await refreshRights();
        default:
          // The right to fast was taken away since the account was read.
          if (e.reason == 'FASTING_CAPABILITY_REQUIRED') await refreshRights();
      }
      throw HealthPrivacyException(failure);
    }
  }
}

/// Reads and sets the own health settings; `null` while nobody is signed
/// in.
final healthPrivacyClientProvider = Provider<HealthPrivacyClient?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return HealthPrivacyClient(
    api: api,
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
  );
});
