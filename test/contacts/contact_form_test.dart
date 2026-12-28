import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/contacts/contact_draft.dart';
import 'package:yuvomi_mobile/core/contacts/contact_failure.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart';
import 'package:yuvomi_mobile/features/contacts/contact_form_screen.dart';
import 'package:yuvomi_mobile/features/contacts/contacts_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// What the form of a contact checks, sends and says.
void main() {
  setUpAll(initializeDateFormatting);

  const categories = [
    ContactCategory(key: 'doctor'),
    ContactCategory(key: 'craftsman'),
    ContactCategory(key: 'misc'),
    ContactCategory(key: 'nachbarn', name: 'Nachbarn'),
  ];

  Future<void> show(
    WidgetTester tester, {
    ContactDraft initial = const ContactDraft(),
    List<ContactCategory> offered = categories,
    bool lockedEmails = false,
    List<ContactAddress> fixedAddresses = const [],
    ({DateTime date, bool yearUnknown})? linkedBirthday,
    List<ContactDraft>? sent,
    ContactFailure? answer,
    VoidCallback? onSaved,
  }) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // The household names no country: numbers stand as typed.
          phoneCountryProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: ContactForm(
            title: 'Neuer Kontakt',
            initial: initial,
            categories: offered,
            lockedEmails: lockedEmails,
            fixedAddresses: fixedAddresses,
            linkedBirthday: linkedBirthday,
            onSave: (draft) async {
              sent?.add(draft);
              return answer;
            },
            onSaved: onSaved ?? () {},
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);
  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Speichern'));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('sends name, category and the numbers with what they are '
      'for', (tester) async {
    final sent = <ContactDraft>[];
    var saved = 0;
    await show(tester, sent: sent, onSaved: () => saved++);

    await tester.enterText(field('Vorname'), 'Jana');
    await tester.enterText(field('Nachname'), 'Berg');
    await tester.tap(find.text('Sonstiges'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Handwerker').last);
    await tester.pumpAndSettle();
    await tester.enterText(field('Nummer'), '0221 5550');
    await tester.enterText(field('Bezeichnung').first, 'Büro');
    await tester.tap(find.text('Nummer hinzufügen'));
    await tester.pump();
    await tester.enterText(field('Nummer').last, '0170 1');
    await save(tester);

    final draft = sent.single;
    expect(draft.name, 'Jana Berg');
    expect(draft.category, 'craftsman');
    expect(draft.sentPhones.map((p) => (p.label, p.value)), [
      ('Büro', '0221 5550'),
      (null, '0170 1'),
    ]);
    expect(draft.sentEmails, isEmpty);
    expect(saved, 1);
  });

  testWidgets('does not send a contact without a name and says so at the '
      'name', (tester) async {
    final sent = <ContactDraft>[];
    await show(tester, sent: sent);

    await tester.enterText(field('Nummer'), '0221 5550');
    await save(tester);

    expect(sent, isEmpty);
    expect(find.text('Vorname oder Nachname fehlt.'), findsOneWidget);

    await tester.enterText(field('Nachname'), 'Grundschule');
    await save(tester);
    expect(sent.single.name, 'Grundschule');
  });

  testWidgets('does not send an e-mail address without an @ and says so '
      'at the address', (tester) async {
    final sent = <ContactDraft>[];
    await show(tester, sent: sent);

    await tester.enterText(field('Nachname'), 'Berg');
    await tester.enterText(field('Adresse'), 'jana.example.org');
    await save(tester);

    expect(sent, isEmpty);
    expect(find.text('Das ist keine E-Mail-Adresse.'), findsOneWidget);
  });

  testWidgets('a row is added and taken away, and one always stays to '
      'type into', (tester) async {
    await show(
      tester,
      initial: const ContactDraft(
        lastName: 'Berg',
        phones: [ContactEntry('1'), ContactEntry('2')],
      ),
    );
    expect(field('Nummer'), findsNWidgets(2));

    await tester.tap(find.text('Nummer hinzufügen'));
    await tester.pump();
    expect(field('Nummer'), findsNWidgets(3));

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Entfernen').first);
      await tester.pump();
    }
    expect(field('Nummer'), findsOneWidget);
    expect(find.text('1'), findsNothing);
  });

  testWidgets('a birthday can go without its year', (tester) async {
    final sent = <ContactDraft>[];
    await show(
      tester,
      initial: ContactDraft(
        lastName: 'Zimmer',
        birthday: DateTime.utc(1975, 3, 14),
      ),
      sent: sent,
    );
    expect(find.text('14. März 1975'), findsOneWidget);

    await tester.tap(find.text('Jahr unbekannt'));
    await tester.pump();
    expect(find.text('14. März'), findsOneWidget);
    await save(tester);

    expect(sent.single.birthdayYearUnknown, isTrue);
    expect(sent.single.sentBirthday, '2000-03-14');
  });

  testWidgets('a birthday is taken away', (tester) async {
    final sent = <ContactDraft>[];
    await show(
      tester,
      initial: ContactDraft(
        lastName: 'Zimmer',
        birthday: DateTime.utc(1975, 3, 14),
      ),
      sent: sent,
    );

    await tester.tap(find.byTooltip('Geburtstag entfernen'));
    await tester.pump();
    expect(find.text('Nicht angegeben'), findsOneWidget);
    expect(find.text('Jahr unbekannt'), findsNothing);
    await save(tester);

    expect(sent.single.sentBirthday, isNull);
  });

  group('the date of a linked birthday', () {
    const hint = 'Kommt aus dem Modul Geburtstage und wird dort geändert.';
    final line = find.byKey(const ValueKey('contact birthday linked'));

    testWidgets('stands there as text with where it is changed, and is '
        'not to be chosen here', (tester) async {
      final sent = <ContactDraft>[];
      await show(
        tester,
        initial: const ContactDraft(lastName: 'Fritz'),
        linkedBirthday: (date: DateTime.utc(1960, 3, 2), yearUnknown: false),
        sent: sent,
      );

      expect(find.text('2. März 1960\n$hint'), findsOneWidget);
      expect(find.text('Nicht angegeben'), findsNothing);
      expect(find.byTooltip('Geburtstag entfernen'), findsNothing);
      expect(find.text('Jahr unbekannt'), findsNothing);

      await tester.tap(line);
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsNothing);

      await tester.enterText(field('Nachname'), 'Fritz Maier');
      await save(tester);
      expect(sent.single.birthday, isNull);
      expect(sent.single.sentBirthday, isNull);
    });

    testWidgets('goes without its year where the birthday has none', (
      tester,
    ) async {
      await show(
        tester,
        initial: const ContactDraft(lastName: 'Fritz'),
        linkedBirthday: (date: DateTime.utc(2000, 3, 2), yearUnknown: true),
      );

      expect(find.text('2. März\n$hint'), findsOneWidget);
    });

    testWidgets('without one the date is chosen here as before', (
      tester,
    ) async {
      await show(tester, initial: const ContactDraft(lastName: 'Fritz'));

      expect(line, findsNothing);
      expect(find.text('Nicht angegeben'), findsOneWidget);
      await tester.tap(find.text('Nicht angegeben'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
    });
  });

  testWidgets('the e-mail addresses of a member of the household stand '
      'there and are not to change', (tester) async {
    await show(
      tester,
      initial: const ContactDraft(
        lastName: 'Kind',
        emails: [ContactEntry('kind@example.org')],
      ),
      lockedEmails: true,
    );

    expect(find.text('kind@example.org'), findsOneWidget);
    expect(field('Adresse'), findsNothing);
    expect(find.text('Adresse hinzufügen'), findsNothing);
    expect(
      find.textContaining(
        'ändert das Mitglied selbst unter „Mein Profil“ oder ein Admin in der '
        'Verwaltung',
      ),
      findsOneWidget,
    );
    expect(field('Nummer'), findsOneWidget);
  });

  testWidgets('an address in parts stands there and is left alone', (
    tester,
  ) async {
    await show(
      tester,
      initial: const ContactDraft(lastName: 'Özdemir'),
      fixedAddresses: const [
        ContactAddress(['Parkstraße 12', '50667 Köln']),
      ],
    );

    expect(find.text('Parkstraße 12\n50667 Köln'), findsOneWidget);
    expect(field('Anschrift'), findsNothing);
    expect(find.textContaining('verbundenen Adressbuch'), findsOneWidget);
  });

  testWidgets('a failure is said and leaves the form with what was '
      'typed', (tester) async {
    var saved = 0;
    await show(
      tester,
      answer: const ContactFailure(ContactFailureKind.temporary),
      onSaved: () => saved++,
    );

    await tester.enterText(field('Nachname'), 'Berg');
    await save(tester);

    expect(find.textContaining('Der Server kann gerade nicht'), findsOneWidget);
    expect(find.text('Berg'), findsOneWidget);
    expect(saved, 0);
  });

  testWidgets('without a connection it says that saving needs one', (
    tester,
  ) async {
    await show(
      tester,
      answer: const ContactFailure(ContactFailureKind.offline),
    );

    await tester.enterText(field('Nachname'), 'Berg');
    await save(tester);

    expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
  });

  testWidgets('a category that is gone is said at the category, and the '
      'one chosen stays on offer', (tester) async {
    await show(
      tester,
      initial: const ContactDraft(lastName: 'Berg', category: 'vereine'),
      answer: const ContactFailure(ContactFailureKind.categoryMissing),
    );
    expect(find.text('vereine'), findsOneWidget);

    await tester.enterText(field('Nachname'), 'Berger');
    await save(tester);

    expect(
      find.text('Diese Kategorie gibt es nicht mehr. Wähle eine andere.'),
      findsOneWidget,
    );
  });

  testWidgets('a contact that is gone is said and the form closes', (
    tester,
  ) async {
    var saved = 0;
    await show(
      tester,
      initial: const ContactDraft(lastName: 'Berg'),
      answer: const ContactFailure(ContactFailureKind.gone),
      onSaved: () => saved++,
    );

    await tester.enterText(field('Nachname'), 'Berger');
    await save(tester);

    expect(find.text('Den Kontakt gibt es nicht mehr.'), findsOneWidget);
    expect(saved, 1);
  });

  testWidgets('leaving with something typed asks first', (tester) async {
    var left = 0;
    await show(tester, onSaved: () => left++);

    await tester.enterText(field('Nachname'), 'Berg');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Eingaben verwerfen?'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(left, 0);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verwerfen'));
    await tester.pumpAndSettle();
    expect(left, 1);
  });
}
