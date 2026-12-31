import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:yuvomi_mobile/core/account/household_region.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/look/regions.dart';
import 'package:yuvomi_mobile/core/money/money.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';

/// The regions of the web app: what each sets, which one a household
/// shows, and how numbers are written in it.
void main() {
  tearDown(() => householdFormats = const HouseholdFormats());

  group('the regions', () {
    test('each sets a currency and formats the server knows', () {
      expect(regionPresets, hasLength(74));
      for (final MapEntry(key: code, value: preset) in regionPresets.entries) {
        expect(householdCurrencies, contains(preset.currency), reason: code);
        expect(offeredDateFormats, contains(preset.date), reason: code);
        expect(['24h', '12h'], contains(preset.time), reason: code);
      }
    });

    test('the currencies are the web app\'s, sorted by code; the Serbian '
        'dinar came with 2.99, the Cayman dollar with 2.104', () {
      expect(householdCurrencies, hasLength(63));
      expect(householdCurrencies, [...householdCurrencies]..sort());
      expect(householdCurrencies, containsAll(['RSD', 'KYD']));
    });

    test('have a name in German and in English, sorted by it', () {
      for (final locale in ['de', 'en']) {
        final named = regionsNamed(locale);
        expect(
          {for (final r in named) r.code},
          regionPresets.keys.toSet(),
          reason: locale,
        );
        expect(
          named.every((r) => r.short.isNotEmpty && r.full.isNotEmpty),
          isTrue,
        );
      }
      final german = [for (final r in regionsNamed('de')) r.short];
      expect(german.first, 'Antigua & Barbuda');
      expect(german.indexOf('Deutschland'), lessThan(german.indexOf('Kuba')));
      expect(german, contains('Österreich'));
      // Sorted as the language sorts: Ö with O, not behind Z.
      expect(german.indexOf('Österreich'), lessThan(german.indexOf('Panama')));
    });

    test('are named short in the list and in full beside it', () {
      expect(regionShortName('de-DE', 'de'), 'Deutschland');
      expect(regionFullName('de-DE', 'de'), isNull);
      // A country with several languages says which.
      expect(regionShortName('de-CH', 'de'), 'Schweiz (DE)');
      expect(regionFullName('de-CH', 'de'), 'Schweiz (Deutsch)');
      expect(regionShortName('fr-CA', 'de_DE'), 'Kanada (FR)');
      expect(regionShortName('ar-AE', 'de'), 'VAE');
      expect(regionFullName('ar-AE', 'de'), 'Vereinigte Arabische Emirate');
      expect(regionShortName('en-US', 'en'), 'United States');
      // A language the app has no names in reads the English ones.
      expect(regionShortName('de-DE', 'fr'), 'Germany');
      // A region the app does not know keeps its code.
      expect(regionShortName('xx-YY', 'de'), 'xx-YY');
      expect(regionFullName('xx-YY', 'de'), isNull);
    });
  });

  group('the region of a household', () {
    test('is the first that sets its three values', () {
      expect(detectRegion(currency: 'EUR', date: 'dmy', time: '24h'), 'de-DE');
      expect(detectRegion(currency: 'CHF', date: 'dmy', time: '24h'), 'de-CH');
      expect(detectRegion(currency: 'USD', date: 'mdy', time: '12h'), 'en-US');
      expect(
        detectRegion(currency: 'EUR', date: 'mdy', time: '24h'),
        customRegion,
      );
    });

    String resolve(String? region, String currency, String date, String time) =>
        resolveRegion(
          region: region,
          currency: currency,
          date: date,
          time: time,
        );

    test('is the kept one while its values still stand', () {
      // Austria sets the same as Germany; kept, it stays Austria.
      expect(resolve('de-AT', 'EUR', 'dmy', '24h'), 'de-AT');
      expect(resolve('fr-FR', 'EUR', 'dmy_slash', '24h'), 'fr-FR');
      expect(resolve(null, 'EUR', 'dmy_slash', '24h'), 'es-ES');
    });

    test('is read from the values once they are no longer its own', () {
      expect(resolve('de-AT', 'CHF', 'dmy', '24h'), 'de-CH');
      expect(resolve('de-AT', 'EUR', 'dmy', '12h'), customRegion);
      // The server checks only the form of a region.
      expect(resolve('xx-YY', 'EUR', 'dmy', '24h'), 'de-DE');
      expect(resolve('custom', 'EUR', 'dmy', '24h'), 'de-DE');
      expect(resolve('', 'EUR', 'dmy', '24h'), 'de-DE');
    });

    test('stays the Netherlands with what they set before', () {
      expect(resolve('nl-NL', 'EUR', 'dmy_dash', '24h'), 'nl-NL');
      expect(resolve('nl-NL', 'EUR', 'dmy', '24h'), 'nl-NL');
      expect(resolve(null, 'EUR', 'dmy_dash', '24h'), 'nl-NL');
    });

    test('is shown from what `/preferences` names', () {
      HouseholdRegion of(Map<String, dynamic> data) => HouseholdRegion.of(data);
      expect(
        of({
          'region': 'de-AT',
          'currency': 'EUR',
          'date_format': 'dmy',
          'time_format': '24h',
        }).shownRegion,
        'de-AT',
      );
      expect(
        of({
          'region': null,
          'currency': 'EUR',
          'date_format': 'dmy',
          'time_format': '24h',
        }).shownRegion,
        'de-DE',
      );
      expect(
        of({
          'region': 'de-DE',
          'currency': 'EUR',
          'date_format': 'mdy',
          'time_format': '24h',
        }).shownRegion,
        customRegion,
      );
      // An answer without the formats says nothing about the region.
      expect(of({'currency': 'EUR'}).shownRegion, customRegion);
    });

    test('choosing one sends its values and itself', () {
      expect(HouseholdRegion.choosing('de-CH'), {
        'currency': 'CHF',
        'date_format': 'dmy',
        'time_format': '24h',
        'region': 'de-CH',
      });
      expect(HouseholdRegion.choosing('en-US'), {
        'currency': 'USD',
        'date_format': 'mdy',
        'time_format': '12h',
        'region': 'en-US',
      });
      expect(HouseholdRegion.choosing(customRegion), isNull);
      expect(HouseholdRegion.choosing('xx-YY'), isNull);
    });
  });

  group('numbers', () {
    test('are written as the web app writes them in each region', () {
      String plain(String text) => text
          .replaceAll(RegExp('[\u00a0\u202f]'), ' ')
          .replaceAll('\u2019', "'");
      final web = {
        for (final line in File(
          'test/look/region_numbers.tsv',
        ).readAsLinesSync())
          if (line.split('\t') case [final code, final text]) code: text,
      };
      expect(web.keys.toSet(), regionPresets.keys.toSet());
      // Costa Rica writes 1 234 567,891; `intl` has nothing alike.
      const apart = {'es-CR'};
      for (final code in regionPresets.keys) {
        final locale = numberLocaleOfRegion(code);
        expect(locale, isNotNull, reason: code);
        final written = (NumberFormat.decimalPattern(
          locale,
        )..maximumFractionDigits = 3).format(1234567.891);
        if (apart.contains(code)) {
          expect(plain(written), isNot(plain(web[code]!)), reason: code);
        } else {
          expect(plain(written), plain(web[code]!), reason: code);
        }
      }
    });

    test('have the name `intl` knows the region by', () {
      expect(numberLocaleOfRegion('de-CH'), 'de_CH');
      expect(numberLocaleOfRegion('en-US'), 'en_US');
      // Without the script.
      expect(numberLocaleOfRegion('zh-Hant-TW'), 'zh_TW');
      // The language alone where the country has no numbers of its own.
      expect(numberLocaleOfRegion('en-BZ'), 'en');
      expect(numberLocaleOfRegion('es-GT'), 'es_419');
      expect(numberLocaleOfRegion('xx-YY'), isNull);
    });

    test('follow the region once the device holds the three values', () {
      String? of({
        String? region,
        String? currency,
        String? date,
        String? time,
      }) => numberLocaleFor(
        region: region,
        currency: currency,
        date: date,
        time: time,
      );
      expect(
        of(region: 'de-CH', currency: 'CHF', date: 'dmy', time: '24h'),
        'de_CH',
      );
      // As the web app: without a kept region, the first that matches.
      expect(of(currency: 'EUR', date: 'dmy', time: '24h'), 'de');
      expect(of(currency: 'EUR', date: 'mdy', time: '24h'), isNull);
      // Not yet synced: the language of the device counts.
      expect(of(region: 'de-CH', currency: 'CHF', date: 'dmy'), isNull);
      expect(of(region: 'de-CH', date: 'dmy', time: '24h'), isNull);
      expect(of(), isNull);
    });

    test('the formats of the household carry the locale', () {
      final swiss = HouseholdFormats.held(
        date: 'dmy',
        time: '24h',
        region: 'de-CH',
        currency: 'CHF',
      );
      expect(swiss.numberLocale, 'de_CH');
      expect(swiss.copyWith(weekStart: 'sunday').numberLocale, 'de_CH');
      expect(swiss, isNot(const HouseholdFormats()));
      expect(numberLocale('en', swiss), 'de_CH');

      // An empty region is none; nothing held is the defaults.
      final none = HouseholdFormats.held(region: '');
      expect(none, const HouseholdFormats());
      expect(none.numberLocale, isNull);
      expect(numberLocale('en', none), 'en');
    });

    test(
      'amounts are written the way of the region, whatever the language',
      () {
        expect(formatMoney(123450, 2, 'CHF', 'de'), '1.234,50\u00a0CHF');
        expect(budgetAmountText(123450, 'EUR', 'en'), '€1,234.50');

        householdFormats = HouseholdFormats.held(
          date: 'dmy',
          time: '24h',
          region: 'de-CH',
          currency: 'CHF',
        );
        expect(formatMoney(123450, 2, 'CHF', 'de'), "CHF\u00a01'234.50");
        expect(formatMoney(-123450, 2, 'CHF', 'en'), "−CHF\u00a01'234.50");
        expect(budgetAmountText(123450, 'CHF', 'de'), "CHF\u00a01'234.50");

        // A household in Germany reads its amounts the German way on an
        // English device too, as in the browser.
        householdFormats = HouseholdFormats.held(
          date: 'dmy',
          time: '24h',
          currency: 'EUR',
        );
        expect(budgetAmountText(123450, 'EUR', 'en'), '1.234,50\u00a0€');
      },
    );
  });
}
