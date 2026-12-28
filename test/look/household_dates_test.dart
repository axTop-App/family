import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/features/budget/split_expense_form_screen.dart';
import 'package:yuvomi_mobile/features/today/today_family.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

/// A date in digits follows the household, not the language.
void main() {
  tearDown(() => householdFormats = const HouseholdFormats());

  test('no page writes a date in digits by the language', () {
    final byLanguage = RegExp(r'DateFormat\s*\.(yMd|Md|yMEd|MEd)\(');
    final found = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            // Material's own texts are put together there.
            !file.path.endsWith('core/look/clock.dart') &&
            byLanguage.hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(found, isEmpty);
  });

  test('split expenses and the family write in the household way', () {
    householdFormats = const HouseholdFormats(date: 'ymd');
    final l = AppLocalizationsDe();
    expect(splitDateText('2026-12-05'), '2026-12-05');
    expect(familyDayLabel(l, '2026-12-31', '2026-12-05'), '12-31');
    expect(familyDayLabel(l, '2027-01-05', '2026-12-05'), '2027-01-05');

    householdFormats = const HouseholdFormats(date: 'dmy_slash');
    expect(splitDateText('2026-12-05'), '05/12/2026');
    expect(familyDayLabel(l, '2026-12-31', '2026-12-05'), '31/12');
  });
}
