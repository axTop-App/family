/// Reading the file a bank exports, as the web app reads it (its
/// `bank-csv.ts`): encoding, separator, header row, dates and amounts, and
/// the rows the import sends. Money is counted in cents. No bank is known
/// here: what the file itself does not tell stays open, and the page asks.
///
/// The server tells an entry it has by the `key` of a row and keeps the
/// mapping under the `header_key`, so both have to come out to the letter as
/// in the web app.
library;

import 'dart:convert';

import 'bank_csv_currencies.dart';

/// The largest file the import takes, in bytes.
const bankCsvMaxBytes = 1024 * 1024;

/// The most rows one import takes.
const bankCsvMaxRows = 3000;

/// The most one request may hold, below the smallest limit of a server.
const bankCsvMaxRequest = 1900 * 1024;

const _maxTitle = 200;
const bankCsvDelimiters = [';', ',', '\t'];

/// How the dates of a file are written; `''` while it has to be asked.
const bankCsvDateFormats = ['iso', 'dmy', 'mdy'];

/// The columns a person names.
enum BankColumn { date, amount, debit, credit, title, category, currency }

/// What the values of the amount columns tell, or the person says.
enum BankNotation { decimal, debitSign, creditSign }

/// What is still to be chosen before rows can be read.
enum BankMissing {
  date,
  amount,
  title,
  dateFormat,
  decimal,
  debitSign,
  creditSign,
  identity,
}

/// Why a row is left out.
enum BankRowProblem {
  above,
  columns,
  date,
  amount,
  title,
  category,
  currency;

  /// The server's word; one the app does not know counts as the columns, as
  /// in the web app.
  static BankRowProblem named(Object? name) =>
      values.where((p) => p.name == name).firstOrNull ?? columns;
}

/// One record of the file and the line it starts in.
typedef BankRecord = ({int line, List<String> cells});

/// The file as a table. The names of the [header] are all empty where the
/// file has none; [rowWidth] is what most rows have. [passedOver] are the
/// bookings above the header: they are not read, but reported.
class BankTable {
  const BankTable({
    required this.delimiter,
    required this.header,
    required this.rowWidth,
    required this.records,
    required this.passedOver,
  });

  final String delimiter;
  final List<String> header;
  final int rowWidth;
  final List<BankRecord> records;
  final List<BankRecord> passedOver;
}

/// Which column (its place in the header) plays which part; `null` where the
/// file has none.
class BankMapping {
  const BankMapping({
    required this.delimiter,
    this.date,
    this.amount,
    this.debit,
    this.credit,
    this.title,
    this.category,
    this.subcategory,
    this.status,
    this.currency,
    this.dateFormat = '',
    this.decimal = '',
    this.debitSign,
    this.creditSign,
    this.assumed = const [],
    this.fromFile = const [],
    this.identity = const [],
  });

  final String delimiter;
  final int? date;
  final int? amount;
  final int? debit;
  final int? credit;
  final int? title;
  final int? category;
  final int? subcategory;

  /// Only the export of the web app: `Expected` marks an entry that has not
  /// happened yet.
  final int? status;

  /// The currency of each row.
  final int? currency;
  final String dateFormat;
  final String decimal;

  /// The sign a usual booking has in that column, 1 or -1; the other one is
  /// a reversal.
  final int? debitSign;
  final int? creditSign;

  /// Filled in without the file showing it: not known to the next file.
  final List<BankNotation> assumed;

  /// Read from the open file, assumed or shown: read again after every
  /// choice.
  final List<BankNotation> fromFile;

  /// The columns whose values make a row the same row on the next import.
  final List<int> identity;

  int? operator [](BankColumn column) => switch (column) {
    BankColumn.date => date,
    BankColumn.amount => amount,
    BankColumn.debit => debit,
    BankColumn.credit => credit,
    BankColumn.title => title,
    BankColumn.category => category,
    BankColumn.currency => currency,
  };

  BankMapping copyWith({
    int? Function()? date,
    int? Function()? amount,
    int? Function()? debit,
    int? Function()? credit,
    int? Function()? title,
    int? Function()? category,
    int? Function()? currency,
    String? dateFormat,
    String? decimal,
    int? Function()? debitSign,
    int? Function()? creditSign,
    List<BankNotation>? assumed,
    List<BankNotation>? fromFile,
    List<int>? identity,
  }) => BankMapping(
    delimiter: delimiter,
    date: date == null ? this.date : date(),
    amount: amount == null ? this.amount : amount(),
    debit: debit == null ? this.debit : debit(),
    credit: credit == null ? this.credit : credit(),
    title: title == null ? this.title : title(),
    category: category == null ? this.category : category(),
    subcategory: subcategory,
    status: status,
    currency: currency == null ? this.currency : currency(),
    dateFormat: dateFormat ?? this.dateFormat,
    decimal: decimal ?? this.decimal,
    debitSign: debitSign == null ? this.debitSign : debitSign(),
    creditSign: creditSign == null ? this.creditSign : creditSign(),
    assumed: assumed ?? this.assumed,
    fromFile: fromFile ?? this.fromFile,
    identity: identity ?? this.identity,
  );

  /// As the web app keeps it, so that either reads what the other saved.
  Map<String, Object?> toJson() => {
    'delimiter': delimiter,
    'date': date,
    'amount': amount,
    'debit': debit,
    'credit': credit,
    'title': title,
    'category': category,
    'subcategory': subcategory,
    'status': status,
    'currency': currency,
    'dateFormat': dateFormat,
    'decimal': decimal,
    'debitSign': debitSign,
    'creditSign': creditSign,
    'assumed': [for (final field in assumed) field.name],
    'fromFile': [for (final field in fromFile) field.name],
    'identity': identity,
  };
}

/// A mapping the server keeps for the person, by the header it was made for.
typedef BankSavedMapping = ({String headerKey, Object? mapping});

/// A row as the import sends it. [amount] in cents.
class BankRow {
  const BankRow({
    required this.line,
    required this.date,
    required this.amount,
    required this.title,
    required this.category,
    required this.subcategory,
    required this.pending,
    required this.key,
    required this.namesCurrency,
  });

