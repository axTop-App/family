import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/recipes/recipe_scaling.dart';

/// The quantities of a recipe for other servings, against what the web
/// app's `scaleQuantityText` answered for the same: `scale_reference.json`
/// holds 780 cases in German and English, written from the web app's own
/// files by `werkzeuge/skalieren.mjs` on 21.12.2026 (upstream `75106ab5b`,
/// with the fraction signs of `74e7f1647`).
void main() {
  test('as the web app reckons', () {
    final cases = jsonDecode(
      File('test/recipes/scale_reference.json').readAsStringSync(),
    ) as List;
    final wrong = [
      for (final c in cases.cast<Map<String, dynamic>>())
        if (scaleQuantity(
              c['q'] as String,
              (c['f'] as num).toDouble(),
              c['loc'] as String,
            ) !=
            c['r'])
          '${c['loc']} "${c['q']}" × ${c['f']}: '
              '"${scaleQuantity(c['q'] as String, (c['f'] as num).toDouble(), c['loc'] as String)}" '
              'statt "${c['r']}"',
    ];
    expect(wrong, isEmpty);
  });

  test('a fraction sign at the start counts, with or without a whole '
      'number before it', () {
    expect(scaleQuantity('½ l', 2, 'de'), '1 l');
    expect(scaleQuantity('1½ l', 2, 'de'), '3 l');
    expect(scaleQuantity('1 ½ l', 2, 'de'), '3 l');
    expect(scaleQuantity('¾ Tasse', 2, 'de'), '1,5 Tasse');
    expect(scaleQuantity('¾ cup', 2, 'en'), '1.5 cup');
    expect(scaleQuantity('⅓ TL', 3, 'de'), '1 TL');
    expect(scaleQuantity('⅞ TL', 8, 'de'), '7 TL');
    expect(scaleQuantity('⅒ l', 5, 'de'), '0,5 l');
    expect(scaleQuantity('½', 0.5, 'de'), '0,25');
    // A long row of digits before it does not break the reckoning.
    expect(scaleQuantity('${'9' * 25}½ g', 2, 'de'), isNot(contains('½')));
  });

  test('a fraction sign anywhere else stays where it is', () {
    expect(scaleQuantity('2 Dosen à ½ l', 2, 'de'), '4 Dosen à ½ l');
    expect(scaleQuantity('ca. ½ l', 2, 'de'), 'ca. ½ l');
    // Not one of the eighteen signs the web app reckons with.
    expect(scaleQuantity('↉ l', 2, 'de'), '↉ l');
    expect(scaleQuantity('⅟2 l', 2, 'de'), '⅟2 l');
    // A grouped number is not guessed at, with or without a sign after it.
    expect(scaleQuantity('1.000½ g', 2, 'de'), '1.000½ g');
  });

  test('the factor of the servings', () {
    expect(servingsFactor(4, 6), 1.5);
    expect(servingsFactor(null, 2.5), 2.5);
    expect(servingsFactor(4, 0), 1);
    expect(scaleQuantity(null, 2, 'de'), isNull);
    expect(scaleQuantity('250 g', 1, 'de'), '250 g');
  });
}
