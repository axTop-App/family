/// The text of a note read as the web app shows it: line by line into
/// headings, lists, quotes and paragraphs, and inside a line into what is
/// bold, a link and so on. The rules are those of `renderMarkdownLight` and
/// `inlineMarkdown` of the web app (`public/utils/html.ts`).
library;

import 'notes.dart';

/// A stretch of text and what marks it.
class NoteSpan {
  const NoteSpan(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.strike = false,
    this.underline = false,
    this.code = false,
    this.link,
  });

  final String text;
  final bool bold;
  final bool italic;
  final bool strike;
  final bool underline;

  /// Written between backticks: shown as it is.
  final bool code;

  /// Where a tap leads; only web and mail addresses.
  final Uri? link;

  @override
  bool operator ==(Object other) =>
      other is NoteSpan &&
      other.text == text &&
      other.bold == bold &&
      other.italic == italic &&
      other.strike == strike &&
      other.underline == underline &&
      other.code == code &&
      other.link == link;

  @override
  int get hashCode =>
      Object.hash(text, bold, italic, strike, underline, code, link);

  @override
  String toString() => [
    'NoteSpan("$text"',
    if (bold) 'bold',
    if (italic) 'italic',
    if (strike) 'strike',
    if (underline) 'underline',
    if (code) 'code',
    if (link != null) '-> $link',
  ].join(' ');
}

enum NoteBlockKind {
  heading,
  paragraph,
  quote,

  /// A line across.
  rule,

  /// An entry of a list with dots.
  bullet,

  /// An entry of a list with numbers.
  numbered,

  /// An entry of a checklist.
  check,

  /// Lines between two fences of backticks, shown as they are.
  code,
}

/// One piece of a note: a heading, a paragraph, an entry of a list.
class NoteBlock {
  const NoteBlock({
    required this.kind,
    required this.line,
    this.raw = '',
    this.text = '',
    this.level = 0,
    this.number = 0,
    this.checked,
    this.depth = 0,
    this.underlined = false,
  });

  final NoteBlockKind kind;

  /// The number of its first line in the text, from 0, as the server
  /// counts.
  final int line;

  /// That line as it is written.
  final String raw;

  /// What it says, still with the marks inside a line. The lines of a
  /// paragraph are joined by a line break.
  final String text;

  /// 1 to 3 for a heading.
  final int level;

  /// The place in its list for a numbered entry, from 1.
  final int number;

  /// Whether an entry of a checklist is ticked; `null` for everything else.
  final bool? checked;

  /// How many lists an entry stands inside of: 0 for the outermost, 3 at
  /// most.
  final int depth;

  /// An underlining begun further up still runs where [text] begins.
  final bool underlined;

  /// [text] with what marks each stretch. Only an underlining reaches over
  /// the end of a line.
  List<NoteSpan> get spans {
    if (kind == NoteBlockKind.code) return [NoteSpan(text, code: true)];
    final spans = <NoteSpan>[];
    var open = underlined;
    for (final (index, line) in text.split('\n').indexed) {
      if (index > 0) spans.add(const NoteSpan('\n'));
      spans.addAll(noteSpans(line, underlined: open));
      open = _underlinedAfter(line, open);
    }
    return spans;
  }

  /// [text] without the marks.
  String get plain => kind == NoteBlockKind.code
      ? text
      : text.split('\n').map(notePlain).join('\n');
}

final _rule = RegExp(r'^ {0,3}(-{3,}|\*{3,}|_{3,})\s*$');
final _heading = RegExp(r'^ {0,3}(#{1,3})\s+(.+?)\s*#*\s*$');
final _quote = RegExp(r'^ {0,3}>\s?(.*)$');
final _bullet = RegExp(r'^[ \t]*[-*+]\s+(.*)$');
final _numbered = RegExp(r'^[ \t]*\d+[.)]\s+(.*)$');
final _fence = RegExp(r'^([ \t]*)(`{3,})[^`]*$');
final _fenceOnly = RegExp(r'^`+$');

/// The deepest list; an entry set further in stays on it.
const _maxLists = 4;

/// A list whose entries still follow each other.
class _OpenList {
  _OpenList(this.kind, this.column);

  final NoteBlockKind kind;

  /// How far in its entries stand.
  int column;

  /// How many entries it has.
  int entries = 0;
}

/// How far in [line] stands: a tab reaches the next multiple of four.
int _indent(String line) {
  var column = 0;
  for (final unit in line.codeUnits) {
    if (unit == 0x20) {
      column++;
    } else if (unit == 0x09) {
      column += 4 - column % 4;
    } else {
      break;
    }
  }
  return column;
}

/// Whether [line] closes a fence of [length] backticks.
bool _closesFence(String line, int length) {
  final signs = line.trim();
  return signs.length >= length && _fenceOnly.hasMatch(signs);
}

