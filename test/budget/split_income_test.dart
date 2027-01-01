import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_writer.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/share/file_out.dart';
import 'package:yuvomi_mobile/core/share/page_out.dart' show OutOutcome;
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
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

class _Out implements FileOut {
  final shared = <(String, String, List<int>)>[];

  @override
  Future<OutOutcome> shareFile(
    String fileName,
    List<int> bytes,
    String mime,
  ) async {
    shared.add((fileName, mime, bytes));
    return OutOutcome.done;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A payment of a group as income in the budget, taking both back, and the
/// group as a file. Ben (2) is signed in and owns the WG with Ada (1).
void main() {
  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late BudgetWriter writer;
  late _Out out;
  late int giro;
  late int savings;

  setUpAll(initializeDateFormatting);

  setUp(() {
    chosenAppLanguage = 'de';
    server = FakeServer()
      ..clock = (() => _now)
      ..userId = 2;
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
    out = _Out();
    seedSplit(server);
    // The history as the server keeps it, not the rows of the seed.
    server.splitActivity.remove(1);
    giro = server.addBudgetAccount('Giro');
    savings = server.addBudgetAccount('Franken', currency: 'CHF');
  });

  tearDown(() {
    chosenAppLanguage = null;
    return db.close();
  });

  Future<void> pump(WidgetTester tester, {int group = 1}) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
          apiClientProvider.overrideWithValue(api),
          splitReaderProvider.overrideWithValue(SplitReader(api)),
          clockProvider.overrideWith(_FixedClock.new),
          budgetMayWriteProvider.overrideWithValue(true),
          budgetMeProvider.overrideWithValue(2),
          budgetWriterProvider.overrideWithValue(writer),
          budgetHeldProvider.overrideWithValue(const BudgetHeld()),
          fileOutProvider.overrideWithValue(out),
        ],
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: SplitGroupScreen(groupId: group),
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  Future<void> history(WidgetTester tester) =>
      tester.ensureVisible(find.text('Aktivität'));

  /// Files that [from] paid [to] 10 €.
  Future<int> pay(WidgetTester tester, {int from = 1, int to = 2}) async {
    var id = 0;
    await tester.runAsync(
      () => writer.settleSplit(
        group: 1,
        payer: from,
        payee: to,
        amount: '10.00',
        currency: 'EUR',
        key: 'k$from$to',
        answered: (answer) =>
            id = ((answer! as Map)['data'] as Map)['id'] as int,
      ),
    );
    return id;
  }

  Map<String, dynamic>? income() =>
      server.budgetEntries.where((e) => (e['amount'] as num) > 0).firstOrNull;
  final booking = find.text('Ausgleich als Einnahme im Budget anlegen?');

  group('Als Einnahme', () {
    testWidgets('a payment of the history becomes income of its receiver, '
        'with what the server proposes', (tester) async {
      final id = await pay(tester);
      await pump(tester);
      await history(tester);
      await tapText(tester, 'Als Einnahme');
      expect(booking, findsOne);
      expect(find.textContaining('Ada an Ben, 10,00\u00a0€'), findsOne);
      expect(find.text('Ausgleich von Ada'), findsOne);
      expect(find.text('13.12.2026'), findsOne);
      // Nothing is booked before the tap.
      expect(income(), isNull);
      await tapText(tester, 'Als Einnahme');

      final path =
          'POST /split-expenses/groups/1/settlements/$id/budget-income';
      expect(server.bodies[path], {
        'title': 'Ausgleich von Ada',
        'amount': '10.00',
        'owner_id': 2,
        'account_id': giro,
        'category': 'Erwerbseinkommen',
        'date': '2026-12-13',
      });
      expect(income()!['amount'], 10);
      expect(income()!['owner_id'], 2);
      expect(find.text('Als Einnahme im Budget eingetragen.'), findsOne);
      // The history says so, and does not offer it again.
      expect(find.textContaining('Im Budget'), findsOne);
      expect(find.text('Als Einnahme'), findsNothing);
    });

    testWidgets('the account of the last income is proposed, and an account '
        'in another currency is said', (tester) async {
      server.addBudgetEntry(
        'Gehalt',
        2000,
        '2026-12-01',
        owner: 2,
        category: 'Erwerbseinkommen',
        accountId: giro,
      );
      final id = await pay(tester);
      await pump(tester);
      await history(tester);
      await tapText(tester, 'Als Einnahme');
      expect(find.text('Giro'), findsOne);
      expect(find.textContaining('in einer anderen Währung'), findsNothing);
      await tester.tap(find.text('Giro'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Franken (CHF)');
      expect(find.textContaining('in einer anderen Währung als EUR'), findsOne);
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '9,40');
      await tapText(tester, 'Als Einnahme');
      final body = server
          .bodies['POST /split-expenses/groups/1/settlements/$id/budget-income']!;
      expect(body['account_id'], savings);
      expect(body['amount'], '9.40');
    });

    testWidgets('an amount of nothing stays in the sheet', (tester) async {
      await pay(tester);
      await pump(tester);
      await history(tester);
      await tapText(tester, 'Als Einnahme');
      await tester.enterText(find.widgetWithText(TextField, 'Betrag'), '0');
      await tapText(tester, 'Als Einnahme');
      expect(booking, findsOne);
      // Not even asked of the server.
      expect(
        server.requests.where(
          (r) => r.startsWith('POST ') && r.contains('budget-income'),
        ),
        isEmpty,
      );
      expect(income(), isNull);
      await tapText(tester, 'Abbrechen');
      expect(booking, findsNothing);
    });

    testWidgets('booked by somebody else meanwhile, the sheet says so', (
      tester,
    ) async {
      final id = await pay(tester);
      await pump(tester);
      await history(tester);
      await tapText(tester, 'Als Einnahme');
      await tester.runAsync(
        () => writer.bookSplitIncome(
          group: 1,
          settlement: id,
          body: const {},
          key: 'x',
        ),
      );
      await tapText(tester, 'Als Einnahme');
      expect(
        find.text('Diese Zahlung steht schon als Einnahme im Budget.'),
        findsOne,
      );
      expect(booking, findsOne);
      expect(server.budgetEntries, hasLength(1));
    });

    Future<void> enter(WidgetTester tester) async {
      await tapText(tester, 'Ausgleichen');
      await tapText(tester, 'Zahlung eintragen');
    }

    testWidgets('a payment just entered is offered as income at once', (
      tester,
    ) async {
      await pump(tester);
      // Ben owes Ada, who has a budget here.
      await enter(tester);
      expect(booking, findsOne);
      expect(find.textContaining('Ben an Ada, 10,00\u00a0€'), findsOne);
      await tapText(tester, 'Abbrechen');
      expect(income(), isNull);
      // The payment stands all the same.
      expect(server.splitWrites.last.path, 'groups/1/settlements');
    });

    testWidgets('money for a guest is not suggested as the own one', (
      tester,
    ) async {
      server.splitMembers[1] = [
        {'user_id': 2, 'display_name': 'Ben', 'role': 'owner'},
        {'user_id': 77, 'display_name': 'Gerda', 'role': 'guest'},
      ];
      server.splitBalances[1]!['simplified_debts'] = [
        {
          'from_user_id': 2,
          'from_name': 'Ben',
          'to_user_id': 77,
          'to_name': 'Gerda',
          'currency': 'EUR',
          'amount': '10.00',
        },
      ];
      await pump(tester);
      await enter(tester);
      expect(server.splitWrites.last.path, 'groups/1/settlements');
      expect(booking, findsNothing);
      // From the history the person may still take it as their own.
      await history(tester);
      await tapText(tester, 'Als Einnahme');
      expect(booking, findsOne);
    });

    testWidgets('an older server is not asked', (tester) async {
      server.version = '2.95.0';
      await pump(tester);
      await enter(tester);
      expect(booking, findsNothing);
      await history(tester);
      expect(find.text('Als Einnahme'), findsNothing);
      expect(
        server.requests.where((r) => r.contains('settlement-income')),
        isEmpty,
      );
    });
  });

  group('Storno', () {
    Future<int> booked(WidgetTester tester) async {
      final id = await pay(tester);
      await tester.runAsync(
        () => writer.bookSplitIncome(
          group: 1,
          settlement: id,
          body: const {'title': 'Von Ada'},
          key: 'i',
        ),
      );
      return id;
    }

    Map<String, dynamic>? sent(int id) =>
        server.bodies['POST /split-expenses/groups/1/settlements/$id/reverse'];

    testWidgets('without an income nothing is asked nor said of one', (
      tester,
    ) async {
      final id = await pay(tester);
      await pump(tester);
      await history(tester);
      await tapText(tester, 'Stornieren');
      expect(find.textContaining('Verknüpfte Budget-Einnahme'), findsNothing);
      await tapText(tester, 'Stornieren');
      expect(sent(id), isEmpty);
    });

    testWidgets('the income stays unless the person wants it gone', (
      tester,
    ) async {
      final id = await booked(tester);
      await pump(tester);
      await history(tester);
      await tapText(tester, 'Stornieren');
      expect(find.textContaining('Verknüpfte Budget-Einnahme'), findsOne);
      await tapText(tester, 'Stornieren');
      expect(sent(id), {'remove_budget_income': false});
      expect(income(), isNotNull);
    });

    testWidgets('the income goes along where the person says so', (
      tester,
    ) async {
      final id = await booked(tester);
      await pump(tester);
      await history(tester);
      await tapText(tester, 'Stornieren');
      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      await tapText(tester, 'Stornieren');
      expect(sent(id), {'remove_budget_income': true});
      expect(income(), isNull);
    });

    testWidgets('an income edited since is named, and asked for on its own', (
      tester,
    ) async {
      final id = await booked(tester);
      income()!['amount'] = 12;
      await pump(tester);
      await history(tester);
      expect(find.textContaining('Im Budget (bearbeitet)'), findsOne);
      await tapText(tester, 'Stornieren');
      expect(find.textContaining('wurde nach dem Anlegen geändert'), findsOne);
      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      await tapText(tester, 'Stornieren');
      expect(sent(id), {
        'remove_budget_income': true,
        'confirm_edited_budget_income': true,
      });
      expect(income(), isNull);
    });

    testWidgets('edited behind the back of the page, nothing is taken back '
        'and the page reads anew', (tester) async {
      await booked(tester);
      await pump(tester);
      await history(tester);
      await tapText(tester, 'Stornieren');
      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      income()!['amount'] = 12;
      await tapText(tester, 'Stornieren');
      expect(income(), isNotNull);
      expect(
        find.textContaining('Die Einnahme wurde inzwischen geändert'),
        findsOne,
      );
      expect(find.textContaining('Im Budget (bearbeitet)'), findsOne);
    });

    testWidgets('an income of somebody else in personal budgets stays, and '
        'the page says so', (tester) async {
      await booked(tester);
      server.budgetMode = 'personal';
      // Ada's now, and she changed it.
      income()!
        ..['owner_id'] = 1
        ..['visibility'] = 'shared';
      await pump(tester);
      await history(tester);
      await tapText(tester, 'Stornieren');
      expect(find.textContaining('da du sie nicht löschen darfst'), findsOne);
      expect(find.byType(Switch), findsNothing);
      await tapText(tester, 'Stornieren');
      expect(income(), isNotNull);
    });

    testWidgets('an income that became somebody else’s on the way is left, '
        'and that is said', (tester) async {
      await booked(tester);
      server.budgetMode = 'personal';
      await pump(tester);
      await history(tester);
      await tapText(tester, 'Stornieren');
      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();
      income()!['owner_id'] = 1;
      await tapText(tester, 'Stornieren');
      expect(income(), isNotNull);
      expect(find.textContaining('da du sie nicht löschen darfst'), findsOne);
      expect(find.text('Zahlung storniert.'), findsNothing);
    });

    testWidgets('an income the person may not see is only said to be there', (
      tester,
    ) async {
      await booked(tester);
      server.budgetMode = 'personal';
      income()!
        ..['owner_id'] = 1
        ..['visibility'] = 'private';
      await pump(tester);
      await history(tester);
      expect(find.textContaining('Im Budget'), findsOne);
      expect(find.textContaining('Von Ada'), findsNothing);
      expect(find.text('Als Einnahme'), findsNothing);
    });
  });

  group('Weitergeben', () {
    Future<void> menu(WidgetTester tester) async {
      await tester.tap(find.byType(PopupMenuButton<String>).first);
      await tester.pumpAndSettle();
    }

    test('the names the server gives the files', () {
      String name(String group, {bool json = false}) =>
          splitExportName(SplitGroup(id: 7, name: group), json: json);
      expect(name('WG Köln'), 'split-wg-koln-7.csv');
      expect(name('WG', json: true), 'split-wg-7.json');
      expect(name('  Straße 5! '), 'split-stra-e-5-7.csv');
      expect(name('🏠'), 'split-7.csv');
      expect(name('a' * 60), 'split-${'a' * 48}-7.csv');
      // Cut behind 48 signs, no dash is left at the end.
      expect(name('${'a' * 47} bc'), 'split-${'a' * 47}-7.csv');
    });

    testWidgets('as CSV and as JSON', (tester) async {
      await pump(tester);
      await menu(tester);
      await tapText(tester, 'Als CSV teilen');
      await menu(tester);
      await tapText(tester, 'Als JSON teilen');
      expect(server.splitExports, ['1.csv', '1.json']);
      expect(
        [for (final (name, mime, _) in out.shared) (name, mime)],
        [
          ('split-wg-1.csv', 'text/csv'),
          ('split-wg-1.json', 'application/json'),
        ],
      );
      expect(utf8.decode(out.shared.first.$3), contains('Wocheneinkauf'));
      final json = jsonDecode(utf8.decode(out.shared.last.$3)) as Map;
      expect(((json['data'] as Map)['expenses'] as List), hasLength(2));
    });

    testWidgets('an archived group goes along too, and has nothing else', (
      tester,
    ) async {
      await pump(tester, group: 3);
      await menu(tester);
      expect(find.text('Als CSV teilen'), findsOne);
      expect(find.text('Gruppe bearbeiten'), findsNothing);
    });

    testWidgets('without network the page says so', (tester) async {
      await pump(tester);
      await menu(tester);
      server.offline = true;
      await tapText(tester, 'Als CSV teilen');
      expect(out.shared, isEmpty);
      expect(find.byType(SnackBar), findsOne);
    });

    testWidgets('an older server has no file', (tester) async {
      server.version = '2.95.0';
      await pump(tester);
      await menu(tester);
      expect(find.text('Gruppe bearbeiten'), findsOne);
      expect(find.text('Als CSV teilen'), findsNothing);
    });
  });
}
