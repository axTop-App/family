// What the form of a contact holds, what the app checks before it sends
// it, and the body the server gets.

import '../areas/day_keys.dart';
import 'contacts.dart';

/// The limits of the server.
const contactNameMax = 200;
const contactNamePartMax = 100;
const contactPhoneMax = 100;
const contactEmailMax = 255;

/// The single field for an address is narrower than the list of them.
const contactMainEmailMax = 200;
const contactLabelMax = 50;
const contactTextMax = 5000;
const contactEntriesMax = 20;
const contactCategoryNameMax = 100;

/// The year the server keeps for a birthday whose year nobody knows.
const _noYear = 2000;

/// Why the app does not send a draft.
enum ContactDraftFault {
  nameMissing,
  nameTooLong,
  tooManyPhones,
  phoneTooLong,
  tooManyEmails,
  emailInvalid,
  emailTooLong,
  labelTooLong,
  addressTooLong,
  notesTooLong,
}

/// Whether the server takes [address] as an e-mail address.
bool contactEmailValid(String address) =>
    RegExp(r'^.+@.+$').hasMatch(address.trim());

class ContactDraft {
  const ContactDraft({
    this.firstName = '',
    this.lastName = '',
    this.middleName = '',
    this.prefix = '',
    this.suffix = '',
    this.category = otherCategory,
    this.phones = const [],
    this.emails = const [],
    this.address = '',
    this.birthday,
    this.birthdayYearUnknown = false,
    this.notes = '',
  });

  /// What the form shows of [contact]. A contact the server only knows by
  /// one name stands with all of it as the last name, so that it keeps its
  /// place in the list when the name is touched.
  factory ContactDraft.of(Contact contact) {
    final parts = contact.firstName != null || contact.lastName != null;
    return ContactDraft(
      firstName: parts ? contact.firstName ?? '' : '',
      lastName: parts ? contact.lastName ?? '' : contact.name,
      category: contact.category,
      phones: contact.phones,
      emails: contact.emails,
      address: contact.plainAddress ?? '',
      birthday: contact.birthday,
      birthdayYearUnknown: contact.birthdayYearUnknown,
      notes: contact.notes ?? '',
    );
  }

  final String firstName;
  final String lastName;

  /// What a vCard knows of a name besides: a second name, a title before
  /// it and what follows it. The form has no fields for them; they go to
  /// the server with a new contact only.
  final String middleName;
  final String prefix;
  final String suffix;
  final String category;

  /// In the order of the form; the first is the main number.
  final List<ContactEntry> phones;
  final List<ContactEntry> emails;

  /// The address as one text.
  final String address;

  /// UTC midnight; the year means nothing where [birthdayYearUnknown].
  final DateTime? birthday;
  final bool birthdayYearUnknown;
  final String notes;

  /// The name the server makes of the parts.
  String get name => [
    firstName.trim(),
    middleName.trim(),
    lastName.trim(),
  ].where((part) => part.isNotEmpty).join(' ');

  /// The numbers that say something, as they are sent.
  List<ContactEntry> get sentPhones => _said(phones);
  List<ContactEntry> get sentEmails => _said(emails);

  /// The day as the server keeps it, or `null` for none.
  String? get sentBirthday => switch (birthday) {
    null => null,
    final day => dayKey(
      birthdayYearUnknown ? DateTime.utc(_noYear, day.month, day.day) : day,
    ),
  };

  /// The first thing the server would not take, or `null`.
  ContactDraftFault? get fault {
    if (name.isEmpty) return ContactDraftFault.nameMissing;
    if (name.length > contactNameMax ||
        prefix.trim().length > contactNamePartMax ||
        suffix.trim().length > contactNamePartMax) {
      return ContactDraftFault.nameTooLong;
    }
    final phones = sentPhones;
    final emails = sentEmails;
    if (phones.length > contactEntriesMax) {
      return ContactDraftFault.tooManyPhones;
    }
    if (phones.any((p) => p.value.length > contactPhoneMax)) {
      return ContactDraftFault.phoneTooLong;
    }
    if (emails.length > contactEntriesMax) {
      return ContactDraftFault.tooManyEmails;
    }
    if (emails.any((e) => !contactEmailValid(e.value))) {
      return ContactDraftFault.emailInvalid;
    }
    if (emails.any((e) => e.value.length > contactEmailMax)) {
      return ContactDraftFault.emailTooLong;
    }
    if ([
      ...phones,
      ...emails,
    ].any((e) => (e.label ?? '').length > contactLabelMax)) {
      return ContactDraftFault.labelTooLong;
    }
    if (address.trim().length > contactTextMax) {
      return ContactDraftFault.addressTooLong;
    }
    if (notes.trim().length > contactTextMax) {
      return ContactDraftFault.notesTooLong;
    }
    return null;
  }

