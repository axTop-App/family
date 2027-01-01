import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/contacts/contacts_held.dart';
import 'package:yuvomi_mobile/core/contacts/contact_photos.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_providers.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:go_router/go_router.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/contacts/contact_card_out.dart';
import 'package:yuvomi_mobile/core/contacts/contact_writer.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_source.dart';
import 'package:yuvomi_mobile/core/documents/folder_upload.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/contacts/contact_form_screen.dart';
import 'package:yuvomi_mobile/features/contacts/contact_screen.dart';
import 'package:yuvomi_mobile/features/contacts/contacts_providers.dart';
import 'package:yuvomi_mobile/features/contacts/contacts_screen.dart';
import 'package:yuvomi_mobile/features/documents/documents_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/core/members/member_pictures.dart';

import '../support/clipboard.dart';
import '../support/memory_session_store.dart';

/// Keeps which contacts were handed out, and answers as it is told.
class FakeCardOut implements ContactCardOut {
  final shared = <int>[];
  final toPhones = <int>[];
  var outcome = CardOutcome.done;

  @override
  Future<CardOutcome> share(Contact contact) async {
    shared.add(contact.id);
    return outcome;
  }

  @override
  Future<CardOutcome> toPhone(Contact contact) async {
    toPhones.add(contact.id);
    return outcome;
  }
}

/// A file chooser that answers what it is told.
class FakeSource implements DocumentSource {
  SourcedDocuments answer = const SourcedDocuments();
  final asked = <(List<String>, int)>[];

  @override
  Future<SourcedDocuments> pick(List<String> types, {int max = 25}) async {
    asked.add((types, max));
    return answer;
  }

  @override
  Future<SourcedDocuments> photo() => throw UnimplementedError();

  @override
  Future<SourcedTree?> tree() => throw UnimplementedError();

  @override
  Future<FetchedFile> fetch(TreeFile file) => throw UnimplementedError();
}

