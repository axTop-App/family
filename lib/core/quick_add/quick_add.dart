import 'package:collection/collection.dart';

import 'quick_add_words.dart';

// A day and a time out of the title of an appointment or a task, and an
// amount out of what somebody types for the shopping list. Written along
// `public/utils/quick-add` of the web app, step for step, so that the same
// text means the same in both.

/// What a title says: its [title] without the [date] (`2027-01-31`) and the
/// [time] (`16:00`) found in it.
typedef QuickDateTime = ({String title, String? date, String? time});

/// What somebody typed for the shopping list, its amount set apart.
typedef QuickShopping = ({String name, String quantity});

typedef _Span = ({int start, int end});

RegExp _re(String source) =>
    RegExp(source, caseSensitive: false, unicode: true);

String _anyOf(Iterable<String> words) => words
    .sorted((a, b) => b.length.compareTo(a.length))
    .map(RegExp.escape)
    .join('|');

String _two(int n) => '$n'.padLeft(2, '0');

String _key(DateTime day) =>
    '${'${day.year}'.padLeft(4, '0')}-${_two(day.month)}-${_two(day.day)}';

/// The day, where there is such a day.
String? _dayOf(int year, int month, int day) {
  if (year < 1900 || year > 2100) return null;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final made = DateTime.utc(year, month, day);
  return made.month == month ? _key(made) : null;
}

final _wordChar = RegExp(r'[\p{L}\p{N}_]', unicode: true);

bool _isWordChar(String text, int at) =>
    at >= 0 && at < text.length && _wordChar.hasMatch(text[at]);

bool _standsAlone(String text, int start, int end) =>
    !_isWordChar(text, start - 1) && !_isWordChar(text, end);

/// The matches that do not start inside a word; one that does is tried again
/// further right, so that a preposition cannot swallow what is behind it
/// ("Museum 16 Uhr").
Iterable<RegExpMatch> _wordMatches(String text, RegExp re) sync* {
  var from = 0;
  while (from <= text.length) {
    final match = re.allMatches(text, from).firstOrNull;
    if (match == null) return;
    if (_isWordChar(text, match.start - 1)) {
      from = match.start + 1;
    } else {
      yield match;
      from = match.end;
    }
  }
}

/// Whether "every" stands before [start].
bool _repeats(String text, int start, QuickAddWords words) {
  final before = text.substring(0, start).trimRight().toLowerCase();
  if (before.isEmpty) return false;
  final tokens = before.split(RegExp(r'\s+'));
  return words.recurrenceWords.contains(tokens.last) ||
      tokens.length > 1 &&
          words.recurrenceWords.contains(tokens[tokens.length - 2]);
}

/// [start], or where the preposition before it starts.
int _withPreposition(String text, int start, List<String> prepositions) {
  final match = _re('(^|\\s)(?:${_anyOf(prepositions)})\\s+\$')
      .firstMatch(text.substring(0, start));
  return match == null ? start : start - (match[0]!.length - match[1]!.length);
}

String _without(String text, List<_Span> spans) {
  final out = StringBuffer();
  var at = 0;
  for (final span in spans.sortedBy<num>((s) => s.start)) {
    out.write(text.substring(at, span.start));
    if (at < span.start && span.end < text.length) out.write(' ');
    at = span.end;
  }
  out.write(text.substring(at));
  return '$out'
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(
        RegExp('^[\\s,;\\-\u2013\u2014]+|[\\s,;\\-\u2013\u2014]+\$'),
        '',
      )
      .trim();
}

// ------------------------------------------------------------------- day

class _Weekday {
  const _Weekday(
    this.span,
    this.day, {
    required this.morning,
    required this.repeats,
  });

  final _Span span;
  final int day;

  /// "Montag morgen": its morning, not tomorrow.
  final bool morning;

  /// "jeden Montag": no single day.
  final bool repeats;
}

