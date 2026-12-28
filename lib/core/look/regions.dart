import 'package:intl/intl.dart';

import 'region_table.dart';

export 'region_table.dart' show RegionPreset, regionPresets;

/// What the choice of a region shows while the household's values match
/// none: each was set on its own.
const customRegion = 'custom';

bool _sets(RegionPreset? preset, String currency, String date, String time) =>
    preset != null &&
    preset.currency == currency &&
    preset.date == date &&
    preset.time == time;

/// The first region whose values are exactly these; [customRegion] where
/// none is. Several regions set the same (Germany and Austria), so this
/// names one for all of them.
String detectRegion({
  required String currency,
  required String date,
  required String time,
}) {
  for (final MapEntry(key: code, value: preset) in regionPresets.entries) {
    if (_sets(preset, currency, date, time)) return code;
  }
  return customRegion;
}

/// The region of a household, as the web app reads it: the one it kept
/// ([region]) while the values are still those it set, else the first
/// that matches them, else [customRegion].
String resolveRegion({
  required String? region,
  required String currency,
  required String date,
  required String time,
}) {
  if (region != null &&
      (_sets(regionPresets[region], currency, date, time) ||
          _sets(legacyRegionPresets[region], currency, date, time))) {
    return region;
  }
  return detectRegion(currency: currency, date: date, time: time);
}

/// The locale numbers and amounts are written in: the household's region,
/// so that a household in Switzerland reads 1'234.50 whatever language the
/// device speaks. `null` where the values match no region or the device
/// does not hold them yet; the language of the device counts then.
String? numberLocaleFor({
  required String? region,
  required String? currency,
  required String? date,
  required String? time,
}) {
  if (currency == null || date == null || time == null) return null;
  final resolved = resolveRegion(
    region: region,
    currency: currency,
    date: date,
    time: time,
  );
  return resolved == customRegion ? null : numberLocaleOfRegion(resolved);
}

/// Regions `intl` has no numbers for and whose language alone writes them
/// differently from the web app: most of Spanish-speaking Central America
/// writes 1,234.50 as Latin America at large, Saudi Arabia in Arabic
/// digits. Costa Rica (1 234,50) has nothing alike and stays with Spain's.
const _numbersAs = {
  'es-CU': 'es_419',
  'es-DO': 'es_419',
  'es-GT': 'es_419',
  'es-HN': 'es_419',
  'es-NI': 'es_419',
  'es-PA': 'es_419',
  'es-PE': 'es_419',
  'es-SV': 'es_419',
  'ar-SA': 'ar_EG',
};

/// The name `intl` knows the numbers of [code] by: `de_CH` for `de-CH`,
/// without the script (`zh_TW` for `zh-Hant-TW`), the language alone where
/// the country has no numbers of its own there; `null` where even the
/// language is unknown.
String? numberLocaleOfRegion(String code) {
  final parts = code.split('-');
  final name =
      _numbersAs[code] ??
      (parts.length < 2 ? code : '${parts.first}_${parts.last}');
  return Intl.verifiedLocale(
    name,
    NumberFormat.localeExists,
    onFailure: (_) => null,
  );
}

/// The regions by name in the language [locale], sorted as the web app
/// lists them; English where the app has no names in that language.
List<({String code, String short, String full})> regionsNamed(String locale) =>
    regionNames[locale.split(RegExp('[_-]')).first] ?? regionNames['en']!;

/// The name of [code] in the list of regions; the code itself where the
/// app does not know the region.
String regionShortName(String code, String locale) =>
    regionsNamed(locale).where((r) => r.code == code).firstOrNull?.short ??
    code;

/// The full name of [code], where the list shows a shorter one ("VAE",
/// "Kanada (FR)"); `null` where both are the same.
String? regionFullName(String code, String locale) {
  final names = regionsNamed(locale).where((r) => r.code == code).firstOrNull;
  return names == null || names.full == names.short ? null : names.full;
}
