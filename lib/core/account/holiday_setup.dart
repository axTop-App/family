import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import '../sync/sync_controller.dart';
import 'own_account.dart';

/// The colours the server gives holidays and school holidays until an admin
/// chooses others.
const holidayPublicColorDefault = '#FF3B30';
const holidaySchoolColorDefault = '#34C759';

/// Which holidays the household sees, as `/preferences` names them.
class HolidaySetup {
  const HolidaySetup({
    this.country,
    this.subdivision,
    this.group,
    this.showPublic = false,
    this.showSchool = false,
    this.publicColor = holidayPublicColorDefault,
    this.schoolColor = holidaySchoolColorDefault,
    this.lastSync,
  });

  factory HolidaySetup.of(Map<String, dynamic> data) {
    String? text(String key) => switch (data[key]) {
      final String value when value.isNotEmpty => value,
      _ => null,
    };
    return HolidaySetup(
      country: text('holiday_country'),
      subdivision: text('holiday_subdivision'),
      group: text('holiday_group'),
      showPublic: data['holiday_show_public'] == true,
      showSchool: data['holiday_show_school'] == true,
      publicColor: text('holiday_public_color') ?? holidayPublicColorDefault,
      schoolColor: text('holiday_school_color') ?? holidaySchoolColorDefault,
      lastSync: DateTime.tryParse(text('holiday_last_sync') ?? '')?.toLocal(),
    );
  }

  /// An ISO code such as `DE`; `null` for no holidays at all.
  final String? country;

  /// A region such as `DE-NW`; `null` for the whole country.
  final String? subdivision;

  /// The school holidays of a community where a country has several, such
  /// as `BE-FR`.
  final String? group;
  final bool showPublic;
  final bool showSchool;
  final String publicColor;
  final String schoolColor;

  /// When the server last fetched the holidays.
  final DateTime? lastSync;

  /// What `PUT /preferences` takes, every field.
  Map<String, dynamic> get body => {
    'holiday_country': country,
    'holiday_subdivision': country == null ? null : subdivision,
    'holiday_group': country == null ? null : group,
    'holiday_show_public': showPublic,
    'holiday_show_school': showSchool,
    'holiday_public_color': publicColor,
    'holiday_school_color': schoolColor,
  };

  HolidaySetup copyWith({
    String? Function()? country,
    String? Function()? subdivision,
    String? Function()? group,
    bool? showPublic,
    bool? showSchool,
    String? publicColor,
    String? schoolColor,
    DateTime? lastSync,
  }) => HolidaySetup(
    country: country == null ? this.country : country(),
    subdivision: subdivision == null ? this.subdivision : subdivision(),
    group: group == null ? this.group : group(),
    showPublic: showPublic ?? this.showPublic,
    showSchool: showSchool ?? this.showSchool,
    publicColor: publicColor ?? this.publicColor,
    schoolColor: schoolColor ?? this.schoolColor,
    lastSync: lastSync ?? this.lastSync,
  );

  @override
  bool operator ==(Object other) =>
      other is HolidaySetup &&
      other.country == country &&
      other.subdivision == subdivision &&
      other.group == group &&
      other.showPublic == showPublic &&
      other.showSchool == showSchool &&
      other.publicColor.toLowerCase() == publicColor.toLowerCase() &&
      other.schoolColor.toLowerCase() == schoolColor.toLowerCase();

  @override
  int get hashCode => Object.hash(
    country,
    subdivision,
    group,
    showPublic,
    showSchool,
    publicColor.toLowerCase(),
    schoolColor.toLowerCase(),
  );
}

/// A country, region or school-holiday group the server knows holidays for.
class HolidayPlace {
  const HolidayPlace(this.code, this.name, {this.schoolHolidays = true});

  final String code;
  final String name;

  /// `false` where the server says the country has no school holidays.
  final bool schoolHolidays;
}

List<HolidayPlace> _places(Object? answer, String codeKey) {
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! List) return const [];
  return [
    for (final row in data.whereType<Map<String, dynamic>>())
      if (row[codeKey] case final String code when code.isNotEmpty)
        HolidayPlace(
          code,
          row['name'] is String ? row['name'] as String : code,
          schoolHolidays: row['schoolHolidays'] != false,
        ),
  ];
}

/// Reads what the household has set and where the server knows holidays,
/// with the device's sign-in; saves with the administration. Only an admin
/// saves (measured: 403 `device_credential` for every device, 403
/// `admin_required` for a member).
class HolidaySetupService {
  HolidaySetupService(this._ref);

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
      throw AccountException.of(e);
    }
  }

  Future<HolidaySetup> read() async {
    final answer = await _get('/preferences');
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return HolidaySetup.of(data is Map<String, dynamic> ? data : const {});
  }

  Future<List<HolidayPlace>> countries() async =>
      _places(await _get('/preferences/holidays/countries'), 'isoCode');

  /// The regions of [country], named in [language] where the server can.
  Future<List<HolidayPlace>> subdivisions(String country, String language) =>
      _get(
        '/preferences/holidays/subdivisions/${Uri.encodeComponent(country)}',
        {'lang': language},
      ).then((answer) => _places(answer, 'isoCode'));

  /// The school-holiday groups of [country], or of its [subdivision].
  Future<List<HolidayPlace>> groups(String country, String? subdivision) =>
      _get(
        [
          '/preferences/holidays/groups',
          Uri.encodeComponent(country),
          if (subdivision != null) Uri.encodeComponent(subdivision),
        ].join('/'),
      ).then((answer) => _places(answer, 'code'));

  /// Saves [setup] and lets the server fetch the holidays, as the web app
  /// does; answers what the server kept. The device reads them anew.
  Future<HolidaySetup> save(HolidaySetup setup) async {
    final kept = await _ref.read(ownAccountProvider).administered((api) async {
      final answer = await api.put('/preferences', body: setup.body);
      final data = answer is Map<String, dynamic> ? answer['data'] : null;
      var kept = data is Map<String, dynamic> ? HolidaySetup.of(data) : setup;
      if (kept.country != null) {
        final synced = await api.post('/preferences/holidays/sync', body: {});
        final at = synced is Map<String, dynamic> ? synced['data'] : null;
        final last = at is Map<String, dynamic> ? at['last_sync'] : null;
        if (last is String) {
          kept = kept.copyWith(lastSync: DateTime.tryParse(last)?.toLocal());
        }
      }
      return kept;
    });
    unawaited(_ref.read(syncProvider.notifier).syncNow());
    return kept;
  }
}

final holidaySetupProvider = Provider<HolidaySetupService>(
  HolidaySetupService.new,
);
