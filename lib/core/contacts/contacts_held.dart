import '../areas/area_held.dart';
import 'contacts.dart';

/// What the device holds of the contacts, read once.
class ContactsHeld extends AreaHeld {
  ContactsHeld(super.rows);

  /// Nothing: before the device has read the contacts.
  static final empty = ContactsHeld(const []);

  /// The categories in the order of the household.
  late final List<ContactCategory> categories = contactCategoriesOf(rows);

  /// Every contact, as the server ordered them.
  late final List<Contact> all = [
    for (final row in rows) ?Contact.fromRow(row),
  ];

  /// The contacts by category, each by name.
  late final List<ContactGroup> groups = groupContacts(rows);

  /// The contacts that match [query], by category.
  List<ContactGroup> matching(String query) =>
      query.isEmpty ? groups : groupContacts(rows, query: query);

  Contact? contact(int id) => contactOf(rows, id);
}

final contactsHeldProvider = areaHeldProvider(contactsArea, ContactsHeld.new);
