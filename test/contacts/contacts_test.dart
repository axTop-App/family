import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart';

/// How the rows of the contacts are read, grouped, ordered and searched.
void main() {
  Map<String, dynamic> category(String key, [String? name]) => {
    'key': key,
    'name': name,
    'sort_order': 0,
  };

  Map<String, dynamic> contact(
    int id,
    String name, {
    String category = 'misc',
    String? lastName,
    String? phone,
    String? email,
    String? address,
    List<Map<String, dynamic>>? phones,
    Map<String, dynamic> more = const {},
  }) => {
    'id': id,
    'name': name,
    'category': category,
    'last_name': lastName,
    'phone': phone,
    'email': email,
    'address': address,
    'phones': ?phones,
    'updated_at': '2026-11-28T11:00:00Z',
    ...more,
  };

  test('a row is kept without pictures, with the lists of the contact '
      'itself', () {
    final listed = {
      ...contact(5, 'Petra Özdemir'),
      'photo': 'data:image/png;base64,AAAA',
      'family_avatar_data': 'data:…',
      'carddav_uid': 'x',
    };
    expect(contactHasDetails(contactRow(listed)), isFalse);
    final kept = contactRow(
      listed,
      details: {
        'phones': [
          {'label': 'Praxis', 'value': '+49 221 1234567'},
        ],
        'emails': <Object>[],
      },
    );
    expect(kept.keys, isNot(contains('photo')));
    expect(kept.keys, isNot(contains('family_avatar_data')));
    expect(kept.keys, isNot(contains('carddav_uid')));
    expect(contactHasDetails(kept), isTrue);
    expect(kept['addresses'], isEmpty);
    expect(contactRowId(kept), '5');
    expect(contactRowId(category('doctor')), 'category:doctor');
  });

  test('a contact reads its lists, or the plain fields where they are '
      'empty', () {
    final several = Contact.fromRow(
      contact(
        5,
        'Petra Özdemir',
        phone: null,
        phones: [
          {'label': 'Praxis', 'value': '+49 221 1234567', 'isPrimary': true},
          {'label': 'Notfall', 'value': '+49 171 7654321'},
        ],
        more: {
          'name_prefix': 'Dr.',
          'addresses': [
            {
              'label': 'Praxis',
              'street': 'Parkstraße 12',
              'city': 'Köln',
              'state': null,
              'postalCode': '50667',
              'country': 'Deutschland',
            },
          ],
          'birthday': '1975-03-14',
          'family_user_id': null,
        },
      ),
    )!;
    expect(several.fullName, 'Dr. Petra Özdemir');
    expect(
      [for (final p in several.phones) (p.label, p.value)],
      [('Praxis', '+49 221 1234567'), ('Notfall', '+49 171 7654321')],
    );
    expect(several.addresses.single.lines, [
      'Parkstraße 12',
      '50667 Köln',
      'Deutschland',
    ]);
    expect(several.birthday, DateTime.utc(1975, 3, 14));
    expect(several.isMember, isFalse);

    final plain = Contact.fromRow(
      contact(
        6,
        'Grundschule Lindenhof',
        phone: '0221 998877',
        email: 'sekretariat@lindenhof.example',
        address: 'Lindenweg 3\n50668 Köln',
        phones: [],
        more: {'birthday': '2000-06-01', 'birthday_year_unknown': 1},
      ),
    )!;
    expect(plain.phones.single.value, '0221 998877');
    expect(plain.phones.single.label, isNull);
    expect(plain.emails.single.value, 'sekretariat@lindenhof.example');
    expect(plain.addresses.single.lines, ['Lindenweg 3', '50668 Köln']);
    expect(plain.birthdayYearUnknown, isTrue);
  });

  test('the contacts come by category in the order of the household, a '
      'category nobody knows among the others, empty ones not at all', () {
    final groups = groupContacts([
      category('doctor'),
      category('school'),
      category('misc'),
      category('nachbarn', 'Nachbarn'),
      contact(1, 'Familie Zimmer', category: 'nachbarn'),
      contact(2, 'Dev Admin'),
      contact(3, 'Alt', category: 'gibt-es-nicht-mehr'),
      contact(4, 'Petra Özdemir', category: 'doctor'),
      {'id': 9, 'name': null},
    ]);
    expect(
      [
        for (final g in groups)
          (
            g.category.key,
            g.category.name,
            [for (final c in g.contacts) c.id].join(','),
          ),
      ],
      [
        ('doctor', null, '4'),
        ('misc', null, '3,2'),
        ('nachbarn', 'Nachbarn', '1'),
      ],
    );
  });

  test('within a category the last name decides, else the name, whatever '
      'the case and the marks on the letters', () {
    final groups = groupContacts([
      contact(1, 'Zimmer'),
      contact(2, 'Elektro Ärmel'),
      contact(3, 'Petra Özdemir', lastName: 'Özdemir'),
      contact(4, 'elektro Bauer'),
      contact(5, 'Anna Zeh', lastName: 'Zeh'),
    ]);
    expect(groups.single.category.key, 'misc');
    expect([for (final c in groups.single.contacts) c.id], [2, 4, 3, 5, 1]);
  });

  test('the search looks into name, organisation, e-mail addresses and '
      'numbers', () {
    final rows = [
      contact(
        5,
        'Petra Özdemir',
        phones: [
          {'label': 'Notfall', 'value': '+49 171 7654321'},
        ],
        more: {'organization': 'Kinderarztpraxis am Park'},
      ),
      contact(
        6,
        'Grundschule Lindenhof',
        phone: '0221 998877',
        email: 'sekretariat@lindenhof.example',
      ),
    ];
    List<int> found(String query) => [
      for (final g in groupContacts(rows, query: query))
        for (final c in g.contacts) c.id,
    ];
    expect(found('ozdemir'), [5]);
    expect(found('KINDERARZT'), [5]);
    expect(found('7654'), [5]);
    expect(found('0221 99'), [6]);
    expect(found('sekretariat@'), [6]);
    expect(found(''), hasLength(2));
    expect(found('gibt es nicht'), isEmpty);
  });

  test('the name as shown, with the title where it belongs', () {
    Contact read(Map<String, dynamic> more) => Contact.fromRow({
      'id': 1,
      'name': 'Erika Muster',
      'first_name': 'Erika',
      'last_name': 'Muster',
      ...more,
    })!;
    expect(read(const {}).fullName, 'Erika Muster');
    expect(read(const {'display_name': 'Erika Muster'}).shownName, isNull);
    expect(read(const {'name_prefix': 'Dr.'}).fullName, 'Dr. Erika Muster');
    final turned = read(const {
      'display_name': 'Muster Erika',
      'name_prefix': 'Dr.',
    });
    expect(turned.fullName, 'Muster Erika, Dr.');
    // Both ways of writing it are found.
    expect(contactMatches(turned, 'muster erika'), isTrue);
    expect(contactMatches(turned, 'erika muster'), isTrue);
  });

  test('the date of a linked birthday is read with its link, and shown '
      'where the contact has none of its own', () {
    Contact read(Map<String, dynamic> more) =>
        Contact.fromRow(contact(7, 'Onkel Fritz', more: more))!;

    final linked = read({
      'birthday': null,
      'birthday_id': 5,
      'birthday_link_date': '1960-03-02',
      'birthday_link_year_unknown': 0,
    });
    expect(linked.birthday, isNull);
    expect(linked.linkedBirthday, DateTime.utc(1960, 3, 2));
    expect(linked.birthdayFromLink, isTrue);
    expect(linked.shownBirthday, DateTime.utc(1960, 3, 2));
    expect(linked.shownBirthdayYearUnknown, isFalse);

    final noYear = read({
      'birthday_id': 5,
      'birthday_link_date': '2000-03-02',
      'birthday_link_year_unknown': 1,
    });
    expect(noYear.shownBirthdayYearUnknown, isTrue);

    // The contact's own date comes first, with its own word on the year.
    final both = read({
      'birthday': '1961-04-03',
      'birthday_year_unknown': 0,
      'birthday_id': 5,
      'birthday_link_date': '2000-03-02',
      'birthday_link_year_unknown': 1,
    });
    expect(both.birthdayFromLink, isFalse);
    expect(both.shownBirthday, DateTime.utc(1961, 4, 3));
    expect(both.shownBirthdayYearUnknown, isFalse);

    // No link, no date: what an account without the calendar is sent.
    final none = read({
      'birthday_id': null,
      'birthday_link_date': null,
      'birthday_link_year_unknown': null,
    });
    expect(none.linkedBirthday, isNull);
    expect(none.shownBirthday, isNull);
    expect(none.birthdayFromLink, isFalse);
    // A date without a link is not taken for one.
    expect(read({'birthday_link_date': '1960-03-02'}).linkedBirthday, isNull);
  });

  test('one contact is found by its id, a category with that number is '
      'none', () {
    final rows = [category('doctor'), contact(5, 'Petra Özdemir')];
    expect(contactOf(rows, 5)?.name, 'Petra Özdemir');
    expect(contactOf(rows, 6), isNull);
  });
}
