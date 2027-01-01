import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/budget/bank_csv.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart';
import 'package:yuvomi_mobile/core/budget/budget_writer.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/documents/document_source.dart';
import 'package:yuvomi_mobile/core/documents/folder_upload.dart';
import 'package:yuvomi_mobile/core/look/app_look.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/share/file_out.dart';
import 'package:yuvomi_mobile/core/share/page_out.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/features/budget/budget_import_screen.dart';
import 'package:yuvomi_mobile/features/budget/budget_providers.dart';
import 'package:yuvomi_mobile/features/budget/budget_screen.dart';
import 'package:yuvomi_mobile/features/documents/documents_providers.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

class _Source implements DocumentSource {
  SourcedDocuments answer = const SourcedDocuments();
  final asked = <String>[];

  @override
  Future<SourcedDocuments> pick(
    List<String> types, {
    int max = documentPickMax,
  }) async {
    asked.add('${types.first} $max');
    return answer;
  }

  @override
  Future<SourcedDocuments> photo() => throw UnimplementedError();

  @override
  Future<SourcedTree?> tree() => throw UnimplementedError();

  @override
  Future<FetchedFile> fetch(TreeFile file) => throw UnimplementedError();
}

class _Out implements FileOut {
  OutOutcome outcome = OutOutcome.done;
  final shared = <({String name, String text, String mime})>[];

  @override
  Future<OutOutcome> shareFile(
    String fileName,
    List<int> bytes,
    String mime,
  ) async {
    shared.add((name: fileName, text: utf8.decode(bytes), mime: mime));
    return outcome;
  }
}

/// A statement as a bank exports it: one column with the sign, two equal
/// coffees, a booking in dollars and a line that is no booking.
const _statement =
    'Datum;Text;Betrag;Art\n'
    '01.12.2026;Gehalt;2.000,00;Lohn\n'
    '03.12.2026;Kaffee;-2,50;\n'
    '03.12.2026;Kaffee;-2,50;\n'
    '04.12.2026;Hotel;-120,00 USD;\n'
    'kein Tag;Zoo;-9,00;\n';

/// The columns as they are mapped for [_statement].
const _mapped = BankMapping(
  delimiter: ';',
  date: 0,
  title: 1,
  amount: 2,
  dateFormat: 'dmy',
  decimal: ',',
  identity: [0, 1, 2],
);

const _income = BudgetCategory(
  key: 'salary',
  label: 'Gehalt',
  name: 'Earned income',
  income: true,
);
const _sharedIncome = BudgetCategory(
  key: 'misc_in',
  label: 'Sonstiges',
  income: true,
);
const _sharedExpense = BudgetCategory(
  key: 'misc',
  label: 'Sonstiges',
  income: false,
);
const _renamed = BudgetCategory(key: 'food', label: 'misc', income: false);

