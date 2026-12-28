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
import 'package:yuvomi_mobile/features/budget/split_expense_form_screen.dart';
import 'package:yuvomi_mobile/features/budget/split_expenses_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';
import '../support/split_seed.dart';

final _now = DateTime(2026, 12, 13, 12);

class _FixedClock extends ClockNotifier {
  @override
  DateTime build() => _now;
}

const List<SplitMember> _members = [
  (userId: 2, name: 'Ben', role: 'owner', color: null),
  (userId: 1, name: 'Ada', role: 'admin', color: null),
];

/// A series as the server sends it (measured 13.12.2026).
Map<String, dynamic> _series(
  int id,
  String title,
  String amount, {
  String frequency = 'monthly',
  String next = '2027-01-01',
  String method = 'equal',
  List<int> participants = const [1, 2],
  List<Map<String, Object?>> splits = const [],
  int payer = 2,
  String payerName = 'Ben',
  bool canEdit = true,
  String? pausedAt,
  int missed = 0,
  String? resume,
  String? failedAt,
  String? blocked,
}) => {
  'id': id,
  'group_id': 1,
  'title': title,
  'description': null,
  'amount_minor': 0,
  'amount': amount,
  'currency': 'EUR',
  'payer_id': payer,
  'payer_name': payerName,
  'category': 'general',
  'split_method': method,
  'split_snapshot': '{}',
  'frequency': frequency,
  'next_run_date': next,
  'anchor_day': int.parse(next.substring(8)),
  'paused_at': pausedAt,
  'failed_at': failedAt,
  'blocked_reason': blocked,
  'budget_category': null,
  'created_by': payer,
  'participants': participants,
  'splits': splits,
  'can_edit': canEdit,
  'missed_count': missed,
  'resume_date': resume,
};

