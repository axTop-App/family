// A contact as a vCard: written from what the device holds, and read from
// a file into what the server takes for a new contact.

import 'dart:convert';

import '../areas/day_keys.dart';
import 'contact_draft.dart';
import 'contacts.dart';

/// The kinds of file a vCard comes as.
const vcardMimeTypes = ['text/x-vcard', 'text/vcard', 'text/directory'];

/// The kind the app gives the vCard it writes.
const vcardMime = 'text/x-vcard';

/// The most contacts the app takes from one file.
const contactImportMax = 500;

/// Whether a file called [name], of the kind [mime], is a vCard.
bool isVCardFile(String name, String? mime) =>
    vcardMimeTypes.contains(mime?.split(';').first.trim().toLowerCase()) ||
    name.trim().toLowerCase().endsWith('.vcf');

/// Whether [text] is a card: shared as text by an app that hands over
/// no file.
bool isVCardText(String text) =>
    text.trimLeft().toUpperCase().startsWith('BEGIN:VCARD');

// ---------------------------------------------------------------------
// Writing
// ---------------------------------------------------------------------

String _escape(String value) => value
    .replaceAll(r'\', r'\\')
    .replaceAll(RegExp(r'\r\n?|\n'), r'\n')
    .replaceAll(',', r'\,')
    .replaceAll(';', r'\;');

const _phoneTypes = {
  'cell': 'CELL',
  'mobile': 'CELL',
  'home': 'HOME',
  'work': 'WORK',
  'fax': 'FAX',
  'pager': 'PAGER',
};

const _placeTypes = {'home': 'HOME', 'work': 'WORK'};

final _plainLabel = RegExp(r'^[A-Za-z0-9-]+$');

/// The types of an entry called [label], as `;TYPE=…`: the kind vCard has
/// for the label, or the label itself as a kind of its own where it is
/// written plainly enough. Any other label goes along in a line of its own
/// (see [_labelled]).
String _types(
  String? label,
  Map<String, String> known, {
  bool preferred = false,
}) {
  final own = label?.trim() ?? '';
  final types = [
    if (known[own.toLowerCase()] case final type?)
      type
    else if (_plainLabel.hasMatch(own))
      'X-$own',
    if (preferred) 'PREF',
  ];
  return types.isEmpty ? '' : ';TYPE=${types.join(',')}';
}

/// The lines of an entry: a label vCard has no type for stands in a line
/// of its own that a group ties to the entry, as Apple writes it.
List<String> _labelled(String line, String? label, bool known, int group) {
  final own = (label ?? '').replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
  if (own.isEmpty || known) return [line];
  return ['item$group.$line', 'item$group.X-ABLabel:${_escape(own)}'];
}

bool _hasType(String? label, Map<String, String> known) {
  final own = label?.trim() ?? '';
  return known.containsKey(own.toLowerCase()) || _plainLabel.hasMatch(own);
}

String _two(int number) => number.toString().padLeft(2, '0');

/// [contact] as a vCard of version 3.0, with everything the device holds
/// of it. A birthday without a year is written the way Apple does, which
/// the server reads as well.
String writeVCard(Contact contact) {
  final lines = ['BEGIN:VCARD', 'VERSION:3.0', 'FN:${_escape(contact.name)}'];
  if (contact.firstName != null || contact.lastName != null) {
    final parts = [
      contact.lastName,
      contact.firstName,
      contact.middleName,
      contact.prefix,
      contact.suffix,
    ];
    lines.add('N:${parts.map((part) => _escape(part ?? '')).join(';')}');
  } else {
    lines.add('N:${_escape(contact.name)};;;;');
  }
  if (contact.organization case final organization?) {
    lines.add('ORG:${_escape(organization)}');
  }
  if (contact.jobTitle case final title?) lines.add('TITLE:${_escape(title)}');
  var group = 0;
  for (final (index, phone) in contact.phones.indexed) {
    final types = _types(
      phone.label,
      _phoneTypes,
      preferred: index == 0 && contact.phones.length > 1,
    );
    lines.addAll(
      _labelled(
        'TEL$types:${_escape(phone.value)}',
        phone.label,
        _hasType(phone.label, _phoneTypes),
        ++group,
      ),
    );
  }
  for (final (index, email) in contact.emails.indexed) {
    // Without the type "internet": the contacts of Android would take it
    // for what the address is called.
    final types = _types(
      email.label,
      _placeTypes,
      preferred: index == 0 && contact.emails.length > 1,
    );
    lines.addAll(
      _labelled(
        'EMAIL$types:${_escape(email.value)}',
        email.label,
        _hasType(email.label, _placeTypes),
        ++group,
      ),
    );
  }
  if (contact.structuredAddresses) {
    for (final address in contact.addresses) {
      final parts = [
        address.street,
        address.city,
        address.state,
        address.postalCode,
        address.country,
      ];
      lines.addAll(
        _labelled(
          'ADR${_types(address.label, _placeTypes)}:;;'
          '${parts.map((part) => _escape(part ?? '')).join(';')}',
          address.label,
          _hasType(address.label, _placeTypes),
          ++group,
        ),
      );
    }
  } else if (contact.plainAddress case final address?) {
    // The whole text in the place of the street, as the server writes it.
    lines.add('ADR:;;${_escape(address)};;;;');
  }
  if (contact.website case final website?) {
    lines.add('URL:${website.replaceAll(RegExp(r'[\r\n]+'), ' ')}');
  }
  if (contact.birthday case final day?) {
    lines.add(
      contact.birthdayYearUnknown
          ? 'BDAY;X-APPLE-OMIT-YEAR=1604:1604-${_two(day.month)}-${_two(day.day)}'
          : 'BDAY:${dayKey(day)}',
    );
  }
  if (contact.notes case final notes?) lines.add('NOTE:${_escape(notes)}');
  lines
    ..add('CATEGORIES:${_escape(contact.category)}')
    ..add('END:VCARD');
  return '${lines.join('\r\n')}\r\n';
}

/// What the file of [contact]'s vCard is called.
String vcardFileName(Contact contact) {
  final kept = contact.name
      .replaceAll(RegExp(r'[^\p{L}\p{N} .-]', unicode: true), '_')
      .trim();
  var name = String.fromCharCodes(kept.runes.take(80)).trim();
  if (name.replaceAll(RegExp(r'[_ .-]'), '').isEmpty) name = 'contact';
  return '$name.vcf';
}

// ---------------------------------------------------------------------
// Reading
// ---------------------------------------------------------------------

/// The text of a vCard file: UTF-8, UTF-16 where the file starts with its
/// mark, and otherwise the old encoding of western Europe, which older
/// phones and Outlook write without saying so.
String decodeVCard(List<int> bytes) {
  if (bytes.length >= 2) {
    final little = bytes[0] == 0xFF && bytes[1] == 0xFE;
    if (little || (bytes[0] == 0xFE && bytes[1] == 0xFF)) {
      return String.fromCharCodes([
        for (var i = 2; i + 1 < bytes.length; i += 2)
          little ? bytes[i] | bytes[i + 1] << 8 : bytes[i] << 8 | bytes[i + 1],
      ]);
    }
  }
  String text;
  try {
    text = utf8.decode(bytes);
  } on FormatException {
    text = latin1.decode(bytes);
  }
  return text.startsWith('﻿') ? text.substring(1) : text;
}

/// A contact read from a vCard.
class VCardContact {
  const VCardContact(this.draft, {this.fitted = false});

  final ContactDraft draft;

  /// Something of the card was cut or left out, because the server would
  /// not take it.
  final bool fitted;
}

/// What a vCard file holds.
class VCardFile {
  const VCardFile({
    this.contacts = const [],
    this.nameless = 0,
    this.more = false,
  });

  final List<VCardContact> contacts;

  /// How many cards carry no name and are left out.
  final int nameless;

  /// The file holds more contacts than the app takes at once.
  final bool more;
}

/// A category of the household as a card may name it.
typedef VCardCategory = ({String key, String name});

final _quotedPrintable = RegExp(
  r'(?:^|;)(?:ENCODING=(?:QUOTED-PRINTABLE|QP)|QUOTED-PRINTABLE)(?:;|$)',
  caseSensitive: false,
);
final _softBreak = RegExp(r'=[ \t]*$');

/// The lines of [text] as they are meant: a value in quoted-printable that
/// runs over several lines drawn together, and so every line that goes on
/// in the next one.
List<String> _unfold(String text) {
  final raw = text.split(RegExp(r'\r\n|\r|\n'));
  final lines = <String>[];
  StringBuffer? open;
  for (var i = 0; i < raw.length; i++) {
    var line = raw[i];
    final colon = line.indexOf(':');
    if (colon > 0 && _quotedPrintable.hasMatch(line.substring(0, colon))) {
      while (_softBreak.hasMatch(line) && i + 1 < raw.length) {
        line = line.replaceFirst(_softBreak, '') + raw[i + 1];
        i++;
      }
    }
    if (open != null && (line.startsWith(' ') || line.startsWith('\t'))) {
      open.write(line.substring(1));
    } else {
      if (open != null) lines.add(open.toString());
      open = StringBuffer(line);
    }
  }
  if (open != null) lines.add(open.toString());
  return lines;
}

/// The cards among [lines], each without its first and last line. A text
/// without those is one card.
List<List<String>> _cards(List<String> lines) {
  final cards = <List<String>>[];
  List<String>? open;
  var marked = false;
  for (final line in lines) {
    switch (line.trim().toUpperCase()) {
      case 'BEGIN:VCARD':
        marked = true;
        open = [];
      case 'END:VCARD':
        if (open != null) cards.add(open);
        open = null;
      default:
        open?.add(line);
    }
  }
  // A file that was cut off in its last card.
  if (open != null && open.isNotEmpty) cards.add(open);
  if (marked) return cards;
  final all = [
    for (final line in lines)
      if (line.trim().isNotEmpty) line,
  ];
  return all.isEmpty ? const [] : [all];
}

typedef _Property = ({
  String? group,
  String name,
  List<String> params,
  String value,
});

/// One line of a card: its name without a group before it, what stands
/// between the name and the colon, and the value with quoted-printable
/// read.
_Property? _property(String line) {
  final head = <String>[];
  final part = StringBuffer();
  var quoted = false;
  var colon = -1;
  for (var i = 0; i < line.length; i++) {
    final sign = line[i];
    if (sign == '"') {
      quoted = !quoted;
      part.write(sign);
    } else if (!quoted && sign == ';') {
      head.add(part.toString());
      part.clear();
    } else if (!quoted && sign == ':') {
      colon = i;
      break;
    } else {
      part.write(sign);
    }
  }
  if (colon < 0) return null;
  head.add(part.toString());
  var name = head.first.trim();
  final dot = name.lastIndexOf('.');
  final group = dot > 0 ? name.substring(0, dot).toLowerCase() : null;
  if (dot >= 0) name = name.substring(dot + 1);
  if (name.isEmpty) return null;
  final params = head.sublist(1);
  var value = line.substring(colon + 1).trim();
  if (_quotedPrintable.hasMatch(params.join(';'))) {
    value = _decodeQuotedPrintable(value, _charsetOf(params));
  }
  return (group: group, name: name.toUpperCase(), params: params, value: value);
}

String _charsetOf(List<String> params) {
  for (final param in params) {
    final match = RegExp(
      r'^\s*CHARSET=(.+)$',
      caseSensitive: false,
    ).firstMatch(param);
    if (match != null) return match[1]!.trim().toLowerCase();
  }
  return 'utf-8';
}

const _latin = {'iso-8859-1', 'iso_8859-1', 'latin1', 'windows-1252', 'cp1252'};

int? _hex(int unit) => switch (unit) {
  >= 0x30 && <= 0x39 => unit - 0x30,
  >= 0x41 && <= 0x46 => unit - 0x37,
  >= 0x61 && <= 0x66 => unit - 0x57,
  _ => null,
};

String _decodeQuotedPrintable(String value, String charset) {
  final bytes = <int>[];
  for (var i = 0; i < value.length; i++) {
    final unit = value.codeUnitAt(i);
    if (unit == 0x3D && i + 2 < value.length) {
      final high = _hex(value.codeUnitAt(i + 1));
      final low = _hex(value.codeUnitAt(i + 2));
      if (high != null && low != null) {
        bytes.add(high * 16 + low);
        i += 2;
        continue;
      }
    }
    bytes.add(unit & 0xFF);
  }
  return _latin.contains(charset)
      ? latin1.decode(bytes)
      : utf8.decode(bytes, allowMalformed: true);
}

final _escaped = RegExp(r'\\([\\,;nN])');

String _unescape(String value) => value.replaceAllMapped(
  _escaped,
  (match) => switch (match[1]) {
    'n' || 'N' => '\n',
    final sign => sign!,
  },
);

/// [value] taken apart at every [separator] that is not written with a
/// backslash before it.
List<String> _split(String value, String separator) {
  final parts = <String>[];
  final part = StringBuffer();
  for (var i = 0; i < value.length; i++) {
    final sign = value[i];
    if (sign == r'\' && i + 1 < value.length) {
      part
        ..write(sign)
        ..write(value[i + 1]);
      i++;
    } else if (sign == separator) {
      parts.add(part.toString());
      part.clear();
    } else {
      part.write(sign);
    }
  }
  parts.add(part.toString());
  return parts;
}

// What stands where a type does and says nothing about what the entry is
// for.
const _noLabel = {
  'voice',
  'internet',
  'other',
  'msg',
  'text',
  'quoted-printable',
  'base64',
  '7bit',
  '8bit',
};

/// What a number or an address is for, and whether the card prefers it:
/// the first type that says something, `x-…` as the card writes it without
/// those two signs.
({String? label, bool preferred}) _kind(List<String> params) {
  String? label;
  var preferred = false;
  for (final param in params) {
    final equals = param.indexOf('=');
    final key = equals < 0 ? '' : param.substring(0, equals).trim();
    if (key.toUpperCase() == 'PREF') {
      preferred = true;
      continue;
    }
    if (equals >= 0 && key.toUpperCase() != 'TYPE') continue;
    final types = param.substring(equals + 1).replaceAll('"', '').split(',');
    for (final type in types) {
      final written = type.trim();
      final lower = written.toLowerCase();
      if (lower == 'pref') {
        preferred = true;
      } else if (label == null &&
          lower.isNotEmpty &&
          !_noLabel.contains(lower)) {
        label = lower.startsWith('x-') && lower.length > 2
            ? written.substring(2)
            : lower;
      }
    }
  }
  return (label: label, preferred: preferred);
}

/// An address as it is written on a letter. The card has it as post box,
/// addition, street, town, region, postal code and country.
String? _address(String value) {
  final parts = [for (final part in _split(value, ';')) _unescape(part).trim()];
  String at(int index) => index < parts.length ? parts[index] : '';
  final town = [at(5), at(3)].where((part) => part.isNotEmpty).join(' ');
  final lines = [
    at(0),
    at(1),
    at(2),
    town,
    at(4),
    at(6),
  ].where((part) => part.isNotEmpty);
  return lines.isEmpty ? null : lines.join('\n');
}

/// The year a birthday stands in whose year nobody knows.
const _noYear = 2000;

final _withTime = RegExp(r'^(\d{4}-?\d{2}-?\d{2}|--\d{2}-?\d{2})T\d');
final _yearless = RegExp(r'^--(\d{2})-?(\d{2})$');
final _omitYear = RegExp(
  r'(?:^|;)X-APPLE-OMIT-YEAR=(\d{4})(?:;|$)',
  caseSensitive: false,
);

/// The day a card names as a birthday, with [params] as they stand between
/// the name of the line and its colon; `null` where it names none. A time
/// is left off without reckoning: a birthday is a day of the calendar.
/// Without a year (`--0315`, or the year 1604 as Apple writes it) the day
/// stands in a leap year, so that the 29th of February holds.
({DateTime day, bool yearUnknown})? readVCardBirthday(
  String value, [
  String params = '',
]) {
  ({DateTime day, bool yearUnknown})? withoutYear(String month, String day) {
    final found = parseDayKey('$_noYear-$month-$day');
    return found == null ? null : (day: found, yearUnknown: true);
  }

  final written = value.trim();
  final date = _withTime.firstMatch(written)?[1] ?? written;
  final yearless = _yearless.firstMatch(date);
  if (yearless != null) return withoutYear(yearless[1]!, yearless[2]!);

  final digits = date.replaceAll(RegExp(r'[^\d-]'), '');
  final String key;
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(digits)) {
    key = digits;
  } else if (RegExp(r'^\d{8}$').hasMatch(digits)) {
    key =
        '${digits.substring(0, 4)}-${digits.substring(4, 6)}-'
        '${digits.substring(6, 8)}';
  } else if (RegExp(r'^\d{4}$').hasMatch(digits)) {
    key = '$digits-01-01';
  } else {
    return null;
  }
  final year = key.substring(0, 4);
  if (_omitYear.firstMatch(params)?[1] == year || year == '1604') {
    return withoutYear(key.substring(5, 7), key.substring(8, 10));
  }
  final day = parseDayKey(key);
  return day == null ? null : (day: day, yearUnknown: false);
}

