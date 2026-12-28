/// The text of a note read as the web app shows it: line by line into
/// headings, lists, quotes and paragraphs, and inside a line into what is
/// bold, a link and so on. The rules are those of `renderMarkdownLight` and
/// `inlineMarkdown` of the web app (`public/utils/html.js`).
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

  /// [text] with what marks each stretch. No mark reaches over a line.
  List<NoteSpan> get spans {
    final lines = text.split('\n');
    return [
      for (final (index, line) in lines.indexed) ...[
        if (index > 0) const NoteSpan('\n'),
        ...noteSpans(line),
      ],
    ];
  }

  /// [text] without the marks.
  String get plain => text.split('\n').map(notePlain).join('\n');
}

final _rule = RegExp(r'^ {0,3}(-{3,}|\*{3,}|_{3,})\s*$');
final _heading = RegExp(r'^ {0,3}(#{1,3})\s+(.+?)\s*#*\s*$');
final _quote = RegExp(r'^ {0,3}>\s?(.*)$');
final _bullet = RegExp(r'^ {0,3}[-*+]\s+(.*)$');
final _numbered = RegExp(r'^ {0,3}\d+[.)]\s+(.*)$');

/// The pieces of [content] in their order. A blank line only parts; lines
/// of text that follow each other are one paragraph; numbered entries count
/// from 1 as long as they follow each other.
List<NoteBlock> noteBlocks(String content) {
  final blocks = <NoteBlock>[];
  final paragraph = <String>[];
  var paragraphLine = 0;
  var number = 0;

  void endParagraph() {
    if (paragraph.isEmpty) return;
    blocks.add(
      NoteBlock(
        kind: NoteBlockKind.paragraph,
        line: paragraphLine,
        raw: paragraph.first,
        text: paragraph.join('\n'),
      ),
    );
    paragraph.clear();
  }

  for (final (index, raw) in content.split(noteLineEnd).indexed) {
    final counted = number;
    number = 0;
    if (_rule.hasMatch(raw)) {
      endParagraph();
      blocks.add(NoteBlock(kind: NoteBlockKind.rule, line: index, raw: raw));
    } else if (_heading.firstMatch(raw) case final match?) {
      endParagraph();
      blocks.add(
        NoteBlock(
          kind: NoteBlockKind.heading,
          line: index,
          raw: raw,
          text: match[2]!,
          level: match[1]!.length,
        ),
      );
    } else if (_quote.firstMatch(raw) case final match?) {
      endParagraph();
      blocks.add(
        NoteBlock(
          kind: NoteBlockKind.quote,
          line: index,
          raw: raw,
          text: match[1]!,
        ),
      );
    } else if (noteChecklistLine.firstMatch(raw) case final match?) {
      endParagraph();
      blocks.add(
        NoteBlock(
          kind: NoteBlockKind.check,
          line: index,
          raw: raw,
          text: match[2]!,
          checked: match[1] != ' ',
        ),
      );
    } else if (_bullet.firstMatch(raw) case final match?) {
      endParagraph();
      blocks.add(
        NoteBlock(
          kind: NoteBlockKind.bullet,
          line: index,
          raw: raw,
          text: match[1]!,
        ),
      );
    } else if (_numbered.firstMatch(raw) case final match?) {
      endParagraph();
      number = counted + 1;
      blocks.add(
        NoteBlock(
          kind: NoteBlockKind.numbered,
          line: index,
          raw: raw,
          text: match[1]!,
          number: number,
        ),
      );
    } else if (raw.trim().isEmpty) {
      endParagraph();
    } else {
      if (paragraph.isEmpty) paragraphLine = index;
      paragraph.add(raw);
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
/// between backticks stays as it is. A link counts only with a web or a
/// mail address; any other stays as it is written.
List<NoteSpan> noteSpans(String segment) {
  final held = <Object>[];
  String hold(Object what) {
    held.add(what);
    return _sign(_held + held.length - 1);
  }

  var text = segment.replaceAll(_private, '\u{FFFD}');
  text = text.replaceAllMapped(_code, (match) => hold(match[1]!));
  text = text
      .replaceAll('<u>', _sign(_underlineOn))
      .replaceAll('</u>', _sign(_underlineOff));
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
  var bold = 0, italic = 0, strike = 0, underline = 0;
  Uri? link;

  void add(String text, {bool code = false}) => spans.add(
    NoteSpan(
      text,
      bold: bold > 0,
      italic: italic > 0,
      strike: strike > 0,
      underline: underline > 0,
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
        underline++;
      case _underlineOff:
        underline = less(underline);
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
            add(code, code: true);
        }
    }
  }
  endRun();
  return spans;
}

/// One line of text without its marks.
String notePlain(String segment) =>
    noteSpans(segment).map((span) => span.text).join();
