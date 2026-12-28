import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/notes/note_format.dart';

/// What every button of the bar puts into the text of a note, and what is
/// marked afterwards: the rules of the web app.
void main() {
  const words = NoteFormatWords(
    text: 'Text',
    code: 'Code',
    linkText: 'Linktext',
    url: 'url',
  );

  /// Uses [format] on [text], in which `|` stands for the cursor or, twice,
  /// around what is marked; answers the result written the same way.
  String use(NoteFormat format, String text) {
    final first = text.indexOf('|');
    final second = text.indexOf('|', first + 1);
    final plain = text.replaceAll('|', '');
    final start = first;
    final end = second == -1 ? first : second - 1;
    final edit = formatNoteText(plain, start, end, format, words);
    final withEnd = edit.text.replaceRange(edit.end, edit.end, '|');
    return edit.start == edit.end
        ? withEnd
        : withEnd.replaceRange(edit.start, edit.start, '|');
  }

  group('marks around text', () {
    test('stand around what is marked, which stays marked', () {
      expect(
        use(NoteFormat.bold, 'sehr |wichtig| heute'),
        'sehr **|wichtig|** heute',
      );
      expect(use(NoteFormat.italic, '|nicht|'), '*|nicht|*');
      expect(use(NoteFormat.underline, 'a |b| c'), 'a <u>|b|</u> c');
      expect(use(NoteFormat.strikethrough, '|alt|'), '~~|alt|~~');
      expect(use(NoteFormat.code, 'ruf |ls -l| auf'), 'ruf `|ls -l|` auf');
    });

    test('stand around a word to type over where nothing is marked', () {
      expect(use(NoteFormat.bold, 'ab|cd'), 'ab**|Text|**cd');
      expect(use(NoteFormat.italic, '|'), '*|Text|*');
      expect(use(NoteFormat.underline, 'a|'), 'a<u>|Text|</u>');
      expect(use(NoteFormat.strikethrough, '|a'), '~~|Text|~~a');
      expect(use(NoteFormat.code, 'x |'), 'x `|Code|`');
    });

    test('count places like the text field, also behind signs of two '
        'units', () {
      expect(use(NoteFormat.bold, '😀 |ja|'), '😀 **|ja|**');
    });
  });

  group('a link', () {
    test('takes what is marked as its text and marks the address', () {
      expect(
        use(NoteFormat.link, 'das |Rezept| hier'),
        'das [Rezept](|url|) hier',
      );
    });

    test('without a marked text marks the text to type', () {
      expect(use(NoteFormat.link, 'siehe |'), 'siehe [|Linktext|](url)');
    });
  });

  group('a heading', () {
    test('goes one level down with every use and then back to none', () {
      expect(use(NoteFormat.heading, 'Ein|kauf'), '## Einkauf|');
      expect(use(NoteFormat.heading, '## Ein|kauf'), '### Einkauf|');
      expect(use(NoteFormat.heading, '### Ein|kauf'), 'Einkauf|');
      expect(use(NoteFormat.heading, '# Ein|kauf'), '## Einkauf|');
    });

    test('marks the line of the cursor only', () {
      expect(
        use(NoteFormat.heading, 'oben\nmit|te\nunten'),
        'oben\n## mitte|\nunten',
      );
      expect(use(NoteFormat.heading, 'oben\n|'), 'oben\n## |');
      expect(use(NoteFormat.heading, '|\nunten'), '## |\nunten');
    });

    test('leaves four marks and marks without a gap as text', () {
      expect(use(NoteFormat.heading, '####| viel'), '## #### viel|');
      expect(use(NoteFormat.heading, '#eng|'), '## #eng|');
    });
  });

  group('an entry of a list', () {
    test('begins at the cursor in an empty line', () {
      expect(use(NoteFormat.list, '|'), '- |');
      expect(use(NoteFormat.list, 'oben\n|'), 'oben\n- |');
      expect(use(NoteFormat.list, 'oben\n  |'), 'oben\n  - |');
      expect(
        use(NoteFormat.checklist, 'oben\n|\nunten'),
        'oben\n- [ ] |\nunten',
      );
      expect(use(NoteFormat.orderedList, '|'), '1. |');
      expect(use(NoteFormat.quote, '|'), '> |');
    });

    test('begins on a new line behind text', () {
      expect(use(NoteFormat.list, 'Einkauf|'), 'Einkauf\n- |');
      expect(use(NoteFormat.checklist, 'Ein|kauf'), 'Ein\n- [ ] |kauf');
      expect(use(NoteFormat.orderedList, 'a\nb|'), 'a\nb\n1. |');
      expect(use(NoteFormat.quote, 'sagt:|'), 'sagt:\n> |');
    });

    test('stands before every marked line that does not carry it yet', () {
      expect(
        use(NoteFormat.list, '|Milch\n- Brot\nEier|'),
        '- Milch\n- Brot\n- Eier|',
      );
      expect(
        use(NoteFormat.checklist, 'x\n|Milch\n- [ ] Brot|\ny'),
        'x\n- [ ] Milch\n- [ ] Brot|\ny',
      );
      expect(use(NoteFormat.quote, '|eins\n> zwei|'), '> eins\n> zwei|');
    });

    test('numbered lines are counted anew', () {
      expect(
        use(NoteFormat.orderedList, '|Milch\n5. Brot\nEier|'),
        '1. Milch\n2. Brot\n3. Eier|',
      );
    });
  });

  test('a line across stands alone between two empty lines, instead of what '
      'is marked', () {
    expect(use(NoteFormat.divider, 'oben|'), 'oben\n\n---\n\n|');
    expect(use(NoteFormat.divider, 'a |weg| b'), 'a \n\n---\n\n| b');
  });

  group('the selection', () {
    test('a field that never had the focus counts as the end of the '
        'text', () {
      expect(
        formatNoteText('Einkauf', -1, -1, NoteFormat.list, words),
        const NoteEdit('Einkauf\n- ', 10, 10),
      );
      expect(
        formatNoteText('', -1, -1, NoteFormat.bold, words),
        const NoteEdit('**Text**', 2, 6),
      );
    });

    test('one drawn backwards is taken in order, one past the end is cut '
        'off', () {
      expect(
        formatNoteText('sehr wichtig', 12, 5, NoteFormat.bold, words),
        const NoteEdit('sehr **wichtig**', 7, 14),
      );
      expect(
        formatNoteText('ab', 1, 99, NoteFormat.code, words),
        const NoteEdit('a`b`', 2, 3),
      );
    });
  });
}
