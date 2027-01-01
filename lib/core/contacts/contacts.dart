// The contacts of the household as the device shows them: rows of the
// server read into contacts and categories, their order and the search.

import '../areas/day_keys.dart';

/// The name of the area, on the server and in the rows on the device.
const contactsArea = 'contacts';

/// Where the device keeps how the household names its contacts
/// (`contact_name_order`, since v2.104.0): [givenNameFirst] or
/// [familyNameFirst]; missing where the server has no choice.
const contactNameOrderKey = 'contact_name_order';
const givenNameFirst = 'given_first';
const familyNameFirst = 'family_first';

/// How many contacts a run reads one by one for their numbers, addresses
/// and e-mail addresses.
const contactDetailsPerRun = 60;

/// The category a contact counts in whose own is not known.
const otherCategory = 'misc';

// Pictures and what only the sync of an address book needs.
const _notKept = [
  'photo',
  'family_avatar_data',
  'carddav_account_id',
  'carddav_uid',
  'carddav_addressbook_url',
  'carddav_origin',
];

const _lists = ['phones', 'emails', 'addresses'];

/// What tells one row of the area apart: a category or a contact.
String? contactRowId(Map<String, dynamic> row) {
  final key = row['key'];
  if (key is String && key.isNotEmpty) return 'category:$key';
  final id = row['id'];
  return id is int ? '$id' : null;
}

/// A contact as the device keeps it: the row of the list, with the numbers,
/// e-mail addresses and addresses of [details] where they were read.
Map<String, dynamic> contactRow(
  Map<String, dynamic> listed, {
  Map<String, dynamic>? details,
}) {
  final row = {...listed};
  _notKept.forEach(row.remove);
  if (details != null) {
    for (final list in _lists) {
      final entries = details[list];
      row[list] = entries is List ? entries : const <Object>[];
    }
  }
  return row;
}

/// Whether [row] carries what only the contact itself tells.
bool contactHasDetails(Map<String, dynamic> row) => row['phones'] is List;

/// The lists of [held] put onto [listed], for a contact that has not
/// changed since they were read.
Map<String, dynamic> contactRowKeeping(
  Map<String, dynamic> listed,
  Map<String, dynamic> held,
) => contactRow(listed, details: held);

class ContactCategory {
  const ContactCategory({required this.key, this.name, this.color, this.icon});

  final String key;

  /// The name the household gave it; `null` for the built-in ones, which
  /// the app names itself.
  final String? name;

  /// One of the tones of the server ([contactCategoryColors]), or `null`
  /// for none.
  final String? color;

  /// A name of the Lucide set.
  final String? icon;

  /// Whether the name comes from the app, in its language. Once somebody
  /// gives the category a name of their own, that holds in every language.
  bool get translated => name == null;

  static ContactCategory? fromRow(Map<String, dynamic> row) {
    final key = row['key'];
    if (key is! String || key.isEmpty) return null;
    return ContactCategory(
      key: key,
      name: _text(row['name']),
      color: _text(row['color']),
      icon: _text(row['icon']),
    );
  }
}

/// The tones a category can take, as the server names them. It accepts no
/// others.
const contactCategoryColors = [
  'var(--color-success)',
  'var(--color-warning)',
  'var(--color-accent)',
  'var(--module-budget)',
  'var(--module-meals)',
  'var(--color-danger)',
  'var(--color-text-secondary)',
];

/// The label the web app files an entry under that has none of its own.
const noEntryLabel = 'other';

/// A number or an e-mail address with what it is for.
class ContactEntry {
  const ContactEntry(this.value, {this.label});

  final String value;
  final String? label;

  static ContactEntry? _of(Object? entry) {
    if (entry is! Map) return null;
    final value = _text(entry['value']);
    final label = _text(entry['label']);
    return value == null
        ? null
        : ContactEntry(value, label: label == noEntryLabel ? null : label);
  }
}

class ContactAddress {
  const ContactAddress(
    this.lines, {
    this.label,
    this.street,
    this.city,
    this.state,
    this.postalCode,
    this.country,
  });

  /// The address as it is written on a letter, line by line.
  final List<String> lines;
  final String? label;

  /// The parts the server keeps it in; none for an address that is one
  /// text.
  final String? street;
  final String? city;
  final String? state;
  final String? postalCode;
  final String? country;

  static ContactAddress? _of(Object? entry) {
    if (entry is! Map) return null;
    final city = [?_text(entry['postalCode']), ?_text(entry['city'])].join(' ');
    final lines = [
      ?_text(entry['street']),
      if (city.isNotEmpty) city,
      ?_text(entry['state']),
      ?_text(entry['country']),
    ];
    return lines.isEmpty
        ? null
        : ContactAddress(
            lines,
            label: _text(entry['label']),
            street: _text(entry['street']),
            city: _text(entry['city']),
            state: _text(entry['state']),
            postalCode: _text(entry['postalCode']),
            country: _text(entry['country']),
          );
  }
}