List<_Weekday> _weekdays(String text, QuickAddWords words) {
  String optional(List<String> some) =>
      some.isEmpty ? '' : '(?:(?:${_anyOf(some)})\\s+)?';
  final pattern = _re(
    '(${optional(words.datePrepositions)}'
    '${optional(words.weekdayModifiers)})'
    '(${_anyOf(words.weekdays.keys)})(\\.)?',
  );
  final mornings = words.weekdayMornings.isEmpty
      ? null
      : _re('^\\s+(?:${_anyOf(words.weekdayMornings)})(?![\\p{L}\\p{N}_])');
  final found = <_Weekday>[];
  for (final match in _wordMatches(text, pattern)) {
    if (!_standsAlone(text, match.start, match.end)) continue;
    final word = match[2]!.toLowerCase();
    final dot = match[3] != null;
    final short = words.shortWeekdays.contains(word);
    final introduced = match[1]!.trim().isNotEmpty;
    final repeats = _repeats(text, match.start, words);
    // "so" and "do" are words of their own, and the dot behind a full name
    // ends the sentence.
    final readable = short
        ? introduced || repeats || !words.ambiguousWeekdays.contains(word)
        : !dot;
    final morning = readable
        ? mornings?.firstMatch(text.substring(match.end))?.group(0) ?? ''
        : '';
    if (short && !dot && !introduced && morning.isEmpty) continue;
    found.add(
      _Weekday(
        (start: match.start, end: match.end + morning.length),
        words.weekdays[word]!,
        morning: morning.isNotEmpty,
        repeats: repeats,
      ),
    );
  }
  return found;
}

typedef _Day = ({String date, _Span span, bool morning});

_Day? _findDay(
  String text,
  QuickAddWords words,
  DateTime today, {
  required bool dayFirst,
}) {
  // Without a year the next such day counts.
  String? next(int month, int day, int? year) {
    if (year != null) return _dayOf(year, month, day);
    final soon = _dayOf(today.year, month, day);
    return soon != null && soon.compareTo(_key(today)) < 0
        ? _dayOf(today.year + 1, month, day)
        : soon;
  }

  _Day at(String date, RegExpMatch match) => (
    date: date,
    span: (
      start: _withPreposition(text, match.start, words.datePrepositions),
      end: match.end,
    ),
    morning: false,
  );

  int? number(String? digits) => digits == null ? null : int.parse(digits);

  final months = _anyOf(words.months.keys);
  final patterns = <(RegExp, String? Function(RegExpMatch))>[
    // "2027-05-15"
    (
      RegExp(r'(\d{4})-(\d{2})-(\d{2})'),
      (m) => _dayOf(number(m[1])!, number(m[2])!, number(m[3])!),
    ),
    // "15. Mai 2027"
    (
      _re('(\\d{1,2})\\.?\\s+($months)(?:\\s+(\\d{4}))?'),
      (m) =>
          next(words.months[m[2]!.toLowerCase()]!, number(m[1])!, number(m[3])),
    ),
    // "May 15, 2027"
    (
      _re('($months)\\s+(\\d{1,2})(?:,?\\s+(\\d{4}))?'),
      (m) =>
          next(words.months[m[1]!.toLowerCase()]!, number(m[2])!, number(m[3])),
    ),
    // "15.5." or, as the household writes dates, "5/15" and "15/5"
    (
      words.dottedDates
          ? RegExp(r'(\d{1,2})\.(\d{1,2})\.(?:(\d{4}))?')
          : RegExp(r'(\d{1,2})/(\d{1,2})(?:/(\d{4}))?'),
      (m) => words.dottedDates || dayFirst
          ? next(number(m[2])!, number(m[1])!, number(m[3]))
          : next(number(m[1])!, number(m[2])!, number(m[3])),
    ),
  ];
  for (final (pattern, read) in patterns) {
    for (final match in pattern.allMatches(text)) {
      if (!_standsAlone(text, match.start, match.end)) continue;
      final date = read(match);
      if (date != null) return at(date, match);
    }
  }

  DateTime later(int days) =>
      DateTime.utc(today.year, today.month, today.day + days);

  final weekdays = _weekdays(text, words);
  for (final match in _re(
    '(${_anyOf(words.relativeDays.keys)})',
  ).allMatches(text)) {
    if (!_standsAlone(text, match.start, match.end)) continue;
    if (weekdays.any(
      (d) => d.morning && match.start < d.span.end && match.end > d.span.start,
    )) {
      continue;
    }
    final days = words.relativeDays[match[1]!.toLowerCase()]!;
    return at(_key(later(days)), match);
  }

  final day = weekdays.firstWhereOrNull((d) => !d.repeats);
  if (day == null) return null;
  // The day it is today means the one in a week.
  final ahead = (day.day - today.weekday % 7 + 7) % 7;
  return (
    date: _key(later(ahead == 0 ? 7 : ahead)),
    span: day.span,
    morning: day.morning,
  );
}

// ------------------------------------------------------------------ time

enum _Half { morning, afternoon, ratherAfternoon }

