import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';

/// The kinds a type of prevention has.
const preventionKinds = ['vaccination', 'checkup'];

/// The longest interval the server takes: 50 years.
const maxIntervalMonths = 600;

/// A vaccination or check-up the household names itself.
class PreventionType {
  const PreventionType({
    required this.id,
    required this.name,
    required this.kind,
    this.intervalMonths,
    this.icon,
  });

  static PreventionType? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final name = row['name'];
    if (id is! int || name is! String) return null;
    final months = row['default_interval_months'];
    final icon = row['icon'];
    return PreventionType(
      icon: icon is String && icon.isNotEmpty ? icon : null,
      id: id,
      name: name,
      kind: row['kind'] == 'checkup' ? 'checkup' : 'vaccination',
      intervalMonths: months is int && months > 0 ? months : null,
    );
  }

  final int id;
  final String name;
  final String kind;

  /// `null` for a one-off.
  final int? intervalMonths;

  /// The name of its Lucide icon; the server files a syringe without one.
  final String? icon;
}

/// The icon of a type nobody chose one for.
const preventionDefaultIcon = 'syringe';

/// What the form holds of a type.
class PreventionTypeDraft {
  const PreventionTypeDraft({
    required this.name,
    required this.kind,
    this.intervalMonths,
    this.icon,
  });

  final String name;
  final String kind;
  final int? intervalMonths;

  /// Sent only where one was chosen: an unknown one stays as it is.
  final String? icon;

  /// What `POST` and `PATCH` take; a one-off is sent as `null` only when an
  /// existing type changes, as the web app does.
  Map<String, Object?> body({required bool existing}) => {
    'name': name.trim(),
    'kind': kind,
    if (intervalMonths != null || existing)
      'default_interval_months': intervalMonths,
    'icon': ?icon,
  };
}

/// An interval as the form shows it: a whole number of years where the
/// months make one, else months.
({int value, bool years})? intervalInput(int? months) {
  if (months == null || months <= 0) return null;
  return months % 12 == 0
      ? (value: months ~/ 12, years: true)
      : (value: months, years: false);
}

/// What the server says when the type is gone.
const _gone = 'health_prevention_type_not_found';

/// Thrown when the type was deleted meanwhile.
class PreventionTypeGone implements Exception {
  const PreventionTypeGone();
}

/// Reads the household's types with the device, and files, changes and
/// deletes them with the administration (measured: a device gets 403
/// `device_credential` for writing).
class PreventionTypes {
  PreventionTypes(this._ref);

  final Ref _ref;

  OwnAccount get _account => _ref.read(ownAccountProvider);

  Future<List<PreventionType>> read() async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    try {
      final answer = await api.get('/health/prevention/types');
      final data = answer is Map ? answer['data'] : null;
      return [
        if (data is List)
          for (final row in data) ?PreventionType.of(row),
      ];
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const AccountException(AccountFailure.ended);
      }
      throw AccountException.of(e);
    }
  }

  Future<void> add(PreventionTypeDraft draft) => _send(
    (api) =>
        api.post('/health/prevention/types', body: draft.body(existing: false)),
  );

  Future<void> change(PreventionType type, PreventionTypeDraft draft) => _send(
    (api) => api.patch(
      '/health/prevention/types/${type.id}',
      body: draft.body(existing: true),
    ),
  );

  /// Deletes [type]; one deleted meanwhile counts as done.
  Future<void> delete(PreventionType type) async {
    try {
      await _send((api) => api.delete('/health/prevention/types/${type.id}'));
    } on PreventionTypeGone {
      return;
    }
  }

  Future<void> _send(Future<Object?> Function(ApiClient api) action) =>
      _account.administered((api) async {
        try {
          await action(api);
        } on ApiException catch (e) {
          if (e.reason == _gone) throw const PreventionTypeGone();
          rethrow;
        }
      });
}

final preventionTypesProvider = Provider<PreventionTypes>(PreventionTypes.new);
