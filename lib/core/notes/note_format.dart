/// What the bar above the text of a note inserts: the marks of the
/// Markdown the app shows, by the rules of the web app (`applyFormat` in
/// its `public/utils/markdown-toolbar.js`), so that both write the same.
library;

/// The buttons of the bar, in the order they stand.
enum NoteFormat {
  bold,
  italic,
  underline,
  strikethrough,
  heading,
  list,
  orderedList,
  checklist,
  link,
  code,
  quote,
  divider,
}

/// The words that stand in for text nobody marked. They end up in the
/// note, so they come in the language of the app.
class NoteFormatWords {
  const NoteFormatWords({
    required this.text,
    required this.code,
    required this.linkText,
    required this.url,
  });

  final String text;
  final String code;
  final String linkText;
  final String url;
}

/// A text after a button was used, and what is marked in it: from [start]
/// up to [end], the cursor alone where both are the same.
class NoteEdit {
  const NoteEdit(this.text, this.start, this.end);

  final String text;
  final int start;
  final int end;

  @override
  bool operator ==(Object other) =>
      other is NoteEdit &&
      other.text == text &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(text, start, end);

  @override
  String toString() =>
      'NoteEdit(${text.replaceAll('\n', r'\n')}, $start, $end)';
}

final _headingMarks = RegExp(r'^(#{1,3})\s');
final _number = RegExp(r'^\d+\.\s');

/// Puts the marks of [format] into [text], around what is marked from
/// [start] to [end] or at the cursor. Places count as the text field does
/// (UTF-16 units). A selection the field does not have (a negative place:
/// it never had the focus) is the end of the text.
NoteEdit formatNoteText(
  String text,
  int start,
  int end,
  NoteFormat format,
  NoteFormatWords words,
) {
  if (start < 0 || end < 0) start = end = text.length;
  start = start.clamp(0, text.length);
  end = end.clamp(0, text.length);
  if (end < start) (start, end) = (end, start);
  final marked = text.substring(start, end);

  // [put] instead of what is marked, the cursor behind it.
  NoteEdit replace(String put, {int? from, int? to}) {
    final a = from ?? start;
    final b = to ?? end;
    return NoteEdit(
      text.replaceRange(a, b, put),
      a + put.length,
      a + put.length,
    );
  }

  // [before] and [after] around what is marked, or around [word]; what
  // stands between them is marked afterwards.
  NoteEdit wrap(String before, String after, String word) {
    final inner = marked.isEmpty ? word : marked;
    return NoteEdit(
      text.replaceRange(start, end, '$before$inner$after'),
      start + before.length,
      start + before.length + inner.length,
    );
  }

  // Where the line of the cursor begins.
  int lineHead() => start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;

  // [mark] at the cursor; in a line that already says something the entry
  // begins on a new one.
  NoteEdit prefixLine(String mark) {
    final empty = text.substring(lineHead(), start).trim().isEmpty;
    return replace(empty ? mark : '\n$mark', from: start, to: start);
  }

  // [mark] before every marked line that does not carry it yet.
  NoteEdit prefixLines(String mark) => replace(
    [
      for (final line in marked.split('\n'))
        line.startsWith(mark) ? line : '$mark$line',
    ].join('\n'),
  );

  switch (format) {
    case NoteFormat.bold:
      return wrap('**', '**', words.text);
    case NoteFormat.italic:
      return wrap('*', '*', words.text);
    case NoteFormat.underline:
      return wrap('<u>', '</u>', words.text);
    case NoteFormat.strikethrough:
      return wrap('~~', '~~', words.text);
    case NoteFormat.code:
      return wrap('`', '`', words.code);
    case NoteFormat.link:
      // Marked is what still has to be filled in: the address behind a
      // marked text, the text of a new link.
      if (marked.isNotEmpty) {
        final at = start + marked.length + 3;
        return NoteEdit(
          text.replaceRange(start, end, '[$marked](${words.url})'),
          at,
          at + words.url.length,
        );
      }
      return NoteEdit(
        text.replaceRange(start, end, '[${words.linkText}](${words.url})'),
        start + 1,
        start + 1 + words.linkText.length,
      );
    case NoteFormat.heading:
      // One level down with every tap, after the third back to none.
      final head = lineHead();
      final next = text.indexOf('\n', start);
      final stop = next == -1 ? text.length : next;
      final line = text.substring(head, stop);
      final marks = _headingMarks.firstMatch(line);
      final String put;
      if (marks == null) {
        put = '## $line';
      } else if (marks.group(1)!.length < 3) {
        put = '#$line';
      } else {
        put = line.replaceFirst(_headingMarks, '');
      }
      return replace(put, from: head, to: stop);
    case NoteFormat.list:
      return marked.isEmpty ? prefixLine('- ') : prefixLines('- ');
    case NoteFormat.orderedList:
      if (marked.isEmpty) return prefixLine('1. ');
      // Counted anew: a line that carries a number would read "1. 3. …".
      return replace(
        [
          for (final (index, line) in marked.split('\n').indexed)
            '${index + 1}. ${line.replaceFirst(_number, '')}',
        ].join('\n'),
      );
    case NoteFormat.checklist:
      return marked.isEmpty ? prefixLine('- [ ] ') : prefixLines('- [ ] ');
    case NoteFormat.quote:
      return marked.isEmpty ? prefixLine('> ') : prefixLines('> ');
    case NoteFormat.divider:
      return replace('\n\n---\n\n');
  }
}