/// Which half of the day is named, and from which hour on.
typedef _Named = ({_Half half, int from});

/// Which half of the day the [hour] belongs to. The word has to stand at the
/// hour ("abends um 7") or at the [day] ("heute Abend Kino 7 Uhr"); an
/// evening elsewhere says nothing about "Flug 6:15, Hotel am Abend".
_Named? _halfOf(String text, QuickAddWords words, _Span hour, _Day? day) {
  _Named? named(String? word) {
    final key = (word ?? '').toLowerCase();
    if (words.amWords.contains(key)) return (half: _Half.morning, from: 1);
    final from = words.pmWords[key];
    return from == null ? null : (half: _Half.afternoon, from: from);
  }

  final before =
      (_re(r'(\p{L}+)[\s,]*$')
                  .firstMatch(text.substring(0, hour.start))
                  ?.group(1) ??
              '')
          .toLowerCase();
  final after = _re(r'^\s+am\s+(\p{L}+)')
      .firstMatch(text.substring(hour.end))
      ?.group(1);
  if (named(before) ?? named(after) case final half?) return half;
  if (day != null) {
    if (day.morning) return (half: _Half.morning, from: 1);
    final behind = _re(r'^[\s,]+(\p{L}+)')
        .firstMatch(text.substring(day.span.end))
        ?.group(1);
    if (named(behind) case final half?) return half;
  }

  String? ending(String word) =>
      words.pmWords.keys.firstWhereOrNull(word.endsWith);
  final all = [
    for (final m in _re(r'\p{L}+').allMatches(text.toLowerCase())) m[0]!,
  ];
  for (final word in all) {
    final part = ending(word);
    // "Montagabend"
    if (part != null &&
        words.weekdays.containsKey(
          word.substring(0, word.length - part.length),
        )) {
      return (half: _Half.afternoon, from: words.pmWords[part]!);
    }
  }
  // "Elternabend 7 Uhr", "Abendessen 7 Uhr": no time of day, but it speaks
  // for the afternoon where the hour alone does not say.
  final evening =
      ending(before) != null &&
      !words.weekdays.containsKey(before.replaceFirst(RegExp(r's$'), ''));
  return evening || all.any(words.eveningMeals.contains)
      ? (half: _Half.ratherAfternoon, from: 1)
      : null;
}

typedef _Time = ({String time, _Span span});

_Time? _findTime(String text, QuickAddWords words, _Day? day) {
  final at = _anyOf(words.timePrepositions);
  final markers = _anyOf([...words.amMarkers, ...words.pmMarkers]);
  final suffixes = _anyOf(words.hourSuffixes);
  final numbers = _anyOf(words.numberWords.keys);
  final half = words.halfWord;

  /// The hour [raw] means in [match]. Written as a clock writes it
  /// ([clock], "7:30") it stands; "um 7" alone is rather the afternoon.
  int? hourOf(
    RegExpMatch match,
    String raw, {
    String? marker,
    bool clock = false,
  }) {
    final word = raw.toLowerCase();
    final hour = int.tryParse(word) ?? words.numberWords[word];
    if (hour == null || hour > 23) return null;
    final mark = (marker ?? '').toLowerCase();
    final am = words.amMarkers.contains(mark);
    if (am || words.pmMarkers.contains(mark)) {
      return hour > 12 ? null : hour % 12 + (am ? 0 : 12);
    }
    // "07:30"
    if (word.length > 1 && word.startsWith('0')) return hour;
    final named = _halfOf(text, words, (
      start: match.start,
      end: match.end,
    ), day);
    if (named?.half == _Half.afternoon && hour >= named!.from && hour <= 11) {
      return hour + 12;
    }
    final guess = !clock || named?.half == _Half.ratherAfternoon;
    return guess && named?.half != _Half.morning && hour >= 1 && hour <= 7
        ? hour + 12
        : hour;
  }

  final patterns = <(Iterable<RegExpMatch>, String? Function(RegExpMatch))>[
    // "halb vier"
    if (half != null)
      (
        _wordMatches(
          text,
          _re(
            '(?:($at)\\s+)?${RegExp.escape(half)}\\s+'
            '(\\d{1,2}|$numbers)(?:\\s+($markers))?',
          ),
        ),
        (m) => switch (hourOf(m, m[2]!, marker: m[3])) {
          final hour? => '${_two((hour + 23) % 24)}:30',
          null => null,
        },
      ),
    // "16:00", "3:15 pm", "14:30 Uhr"
    (
      _wordMatches(
        text,
        _re(
          '(?:($at)\\s+)?(\\d{1,2}):(\\d{2})'
          '(?:\\s*(?:($suffixes)(?:\\s+($markers))?|($markers)))?',
        ),
      ),
      (m) => switch (hourOf(
        m,
        m[2]!,
        marker: m[5] ?? m[6],
        clock: words.clock24,
      )) {
        final hour? when int.parse(m[3]!) < 60 => '${_two(hour)}:${m[3]}',
        _ => null,
      },
    ),
    // "15 Uhr", "4 Uhr morgens", "3pm"
    (
      _wordMatches(
        text,
        _re(
          '(?:($at)\\s+)?(\\d{1,2}|$numbers)\\s*'
          '(?:($suffixes)(?:\\s+($markers))?|($markers))',
        ),
      ),
      (m) => switch (hourOf(
        m,
        m[2]!,
        marker: m[4] ?? m[5],
        clock: words.clock24,
      )) {
        final hour? => '${_two(hour)}:00',
        null => null,
      },
    ),
    // "um vier"
    (
      _re('($at)\\s+(\\d{1,2}|$numbers)').allMatches(text),
      (m) => switch (hourOf(m, m[2]!)) {
        final hour? => '${_two(hour)}:00',
        null => null,
      },
    ),
    // "mittag"
    (
      _wordMatches(text, _re('(?:($at)\\s+)?(${_anyOf(words.dayParts.keys)})')),
      (m) => words.dayParts[m[2]!.toLowerCase()],
    ),
  ];
  for (final (matches, read) in patterns) {
    for (final match in matches) {
      if (!_standsAlone(text, match.start, match.end)) continue;
      final taken = day?.span;
      if (taken != null && match.start < taken.end && match.end > taken.start) {
        continue;
      }
      final time = read(match);
      if (time != null) {
        return (time: time, span: (start: match.start, end: match.end));
      }
    }
  }
  return null;
}