class Contact {
  const Contact({
    required this.id,
    required this.name,
    this.shownName,
    this.prefix,
    this.firstName,
    this.middleName,
    this.lastName,
    this.suffix,
    this.category = otherCategory,
    this.organization,
    this.jobTitle,
    this.phones = const [],
    this.emails = const [],
    this.addresses = const [],
    this.plainAddress,
    this.structuredAddresses = false,
    this.website,
    this.birthday,
    this.birthdayYearUnknown = false,
    this.linkedBirthday,
    this.linkedBirthdayYearUnknown = false,
    this.notes,
    this.nickname,
    this.isMember = false,
    this.memberColor,
    this.memberId,
  });

  final int id;
  final String name;

  /// The name in the order the household wants it (`display_name`, since
  /// v2.104.0); `null` where it is no other than [name].
  final String? shownName;

  /// A title before the name, like "Dr.".
  final String? prefix;
  final String? firstName;
  final String? middleName;
  final String? lastName;

  /// What follows the name, like "jun.".
  final String? suffix;
  final String category;
  final String? organization;
  final String? jobTitle;
  final List<ContactEntry> phones;
  final List<ContactEntry> emails;
  final List<ContactAddress> addresses;

  /// The address as one text, the only one the form of the web app and of
  /// the app writes.
  final String? plainAddress;

  /// Whether [addresses] came in parts, from an address book or another
  /// program. Those are shown and left alone.
  final bool structuredAddresses;
  final String? website;

  /// UTC midnight; the year means nothing where [birthdayYearUnknown].
  final DateTime? birthday;
  final bool birthdayYearUnknown;

  /// The date of the entry of the birthdays that is linked to the contact,
  /// as the server says it since v2.80.0; `null` without a link, and for an
  /// account that may not read the calendar. It is kept and changed there:
  /// a link made from a birthday leaves the contact without a date of its
  /// own, and the contact of a member has the birthday of the profile.
  final DateTime? linkedBirthday;
  final bool linkedBirthdayYearUnknown;

  /// The contact has no date of its own, but a linked birthday that has.
  bool get birthdayFromLink => birthday == null && linkedBirthday != null;

  /// The birthday to show: the contact's own, else the linked one.
  DateTime? get shownBirthday => birthday ?? linkedBirthday;
  bool get shownBirthdayYearUnknown =>
      birthday != null ? birthdayYearUnknown : linkedBirthdayYearUnknown;
  final String? notes;

  /// What the person is called among friends. Comes from an address book
  /// (the `NICKNAME` of a vCard); the server takes it no other way.
  final String? nickname;

  /// The contact of somebody who lives in the household.
  final bool isMember;
  final String? memberColor;

  /// The number of the member's account, for the picture.
  final int? memberId;

  /// The name as shown, with the title: before a name that begins with the
  /// given one, behind one that begins with the family's.
  String get fullName => switch ((shownName, prefix)) {
    (final shown?, null) => shown,
    (final shown?, final prefix?) => '$shown, $prefix',
    (null, null) => name,
    (null, final prefix?) => '$prefix $name',
  };

  /// A row of the area, or `null` for one that is no contact the app can
  /// read. Where the lists are empty, the plain fields of the list count.
  static Contact? fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final name = _text(row['name']);
    if (row['key'] != null || id is! int || name == null) return null;
    List<T> list<T>(String field, T? Function(Object?) read) {
      final entries = row[field];
      return [
        if (entries is List)
          for (final entry in entries) ?read(entry),
      ];
    }

