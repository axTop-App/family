import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/notes/note_markdown.dart';

/// The text of a note read as the web app shows it (`renderMarkdownLight`
/// and `inlineMarkdown` in `public/utils/html.js`).
void main() {
  /// Kind, line and text of each piece.
  List<(NoteBlockKind, int, String)> read(String content) => [
    for (final block in noteBlocks(content))
      (block.kind, block.line, block.text),
  ];

  group('the pieces of a note', () {
    test('headings have one to three signs, room after them and may end '
        'with signs', () {
      final blocks = noteBlocks(
        '# Eins\n## Zwei ##\n   ### Drei   \n#### Vier\n#Fünf\n    # Sechs',
      );

      expect(
        [for (final b in blocks) (b.kind, b.level, b.text)],
        [
          (NoteBlockKind.heading, 1, 'Eins'),
          (NoteBlockKind.heading, 2, 'Zwei'),
          (NoteBlockKind.heading, 3, 'Drei'),
          (NoteBlockKind.paragraph, 0, '#### Vier\n#Fünf\n    # Sechs'),
        ],
      );
    });

    test('lines of text that follow each other are one paragraph, a blank '
        'line parts them', () {
      expect(read('Eins\nZwei\n\n \nDrei'), [
        (NoteBlockKind.paragraph, 0, 'Eins\nZwei'),
        (NoteBlockKind.paragraph, 4, 'Drei'),
      ]);
    });

    test('a line across is three or more of the same sign', () {
      expect(
        [for (final b in noteBlocks('---\n*****\n ___ \n--\n- - -')) b.kind],
        [
          NoteBlockKind.rule,
          NoteBlockKind.rule,
          NoteBlockKind.rule,
          NoteBlockKind.paragraph,
          NoteBlockKind.bullet,
        ],
      );
    });

    test('a quote is a line that begins with the sign, with or without '
        'room after it', () {
      expect(read('> Nicht vergessen\n>ohne Abstand\n>'), [
        (NoteBlockKind.quote, 0, 'Nicht vergessen'),
        (NoteBlockKind.quote, 1, 'ohne Abstand'),
        (NoteBlockKind.quote, 2, ''),
      ]);
    });

    test('entries of a list begin with one of three signs', () {
      expect(read('- Milch\n* Brot\n   + Käse\n-ohne Abstand'), [
        (NoteBlockKind.bullet, 0, 'Milch'),
        (NoteBlockKind.bullet, 1, 'Brot'),
        (NoteBlockKind.bullet, 2, 'Käse'),
        (NoteBlockKind.paragraph, 3, '-ohne Abstand'),
      ]);
    });

    test('numbered entries count from 1 as long as they follow each '
        'other', () {
      final blocks = noteBlocks(
        '1. Erstens\n5. Zweitens\n7) Drittens\n\n3. Neu\nText\n9. Wieder\n'
        '- Punkt\n2. Und wieder',
      );

      expect(
        [
          for (final b in blocks)
            if (b.kind == NoteBlockKind.numbered) (b.number, b.text),
        ],
        [
          (1, 'Erstens'),
          (2, 'Zweitens'),
          (3, 'Drittens'),
          (1, 'Neu'),
          (1, 'Wieder'),
          (1, 'Und wieder'),
        ],
      );
    });

    test('an entry of a checklist knows its line, how it is written and '
        'whether it is ticked', () {
      final blocks = noteBlocks(
        'Für den Urlaub:\r\n- [ ] Pässe\n   * [x] Sonnencreme\r+ [X]  Kabel\n'
        '- [ ]\n',
      );

      expect(
        [for (final b in blocks) (b.kind, b.line, b.checked, b.text)],
        [
          (NoteBlockKind.paragraph, 0, null, 'Für den Urlaub:'),
          (NoteBlockKind.check, 1, false, 'Pässe'),
          (NoteBlockKind.check, 2, true, 'Sonnencreme'),
          (NoteBlockKind.check, 3, true, 'Kabel'),
          (NoteBlockKind.bullet, 4, null, '[ ]'),
        ],
      );
      expect(blocks[2].raw, '   * [x] Sonnencreme');
    });

    test('an entry set further in belongs to a list inside the one above, '
        'four deep at most, and each list counts for itself', () {
      final blocks = noteBlocks(
        '1. Eins\n  1. Innen\n\t- Tief\n      - [ ] Haken\n          - Mehr\n'
        '  1. Wieder\n2. Zwei\n\n  - Neu',
      );

      expect(
        [for (final b in blocks) (b.kind, b.depth, b.number, b.text)],
        [
          (NoteBlockKind.numbered, 0, 1, 'Eins'),
          (NoteBlockKind.numbered, 1, 1, 'Innen'),
          (NoteBlockKind.bullet, 2, 0, 'Tief'),
          (NoteBlockKind.check, 3, 0, 'Haken'),
          (NoteBlockKind.bullet, 3, 0, 'Mehr'),
          (NoteBlockKind.numbered, 1, 2, 'Wieder'),
          (NoteBlockKind.numbered, 0, 2, 'Zwei'),
          (NoteBlockKind.bullet, 0, 0, 'Neu'),
        ],
      );
    });

    test('what stands between two fences is one piece, as it is written', () {
      final blocks = noteBlocks(
        'Vor\n  ```dart\n  # **kein** Kopf\n\n    - [ ] x\n```\nNach',
      );

      expect(
        [for (final b in blocks) (b.kind, b.line, b.text)],
        [
          (NoteBlockKind.paragraph, 0, 'Vor'),
          (NoteBlockKind.code, 1, '# **kein** Kopf\n\n  - [ ] x'),
          (NoteBlockKind.paragraph, 6, 'Nach'),
        ],
      );
      expect(blocks[1].plain, blocks[1].text);
      expect(blocks[1].spans, [NoteSpan(blocks[1].text, code: true)]);
    });

    test('an underlining runs on over lines and pieces until it ends', () {
      final blocks = noteBlocks('<u>eins\nzwei\n\n- drei</u> vier\n- fünf');

      expect(blocks[0].spans, const [
        NoteSpan('eins', underline: true),
        NoteSpan('\n'),
        NoteSpan('zwei', underline: true),
      ]);
      expect(blocks[1].spans, const [
        NoteSpan('drei', underline: true),
        NoteSpan(' vier'),
      ]);
      expect(blocks[2].spans, const [NoteSpan('fünf')]);
    });

    test('a heading, a quote or a list ends the paragraph before it', () {
      expect(read('Text\n# Kopf\nmehr\n> Zitat\nnoch\n- Punkt\nEnde'), [
        (NoteBlockKind.paragraph, 0, 'Text'),
        (NoteBlockKind.heading, 1, 'Kopf'),
        (NoteBlockKind.paragraph, 2, 'mehr'),
        (NoteBlockKind.quote, 3, 'Zitat'),
        (NoteBlockKind.paragraph, 4, 'noch'),
        (NoteBlockKind.bullet, 5, 'Punkt'),
        (NoteBlockKind.paragraph, 6, 'Ende'),
      ]);
    });

    test('an empty note has no pieces', () {
      expect(noteBlocks(''), isEmpty);
      expect(noteBlocks('\n \n'), isEmpty);
    });

    test('a piece gives its text without the marks and with them', () {
      final block = noteBlocks('**Eins** und\n*zwei*').single;

      expect(block.plain, 'Eins und\nzwei');
      expect(block.spans, const [
        NoteSpan('Eins', bold: true),
        NoteSpan(' und'),
        NoteSpan('\n'),
        NoteSpan('zwei', italic: true),
      ]);
    });
  });

  group('the marks inside a line', () {
    test('text without marks is one stretch', () {
      expect(noteSpans('Nur Text'), const [NoteSpan('Nur Text')]);
      expect(noteSpans(''), isEmpty);
    });

    test('bold, italic, struck and underlined', () {
      expect(noteSpans('**fett** *kursiv* ~~weg~~ <u>unten</u>'), const [
        NoteSpan('fett', bold: true),
        NoteSpan(' '),
        NoteSpan('kursiv', italic: true),
        NoteSpan(' '),
        NoteSpan('weg', strike: true),
        NoteSpan(' '),
        NoteSpan('unten', underline: true),
      ]);
    });

    test('marks inside each other add up', () {
      expect(noteSpans('**fett und *kursiv***'), const [
        NoteSpan('fett und ', bold: true),
        NoteSpan('kursiv', bold: true, italic: true),
      ]);
      expect(noteSpans('~~<u>beides</u>~~'), const [
        NoteSpan('beides', strike: true, underline: true),
      ]);
    });

    test('what is written between backticks stays as it is', () {
      expect(noteSpans('Tippe `**kein** Fett` ein'), const [
        NoteSpan('Tippe '),
        NoteSpan('**kein** Fett', code: true),
        NoteSpan(' ein'),
      ]);
      expect(
        noteSpans('`[x](https://a.example)` und `[a](https://b.example)`'),
        const [
          NoteSpan('[x](https://a.example)', code: true),
          NoteSpan(' und '),
          NoteSpan('[a](https://b.example)', code: true),
        ],
      );
    });

    test('only an underlining also begins and ends inside code', () {
      expect(noteSpans('`a <u>b` c</u> d'), const [
        NoteSpan('a ', code: true),
        NoteSpan('b', code: true, underline: true),
        NoteSpan(' c', underline: true),
        NoteSpan(' d'),
      ]);
    });

    test('code inside bold is both', () {
      expect(noteSpans('**Befehl `ls`**'), const [
        NoteSpan('Befehl ', bold: true),
        NoteSpan('ls', bold: true, code: true),
      ]);
    });

    test('a link leads to a web or a mail address', () {
      expect(
        noteSpans(
          'Siehe [Rezept](https://example.org/r?a=1&b=2), '
          '[alt](HTTP://example.org) oder [Mail](mailto:a@example.org).',
        ),
        [
          const NoteSpan('Siehe '),
          NoteSpan('Rezept', link: Uri.parse('https://example.org/r?a=1&b=2')),
          const NoteSpan(', '),
          NoteSpan('alt', link: Uri.parse('HTTP://example.org')),
          const NoteSpan(' oder '),
          NoteSpan('Mail', link: Uri.parse('mailto:a@example.org')),
          const NoteSpan('.'),
        ],
      );
    });

    test('any other address stays as it is written', () {
      for (final written in const [
        '[Klick](javascript:alert(1))',
        '[Datei](file:///etc/passwd)',
        '[Daten](data:text/html,x)',
        '[Seite](example.org)',
        '[App](intent://x#Intent;end)',
        '[leer]()',
        '[Lücke](https://example.org/a b)',
      ]) {
        final spans = noteSpans(written);
        expect(spans.map((s) => s.text).join(), written, reason: written);
        expect(spans.every((s) => s.link == null), isTrue, reason: written);
      }
    });

    test('the text of a link carries its own marks', () {
      final link = Uri.parse('https://example.org');
      expect(noteSpans('[**Wichtig** hier](https://example.org) danach'), [
        NoteSpan('Wichtig', bold: true, link: link),
        NoteSpan(' hier', link: link),
        const NoteSpan(' danach'),
      ]);
    });

    test('marks in an address do not mark anything', () {
      expect(noteSpans('[a](https://example.org/*x*) *b*'), [
        NoteSpan('a', link: Uri.parse('https://example.org/*x*')),
        const NoteSpan(' '),
        const NoteSpan('b', italic: true),
      ]);
    });

    test('a mark that is not closed stays a sign', () {
      expect(noteSpans('2 * 3 = 6'), const [NoteSpan('2 * 3 = 6')]);
      expect(noteSpans('**offen'), const [NoteSpan('**offen')]);
      expect(noteSpans('`offen'), const [NoteSpan('`offen')]);
      expect(noteSpans('~~offen'), const [NoteSpan('~~offen')]);
    });

    test('underlining that is not closed runs to the end of the line, one '
        'that was never opened changes nothing', () {
      expect(noteSpans('vor <u>ab hier'), const [
        NoteSpan('vor '),
        NoteSpan('ab hier', underline: true),
      ]);
      expect(noteSpans('nichts</u> offen'), const [
        NoteSpan('nichts'),
        NoteSpan(' offen'),
      ]);
    });

    test('signs of the plane the marks are kept in cannot stand for a '
        'mark', () {
      final spans = noteSpans('a\u{100002}b\u{100100}c **d**');

      expect(spans, const [
        NoteSpan('a\u{FFFD}b\u{FFFD}c '),
        NoteSpan('d', bold: true),
      ]);
    });

    test('other signs outside the first plane stay', () {
      expect(noteSpans('🌙 **Nacht** 🎉'), const [
        NoteSpan('🌙 '),
        NoteSpan('Nacht', bold: true),
        NoteSpan(' 🎉'),
      ]);
    });

    test('the plain text leaves the marks out', () {
      expect(
        notePlain(
          '**Milch** *kaufen*, ~~nicht~~ <u>heute</u>: `1 l` '
          '[Laden](https://example.org)',
        ),
        'Milch kaufen, nicht heute: 1 l Laden',
      );
      expect(notePlain('[Klick](javascript:x)'), '[Klick](javascript:x)');
    });
  });
}
