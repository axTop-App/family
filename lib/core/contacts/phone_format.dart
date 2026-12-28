import 'package:phone_numbers_parser/phone_numbers_parser.dart';

// Phone numbers as the web app writes them (`public/utils/phone.js`): in
// the way of the household's country where the number is of that country,
// internationally otherwise. What is stored stays as it was typed.

/// The country of a region as the household keeps it: `DE` of `de-DE`.
/// `null` where it names none.
String? phoneCountryOf(String? region) {
  if (region == null) return null;
  final code = region.split(RegExp('[-_]')).last.toUpperCase();
  return RegExp(r'^[A-Z]{2}$').hasMatch(code) ? code : null;
}

IsoCode? _iso(String? country) {
  if (country == null) return null;
  for (final code in IsoCode.values) {
    if (code.name == country) return code;
  }
  return null;
}

/// [raw] read as a number; `null` where it is none. Without a country only
/// a number written with its dial code is read: everything else would be a
/// guess.
PhoneNumber? _parse(String raw, String? country) {
  final text = raw.trim();
  if (text.isEmpty || !RegExp(r'\d').hasMatch(text)) return null;
  final iso = _iso(country);
  if (iso == null && !text.startsWith('+') && !text.startsWith('00')) {
    return null;
  }
  try {
    return PhoneNumber.parse(
      text,
      callerCountry: iso,
      destinationCountry: text.startsWith('+') || text.startsWith('00')
          ? null
          : iso,
    );
  } on Object {
    return null;
  }
}

/// [raw] as it is shown: national for a number of [country], else
/// international; unchanged where it cannot be read or has not the length
/// of a number.
String phoneDisplay(String raw, String? country) {
  final number = _parse(raw, country);
  if (number == null || !number.isValidLength()) return raw;
  try {
    return number.format(
      format: country != null && number.isoCode.name == country
          ? PhoneNumberFormat.national
          : PhoneNumberFormat.international,
    );
  } on Object {
    return raw;
  }
}

/// [raw] as the phone app takes it: with the dial code where the number
/// can be read, else its digits.
String phoneDialable(String raw, String? country) {
  final number = _parse(raw, country);
  if (number != null && number.isValidLength()) return number.international;
  return raw.replaceAll(RegExp(r'[^\d+*#]'), '');
}

/// Whether [raw] has the length of a number. Empty is fine, and so is
/// what nothing can be said about.
bool phonePlausible(String raw, String? country) {
  final text = raw.trim();
  if (text.isEmpty) return true;
  if (!RegExp(r'\d').hasMatch(text)) return false;
  final number = _parse(text, country);
  if (number == null) {
    // Without a country and without a dial code there is no rule.
    return _iso(country) == null &&
        !text.startsWith('+') &&
        !text.startsWith('00');
  }
  return number.isValidLength();
}