  final int line;
  final String date;
  final int amount;
  final String title;
  final String category;
  final String subcategory;
  final bool pending;

  /// What makes it the same row on a later import.
  final String key;

  /// Whether the file itself says the currency; without it the one in [key]
  /// is only the one of that day.
  final bool namesCurrency;

  Map<String, Object?> toJson() => {
    'line': line,
    'date': date,
    'amount': amount / 100,
    'title': title,
    'category': category,
    'subcategory': subcategory,
    'pending': pending,
    'key': key,
    'names_currency': namesCurrency,
  };
}

/// A row that was left out.
typedef BankFailedRow = ({int line, BankRowProblem problem, String title});

// ------------------------------------------------------------------- bytes

/// What Windows-1252 has where Latin-1 has control characters.
const _windows1252 = {
  0x80: 0x20ac,
  0x82: 0x201a,
  0x83: 0x0192,
  0x84: 0x201e,
  0x85: 0x2026,
  0x86: 0x2020,
  0x87: 0x2021,
  0x88: 0x02c6,
  0x89: 0x2030,
  0x8a: 0x0160,
  0x8b: 0x2039,
  0x8c: 0x0152,
  0x8e: 0x017d,
  0x91: 0x2018,
  0x92: 0x2019,
  0x93: 0x201c,
  0x94: 0x201d,
  0x95: 0x2022,
  0x96: 0x2013,
  0x97: 0x2014,
  0x98: 0x02dc,
  0x99: 0x2122,
  0x9a: 0x0161,
  0x9b: 0x203a,
  0x9c: 0x0153,
  0x9e: 0x017e,
  0x9f: 0x0178,
};

/// UTF-8, with or without a byte order mark; anything that is none is
/// Windows-1252.
String decodeBankBytes(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return String.fromCharCodes([
      for (final byte in bytes) _windows1252[byte] ?? byte,
    ]);
  }
}

// --------------------------------------------------------------------- csv

/// RFC 4180 with two allowances for what banks write: a quote inside an
/// unquoted field is text, and a quoted field that never closes is read as
/// text too, so one broken line costs that line and not the rest.
List<BankRecord> _parse(String text, String delimiter) {
  final records = <BankRecord>[];
  var cells = <String>[];
  final cell = StringBuffer();
  var line = 1;
  var startLine = 1;
  void endCell() {
    cells.add(cell.toString());
    cell.clear();
  }

  void endRecord() {
    endCell();
    if (cells.any((c) => c.trim().isNotEmpty)) {
      records.add((line: startLine, cells: cells));
    }
    cells = [];
  }

  final source = text
      .replaceFirst(RegExp('^\uFEFF'), '')
      .replaceAll(RegExp(r'\r\n?'), '\n');
  for (var i = 0; i < source.length; i++) {
    final ch = source[i];
    if (ch == '"' && cell.isEmpty) {
      final end = _closingQuote(source, i + 1, delimiter);
      if (end != -1) {
        final body = source.substring(i + 1, end);
        cell.write(body.replaceAll('""', '"'));
        line += '\n'.allMatches(body).length;
        i = end;
        continue;
      }
    }
    if (ch == delimiter) {
      endCell();
    } else if (ch == '\n') {
      endRecord();
      line += 1;
      startLine = line;
    } else {
      cell.write(ch);
    }
  }
  if (cell.isNotEmpty || cells.isNotEmpty) endRecord();
  return records;
}

/// The quote that ends a quoted field: not doubled, and followed by a
/// separator or the end.
int _closingQuote(String source, int from, String delimiter) {
  for (var i = from; i < source.length; i++) {
    if (source[i] != '"') continue;
    final next = i + 1 < source.length ? source[i + 1] : null;
    if (next == '"') {
      i++;
      continue;
    }
    return next == null || next == '\n' || next == delimiter ? i : -1;
  }
  return -1;
}

String _at(List<String> cells, int? index) =>
    index != null && index >= 0 && index < cells.length ? cells[index] : '';

bool _endsEmpty(List<String> cells) => cells.last.trim().isEmpty;

bool _holdsDate(List<String> cells) => cells.any((c) => _isDate(c.trim()));

/// The number of columns most records share, among those with at least two.
({int width, int count}) _commonWidth(Iterable<int> widths) {
  final counts = <int, int>{};
  for (final width in widths) {
    if (width > 1) counts[width] = (counts[width] ?? 0) + 1;
  }
  var best = (width: 0, count: 0);
  for (final MapEntry(key: width, value: count) in counts.entries) {
    if (count > best.count || (count == best.count && width > best.width)) {
      best = (width: width, count: count);
    }
  }
  return best;
}

String detectBankDelimiter(String text) {
  var best = (delimiter: ',', count: 0, width: 0);
  for (final delimiter in bankCsvDelimiters) {
    final records = _parse(text, delimiter);
    // Counted as they stand, and without the empty field some rows end in:
    // split over two widths, the true separator would lose to the decimal
    // comma.
    for (final widths in [
      records.map((r) => r.cells.length),
      records.map((r) => r.cells.length - (_endsEmpty(r.cells) ? 1 : 0)),
    ]) {
      final (:width, :count) = _commonWidth(widths);
      if (count > best.count || (count == best.count && width > best.width)) {
        best = (delimiter: delimiter, count: count, width: width);
      }
    }
  }
  return best.delimiter;
}

/// Whether a record looks like a header: it names columns. Most subtotals do
/// not, they have an amount or one word alone.
bool _namesColumns(List<String> cells) =>
    !_holdsDate(cells) &&
    cells.where((c) => c.trim().isNotEmpty).length > 1 &&
    !cells.any((c) => _bareNumber(c) != null);

