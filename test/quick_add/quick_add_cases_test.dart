import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/quick_add/quick_add.dart';

/// Texts with what the web app reads out of them (v2.104.0): the same words
/// have to mean the same in both. `QUICK_ADD_CASES` names another file.
final _path =
    Platform.environment['QUICK_ADD_CASES'] ?? 'test/fixtures/quick_add.json';

void main() {
  final cases =
      jsonDecode(File(_path).readAsStringSync()) as Map<String, dynamic>;
  List<Map<String, dynamic>> of(String kind) =>
      (cases[kind] as List).cast<Map<String, dynamic>>();

  test('a day and a time out of a title, as the web app reads it', () {
    final wrong = <String>[];
    for (final one in of('dateTime')) {
      final found = parseQuickDateTime(
        one['text'] as String,
        locale: one['locale'] as String,
        today: DateTime.parse(one['today'] as String),
        dayFirst: one['dayFirst'] as bool,
      );
      final out = found == null ? null : [found.title, found.date, found.time];
      if ('$out' != '${one['out']}') {
        wrong.add('${one['text']} (${one['today']}): $out, not ${one['out']}');
      }
    }
    expect(wrong, isEmpty);
  });

  test('an amount out of what is typed for the list', () {
    final units = (cases['units'] as List).cast<String>().toSet();
    final wrong = <String>[];
    for (final one in of('shopping')) {
      final found = parseQuickShopping(
        one['text'] as String,
        isUnit: units.contains,
      );
      final out = found == null ? null : [found.name, found.quantity];
      if ('$out' != '${one['out']}') {
        wrong.add('${one['text']}: $out, not ${one['out']}');
      }
    }
    expect(wrong, isEmpty);
  });
}
