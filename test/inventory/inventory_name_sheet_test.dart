import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/inventory/inventory_failure.dart';
import 'package:yuvomi_mobile/features/inventory/inventory_name_sheet.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The sheet for the name of a place or of a category of the inventory.
void main() {
  /// Opens the sheet over a page. [answers] are what the saves answer, one
  /// after another; the last one stays.
  Future<void> open(
    WidgetTester tester, {
    String name = '',
    List<(String, String)>? saved,
    List<InventoryFailure?> answers = const [null],
    Future<InventoryFailure?> Function()? save,
    bool canDelete = false,
    List<int>? deleted,
    InventoryFailure? deleteAnswer,
    bool askBeforeRename = false,
    String locale = 'de',
  }) async {
    var tries = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (context) => InventoryNameSheet(
                  title: name.isEmpty ? 'Neuer Ort' : 'Ort ändern',
                  name: name,
                  askBeforeRename: askBeforeRename,
                  onSave: (name, key) async {
                    saved?.add((name, key));
                    if (save != null) return save();
                    final answer =
                        answers[tries < answers.length
                            ? tries
                            : answers.length - 1];
                    tries++;
                    return answer;
                  },
                  onDelete: canDelete
                      ? () async {
                          deleted?.add(1);
                          return deleteAnswer;
                        }
                      : null,
                  deleteTitle: 'Ort „$name“ löschen?',
                  deleteBody: 'Seine Gegenstände stehen danach ohne Ort da.',
                ),
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('öffnen'));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester, [String label = 'Speichern']) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('files something new under its name, without the rim, and '
      'closes', (tester) async {
    final saved = <(String, String)>[];
    await open(tester, saved: saved);
    expect(find.text('Neuer Ort'), findsOneWidget);
    expect(find.text('Löschen'), findsNothing);

    await tester.enterText(find.byType(TextField), '  Dachboden ');
    await save(tester);

    expect(saved.single.$1, 'Dachboden');
    expect(find.text('Neuer Ort'), findsNothing);
  });

  testWidgets('a name that is missing is said at the field and nothing is '
      'sent', (tester) async {
    final saved = <(String, String)>[];
    await open(tester, saved: saved);

    await tester.enterText(find.byType(TextField), '   ');
    await save(tester);

    expect(find.text('Der Name fehlt.'), findsOneWidget);
    expect(saved, isEmpty);

    await tester.enterText(find.byType(TextField), 'D');
    await tester.pump();
    expect(find.text('Der Name fehlt.'), findsNothing);
  });

  testWidgets('takes no more than a hundred letters', (tester) async {
    final saved = <(String, String)>[];
    await open(tester, saved: saved);

    await tester.enterText(find.byType(TextField), 'x' * 130);
    await save(tester);

    expect(saved.single.$1, 'x' * 100);
  });

  testWidgets('the name it has closes the sheet without sending', (
    tester,
  ) async {
    final saved = <(String, String)>[];
    await open(tester, name: 'Keller', saved: saved);
    expect(find.text('Ort ändern'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Keller ');
    await save(tester);

    expect(saved, isEmpty);
    expect(find.text('Ort ändern'), findsNothing);
  });

  testWidgets('a name that is taken is said at the field; the sheet stays '
      'with what was entered until it is changed', (tester) async {
    await open(tester, answers: const [InventoryFailure.nameTaken]);

    await tester.enterText(find.byType(TextField), 'garage');
    await save(tester);

    expect(find.text('Diesen Namen gibt es hier schon.'), findsOneWidget);
    expect(find.text('Neuer Ort'), findsOneWidget);
    expect(find.text('garage'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'garage 2');
    await tester.pump();
    expect(find.text('Diesen Namen gibt es hier schon.'), findsNothing);
  });

  testWidgets('any other refusal stands under the field and keeps what was '
      'entered', (tester) async {
    await open(tester, answers: const [InventoryFailure.offline]);

    await tester.enterText(find.byType(TextField), 'Dachboden');
    await save(tester);

    expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
    expect(find.text('Neuer Ort'), findsOneWidget);
    expect(find.text('Dachboden'), findsOneWidget);
  });

  testWidgets('the same name sent again carries the same key, another '
      'name a new one', (tester) async {
    final saved = <(String, String)>[];
    await open(
      tester,
      saved: saved,
      answers: const [
        InventoryFailure.unanswered,
        InventoryFailure.unanswered,
        null,
      ],
    );

    await tester.enterText(find.byType(TextField), 'Dachboden');
    await save(tester);
    expect(find.textContaining('Es kam keine Antwort.'), findsOneWidget);
    await save(tester);
    await tester.enterText(find.byType(TextField), 'Speicher');
    await save(tester);

    expect(
      [for (final (name, _) in saved) name],
      ['Dachboden', 'Dachboden', 'Speicher'],
    );
    expect(saved[0].$2, isNotEmpty);
    expect(saved[1].$2, saved[0].$2);
    expect(saved[2].$2, isNot(saved[0].$2));
    expect(find.text('Neuer Ort'), findsNothing);
  });

  testWidgets('while it sends, nothing can be entered or sent a second '
      'time', (tester) async {
    final saved = <(String, String)>[];
    final answer = Completer<InventoryFailure?>();
    await open(
      tester,
      saved: saved,
      save: () => answer.future,
      canDelete: true,
      name: 'Keller',
    );

    await tester.enterText(find.byType(TextField), 'Kellerraum');
    await tester.tap(find.text('Speichern'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Speichern'), findsNothing);
    await tester.tap(find.text('Löschen'), warnIfMissed: false);
    await tester.pump();
    expect(find.text('Ort „Keller“ löschen?'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);

    answer.complete(null);
    await tester.pumpAndSettle();
    expect(saved, hasLength(1));
    expect(find.text('Ort ändern'), findsNothing);
  });

  testWidgets('asks before it deletes and says what follows; leaving the '
      'question sends nothing', (tester) async {
    final deleted = <int>[];
    await open(tester, name: 'Keller', canDelete: true, deleted: deleted);

    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    expect(find.text('Ort „Keller“ löschen?'), findsOneWidget);
    expect(
      find.text('Seine Gegenstände stehen danach ohne Ort da.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(deleted, isEmpty);
    expect(find.text('Ort ändern'), findsOneWidget);

    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen').last);
    await tester.pumpAndSettle();
    expect(deleted, hasLength(1));
    expect(find.text('Ort ändern'), findsNothing);
  });

  testWidgets('a deletion the server did not take stands in the sheet', (
    tester,
  ) async {
    await open(
      tester,
      name: 'Keller',
      canDelete: true,
      deleteAnswer: InventoryFailure.readOnly,
    );

    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen').last);
    await tester.pumpAndSettle();

    expect(find.text('Du darfst das Inventar nur lesen.'), findsOneWidget);
    expect(find.text('Ort ändern'), findsOneWidget);
  });

  testWidgets('asks before a built-in category gets a name of its own', (
    tester,
  ) async {
    final saved = <(String, String)>[];
    await open(tester, name: 'Sport', saved: saved, askBeforeRename: true);

    await tester.enterText(find.byType(TextField), 'Sport und Spiel');
    await save(tester);
    expect(find.text('Eingebaute Kategorie umbenennen?'), findsOneWidget);
    expect(find.textContaining('in jeder Sprache gleich'), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    expect(find.text('Sport und Spiel'), findsOneWidget);

    await save(tester);
    await save(tester, 'Umbenennen');
    expect(saved.single.$1, 'Sport und Spiel');
  });

  testWidgets('the name a built-in category has asks nothing and sends '
      'nothing', (tester) async {
    final saved = <(String, String)>[];
    await open(tester, name: 'Sport', saved: saved, askBeforeRename: true);

    await save(tester);

    expect(find.text('Eingebaute Kategorie umbenennen?'), findsNothing);
    expect(saved, isEmpty);
  });

  testWidgets('speaks English', (tester) async {
    await open(
      tester,
      answers: const [InventoryFailure.nameTaken, InventoryFailure.placeGone],
      locale: 'en',
    );

    await save(tester, 'Save');
    expect(find.text('Enter a name.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Garage');
    await save(tester, 'Save');
    expect(find.text('This name is already taken here.'), findsOneWidget);
    await save(tester, 'Save');
    expect(
      find.text(
        'This location no longer exists. The inventory is being read again.',
      ),
      findsOneWidget,
    );
  });
}