/// The header is the first record with the common number of columns, so the
/// account details many banks put above the table are passed over. Some banks
/// end only the header or only the rows in a separator: the line above the
/// first such record is then the header. A "header" that holds a date is a
/// booking.
BankTable readBankTable(String text, [String? separator]) {
  final delimiter = separator ?? detectBankDelimiter(text);
  final records = _parse(text, delimiter);
  final width = _commonWidth(records.map((r) => r.cells.length)).width;
  var at = records.indexWhere((r) => r.cells.length == width);
  if (at == -1) {
    return BankTable(
      delimiter: delimiter,
      header: const [],
      rowWidth: 0,
      records: const [],
      passedOver: const [],
    );
  }
  final rowsEndEmpty = records
      .skip(at)
      .every((r) => r.cells.length != width || _endsEmpty(r.cells));
  // Bookings above the first usual row stay in, whatever their width and
  // whatever stands between them (a subtotal): they are read or reported.
  // Above a line that looks like a header only what is a booking beyond doubt
  // counts: the date where the bookings below have it, an amount, about as
  // many columns. Then that line was a subtotal in words.
  final dateAt =
      records
          .skip(at)
          .where((r) => r.cells.length > 1 && _holdsDate(r.cells))
          .firstOrNull
          ?.cells
          .indexWhere((c) => _isDate(c.trim())) ??
      0;
  // A date alone is no booking where no line with a number has one: the
  // period of the statement.
  bool holdsNumber(List<String> cells) =>
      cells.any((c) => !_isDate(c.trim()) && _bareNumber(c) != null);
  bool isBooking(List<String> cells) =>
      _isDate(_at(cells, dateAt).trim()) &&
      (cells.length - width).abs() <= 1 &&
      holdsNumber(cells);
  // The nearest line that names the date and a column of numbers is the
  // header, and nothing above it is read: a subtotal does not do both.
  // Without such a column in sight it has to name them all.
  final usual = [
    for (final r in records)
      if (r.cells.length == width && _isDate(_at(r.cells, dateAt).trim()))
        r.cells,
  ];
  final numbersAt = [
    for (var c = 0; c < width; c++)
      if ([
            for (final cells in usual)
              if (cells[c].trim().isNotEmpty) cells[c].trim(),
          ]
          case final values
          when values.isNotEmpty &&
              values.every((v) => !_isDate(v) && _bareNumber(v) != null))
        c,
  ];
  bool names(String cell) =>
      cell.trim().isNotEmpty && !RegExp('[0-9]').hasMatch(cell);
  bool isHeader(List<String> cells) =>
      _namesColumns(cells) &&
      (numbersAt.isNotEmpty
          ? names(_at(cells, dateAt)) &&
                numbersAt.any((c) => names(_at(cells, c)))
          : cells.where((c) => c.trim().isNotEmpty).length >=
                (rowsEndEmpty ? width - 1 : width));
  var belowHeader = true;
  for (var i = at; i >= 0 && !isHeader(records[i].cells); i--) {
    final cells = records[i].cells;
    if (_namesColumns(cells)) {
      belowHeader = false;
    } else if (cells.length > 1 &&
        _holdsDate(cells) &&
        (belowHeader || isBooking(cells))) {
      at = i;
      belowHeader = true;
    }
  }
  // An account line as wide as the table looks like a header too: go on to
  // the header next to the bookings. A booking in between (the opening
  // balance) is passed over only when a line above it has currencies where
  // the amounts are and the one below has none. Otherwise the line below may
  // be a subtotal in words or the next month. A line that comes again was the
  // header the first time.
  final counted = <int>{};
  if (isHeader(records[at].cells)) {
    bool isCurrency(String cell) => bankCurrencies.contains(cell.trim());
    bool isAccountLine(List<String> cells) {
      final filled = [
        for (final c in numbersAt)
          if (_at(cells, c).trim().isNotEmpty) _at(cells, c),
      ];
      return filled.isNotEmpty && filled.every(isCurrency);
    }

    final datesAt = [
      for (var c = 0; c < width; c++)
        if (records.any(
          (r) => holdsNumber(r.cells) && _isDate(_at(r.cells, c).trim()),
        ))
          c,
    ];
    final lastBookingAt = records.lastIndexWhere(
      (r) => r.cells.length > 1 && _holdsDate(r.cells),
    );
    var accountLine = isAccountLine(records[at].cells);
    String lineKey(List<String> cells) =>
        bankHeaderKey(cells).replaceFirst(RegExp(r'(,"")+]$'), ']');
    final passed = {lineKey(records[at].cells): at};
    var bookings = 0;
    for (var i = at + 1; i < lastBookingAt; i++) {
      final cells = records[i].cells;
      final fits =
          cells.length == width ||
          (cells.length == width - 1 && rowsEndEmpty) ||
          (cells.length == width + 1 && _endsEmpty(cells));
      if (fits && isHeader(cells)) {
        // The account named below the names of the columns: a file of several
        // accounts.
        if (bookings == 0 &&
            isAccountLine(cells) &&
            !isAccountLine(records[at].cells)) {
          accountLine = true;
          continue;
        }
        final first = passed[lineKey(cells)];
        if (first != null) {
          at = first;
          break;
        }
        if (bookings > 0 &&
            (bookings > 1 ||
                !accountLine ||
                numbersAt.any((c) => isCurrency(_at(cells, c))))) {
          break;
        }
        accountLine = bookings == 0 && (accountLine || isAccountLine(cells));
        at = i;
        passed[lineKey(cells)] = i;
        bookings = 0;
      } else if (cells.length > 1 &&
          (holdsNumber(cells) ||
              (datesAt.isNotEmpty
                  ? datesAt.any((c) => _isDate(_at(cells, c).trim()))
                  : _holdsDate(cells)))) {
        bookings += 1;
        counted.add(i);
      }
    }
  }
  var header = records[at].cells;
  // Only a booking can have its header above it; anything else there is no
  // part of the table.
  final above = _holdsDate(header) && at > 0 ? records[at - 1].cells : null;
  if (above != null && above.length == width - 1 && rowsEndEmpty) {
    header = above;
    at -= 1;
  } else if (above != null && above.length == width + 1 && _endsEmpty(above)) {
    header = above.sublist(0, width);
    at -= 1;
  }
  final headerless = _holdsDate(header);
  // The empty field after a last separator is no column when other bookings
  // end without it.
  final someEndShort =
      rowsEndEmpty &&
      records.any((r) => r.cells.length == width - 1 && _holdsDate(r.cells));
  final columns = someEndShort && (headerless || _endsEmpty(header))
      ? width - 1
      : width;
  // Above the header, a line is a booking when it was counted as one, by its
  // shape, or by a date where the bookings below have theirs (its amount may
  // be unreadable). The period of the statement is mostly narrower than the
  // table and is none.
  final datesBelow = [
    for (var c = 0; c < width; c++)
      if (records
          .skip(at + 1)
          .any((r) => r.cells.length > 1 && _isDate(_at(r.cells, c).trim())))
        c,
  ];
  bool isPassedOver(int index) {
    final cells = records[index].cells;
    return counted.contains(index) ||
        isBooking(cells) ||
        (cells.length > 1 &&
            (cells.length - width).abs() <= 1 &&
            datesBelow.any((c) => _isDate(_at(cells, c).trim())));
  }

  return BankTable(
    delimiter: delimiter,
    header: headerless
        ? List.filled(columns, '')
        : [for (final cell in header.take(columns)) cell.trim()],
    rowWidth: width,
    records: records.sublist(headerless ? at : at + 1),
    passedOver: [
      for (var i = 0; i < at; i++)
        if (isPassedOver(i)) records[i],
    ],
  );
}

