import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/documents/documents_held.dart';
import 'package:yuvomi_mobile/core/inventory/inventory.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_history.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_item_screen.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_providers.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_receipt_sheets.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// Attaching and detaching receipts at a thing: the section, the sheet
/// that asks where a receipt comes from, the choice among the documents
/// and the sheet that files a file.
void main() {
  setUpAll(initializeDateFormatting);

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  InventoryItem thing({List<Object>? attachments = const []}) =>
      InventoryItem.fromRow({
        'id': 4,
        'name': 'Fahrrad',
        'category': 'sports',
        'status': 'active',
        'created_by': 1,
        'tracked_dates': <Object>[],
        'attachments': attachments,
        'linked_entries': <Object>[],
      })!;
  final bike = thing(
    attachments: [
      {'id': 1, 'document_id': 7, 'name': 'KFZ Schein'},
      {'id': 2, 'document_id': 8, 'name': 'Rechnung'},
    ],
  );

  group('the receipts of a thing', () {
    testWidgets('an account that may attach sees the section also where '
        'nothing is attached, with what to attach and the button', (
      tester,
    ) async {
      var asked = 0;
      await show(
        tester,
        InventoryReceipts(receipts: const [], onAdd: () => asked++),
      );

      expect(find.text('Belege'), findsOneWidget);
      expect(
        find.text('Rechnung, Garantiekarte oder Anleitung anhängen.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Beleg hinzufügen'));
      expect(asked, 1);
    });

    testWidgets('an account that may not sees nothing where nothing is '
        'attached', (tester) async {
      await show(tester, const InventoryReceipts(receipts: []));

      expect(find.text('Belege'), findsNothing);
      expect(find.text('Beleg hinzufügen'), findsNothing);
    });

    testWidgets('each receipt can be detached; the row still opens the '
        'document the device holds', (tester) async {
      final detached = <int>[];
      final opened = <int>[];
      await show(
        tester,
        InventoryReceipts(
          receipts: bike.receipts!,
          held: const {7},
          onOpen: opened.add,
          onAdd: () {},
          onDetach: (receipt) => detached.add(receipt.documentId),
        ),
      );

      expect(find.byTooltip('Beleg lösen'), findsNWidgets(2));
      expect(
        find.text('Rechnung, Garantiekarte oder Anleitung anhängen.'),
        findsNothing,
      );
      await tester.tap(find.byTooltip('Beleg lösen').last);
      await tester.tap(find.text('KFZ Schein'));
      await tester.tap(find.text('Rechnung'));

      expect(detached, [8]);
      expect(opened, [7]);
    });

    testWidgets('while a receipt is on its way the buttons rest', (
      tester,
    ) async {
      var asked = 0;
      final detached = <int>[];
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: InventoryReceipts(
              receipts: bike.receipts!,
              onAdd: () => asked++,
              onDetach: (receipt) => detached.add(receipt.documentId),
              busy: true,
            ),
          ),
        ),
      );
      // The bar never comes to rest.
      await tester.pump();

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Beleg hinzufügen'));
      await tester.tap(find.byTooltip('Beleg lösen').first);
      expect(asked, 0);
      expect(detached, isEmpty);
    });

    testWidgets('the page of a thing offers both where the account may '
        'attach, and neither where it may not', (tester) async {
      var asked = 0;
      await show(
        tester,
        InventoryItemView(
          item: bike,
          today: DateTime.utc(2026, 12, 10),
          onAddReceipt: () => asked++,
          onDetachReceipt: (_) {},
        ),
      );
      expect(find.byTooltip('Beleg lösen'), findsNWidgets(2));
      await tester.tap(find.text('Beleg hinzufügen'));
      expect(asked, 1);

      await show(
        tester,
        InventoryItemView(item: bike, today: DateTime.utc(2026, 12, 10)),
      );
      expect(find.text('KFZ Schein'), findsOneWidget);
      expect(find.byTooltip('Beleg lösen'), findsNothing);
      expect(find.text('Beleg hinzufügen'), findsNothing);
    });

    testWidgets('a thing whose receipts the server does not name offers '
        'nothing', (tester) async {
      await show(
        tester,
        InventoryItemView(
          item: thing(attachments: null),
          today: DateTime.utc(2026, 12, 10),
          onAddReceipt: () {},
        ),
      );

      expect(find.text('Belege'), findsNothing);
    });

    testWidgets('reads in English', (tester) async {
      await show(
        tester,
        InventoryReceipts(
          receipts: bike.receipts!,
          onAdd: () {},
          onDetach: (_) {},
        ),
        locale: 'en',
      );

      expect(find.text('Receipts'), findsOneWidget);
      expect(find.text('Add receipt'), findsOneWidget);
      expect(find.byTooltip('Detach receipt'), findsNWidgets(2));
    });
  });

  group('where a receipt comes from', () {
    Future<List<ReceiptSource?>> ask(
      WidgetTester tester, {
      required bool upload,
    }) async {
      final answers = <ReceiptSource?>[];
      await show(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => answers.add(
              await showReceiptSourceSheet(context, upload: upload),
            ),
            child: const Text('fragen'),
          ),
        ),
      );
      await tester.tap(find.text('fragen'));
      await tester.pumpAndSettle();
      return answers;
    }

    testWidgets('an account that may file documents chooses among a '
        'document, a file and a photo', (tester) async {
      final answers = await ask(tester, upload: true);

      expect(find.text('Vorhandenes Dokument'), findsOneWidget);
      expect(find.text('Datei hochladen'), findsOneWidget);
      await tester.tap(find.text('Foto aufnehmen'));
      await tester.pumpAndSettle();

      expect(answers, [ReceiptSource.photo]);
    });

    testWidgets('an account that may only read documents is offered those '
        'that are there', (tester) async {
      final answers = await ask(tester, upload: false);

      expect(find.text('Datei hochladen'), findsNothing);
      expect(find.text('Foto aufnehmen'), findsNothing);
      await tester.tap(find.text('Vorhandenes Dokument'));
      await tester.pumpAndSettle();

      expect(answers, [ReceiptSource.existing]);
    });
  });

  group('choosing a document', () {
    const choices = <ReceiptChoice>[
      (id: 3, name: 'Anleitung Fahrrad', detail: 'Inventar · 1. Dez. 2026'),
      (id: 7, name: 'KFZ Schein', detail: 'Versicherungen / Auto'),
      (id: 9, name: 'Zeugnis', detail: ''),
    ];

    Future<List<int?>> open(
      WidgetTester tester,
      List<ReceiptChoice> documents, {
      String locale = 'de',
    }) async {
      final picked = <int?>[];
      await show(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked.add(
              await showModalBottomSheet<int>(
                context: context,
                isScrollControlled: true,
                builder: (context) => ReceiptPickerSheet(documents: documents),
              ),
            ),
            child: const Text('wählen'),
          ),
        ),
        locale: locale,
      );
      await tester.tap(find.text('wählen'));
      await tester.pumpAndSettle();
      return picked;
    }

    testWidgets('each document stands with where it lies; the one tapped '
        'is the answer', (tester) async {
      final picked = await open(tester, choices);

      expect(find.text('Dokument auswählen'), findsOneWidget);
      expect(find.text('Inventar · 1. Dez. 2026'), findsOneWidget);
      expect(find.text('Zeugnis'), findsOneWidget);
      await tester.tap(find.text('KFZ Schein'));
      await tester.pumpAndSettle();

      expect(picked, [7]);
    });

    testWidgets('the search narrows the list by name and by where a '
        'document lies, whatever the case', (tester) async {
      await open(tester, choices);

      await tester.enterText(find.byType(TextField), 'kfz');
      await tester.pump();
      expect(find.text('KFZ Schein'), findsOneWidget);
      expect(find.text('Zeugnis'), findsNothing);

      await tester.enterText(find.byType(TextField), 'INVENTAR');
      await tester.pump();
      expect(find.text('Anleitung Fahrrad'), findsOneWidget);
      expect(find.text('KFZ Schein'), findsNothing);

      await tester.enterText(find.byType(TextField), 'gibt es nicht');
      await tester.pump();
      expect(find.text('Keine passenden Dokumente'), findsOneWidget);
    });

    testWidgets('without a document to attach the sheet says so and asks '
        'for no search', (tester) async {
      await open(tester, const []);

      expect(
        find.text('Es gibt kein Dokument, das sich noch anhängen lässt.'),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('reads in English', (tester) async {
      await open(tester, const [], locale: 'en');

      expect(find.text('Select document'), findsOneWidget);
      expect(
        find.text('There is no document left that could be attached.'),
        findsOneWidget,
      );
    });

    test('what can be attached: what is not put aside and not attached '
        'yet, by name, with its folder and the day it was filed', () {
      Map<String, dynamic> document(
        int id,
        String name, {
        int? folder,
        String status = 'active',
      }) => {
        'id': id,
        'name': name,
        'original_name': '$name.pdf',
        'category': 'other',
        'status': status,
        'visibility': 'family',
        'folder_id': folder,
        'created_by': 1,
        'created_at': '2026-12-01T10:00:00Z',
        'allowed_member_ids': <int>[],
      };
      final rows = [
        {'folder': true, 'id': 1, 'name': 'Versicherungen', 'parent_id': null},
        {'folder': true, 'id': 2, 'name': 'Auto', 'parent_id': 1},
        document(7, 'KFZ Schein', folder: 2),
        document(3, 'anleitung'),
        document(8, 'Rechnung'),
        document(9, 'Altes', status: 'archived'),
      ];

      final choices = receiptChoices(
        DocumentsHeld(rows),
        attached: const {8},
        day: (day) => '${day.day}.${day.month}.',
      );

      expect([for (final choice in choices) choice.id], [3, 7]);
      expect(choices.first.detail, '1.12.');
      expect(choices.last.detail, contains('Auto'));
      expect(choices.last.detail, endsWith(' · 1.12.'));
    });
  });

  group('filing a file as a receipt', () {
    Future<void> open(
      WidgetTester tester, {
      required Future<ReceiptUploadProblem?> Function(
        String name,
        String category,
        String key,
      )
      send,
      List<bool?>? closed,
      String locale = 'de',
    }) async {
      await show(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              // Opens also where nobody asks how the sheet closed.
              final answer = await showModalBottomSheet<bool>(
                context: context,
                isScrollControlled: true,
                builder: (context) => ReceiptUploadSheet(
                  fileLine: 'rechnung.pdf · 12 KB',
                  name: 'Fahrrad - Beleg',
                  folder: 'Inventar',
                  send: send,
                ),
              );
              closed?.add(answer);
            },
            child: const Text('hochladen'),
          ),
        ),
        locale: locale,
      );
      await tester.tap(find.text('hochladen'));
      await tester.pumpAndSettle();
    }

    testWidgets('the sheet names the file, proposes a name and the '
        'category, says where the document goes, and sends what was '
        'entered', (tester) async {
      final sent = <String>[];
      final closed = <bool?>[];
      await open(
        tester,
        closed: closed,
        send: (name, category, key) async {
          sent.add('$name | $category');
          return null;
        },
      );

      expect(find.text('Beleg hochladen'), findsOneWidget);
      expect(find.text('rechnung.pdf · 12 KB'), findsOneWidget);
      expect(find.text('Fahrrad - Beleg'), findsOneWidget);
      expect(find.text('Garantie'), findsOneWidget);
      expect(
        find.text(
          'Das Dokument liegt danach unter „Dokumente“ im Ordner „Inventar“ '
          'und ist für die Familie sichtbar.',
        ),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), ' Rechnung Fahrrad ');
      await tester.tap(find.text('Garantie'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finanzen').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hochladen'));
      await tester.pumpAndSettle();

      expect(sent, ['Rechnung Fahrrad | finance']);
      expect(closed, [true]);
    });

    testWidgets('without a name nothing is sent', (tester) async {
      final sent = <String>[];
      await open(
        tester,
        send: (name, category, key) async {
          sent.add(name);
          return null;
        },
      );

      await tester.enterText(find.byType(TextField), '  ');
      await tester.tap(find.text('Hochladen'));
      await tester.pumpAndSettle();

      expect(find.text('Der Name fehlt.'), findsOneWidget);
      expect(sent, isEmpty);
      expect(find.text('Beleg hochladen'), findsOneWidget);
    });

    testWidgets('what went wrong is said and what was entered stays; the '
        'same sent again goes under the same key, something else under '
        'a new one', (tester) async {
      final keys = <String>[];
      await open(
        tester,
        send: (name, category, key) async {
          keys.add(key);
          return (text: 'Es kam keine Antwort.', filed: false);
        },
      );

      await tester.tap(find.text('Hochladen'));
      await tester.pumpAndSettle();
      expect(find.text('Es kam keine Antwort.'), findsOneWidget);
      expect(find.text('Fahrrad - Beleg'), findsOneWidget);

      await tester.tap(find.text('Hochladen'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Anders');
      await tester.tap(find.text('Hochladen'));
      await tester.pumpAndSettle();

      expect(keys, hasLength(3));
      expect(keys[1], keys[0]);
      expect(keys[2], isNot(keys[0]));
    });

    testWidgets('a document that is filed and not attached: name and '
        'category stand, and the button attaches', (tester) async {
      final sent = <String>[];
      final closed = <bool?>[];
      var answers = <ReceiptUploadProblem?>[
        (text: 'Der Server kann gerade nicht. Schon abgelegt.', filed: true),
        null,
      ];
      await open(
        tester,
        closed: closed,
        send: (name, category, key) async {
          sent.add('$name $key');
          final answer = answers.first;
          answers = answers.sublist(1);
          return answer;
        },
      );

      await tester.tap(find.text('Hochladen'));
      await tester.pumpAndSettle();

      expect(
        find.text('Der Server kann gerade nicht. Schon abgelegt.'),
        findsOneWidget,
      );
      expect(find.text('Hochladen'), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

      await tester.tap(find.text('Anhängen'));
      await tester.pumpAndSettle();

      expect(sent, hasLength(2));
      expect(sent[1], sent[0]);
      expect(closed, [true]);
    });

    testWidgets('giving up closes the sheet and sends nothing', (tester) async {
      final sent = <String>[];
      final closed = <bool?>[];
      await open(
        tester,
        closed: closed,
        send: (name, category, key) async {
          sent.add(name);
          return null;
        },
      );

      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      expect(sent, isEmpty);
      expect(closed, [null]);
    });

    testWidgets('reads in English', (tester) async {
      await open(tester, send: (_, _, _) async => null, locale: 'en');

      expect(find.text('Upload receipt'), findsOneWidget);
      expect(find.text('Document category'), findsOneWidget);
      expect(find.text('Warranty'), findsOneWidget);
    });
  });

  group('what a receipt is called', () {
    late AppLocalizations l;

    setUp(() async {
      l = await AppLocalizations.delegate.load(const Locale('de'));
    });

    test('after its thing', () {
      expect(receiptName(l, ' Fahrrad '), 'Fahrrad - Beleg');
    });

    test('is cut where the thing has a name as long as a document may '
        'have', () {
      final name = receiptName(l, 'x' * 200);

      expect(name, hasLength(200));
      expect(name, endsWith(' - Beleg'));
    });
  });
}
