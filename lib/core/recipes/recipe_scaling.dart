import 'package:intl/intl.dart';

// The quantities of a recipe for other servings, as the web app reckons
// them (`public/utils/scale-quantity.js` with `toDecimalString` of
// `money.js`): a number, a fraction, a mixed fraction or a fraction sign
// ("½", "1½") at the start is multiplied, the rest stays as it was written.
// Units are not converted.

/// The fraction signs a quantity can start with, as the web app knows them:
/// "¼", "½", "¾" and the block "Number Forms" up to "⅞", each as numerator
/// and denominator.
const _fractionSigns = {
  '½': (1, 2),
  '⅓': (1, 3),
  '⅔': (2, 3),
  '¼': (1, 4),
  '¾': (3, 4),
  '⅕': (1, 5),
  '⅖': (2, 5),
  '⅗': (3, 5),
  '⅘': (4, 5),
  '⅙': (1, 6),
  '⅚': (5, 6),
  '⅐': (1, 7),
  '⅛': (1, 8),
  '⅜': (3, 8),
  '⅝': (5, 8),
  '⅞': (7, 8),
  '⅑': (1, 9),
  '⅒': (1, 10),
};

/// The separators any region writes in numbers; one of them followed by a
/// digit right after the number means the number was cut off there.
const _numberSeparators = {'.', ',', "'", '’', '٫', '٬', '·'};

/// How much more or less [chosen] is than [base], the servings the
/// quantities are written for. Without [base], [chosen] is the factor.
double servingsFactor(int? base, num? chosen) {
  if (chosen == null || !chosen.isFinite || chosen <= 0) return 1;
  return base != null && base > 0 ? chosen / base : chosen.toDouble();
}

/// [quantity] for [factor] times as much, in the numbers of [locale]. What
/// does not start with a number stays as it is, and so does a number
/// written with a thousands separator.
String? scaleQuantity(String? quantity, double factor, String locale) {
  if (quantity == null || quantity.isEmpty || factor == 1) return quantity;
  final original = quantity.trim();
  final text = _decimalText(original, locale);
  if (text.isEmpty) return quantity;
  final chars = original.runes.toList();
  String restOf(RegExpMatch match, int tail) => String.fromCharCodes(
    chars.skip(match[0]!.runes.length - match[tail]!.runes.length),
  );
  String scaled(double value) => _format(value * factor, locale);

  // A fraction sign is one symbol: what follows can never be the rest of
  // it, so this form needs no look at where the number breaks off. The
  // whole number stands right before it or with a space ("1½", "1 ½").
  final sign = RegExp(r'^(\d+)?\s*([¼-¾⅐-⅞])(.*)$').firstMatch(text);
  if (sign != null) {
    final (num, den) = _fractionSigns[sign[2]!]!;
    final whole = sign[1] == null ? 0.0 : double.parse(sign[1]!);
    return '${scaled(whole + num / den)}${restOf(sign, 3)}';
  }

  final mixed = RegExp(r'^(\d+)\s+(\d+)/(\d+)(.*)$').firstMatch(text);
  if (mixed != null) {
    if (_breaksOff(mixed[4]!)) return quantity;
    final den = int.parse(mixed[3]!);
    if (den > 0) {
      final value = int.parse(mixed[1]!) + int.parse(mixed[2]!) / den;
      return '${scaled(value)}${restOf(mixed, 4)}';
    }
  }
  final fraction = RegExp(r'^(\d+)/(\d+)(.*)$').firstMatch(text);
  if (fraction != null) {
    if (_breaksOff(fraction[3]!)) return quantity;
    final den = int.parse(fraction[2]!);
    if (den > 0) {
      return '${scaled(int.parse(fraction[1]!) / den)}${restOf(fraction, 3)}';
    }
  }
  final decimal = RegExp(r'^(\d+(?:\.\d+)?)(.*)$').firstMatch(text);
  if (decimal != null && !_breaksOff(decimal[2]!)) {
    final base = double.tryParse(decimal[1]!);
    if (base != null && base.isFinite) {
      return '${scaled(base)}${restOf(decimal, 2)}';
    }
  }
  return quantity;
}

/// [text] with the decimal separator of [locale] as `.`; empty where the
/// number at its start is grouped ("1.000 g" in German): that one is not
/// to be guessed at.
String _decimalText(String text, String locale) {
  final symbols = NumberFormat.decimalPattern(locale).symbols;
  final decimal = symbols.DECIMAL_SEP;
  final group = symbols.GROUP_SEP;
  if (group != decimal && group.trim().isNotEmpty) {
    final g = RegExp.escape(group);
    final d = RegExp.escape(decimal);
    final number = RegExp('^\\d+(?:[$g$d]\\d+)*').stringMatch(text) ?? '';
    if (RegExp('$g\\d{3}(?!\\d)').hasMatch(number)) return '';
  }
  return text.replaceAll(decimal, '.');
}

bool _breaksOff(String rest) {
  final chars = rest.runes.toList();
  if (chars.length < 2) return false;
  final first = String.fromCharCode(chars[0]);
  final second = String.fromCharCode(chars[1]);
  return _numberSeparators.contains(first) && RegExp(r'^\d$').hasMatch(second);
}

String _format(double value, String locale) =>
    (NumberFormat.decimalPattern(locale)
          ..maximumFractionDigits = 2
          ..minimumFractionDigits = 0
          ..turnOffGrouping())
        .format(value);
