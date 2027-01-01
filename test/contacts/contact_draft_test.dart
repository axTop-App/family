import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/contacts/contact_draft.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart';

/// What the form of a contact sends, and what the app checks before.
void main() {
  Contact contact(Map<String, dynamic> row) =>
      Contact.fromRow({'id': 5, 'name': 'Petra Özdemir', ...row})!;

  final doctor = contact({
    'first_name': 'Petra',
    'last_name': 'Özdemir',
    'middle_name': 'Maria',
    'name_prefix': 'Dr.',
    'name_suffix': 'MdB',
    'category': 'doctor',
    'organization': 'Praxis am Park',
    'phone': '0221 1',
    'email': 'praxis@example.org',
    'address': 'Parkstraße 12\n50667 Köln',
    'notes': 'Mittwochs zu',
    'birthday': '1975-03-14',
    'phones': [
      {'label': 'Praxis', 'value': '0221 1', 'isPrimary': true},
      {'label': 'other', 'value': '0171 2', 'isPrimary': false},
    ],
    'emails': [
      {'label': 'Praxis', 'value': 'praxis@example.org', 'isPrimary': true},
    ],
    'addresses': <Object>[],
  });

  group('filing', () {
    test('sends the fields of the form, the first number and address also '
        'as the plain field', () {
      final body = contactBody(
        ContactDraft(
          firstName: ' Jana ',
          lastName: 'Berg',
          category: 'craftsman',
          phones: const [
            ContactEntry('0221 5550', label: 'Büro'),
            ContactEntry(' 0170 1 '),
            ContactEntry('  ', label: 'leer'),
          ],
          emails: const [ContactEntry('jana@example.org')],
          address: 'Weg 1\n50667 Köln',
          birthday: DateTime.utc(1990, 5, 2),
          notes: ' kommt samstags ',
        ),
      );

      expect(body, {
        'firstName': 'Jana',
        'lastName': 'Berg',
        'middleName': null,
        'namePrefix': null,
        'nameSuffix': null,
        'category': 'craftsman',
        'phone': '0221 5550',
        'phones': [
          {'label': 'Büro', 'value': '0221 5550', 'isPrimary': true},
          {'label': 'other', 'value': '0170 1', 'isPrimary': false},
        ],
        'email': 'jana@example.org',
        'emails': [
          {'label': 'other', 'value': 'jana@example.org', 'isPrimary': true},
        ],
        'address': 'Weg 1\n50667 Köln',
        'birthday': '1990-05-02',
        'birthday_year_unknown': false,
        'notes': 'kommt samstags',
      });
    });

    test('an address too long for the single field stays in the list, and '
        'the next one that fits is the main one', () {
      final long = '${'a' * 220}@b.de';
      final draft = ContactDraft(
        lastName: 'Berg',
        emails: [ContactEntry(long), const ContactEntry('jana@b.de')],
      );
      expect(draft.fault, isNull);
      final body = contactBody(draft);
      expect(body['email'], 'jana@b.de');
      expect(body['emails'], [
        {'label': 'other', 'value': long, 'isPrimary': false},
        {'label': 'other', 'value': 'jana@b.de', 'isPrimary': true},
      ]);

      final only = contactBody(
        ContactDraft(lastName: 'Berg', emails: [ContactEntry(long)]),
      );
      expect(only['email'], isNull);
      expect((only['emails'] as List).single['isPrimary'], isTrue);
    });

    test('sends what is empty as nothing', () {
      final body = contactBody(const ContactDraft(lastName: 'Grundschule'));

      expect(body['firstName'], isNull);
      expect(body['lastName'], 'Grundschule');
      expect(body['phone'], isNull);
      expect(body['phones'], isEmpty);
      expect(body['email'], isNull);
      expect(body['address'], isNull);
      expect(body['birthday'], isNull);
      expect(body['notes'], isNull);
      expect(body.containsKey('addresses'), isFalse);
    });

    test('a birthday without a year goes with the year the server keeps', () {
      final body = contactBody(
        ContactDraft(
          lastName: 'Zimmer',
          birthday: DateTime.utc(1975, 3, 14),
          birthdayYearUnknown: true,
        ),
      );

      expect(body['birthday'], '2000-03-14');
      expect(body['birthday_year_unknown'], isTrue);
    });
  });

  group('changing', () {
    test('sends nothing where nothing changed', () {
      expect(contactBody(ContactDraft.of(doctor), over: doctor), isEmpty);
    });

    test('a changed name takes all five parts along, the three the form '
        'does not have as they are', () {
      final draft = ContactDraft.of(doctor);
      final body = contactBody(
        ContactDraft(
          firstName: 'Petra',
          lastName: 'Özdemir-Klein',
          category: draft.category,
          phones: draft.phones,
          emails: draft.emails,
          address: draft.address,
          birthday: draft.birthday,
          notes: draft.notes,
        ),
        over: doctor,
      );

      expect(body, {
        'firstName': 'Petra',
        'lastName': 'Özdemir-Klein',
        'middleName': 'Maria',
        'namePrefix': 'Dr.',
        'nameSuffix': 'MdB',
      });
    });

    test('a new contact brings its title, second name and what follows '
        'the name; a changed one keeps its own', () {
      const read = ContactDraft(
        firstName: 'Hans',
        middleName: ' Peter ',
        lastName: 'Müller',
        prefix: 'Prof.',
        suffix: 'jr.',
      );
      expect(read.name, 'Hans Peter Müller');
      final filed = contactBody(read);
      expect(filed['firstName'], 'Hans');
      expect(filed['middleName'], 'Peter');
      expect(filed['namePrefix'], 'Prof.');
      expect(filed['nameSuffix'], 'jr.');

      final changed = contactBody(read, over: doctor);
      expect(changed['middleName'], 'Maria');
      expect(changed['namePrefix'], 'Dr.');
      expect(changed['nameSuffix'], 'MdB');

      expect(
        ContactDraft(lastName: 'X', prefix: 'p' * 101).fault,
        ContactDraftFault.nameTooLong,
      );
      expect(
        const ContactDraft(lastName: 'X', prefix: 'Dr.').print,
        isNot(const ContactDraft(lastName: 'X').print),
      );
    });

    test('a changed list of numbers goes whole, the others not at all', () {
      final draft = ContactDraft.of(doctor);
      final body = contactBody(
        ContactDraft(
          firstName: draft.firstName,
          lastName: draft.lastName,
          category: draft.category,
          phones: [
            ...draft.phones,
            const ContactEntry('112', label: 'Not'),
          ],
          emails: draft.emails,
          address: draft.address,
          birthday: draft.birthday,
          notes: draft.notes,
        ),
        over: doctor,
      );

      expect(body.keys, ['phone', 'phones']);
      expect(body['phone'], '0221 1');
      expect((body['phones'] as List).map((p) => (p as Map)['label']), [
        'Praxis',
        'other',
        'Not',
      ]);
    });

    test('the last number taken away clears the plain field too', () {
      final draft = ContactDraft.of(doctor);
      final body = contactBody(
        ContactDraft(
          firstName: draft.firstName,
          lastName: draft.lastName,
          category: draft.category,
          emails: draft.emails,
          address: draft.address,
          birthday: draft.birthday,
          notes: draft.notes,
        ),
        over: doctor,
      );

      expect(body, {'phone': null, 'phones': <Object>[]});
    });

    test('cleared notes, another category and a year nobody knows', () {
      final draft = ContactDraft.of(doctor);
      final body = contactBody(
        ContactDraft(
          firstName: draft.firstName,
          lastName: draft.lastName,
          category: 'misc',
          phones: draft.phones,
          emails: draft.emails,
          address: '',
          birthday: draft.birthday,
          birthdayYearUnknown: true,
          notes: '  ',
        ),
        over: doctor,
      );

      expect(body, {
        'category': 'misc',
        'address': null,
        'birthday': '2000-03-14',
        'birthday_year_unknown': true,
        'notes': null,
      });
    });

    test('the e-mail addresses of a member of the household are never '
        'sent', () {
      final member = contact({
        'family_user_id': 4,
        'email': 'kind@example.org',
        'emails': <Object>[],
        'phones': <Object>[],
      });
      final body = contactBody(
        const ContactDraft(
          lastName: 'Petra Özdemir',
          emails: [ContactEntry('anders@example.org')],
          notes: 'Notiz',
        ),
        over: member,
      );

      expect(body, {'notes': 'Notiz'});
    });

    test('a contact the server knows by one name stands with it as the '
        'last name, and takes no middle name along once it is touched', () {
      final school = contact({
        'name': 'Grundschule Lindenhof',
        'middle_name': 'Lindenhof',
        'phone': '0221 998877',
      });
      final draft = ContactDraft.of(school);

      expect(draft.firstName, '');
      expect(draft.lastName, 'Grundschule Lindenhof');
      expect(draft.phones.single.value, '0221 998877');
      expect(contactBody(draft, over: school), isEmpty);
      expect(
        contactBody(
          ContactDraft(
            lastName: 'Grundschule am Lindenhof',
            category: draft.category,
            phones: draft.phones,
          ),
          over: school,
        ),
        {
          'firstName': null,
          'lastName': 'Grundschule am Lindenhof',
          'middleName': null,
          'namePrefix': null,
          'nameSuffix': null,
        },
      );
    });

    test('the label the web app files for none counts as none', () {
      expect(ContactDraft.of(doctor).phones[1].label, isNull);
    });
  });

  group('before sending', () {
    ContactDraftFault? fault({
      String lastName = 'Berg',
      List<ContactEntry> phones = const [],
      List<ContactEntry> emails = const [],
      String address = '',
      String notes = '',
    }) => ContactDraft(
      lastName: lastName,
      phones: phones,
      emails: emails,
      address: address,
      notes: notes,
    ).fault;

    test('a draft the server takes has no fault', () {
      expect(
        fault(
          phones: const [ContactEntry('0221 1', label: 'Büro')],
          emails: const [ContactEntry('a@b.de')],
        ),
        isNull,
      );
    });

    test('names what the server would refuse', () {
      expect(fault(lastName: '  '), ContactDraftFault.nameMissing);
      expect(fault(lastName: 'x' * 201), ContactDraftFault.nameTooLong);
      expect(
        fault(phones: [for (var i = 0; i < 21; i++) ContactEntry('$i')]),
        ContactDraftFault.tooManyPhones,
      );
      expect(
        fault(phones: [ContactEntry('1' * 101)]),
        ContactDraftFault.phoneTooLong,
      );
      expect(
        fault(emails: [for (var i = 0; i < 21; i++) ContactEntry('$i@b.de')]),
        ContactDraftFault.tooManyEmails,
      );
      expect(
        fault(emails: const [ContactEntry('ohne-at')]),
        ContactDraftFault.emailInvalid,
      );
      expect(
        fault(emails: [ContactEntry('${'a' * 255}@b.de')]),
        ContactDraftFault.emailTooLong,
      );
      expect(
        fault(phones: [ContactEntry('1', label: 'l' * 51)]),
        ContactDraftFault.labelTooLong,
      );
      expect(fault(address: 'a' * 5001), ContactDraftFault.addressTooLong);
      expect(fault(notes: 'n' * 5001), ContactDraftFault.notesTooLong);
    });

    test('rows left empty do not count', () {
      expect(
        fault(
          phones: [for (var i = 0; i < 25; i++) const ContactEntry(' ')],
          emails: const [ContactEntry('')],
        ),
        isNull,
      );
    });
  });
}
