import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/notes/note_markdown.dart';

/// Texts the web app drew (`renderMarkdownLight`, v2.104.0), read back from
/// what it drew: the app reads the same pieces out of them.
void main() {
  final file = Platform.environment['NOTE_CASES'] ?? 'test/fixtures/notes.json';
  final cases = jsonDecode(File(file).readAsStringSync()) as List;

  List<Object?> read(String text) => [
    for (final block in noteBlocks(text))
      [
        block.kind.name,
        switch (block.kind) {
          NoteBlockKind.heading => block.level,
          NoteBlockKind.numbered => block.number,
          NoteBlockKind.check => block.checked! ? 1 : 0,
          _ => 0,
        },
        block.depth,
        _runs(block),
      ],
  ];

  test('the pieces are those the web app draws', () {
    expect(cases, isNotEmpty);
    for (final case_ in cases.cast<Map<String, dynamic>>()) {
      final text = case_['text'] as String;
      expect(
        jsonEncode(read(text)),
        jsonEncode(case_['out']),
        reason: jsonEncode(text),
      );
    }
  });
}

/// Each stretch with what marks it, neighbours marked alike put together.
List<Object?> _runs(NoteBlock block) {
  final runs = <List<String>>[];
  for (final span in block.spans) {
    if (span.text.isEmpty) continue;
    final marks = [
      if (span.underline) 'u',
      if (span.bold) 'b',
      if (span.italic) 'i',
      if (span.strike) 's',
      if (span.code) 'c',
      if (span.link != null) 'a',
    ].join();
    if (runs.isNotEmpty && runs.last[1] == marks) {
      runs.last[0] += span.text;
    } else {
      runs.add([span.text, marks]);
    }
  }
  return runs;
}
