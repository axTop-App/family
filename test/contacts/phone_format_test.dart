import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/contacts/phone_format.dart';

/// Phone numbers in the way of the household's country.
void main() {
  test('the country of a region', () {
    expect(phoneCountryOf('de-DE'), 'DE');
    expect(phoneCountryOf('en_US'), 'US');
    expect(phoneCountryOf('AT'), 'AT');
    expect(phoneCountryOf('de'), 'DE');
    expect(phoneCountryOf('de-1996'), isNull);
    expect(phoneCountryOf(null), isNull);
    expect(phoneCountryOf(''), isNull);
  });

  test('a number of the country is written nationally, another one '
      'internationally', () {
    final home = phoneDisplay('+4922112345678', 'DE');
    expect(home.startsWith('0221'), isTrue, reason: home);
    expect(home.replaceAll(RegExp(r'\D'), ''), '022112345678');

    final typed = phoneDisplay('0221 12345678', 'DE');
    expect(typed.replaceAll(RegExp(r'\D'), ''), '022112345678');

    final abroad = phoneDisplay('+33611223344', 'DE');
    expect(abroad.startsWith('+33'), isTrue, reason: abroad);
    expect(abroad.replaceAll(RegExp(r'\D'), ''), '33611223344');
  });

  test('what cannot be read stays as it was typed', () {
    expect(phoneDisplay('Büro: frag Ada', 'DE'), 'Büro: frag Ada');
    expect(phoneDisplay('12', 'DE'), '12');
    expect(phoneDisplay('', 'DE'), '');
    // Without a country only a dial code tells where a number belongs.
    expect(phoneDisplay('0221 12345678', null), '0221 12345678');
    expect(
      phoneDisplay('+33611223344', null).replaceAll(RegExp(r'\D'), ''),
      '33611223344',
    );
  });

  test('dialled with the dial code where the number can be read', () {
    expect(phoneDialable('0221 12345678', 'DE'), '+4922112345678');
    expect(phoneDialable('+33 6 11 22 33 44', 'DE'), '+33611223344');
    expect(phoneDialable('0221 / 12 34', null), '02211234');
    expect(phoneDialable('*100#', 'DE'), '*100#');
  });

  test('a number that is too short looks incomplete; empty is fine', () {
    expect(phonePlausible('', 'DE'), isTrue);
    expect(phonePlausible('0221 12345678', 'DE'), isTrue);
    expect(phonePlausible('+33611223344', 'DE'), isTrue);
    expect(phonePlausible('02', 'DE'), isFalse);
    expect(phonePlausible('+33 6', null), isFalse);
    expect(phonePlausible('abc', 'DE'), isFalse);
    // Nothing can be said without a country and without a dial code.
    expect(phonePlausible('0221 12345678', null), isTrue);
  });
}
