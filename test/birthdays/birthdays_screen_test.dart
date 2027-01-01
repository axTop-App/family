import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_providers.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/birthdays/birthday_writer.dart';
import 'package:yuvomi_mobile/core/birthdays/birthdays.dart';
import 'package:yuvomi_mobile/core/birthdays/birthdays_held.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/members/member_pictures.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_origins.dart';
import 'package:yuvomi_mobile/core/widgets/square_photo_flow.dart';
import 'package:yuvomi_mobile/features/birthdays/birthday_form_screen.dart';
import 'package:yuvomi_mobile/features/birthdays/birthday_import_screen.dart';
import 'package:yuvomi_mobile/features/birthdays/birthday_screen.dart';
import 'package:yuvomi_mobile/features/birthdays/birthdays_providers.dart';
import 'package:yuvomi_mobile/features/birthdays/birthdays_screen.dart';
import 'package:yuvomi_mobile/features/more/more_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart'
    show membersProvider;
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// What the list, a birthday and the form show, and what the form sends.
void main() {
  setUpAll(initializeDateFormatting);

  final today = DateTime.utc(2026, 12, 13);
  final rows = <Map<String, dynamic>>[
    {
      'id': 1,
      'name': 'Oma Grete',
      'birth_date': '1941-12-20',
      'notes': 'Tulpen',
      'reminder_offset': '1440',
      'calendar_event_id': 5,
    },
    {
      'id': 2,
      'name': 'Tante Ilse',
      'birth_date': '2000-03-07',
      'year_unknown': 1,
      'name_day': '11-19',
      'reminder_offset': '20160',
    },
    {
      'id': 3,
      'name': 'Ada',
      'birth_date': '1988-12-14',
      'family_user_id': 1,
      'family_display_name': 'Ada',
      'family_avatar_color': '#FF2D55',
    },
    {'id': 4, 'name': 'Ben', 'birth_date': '2015-12-13'},
  ];
  const memorial = {
    'id': 5,
    'name': 'Opa Karl',
    'kind': 'memorial',
    'birth_date': '2020-01-01',
  };

  Session session(String access, {Set<String> off = const {}}) => Session(
    server: Uri.parse('https://yuvomi.test'),
    credential: 'secret',
    disabledModules: off,
    account: Account(
      user: const SessionUser(
        id: 2,
        username: 'ben',
        displayName: 'Ben',
        avatarColor: '#34C759',
      ),
      modules: {'calendar': access},
    ),
  );

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    Session? signedIn,
    List<Override> overrides = const [],
    bool routed = false,
  }) async {
    const delegates = [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(signedIn)),
          memberPicturesProvider.overrideWithValue(const {}),
          householdZoneProvider.overrideWith(
            (ref) => Stream.value('Europe/Berlin'),
          ),
          ...overrides,
        ],
        child: routed
            ? MaterialApp.router(
                locale: const Locale('de'),
                localizationsDelegates: delegates,
                supportedLocales: AppLocalizations.supportedLocales,
                routerConfig: GoRouter(
                  routes: [GoRoute(path: '/', builder: (_, _) => child)],
                ),
              )
            : MaterialApp(
                locale: const Locale('de'),
                localizationsDelegates: delegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: child,
              ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  group('the list', () {
    testWidgets('orders by the next birthday, counts the days and the age, '
        'and searches', (tester) async {
      final opened = <int>[];
      await show(
        tester,
        Scaffold(
          body: BirthdaysList(
            held: BirthdaysHeld(rows),
            today: today,
            onOpen: (b) => opened.add(b.id),
          ),
        ),
      );

      final names = [
        for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
          ((tile.title! as Text).data),
      ];
      expect(names, ['Ben', 'Ada', 'Oma Grete', 'Tante Ilse']);
      expect(find.text('Heute'), findsOneWidget);
      expect(find.text('morgen'), findsOneWidget);
      expect(find.text('in 7 Tagen'), findsOneWidget);
      expect(find.text('20. Dezember 1941 · wird 85'), findsOneWidget);
      // Without a year there is no age.
      expect(find.text('7. März'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'ilse');
      await tester.pump();
      expect(find.text('Oma Grete'), findsNothing);
      await tester.tap(find.text('Tante Ilse'));
      expect(opened, [2]);

      await tester.enterText(find.byType(TextField), 'Xaver');
      await tester.pump();
      expect(find.text('Kein Geburtstag passt zur Suche.'), findsOneWidget);
    });

    testWidgets('names an anniversary and a memorial day and counts their '
        'years, not an age', (tester) async {
      await show(
        tester,
        Scaffold(
          body: BirthdaysList(
            held: BirthdaysHeld(const [
              {
                'id': 1,
                'name': 'Hochzeit',
                'kind': 'anniversary',
                'birth_date': '2014-12-20',
              },
              {
                'id': 2,
                'name': 'Opa Karl',
                'kind': 'memorial',
                'birth_date': '2025-12-21',
              },
              {
                'id': 3,
                'name': 'Einzug',
                'kind': 'other',
                'birth_date': '2000-12-22',
                'year_unknown': 1,
              },
              // A kind a later server may bring reads as a birthday.
              {
                'id': 4,
                'name': 'Neu',
                'kind': 'later',
                'birth_date': '2000-12-23',
              },
            ]),
            today: today,
            onOpen: (_) {},
          ),
        ),
      );
      expect(
        find.text('20. Dezember 2014 · Jahrestag · 12 Jahre'),
        findsOneWidget,
      );
      expect(
        find.text('21. Dezember 2025 · Gedenktag · 1 Jahr'),
        findsOneWidget,
      );
      expect(find.text('22. Dezember · Anderer Jahrestag'), findsOneWidget);
      expect(find.text('23. Dezember 2000 · wird 26'), findsOneWidget);
      await tester.pump(Duration.zero);
    });

    testWidgets('"only mine" leaves the days that name the person', (
      tester,
    ) async {
      Widget list(List<Map<String, dynamic>> rows) => Scaffold(
        body: BirthdaysList(
          held: BirthdaysHeld(rows),
          today: today,
          me: 2,
          onOpen: (_) {},
        ),
      );
      Map<String, dynamic> named(Map<String, dynamic> row, List<Object> who) =>
          {'kind': 'birthday', ...row, 'people': who};
      const ben = {'id': 2, 'display_name': 'Ben', 'color': '#34C759'};
      await show(
        tester,
        list([
          named(rows[0], const []),
          named(memorial, const [ben]),
        ]),
      );
      expect(find.textContaining('Gedenktag · 7 Jahre · Ben'), findsOneWidget);
      await tester.tap(find.text('Nur meine'));
      await tester.pump();
      expect(find.text('Opa Karl'), findsOneWidget);
      expect(find.text('Oma Grete'), findsNothing);

      await show(tester, list([named(rows[0], const [])]));
      expect(find.text('Keine Geburtstage für dich'), findsOneWidget);
      await tester.tap(find.text('Alle Geburtstage anzeigen'));
      await tester.pump();
      expect(find.text('Oma Grete'), findsOneWidget);

      // An older server names nobody.
      await show(tester, list(rows));
      expect(find.text('Nur meine'), findsNothing);
      await tester.pump(Duration.zero);
    });

    testWidgets('offers adding only to an account that may write the '
        'calendar', (tester) async {
      Future<void> open(String access) => show(
        tester,
        const BirthdaysScreen(),
        signedIn: session(access),
        overrides: [
          areaRowsProvider(birthdaysArea)
              .overrideWith((ref) => Stream.value(rows)),
          areaLoadedProvider(birthdaysArea)
              .overrideWith((ref) => Stream.value(true)),
        ],
      );
      await open('write');
      expect(find.text('Geburtstag hinzufügen'), findsOneWidget);
      expect(find.text('Oma Grete'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());

      await open('read');
      expect(find.text('Oma Grete'), findsOneWidget);
      expect(find.text('Geburtstag hinzufügen'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  });

  group('a birthday', () {
    Future<void> open(
      WidgetTester tester,
      int id, {
      String access = 'write',
      List<Map<String, dynamic>>? held,
    }) => show(
      tester,
      BirthdayScreen(birthdayId: id),
      signedIn: session(access),
      overrides: [
        areaRowsProvider(birthdaysArea)
            .overrideWith((ref) => Stream.value(held ?? rows)),
        areaRowsProvider('contacts')
            .overrideWith((ref) => Stream.value(const [])),
        birthdayWriterProvider.overrideWithValue(
          BirthdayWriter(
            api: ApiClient(
              server: Uri.parse('https://yuvomi.test'),
              credential: 'secret',
            ),
            store: AreaStore(AppDatabase(NativeDatabase.memory())),
            refresh: () async {},
            refreshRights: () async {},
            sessionEnded: () async {},
          ),
        ),
      ],
    );

    testWidgets('shows the name day, the reminder and the notes', (
      tester,
    ) async {
      await open(tester, 2);
      expect(find.text('Tante Ilse'), findsOneWidget);
      expect(find.text('Namenstag am 19. November'), findsOneWidget);
      expect(find.text('2 Wochen vorher'), findsOneWidget);

      await open(tester, 1);
      expect(find.text('1 Tag vorher'), findsOneWidget);
      expect(find.text('Tulpen'), findsOneWidget);
    });

    testWidgets('says before deleting a member\'s birthday that the profile '
        'loses the date', (tester) async {
      await open(tester, 3);
      expect(find.byTooltip('Geburtstag bearbeiten'), findsOneWidget);
      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('verschwindet aus dem Profil von Ada'),
        findsOneWidget,
      );
    });

    testWidgets('a memorial day is never called a birthday', (tester) async {
      await open(tester, 5, held: [memorial]);
      expect(find.textContaining('Gedenktag'), findsOneWidget);
      expect(find.textContaining('Nächstes Mal am'), findsOneWidget);
      expect(find.byIcon(Icons.cake_outlined), findsNothing);
      expect(find.byTooltip('Eintrag bearbeiten'), findsOneWidget);
      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Eintrag löschen?'), findsOneWidget);
      // Only the area keeps its name.
      expect(find.textContaining('Geburtstag'), findsOneWidget);
      expect(find.text('Geburtstage'), findsOneWidget);
    });

    testWidgets('offers neither changing nor deleting to an account that may '
        'only read', (tester) async {
      await open(tester, 1, access: 'read');
      expect(find.text('Oma Grete'), findsOneWidget);
      expect(find.byTooltip('Geburtstag bearbeiten'), findsNothing);
      // Nothing is left in the menu, so there is none.
      expect(find.byTooltip('Mehr'), findsNothing);
      expect(find.text('Löschen'), findsNothing);
    });
  });

  group('the form', () {
    late FakeServer server;
    late AppDatabase db;
    late AreaStore store;

    setUp(() {
      server = FakeServer()..clock = () => DateTime.utc(2026, 12, 13, 12);
      db = AppDatabase(NativeDatabase.memory());
      store = AreaStore(db);
    });

    tearDown(() => db.close());

    Future<void> open(WidgetTester tester, {int? id}) async {
      final writer = BirthdayWriter(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        store: store,
        refresh: () async {},
        refreshRights: () async {},
        sessionEnded: () async {},
      );
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      await show(
        tester,
        BirthdayFormScreen(birthdayId: id),
        signedIn: session('write'),
        routed: true,
        overrides: [
          birthdayWriterProvider.overrideWithValue(writer),
          areaStoreProvider.overrideWithValue(store),
          databaseProvider.overrideWithValue(db),
          membersProvider.overrideWith(
            (ref) => Stream.value(const [
              MemberRow(id: 1, displayName: 'Ada', avatarColor: '#FF3B30'),
              MemberRow(id: 2, displayName: 'Ben', avatarColor: '#34C759'),
            ]),
          ),
        ],
      );
      await tester.pump();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        // The database lets go of what the page watched on the next turn.
        await tester.pump(const Duration(seconds: 1));
      });
    }

    testWidgets('a new birthday needs a name and a date', (tester) async {
      await open(tester);
      await tester.tap(find.text('Speichern'));
      await tester.pump();
      expect(find.text('Name ist erforderlich'), findsOneWidget);
      expect(find.text('Bitte das Geburtsdatum wählen.'), findsOneWidget);
      expect(server.bodies['POST /birthdays'], isNull);
    });

    testWidgets('a change sends only what changed, and a reminder of its '
        'own with its number and unit', (tester) async {
      final id = server.addBirthday(
        'Oma Grete',
        '1941-12-20',
        fields: {'notes': 'Tulpen', 'reminder_offset': '1440'},
      );
      await store.put(
        birthdaysArea,
        '$id',
        birthdayRow(server.birthdays.single),
      );
      await open(tester, id: id);

      expect(find.text('1 Tag vorher'), findsOneWidget);
      await tester.tap(find.byKey(const Key('birthday reminder')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eigene Angabe').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('birthday reminder amount')),
        '0',
      );
      await tester.tap(find.text('Speichern'));
      await tester.pump();
      expect(
        find.text(
          'Für die eigene Erinnerung eine ganze Zahl von 1 bis 999 '
          'eingeben.',
        ),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('birthday reminder amount')),
        '3',
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.bodies['PUT /birthdays/$id'], {
        'reminder_offset': 'custom',
        'reminder_custom_amount': 3,
        'reminder_custom_unit': 'days',
      });
      expect(server.birthdays.single['notes'], 'Tulpen');
    });

    testWidgets('an anniversary has no name day, and saving leaves its kind '
        'alone', (tester) async {
      final id = server.addBirthday(
        'Hochzeit',
        '2017-01-12',
        fields: {'kind': 'anniversary'},
      );
      await store.put(
        birthdaysArea,
        '$id',
        birthdayRow(server.birthdays.single),
      );
      await open(tester, id: id);
      expect(find.text('Eintrag bearbeiten'), findsOneWidget);
      expect(find.byKey(const Key('birthday name day month')), findsNothing);
      expect(find.text('Datum'), findsOneWidget);
      expect(find.textContaining('Geburt'), findsNothing);

      await tester.enterText(find.widgetWithText(TextField, 'Notizen'), 'Rom');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.bodies['PUT /birthdays/$id'], {'notes': 'Rom'});
      expect(server.birthdays.single['kind'], 'anniversary');
    });

    Future<void> choose(WidgetTester tester, String kind) async {
      await tester.tap(find.byKey(const Key('birthday kind')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(kind).last);
      await tester.pumpAndSettle();
    }

    testWidgets('files an anniversary for the people chosen', (tester) async {
      await open(tester);
      expect(find.text('Neuer Geburtstag'), findsOneWidget);
      await choose(tester, 'Jahrestag');
      expect(find.text('Neuer Eintrag'), findsOneWidget);
      expect(find.byKey(const Key('birthday name day month')), findsNothing);
      expect(find.textContaining('Geburt'), findsNothing);

      await tester.enterText(
        find.byKey(const Key('birthday name')),
        'Hochzeit',
      );
      await tester.tap(find.byKey(const Key('birthday date')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('${DateTime.now().year}').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      for (final name in ['Ada', 'Ben', 'Ada']) {
        await tester.tap(find.widgetWithText(FilterChip, name));
        await tester.pump();
      }
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final sent = server.bodies['POST /birthdays'] as Map;
      expect(sent['kind'], 'anniversary');
      expect(sent['person_ids'], [2]);
      expect(server.birthdays.single['kind'], 'anniversary');
      expect(server.birthdays.single['person_ids'], [2]);
    });

    testWidgets('turning a birthday into a memorial day drops its name day, '
        'and somebody who left can be taken off', (tester) async {
      final id = server.addBirthday(
        'Opa Karl',
        '1940-01-01',
        fields: {'name_day': '11-04'},
      );
      server.birthdays.single
        ..['people'] = [
          {'id': 9, 'display_name': 'Kim', 'color': '#34C759'},
        ]
        ..['person_ids'] = [9];
      await store.put(
        birthdaysArea,
        '$id',
        birthdayRow(server.birthdays.single),
      );
      await open(tester, id: id);
      await choose(tester, 'Gedenktag');
      expect(find.text('Eintrag bearbeiten'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilterChip, 'Kim'));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.bodies['PUT /birthdays/$id'], {
        'kind': 'memorial',
        'name_day': null,
        'person_ids': <int>[],
      });
      expect(server.birthdays.single['name_day'], isNull);
    });

    testWidgets('a server before 2.104 is offered neither kinds nor people', (
      tester,
    ) async {
      server.version = '2.103.0';
      await open(tester);
      expect(find.byKey(const Key('birthday name')), findsOneWidget);
      expect(find.byKey(const Key('birthday kind')), findsNothing);
      expect(find.byType(FilterChip), findsNothing);
    });

    testWidgets('the birthday of a member stays a birthday', (tester) async {
      final id = server.addBirthday(
        'Ada',
        '1988-12-14',
        fields: {'family_user_id': 1},
      );
      await store.put(
        birthdaysArea,
        '$id',
        birthdayRow(server.birthdays.single),
      );
      await open(tester, id: id);
      expect(find.byKey(const Key('birthday kind')), findsNothing);
      expect(find.widgetWithText(FilterChip, 'Ada'), findsOneWidget);
    });

    testWidgets('a name day can be chosen and taken away', (tester) async {
      final id = server.addBirthday('Tante Ilse', '2000-03-07');
      await store.put(
        birthdaysArea,
        '$id',
        birthdayRow(server.birthdays.single),
      );
      await open(tester, id: id);

      await tester.tap(find.byKey(const Key('birthday name day month')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('November').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pump();
      expect(
        find.text('Bitte Monat und Tag des Namenstags auswählen.'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('birthday name day day 11')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('5').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.bodies['PUT /birthdays/$id'], {'name_day': '11-05'});
    });
  });

  group('"More"', () {
    test('shows birthdays where the calendar may be read and the household '
        'has not switched them off; the web link is gone', () {
      expect(birthdaysInMore(session('read')), isTrue);
      expect(birthdaysInMore(session('none')), isFalse);
      expect(birthdaysInMore(session('write', off: {'birthdays'})), isFalse);
      expect(
        webAreasInMore(session('write')),
        isNot(contains(WebArea.birthdays)),
      );
      expect(WebArea.birthdays.module, 'calendar');
    });
  });

  group('with the contacts', () {
    late FakeServer server;
    late AppDatabase db;
    late AreaStore store;

    setUp(() {
      server = FakeServer()..clock = () => DateTime.utc(2026, 12, 13, 12);
      db = AppDatabase(NativeDatabase.memory());
      store = AreaStore(db);
    });

    tearDown(() => db.close());

    BirthdayWriter writer() => BirthdayWriter(
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      ),
      store: store,
      refresh: () async {},
      refreshRights: () async {},
      sessionEnded: () async {},
    );

    Future<void> open(
      WidgetTester tester,
      Widget page, {
      Map<String, String> modules = const {
        'calendar': 'write',
        'contacts': 'read',
      },
      List<Map<String, dynamic>> contactRows = const [],
    }) async {
      for (final row in contactRows) {
        await store.put('contacts', '${row['id']}', row);
      }
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      await show(
        tester,
        page,
        signedIn: Session(
          server: Uri.parse('https://yuvomi.test'),
          credential: 'secret',
          account: Account(
            user: const SessionUser(
              id: 2,
              username: 'ben',
              displayName: 'Ben',
              avatarColor: '#34C759',
            ),
            modules: modules,
          ),
        ),
        routed: true,
        overrides: [
          birthdayWriterProvider.overrideWithValue(writer()),
          areaStoreProvider.overrideWithValue(store),
          databaseProvider.overrideWithValue(db),
          areaRowsProvider('contacts')
              .overrideWith((ref) => Stream.value(contactRows)),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
    }

    int contact(String name, String? birthday) {
      final id = server.addContact(name);
      server.contacts.last['birthday'] = birthday;
      return id;
    }

    testWidgets('takes over the chosen contacts and links one of the same '
        'name', (tester) async {
      final petra = contact('Petra Özdemir', '1975-03-14');
      final lina = contact('Lina', '1999-08-02');
      final paul = contact('Onkel Paul', '1958-01-03');
      contact('Hausarzt', null);
      final paulsDay = server.addBirthday('Onkel Paul', '1958-01-03');
      server.addBirthday(
        'Grete',
        '1941-12-20',
        fields: {'contact_id': contact('Grete', '1941-12-20')},
      );
      await open(tester, const BirthdayImportScreen());

      expect(find.text('Bereits übernommen'), findsNothing);
      expect(find.textContaining('Bereits übernommen'), findsOneWidget);
      expect(find.textContaining('Mit Onkel Paul verknüpfen?'), findsOneWidget);
      expect(find.text('Hausarzt'), findsOneWidget);
      expect(find.text('0 übernehmen'), findsOneWidget);

      await tester.tap(find.text('0 übernehmen'));
      await tester.pump();
      expect(
        find.text('Bitte mindestens einen Kontakt auswählen.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Verknüpfen'));
      await tester.pumpAndSettle();
      expect(server.bodies['PUT /birthdays/$paulsDay'], {'contact_id': paul});
      expect(find.textContaining('Mit Onkel Paul verknüpfen?'), findsNothing);

      await tester.tap(find.text('Alle auswählen'));
      await tester.pump();
      expect(find.text('2 übernehmen'), findsOneWidget);
      await tester.tap(find.text('Lina'));
      await tester.pump();
      await tester.tap(find.text('1 übernehmen'));
      await tester.pumpAndSettle();
      expect(server.bodies['POST /birthdays/import'], {
        'contact_ids': [petra],
      });
      expect(find.text('1 Geburtstag übernommen.'), findsOneWidget);
      expect(lina, isNot(petra));
    });

    testWidgets('shows the linked contact, offers linking one of the same '
        'name, and offers the choice in the form', (tester) async {
      final paul = contact('Onkel Paul', '1958-01-03');
      final day = server.addBirthday('Onkel Paul', '1958-01-03');
      final rows = await writer().candidates();
      expect(rows.failure, isNull);
      final listed =
          (await ApiClient(
                server: Uri.parse('https://yuvomi.test'),
                credential: server.credential,
                httpClient: server.client,
              ).get('/birthdays') as Map)['data']
              as List;
      await store.put(
        birthdaysArea,
        '$day',
        birthdayRow(listed.single as Map<String, dynamic>),
      );
      final contactRows = [
        {'id': paul, 'name': 'Onkel Paul', 'category': 'misc'},
        {'id': 77, 'name': 'Ada', 'category': 'misc', 'family_user_id': 1},
      ];
      await open(
        tester,
        BirthdayScreen(birthdayId: day),
        contactRows: contactRows,
      );

      expect(
        find.text('Ein Kontakt heißt genauso, ist aber nicht verknüpft.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Verknüpfen'));
      await tester.pumpAndSettle();
      expect(server.bodies['PUT /birthdays/$day'], {'contact_id': paul});
      expect(find.text('Onkel Paul'), findsWidgets);
      expect(find.text('Kontakt'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await open(
        tester,
        BirthdayFormScreen(birthdayId: day),
        contactRows: contactRows,
      );
      expect(find.byKey(const Key('birthday contact')), findsOneWidget);
      await tester.tap(find.byKey(const Key('birthday contact')));
      await tester.pumpAndSettle();
      // A member's contact is no choice.
      expect(find.text('Ada'), findsNothing);
      await tester.tap(find.text('Keiner').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.bodies['PUT /birthdays/$day'], {'contact_id': null});
    });

    testWidgets('without the contacts there is neither the choice nor the '
        'import', (tester) async {
      final day = server.addBirthday('Oma Grete', '1941-12-20');
      await store.put(
        birthdaysArea,
        '$day',
        birthdayRow(server.birthdays.single),
      );
      await open(
        tester,
        BirthdayFormScreen(birthdayId: day),
        modules: const {'calendar': 'write', 'contacts': 'none'},
      );
      expect(find.text('Oma Grete'), findsOneWidget);
      expect(find.byKey(const Key('birthday contact')), findsNothing);

      // A linked contact the account cannot see has no line.
      await tester.pumpWidget(const SizedBox());
      await store.put(birthdaysArea, '$day', {
        ...birthdayRow(server.birthdays.single),
        'contact_id': 4,
      });
      await open(
        tester,
        BirthdayScreen(birthdayId: day),
        modules: const {'calendar': 'write', 'contacts': 'none'},
      );
      expect(find.text('Oma Grete'), findsOneWidget);
      expect(find.text('Kontakt'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await open(
        tester,
        const BirthdaysScreen(),
        modules: const {'calendar': 'write', 'contacts': 'none'},
      );
      // Without the import nothing is left in the menu, so there is none.
      expect(find.byTooltip('Mehr'), findsNothing);
      expect(find.text('Aus Kontakten importieren'), findsNothing);
    });
  });

  group('with a photo', () {
    const red =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJ'
        'AAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg==';
    late FakeServer server;
    late AppDatabase db;
    late AreaStore store;

    setUp(() {
      server = FakeServer()..clock = () => DateTime.utc(2026, 12, 13, 12);
      db = AppDatabase(NativeDatabase.memory());
      store = AreaStore(db);
    });

    tearDown(() => db.close());

    Future<void> open(
      WidgetTester tester,
      Widget page, {
      String access = 'write',
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      await show(
        tester,
        page,
        signedIn: session(access),
        routed: true,
        overrides: [
          birthdayWriterProvider.overrideWithValue(
            BirthdayWriter(
              api: ApiClient(
                server: Uri.parse('https://yuvomi.test'),
                credential: server.credential,
                httpClient: server.client,
              ),
              store: store,
              refresh: () async {},
              refreshRights: () async {},
              sessionEnded: () async {},
            ),
          ),
          areaStoreProvider.overrideWithValue(store),
          databaseProvider.overrideWithValue(db),
          areaRowsProvider('contacts')
              .overrideWith((ref) => Stream.value(const [])),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
    }

    bool showsPhoto(WidgetTester tester) => tester
        .widgetList<CircleAvatar>(find.byType(CircleAvatar))
        .any((circle) => circle.foregroundImage is MemoryImage);

    testWidgets('takes a photo, shows it, sends it only when it changed and '
        'removes it', (tester) async {
      final day = server.addBirthday('Oma Grete', '1941-12-20');
      await store.put(
        birthdaysArea,
        '$day',
        birthdayRow(server.birthdays.single),
      );
      final froms = <PhotoFrom>[];
      await open(
        tester,
        BirthdayFormScreen(
          birthdayId: day,
          pickPhoto: (context, from) async {
            froms.add(from);
            return red;
          },
        ),
      );
      expect(find.text('Bild entfernen'), findsNothing);
      await tester.tap(find.text('Bild wählen'));
      await tester.pumpAndSettle();
      expect(froms, [PhotoFrom.gallery]);
      expect(
        find.descendant(
          of: find.byKey(const Key('birthday photo')),
          matching: find.byType(Image),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.bodies['PUT /birthdays/$day'], {'photo_data': red});
      expect(server.birthdays.single['photo_data'], red);

      // The list and the view show it, from what the device keeps.
      await tester.pumpWidget(const SizedBox());
      await open(tester, BirthdayScreen(birthdayId: day));
      expect(showsPhoto(tester), isTrue);

      // A change of the notes leaves the photo out.
      await tester.pumpWidget(const SizedBox());
      await open(tester, BirthdayFormScreen(birthdayId: day));
      await tester.enterText(find.byKey(const Key('birthday notes')), 'Tulpen');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.bodies['PUT /birthdays/$day'], {'notes': 'Tulpen'});

      await tester.pumpWidget(const SizedBox());
      await open(tester, BirthdayFormScreen(birthdayId: day));
      await tester.tap(find.text('Bild entfernen'));
      await tester.pump();
      expect(find.text('Bild entfernen'), findsNothing);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.bodies['PUT /birthdays/$day'], {'photo_data': null});
      expect(server.birthdays.single['photo_data'], isNull);

      await tester.pumpWidget(const SizedBox());
      await open(tester, BirthdayScreen(birthdayId: day));
      expect(showsPhoto(tester), isFalse);
    });

    testWidgets('a photo given up leaves the form as it was', (tester) async {
      final day = server.addBirthday(
        'Oma Grete',
        '1941-12-20',
        fields: {'photo_data': red},
      );
      await store.put(
        birthdaysArea,
        '$day',
        birthdayRow(server.birthdays.single),
      );
      await open(
        tester,
        BirthdayFormScreen(
          birthdayId: day,
          pickPhoto: (context, from) async => null,
        ),
      );
      await tester.tap(find.text('Foto aufnehmen'));
      await tester.pumpAndSettle();
      expect(find.text('Bild entfernen'), findsOneWidget);
      // Nothing changed: leaving asks nothing and sends nothing.
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.bodies.containsKey('PUT /birthdays/$day'), isFalse);
    });
  });
}
