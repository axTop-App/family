import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/budget/bank_csv.dart';

/// Files with what the web app makes of them (v2.104.0): what the app sends
/// has to be the same to the letter, or the server takes a row it has for a
/// new one. `BANK_CSV_CASES` names another file of cases.
final _path =
    Platform.environment['BANK_CSV_CASES'] ?? 'test/fixtures/bank_csv.json';

Object? _plain(Object? value) => jsonDecode(jsonEncode(value));

Map<String, Object?> _table(BankTable t) => {
  'delimiter': t.delimiter,
  'header': t.header,
  'rowWidth': t.rowWidth,
  for (final (name, records) in [
    ('records', t.records),
    ('passedOver', t.passedOver),
  ])
    name: [
      for (final r in records) {'line': r.line, 'cells': r.cells},
    ],
};

String? _category(String value, int cents) =>
    switch (value.trim().toLowerCase()) {
      'food' || 'essen' => 'food',
      'gifts' => cents > 0 ? 'gifts_in' : 'gifts_out',
      'groceries' => 'x',
      _ => null,
    };

Map<String, Object?> _shown(BankTable table, BankMapping m, String currency) {
  final missing = bankMissing(m);
  return {
    'mapping': m.toJson(),
    'missing': [for (final field in missing) field.name],
    if (missing.isEmpty)
      ...() {
        final (:rows, :failed) = mapBankRows(table, m, _category, currency);
        return {
          'rows': [for (final row in rows) row.toJson()],
          'failed': [
            for (final (:line, :problem, :title) in failed)
              {'line': line, 'problem': problem.name, 'title': title},
          ],
        };
      }(),
  };
}

Map<String, Object?>? _file(BankFile? file) => file == null
    ? null
    : {
        'table': _table(file.table),
        'mapping': file.mapping.toJson(),
        'recognised': file.recognised,
      };

BankMapping _step(BankTable table, BankMapping m, Map<String, dynamic> step) {
  final value = step['value'];
  return switch ((step['op'], step['field'])) {
    ('column', final String role) => assignBankColumn(
      table,
      m,
      BankColumn.values.byName(role),
      value as int?,
    ),
    ('identity', _) => m.copyWith(identity: (value as List).cast()),
    (_, 'dateFormat') => chooseBankDateFormat(table, m, value as String),
    (_, 'decimal') => chooseBankDecimal(table, m, value as String),
    (_, final field) => chooseBankSign(
      table,
      m,
      int.tryParse(value as String),
      debit: field == 'debitSign',
    ),
  };
}

void main() {
  final cases = (jsonDecode(File(_path).readAsStringSync()) as List)
      .cast<Map<String, dynamic>>();

  test('every file is read as the web app reads it', () {
    expect(cases, isNotEmpty);
    for (final (i, c) in cases.indexed) {
      void same(String what, Object? found, Object? wanted) =>
          expect(_plain(found), wanted, reason: 'case $i, $what\n${c['text']}');
      final text = c['text'] as String;
      final currency = c['currency'] as String;
      final table = readBankTable(text);
      same('table', _table(table), c['table']);
      same('header key', bankHeaderKey(table.header), c['key']);
      var mapping = guessBankMapping(table);
      same('guess', _shown(table, mapping, currency), c['own']);
      for (final (k, step)
          in (c['steps'] as List).cast<Map<String, dynamic>>().indexed) {
        mapping = _step(table, mapping, step);
        same('step $k', _shown(table, mapping, currency), {
          for (final name in ['mapping', 'missing', 'rows', 'failed'])
            if (step.containsKey(name)) name: step[name],
        });
      }
      final saved = [
        for (final s in (c['saved'] as List).cast<Map<String, dynamic>>())
          (headerKey: s['header_key'] as String, mapping: s['mapping']),
      ];
      same(
        'by separator',
        _file(readBankFile(text, saved, c['delim'] as String)),
        c['by'],
      );
      if (table.header.isEmpty) continue;
      final other = c['other'] as String;
      same('again', _file(readBankFile(text, saved)), c['again']);
      same('another file', _file(readBankFile(other, saved)), c['foreign']);
      final loaded = loadBankMapping(
        bankMappingFile(table.header, mapping),
        other,
        readBankTable(other),
      );
      same('mapping file', switch (loaded.problem) {
        BankMappingProblem.invalid => 'invalid',
        BankMappingProblem.otherFormat => 'other-format',
        null => {
          'table': _table(loaded.file!.table),
          'mapping': loaded.file!.mapping.toJson(),
        },
      }, c['loaded']);
    }
  });
}