final _casedLetter = RegExp(r'\p{Cased}', unicode: true);
final _ignoredInCase = RegExp(r'\p{Case_Ignorable}', unicode: true);

/// Small letters as JavaScript writes them: a dotted capital I keeps its dot,
/// and a Greek sigma that ends a word is the final one.
String _lower(String text) {
  if (!text.contains('\u0130') && !text.contains('\u03a3')) {
    return text.toLowerCase();
  }
  final runes = [for (final rune in text.runes) String.fromCharCode(rune)];
  bool cased(Iterable<String> letters) {
    for (final letter in letters) {
      if (_ignoredInCase.hasMatch(letter)) continue;
      return _casedLetter.hasMatch(letter);
    }
    return false;
  }

  return [
    for (final (i, letter) in runes.indexed)
      switch (letter) {
        '\u0130' => 'i\u0307',
        '\u03a3'
            when cased(runes.take(i).toList().reversed) &&
                !cased(runes.skip(i + 1)) =>
          '\u03c2',
        _ => letter.toLowerCase(),
      },
  ].join();
}

/// What identifies a file format: its header row.
String bankHeaderKey(List<String> header) =>
    jsonEncode([for (final cell in header) _lower(cell.trim())]);

// ----------------------------------------------------------- dates, amounts

/// A day that exists, or `null`.
String? _dayKey(int year, int month, int day) {
  if (year < 100) return null;
  final d = DateTime.utc(year, month, day);
  if (d.year != year || d.month != month || d.day != day) return null;
  return '${'$year'.padLeft(4, '0')}-${'$month'.padLeft(2, '0')}-'
      '${'$day'.padLeft(2, '0')}';
}

final _isoDate = RegExp(
  r'^([0-9]{4})[-/.]?([0-9]{2})[-/.]?([0-9]{2})(?:[ T].*)?$',
);
final _partDate = RegExp(
  r'^([0-9]{1,2})([-/.])([0-9]{1,2})\2([0-9]{4}|[0-9]{2})(?:[ T,].*)?$',
);