  /// Tells two drafts apart that would be sent differently.
  String get print => [
    firstName.trim(),
    lastName.trim(),
    category,
    _print(sentPhones),
    _print(sentEmails),
    address.trim(),
    sentBirthday ?? '',
    sentBirthday != null && birthdayYearUnknown,
    notes.trim(),
    middleName.trim(),
    prefix.trim(),
    suffix.trim(),
  ].join('\u0000');
}

List<ContactEntry> _said(List<ContactEntry> entries) => [
  for (final entry in entries)
    if (entry.value.trim().isNotEmpty)
      ContactEntry(
        entry.value.trim(),
        label: switch (entry.label?.trim()) {
          null || '' || noEntryLabel => null,
          final label => label,
        },
      ),
];

String _print(List<ContactEntry> entries) =>
    entries.map((e) => '${e.label ?? ''}\u0001${e.value}').join('\u0002');

String? _orNull(String text) => text.trim().isEmpty ? null : text.trim();

/// Which of [emails] is the main one: the first the single field takes.
ContactEntry? _mainEmail(List<ContactEntry> emails) =>
    emails.where((e) => e.value.length <= contactMainEmailMax).firstOrNull;

List<Map<String, dynamic>> _list(
  List<ContactEntry> entries, {
  ContactEntry? main,
}) => [
  for (final (index, entry) in entries.indexed)
    {
      // The server asks for a label; this one stands for none.
      'label': entry.label ?? noEntryLabel,
      'value': entry.value,
      'isPrimary': main == null ? index == 0 : identical(entry, main),
    },
];

/// What the server gets to file [draft], or to write it over [over]: then
/// only what the person changed, so that nothing the form does not show is
/// touched.
///
/// The five parts of the name go together or not at all: the three the form
/// does not have as the contact holds them, or as the draft of a new one
/// brings them. The lists of numbers and e-mail
/// addresses replace what the server has, and the first of each the plain
/// field takes also goes as that the list of the server and its vCard know. The
/// addresses in parts are never sent, and neither are the e-mail addresses
/// of a member of the household, which a device may not change.
Map<String, dynamic> contactBody(ContactDraft draft, {Contact? over}) {
  final before = over == null ? null : ContactDraft.of(over);
  final body = <String, dynamic>{};

  if (before == null ||
      draft.firstName.trim() != before.firstName.trim() ||
      draft.lastName.trim() != before.lastName.trim()) {
    // A contact known by one name only has its middle name in that name.
    final parts =
        over != null && (over.firstName != null || over.lastName != null);
    body.addAll({
      'firstName': _orNull(draft.firstName),
      'lastName': _orNull(draft.lastName),
      'middleName': over == null
          ? _orNull(draft.middleName)
          : (parts ? over.middleName : null),
      'namePrefix': over == null ? _orNull(draft.prefix) : over.prefix,
      'nameSuffix': over == null ? _orNull(draft.suffix) : over.suffix,
    });
  }
  if (before == null || draft.category != before.category) {
    body['category'] = draft.category;
  }

  final phones = draft.sentPhones;
  if (before == null || _print(phones) != _print(before.sentPhones)) {
    body['phone'] = phones.isEmpty ? null : phones.first.value;
    body['phones'] = _list(phones);
  }
  final emails = draft.sentEmails;
  if (!(over?.isMember ?? false) &&
      (before == null || _print(emails) != _print(before.sentEmails))) {
    final main = _mainEmail(emails);
    body['email'] = main?.value;
    body['emails'] = _list(emails, main: main);
  }

  if (before == null || draft.address.trim() != before.address.trim()) {
    body['address'] = _orNull(draft.address);
  }
  final birthday = draft.sentBirthday;
  final yearUnknown = birthday != null && draft.birthdayYearUnknown;
  if (before == null ||
      birthday != before.sentBirthday ||
      yearUnknown != before.birthdayYearUnknown) {
    body['birthday'] = birthday;
    body['birthday_year_unknown'] = yearUnknown;
  }
  if (before == null || draft.notes.trim() != before.notes.trim()) {
    body['notes'] = _orNull(draft.notes);
  }
  return body;
}
