import '../api/api_client.dart';
import '../areas/day_keys.dart';
import '../contacts/contacts.dart';
import 'birthdays.dart';

/// The most contacts the server takes in one import.
const birthdayImportBatch = 500;

/// A contact with a birthday the household could take over.
class BirthdayImportCandidate {
  const BirthdayImportCandidate({
    required this.id,
    required this.name,
    this.birthday,
    this.yearUnknown = false,
    this.alreadyImported = false,
    this.suggestedBirthdayId,
    this.suggestedBirthdayName,
  });

  static BirthdayImportCandidate? of(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    if (id is! int || name is! String) return null;
    return BirthdayImportCandidate(
      id: id,
      name: name,
      birthday: parseDayKey(json['birthday']),
      yearUnknown: json['birthday_year_unknown'] == true,
      alreadyImported: json['already_imported'] == true,
      suggestedBirthdayId: switch (json['suggested_birthday_id']) {
        final int id => id,
        _ => null,
      },
      suggestedBirthdayName: switch (json['suggested_birthday_name']) {
        final String name => name,
        _ => null,
      },
    );
  }

  final int id;
  final String name;

  /// UTC midnight; the year means nothing where [yearUnknown].
  final DateTime? birthday;
  final bool yearUnknown;

  /// The contact carries a birthday already, a member's included.
  final bool alreadyImported;

  /// A birthday of the same name without a contact: linking it is offered
  /// instead of a second one.
  final int? suggestedBirthdayId;
  final String? suggestedBirthdayName;

  BirthdayImportCandidate get imported => BirthdayImportCandidate(
    id: id,
    name: name,
    birthday: birthday,
    yearUnknown: yearUnknown,
    alreadyImported: true,
  );
}

/// What `GET /birthdays/import/candidates` answers.
class BirthdayImportCandidates {
  const BirthdayImportCandidates({
    this.withBirthday = const [],
    this.withoutBirthday = const [],
  });

  final List<BirthdayImportCandidate> withBirthday;

  /// The names of the contacts without a birthday, to say they are left.
  final List<String> withoutBirthday;
}

Future<BirthdayImportCandidates> readImportCandidates(ApiClient api) async {
  final answer = await api.get('/birthdays/import/candidates');
  final data = answer is Map ? answer['data'] : null;
  final withBirthday = data is Map ? data['withBirthday'] : null;
  final withoutBirthday = data is Map ? data['withoutBirthday'] : null;
  return BirthdayImportCandidates(
    withBirthday: [
      if (withBirthday is List)
        for (final row in withBirthday) ?BirthdayImportCandidate.of(row),
    ],
    withoutBirthday: [
      if (withoutBirthday is List)
        for (final row in withoutBirthday)
          if (row is Map && row['name'] is String) row['name'] as String,
    ],
  );
}

/// The contacts a birthday may be linked to: none of a member, none that
/// another birthday carries, by name. The one [birthdayId] carries stays.
/// Only birthdays take a contact for themselves: an anniversary shares it,
/// so with [shared] the contacts of birthdays are offered too.
List<Contact> freeContactsFor(
  int? birthdayId,
  List<Map<String, dynamic>> contactRows,
  List<Map<String, dynamic>> birthdayRows, {
  bool shared = false,
}) {
  final taken = <int>{
    for (final row in birthdayRows)
      if (Birthday.of(row) case final birthday?
          when !shared &&
              birthday.kind == YearlyDayKind.birthday &&
              birthday.id != birthdayId &&
              birthday.contactId != null)
        birthday.contactId!,
  };
  final free = [
    for (final row in contactRows)
      if (Contact.fromRow(row) case final contact?
          when !contact.isMember && !taken.contains(contact.id))
        contact,
  ];
  free.sort((a, b) => foldText(a.fullName).compareTo(foldText(b.fullName)));
  return free;
}

/// The birthday that carries the contact [contactId], where the device
/// holds one.
Birthday? birthdayOfContact(List<Map<String, dynamic>> rows, int contactId) {
  for (final row in rows) {
    final birthday = Birthday.of(row);
    if (birthday != null &&
        birthday.kind == YearlyDayKind.birthday &&
        birthday.contactId == contactId) {
      return birthday;
    }
  }
  return null;
}
