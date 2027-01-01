import 'dart:typed_data';

import '../areas/area_held.dart';
import '../contacts/contacts.dart';
import '../contacts/contacts_held.dart';
import '../members/member_pictures.dart' show pictureBytes;
import 'birthday_import.dart';
import 'birthdays.dart';

/// What the device holds of the birthdays, read once.
class BirthdaysHeld extends AreaHeld {
  BirthdaysHeld(super.rows);

  /// Nothing: before the device has read the birthdays.
  static final empty = BirthdaysHeld(const []);

  /// The birthdays by the next one from [today], then by name.
  List<Birthday> upcoming(DateTime today) => birthdaysOf(rows, today);

  Birthday? birthday(int id) => birthdayOf(rows, id);

  /// The birthday a yearly appointment of the calendar stands for.
  Birthday? ofEvent(int eventId) => birthdayOfEvent(rows, eventId);

  /// The birthday that carries the contact [contactId].
  Birthday? ofContact(int contactId) => birthdayOfContact(rows, contactId);

  /// The contacts the birthday [birthdayId] may be linked to.
  List<Contact> freeContacts(
    int? birthdayId,
    ContactsHeld contacts, {
    bool shared = false,
  }) => freeContactsFor(birthdayId, contacts.rows, rows, shared: shared);

  /// Whether the server names kinds and people; see [yearlyDaysNamed].
  late final bool namesKinds = yearlyDaysNamed(rows);

  /// The photos by birthday, decoded once.
  late final Map<int, Uint8List> photos = {
    for (final row in rows)
      if (row['id'] case final int id) id: ?pictureBytes(row['photo_data']),
  };
}

final birthdaysHeldProvider = areaHeldProvider(
  birthdaysArea,
  BirthdaysHeld.new,
);