    var phones = list('phones', ContactEntry._of);
    var emails = list('emails', ContactEntry._of);
    var addresses = list('addresses', ContactAddress._of);
    if (phones.isEmpty) {
      phones = [if (_text(row['phone']) case final phone?) ContactEntry(phone)];
    }
    if (emails.isEmpty) {
      emails = [if (_text(row['email']) case final email?) ContactEntry(email)];
    }
    final structured = addresses.isNotEmpty;
    if (addresses.isEmpty) {
      final lines = [
        for (final line in (_text(row['address']) ?? '').split('\n'))
          if (line.trim().isNotEmpty) line.trim(),
      ];
      addresses = [if (lines.isNotEmpty) ContactAddress(lines)];
    }
    return Contact(
      id: id,
      name: name,
      shownName: switch (_text(row['display_name'])) {
        final shown when shown != name => shown,
        _ => null,
      },
      prefix: _text(row['name_prefix']),
      firstName: _text(row['first_name']),
      middleName: _text(row['middle_name']),
      lastName: _text(row['last_name']),
      suffix: _text(row['name_suffix']),
      category: _text(row['category']) ?? otherCategory,
      organization: _text(row['organization']),
      jobTitle: _text(row['job_title']),
      phones: phones,
      emails: emails,
      addresses: addresses,
      plainAddress: _text(row['address']),
      structuredAddresses: structured,
      website: _text(row['website']),
      birthday: parseDayKey(row['birthday']),
      birthdayYearUnknown:
          row['birthday_year_unknown'] == 1 ||
          row['birthday_year_unknown'] == true,
      linkedBirthday: row['birthday_id'] is int
          ? parseDayKey(row['birthday_link_date'])
          : null,
      linkedBirthdayYearUnknown:
          row['birthday_link_year_unknown'] == 1 ||
          row['birthday_link_year_unknown'] == true,
      notes: _text(row['notes']),
      nickname: _text(row['nickname']),
      isMember: row['family_user_id'] is int,
      memberColor: _text(row['family_avatar_color']),
      memberId: switch (row['family_user_id']) {
        final int id => id,
        _ => null,
      },
    );
  }
}

String? _text(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

const _folds = {
  'ä': 'a', 'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'å': 'a', //
  'ö': 'o', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ø': 'o',
  'ü': 'u', 'ù': 'u', 'ú': 'u', 'û': 'u',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ı': 'i',
  'ç': 'c', 'ć': 'c', 'č': 'c', 'ñ': 'n', 'ń': 'n',
  'ş': 's', 'š': 's', 'ś': 's', 'ß': 'ss', 'ğ': 'g', 'ž': 'z', 'ł': 'l',
};

/// [text] as the order and the search compare it: small letters, without
/// the marks on them.
String foldText(String text) {
  final out = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    final sign = String.fromCharCode(rune);
    out.write(_folds[sign] ?? sign);
  }
  return out.toString();
}

String _digits(String text) => text.replaceAll(RegExp(r'\D'), '');

/// Whether [contact] has [query] in its name, its organisation, one of its
/// e-mail addresses or, for a query of digits, one of its numbers.
bool contactMatches(Contact contact, String query) {
  final wanted = foldText(query.trim());
  if (wanted.isEmpty) return true;
  bool has(String? text) => text != null && foldText(text).contains(wanted);
  if (has(contact.fullName) ||
      has(contact.name) ||
      has(contact.organization) ||
      contact.emails.any((e) => has(e.value)) ||
      contact.phones.any((p) => has(p.value))) {
    return true;
  }
  final digits = _digits(wanted);
  return digits.length >= 2 &&
      RegExp(r'^[\d\s+/()-]+$').hasMatch(wanted) &&
      contact.phones.any((p) => _digits(p.value).contains(digits));
}

/// The contacts of one category.
class ContactGroup {
  const ContactGroup(this.category, this.contacts);

  final ContactCategory category;
  final List<Contact> contacts;
}

/// The categories among [rows], in the order of the household.
List<ContactCategory> contactCategoriesOf(List<Map<String, dynamic>> rows) => [
  for (final row in rows) ?ContactCategory.fromRow(row),
];

/// The contacts among [rows] that match [query], by category in the order
/// of the household and within one by last name, else by name. A category
/// without contacts is left out; a contact of a category nobody knows
/// counts among the others.
List<ContactGroup> groupContacts(
  List<Map<String, dynamic>> rows, {
  String query = '',
}) {
  final categories = contactCategoriesOf(rows);
  if (!categories.any((c) => c.key == otherCategory)) {
    categories.add(const ContactCategory(key: otherCategory));
  }
  final known = {for (final c in categories) c.key};
  final byCategory = <String, List<Contact>>{};
  for (final row in rows) {
    final contact = Contact.fromRow(row);
    if (contact == null || !contactMatches(contact, query)) continue;
    final key = known.contains(contact.category)
        ? contact.category
        : otherCategory;
    byCategory.putIfAbsent(key, () => []).add(contact);
  }
  String place(Contact c) => foldText(c.lastName ?? c.name);
  for (final contacts in byCategory.values) {
    contacts.sort((a, b) {
      final byName = place(a).compareTo(place(b));
      return byName != 0
          ? byName
          : foldText(a.name).compareTo(foldText(b.name));
    });
  }
  return [
    for (final category in categories)
      if (byCategory[category.key] case final contacts?)
        ContactGroup(category, contacts),
  ];
}

/// The contact [id] among [rows].
Contact? contactOf(List<Map<String, dynamic>> rows, int id) {
  for (final row in rows) {
    if (row['id'] == id && row['key'] == null) return Contact.fromRow(row);
  }
  return null;
}
