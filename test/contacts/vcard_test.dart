import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/contacts/contact_draft.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart';
import 'package:yuvomi_mobile/core/contacts/vcard.dart';

/// How a contact is written as a vCard and how a vCard file is read.
void main() {
  /// The lines of what is written for [row], without the frame.
  List<String> written(Map<String, dynamic> row) {
    final text = writeVCard(Contact.fromRow(row)!);
    expect(text, endsWith('END:VCARD\r\n'));
    final lines = text.trimRight().split('\r\n');
    expect(lines.first, 'BEGIN:VCARD');
    expect(lines[1], 'VERSION:3.0');
    return lines.sublist(2, lines.length - 1);
  }

  String card(List<String> lines) =>
      ['BEGIN:VCARD', 'VERSION:3.0', ...lines, 'END:VCARD'].join('\r\n');

  ContactDraft one(
    List<String> lines, {
    List<VCardCategory> categories = const [],
  }) => readVCards(card(lines), categories: categories).contacts.single.draft;

  const petra = <String, dynamic>{
    'id': 5,
    'name': 'Petra Özdemir',
    'first_name': 'Petra',
    'last_name': 'Özdemir',
    'name_prefix': 'Dr.',
    'category': 'doctor',
    'organization': 'Kinderarztpraxis; Köln',
    'job_title': 'Kinderärztin',
    'website': 'https://kinderarzt.example/?a=1,2',
    'birthday': '1975-03-14',
    'birthday_year_unknown': 0,
    'notes': 'Mittwochnachmittag geschlossen,\nsonst bis 18 Uhr',
    'phones': [
      {'label': 'Praxis', 'value': '+49 221 1234567', 'isPrimary': true},
      {'label': 'cell', 'value': '+49 171 7654321', 'isPrimary': false},
      {'label': 'Büro unten', 'value': '+49 221 1234568', 'isPrimary': false},
      {'label': 'other', 'value': '110', 'isPrimary': false},
    ],
    'emails': [
      {
        'label': 'work',
        'value': 'praxis@kinderarzt.example',
        'isPrimary': true,
      },
    ],
    'addresses': [
      {
        'label': 'work',
        'street': 'Parkstraße 12',
        'city': 'Köln',
        'state': null,
        'postalCode': '50667',
        'country': 'Deutschland',
        'isPrimary': true,
      },
    ],
  };

  group('writing', () {
    test('a contact with all it has', () {
      expect(written(petra), [
        'FN:Petra Özdemir',
        'N:Özdemir;Petra;;Dr.;',
        r'ORG:Kinderarztpraxis\; Köln',
        'TITLE:Kinderärztin',
        'TEL;TYPE=X-Praxis,PREF:+49 221 1234567',
        'TEL;TYPE=CELL:+49 171 7654321',
        'item3.TEL:+49 221 1234568',
        'item3.X-ABLabel:Büro unten',
        'TEL:110',
        'EMAIL;TYPE=WORK:praxis@kinderarzt.example',
        'ADR;TYPE=WORK:;;Parkstraße 12;Köln;;50667;Deutschland',
        'URL:https://kinderarzt.example/?a=1,2',
        'BDAY:1975-03-14',
        r'NOTE:Mittwochnachmittag geschlossen\,\nsonst bis 18 Uhr',
        'CATEGORIES:doctor',
      ]);
    });

    test('a contact known by one name, with the plain fields only', () {
      expect(
        written({
          'id': 8,
          'name': 'Familie Zimmer',
          'category': 'nachbarn',
          'phone': '0221 99',
          'email': 'zimmer@example.org',
          'address': 'Am Hang 3\n50999 Köln',
          'birthday': '2000-06-01',
          'birthday_year_unknown': 1,
        }),
        [
          'FN:Familie Zimmer',
          'N:Familie Zimmer;;;;',
          'TEL:0221 99',
          'EMAIL:zimmer@example.org',
          r'ADR:;;Am Hang 3\n50999 Köln;;;;',
          'BDAY;X-APPLE-OMIT-YEAR=1604:1604-06-01',
          'CATEGORIES:nachbarn',
        ],
      );
    });

    test('a label vCard has no type for goes along in a line of its own '
        'and is read back', () {
      final row = {
        'id': 1,
        'name': 'A',
        'phones': [
          {'label': 'Büro Köln', 'value': '1', 'isPrimary': false},
          {'label': 'work', 'value': '2', 'isPrimary': false},
        ],
        'emails': [
          {'label': 'Für Rechnungen', 'value': 'a@b.de', 'isPrimary': true},
        ],
      };
      final lines = written(row);
      expect(lines, contains('item1.TEL;TYPE=PREF:1'));
      expect(lines, contains('item1.X-ABLabel:Büro Köln'));
      expect(lines, contains('TEL;TYPE=WORK:2'));

      final back = readVCards(writeVCard(Contact.fromRow(row)!));
      final draft = back.contacts.single.draft;
      expect([for (final p in draft.phones) p.label], ['Büro Köln', 'work']);
      expect(draft.emails.single.label, 'Für Rechnungen');
    });

    test('the kinds vCard knows are written as such, whatever the case', () {
      final lines = written({
        'id': 1,
        'name': 'A',
        'phones': [
          for (final label in ['Mobile', 'HOME', 'work', 'Fax', 'pager'])
            {'label': label, 'value': '1', 'isPrimary': false},
        ],
        'emails': [
          {'label': 'home', 'value': 'a@b', 'isPrimary': true},
          {'label': 'cell', 'value': 'c@d', 'isPrimary': false},
        ],
      });
      expect(lines.where((line) => line.startsWith('TEL')), [
        'TEL;TYPE=CELL,PREF:1',
        'TEL;TYPE=HOME:1',
        'TEL;TYPE=WORK:1',
        'TEL;TYPE=FAX:1',
        'TEL;TYPE=PAGER:1',
      ]);
      expect(lines.where((line) => line.startsWith('EMAIL')), [
        'EMAIL;TYPE=HOME,PREF:a@b',
        'EMAIL;TYPE=X-cell:c@d',
      ]);
    });

    test('the file is called like the contact', () {
      String name(String of) =>
          vcardFileName(Contact.fromRow({'id': 1, 'name': of})!);
      expect(name('Petra Özdemir'), 'Petra Özdemir.vcf');
      expect(
        name('Müller-Lüdenscheidt, Dr. K.'),
        'Müller-Lüdenscheidt_ Dr. K..vcf',
      );
      expect(name('a/b\\c:d'), 'a_b_c_d.vcf');
      expect(name('???'), 'contact.vcf');
      expect(name('x' * 200), '${'x' * 80}.vcf');
    });
  });

  group('reading', () {
    test('several cards make several contacts', () {
      final file = readVCards(
        '${card(['FN:Ada Lovelace', 'TEL:111'])}\r\n'
        '${card(['FN:Alan Turing', 'TEL:222'])}',
      );
      expect(file.nameless, 0);
      expect(file.more, isFalse);
      expect(file.contacts.map((c) => c.draft.name), [
        'Ada Lovelace',
        'Alan Turing',
      ]);
      expect(file.contacts.map((c) => c.draft.phones.single.value), [
        '111',
        '222',
      ]);
      expect(file.contacts.every((c) => !c.fitted), isTrue);
    });

    test('a text without the frame is one card, an empty one none', () {
      expect(readVCards('FN:Solo').contacts.single.draft.lastName, 'Solo');
      expect(readVCards('   \n').contacts, isEmpty);
      expect(readVCards('Kein Kontakt, nur Text.').nameless, 1);
    });

    test('small letters in the frame and line ends of every kind', () {
      final file = readVCards(
        'begin:vcard\nfn:Eins\nend:vcard\rBEGIN:VCARD\rFN:Zwei\rEND:VCARD',
      );
      expect(file.contacts.map((c) => c.draft.name), ['Eins', 'Zwei']);
    });

    test('a file cut off in its last card still gives that card', () {
      final file = readVCards('BEGIN:VCARD\r\nFN:Eins\r\nTEL:1');
      expect(file.contacts.single.draft.phones.single.value, '1');
    });

    test('name, number, address and note', () {
      final draft = one([
        'FN:Grace Hopper',
        'TEL;TYPE=CELL:555-9',
        'EMAIL:grace@navy.mil',
        'ADR;TYPE=HOME:;;123 Cobol St;Arlington;VA;22201;USA',
        'NOTE:Erfinderin',
      ]);
      expect(draft.name, 'Grace Hopper');
      expect(draft.firstName, '');
      expect(draft.lastName, 'Grace Hopper');
      expect(draft.phones.single.value, '555-9');
      expect(draft.phones.single.label, 'cell');
      expect(draft.emails.single.value, 'grace@navy.mil');
      expect(draft.emails.single.label, isNull);
      expect(draft.address, '123 Cobol St\n22201 Arlington\nVA\nUSA');
      expect(draft.notes, 'Erfinderin');
      expect(draft.category, otherCategory);
      expect(draft.fault, isNull);
    });

    test('the name comes from its parts, else from the name as a whole', () {
      final parts = one(['FN:Doe, Jane', 'N:Doe;Jane;;;']);
      expect(parts.firstName, 'Jane');
      expect(parts.lastName, 'Doe');
      expect(parts.name, 'Jane Doe');

      final whole = one(['FN:Jane Doe']);
      expect(whole.name, 'Jane Doe');
      expect(whole.firstName, '');

      final empty = one(['N:;;;;', 'FN:Praxis am Park']);
      expect(empty.lastName, 'Praxis am Park');

      final none = readVCards(card(['TEL:1']));
      expect(none.contacts, isEmpty);
      expect(none.nameless, 1);
    });

    test('title, second name and what follows the name are kept', () {
      final draft = one([r'N:Müller\;Schmidt;Hans;Peter;Dr.;jr.']);
      expect(draft.lastName, 'Müller;Schmidt');
      expect(draft.prefix, 'Dr.');
      expect(draft.middleName, 'Peter');
      expect(draft.suffix, 'jr.');
      expect(draft.name, 'Hans Peter Müller;Schmidt');
      expect(contactBody(draft), containsPair('namePrefix', 'Dr.'));
      expect(contactBody(draft), containsPair('middleName', 'Peter'));
      expect(contactBody(draft), containsPair('nameSuffix', 'jr.'));
    });

    test('a line that goes on in the next is one line', () {
      expect(
        one(['FN:X', 'NOTE:Zeile eins', '  und zwei', '\tund drei']).notes,
        'Zeile eins und zweiund drei',
      );
    });

    test('what is written with a backslash is read without', () {
      expect(
        one(['FN:X', r'NOTE:eins\, zwei\; drei\nvier \\ fünf\N']).notes,
        'eins, zwei; drei\nvier \\ fünf',
      );
    });

    test('a line with a group before its name counts', () {
      final draft = one([
        'FN:Apfel',
        'item1.TEL;type=pref:+49 30 1',
        'item1.X-ABLabel:Büro',
        'item2.EMAIL;type=INTERNET;type=WORK:a@example.org',
        'item3.ADR;type=HOME:;;Weg 1;Ort;;12345;',
      ]);
      expect(draft.phones.single.value, '+49 30 1');
      expect(draft.phones.single.label, 'Büro');
      expect(draft.emails.single.label, 'work');
      expect(draft.address, 'Weg 1\n12345 Ort');
    });

    test('every number and address with what it is for, the preferred '
        'first', () {
      final draft = one([
        'FN:X',
        'TEL;TYPE=HOME,VOICE:1',
        'TEL;TYPE=cell;TYPE=pref:2',
        'TEL;WORK;FAX:3',
        'TEL;TYPE=X-Praxis:4',
        'TEL;VALUE=uri;PREF=1;TYPE="voice,work":tel:+49-5',
        'TEL;TYPE=OTHER:6',
        'TEL:',
        'EMAIL;INTERNET:a@example.org',
        'EMAIL;TYPE=INTERNET,HOME,PREF:mailto:b@example.org',
      ]);
      expect(
        [for (final phone in draft.phones) '${phone.value} ${phone.label}'],
        ['2 cell', '+49-5 work', '1 home', '3 work', '4 Praxis', '6 null'],
      );
      expect(
        [for (final email in draft.emails) '${email.value} ${email.label}'],
        ['b@example.org home', 'a@example.org null'],
      );
      expect(contactBody(draft)['phone'], '2');
      expect(contactBody(draft)['email'], 'b@example.org');
    });

    test('a colon inside a quoted parameter does not end the name', () {
      final draft = one([
        'FN:X',
        'ADR;LABEL="Herr X: Weg 1";TYPE=home:;;Weg 1;Ort;;12345;',
      ]);
      expect(draft.address, 'Weg 1\n12345 Ort');
    });

    test('only the first address, with post box and addition', () {
      final draft = one([
        'FN:X',
        r'ADR:Postfach 7;Hinterhaus;Weg 1\, links;Ort;NRW;12345;Deutschland',
        'ADR:;;Zweite 2;Anderswo;;;',
      ]);
      expect(
        draft.address,
        'Postfach 7\nHinterhaus\nWeg 1, links\n12345 Ort\nNRW\nDeutschland',
      );
    });

    test('the category the card names, by key or by name', () {
      const categories = [
        (key: 'doctor', name: 'Arzt'),
        (key: 'nachbarn', name: 'Nachbarn'),
        (key: 'misc', name: 'Sonstiges'),
      ];
      ContactDraft with_(String named) =>
          one(['FN:X', 'CATEGORIES:$named'], categories: categories);
      expect(with_('doctor').category, 'doctor');
      expect(with_(r'Familie\,ARZT').category, 'doctor');
      expect(with_('Die Nachbarn').category, 'nachbarn');
      expect(with_('Freunde').category, otherCategory);
      expect(one(['FN:X'], categories: categories).category, otherCategory);
      expect(one(['FN:X', 'CATEGORIES:doctor']).category, otherCategory);
    });

    test('a birthday in every way it is written', () {
      (String, bool)? read(String value, [String params = '']) {
        final found = readVCardBirthday(value, params);
        return found == null
            ? null
            : (found.day.toIso8601String().substring(0, 10), found.yearUnknown);
      }

      expect(read('1990-07-18'), ('1990-07-18', false));
      expect(read('19900718'), ('1990-07-18', false));
      expect(read('1990'), ('1990-01-01', false));
      expect(read(''), isNull);
      expect(read('irgendwann'), isNull);
      expect(read('1990-13-40'), isNull);
      expect(read('1990-02-30'), isNull);
      // With a time: the day as it stands, without reckoning.
      expect(read('1953-10-15T23:10:00Z'), ('1953-10-15', false));
      expect(read('19531015T231000Z'), ('1953-10-15', false));
      expect(read('1990-07-18T00:00:00+02:00'), ('1990-07-18', false));
      expect(read('1987-09-27T23:30:00-06:00', 'VALUE=date-time'), (
        '1987-09-27',
        false,
      ));
      expect(read('T102200Z'), isNull);
      // Without a year.
      expect(read('--0718'), ('2000-07-18', true));
      expect(read('--07-18'), ('2000-07-18', true));
      expect(read('--0718T1200'), ('2000-07-18', true));
      expect(read('--0230'), isNull);
      expect(read('1604-07-18', 'X-APPLE-OMIT-YEAR=1604'), (
        '2000-07-18',
        true,
      ));
      expect(read('1604-02-29', 'VALUE=date;X-APPLE-OMIT-YEAR=1604'), (
        '2000-02-29',
        true,
      ));
      expect(read('1604-07-18'), ('2000-07-18', true));
      expect(read('1604-07-18T00:00:00Z', 'x-apple-omit-year=1604'), (
        '2000-07-18',
        true,
      ));
      expect(read('1990-07-18', 'X-APPLE-OMIT-YEAR=1604'), (
        '1990-07-18',
        false,
      ));
    });

    test('the birthday of a card goes to the server as it takes it', () {
      final apple = one(['FN:A', 'BDAY;X-APPLE-OMIT-YEAR=1604:1604-03-15']);
      expect(apple.sentBirthday, '2000-03-15');
      expect(apple.birthdayYearUnknown, isTrue);
      final four = one(['FN:B', 'BDAY:--0315']);
      expect(four.sentBirthday, '2000-03-15');
      expect(four.birthdayYearUnknown, isTrue);
      final known = one(['FN:C', 'BDAY;VALUE=DATE:19850309']);
      expect(known.sentBirthday, '1985-03-09');
      expect(known.birthdayYearUnknown, isFalse);
      expect(one(['FN:D']).birthday, isNull);
      expect(one(['FN:E', 'BDAY:gestern']).birthday, isNull);
    });

    test('a name in quoted-printable, also over two lines', () {
      final whole = one([
        'N;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:Y=C4=B1lmaz;Ay=C5=9Fe;;;',
        'FN;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:Ay=C5=9Fe Y=C4=B1lmaz',
      ]);
      expect(whole.lastName, 'Yılmaz');
      expect(whole.firstName, 'Ayşe');

      final broken = one([
        'N;ENCODING=QUOTED-PRINTABLE;CHARSET=UTF-8:Y=C4=B1lmaz;Ay=C5=',
        '=9Fe;;;',
      ]);
      expect(broken.lastName, 'Yılmaz');
      expect(broken.firstName, 'Ayşe');

      final latin = one([
        'N;QUOTED-PRINTABLE;CHARSET=ISO-8859-1:M=FCller;J=F6rg;;;',
        'NOTE;ENCODING=QUOTED-PRINTABLE:Gr=C3=BC=C3=9Fe=0D=0Aaus K=C3=B6ln',
      ]);
      expect(latin.name, 'Jörg Müller');
      expect(latin.notes, 'Grüße\r\naus Köln');
    });

    test('an equals sign in a value that is not declared stays', () {
      expect(
        one(['FN:F', 'NOTE:a=C4=B1 bleibt roh']).notes,
        'a=C4=B1 bleibt roh',
      );
    });

    test('a photo over many lines is passed over', () {
      final draft = one([
        'FN:Mit Bild',
        'PHOTO;ENCODING=b;TYPE=JPEG:/9j/4AAQSkZJRgABAQ',
        for (var i = 0; i < 2000; i++) ' AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
        'TEL:1',
      ]);
      expect(draft.name, 'Mit Bild');
      expect(draft.phones.single.value, '1');
    });

    test('more contacts than the app takes are left out and said', () {
      final text = [
        for (var i = 0; i < 5; i++) card(['FN:Kontakt $i']),
        card(['TEL:1']),
      ].join('\r\n');
      final some = readVCards(text, max: 3);
      expect(some.contacts.map((c) => c.draft.name), [
        'Kontakt 0',
        'Kontakt 1',
        'Kontakt 2',
      ]);
      expect(some.more, isTrue);
      final all = readVCards(text, max: 5);
      expect(all.contacts, hasLength(5));
      expect(all.more, isFalse);
      expect(all.nameless, 1);
      expect(contactImportMax, 500);
    });

    test('a card without a name is called after the company, or else after '
        'the e-mail address', () {
      expect(
        one([r'ORG:Stadtwerke\, Köln;Abrechnung', 'EMAIL:a@b.de']).name,
        'Stadtwerke, Köln',
      );
      expect(one(['N:;;;;', 'FN:', 'EMAIL:a@b.de']).name, 'a@b.de');
      expect(one(['N:Berg;Jana;;;', 'ORG:Stadtwerke']).name, 'Jana Berg');
      // A number alone is no name.
      expect(readVCards(card(['TEL:0221 1'])).contacts, isEmpty);
    });

    test('what the server would not take is cut or left out, and the '
        'contact says so', () {
      VCardContact read(List<String> lines) =>
          readVCards(card(lines)).contacts.single;

      final long = read([
        'N:${'n' * 250};${'v' * 250};${'z' * 250};${'t' * 150};${'s' * 150}',
      ]);
      expect(long.fitted, isTrue);
      expect(long.draft.name, hasLength(contactNameMax));
      expect(long.draft.firstName, '');
      expect(long.draft.prefix, hasLength(contactNamePartMax));
      expect(long.draft.suffix, hasLength(contactNamePartMax));
      expect(long.draft.fault, isNull);

      final together = read(['N:${'n' * 150};${'v' * 150};;;']);
      expect(together.fitted, isTrue);
      expect(together.draft.lastName, hasLength(contactNameMax));
      expect(together.draft.fault, isNull);

      final entries = read([
        'FN:X',
        for (var i = 0; i < 22; i++) 'TEL:$i',
        'TEL:${'9' * 101}',
        'TEL;TYPE=X-${'l' * 60}:77',
        'EMAIL:keine',
        'EMAIL:${'a' * 255}@b',
        'EMAIL:a@b',
      ]);
      expect(entries.fitted, isTrue);
      expect(entries.draft.phones, hasLength(contactEntriesMax));
      expect(entries.draft.emails.single.value, 'a@b');
      expect(entries.draft.fault, isNull);

      final label = read(['FN:X', 'TEL;TYPE=X-${'l' * 60}:77']);
      expect(label.fitted, isTrue);
      expect(label.draft.phones.single.label, hasLength(contactLabelMax));

      final texts = read([
        'FN:X',
        'NOTE:${'n' * 5001}',
        'ADR:;;${'s' * 6000};;;;',
      ]);
      expect(texts.fitted, isTrue);
      expect(texts.draft.notes, hasLength(contactTextMax));
      expect(texts.draft.address, hasLength(contactTextMax));
      expect(texts.draft.fault, isNull);

      expect(read(['FN:X', 'NOTE:${'n' * 5000}']).fitted, isFalse);
    });

    test('the bytes of a file are read as UTF-8, with or without its '
        'mark', () {
      final bytes = utf8.encode(card(['FN:Jörg Müller']));
      expect(
        readVCards(decodeVCard(bytes)).contacts.single.draft.name,
        'Jörg Müller',
      );
      expect(
        readVCards(decodeVCard([0xEF, 0xBB, 0xBF, ...bytes]))
            .contacts
            .single
            .draft
            .name,
        'Jörg Müller',
      );
      // Latin-1 without a declaration, as older phones write it.
      expect(
        readVCards(decodeVCard(latin1.encode(card(['FN:Jörg']))))
            .contacts
            .single
            .draft
            .name,
        'Jörg',
      );
    });

    test('a vCard is known by its kind or by the end of its name', () {
      expect(isVCardFile('kontakt.bin', 'text/x-vcard'), isTrue);
      expect(isVCardFile('', 'text/vcard; charset=utf-8'), isTrue);
      expect(isVCardFile('', 'TEXT/DIRECTORY'), isTrue);
      expect(isVCardFile('Petra.VCF ', 'application/octet-stream'), isTrue);
      expect(isVCardFile('Petra.vcf', null), isTrue);
      expect(isVCardFile('Petra.pdf', 'application/pdf'), isFalse);
      expect(isVCardFile('vcf', null), isFalse);
    });
  });

  group('there and back', () {
    test('what is written is read again as it was', () {
      final draft = readVCards(
        writeVCard(Contact.fromRow(petra)!),
        categories: const [(key: 'doctor', name: 'Arzt')],
      ).contacts.single;
      expect(draft.fitted, isFalse);
      expect(draft.draft.firstName, 'Petra');
      expect(draft.draft.lastName, 'Özdemir');
      expect(draft.draft.prefix, 'Dr.');
      expect(draft.draft.category, 'doctor');
      expect(
        [
          for (final phone in draft.draft.phones)
            '${phone.value} ${phone.label}',
        ],
        [
          '+49 221 1234567 Praxis',
          '+49 171 7654321 cell',
          '+49 221 1234568 Büro unten',
          '110 null',
        ],
      );
      expect(draft.draft.emails.single.label, 'work');
      expect(draft.draft.address, 'Parkstraße 12\n50667 Köln\nDeutschland');
      expect(draft.draft.sentBirthday, '1975-03-14');
      expect(
        draft.draft.notes,
        'Mittwochnachmittag geschlossen,\nsonst bis 18 Uhr',
      );
    });

    test('a birthday without a year and an address as one text', () {
      final draft = readVCards(
        writeVCard(
          Contact.fromRow({
            'id': 8,
            'name': 'Familie Zimmer',
            'address': 'Am Hang 3\n50999 Köln',
            'birthday': '2000-02-29',
            'birthday_year_unknown': 1,
          })!,
        ),
      ).contacts.single.draft;
      expect(draft.lastName, 'Familie Zimmer');
      expect(draft.address, 'Am Hang 3\n50999 Köln');
      expect(draft.sentBirthday, '2000-02-29');
      expect(draft.birthdayYearUnknown, isTrue);
    });
  });

  group('already there', () {
    Contact held(String name, {String? first, String? last}) => Contact.fromRow(
      {'id': 1, 'name': name, 'first_name': first, 'last_name': last},
    )!;

    test('by the name as shown, turned round, and by its parts', () {
      final names = namesOf([
        held('Özdemir, Petra'),
        held('Hans  Müller'),
        held('Anna Maria Schmidt', first: 'Anna', last: 'Schmidt'),
      ]);
      bool known(List<String> lines) => nameKnown(one(lines), names);

      expect(known(['N:Özdemir;Petra;;;']), isTrue);
      expect(known(['FN:petra özdemir']), isTrue);
      expect(known(['FN:ÖZDEMIR, PETRA']), isTrue);
      expect(known(['FN:Hans Müller']), isTrue);
      expect(known(['N:Müller;Hans;;;']), isTrue);
      // Its parts match, though the names as shown do not.
      expect(known(['N:Schmidt;Anna;;;']), isTrue);
      expect(known(['FN:Schmidt Anna']), isTrue);
      expect(known(['FN:Petra']), isFalse);
      expect(known(['N:Özdemir;Peter;;;']), isFalse);
    });

    test('nobody is known where nobody is held', () {
      expect(nameKnown(one(['FN:Petra Özdemir']), namesOf(const [])), isFalse);
    });
  });
}
