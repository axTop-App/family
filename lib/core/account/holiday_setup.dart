import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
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

/// How many regions the server takes beside the first one.
const holidayExtraRegionsMost = 9;

/// A further region whose holidays the household sees, in its own colour.
class HolidayRegion {
  const HolidayRegion({
    required this.country,
    this.subdivision,
    this.group,
    required this.color,
  });

  static HolidayRegion? of(Object? row) {
    if (row is! Map) return null;
    String? text(String key) => switch (row[key]) {
      final String value when value.isNotEmpty => value,
      _ => null,
    };
    final country = text('country');
    final color = text('color');
    if (country == null || color == null) return null;
    return HolidayRegion(
      country: country,
      subdivision: text('subdivision'),
      group: text('group'),
      color: color,
    );
  }

  final String country;
  final String? subdivision;
  final String? group;

  /// `#RRGGBB`, for its public and its school holidays alike.
  final String color;

  Map<String, Object?> get body => {
    'country': country,
    'subdivision': subdivision,
    'group': group,
    'color': color,
  };

  /// Whether it names the same place; the server takes each only once.
  bool samePlace(String? country, String? subdivision, String? group) =>
      this.country == country &&
      this.subdivision == subdivision &&
      this.group == group;

  @override
  bool operator ==(Object other) =>
      other is HolidayRegion &&
      other.samePlace(country, subdivision, group) &&
      other.color.toLowerCase() == color.toLowerCase();

  @override
  int get hashCode =>
      Object.hash(country, subdivision, group, color.toLowerCase());
}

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
    this.extra,
    this.incomplete = false,
  });

  factory HolidaySetup.of(Map<String, dynamic> data) {
    String? text(String key) => switch (data[key]) {
      final String value when value.isNotEmpty => value,
      _ => null,
    };
    final extra = data['holiday_extra_regions'];
    return HolidaySetup(
      extra: extra is List
          ? [for (final row in extra) ?HolidayRegion.of(row)]
          : null,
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

  /// The further regions beside the first; `null` where the server knows
  /// none yet (before 2.104.0), and nothing is then sent about them.
  final List<HolidayRegion>? extra;

  /// Whether the last fetch did not get every region; the server tries
  /// again by itself.
  final bool incomplete;

  /// Whether the household sees any place at all.
  bool get any => country != null || (extra?.isNotEmpty ?? false);

  /// The countries of all its places, the first one first.
  Set<String> get countries => {
    ?country,
    for (final region in extra ?? const <HolidayRegion>[]) region.country,
  };

  /// Whether one of its places is this one already; [but] is left out.
  bool holds(
    String country,
    String? subdivision,
    String? group, {
    HolidayRegion? but,
  }) =>
      (this.country == country &&
          this.subdivision == subdivision &&
          this.group == group) ||
      (extra ?? const <HolidayRegion>[]).any(
        (region) =>
            !identical(region, but) &&
            region.samePlace(country, subdivision, group),
      );

  /// What `PUT /preferences` takes, every field.
  Map<String, dynamic> get body => {
    'holiday_country': country,
    'holiday_subdivision': country == null ? null : subdivision,
    'holiday_group': country == null ? null : group,
    'holiday_show_public': showPublic,
    'holiday_show_school': showSchool,
    'holiday_public_color': publicColor,
    'holiday_school_color': schoolColor,
    if (extra case final extra?)
      'holiday_extra_regions': [for (final region in extra) region.body],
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
    List<HolidayRegion>? extra,
    bool? incomplete,
  }) => HolidaySetup(
    country: country == null ? this.country : country(),
    subdivision: subdivision == null ? this.subdivision : subdivision(),
    group: group == null ? this.group : group(),
    showPublic: showPublic ?? this.showPublic,
    showSchool: showSchool ?? this.showSchool,
    publicColor: publicColor ?? this.publicColor,
    schoolColor: schoolColor ?? this.schoolColor,
    lastSync: lastSync ?? this.lastSync,
    extra: extra ?? this.extra,
    incomplete: incomplete ?? this.incomplete,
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
      other.schoolColor.toLowerCase() == schoolColor.toLowerCase() &&
      listEquals(other.extra, extra);

  @override
  int get hashCode => Object.hash(
    country,
    subdivision,
    group,
    showPublic,
    showSchool,
    publicColor.toLowerCase(),
    schoolColor.toLowerCase(),
    Object.hashAll(extra ?? const []),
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
      if (kept.any) {
        final synced = await api.post('/preferences/holidays/sync', body: {});
        final at = synced is Map<String, dynamic> ? synced['data'] : null;
        final last = at is Map<String, dynamic> ? at['last_sync'] : null;
        kept = kept.copyWith(
          lastSync: last is String ? DateTime.tryParse(last)?.toLocal() : null,
          incomplete: at is Map<String, dynamic> && at['incomplete'] == true,
        );
      }
      return kept;
    });
    unawaited(_ref.read(syncProvider.notifier).syncNow());
    return kept;
  }
}

/// What the server said about regions and groups while a page is open: each
/// is asked for once, and the names of the places chosen come from here.
class HolidayPlaceBook {
  HolidayPlaceBook(this._service, this.language);

  final HolidaySetupService _service;
  final String language;

  List<HolidayPlace> countries = const [];
  final _subdivisions = <String, List<HolidayPlace>>{};
  final _groups = <String, List<HolidayPlace>>{};

  static String _key(String country, String? subdivision) =>
      '$country|${subdivision ?? ''}';

  Future<void> loadCountries() async => countries = await _service.countries();

  /// Asks for the regions of [country] and its groups, or those of
  /// [subdivision], where they are not known yet.
  Future<void> load(String? country, String? subdivision) async {
    if (country == null) return;
    if (!_subdivisions.containsKey(country)) {
      _subdivisions[country] = await _service.subdivisions(country, language);
    }
    final key = _key(country, subdivision);
    if (!_groups.containsKey(key)) {
      _groups[key] = await _service.groups(country, subdivision);
    }
  }

  /// Whether the server was asked for the place already.
  bool knows(String? country, String? subdivision) =>
      country == null || _groups.containsKey(_key(country, subdivision));

  List<HolidayPlace> subdivisionsOf(String? country) =>
      _subdivisions[country] ?? const [];

  List<HolidayPlace> groupsOf(String? country, String? subdivision) =>
      country == null
      ? const []
      : _groups[_key(country, subdivision)] ?? const [];

  /// `false` where the server says [country] has no school holidays.
  bool schoolHolidays(String? country) =>
      countries
          .where((place) => place.code == country)
          .firstOrNull
          ?.schoolHolidays ??
      true;

  /// "Germany · Bayern"; a code stands where the server gave no name.
  String nameOf(HolidayRegion region) {
    String name(List<HolidayPlace> places, String code) =>
        places.where((place) => place.code == code).firstOrNull?.name ?? code;
    return [
      name(countries, region.country),
      if (region.subdivision case final code?)
        name(subdivisionsOf(region.country), code),
      if (region.group case final code?)
        name(groupsOf(region.country, region.subdivision), code),
    ].join(' · ');
  }
}

final holidaySetupProvider = Provider<HolidaySetupService>(
  HolidaySetupService.new,
);