String _cut(String text, int max) =>
    text.length <= max ? text : text.substring(0, max).trimRight();

String _without(String value, String scheme) =>
    value.toLowerCase().startsWith(scheme)
    ? value.substring(scheme.length).trim()
    : value;

/// The contact one card describes, fitted to what the server takes; `null`
/// for a card without a name, a company and an e-mail address.
VCardContact? _read(List<String> card, List<VCardCategory> categories) {
  String? formatted;
  String? company;
  List<String>? parts;
  String? address;
  String? notes;
  String? named;
  ({DateTime day, bool yearUnknown})? birthday;
  var sawBirthday = false;
  final phones = <({ContactEntry entry, bool preferred})>[];
  final emails = <({ContactEntry entry, bool preferred})>[];
  var fitted = false;

  // What an entry is called where its group has a line for that. Apple
  // writes its own names as `_$!<Home>!$_`.
  final labels = <String, String>{};
  for (final line in card) {
    final property = _property(line);
    if (property == null || property.name != 'X-ABLABEL') continue;
    final written = _unescape(property.value).trim();
    final apple = RegExp(r'^_\$!<(.+)>!\$_$').firstMatch(written)?[1];
    final label = apple?.toLowerCase() ?? written;
    if (property.group case final group? when label.isNotEmpty) {
      labels[group] = switch (label) {
        'mobile' => 'cell',
        _ => label,
      };
    }
  }

  String cut(String text, int max) {
    if (text.length <= max) return text;
    fitted = true;
    return _cut(text, max);
  }

  for (final line in card) {
    final property = _property(line);
    if (property == null) continue;
    final value = property.value;
    switch (property.name) {
      case 'FN':
        formatted ??= _unescape(value).trim();
      case 'ORG':
        // The company, and behind it its departments.
        company ??= _unescape(_split(value, ';').first).trim();
      case 'N':
        parts ??= [
          for (final part in _split(value, ';')) _unescape(part).trim(),
        ];
      case 'TEL':
        final number = _without(_unescape(value).trim(), 'tel:');
        if (number.isEmpty) break;
        if (number.length > contactPhoneMax) {
          fitted = true;
          break;
        }
        final kind = _kind(property.params);
        phones.add((
          entry: ContactEntry(
            number,
            label: switch (labels[property.group] ?? kind.label) {
              null => null,
              final label => cut(label, contactLabelMax),
            },
          ),
          preferred: kind.preferred,
        ));
      case 'EMAIL':
        final mail = _without(_unescape(value).trim(), 'mailto:');
        if (mail.isEmpty) break;
        if (!contactEmailValid(mail) || mail.length > contactEmailMax) {
          fitted = true;
          break;
        }
        final kind = _kind(property.params);
        emails.add((
          entry: ContactEntry(
            mail,
            label: switch (labels[property.group] ?? kind.label) {
              null => null,
              final label => cut(label, contactLabelMax),
            },
          ),
          preferred: kind.preferred,
        ));
      case 'ADR':
        address ??= _address(value);
      case 'NOTE':
        if (notes == null && _unescape(value).trim().isNotEmpty) {
          notes = _unescape(value).trim();
        }
      case 'BDAY':
        if (!sawBirthday) {
          sawBirthday = true;
          birthday = readVCardBirthday(
            _unescape(value),
            property.params.join(';'),
          );
        }
      case 'CATEGORIES':
        named ??= _unescape(value);
    }
  }

  String part(int index) =>
      parts != null && index < parts.length ? parts[index] : '';
  var first = cut(part(1), contactNameMax);
  var middle = cut(part(2), contactNameMax);
  var last = cut(part(0), contactNameMax);
  final prefix = cut(part(3), contactNamePartMax);
  final suffix = cut(part(4), contactNamePartMax);
  if (first.isEmpty && middle.isEmpty && last.isEmpty) {
    // Known by one name only: all of it stands as the last name.
    last = cut(formatted ?? '', contactNameMax);
    // A company or a remembered address, as Google writes them without one.
    if (last.isEmpty) last = cut(company ?? '', contactNameMax);
    if (last.isEmpty && emails.isNotEmpty) {
      last = _cut(emails.first.entry.value, contactNameMax);
    }
    if (last.isEmpty) return null;
  }
  final name = [first, middle, last].where((p) => p.isNotEmpty).join(' ');
  if (name.length > contactNameMax) {
    fitted = true;
    first = '';
    middle = '';
    last = _cut(name, contactNameMax);
  }

  // The number the card prefers is the main one.
  List<ContactEntry> listed(
    List<({ContactEntry entry, bool preferred})> entries,
  ) {
    final ordered = [
      for (final one in entries)
        if (one.preferred) one.entry,
      for (final one in entries)
        if (!one.preferred) one.entry,
    ];
    if (ordered.length <= contactEntriesMax) return ordered;
    fitted = true;
    return ordered.sublist(0, contactEntriesMax);
  }

  var category = otherCategory;
  final wanted = (named ?? '').toLowerCase();
  if (wanted.isNotEmpty) {
    for (final known in categories) {
      final key = known.key.toLowerCase();
      final label = known.name.trim().toLowerCase();
      if (wanted.contains(key) ||
          (label.isNotEmpty && wanted.contains(label))) {
        category = known.key;
        break;
      }
    }
  }

  return VCardContact(
    ContactDraft(
      firstName: first,
      middleName: middle,
      lastName: last,
      prefix: prefix,
      suffix: suffix,
      category: category,
      phones: listed(phones),
      emails: listed(emails),
      address: cut(address ?? '', contactTextMax),
      birthday: birthday?.day,
      birthdayYearUnknown: birthday?.yearUnknown ?? false,
      notes: cut(notes ?? '', contactTextMax),
    ),
    fitted: fitted,
  );
}