/// What the list of the contacts and one contact show.
void main() {
  setUpAll(initializeDateFormatting);

  Map<String, dynamic> category(String key, [String? name]) => {
    'key': key,
    'name': name,
  };

  final rows = <Map<String, dynamic>>[
    category('doctor'),
    category('school'),
    category('misc'),
    category('nachbarn', 'Nachbarn'),
    {
      'id': 5,
      'name': 'Petra Özdemir',
      'name_prefix': 'Dr.',
      'last_name': 'Özdemir',
      'category': 'doctor',
      'organization': 'Kinderarztpraxis am Park',
      'notes': 'Mittwochnachmittag geschlossen',
      'birthday': '1975-03-14',
      'website': 'kinderarzt.example',
      'phones': [
        {'label': 'Praxis', 'value': '+49 221 1234567'},
        {'label': 'Notfall', 'value': '+49 171 7654321'},
      ],
      'emails': [
        {'label': 'Praxis', 'value': 'praxis@kinderarzt.example'},
      ],
      'addresses': [
        {
          'label': 'Praxis',
          'street': 'Parkstraße 12',
          'city': 'Köln',
          'postalCode': '50667',
        },
      ],
    },
    {
      'id': 6,
      'name': 'Grundschule Lindenhof',
      'category': 'school',
      'phone': '0221 998877',
      'phones': <Object>[],
    },
    {
      'id': 8,
      'name': 'Familie Zimmer',
      'category': 'nachbarn',
      'birthday': '2000-06-01',
      'birthday_year_unknown': 1,
    },
    {
      'id': 1,
      'name': 'Dev Admin',
      'category': 'misc',
      'family_user_id': 1,
      'family_avatar_color': '#FF2D55',
    },
    // Linked from a birthday: no date of its own.
    {
      'id': 9,
      'name': 'Onkel Fritz',
      'last_name': 'Fritz',
      'category': 'misc',
      'birthday': null,
      'birthday_id': 5,
      'birthday_link_date': '1960-03-02',
      'birthday_link_year_unknown': 0,
    },
    {
      'id': 10,
      'name': 'Tante Grete',
      'category': 'misc',
      'birthday': null,
      'birthday_id': 3,
      'birthday_link_date': '2000-07-14',
      'birthday_link_year_unknown': 1,
    },
    // Its own date and a linked one that says something else.
    {
      'id': 11,
      'name': 'Oma Hilde',
      'last_name': 'Hilde',
      'category': 'misc',
      'birthday': '1950-12-24',
      'birthday_id': 2,
      'birthday_link_date': '1951-01-01',
      'birthday_link_year_unknown': 0,
    },
  ];

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    String locale = 'de',
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
          memberPicturesProvider.overrideWithValue(const {}),
          contactPhotosProvider.overrideWithValue(const {}),
        ],
        child: MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pump();
  }

  group('the list', () {
    testWidgets('shows the contacts under their category, the built-in '
        'ones named by the app', (tester) async {
      final opened = <Contact>[];
      await show(
        tester,
        ContactsList(held: ContactsHeld(rows), onOpen: opened.add),
      );

      expect(find.text('Arzt'), findsOneWidget);
      expect(find.text('Schule'), findsOneWidget);
      expect(find.text('Sonstiges'), findsOneWidget);
      expect(find.text('Nachbarn'), findsOneWidget);
      expect(find.text('Dr. Petra Özdemir'), findsOneWidget);
      expect(find.text('Kinderarztpraxis am Park'), findsOneWidget);
      expect(find.text('0221 998877'), findsOneWidget);

      await tester.tap(find.text('Grundschule Lindenhof'));
      expect(opened.single.id, 6);
    });

    testWidgets('searches by number and says where nothing is '
        'found', (tester) async {
      await show(
        tester,
        ContactsList(held: ContactsHeld(rows), onOpen: (_) {}),
      );

      await tester.enterText(find.byType(TextField), '7654');
      await tester.pump();
      expect(find.text('Dr. Petra Özdemir'), findsOneWidget);
      expect(find.text('Grundschule Lindenhof'), findsNothing);
      expect(find.text('Schule'), findsNothing);

      await tester.enterText(find.byType(TextField), 'gibt es nicht');
      await tester.pump();
      expect(find.text('Nichts gefunden'), findsOneWidget);
    });

    testWidgets('says that there are none and offers to file the first, '
        'without a word about the web app', (tester) async {
      var created = 0;
      await show(
        tester,
        ContactsList(
          held: ContactsHeld([category('doctor')]),
          onOpen: (_) {},
          onCreate: () => created++,
        ),
      );

      expect(find.text('Noch keine Kontakte'), findsOneWidget);
      expect(find.textContaining('Web-App'), findsNothing);
      await tester.tap(find.text('Kontakt anlegen'));
      expect(created, 1);
    });

    testWidgets('offers nothing to an account that may only read', (
      tester,
    ) async {
      await show(
        tester,
        ContactsList(held: ContactsHeld([category('doctor')]), onOpen: (_) {}),
      );

      expect(find.text('Noch keine Kontakte'), findsOneWidget);
      expect(find.text('Kontakt anlegen'), findsNothing);
    });

    testWidgets('names the categories in English', (tester) async {
      await show(
        tester,
        ContactsList(held: ContactsHeld(rows), onOpen: (_) {}),
        locale: 'en',
      );
      expect(find.text('Doctor'), findsOneWidget);
      expect(find.text('Other'), findsOneWidget);
      expect(find.text('Search contacts'), findsOneWidget);
    });
  });

  group('choosing a vCard file', () {
    late FakeSource source;

    Future<void> show(WidgetTester tester) async {
      source = FakeSource();
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => pickContactCard(context, ref),
                  child: const Text('wählen'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/more/contacts/import',
            builder: (context, state) => Scaffold(
              body: Text('Einlesen: ${(state.extra as SharedFile).name}'),
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [documentSourceProvider.overrideWithValue(source)],
          child: MaterialApp.router(
            routerConfig: router,
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('asks for one file that is a vCard and opens the page '
        'with it', (tester) async {
      await show(tester);
      source.answer = const SourcedDocuments(
        files: [SharedFile(path: '/x/1.bin', name: 'kontakte.vcf', size: 120)],
      );

      await tester.tap(find.text('wählen'));
      await tester.pumpAndSettle();

      expect(source.asked.single.$1, [
        'text/x-vcard',
        'text/vcard',
        'text/directory',
      ]);
      expect(source.asked.single.$2, 1);
      expect(find.text('Einlesen: kontakte.vcf'), findsOneWidget);
    });

    testWidgets('says nothing where the person gave up', (tester) async {
      await show(tester);

      await tester.tap(find.text('wählen'));
      await tester.pumpAndSettle();

      expect(find.text('wählen'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('says so where the file could not be read or nothing '
        'lets one be chosen', (tester) async {
      await show(tester);
      source.answer = const SourcedDocuments(
        failure: DocumentSourceFailure.unreadable,
      );
      await tester.tap(find.text('wählen'));
      await tester.pumpAndSettle();
      expect(find.text('Die Datei ließ sich nicht lesen.'), findsOneWidget);
      expect(find.text('wählen'), findsOneWidget);

      source.answer = const SourcedDocuments(
        failure: DocumentSourceFailure.noApp,
      );
      await tester.tap(find.text('wählen'));
      await tester.pumpAndSettle();
      expect(
        find.text('Auf diesem Gerät gibt es dafür keine App.'),
        findsOneWidget,
      );
    });
  });

  group('the page of a contact', () {
    late AppDatabase db;
    late FakeCardOut cards;
    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      cards = FakeCardOut();
    });
    tearDown(() => db.close());

    Future<void> open(
      WidgetTester tester,
      int id, {
      String access = 'write',
    }) async {
      final writer = ContactWriter(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: 'secret',
        ),
        store: AreaStore(db),
        refresh: () async {},
        refreshRights: () async {},
        sessionEnded: () async {},
      );
      final session = Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: 'secret',
        account: Account(
          user: const SessionUser(
            id: 1,
            username: 'dev',
            displayName: 'Dev Admin',
            avatarColor: '#FF2D55',
          ),
          modules: {'contacts': access},
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
            areaRowsProvider(contactsArea)
                .overrideWith((ref) => Stream.value(rows)),
            contactWriterProvider.overrideWithValue(writer),
            contactPhotosProvider.overrideWithValue(const {}),
            phoneCountryProvider.overrideWith((ref) => Stream.value(null)),
            contactCardOutProvider.overrideWithValue(cards),
          ],
          child: MaterialApp(
            locale: const Locale('de'),
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: ContactScreen(contactId: id),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
    }

    testWidgets('offers changing and deleting to an account that may '
        'write', (tester) async {
      await open(tester, 6);

      expect(find.text('Grundschule Lindenhof'), findsOneWidget);
      expect(find.byTooltip('Kontakt ändern'), findsOneWidget);
      await openMenu(tester);
      expect(find.text('Löschen'), findsOneWidget);
      // Since Nr. 61 the app has no way into the web app for contacts.
      expect(find.text('In der Web-App öffnen'), findsNothing);
    });

    testWidgets('offers neither to an account that may only read', (
      tester,
    ) async {
      await open(tester, 6, access: 'read');

      expect(find.text('Grundschule Lindenhof'), findsOneWidget);
      expect(find.byTooltip('Kontakt ändern'), findsNothing);
      await openMenu(tester);
      expect(find.text('Löschen'), findsNothing);
    });

    testWidgets('lets the contact of a member of the household be changed, '
        'not deleted', (tester) async {
      await open(tester, 1);

      expect(find.byTooltip('Kontakt ändern'), findsOneWidget);
      await openMenu(tester);
      expect(find.text('Löschen'), findsNothing);
    });

    testWidgets('hands the contact to the share menu and to the contacts '
        'of the phone, also for an account that may only read', (tester) async {
      await open(tester, 5, access: 'read');

      await openMenu(tester);
      expect(find.text('Löschen'), findsNothing);
      await tester.tap(find.text('Teilen'));
      await tester.pumpAndSettle();
      expect(cards.shared, [5]);
      expect(cards.toPhones, isEmpty);
      expect(find.byType(SnackBar), findsNothing);

      await openMenu(tester);
      await tester.tap(find.text('In Telefonkontakte übernehmen'));
      await tester.pumpAndSettle();
      expect(cards.toPhones, [5]);
    });

    testWidgets('says so where nothing on the device takes a vCard, or '
        'the card could not be written', (tester) async {
      await open(tester, 6);

      cards.outcome = CardOutcome.noApp;
      await openMenu(tester);
      await tester.tap(find.text('In Telefonkontakte übernehmen'));
      await tester.pumpAndSettle();
      expect(
        find.text('Auf diesem Gerät kann das nichts öffnen.'),
        findsOneWidget,
      );

      cards.outcome = CardOutcome.failed;
      await openMenu(tester);
      await tester.tap(find.text('Teilen'));
      await tester.pumpAndSettle();
      expect(find.text('Die vCard ließ sich nicht erstellen.'), findsOneWidget);
    });

    testWidgets('asks before it deletes', (tester) async {
      await open(tester, 6);

      await openMenu(tester);
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();

      expect(find.text('Kontakt löschen?'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(find.text('Grundschule Lindenhof'), findsOneWidget);
    });
  });

  group('one contact', () {
    testWidgets('shows every number, e-mail address and address with what '
        'it is for, and hands them on at a tap', (tester) async {
      final opened = <Uri>[];
      await show(
        tester,
        ContactView(
          contact: contactOf(rows, 5)!,
          category: const ContactCategory(key: 'doctor'),
          open: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      );

      expect(find.text('Dr. Petra Özdemir'), findsOneWidget);
      expect(find.text('Arzt'), findsOneWidget);
      expect(find.text('Telefon · Praxis'), findsOneWidget);
      expect(find.text('Telefon · Notfall'), findsOneWidget);
      expect(find.text('E-Mail · Praxis'), findsOneWidget);
      expect(find.text('Parkstraße 12\n50667 Köln'), findsOneWidget);
      expect(find.text('14. März 1975'), findsOneWidget);
      expect(find.text('Mittwochnachmittag geschlossen'), findsOneWidget);

      await tester.tap(find.text('+49 171 7654321'));
      await tester.tap(find.text('praxis@kinderarzt.example'));
      await tester.tap(find.text('kinderarzt.example'));
      await tester.tap(find.text('Parkstraße 12\n50667 Köln'));
      await tester.pump();
      expect(
        [for (final uri in opened) '$uri'],
        [
          'tel:+491717654321',
          'mailto:praxis@kinderarzt.example',
          'https://kinderarzt.example',
          'geo:0,0?q=Parkstra%C3%9Fe%2012%2C%2050667%20K%C3%B6ln',
        ],
      );
      expect(find.textContaining('nichts öffnen'), findsNothing);
    });

    testWidgets('an address is copied as it stands; one with a link opens '
        'no maps app', (tester) async {
      final copied = copiedIn(tester);
      final opened = <Uri>[];
      await show(
        tester,
        ContactView(
          contact: Contact.fromRow({
            'id': 30,
            'name': 'Büro',
            'category': 'misc',
            'addresses': [
              {'street': 'Parkstraße 12', 'city': 'Köln'},
              {'street': 'https://meet.example/a'},
            ],
          })!,
          open: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      );

      await tester.tap(find.byTooltip('Adresse Parkstraße 12, Köln kopieren'));
      await tester.pump();
      expect(copied, ['Parkstraße 12\nKöln']);
      expect(find.text('Adresse kopiert'), findsOneWidget);

      await tester.tap(find.text('https://meet.example/a'));
      await tester.pump();
      expect(opened, isEmpty);
      expect(find.textContaining('nichts öffnen'), findsNothing);
    });

    testWidgets('a nickname from an address book stands there as '
        '"Spitzname"', (tester) async {
      final row = {
        ...rows.firstWhere((r) => r['id'] == 6),
        'nickname': 'Hildchen',
      };
      final contact = Contact.fromRow(row)!;
      expect(contact.nickname, 'Hildchen');

      await show(tester, ContactView(contact: contact));

      expect(find.text('Spitzname'), findsOneWidget);
      expect(find.text('Hildchen'), findsOneWidget);
      // Only to read: a tap hands nothing on.
      await tester.tap(find.text('Hildchen'));
      await tester.pump();
      expect(find.textContaining('nichts öffnen'), findsNothing);
    });

    testWidgets('no nickname, no line', (tester) async {
      for (final nickname in [null, '', '   ']) {
        final contact = Contact.fromRow({
          ...rows.firstWhere((r) => r['id'] == 6),
          'nickname': nickname,
        })!;
        expect(contact.nickname, isNull);

        await show(tester, ContactView(contact: contact));

        expect(find.text('Spitzname'), findsNothing);
      }
    });

    testWidgets('a plain number stands without a label', (tester) async {
      await show(tester, ContactView(contact: contactOf(rows, 6)!));
      expect(find.text('0221 998877'), findsOneWidget);
      expect(find.text('Telefon'), findsOneWidget);
    });

    testWidgets('a birthday without a year shows day and month, a member '
        'of the household is named as one', (tester) async {
      await show(tester, ContactView(contact: contactOf(rows, 8)!));
      expect(find.text('1. Juni'), findsOneWidget);

      await show(tester, ContactView(contact: contactOf(rows, 1)!));
      expect(find.text('Mitglied des Haushalts'), findsOneWidget);
    });

    testWidgets('a contact without a date of its own shows that of the '
        'linked birthday, its own date comes first', (tester) async {
      await show(tester, ContactView(contact: contactOf(rows, 9)!));
      expect(find.text('Geburtstag'), findsOneWidget);
      expect(find.text('2. März 1960'), findsOneWidget);

      await show(tester, ContactView(contact: contactOf(rows, 10)!));
      expect(find.text('14. Juli'), findsOneWidget);

      await show(tester, ContactView(contact: contactOf(rows, 11)!));
      expect(find.text('24. Dezember 1950'), findsOneWidget);
      expect(find.text('1. Januar 1951'), findsNothing);

      await show(tester, ContactView(contact: contactOf(rows, 6)!));
      expect(find.text('Geburtstag'), findsNothing);
    });

    testWidgets('the form of such a contact shows the linked date as '
        'text; with a date of its own it is chosen as before', (tester) async {
      Future<void> edit(int id) async {
        tester.view.physicalSize = const Size(1080, 4000);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey(id),
            overrides: [
              phoneCountryProvider.overrideWith((ref) => Stream.value(null)),
              sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
              areaRowsProvider(contactsArea)
                  .overrideWith((ref) => Stream.value(rows)),
              contactWriterProvider.overrideWithValue(null),
            ],
            child: MaterialApp(
              locale: const Locale('de'),
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: ContactFormScreen(contactId: id),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
      }

      final linked = find.byKey(const ValueKey('contact birthday linked'));

      await edit(9);
      expect(linked, findsOneWidget);
      expect(
        find.text(
          '2. März 1960\n'
          'Kommt aus dem Modul Geburtstage und wird dort geändert.',
        ),
        findsOneWidget,
      );

      await edit(11);
      expect(linked, findsNothing);
      expect(find.text('24. Dezember 1950'), findsOneWidget);
      expect(find.byTooltip('Geburtstag entfernen'), findsOneWidget);

      await edit(6);
      expect(linked, findsNothing);
      expect(find.text('Nicht angegeben'), findsOneWidget);
    });

    testWidgets('says so where nothing on the device takes the '
        'address', (tester) async {
      await show(
        tester,
        ContactView(contact: contactOf(rows, 6)!, open: (_) async => false),
      );

      await tester.tap(find.text('0221 998877'));
      await tester.pump();

      expect(
        find.text('Auf diesem Gerät kann das nichts öffnen.'),
        findsOneWidget,
      );
    });
  });
}
