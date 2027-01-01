import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_writer.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/split_expenses_screen.dart';
import 'package:yuvomi_mobile/features/budget/split_group_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/split_members_sheets.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';
import '../support/split_seed.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

/// Members and guests of the shared expenses: adding with a role, making a
/// guest with an own account, ticking members in the group's form.
void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late BudgetWriter writer;

  setUp(() {
    chosenAppLanguage = 'de';
    server = FakeServer()..clock = () => _now;
    db = AppDatabase(NativeDatabase.memory());
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    writer = BudgetWriter(
      api: api,
      refresh: () async {},
      refreshRights: () async {},
      sessionEnded: () async {},
    );
    seedSplit(server);
    server.splitOutsiders.addAll([
      {'user_id': 3, 'display_name': 'Cem'},
      {'contact_id': 6, 'display_name': 'Gustav'},
    ]);
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  List<(Object?, Object?)> members() => [
    for (final m in server.splitMembers[1]!) (m['display_name'], m['role']),
  ];

  group('Entwurf und Server', () {
    test('a guest needs a name and a password of eight characters; empty '
        'fields stay out', () {
      const empty = SplitGuestDraft();
      expect(empty.fault, SplitGuestFault.name);
      expect(
        const SplitGuestDraft(name: 'Dora', password: 'kurz').fault,
        SplitGuestFault.password,
      );
      expect(
        SplitGuestDraft(name: 'x' * 129, password: 'geheim123').fault,
        SplitGuestFault.name,
      );
      const dora = SplitGuestDraft(
        name: ' Dora ',
        password: 'geheim123',
        email: 'dora@example.org',
        birthDate: '1990-05-17',
      );
      expect(dora.fault, isNull);
      expect(dora.body(), {
        'display_name': 'Dora',
        'password': 'geheim123',
        'email': 'dora@example.org',
        'birth_date': '1990-05-17',
      });
    });

    test('the candidates tell accounts and contacts apart', () async {
      final candidates = await SplitReader(api).candidates(1);
      expect(candidates, [
        // By name, as the server lists the household.
        (userId: 1, contactId: null, name: 'Ada', inGroup: true, role: 'admin'),
        (userId: 2, contactId: null, name: 'Ben', inGroup: true, role: 'owner'),
        (userId: 3, contactId: null, name: 'Cem', inGroup: false, role: null),
        (
          userId: null,
          contactId: 6,
          name: 'Gustav',
          inGroup: false,
          role: null,
        ),
      ]);
    });

    test('a member is removed once; the owner stays; a taken user name and '
        'a used email are told apart', () async {
      expect(await writer.removeSplitMember(1, 1), isNull);
      expect(await writer.removeSplitMember(1, 1), isNull);
      expect(await writer.removeSplitMember(1, 2), BudgetWriteFailure.refused);

      expect(
        await writer.createSplitGuest(1, {
          'display_name': 'X',
          'username': 'ben',
          'password': 'geheim123',
        }, key: 'g1'),
        BudgetWriteFailure.usernameTaken,
      );
      expect(
        await writer.createSplitGuest(1, {
          'display_name': 'X',
          'email': 'ada@example.org',
          'password': 'geheim123',
        }, key: 'g2'),
        BudgetWriteFailure.emailInUse,
      );
    });
  });

  group('Seiten', () {
    Future<void> pump(WidgetTester tester, {bool mayWrite = true}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: '/more/budget/split/1',
        routes: [
          GoRoute(
            path: '/more/budget/split/:groupId/edit',
            builder: (context, state) =>
                SplitGroupFormScreen(group: state.extra as SplitGroup?),
          ),
          GoRoute(
            path: '/more/budget/split/:groupId',
            builder: (context, state) => SplitGroupScreen(
              groupId: int.parse(state.pathParameters['groupId']!),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
            splitReaderProvider.overrideWithValue(SplitReader(api)),
            clockProvider.overrideWith(_FixedClock.new),
            budgetMeProvider.overrideWithValue(2),
            budgetMayWriteProvider.overrideWithValue(mayWrite),
            budgetWriterProvider.overrideWithValue(writer),
            budgetHeldProvider.overrideWithValue(const BudgetHeld()),
          ],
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
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
      await tester.pumpAndSettle();
    }

    Finder field(String label) =>
        find.ancestor(of: find.text(label), matching: find.byType(TextField));

    Future<void> menu(WidgetTester tester, String item) async {
      await tester.tap(find.byTooltip('Mehr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    test('a contact the account may not read is named as the reason', () async {
      server.refusals.add((
        method: 'POST',
        path: RegExp(r'^/split-expenses/groups/1/members$'),
        status: 403,
        reason: 'cross_module_access',
      ));
      expect(
        await writer.addSplitMember(1, contact: 4),
        BudgetWriteFailure.noContacts,
      );
    });

    testWidgets('someone not in the group is added with a role; only those '
        'not in it are offered', (tester) async {
      await pump(tester);
      final adaOnPage = find.text('Ada').evaluate().length;
      await menu(tester, 'Mitglied hinzufügen');
      expect(
        find.descendant(
          of: find.byType(SplitAddMemberSheet),
          matching: find.text('Cem'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Cem'));
      await tester.pumpAndSettle();
      expect(find.text('Gustav · Kontakte'), findsOneWidget);
      // Who is in the group already is not offered.
      expect(find.text('Ada').evaluate(), hasLength(adaOnPage));
      await tester.tap(find.text('Cem').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gast'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Admin').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Hinzufügen'));
      await tester.pumpAndSettle();

      expect(server.bodies['POST /split-expenses/groups/1/members'], {
        'user_id': 3,
        'role': 'admin',
      });
      expect(members(), contains(('Cem', 'admin')));
      expect(find.text('„Cem“ hinzugefügt.'), findsOneWidget);
    });

    testWidgets('a guest is made with an own account; a short password '
        'sends nothing', (tester) async {
      await pump(tester);
      await menu(tester, 'Mitglied hinzufügen');
      await tester.tap(find.text('Gast erstellen'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Der Gast wird in Familienverwaltung, Kontakten und Geburtstagen '
          'ergänzt, wenn angegeben.',
        ),
        findsOneWidget,
      );
      await tester.enterText(field('Anzeigename'), 'Dora');
      await tester.enterText(field('Temporäres Passwort'), 'kurz');
      await tester.tap(find.text('Erstellen und hinzufügen'));
      await tester.pumpAndSettle();
      expect(
        find.text('Das Passwort braucht mindestens 8 Zeichen.'),
        findsOneWidget,
      );
      expect(server.bodies['POST /split-expenses/groups/1/guests'], isNull);

      await tester.enterText(field('Temporäres Passwort'), 'geheim123');
      await tester.enterText(field('Telefon'), '0221 123');
      await tester.tap(find.text('Erstellen und hinzufügen'));
      await tester.pumpAndSettle();
      expect(server.bodies['POST /split-expenses/groups/1/guests'], {
        'display_name': 'Dora',
        'password': 'geheim123',
        'phone': '0221 123',
      });
      expect(members(), contains(('Dora', 'guest')));
      expect(find.text('„Dora“ hinzugefügt.'), findsOneWidget);
    });

    testWidgets('a taken user name keeps the guest sheet and its inputs', (
      tester,
    ) async {
      await pump(tester);
      await menu(tester, 'Mitglied hinzufügen');
      await tester.tap(find.text('Gast erstellen'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Anzeigename'), 'Dora');
      await tester.enterText(field('Benutzername (optional)'), 'ben');
      await tester.enterText(field('Temporäres Passwort'), 'geheim123');
      await tester.tap(find.text('Erstellen und hinzufügen'));
      await tester.pumpAndSettle();
      expect(
        find.text('Diesen Benutzernamen hat schon ein anderes Konto.'),
        findsOneWidget,
      );
      expect(find.text('Dora'), findsOneWidget);
    });

    testWidgets('in the form members are ticked: the owner stays, who is '
        'ticked comes in as a guest, who is not goes out', (tester) async {
      await pump(tester);
      await menu(tester, 'Gruppe bearbeiten');
      final list = find.byType(ListView);
      await tester.dragUntilVisible(
        find.text('Gustav · Kontakte'),
        list,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      final owner = tester.widget<CheckboxListTile>(
        find.widgetWithText(CheckboxListTile, 'Ben'),
      );
      expect(owner.value, isTrue);
      expect(owner.onChanged, isNull);

      await tester.tap(find.widgetWithText(CheckboxListTile, 'Ada'));
      await tester.tap(
        find.widgetWithText(CheckboxListTile, 'Gustav · Kontakte'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(server.bodies['POST /split-expenses/groups/1/members'], {
        'contact_id': 6,
        'role': 'guest',
      });
      expect(members(), [('Ben', 'owner'), ('Gustav', 'guest')]);
      // Ada kept her role until she went: nothing was sent for Ben.
      expect(
        server.splitWrites.where((w) => w.path == 'groups/1/members/1'),
        hasLength(1),
      );
      expect(
        server.splitWrites.where(
          (w) => w.path == 'groups/1/members' && w.body['user_id'] == 2,
        ),
        isEmpty,
      );
    });

    testWidgets('who does not run the group gets no "Mitglied hinzufügen"', (
      tester,
    ) async {
      server.splitGroups.firstWhere((g) => g['id'] == 1)['member_role'] =
          'guest';
      await pump(tester);
      expect(find.byTooltip('Mehr'), findsNothing);
      expect(find.text('Mitglied hinzufügen'), findsNothing);
    });
  });
}