/// [line] without up to [most] signs of the room in front of it.
String _withoutIndent(String line, int most) {
  var at = 0;
  while (at < most && at < line.length && ' \t'.contains(line[at])) {
    at++;
  }
  return line.substring(at);
}

/// Whether an underlining runs on behind [text].
bool _underlinedAfter(String text, bool before) {
  final on = text.lastIndexOf('<u>');
  final off = text.lastIndexOf('</u>');
  return on == off ? before : on > off;
}

/// The pieces of [content] in their order. A blank line only parts; lines
/// of text that follow each other are one paragraph; an entry set two
/// columns further in than the one above belongs to a list inside it; each
/// list with numbers counts from 1; what stands between two fences is one
/// piece.
List<NoteBlock> noteBlocks(String content) {
  final blocks = <NoteBlock>[];
  final paragraph = <String>[];
  var paragraphLine = 0;
  var paragraphUnderlined = false;
  // The lists still open, the outermost first.
  final lists = <_OpenList>[];
  var underlined = false;

  void endParagraph() {
    if (paragraph.isEmpty) return;
    blocks.add(
      NoteBlock(
        kind: NoteBlockKind.paragraph,
        line: paragraphLine,
        raw: paragraph.first,
        text: paragraph.join('\n'),
        underlined: paragraphUnderlined,
      ),
    );
    paragraph.clear();
  }

  /// What a line says, with the underlining that runs into it.
  (String, bool) said(String text) {
    final before = underlined;
    underlined = _underlinedAfter(text, before);
    return (text, before);
  }

  /// The list an entry of this kind, set in like [raw], belongs to. A single
  /// stray space does not make a new one.
  _OpenList listOf(NoteBlockKind kind, String raw) {
    endParagraph();
    var column = _indent(raw);
    while (lists.length > 1 && column < lists[lists.length - 2].column + 2) {
      lists.removeLast();
    }
    if (lists.isNotEmpty) {
      final last = lists.last;
      if (column < last.column + 2 || lists.length == _maxLists) {
        if (column > last.column) column = last.column;
        last.column = column;
        if (last.kind == kind) return last;
        lists.removeLast();
      }
    }
    final list = _OpenList(kind, column);
    lists.add(list);
    return list;
  }

  void entry(
    NoteBlockKind kind,
    int index,
    String raw,
    String words, {
    bool? checked,
  }) {
    final list = listOf(kind, raw);
    list.entries++;
    final (text, before) = said(words);
    blocks.add(
      NoteBlock(
        kind: kind,
        line: index,
        raw: raw,
        text: text,
        number: kind == NoteBlockKind.numbered ? list.entries : 0,
        checked: checked,
        depth: lists.length - 1,
        underlined: before,
      ),
    );
  }

  final lines = content.split(noteLineEnd);
  for (var index = 0; index < lines.length; index++) {
    final raw = lines[index];
    if (_fence.firstMatch(raw) case final match?) {
      endParagraph();
      lists.clear();
      final start = index;
      final code = <String>[];
      while (++index < lines.length &&
          !_closesFence(lines[index], match[2]!.length)) {
        code.add(_withoutIndent(lines[index], match[1]!.length));
      }
      blocks.add(
        NoteBlock(
          kind: NoteBlockKind.code,
          line: start,
          raw: raw,
          text: code.join('\n'),
        ),
      );
    } else if (_rule.hasMatch(raw)) {
      endParagraph();
      lists.clear();
      blocks.add(NoteBlock(kind: NoteBlockKind.rule, line: index, raw: raw));
    } else if (_heading.firstMatch(raw) case final match?) {
      endParagraph();
      lists.clear();
      final (text, before) = said(match[2]!);
      blocks.add(
        NoteBlock(
          kind: NoteBlockKind.heading,
          line: index,
          raw: raw,
          text: text,
          level: match[1]!.length,
          underlined: before,
        ),
      );
    } else if (_quote.firstMatch(raw) case final match?) {
      endParagraph();
      lists.clear();
      final (text, before) = said(match[1]!);
      blocks.add(
        NoteBlock(
          kind: NoteBlockKind.quote,
          line: index,
          raw: raw,
          text: text,
          underlined: before,
        ),
      );
    } else if (noteChecklistLine.firstMatch(raw) case final match?) {
      entry(
        NoteBlockKind.check,
        index,
        raw,
        match[2]!,
        checked: match[1] != ' ',
      );
    } else if (_bullet.firstMatch(raw) case final match?) {
      entry(NoteBlockKind.bullet, index, raw, match[1]!);
    } else if (_numbered.firstMatch(raw) case final match?) {
      entry(NoteBlockKind.numbered, index, raw, match[1]!);
    } else if (raw.trim().isEmpty) {
      endParagraph();
      lists.clear();
    } else {
      lists.clear();
      final (text, before) = said(raw);
      if (paragraph.isEmpty) {
        paragraphLine = index;
        paragraphUnderlined = before;
      }
      paragraph.add(text);
    }
  }
  endParagraph();
  return blocks;
}

