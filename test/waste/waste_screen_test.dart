import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/waste/waste_held.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/waste/waste_writer.dart';
import 'package:yuvomi_mobile/features/waste/waste_pickup_sheets.dart';
import 'package:yuvomi_mobile/features/waste/waste_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

/// What the page of the waste module lists.
void main() {
  setUpAll(initializeDateFormatting);

  final today = DateTime.utc(2026, 11, 28);

  Map<String, dynamic> row(String day, int type, String name, {String? from}) =>
      {
        'key': '$type:$day',
        'date_key': day,
        'type_id': type,
        'type_name': name,
        'type_color': '#22C55E',
        'moved': from != null,
        'origins': [
          {'original_date': from, 'moved': from != null},
        ],
      };

  final calls = <String>[];
  final keys = <String>[];
  WasteFailure? answer;
  (PickupDraft, PickupDraft)? changed;
  String ymd(DateTime day) => day.toIso8601String().substring(0, 10);
  WasteActions actions() => WasteActions(
    move: (origin, to) async {
      calls.add(
        'move ${origin.scheduleId} ${ymd(origin.originalDay!)} '
        '${ymd(to)}',
      );
      return answer;
    },
    skip: (origin) async {
      calls.add('skip ${origin.scheduleId} ${ymd(origin.originalDay!)}');
      return answer;
    },
    reset: (schedule, day) async {
      calls.add('reset $schedule ${ymd(day)}');
      return answer;
    },
    addPickup: (draft, key) async {
      calls.add('add ${draft.typeId} ${ymd(draft.day)} ${draft.note}');
      keys.add(key);
      return answer;
    },
    loadPickup: (id) async {
      calls.add('load $id');
      return (
        pickup: PickupDraft(
          typeId: 2,
          day: DateTime.utc(2026, 12, 17),
          note: 'Weihnachtsbaum',
        ),
        failure: null,
      );
    },
    updatePickup: (id, before, draft) async {
      calls.add('update $id');
      changed = (before, draft);
      return answer;
    },
    deletePickup: (id) async {
      calls.add('delete $id');
      return answer;
    },
  );

  setUp(() {
    calls.clear();
    keys.clear();
    answer = null;
    changed = null;
  });

  Future<void> show(
    WidgetTester tester,
    List<Map<String, dynamic>> rows, {
    String locale = 'de',
    bool write = false,
  }) async {
    // Tall enough for every line of the list.
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // Nobody is signed in: the list itself needs no account.
          sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
        ],
        child: MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: WasteList(
              held: WasteHeld(rows),
              today: today,
              actions: write ? actions() : null,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('lists the next collection of every kind and all of them by '
      'day, without the days gone by', (tester) async {
    await show(tester, [
      row('2026-11-27', 3, 'Restmüll'),
      row('2026-11-29', 1, 'Gelbe Tonne'),
      row('2026-12-01', 2, 'Papier'),
      row('2026-12-16', 1, 'Gelbe Tonne', from: '2026-12-15'),
    ]);

    expect(find.text('Als Nächstes'), findsOneWidget);
    expect(find.text('Morgen'), findsOneWidget);
    expect(find.text('in 3 Tagen'), findsOneWidget);
    expect(find.text('Restmüll'), findsNothing);
    expect(find.text('Gelbe Tonne · verschoben vom 15.12.'), findsOneWidget);
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.text('Dezember 2026'), findsOneWidget);
  });

  testWidgets('says the same in English', (tester) async {
    await show(tester, [
      row('2026-11-28', 1, 'Gelbe Tonne'),
      row('2026-12-03', 2, 'Papier'),
    ], locale: 'en');

    expect(find.text('Up next'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('in 5 days'), findsOneWidget);
  });

  testWidgets('says that nothing is planned where no collection is '
      'coming', (tester) async {
    await show(tester, [row('2026-11-27', 3, 'Restmüll')]);

    expect(find.text('Keine Abholungen geplant'), findsOneWidget);
    expect(find.text('Als Nächstes'), findsNothing);
  });

  group('changing collections', () {
    Map<String, dynamic> setting(int type, String name) => {
      'type_id': type,
      'type_name': name,
      'enabled': false,
      'offset_days': 1,
      'delivery_time': '08:00',
    };
    Map<String, dynamic> from(
      String day,
      int type,
      String name,
      List<Map<String, dynamic>> origins,
    ) => {
      'key': '$type:$day',
      'date_key': day,
      'type_id': type,
      'type_name': name,
      'type_color': '#22C55E',
      'moved': origins.any((o) => o['moved'] == true),
      'origins': origins,
    };
    Map<String, dynamic> rhythm(int id, {String? movedFrom}) => {
      'kind': 'schedule',
      'schedule_id': id,
      'original_date': movedFrom,
      'moved': movedFrom != null,
    };
    final rows = [
      from('2026-12-01', 1, 'Papier', [rhythm(7)]),
      from('2026-12-09', 1, 'Papier', [rhythm(7, movedFrom: '2026-12-08')]),
      from('2026-12-17', 2, 'Grünschnitt', [
        {'kind': 'one_off', 'one_off_id': 4},
      ]),
      from('2026-12-20', 3, 'Restmüll', [
        {'kind': 'import', 'source_id': 1, 'source_name': 'AWB'},
      ]),
      from('2026-12-22', 1, 'Papier', [
        rhythm(7),
        {'kind': 'one_off', 'one_off_id': 5},
      ]),
      setting(1, 'Papier'),
      setting(2, 'Grünschnitt'),
    ];
    // The line among all collections: the next of a kind names its day as
    // well.
    Future<void> open(WidgetTester tester, String line) async {
      await tester.tap(find.text(line).last);
      await tester.pumpAndSettle();
    }

    testWidgets('a collection of a rhythm can be moved and skipped; '
        'skipping says so and offers to take it back', (tester) async {
      await show(tester, rows, write: true);
      await open(tester, 'Di., 1. Dez.');

      expect(find.text('Regelmäßige Abholung'), findsOneWidget);
      expect(find.text('Verschieben'), findsOneWidget);
      expect(find.textContaining('Zurück auf'), findsNothing);
      expect(find.text('Ändern'), findsNothing);

      await tester.tap(find.text('Überspringen'));
      await tester.pumpAndSettle();
      expect(calls, ['skip 7 2026-12-01']);
      expect(find.text('Abholung übersprungen.'), findsOneWidget);

      await tester.tap(find.text('Rückgängig'));
      await tester.pumpAndSettle();
      expect(calls.last, 'reset 7 2026-12-01');
    });

    testWidgets('moving asks for a day from today on and goes by the day '
        'of the rhythm', (tester) async {
      await show(tester, rows, write: true);
      await open(tester, 'Di., 1. Dez.');

      await tester.tap(find.text('Verschieben'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(calls, ['move 7 2026-12-01 2026-12-03']);
      expect(find.text('Abholung verschoben.'), findsOneWidget);
      expect(find.text('Rückgängig'), findsOneWidget);
    });

    testWidgets('one that was moved can be put back, and is moved again by '
        'its first day', (tester) async {
      await show(tester, rows, write: true);
      await open(tester, 'Mi., 9. Dez.');

      expect(find.text('Zurück auf den Di., 8. Dez.'), findsOneWidget);
      await tester.tap(find.text('Zurück auf den Di., 8. Dez.'));
      await tester.pumpAndSettle();
      expect(calls, ['reset 7 2026-12-08']);
      expect(find.text('Abholung zurückgesetzt.'), findsOneWidget);

      await open(tester, 'Mi., 9. Dez.');
      await tester.tap(find.text('Verschieben'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(calls.last, 'move 7 2026-12-08 2026-12-10');
    });

    testWidgets('one entered for a day can be changed and deleted; one '
        'from a calendar names it and offers nothing', (tester) async {
      await show(tester, rows, write: true);
      await open(tester, 'Do., 17. Dez.');
      expect(find.text('Einmalige Abholung'), findsOneWidget);
      expect(find.text('Verschieben'), findsNothing);
      await tester.tap(find.text('Löschen'));
      await tester.pumpAndSettle();
      expect(calls, ['delete 4']);
      expect(find.text('Abholung gelöscht.'), findsOneWidget);

      await open(tester, 'So., 20. Dez.');
      expect(
        find.text(
          'Aus dem eingelesenen Kalender „AWB“. Sie ändert sich, wenn der '
          'Kalender neu eingelesen wird.',
        ),
        findsOneWidget,
      );
      expect(find.text('Verschieben'), findsNothing);
      expect(find.text('Löschen'), findsNothing);
    });

    testWidgets('a rhythm and a single entry on one day each get their '
        'own steps', (tester) async {
      await show(tester, rows, write: true);
      await open(tester, 'Di., 22. Dez.');

      expect(find.text('Regelmäßige Abholung'), findsOneWidget);
      expect(find.text('Einmalige Abholung'), findsOneWidget);
      expect(find.text('Überspringen'), findsOneWidget);
      expect(find.text('Löschen'), findsOneWidget);
    });

    testWidgets('a refusal stands in the sheet', (tester) async {
      answer = WasteFailure.offline;
      await show(tester, rows, write: true);
      await open(tester, 'Di., 1. Dez.');

      await tester.tap(find.text('Überspringen'));
      await tester.pumpAndSettle();

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('Regelmäßige Abholung'), findsOneWidget);
    });

    testWidgets('a collection is entered for a kind, a day and with a '
        'note; the same one goes again under the same key', (tester) async {
      answer = WasteFailure.unanswered;
      await show(tester, rows, write: true);

      await tester.tap(find.text('Abholung hinzufügen'));
      await tester.pumpAndSettle();
      expect(find.text('Papier'), findsWidgets);
      await tester.tap(find.text('Papier').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grünschnitt').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Weihnachtsbaum');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Es kam keine Antwort.'), findsOneWidget);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      answer = null;
      await tester.enterText(find.byType(TextField), 'Baum');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(calls, [
        'add 2 2026-11-28 Weihnachtsbaum',
        'add 2 2026-11-28 Weihnachtsbaum',
        'add 2 2026-11-28 Baum',
      ]);
      expect(keys[1], keys[0]);
      expect(keys[2], isNot(keys[0]));
      expect(find.text('Abholung gespeichert.'), findsOneWidget);
    });

    testWidgets('a note that is too long is said and not sent', (tester) async {
      await show(tester, rows, write: true);
      await tester.tap(find.text('Abholung hinzufügen'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'n' * 501);
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(find.text('Der Text ist zu lang.'), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets('changing one reads its day and note first and sends what '
        'the sheet opened with', (tester) async {
      await show(tester, rows, write: true);
      await open(tester, 'Do., 17. Dez.');

      await tester.tap(find.text('Ändern'));
      await tester.pumpAndSettle();
      expect(calls, ['load 4']);
      expect(find.text('Abholung ändern'), findsOneWidget);
      expect(find.text('Grünschnitt'), findsWidgets);
      expect(find.widgetWithText(TextField, 'Weihnachtsbaum'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Baum');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(calls.last, 'update 4');
      expect(changed!.$1.note, 'Weihnachtsbaum');
      expect(changed!.$2.note, 'Baum');
      expect(changed!.$2.day, DateTime.utc(2026, 12, 17));
    });

    testWidgets('an account that may only read can open nothing and enter '
        'nothing; without a kind of waste nothing can be entered', (
      tester,
    ) async {
      await show(tester, rows);
      expect(find.text('Abholung hinzufügen'), findsNothing);
      await open(tester, 'Di., 1. Dez.');
      expect(find.text('Regelmäßige Abholung'), findsNothing);

      await show(tester, [rows.first], write: true);
      expect(find.text('Abholung hinzufügen'), findsNothing);
    });

    testWidgets('speaks English', (tester) async {
      await show(tester, rows, write: true, locale: 'en');
      expect(find.text('Add a collection'), findsOneWidget);
      await open(tester, 'Wed, Dec 9');
      expect(find.text('Regular collection'), findsOneWidget);
      expect(find.text('Move'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(find.text('Back to Tue, Dec 8'), findsOneWidget);
    });
  });
}
