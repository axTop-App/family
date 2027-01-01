import 'package:intl/intl.dart';

// Numbers as somebody types them into a plain field: portions eaten, the
// nutrients of a recipe.

final _plain = RegExp(r'^\d+(?:[.,]\d+)?$');

/// [text] as a number that is not negative; `null` where it is none. Point
/// and comma both part the decimals, whatever the keyboard offers. Where
/// the one that [locale] does not use stands before exactly three digits,
/// it may have been meant to group ("1.200" in German): then it is no
/// number, and the field asks.
double? plainNumber(String text, String locale) {
  final typed = text.trim();
  if (!_plain.hasMatch(typed)) return null;
  final other = NumberFormat.decimalPattern(locale).symbols.DECIMAL_SEP == ','
      ? '.'
      : ',';
  if (RegExp('\\$other\\d{3}\$').hasMatch(typed)) return null;
  return double.parse(typed.replaceAll(',', '.'));
}

/// [value] as [plainNumber] reads it again; empty for none.
String plainNumberText(num? value, String locale) => value == null
    ? ''
    : (NumberFormat.decimalPattern(locale)
            ..turnOffGrouping()
            ..maximumFractionDigits = 6)
          .format(value);