/// The file of a bank read into the budget.
void main() {
  setUpAll(initializeDateFormatting);

  group('Kategorie der Datei', () {
    const all = [_renamed, _income, _sharedIncome, _sharedExpense];
    String? key(String value, int cents) =>
        budgetCategoryNamed(all, value, cents)?.key;

    test('by key, by the name shown and by the one the server keeps', () {
      expect(key(' salary ', 100), 'salary');
      expect(key('GEHALT', 100), 'salary');
      expect(key('salary', 100), 'salary');
      expect(key('SALARY', 100), 'salary');
      expect(key('earned Income', 100), 'salary');
      expect(key('Urlaub', 100), isNull);
    });

    test('of two with one name the amount tells which', () {
      expect(key('Sonstiges', 100), 'misc_in');
      expect(key('Sonstiges', -100), 'misc');
      // Nothing of the same kind: the other one.
      expect(key('Gehalt', -100), 'salary');
    });

    test('a key before the name of another one', () {
      expect(key('misc', -100), 'misc');
    });
  });

  test('an answer is read with what the app itself could not read', () {
    final result = BankImportResult.fromJson({
      'imported': 2,
      'skipped': [
        {'line': 4, 'title': 'Kaffee'},
      ],
      'failed': [
        {'line': 6, 'problem': 'category', 'title': 'Zoo'},
        {'line': 7, 'problem': 'etwas Neues', 'title': null},
      ],
    })!;
    expect(result.total, 5);
    expect(result.skipped.single, (line: 4, title: 'Kaffee'));
    expect(result.failed.first.problem, BankRowProblem.category);
    expect(result.failed.last, (
      line: 7,
      problem: BankRowProblem.columns,
      title: '',
    ));
    final whole = result.withUnread([
      (line: 1, problem: BankRowProblem.above, title: 'Saldo'),
    ]);
    expect(whole.total, 6);
    expect(whole.failed.first.line, 1);
    expect(BankImportResult.fromJson(null), isNull);
    expect(BankImportResult.fromJson({'skipped': <Object>[]}), isNull);
  });

  test('an answer without a result counts as none', () async {
    final writer = BudgetWriter(
      api: ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: FakeServer().credential,
        httpClient: MockClient(
          (request) async => http.Response(
            '{"data":{}}',
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      ),
      refresh: () async {},
      refreshRights: () async {},
      sessionEnded: () async {},
    );
    expect(
      await writer.importRows(
        account: null,
        header: const ['Datum', 'Text', 'Betrag'],
        mapping: _mapped,
        rows: const [],
        key: 'versuch-1',
      ),
      (failure: BudgetWriteFailure.unanswered, result: null),
    );
  });

  test('one column of sums or a pair, never both', () {
    final table = readBankTable(
      'Datum;Text;Soll;Haben;Betrag\n01.12.2026;Brot;3,50;;-3,50\n',
      ';',
    );
    final pair = _mapped.copyWith(
      amount: () => null,
      debit: () => 2,
      credit: () => 3,
    );
    final sums = assignBankColumn(table, pair, BankColumn.amount, 4);
    expect((sums.amount, sums.debit, sums.credit), (4, null, null));
    final back = assignBankColumn(table, sums, BankColumn.credit, 3);
    expect((back.amount, back.credit), (null, 3));
    // Taking one away leaves the other.
    final none = assignBankColumn(table, pair, BankColumn.amount, null);
    expect((none.debit, none.credit), (2, 3));
  });

  group('Zuordnungsdatei', () {
    const text = 'Datum;Text;Betrag\n01.12.2026;Brot, Milch;-3,50\n';
    const header = ['Datum', 'Text', 'Betrag'];
    final saved = bankMappingFile(header, _mapped);

    test('its separator counts, not the one the file was read with', () {
      final read = loadBankMapping(saved, text, readBankTable(text, ','));
      expect(read.problem, isNull);
      expect(read.file?.table.header, header);
      expect(read.file?.mapping.amount, 2);
    });

    test('another file with a header and a mapping is none', () {
      final other = {
        ...jsonDecode(saved) as Map<String, dynamic>,
        'format': 'etwas anderes',
      };
      expect(
        loadBankMapping(jsonEncode(other), text, readBankTable(text, ';')),
        (file: null, problem: BankMappingProblem.invalid),
      );
    });
  });

  group('Seite', () {
    late FakeServer server;
    late AppDatabase db;
    late ApiClient api;
    late _Source source;
    late _Out out;
    late Directory cache;
    late int giro;
    late int dollar;
    late BudgetHeld held;

    setUp(() {
      chosenAppLanguage = 'de';
      server = FakeServer()..clock = () => DateTime(2026, 12, 13, 12);
      db = AppDatabase(NativeDatabase.memory());
      api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
      source = _Source();
      out = _Out();
      cache = Directory.systemTemp.createTempSync('bank');
      giro = server.addBudgetAccount('Giro');
      dollar = server.addBudgetAccount('Dollar', currency: 'USD');
      held = BudgetHeld(
        categories: {
          for (final row in server.budgetCategories)
            row['key'] as String: BudgetCategory.fromJson(row)!,
        },
        accountList: [
          BudgetAccount(id: giro, name: 'Giro'),
          BudgetAccount(id: dollar, name: 'Dollar', currency: 'USD'),
          const BudgetAccount(id: 99, name: 'Aufgelöst', archived: true),
        ],
      );
    });

    tearDown(() {
      chosenAppLanguage = null;
      cache.deleteSync(recursive: true);
      return db.close();
    });

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 6000);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      Future<void> refresh() async {}
      final router = GoRouter(
        initialLocation: '/budget',
        routes: [
          GoRoute(
            path: '/budget',
            builder: (context, state) => const Scaffold(body: Text('Budget')),
          ),
          GoRoute(
            path: '/import',
            builder: (context, state) => const BudgetImportScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
            apiClientProvider.overrideWithValue(api),
            budgetReaderProvider.overrideWithValue(BudgetReader(api)),
            budgetHeldProvider.overrideWithValue(held),
            documentSourceProvider.overrideWithValue(source),
            fileOutProvider.overrideWithValue(out),
            budgetWriterProvider.overrideWithValue(
              BudgetWriter(
                api: api,
                refresh: refresh,
                refreshRights: () async {},
                sessionEnded: () async {},
              ),
            ),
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
      router.push<void>('/import').ignore();
      await tester.pumpAndSettle();
    }

    /// Chooses a file with [bytes] at [button].
    Future<void> file(
      WidgetTester tester,
      List<int> bytes, {
      Finder? button,
      String name = 'umsaetze.csv',
    }) async {
      final at = button ?? find.byKey(const ValueKey('budget import file'));
      await tester.runAsync(() async {
        final file = File('${cache.path}/$name')..writeAsBytesSync(bytes);
        source.answer = SourcedDocuments(
          files: [SharedFile(path: file.path, name: name, size: bytes.length)],
        );
        await tester.tap(at);
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pumpAndSettle();
    }

    /// Chooses [option] in the field called [label].
    Future<void> choose(
      WidgetTester tester,
      String label,
      String option,
    ) async {
      final field = find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate(
          (w) =>
              w is DropdownButtonFormField<Object?> ||
              '${w.runtimeType}'.startsWith('DropdownButtonFormField'),
        ),
      );
      await tester.ensureVisible(field.first);
      await tester.pumpAndSettle();
      await tester.tap(field.first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    Future<void> run(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('budget import run')));
      await tester.pumpAndSettle();
    }

    Map<String, dynamic> sent() => server.bodies['POST /budget/import']!;

    /// As if somebody had imported a file with these columns before.
    void known() =>
        server.budgetImportMappings[(
          server.userId,
          bankHeaderKey(const ['Datum', 'Text', 'Betrag', 'Art']),
        )] = _mapped
            .toJson();

    for (final (version, mayWrite, offered) in [
      ('2.104.0', true, true),
      ('2.104.0', false, false),
      ('2.103.0', true, false),
    ]) {
      testWidgets('the menu of the budget offers it: $version, '
          'may write: $mayWrite', (tester) async {
        server.version = version;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              sessionStoreProvider.overrideWithValue(
                MemorySessionStore(
                  Session(
                    server: Uri.parse('https://yuvomi.test'),
                    credential: server.credential,
                    account: Account(
                      user: const SessionUser(
                        id: 1,
                        username: 'ada',
                        displayName: 'Ada',
                        avatarColor: '#FF2D55',
                      ),
                      modules: {'budget': mayWrite ? 'write' : 'read'},
                    ),
                  ),
                ),
              ),
              apiClientProvider.overrideWithValue(api),
            ],
            child: const MaterialApp(
              locale: Locale('de'),
              localizationsDelegates: [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: BudgetScreen(),
            ),
          ),
        );
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 1));
        });
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byTooltip('Mehr'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Auswertung'), findsOne);
        expect(find.text('CSV importieren'), offered ? findsOne : findsNothing);
      });
    }

    testWidgets('a file not seen before: the columns are asked, then shown '
        'and booked on the account chosen', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Konto'));
      await tester.pumpAndSettle();
      expect(find.text('Giro'), findsWidgets);
      expect(find.text('Aufgelöst'), findsNothing, reason: 'archived');
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      await run(tester);
      expect(find.text('Wähle zuerst eine Datei.'), findsOne);

      await file(tester, utf8.encode(_statement));
      expect(source.asked.single, 'text/csv 1');
      expect(find.text('umsaetze.csv'), findsOne);
      expect(find.text('Wähle zuerst eine Datei.'), findsNothing);
      expect(find.textContaining('ist bekannt'), findsNothing);
      // What an amount is, is never guessed for a file not seen before.
      const missing =
          'Noch zu wählen: Betrag (mit Vorzeichen) / '
          'Ausgang (Soll) / Eingang (Haben)';
      expect(find.textContaining(missing), findsOne);
      expect(find.text('Vorschau'), findsNothing);
      await run(tester);
      expect(find.textContaining(missing), findsNWidgets(2));
      expect(server.bodies['POST /budget/import'], isNull);

      await choose(tester, 'Betrag (mit Vorzeichen)', 'Betrag');
      // 01.12. may be the first of December or the twelfth of January.
      expect(find.text('Noch zu wählen: Datumsformat'), findsOne);
      await choose(tester, 'Datumsformat', 'Tag zuerst (31.12.2026)');
      expect(find.textContaining(missing), findsNothing);
      expect(find.text('Bereit zum Import: 3, fehlerhaft: 2'), findsOne);
      expect(find.text('Gehalt'), findsOne);
      expect(find.text('+2.000,00\u00a0€'), findsOne);
      expect(find.text('−2,50\u00a0€'), findsNWidgets(2));
      expect(
        find.text(
          'Zeile 5: andere Währung als das gewählte Konto oder das '
          'Budget – Hotel',
        ),
        findsOne,
      );
      expect(find.text('Zeile 6: das Datum ist nicht lesbar – Zoo'), findsOne);

      // Taken off and put back, the fields keep the order of the file.
      for (var i = 0; i < 2; i++) {
        await tester.tap(
          find.byKey(const ValueKey('budget import identity 0')),
        );
        await tester.pumpAndSettle();
      }
      await choose(tester, 'Konto', 'Giro');
      await run(tester);
      expect((sent()['mapping'] as Map)['identity'], [0, 1, 2]);
      expect(sent()['account_id'], giro);
      expect(
        sent()['header_key'],
        bankHeaderKey(const ['Datum', 'Text', 'Betrag', 'Art']),
      );
      expect((sent()['mapping'] as Map)['amount'], 2);
      expect(sent()['rows'], hasLength(3));
      expect(server.budgetEntries, hasLength(3));
      expect(server.budgetEntries.first['amount'], 2000);
      expect(server.budgetEntries.first['account_id'], giro);
      expect(server.budgetEntries.first['category'], '');
      expect(
        find.text(
          'Zu importierende Datensätze: 5; importiert: 3; '
          'übersprungen: 0; Fehler: 2',
        ),
        findsOne,
      );
      expect(find.textContaining('Zeile 6'), findsOne);
      await tester.tap(find.text('Schließen'));
      await tester.pumpAndSettle();
      expect(find.text('Budget'), findsOne);
    });

    testWidgets('a known file needs nothing; imported twice it adds nothing '
        'and says which were there', (tester) async {
      known();
      await pump(tester);
      await file(tester, utf8.encode(_statement));
      expect(
        find.text(
          'Dieses Dateiformat ist bekannt. Prüfe die Vorschau und '
          'importiere dann.',
        ),
        findsOne,
      );
      // The columns stand closed: nothing is open.
      expect(find.text('Spalten zuordnen'), findsOne);
      expect(find.text('Datumsformat').hitTestable(), findsNothing);
      await run(tester);
      expect(server.budgetEntries, hasLength(3));
      await tester.tap(find.text('Schließen'));
      await tester.pumpAndSettle();

      await pump(tester);
      await file(tester, utf8.encode(_statement));
      await run(tester);
      expect(server.budgetEntries, hasLength(3));
      expect(
        find.text(
          'Zu importierende Datensätze: 5; importiert: 0; '
          'übersprungen: 3; Fehler: 2',
        ),
        findsOne,
      );
      // By the lines of the file, whatever became of them.
      final lines = [
        for (final text in tester.widgetList<Text>(
          find.textContaining(RegExp(r'^Zeile \d')),
        ))
          text.data!.substring(0, 7),
      ];
      expect(lines, ['Zeile 2', 'Zeile 3', 'Zeile 4', 'Zeile 5', 'Zeile 6']);
      expect(find.text('Zeile 2: bereits importiert – Gehalt'), findsOne);
    });

    testWidgets('a faulty line before one that was there stands before it', (
      tester,
    ) async {
      known();
      await pump(tester);
      await file(tester, utf8.encode(_statement));
      await run(tester);
      await tester.tap(find.text('Schließen'));
      await tester.pumpAndSettle();

      final lines = _statement.split('\n');
      await pump(tester);
      await file(
        tester,
        utf8.encode([lines.first, lines[5], ...lines.sublist(1, 5)].join('\n')),
      );
      await run(tester);
      expect(
        [
          for (final text in tester.widgetList<Text>(
            find.textContaining(RegExp(r'^Zeile \d')),
          ))
            text.data!.substring(0, 7),
        ],
        ['Zeile 2', 'Zeile 3', 'Zeile 4', 'Zeile 5', 'Zeile 6'],
      );
    });

    testWidgets('the currency is that of the account, and a category the file '
        'names is found', (tester) async {
      known();
      await pump(tester);
      await file(tester, utf8.encode(_statement));
      await choose(tester, 'Konto', 'Dollar');
      expect(find.text('Bereit zum Import: 4, fehlerhaft: 1'), findsOne);
      expect(find.text('−120,00\u00a0\$'), findsOne);

      await tester.tap(find.text('Spalten zuordnen'));
      await tester.pumpAndSettle();
      await choose(tester, 'Kategorie', 'Art');
      // "Lohn" is no category here.
      expect(find.text('Zeile 2: unbekannte Kategorie – Gehalt'), findsOne);
    });

    testWidgets('a pair of columns asks for the usual sign of each; fields to '
        'tell duplicates by, and another separator', (tester) async {
      await pump(tester);
      await file(
        tester,
        utf8.encode(
          'Datum;Text;Soll;Haben\n'
          '13.12.2026;Kaffee;-2,50;\n'
          '14.12.2026;Lohn;;10,00\n',
        ),
      );
      expect(find.textContaining('Übliches Vorzeichen'), findsNothing);
      await choose(tester, 'Ausgang (Soll)', 'Soll');
      await choose(tester, 'Eingang (Haben)', 'Haben');
      expect(find.text('Übliches Vorzeichen - Ausgang (Soll)'), findsOne);
      await choose(tester, 'Übliches Vorzeichen - Ausgang (Soll)', '-100');
      await choose(tester, 'Übliches Vorzeichen - Eingang (Haben)', '100');
      expect(find.text('−2,50\u00a0€'), findsOne);
      expect(find.text('+10,00\u00a0€'), findsOne);
      await choose(tester, 'Übliches Vorzeichen - Ausgang (Soll)', '100');
      expect(find.text('+2,50\u00a0€'), findsOne);

      FilterChip chip(int i) =>
          tester.widget(find.byKey(ValueKey('budget import identity $i')));
      final before = [for (var i = 0; i < 4; i++) chip(i).selected];
      await tester.tap(find.byKey(const ValueKey('budget import identity 1')));
      await tester.pumpAndSettle();
      expect(chip(1).selected, !before[1]);
      await tester.tap(find.byKey(const ValueKey('budget import identity 1')));
      await tester.pumpAndSettle();
      expect([for (var i = 0; i < 4; i++) chip(i).selected], before);

      await choose(tester, 'Spaltentrennzeichen', ',');
      expect(find.textContaining('Noch zu wählen'), findsOne);
    });

    testWidgets('a mapping is shared as a file and taken from one', (
      tester,
    ) async {
      known();
      await pump(tester);
      await file(tester, utf8.encode(_statement));
      await tester.tap(find.text('Spalten zuordnen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zuordnung als Datei speichern'));
      await tester.pumpAndSettle();
      final shared = out.shared.single;
      expect(shared.name, 'yuvomi-budget-mapping.json');
      expect(shared.mime, 'application/json');
      expect((jsonDecode(shared.text) as Map)['header'], [
        'Datum',
        'Text',
        'Betrag',
        'Art',
      ]);

      // Taken where the columns were not known.
      server.budgetImportMappings.clear();
      await file(tester, utf8.encode(_statement), name: 'neu.csv');
      expect(find.textContaining('Noch zu wählen'), findsOne);
      final load = find.text('Zuordnungsdatei laden');
      await file(tester, utf8.encode('{}'), button: load, name: 'a.json');
      expect(source.asked.last, 'application/json 1');
      expect(find.text('Das ist keine Zuordnungsdatei.'), findsOne);
      await file(
        tester,
        utf8.encode(bankMappingFile(const ['a', 'b'], _mapped)),
        button: load,
        name: 'b.json',
      );
      expect(
        find.text('Diese Zuordnung gehört zu einer Datei mit anderen Spalten.'),
        findsOne,
      );
      await file(
        tester,
        utf8.encode(shared.text),
        button: load,
        name: 'c.json',
      );
      expect(find.textContaining('anderen Spalten'), findsNothing);
      expect(find.text('Bereit zum Import: 3, fehlerhaft: 2'), findsOne);
      expect(find.textContaining('ist bekannt'), findsOne);

      out.outcome = OutOutcome.noApp;
      await tester.tap(find.text('Zuordnung als Datei speichern'));
      await tester.pump();
      expect(find.byType(SnackBar), findsOne);
    });

    testWidgets('too large, too many rows, none, none that fits, and texts '
        'too long together', (tester) async {
      await pump(tester);
      const tooLarge =
          'Die Datei ist zu groß. Ein Import fasst höchstens '
          '3000 Zeilen und 1 MB.';
      await file(tester, List.filled(bankCsvMaxBytes + 1, 65));
      expect(find.text(tooLarge), findsOne);
      await file(tester, utf8.encode('Datum;Text;Betrag\n'), name: 'b.csv');
      expect(
        find.text('In dieser Datei wurden keine Zeilen gefunden.'),
        findsOne,
      );
      // The reason stays what it is when asked to import.
      await run(tester);
      expect(
        find.text('In dieser Datei wurden keine Zeilen gefunden.'),
        findsOne,
      );
      await file(
        tester,
        utf8.encode(
          'Datum;Text;Betrag;Art\n${'03.12.2026;Kaffee;-2,50;\n' * 3001}',
        ),
        name: 'c.csv',
      );
      expect(find.text(tooLarge), findsOne);
      expect(find.text('Spalten zuordnen'), findsNothing);

      known();
      await file(
        tester,
        utf8.encode(
          'Datum;Text;Betrag;Art\n'
          '03.12.2026;;-2,50;\n04.12.2026;;-2,50;\n',
        ),
        name: 'd.csv',
      );
      await run(tester);
      expect(find.text('Keine Zeile kann importiert werden.'), findsOne);

      // The file itself is small enough, what would be sent is not.
      await file(
        tester,
        utf8.encode(
          'Datum;Text;Betrag;Art\n'
          '${'03.12.2026;${'ä' * 200};-2,50;\n' * 2400}',
        ),
        name: 'e.csv',
      );
      expect(find.text(tooLarge), findsNothing);
      await run(tester);
      expect(find.textContaining('zusammen zu lang'), findsOne);
      expect(server.bodies['POST /budget/import'], isNull);
    });

    testWidgets('without the saved mappings the columns are asked; a failed '
        'import keeps everything and is tried again under the same name', (
      tester,
    ) async {
      known();
      await pump(tester);
      server.offline = true;
      await file(tester, utf8.encode(_statement));
      expect(find.textContaining('Noch zu wählen'), findsOne);
      await choose(tester, 'Betrag (mit Vorzeichen)', 'Betrag');
      await choose(tester, 'Datumsformat', 'Tag zuerst (31.12.2026)');
      await run(tester);
      expect(find.text('Bereit zum Import: 3, fehlerhaft: 2'), findsOne);
      expect(find.textContaining('Verbindung'), findsOne);
      expect(server.budgetEntries, isEmpty);
      server.offline = false;
      await run(tester);
      expect(server.budgetEntries, hasLength(3));
    });

    testWidgets('an answer that gets lost: asked again it is the same import, '
        'not one of rows that are there', (tester) async {
      known();
      await pump(tester);
      await file(tester, utf8.encode(_statement));
      server.unanswered.add((method: 'POST', path: '/budget/import'));
      await run(tester);
      expect(server.budgetEntries, hasLength(3));
      expect(find.text('Vorschau'), findsOne);
      await run(tester);
      expect(server.budgetEntries, hasLength(3));
      expect(find.textContaining('importiert: 3; übersprungen: 0'), findsOne);
    });

    testWidgets('the export of the web app is read without a choice, with its '
        'categories; eight of the rows are shown', (tester) async {
      await pump(tester);
      final food = held.categories.values.firstWhere((c) => !c.income);
      await file(
        tester,
        utf8.encode(
          'Date,Title,Amount,Category,Subcategory,Recurring,Status,Created by,Currency\n'
          '${[for (var day = 10; day < 20; day++) '2026-12-$day,Einkauf,-5.00,${food.key},,No,Booked,Ada,EUR\n'].join()}',
        ),
      );
      expect(find.textContaining('ist ein Export aus Yuvomi'), findsOne);
      expect(find.text('Bereit zum Import: 10, fehlerhaft: 0'), findsOne);
      expect(find.text('Einkauf'), findsNWidgets(8));
      expect(find.textContaining('10. Dez. 2026 · ${food.label}'), findsOne);
      await run(tester);
      expect(server.budgetEntries, hasLength(10));
      expect(server.budgetEntries.first['category'], food.key);
    });

    testWidgets('a column without a name goes by its place', (tester) async {
      await pump(tester);
      await file(
        tester,
        utf8.encode('Datum;Text;;Betrag\n13.12.2026;Brot;x;-1,00\n'),
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('budget import identity 2')),
          matching: find.text('3'),
        ),
        findsOne,
      );
    });

    testWidgets('a file chosen is not left without a question; the page alone '
        'is, and so is the result', (tester) async {
      known();
      await pump(tester);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Budget'), findsOne);

      await pump(tester);
      await file(tester, utf8.encode(_statement));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Eingaben verwerfen?'), findsOne);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      await run(tester);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Eingaben verwerfen?'), findsNothing);
      expect(find.text('Budget'), findsOne);
    });
  });
}