String? parseBankDate(String raw, String format) {
  final value = raw.trim();
  if (format == 'iso') {
    final m = _isoDate.firstMatch(value);
    return m == null
        ? null
        : _dayKey(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }
  final m = _partDate.firstMatch(value);
  if (m == null) return null;
  final year = m[4]!.length == 2 ? 2000 + int.parse(m[4]!) : int.parse(m[4]!);
  final (day, month) = format == 'dmy' ? (m[1]!, m[3]!) : (m[3]!, m[1]!);
  return _dayKey(year, int.parse(month), int.parse(day));
}

bool _isDate(String value) =>
    bankCsvDateFormats.any((format) => parseBankDate(value, format) != null);

/// The date format the values themselves prove; `null` when it has to be
/// asked.
String? _guessDateFormat(List<String> values) {
  final filled = [
    for (final value in values)
      if (value.trim().isNotEmpty) value.trim(),
  ];
  if (filled.any(_isoDate.hasMatch)) return 'iso';
  var dayFirst = false;
  var monthFirst = false;
  for (final value in filled) {
    final m = _partDate.firstMatch(value);
    if (m == null) continue;
    if (int.parse(m[1]!) > 12) dayFirst = true;
    if (int.parse(m[3]!) > 12) monthFirst = true;
  }
  if (dayFirst == monthFirst) return null;
  return dayFirst ? 'dmy' : 'mdy';
}

final _spaces = RegExp('[\\s\u00a0\u202f\'\u2019]');
final _codeBefore = RegExp(r'^([+-]?)(?:[A-Z]{3}|[€$£¥])');
final _codeAfter = RegExp(r'(?:[A-Z]{3}|[€$£¥])$');
final _inBrackets = RegExp(r'^\(.*\)$');
final _sign = RegExp(r'^[+-]|[+-]$');
final _digitsOnly = RegExp(r'^[0-9.,]*[0-9][0-9.,]*$');

/// The number without currency, spaces and sign, and the sign.
({String digits, bool negative})? _bareNumber(String raw) {
  var value = raw
      .trim()
      .replaceAll('\u2212', '-')
      .replaceAll(_spaces, '')
      .replaceFirstMapped(_codeBefore, (m) => m[1]!)
      .replaceFirst(_codeAfter, '');
  var negative = false;
  if (_inBrackets.hasMatch(value)) {
    negative = true;
    value = value.substring(1, value.length - 1);
  }
  final sign = _sign.firstMatch(value)?[0];
  if (sign != null) {
    negative = negative || sign == '-';
    value = value.startsWith(sign)
        ? value.substring(1)
        : value.substring(0, value.length - 1);
  }
  value = value.replaceFirst(RegExp(r'^[€$£¥]'), '');
  return _digitsOnly.hasMatch(value)
      ? (digits: value, negative: negative)
      : null;
}

/// The code or symbol an amount carries, if any.
String _currencyIn(String amount) =>
    RegExp(r'[A-Z]{3}|[€$£¥]').firstMatch(amount)?[0] ?? '';

/// Whether a code or symbol can stand for this currency; "$" does for every
/// dollar.
bool _namesCurrency(String name, String currency) =>
    name.toUpperCase() == currency ||
    (bankCurrencySymbols[currency] ?? currency).contains(name);

final _amounts = {
  for (final (mark, thousands, point) in [('.', ',', r'\.'), (',', r'\.', ',')])
    mark: RegExp(
      '^([0-9]{1,3}(?:$thousands[0-9]{3})+|[0-9]*)(?:$point([0-9]*))?\$',
    ),
};

/// An amount in cents, or `null` when it is not one in this notation.
int? parseBankAmount(String raw, String decimal) {
  final bare = _bareNumber(raw);
  if (bare == null) return null;
  final m = _amounts[decimal]!.firstMatch(bare.digits);
  if (m == null) return null;
  final fraction = (m[2] ?? '').replaceFirst(RegExp(r'0+$'), '');
  if (fraction.length > 2) return null;
  final whole = m[1]!.replaceAll(RegExp('[^0-9]'), '');
  if (whole.length > 12) return null;
  final cents =
      int.parse(whole.isEmpty ? '0' : whole) * 100 +
      int.parse(fraction.padRight(2, '0'));
  return bare.negative ? -cents : cents;
}

/// The decimal separator the values themselves prove; `null` when it has to
/// be asked.
String? _guessDecimal(List<String> values) {
  final seen = <String>{};
  var separators = false;
  for (final value in values) {
    final digits = _bareNumber(value)?.digits;
    if (digits == null || !digits.contains(RegExp('[.,]'))) continue;
    separators = true;
    final last = digits.lastIndexOf(RegExp('[.,]'));
    final mark = digits[last];
    final after = digits.length - last - 1;
    final other = mark == '.' ? ',' : '.';
    if (digits.contains(other) || after == 1 || after == 2) {
      seen.add(mark);
    } else if (digits.indexOf(mark) != last) {
      seen.add(other);
    }
  }
  if (seen.length == 1) return seen.first;
  // Whole numbers read the same either way.
  return separators ? null : '.';
}

// ----------------------------------------------------------------- mapping

const _exportHeader = [
  'Date',
  'Title',
  'Amount',
  'Category',
  'Subcategory',
  'Recurring',
  'Status',
  'Created by',
  'Currency',
];
final _exportCurrency = _exportHeader.indexOf('Currency');

/// Whether the file is an export of the budget itself. Those made before the
/// column of the currency lack only that last one.
bool isBudgetExport(List<String> header) => [
  _exportHeader,
  _exportHeader.sublist(0, _exportCurrency),
].any((own) => bankHeaderKey(header) == bankHeaderKey(own));

/// Date, amount and description: what a row is recognised by unless chosen
/// otherwise.
List<int> _defaultIdentity(BankMapping m) =>
    {m.date, m.amount, m.debit, m.credit, m.title}.nonNulls.toList()..sort();

List<String> _column(BankTable table, int index) => [
  for (final r in table.records) _at(r.cells, index).trim(),
];

bool _isCurrencyColumn(List<String> values) =>
    // Filled on some rows only, it is the original currency of a payment
    // abroad.
    values.isNotEmpty && values.every(bankCurrencies.contains);

final _twoLetters = RegExp(r'\p{L}{2}', unicode: true);

/// What can be told from the file alone. Everything else stays empty and is
/// asked.
BankMapping guessBankMapping(BankTable table) {
  if (isBudgetExport(table.header)) {
    final own = BankMapping(
      delimiter: table.delimiter,
      date: 0,
      title: 1,
      amount: 2,
      category: 3,
      subcategory: 4,
      status: 6,
      dateFormat: 'iso',
      decimal: '.',
      currency: table.header.length > _exportCurrency ? _exportCurrency : null,
    );
    return own.copyWith(identity: _defaultIdentity(own));
  }
  final filled = [
    for (var i = 0; i < table.header.length; i++)
      [
        for (final value in _column(table, i))
          if (value.isNotEmpty) value,
      ],
  ];
  double share(List<String> values, bool Function(String) test) =>
      values.isEmpty ? 0 : values.where(test).length / values.length;
  int? date;
  for (final (i, values) in filled.indexed) {
    if (share(values, _isDate) >= 0.8) {
      date = i;
      break;
    }
  }
  // The amount is never guessed. A debit column, a card statement that lists
  // purchases without a sign and a balance all look like a signed amount, a
  // reversal or an overdraft even brings the minus, and a wrong guess books
  // spending as income. It is asked once per format; the answer is saved.
  // Two columns of currencies are the account's and the original one; asked,
  // not guessed.
  final bookings = [
    for (final r in table.records)
      if (_isDate(_at(r.cells, date).trim())) r.cells,
  ];
  final currencies = [
    for (var i = 0; i < filled.length; i++)
      if (_isCurrencyColumn([for (final c in bookings) _at(c, i).trim()])) i,
  ];
  final currency = currencies.length == 1 ? currencies.single : null;
  int? title;
  var longest = -1.0;
  for (final (i, values) in filled.indexed) {
    if (i == date || i == currency) continue;
    // "3,50 EUR" is an amount, not a description.
    final letters = share(
      values,
      (v) => _twoLetters.hasMatch(v) && _bareNumber(v) == null,
    );
    if (letters < 0.5) continue;
    final length =
        values.fold(0, (sum, v) => sum + v.length) /
        (values.isEmpty ? 1 : values.length);
    if (length > longest) {
      title = i;
      longest = length;
    }
  }
  return _withNotation(
    table,
    BankMapping(
      delimiter: table.delimiter,
      date: date,
      title: title,
      currency: currency,
    ),
  );
}

/// Longer than the header only as far as the rows of the file usually are, or
/// by one field, and empty there.
bool _columnsFit(BankTable table, BankMapping m, List<String> cells) {
  final width = table.header.length;
  if (cells.length < width) return false;
  final extra = cells.sublist(width);
  // A stray separator pushes the last column out. Where no booking can do
  // without that column, the field pushed out would not be empty; anywhere
  // else (a balance, a note) it could be, and hide a wrong amount.
  final lastNeeded = [m.date, m.title, m.amount].contains(width - 1);
  final fits =
      extra.isEmpty ||
      cells.length == table.rowWidth ||
      (extra.length == 1 && lastNeeded);
  return fits && !extra.any((c) => c.trim().isNotEmpty);
}

/// The usual sign stands on at least this many bookings, and on this many
/// times as many as the other.
const _clearMajority = 3;

/// The usual sign of a debit or credit column, or `null` when it has to be
/// asked. A few amounts without a sign are read as the common way to write a
/// column, but do not prove it; a few with a minus can be a signed column or
/// refunds. Rows without a date (a total), and rows that cannot be read, have
/// no say.
({int? sign, bool shown}) _guessSign(
  BankTable table,
  BankMapping m,
  int index,
) {
  var plus = 0;
  var minus = 0;
  int? read(String raw) {
    if (m.decimal.isNotEmpty) return parseBankAmount(raw, m.decimal);
    final cents = parseBankAmount(raw, ',');
    return cents == null || cents == 0 ? parseBankAmount(raw, '.') : cents;
  }

  for (final (line: _, :cells) in table.records) {
    final day = _at(cells, m.date).trim();
    final cents = read(_at(cells, index));
    if (cents == null ||
        cents == 0 ||
        !_columnsFit(table, m, cells) ||
        !(m.dateFormat.isNotEmpty
            ? parseBankDate(day, m.dateFormat) != null
            : _isDate(day))) {
      continue;
    }
    cents < 0 ? minus++ : plus++;
  }
  if (minus == 0 && plus < _clearMajority) return (sign: 1, shown: false);
  final (more, fewer) = plus > minus ? (plus, minus) : (minus, plus);
  final clear = more >= _clearMajority * (fewer < 1 ? 1 : fewer);
  return (sign: clear ? (plus > minus ? 1 : -1) : null, shown: true);
}

/// Fills date format, decimal separator, signs and identity where they are
/// still open.
BankMapping _withNotation(BankTable table, BankMapping mapping) {
  var next = mapping;
  void read(BankNotation field, {required bool shown}) {
    next = next.copyWith(
      fromFile: [...next.fromFile, field],
      assumed: shown ? null : [...next.assumed, field],
    );
  }

  if (next.date case final date? when next.dateFormat.isEmpty) {
    next = next.copyWith(
      dateFormat: _guessDateFormat(_column(table, date)) ?? '',
    );
  }
  if (next.decimal.isEmpty) {
    final money = [next.amount, next.debit, next.credit].nonNulls;
    final values = [for (final c in money) ..._column(table, c)];
    if (money.isNotEmpty) {
      next = next.copyWith(decimal: _guessDecimal(values) ?? '');
    }
    // "-3" and "-5" read the same either way, "-1.500" in the next file does
    // not.
    if (next.decimal.isNotEmpty) {
      read(
        BankNotation.decimal,
        shown: values.any(
          (v) => _bareNumber(v)?.digits.contains(RegExp('[.,]')) ?? false,
        ),
      );
    }
  }
  for (final (index, known, field) in [
    (next.debit, next.debitSign, BankNotation.debitSign),
    (next.credit, next.creditSign, BankNotation.creditSign),
  ]) {
    if (index == null || known != null) continue;
    final (:sign, :shown) = _guessSign(table, next, index);
    next = field == BankNotation.debitSign
        ? next.copyWith(debitSign: () => sign)
        : next.copyWith(creditSign: () => sign);
    // Which rows can be read is open as long as one of these is.
    read(
      field,
      shown: shown && next.decimal.isNotEmpty && next.dateFormat.isNotEmpty,
    );
  }
  return next.identity.isEmpty
      ? next.copyWith(identity: _defaultIdentity(next))
      : next;
}

/// What still has to be chosen before rows can be read.
List<BankMissing> bankMissing(BankMapping m) => [
  if (m.date == null) BankMissing.date,
  if (m.amount == null && m.debit == null && m.credit == null)
    BankMissing.amount,
  if (m.title == null) BankMissing.title,
  if (m.dateFormat.isEmpty) BankMissing.dateFormat,
  if (m.decimal.isEmpty) BankMissing.decimal,
  if (m.debit != null && m.debitSign == null) BankMissing.debitSign,
  if (m.credit != null && m.creditSign == null) BankMissing.creditSign,
  if (m.identity.isEmpty) BankMissing.identity,
];

// -------------------------------------------------------------------- rows

/// A debit column takes money out and a credit column puts it in, whichever
/// sign the file usually writes there; a value with the other sign is a
/// reversal and goes the other way.
int? _rowCents(List<String> cells, BankMapping m) {
  if (m.amount case final amount?) {
    return parseBankAmount(_at(cells, amount), m.decimal);
  }
  final out = _at(cells, m.debit).trim();
  final into = _at(cells, m.credit).trim();
  if (out.isEmpty && into.isEmpty) return null;
  final debit = out.isEmpty ? 0 : parseBankAmount(out, m.decimal);
  final credit = into.isEmpty ? 0 : parseBankAmount(into, m.decimal);
  if (debit == null || credit == null) return null;
  if (debit != 0 && credit != 0) return null;
  return debit != 0
      ? -(m.debitSign ?? 1) * debit
      : (m.creditSign ?? 1) * credit;
}

/// The rows of [table] as they are imported, and those that cannot be.
///
/// [categoryKey] finds the key of a category named in the file, with the
/// cents of the row; `null` where there is none such. [currency] is the one
/// the entries will be in: an amount that names another one is not converted
/// but reported.
({List<BankRow> rows, List<BankFailedRow> failed}) mapBankRows(
  BankTable table,
  BankMapping m,
  String? Function(String value, int cents) categoryKey,
  String currency,
) {
  final rows = <BankRow>[];
  final failed = <BankFailedRow>[];
  final own = isBudgetExport(table.header);
  final above = table.passedOver.length;
  for (final (i, (:line, :cells)) in [
    ...table.passedOver,
    ...table.records,
  ].indexed) {
    String text(int? index) => _at(cells, index).trim();
    // The export puts a quote before text a spreadsheet would run; take it
    // off again.
    final raw = own
        ? text(m.title).replaceFirst(RegExp(r"^'(?=[=+\-@\t\r])"), '')
        : text(m.title);
    final description = raw.replaceAll(RegExp(r'\s*\n\s*'), ' ');
    final title =
        (description.length > _maxTitle
                ? description.substring(0, _maxTitle)
                : description)
            .trim();
    void fail(BankRowProblem problem) =>
        failed.add((line: line, problem: problem, title: title));

    if (i < above) {
      fail(BankRowProblem.above);
      continue;
    }
    if (!_columnsFit(table, m, cells)) {
      fail(BankRowProblem.columns);
      continue;
    }
    final date = parseBankDate(text(m.date), m.dateFormat);
    if (date == null) {
      fail(BankRowProblem.date);
      continue;
    }
    final cents = _rowCents(cells, m);
    if (cents == null) {
      fail(BankRowProblem.amount);
      continue;
    }
    final named = [
      text(m.currency),
      for (final index in [m.amount, m.debit, m.credit])
        _currencyIn(text(index)),
    ];
    if (named.any((n) => n.isNotEmpty && !_namesCurrency(n, currency))) {
      fail(BankRowProblem.currency);
      continue;
    }
    if (title.isEmpty) {
      fail(BankRowProblem.title);
      continue;
    }
    final rawCategory = text(m.category);
    final category = rawCategory.isEmpty ? '' : categoryKey(rawCategory, cents);
    if (category == null) {
      fail(BankRowProblem.category);
      continue;
    }
    String identity(int index) {
      if (index == m.date) return date;
      // In full, not as cut for the entry: the reference often stands at the
      // end.
      if (index == m.title) return description;
      if (index == m.amount || index == m.debit || index == m.credit) {
        final value = text(index);
        return value.isEmpty ? '' : '${parseBankAmount(value, m.decimal)}';
      }
      return text(index).replaceAll(RegExp(r'\s+'), ' ');
    }

    rows.add(
      BankRow(
        line: line,
        date: date,
        amount: cents,
        title: title,
        category: category,
        subcategory: category.isEmpty ? '' : text(m.subcategory),
        pending: text(m.status) == 'Expected',
        // With the currency it is booked in, not the column naming it:
        // choosing another column must not make the rows already imported new
        // ones.
        key: jsonEncode([currency, for (final i in m.identity) identity(i)]),
        namesCurrency: named.any(
          (n) => n == '€' || RegExp(r'^[A-Za-z]{3}$').hasMatch(n),
        ),
      ),
    );
  }
  return (rows: rows, failed: failed);
}

// ----------------------------------------------------- mappings kept and sent

/// A saved mapping travels as a small file, so households can hand one to
/// each other.
const _fileFormat = 'yuvomi-budget-mapping';

String bankMappingFile(List<String> header, BankMapping mapping) =>
    const JsonEncoder.withIndent('  ').convert({
      'format': _fileFormat,
      'version': 1,
      'header': header,
      'mapping': mapping.toJson(),
    });

/// A mapping from anywhere checked against the header it is applied to. What
/// it only assumed is open again.
BankMapping? _cleanMapping(Object? value, int width) {
  if (value is! Map) return null;
  final delimiter = value['delimiter'];
  if (delimiter is! String || !bankCsvDelimiters.contains(delimiter)) {
    return null;
  }
  final assumed = value['assumed'];
  Object? known(BankNotation field) =>
      assumed is List && assumed.contains(field.name)
      ? null
      : value[field.name];
  int? whole(Object? x) => x is num && x == x.truncate() ? x.toInt() : null;
  int? sign(Object? x) => switch (whole(x)) {
    1 => 1,
    -1 => -1,
    _ => null,
  };
  int? at(Object? x) => switch (whole(x)) {
    final index? when index >= 0 && index < width => index,
    _ => null,
  };
  final decimal = known(BankNotation.decimal);
  final dateFormat = value['dateFormat'];
  final identity = value['identity'];
  return BankMapping(
    delimiter: delimiter,
    date: at(value['date']),
    amount: at(value['amount']),
    debit: at(value['debit']),
    credit: at(value['credit']),
    title: at(value['title']),
    category: at(value['category']),
    subcategory: at(value['subcategory']),
    status: at(value['status']),
    currency: at(value['currency']),
    dateFormat: bankCsvDateFormats.contains(dateFormat)
        ? dateFormat as String
        : '',
    decimal: decimal == '.' || decimal == ',' ? decimal as String : '',
    debitSign: sign(known(BankNotation.debitSign)),
    creditSign: sign(known(BankNotation.creditSign)),
    identity: identity is List ? [for (final i in identity) ?at(i)] : const [],
  );
}

/// What the file told is open again: another column or notation can make it
/// tell something else.
BankMapping _withoutGuesses(BankMapping mapping) => mapping.copyWith(
  assumed: const [],
  fromFile: const [],
  decimal: mapping.fromFile.contains(BankNotation.decimal) ? '' : null,
  debitSign: mapping.fromFile.contains(BankNotation.debitSign)
      ? () => null
      : null,
  creditSign: mapping.fromFile.contains(BankNotation.creditSign)
      ? () => null
      : null,
);

/// The [index] picked for a [role], `null` for none, and what follows from
/// it.
BankMapping assignBankColumn(
  BankTable table,
  BankMapping mapping,
  BankColumn role,
  int? index,
) {
  final ownIdentity =
      mapping.identity.join(',') != _defaultIdentity(mapping).join(',');
  var next = _withoutGuesses(mapping);
  next = switch (role) {
    BankColumn.date => next.copyWith(date: () => index, dateFormat: ''),
    BankColumn.title => next.copyWith(title: () => index),
    BankColumn.category => next.copyWith(category: () => index),
    BankColumn.currency => next.copyWith(currency: () => index),
    // One column of sums or a pair, never both.
    BankColumn.amount => next.copyWith(
      amount: () => index,
      debit: index == null ? null : () => null,
      credit: index == null ? null : () => null,
    ),
    BankColumn.debit => next.copyWith(
      debit: () => index,
      debitSign: () => null,
      amount: index == null ? null : () => null,
    ),
    BankColumn.credit => next.copyWith(
      credit: () => index,
      creditSign: () => null,
      amount: index == null ? null : () => null,
    ),
  };
  // Fields the person picked themselves stay.
  if (!ownIdentity) next = next.copyWith(identity: const []);
  return _withNotation(table, next);
}

/// A notation the person picked: from now on it is known, and what the file
/// told without it is read again.
BankMapping chooseBankDateFormat(
  BankTable table,
  BankMapping mapping,
  String format,
) =>
    _withNotation(table, _withoutGuesses(mapping).copyWith(dateFormat: format));

/// See [chooseBankDateFormat].
BankMapping chooseBankDecimal(
  BankTable table,
  BankMapping mapping,
  String decimal,
) => _withNotation(table, _withoutGuesses(mapping).copyWith(decimal: decimal));

/// See [chooseBankDateFormat]; [sign] is 1 or -1, [debit] the column it is
/// for.
BankMapping chooseBankSign(
  BankTable table,
  BankMapping mapping,
  int? sign, {
  required bool debit,
}) {
  final open = _withoutGuesses(mapping);
  return _withNotation(
    table,
    debit
        ? open.copyWith(debitSign: () => sign)
        : open.copyWith(creditSign: () => sign),
  );
}

/// A file read with the mapping it is known by.
typedef BankFile = ({BankTable table, BankMapping mapping, bool recognised});

/// A saved mapping first: a person made it for exactly this header. Otherwise
/// what the file tells. With a [delimiter] the person picked, only that.
BankFile readBankFile(
  String text,
  List<BankSavedMapping> saved, [
  String? delimiter,
]) {
  for (final entry in delimiter == null ? saved : const <BankSavedMapping>[]) {
    final Object? header;
    try {
      header = jsonDecode(entry.headerKey);
    } on FormatException {
      continue;
    }
    if (header is! List) continue;
    final stored = _cleanMapping(entry.mapping, header.length);
    if (stored == null) continue;
    final table = readBankTable(text, stored.delimiter);
    if (bankHeaderKey(table.header) == entry.headerKey) {
      return (
        table: table,
        mapping: _withNotation(table, stored),
        recognised: true,
      );
    }
  }
  final table = readBankTable(text, delimiter);
  return (
    table: table,
    mapping: guessBankMapping(table),
    recognised: isBudgetExport(table.header),
  );
}

/// Why a mapping file is of no use here.
enum BankMappingProblem { invalid, otherFormat }

/// The mapping of the file [content] somebody handed over, applied to [text],
/// or why it cannot be.
({BankFile? file, BankMappingProblem? problem}) loadBankMapping(
  String content,
  String text,
  BankTable table,
) {
  const invalid = (file: null, problem: BankMappingProblem.invalid);
  final Object? data;
  try {
    data = jsonDecode(content);
  } on FormatException {
    return invalid;
  }
  if (data is! Map) return invalid;
  final header = data['header'];
  if (data['format'] != _fileFormat || header is! List) return invalid;
  // The separator the mapping was made with decides what the header is.
  final made = data['mapping'];
  final delimiter = made is Map ? made['delimiter'] : null;
  final other = bankCsvDelimiters.contains(delimiter)
      ? readBankTable(text, delimiter as String)
      : table;
  if (bankHeaderKey([for (final cell in header) '$cell']) !=
      bankHeaderKey(other.header)) {
    return (file: null, problem: BankMappingProblem.otherFormat);
  }
  final read = _cleanMapping(made, other.header.length);
  if (read == null) return invalid;
  return (
    file: (table: other, mapping: _withNotation(other, read), recognised: true),
    problem: null,
  );
}

// ------------------------------------------------------------------ import

/// What is sent to book [rows] on [account].
Map<String, Object?> bankImportBody(
  int? account,
  List<String> header,
  BankMapping mapping,
  List<BankRow> rows,
) => {
  'account_id': account,
  'header_key': bankHeaderKey(header),
  'mapping': mapping.toJson(),
  'rows': [for (final row in rows) row.toJson()],
};

/// What became of the rows of a file.
class BankImportResult {
  const BankImportResult({
    required this.imported,
    this.skipped = const [],
    this.failed = const [],
  });

  final int imported;

  /// The rows that were there already.
  final List<({int line, String title})> skipped;
  final List<BankFailedRow> failed;

  int get total => imported + skipped.length + failed.length;

  /// With the rows the app itself could not read, which were never sent.
  BankImportResult withUnread(List<BankFailedRow> unread) => BankImportResult(
    imported: imported,
    skipped: skipped,
    failed: [...unread, ...failed],
  );

  static BankImportResult? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final imported = json['imported'];
    if (imported is! int) return null;
    Iterable<Map<String, dynamic>> list(Object? rows) =>
        rows is List ? rows.whereType<Map<String, dynamic>>() : const [];
    int line(Object? value) => value is int ? value : 0;
    String title(Object? value) => value is String ? value : '';
    return BankImportResult(
      imported: imported,
      skipped: [
        for (final row in list(json['skipped']))
          (line: line(row['line']), title: title(row['title'])),
      ],
      failed: [
        for (final row in list(json['failed']))
          (
            line: line(row['line']),
            problem: BankRowProblem.named(row['problem']),
            title: title(row['title']),
          ),
      ],
    );
  }
}