/// The contacts in the [text] of a vCard file of version 2.1, 3.0 or 4.0,
/// at most [max] of them. A card names its category by the key or the name
/// of one of [categories]; every other contact counts among the others.
VCardFile readVCards(
  String text, {
  List<VCardCategory> categories = const [],
  int max = contactImportMax,
}) {
  final contacts = <VCardContact>[];
  var nameless = 0;
  var more = false;
  for (final card in _cards(_unfold(text))) {
    final contact = _read(card, categories);
    if (contact == null) {
      nameless++;
    } else if (contacts.length >= max) {
      more = true;
      break;
    } else {
      contacts.add(contact);
    }
  }
  return VCardFile(contacts: contacts, nameless: nameless, more: more);
}

// ---------------------------------------------------------------------
// Already there
// ---------------------------------------------------------------------

String _plain(String? text) =>
    (text ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

final _lastFirst = RegExp(r'^([^,]+),\s*(.+)$');

/// The ways a name may be written and still be the same: as shown, turned
/// round where it reads "Last, First", and its two parts in both orders.
Set<String> nameVariants(String name, {String? firstName, String? lastName}) {
  final variants = <String>{};
  final shown = _plain(name);
  if (shown.isNotEmpty) {
    variants.add(shown);
    final turned = _lastFirst.firstMatch(shown);
    if (turned != null) variants.add(_plain('${turned[2]} ${turned[1]}'));
  }
  final first = _plain(firstName);
  final last = _plain(lastName);
  if (first.isNotEmpty || last.isNotEmpty) {
    variants
      ..add(_plain('$first $last'))
      ..add(_plain('$last $first'));
  }
  return variants..remove('');
}

/// Every way the names of [contacts] may be written.
Set<String> namesOf(Iterable<Contact> contacts) => {
  for (final contact in contacts)
    ...nameVariants(
      contact.name,
      firstName: contact.firstName,
      lastName: contact.lastName,
    ),
};

/// Whether a contact called like [draft] is among [names].
bool nameKnown(ContactDraft draft, Set<String> names) => nameVariants(
  draft.name,
  firstName: draft.firstName,
  lastName: draft.lastName,
).any(names.contains);
