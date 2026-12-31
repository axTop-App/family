import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../look/clock.dart'
    show dateFormatKey, householdRegionKey, timeFormatKey;
import '../look/regions.dart';
import '../providers.dart';
import '../sync/sync_controller.dart';
import '../sync/sync_engine.dart'
    show householdCurrencyKey, householdTimezoneKey;
import 'own_account.dart';

/// The languages the server stores its own entries in, each by its own
/// name (measured: `PUT /preferences` refuses any other with 400).
const dataLanguages = {
  'ar': 'العربية',
  'ca': 'Català',
  'cs': 'Čeština',
  'de': 'Deutsch',
  'el': 'Ελληνικά',
  'en': 'English',
  'es': 'Español',
  'fa': 'فارسی',
  'fil': 'Filipino',
  'fr': 'Français',
  'hi': 'हिन्दी',
  'hu': 'Magyar',
  'id': 'Bahasa Indonesia',
  'it': 'Italiano',
  'ja': '日本語',
  'ko': '한국어',
  'nb': 'Norsk bokmål',
  'nl': 'Nederlands',
  'pl': 'Polski',
  'pt': 'Português',
  'pt-BR': 'Português (Brasil)',
  'ru': 'Русский',
  'sv': 'Svenska',
  'tr': 'Türkçe',
  'uk': 'Українська',
  'vi': 'Tiếng Việt',
  'zh': '中文（简体）',
  'zh-Hant': '中文（繁體）',
};

/// The currencies the server counts in (as `public/shared/currency-codes.js`
/// of the web app; measured: any other gives 400).
const householdCurrencies = [
  'AED', 'ARS', 'AUD', 'BBD', 'BOB', 'BRL', 'BSD', 'BYN', 'BZD', 'CAD', //
  'CHF', 'CLP', 'CNY', 'COP', 'CRC', 'CUP', 'CZK', 'DKK', 'DOP', 'EUR', //
  'GBP', 'GTQ', 'GYD', 'HKD', 'HNL', 'HTG', 'HUF', 'IDR', 'ILS', 'INR', //
  'IRR', 'JMD', 'JPY', 'KRW', 'KYD', 'KZT', 'MOP', 'MXN', 'MYR', 'NIO', //
  'NOK', 'NZD', 'PAB', 'PEN', 'PHP', 'PLN', 'PYG', 'RSD', 'RUB', 'SAR', //
  'SEK', 'SGD', 'SRD', 'TRY', 'TTD', 'TWD', 'UAH', 'USD', 'UYU', 'VES', //
  'VND', 'XCD', 'ZAR',
];

/// A currency short, as the web app names it in a list: the code, and its
/// sign where that is not the code itself (`USD $`, `CHF`).
String currencyLabel(String code, String locale) {
  final sign = NumberFormat.simpleCurrency(
    locale: locale,
    name: code,
  ).currencySymbol;
  return sign == code ? code : '$code $sign';
}

/// Region, language, currency and time zone of the household, as
/// `/preferences` names them.
class HouseholdRegion {
  const HouseholdRegion({
    this.language,
    this.languageAuto,
    this.currency = 'EUR',
    this.timezone,
    this.timezoneEffective,
    this.region,
    this.dateFormat,
    this.timeFormat,
  });

  factory HouseholdRegion.of(Map<String, dynamic> data) => HouseholdRegion(
    language: data['language'] as String?,
    languageAuto: data['language_auto'] as String?,
    currency: data['currency'] as String? ?? 'EUR',
    timezone: data['timezone'] as String?,
    timezoneEffective: data['timezone_effective'] as String?,
    region: switch (data['region']) {
      final String code when code.isNotEmpty => code,
      _ => null,
    },
    dateFormat: data['date_format'] as String?,
    timeFormat: data['time_format'] as String?,
  );

  /// The region the household kept; `null` where it chose none.
  final String? region;

  /// How the household writes dates (`date_format`) and times
  /// (`time_format`); `null` where the answer names none.
  final String? dateFormat;
  final String? timeFormat;

  /// The region to show as chosen, as the web app reads it: the kept one
  /// while currency and formats are still those it set, else the first
  /// that sets these, else [customRegion].
  String get shownRegion => switch ((dateFormat, timeFormat)) {
    (final date?, final time?) => resolveRegion(
      region: region,
      currency: currency,
      date: date,
      time: time,
    ),
    _ => customRegion,
  };

  /// What choosing the region [code] sends: its currency and formats, and
  /// the region itself, so that it stays the one shown among those that
  /// set the same. `null` for a region the app does not know.
  static Map<String, Object?>? choosing(String code) =>
      switch (regionPresets[code]) {
        final preset? => {
          'currency': preset.currency,
          'date_format': preset.date,
          'time_format': preset.time,
          'region': code,
        },
        null => null,
      };

  /// The language chosen; `null` where the server picks it.
  final String? language;

  /// The language the server picks while none is chosen.
  final String? languageAuto;
  final String currency;

  /// The zone chosen; `null` where the server's own zone counts.
  final String? timezone;

  /// The zone that counts now.
  final String? timezoneEffective;
}

/// Reads and sets language, currency and time zone of the household. Every
/// device reads them; only the session of an admin sets them (measured:
/// 403 `device_credential` for a device, 403 `admin_required` for a
/// member).
class HouseholdRegionService {
  HouseholdRegionService(this._ref);

  final Ref _ref;

  Future<HouseholdRegion> read() async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    try {
      return _region(await api.get('/preferences'));
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const AccountException(AccountFailure.ended);
      }
      throw AccountException.of(e);
    }
  }

  /// Sets what [change] names (`language`, `currency`, `timezone`; `null`
  /// goes back to automatic; or what a region sets) with the
  /// administration, and answers what the server keeps now. The own device
  /// follows at once with the zone that counts, the currency, the formats
  /// and the region, and syncs afresh.
  Future<HouseholdRegion> save(Map<String, Object?> change) async {
    final answer = await _ref
        .read(ownAccountProvider)
        .administered((api) => api.put('/preferences', body: change));
    final data = _data(answer);
    final region = HouseholdRegion.of(data);
    final db = _ref.read(databaseProvider);
    if (region.timezoneEffective case final zone? when zone.isNotEmpty) {
      await db.writeMeta(householdTimezoneKey, zone);
    }
    await db.writeMeta(householdCurrencyKey, region.currency);
    if (region.dateFormat case final format?) {
      await db.writeMeta(dateFormatKey, format);
    }
    if (region.timeFormat case final format?) {
      await db.writeMeta(timeFormatKey, format);
    }
    if (data.containsKey('region')) {
      await db.writeMeta(householdRegionKey, region.region ?? '');
    }
    unawaited(_ref.read(syncProvider.notifier).syncNow());
    return region;
  }

  HouseholdRegion _region(Object? answer) => HouseholdRegion.of(_data(answer));

  Map<String, dynamic> _data(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return data is Map<String, dynamic> ? data : const {};
  }
}

final householdRegionProvider = Provider<HouseholdRegionService>(
  HouseholdRegionService.new,
);