/// Recurring shared expenses: the section of the group, the form with
/// interval and next date, pausing and the questions about missed dates.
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
    server.splitRecurring[1] = [_series(1, 'Miete', '800.00')];
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  group('Termine', () {
    test('months clamp to their end and lift back to the day meant', () {
      expect(splitAddInterval('2026-01-31', 'monthly', 31), '2026-02-28');
      expect(splitAddInterval('2026-02-28', 'monthly', 31), '2026-03-31');
      expect(splitAddInterval('2026-02-28', 'monthly'), '2026-03-28');
      expect(splitAddInterval('2026-12-15', 'monthly', 15), '2027-01-15');
      expect(splitAddInterval('2027-02-28', 'yearly', 29), '2028-02-29');
      expect(splitAddInterval('2028-02-29', 'yearly', 29), '2029-02-28');
      expect(splitAddInterval('2026-12-27', 'weekly', 27), '2027-01-03');
    });

    test('counts the dates passed before today', () {
      expect(splitNextRunNotBefore('2026-11-29', 'weekly', '2026-12-13', 29), (
        date: '2026-12-13',
        skipped: 2,
      ));
      expect(splitNextRunNotBefore('2026-11-01', 'monthly', '2026-12-13', 1), (
        date: '2027-01-01',
        skipped: 2,
      ));
      expect(splitNextRunNotBefore('2026-12-13', 'weekly', '2026-12-13', 13), (
        date: '2026-12-13',
        skipped: 0,
      ));
    });
  });

  group('Entwurf', () {
    const group = SplitGroup(id: 1, name: 'WG');

    test('reads a series as the server sends it', () {
      final series = SplitRecurring.fromJson(
        _series(
          4,
          'Strom',
          '90.00',
          next: '2027-01-31',
          method: 'shares',
          splits: [
            {'user_id': 1, 'shares': 1},
            {'user_id': 2, 'shares': 2},
          ],
          pausedAt: '2026-12-13T10:59:47Z',
          missed: 2,
          resume: '2026-12-13',
          failedAt: '2026-12-12T10:00:00Z',
        ),
      )!;
      expect(series.values, {1: '1', 2: '2'});
      expect(series.paused, isTrue);
      expect(series.failing, isFalse);
      expect(series.missedCount, 2);
      final draft = SplitExpenseDraft.ofRecurring(series, _members);
      expect(draft.frequency, 'monthly');
      expect(draft.date, '2027-01-31');
      expect([draft.valueOf(1), draft.valueOf(2)], ['1', '2']);
      expect(draft.copyWith(method: 'exact').valueOf(1), '');
    });

    test('a new series goes monthly from today', () {
      final draft = SplitExpenseDraft.fresh(
        group: group,
        members: _members,
        me: 2,
        today: '2026-12-13',
        recurring: true,
      ).copyWith(title: 'Miete', amount: '800');
      final body = draft.recurringBody();
      expect(body, containsPair('frequency', 'monthly'));
      expect(body, containsPair('next_run_date', '2026-12-13'));
      expect(body, containsPair('amount', '800.00'));
      expect(body.containsKey('expense_date'), isFalse);
    });

    test('a change sends only what changed', () {
      final series = SplitRecurring.fromJson(_series(1, 'Miete', '800.00'))!;
      final shown = SplitExpenseDraft.ofRecurring(series, _members);
      expect(shown.changesFrom(shown), isEmpty);
      expect(shown.copyWith(amount: '800,00').changesFrom(shown), isEmpty);
      expect(shown.copyWith(amount: '850').changesFrom(shown), {
        'amount': '850.00',
        'currency': 'EUR',
      });
      expect(
        shown.copyWith(title: 'Kaltmiete', notes: 'Bar').changesFrom(shown),
        {'title': 'Kaltmiete', 'description': 'Bar'},
      );
      final shares = shown
          .copyWith(method: 'shares')
          .withValue(1, '1')
          .withValue(2, '3');
      expect(shares.changesFrom(shown), {
        'split_method': 'shares',
        'participants': [2, 1],
        'splits': [
          {'user_id': 2, 'shares': 3},
          {'user_id': 1, 'shares': 1},
        ],
      });
    });
  });

  group('Writer', () {
    test('names the last day booked where a date would book again', () async {
      server.splitLastBooked[1] = '2026-12-01';
      final moved = await writer.saveSplitRecurring(
        group: 1,
        id: 1,
        body: {'next_run_date': '2026-11-15'},
        key: 'k',
      );
      expect(moved.failure, BudgetWriteFailure.refused);
      expect(moved.lastBooked, '2026-12-01');
      expect(await writer.toggleSplitRecurring(1), isNull);
      expect(server.splitWrites.last.body, isEmpty);
      expect(await writer.toggleSplitRecurring(1, missed: 'book'), isNull);
      expect(server.splitWrites.last.body, {'missed': 'book'});
      server.splitForbidden.add(1);
      expect(await writer.toggleSplitRecurring(1), BudgetWriteFailure.notOwner);
      expect(await writer.deleteSplitRecurring(99), isNull);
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
            path: '/more/budget/split/:groupId',
            builder: (context, state) => SplitGroupScreen(
              groupId: int.parse(state.pathParameters['groupId']!),
            ),
          ),
          GoRoute(
            path: '/more/budget/split/:groupId/recurring',
            builder: (context, state) => SplitExpenseFormScreen(
              groupId: int.parse(state.pathParameters['groupId']!),
              recurring: true,
              series: state.extra as SplitRecurring?,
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

    Future<void> showSection(WidgetTester tester) =>
        tester.scrollUntilVisible(find.text('Wiederkehrend'), 300);

    testWidgets('the section shows each series and its state', (tester) async {
      server.splitRecurring[1]!.addAll([
        _series(
          2,
          'Netflix',
          '12.99',
          frequency: 'weekly',
          pausedAt: '2026-12-13T10:00:00Z',
        ),
        _series(
          3,
          'Strom',
          '90.00',
          failedAt: '2026-12-12T10:00:00Z',
          blocked: 'not_a_member',
        ),
      ]);
      await pump(tester);
      await showSection(tester);
      await tester.scrollUntilVisible(find.text('Strom'), 200);
      expect(
        find.text('Monatlich\nNächster Termin: 01.01.2027'),
        findsOneWidget,
      );
      expect(find.text('Wöchentlich\nPausiert'), findsOneWidget);
      expect(
        find.text(
          'Monatlich\nNächster Termin: 01.01.2027\nZahler oder Teilnehmende '
          'gehören nicht mehr zur Gruppe.\nBuchung fehlgeschlagen - wird '
          'stündlich neu versucht',
        ),
        findsOneWidget,
      );
      expect(find.text('800,00 €'), findsOneWidget);
      expect(find.byTooltip('Pausieren'), findsNWidgets(2));
      expect(find.byTooltip('Fortsetzen'), findsOneWidget);
    });

    testWidgets('a new series goes with interval and next date', (
      tester,
    ) async {
      server.splitRecurring[1]!.clear();
      await pump(tester);
      await showSection(tester);
      expect(find.text('Keine wiederkehrenden Ausgaben.'), findsOneWidget);
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      expect(find.text('Wiederkehrende Ausgabe hinzufügen'), findsOneWidget);
      expect(find.text('Monatlich'), findsOneWidget);
      expect(find.text('13.12.2026'), findsOneWidget);
      await tester.enterText(field('Betrag'), '800');
      await tester.enterText(field('Titel'), 'Miete');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final sent = server.splitWrites.single;
      expect(sent.path, 'groups/1/recurring');
      expect(sent.body, containsPair('frequency', 'monthly'));
      expect(sent.body, containsPair('next_run_date', '2026-12-13'));
      expect(sent.body.containsKey('missed'), isFalse);
      expect(find.text('Wiederkehrende Ausgabe gespeichert.'), findsOneWidget);
      await showSection(tester);
      expect(find.text('Miete'), findsOneWidget);
    });

    testWidgets('a date before today asks first', (tester) async {
      server.splitRecurring[1]!.clear();
      await pump(tester);
      await showSection(tester);
      await tester.tap(find.text('Hinzufügen'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Betrag'), '5');
      await tester.enterText(field('Titel'), 'Putzmittel');
      await tester.tap(find.text('Monatlich'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wöchentlich').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('13.12.2026'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(Dialog), matching: find.text('1')),
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('01.12.2026'), findsOneWidget);

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text('Das Datum liegt in der Vergangenheit'), findsOneWidget);
      expect(
        find.text('Seit dem 01.12.2026 wären 2 Termine fällig gewesen.'),
        findsOneWidget,
      );
      expect(find.text('Ab 01.12.2026 nachbuchen'), findsOneWidget);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(server.splitWrites, isEmpty);

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ab 15.12.2026 beginnen'));
      await tester.pumpAndSettle();
      expect(server.splitWrites.single.body, containsPair('missed', 'skip'));
      expect(
        server.splitWrites.single.body,
        containsPair('next_run_date', '2026-12-01'),
      );
    });

    testWidgets('a change sends what changed, or nothing', (tester) async {
      await pump(tester);
      await showSection(tester);
      await tester.tap(find.text('Miete'));
      await tester.pumpAndSettle();
      expect(find.text('Wiederkehrende Ausgabe bearbeiten'), findsOneWidget);
      expect(
        find.textContaining('Änderungen gelten ab dem nächsten Termin.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(server.splitWrites, isEmpty);
      expect(find.text('Wiederkehrend'), findsOneWidget);

      await tester.tap(find.text('Miete'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Betrag'), '850');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      final sent = server.splitWrites.single;
      expect(sent.method, 'PUT');
      expect(sent.path, 'recurring/1');
      expect(sent.body, {'amount': '850.00', 'currency': 'EUR'});
      expect(find.text('850,00 €'), findsOneWidget);
    });

    testWidgets('a date booked already says so', (tester) async {
      server.splitLastBooked[1] = '2026-12-13';
      await pump(tester);
      await showSection(tester);
      await tester.tap(find.text('Miete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('01.01.2027'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Vorheriger Monat'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(Dialog), matching: find.text('13')),
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Bis 13.12.2026 ist bereits gebucht. Der nächste Termin muss '
          'danach liegen.',
        ),
        findsOneWidget,
      );
      expect(server.splitWrites.single.body, {'next_run_date': '2026-12-13'});
    });

    testWidgets('pausing, and resuming asks about missed dates', (
      tester,
    ) async {
      server.splitRecurring[1]!.add(
        _series(
          2,
          'Netflix',
          '12.99',
          frequency: 'weekly',
          next: '2026-11-29',
          pausedAt: '2026-12-01T10:00:00Z',
          missed: 2,
          resume: '2026-12-13',
        ),
      );
      await pump(tester);
      await showSection(tester);
      await tester.scrollUntilVisible(find.text('Netflix'), 200);
      await tester.tap(find.byTooltip('Pausieren'));
      await tester.pumpAndSettle();
      expect(server.splitWrites.single.path, 'recurring/1/pause');
      expect(server.splitWrites.single.body, isEmpty);
      expect(find.text('Monatlich\nPausiert'), findsOneWidget);

      // The one due first stands first.
      await tester.tap(find.byTooltip('Fortsetzen').first);
      await tester.pumpAndSettle();
      expect(
        find.text('Während der Pause wurden Termine versäumt'),
        findsOneWidget,
      );
      expect(
        find.text('Seit dem 29.11.2026 wurden 2 Termine versäumt.'),
        findsOneWidget,
      );
      expect(find.text('Ab 29.11.2026 nachbuchen'), findsOneWidget);
      await tester.tap(find.text('Ab 13.12.2026 fortsetzen'));
      await tester.pumpAndSettle();
      expect(server.splitWrites.last.path, 'recurring/2/pause');
      expect(server.splitWrites.last.body, {'missed': 'skip'});
      expect(find.text('Wöchentlich\nNächster Termin: 13.12.2026'), findsOne);
    });

    testWidgets('deleting from the form asks first', (tester) async {
      await pump(tester);
      await showSection(tester);
      await tester.tap(find.text('Miete'));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.text('Löschen'),
        find.byType(ListView),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(
        find.text('Diese wiederkehrende Ausgabe löschen?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Löschen').last);
      await tester.pumpAndSettle();
      expect(server.splitWrites.single.method, 'DELETE');
      expect(find.text('„Miete“ gelöscht.'), findsOneWidget);
      await showSection(tester);
      expect(find.text('Keine wiederkehrenden Ausgaben.'), findsOneWidget);
    });

    testWidgets('a series the person may not change only reads', (
      tester,
    ) async {
      server.splitRecurring[1] = [
        _series(
          4,
          'Strom',
          '90.00',
          method: 'shares',
          splits: [
            {'user_id': 1, 'shares': 1},
            {'user_id': 2, 'shares': 2},
          ],
          payer: 1,
          payerName: 'Ada',
          canEdit: false,
        ),
      ];
      await pump(tester);
      await showSection(tester);
      expect(find.byTooltip('Pausieren'), findsNothing);
      await tester.tap(find.text('Strom'));
      await tester.pumpAndSettle();
      expect(find.text('Intervall: Monatlich'), findsOneWidget);
      expect(find.text('Nächster Termin: 01.01.2027'), findsOneWidget);
      expect(find.text('Ada: 1'), findsOneWidget);
      expect(find.text('Ben: 2'), findsOneWidget);
      expect(find.text('Wiederkehrende Ausgabe bearbeiten'), findsNothing);
    });

    testWidgets('read-only shows no adding and no pausing', (tester) async {
      await pump(tester, mayWrite: false);
      await showSection(tester);
      expect(find.text('Hinzufügen'), findsNothing);
      expect(find.byTooltip('Pausieren'), findsNothing);
      await tester.tap(find.text('Miete'));
      await tester.pumpAndSettle();
      expect(find.text('Intervall: Monatlich'), findsOneWidget);
    });

    testWidgets('a payer who left the group keeps the series back', (
      tester,
    ) async {
      server.splitRecurring[1] = [
        _series(5, 'Kredit', '50.00', payer: 7, payerName: 'Cleo'),
      ];
      await pump(tester);
      await showSection(tester);
      await tester.tap(find.text('Kredit'));
      await tester.pumpAndSettle();
      expect(find.text('Cleo (Ehemalig)'), findsOneWidget);
      await tester.enterText(field('Betrag'), '55');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        find.text('Zahler oder Teilnehmende gehören nicht mehr zur Gruppe.'),
        findsOneWidget,
      );
      expect(server.splitWrites, isEmpty);
    });
  });
}