/// Reads a day and a time out of [text], counted from [today]; `null` where
/// neither is in it, or [locale] is none whose words are known. [dayFirst]
/// says how the household writes "5/6".
QuickDateTime? parseQuickDateTime(
  String text, {
  required String locale,
  required DateTime today,
  bool dayFirst = false,
}) {
  final input = text.trim();
  final words = quickAddWords(locale);
  if (words == null || input.isEmpty) return null;
  final day = _findDay(input, words, today, dayFirst: dayFirst);
  final time = _findTime(input, words, day);
  if (day == null && time == null) return null;
  return (
    title: _without(input, [?day?.span, ?time?.span]),
    date: day?.date,
    time: time?.time,
  );
}

// -------------------------------------------------------------- shopping

/// Sets the amount in [text] apart: "3 l Milch", "2x Brot", "4 Äpfel",
/// "Mehl 500 g". `null` where there is none, or nothing else. [isUnit] says
/// which words are units; "iPhone 15" has none.
QuickShopping? parseQuickShopping(
  String text, {
  required bool Function(String word) isUnit,
}) {
  final input = text.trim();
  const amount = r'(\d+(?:[.,]\d+)?)';
  final some = RegExp('[1-9]');
  bool unit(String word) =>
      isUnit(word.toLowerCase().replaceFirst(RegExp(r'\.$'), ''));

  QuickShopping? found(String name, String number, String quantity) =>
      name.trim().isEmpty || !some.hasMatch(number)
      ? null
      : (name: name.trim(), quantity: quantity);

  if (_re('^$amount\\s*([\\p{L}]+\\.?)\\s+(.+)\$').firstMatch(input)
      case final m? when unit(m[2]!)) {
    if (found(m[3]!, m[1]!, '${m[1]} ${m[2]}') case final item?) return item;
  }
  if (_re('^$amount\\s*[x×]\\s+(.+)\$').firstMatch(input) case final m?) {
    if (found(m[2]!, m[1]!, m[1]!) case final item?) return item;
  }
  if (_re('^$amount\\s+([\\p{L}].*)\$').firstMatch(input)
          // "2 kg" is no thing called "kg".
          case final m?
      when !unit(m[2]!.trim())) {
    if (found(m[2]!, m[1]!, m[1]!) case final item?) return item;
  }
  if (_re('^(.+?)\\s+$amount\\s*([\\p{L}]+\\.?)\$').firstMatch(input)
      case final m? when unit(m[3]!)) {
    return found(m[1]!, m[2]!, '${m[2]} ${m[3]}');
  }
  return null;
}
