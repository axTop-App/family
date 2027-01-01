import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/budget/budget_conversion.dart';
import 'package:yuvomi_mobile/features/budget/budget_conversion_note.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// What the app says of sums over accounts in other currencies.
void main() {
  setUpAll(initializeDateFormatting);

  final l = lookupAppLocalizations(const Locale('de'));
  const nbsp = '\u00a0';

  BudgetConversion read(
    List<Object?> missing, {
    bool approx = false,
    String? at,
  }) => BudgetConversion.fromJson({
    'approx': approx,
    'rates_at': at,
    'unconverted': missing,
  })!;

  test('without a note there is nothing to say', () {
    expect(BudgetConversion.fromJson(null), isNull);
    expect(budgetConversionText(l, null), isEmpty);
    expect(budgetConversionText(l, read(const [])), isEmpty);
    // Converted, but the server does not know since when.
    expect(budgetConversionText(l, read(const [], approx: true)), isEmpty);
    // There are rates, but nothing needed them.
    expect(
      budgetConversionText(l, read(const [], at: '2026-12-13T08:00:00.000Z')),
      isEmpty,
    );
  });

  test('the day of the rates, and each amount without one', () {
    expect(
      budgetConversionText(
        l,
        read(
          [
            {'currency': 'CHF', 'income': 50, 'expenses': -7.5, 'transfers': 9},
            {
              'currency': 'JPY',
              'income': 0,
              'expenses': -20000,
              'transfers': 0,
            },
            {'currency': 'USD', 'income': 0, 'expenses': 0, 'transfers': 12},
            {'currency': 'GBP', 'income': 0, 'expenses': 0, 'transfers': 0},
            {'income': 1},
            'kaputt',
          ],
          approx: true,
          at: '2026-12-13T08:00:00.000Z',
        ),
      ),
      'Umgerechnet zu Kursen vom 13.12.2026. Nicht enthalten, weil ein '
      'Wechselkurs fehlt: +50,00${nbsp}CHF · −7,50${nbsp}CHF · '
      '−20.000$nbsp¥ · −12,00$nbsp\$',
    );
  });

  test('the time compared with is named, and the same of the rates is not '
      'said twice', () {
    String before(BudgetConversion? previous, BudgetConversion? current) =>
        budgetPreviousConversionText(
          l,
          previous,
          (text) => 'Nov: $text',
          current: current,
        );
    final rated = read(const [], approx: true, at: '2026-11-13T08:00:00.000Z');
    final lacking = read([
      {'currency': 'CHF', 'income': 50, 'expenses': 0},
    ]);
    expect(before(null, null), isEmpty);
    expect(before(rated, null), 'Nov: Umgerechnet zu Kursen vom 13.11.2026');
    expect(before(rated, rated), isEmpty);
    expect(before(rated, lacking), startsWith('Nov: '));
    expect(
      before(lacking, rated),
      'Nov: Nicht enthalten, weil ein Wechselkurs fehlt: +50,00${nbsp}CHF',
    );
  });
}