// The marks are put into the text as signs no note is written with (the
// private plane 16), then the text is walked once. That nests as the web
// app's replacing does.
const _marks = 0x100000;
const _underlineOn = _marks;
const _underlineOff = _marks + 1;
const _boldOn = _marks + 2;
const _boldOff = _marks + 3;
const _strikeOn = _marks + 4;
const _strikeOff = _marks + 5;
const _italicOn = _marks + 6;
const _italicOff = _marks + 7;
const _linkOff = _marks + 8;

/// From here on a sign stands for something laid aside: a piece of code or
/// the address of a link.
const _held = _marks + 0x100;

final _private = RegExp('[\u{100000}-\u{10FFFF}]', unicode: true);
final _code = RegExp(r'`([^`]+?)`');
final _link = RegExp(r'\[([^\]]+?)\]\(([^)\s]+?)\)');
final _safe = RegExp(r'^(https?://|mailto:)', caseSensitive: false);
final _bold = RegExp(r'\*\*(.+?)\*\*');
final _strike = RegExp(r'~~(.+?)~~');
final _italic = RegExp(r'\*([^*]+?)\*');

String _sign(int code) => String.fromCharCode(code);

/// One line of text with what marks each stretch: `<u>…</u>`, `` `code` ``,
/// `[text](address)`, `**bold**`, `~~struck~~`, `*italic*`. What is written
/// between backticks stays as it is, only an underlining also begins and
/// ends there. A link counts only with a web or a mail address; any other
/// stays as it is written. [underlined] says that an underlining begun
/// further up still runs.
List<NoteSpan> noteSpans(String segment, {bool underlined = false}) {
  final held = <Object>[];
  String hold(Object what) {
    held.add(what);
    return _sign(_held + held.length - 1);
  }

  var text = segment.replaceAll(_private, '\u{FFFD}');
  text = text
      .replaceAll('<u>', _sign(_underlineOn))
      .replaceAll('</u>', _sign(_underlineOff));
  text = text.replaceAllMapped(_code, (match) => hold(match[1]!));
  text = text.replaceAllMapped(_link, (match) {
    final address = match[2]!;
    if (!_safe.hasMatch(address) || _private.hasMatch(address)) {
      return match[0]!;
    }
    final link = Uri.tryParse(address);
    if (link == null) return match[0]!;
    return '${hold(link)}${match[1]}${_sign(_linkOff)}';
  });
  text = text.replaceAllMapped(
    _bold,
    (match) => '${_sign(_boldOn)}${match[1]}${_sign(_boldOff)}',
  );
  text = text.replaceAllMapped(
    _strike,
    (match) => '${_sign(_strikeOn)}${match[1]}${_sign(_strikeOff)}',
  );
  text = text.replaceAllMapped(
    _italic,
    (match) => '${_sign(_italicOn)}${match[1]}${_sign(_italicOff)}',
  );

  final spans = <NoteSpan>[];
  final run = StringBuffer();
  var bold = 0, italic = 0, strike = 0;
  var underline = underlined;
  Uri? link;

  void add(String text, {bool code = false}) => spans.add(
    NoteSpan(
      text,
      bold: bold > 0,
      italic: italic > 0,
      strike: strike > 0,
      underline: underline,
      code: code,
      link: link,
    ),
  );
  void endRun() {
    if (run.isEmpty) return;
    add(run.toString());
    run.clear();
  }

  // A mark that closes what was never opened changes nothing.
  int less(int count) => count > 0 ? count - 1 : 0;

  for (final rune in text.runes) {
    if (rune < _marks) {
      run.writeCharCode(rune);
      continue;
    }
    endRun();
    switch (rune) {
      case _underlineOn:
        underline = true;
      case _underlineOff:
        underline = false;
      case _boldOn:
        bold++;
      case _boldOff:
        bold = less(bold);
      case _strikeOn:
        strike++;
      case _strikeOff:
        strike = less(strike);
      case _italicOn:
        italic++;
      case _italicOff:
        italic = less(italic);
      case _linkOff:
        link = null;
      default:
        final index = rune - _held;
        if (index < 0 || index >= held.length) break;
        switch (held[index]) {
          case final Uri address:
            link = address;
          case final String code:
            final piece = StringBuffer();
            void endPiece() {
              if (piece.isEmpty) return;
              add(piece.toString(), code: true);
              piece.clear();
            }

            for (final rune in code.runes) {
              if (rune < _marks) {
                piece.writeCharCode(rune);
                continue;
              }
              endPiece();
              underline = rune == _underlineOn;
            }
            endPiece();
        }
    }
  }
  endRun();
  return spans;
}

/// One line of text without its marks.
String notePlain(String segment) =>
    noteSpans(segment).map((span) => span.text).join();
