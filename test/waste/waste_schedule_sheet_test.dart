import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/waste/waste_schedules.dart';
import 'package:yuvomi_mobile/core/waste/waste_writer.dart';
import 'package:yuvomi_mobile/features/waste/waste_schedule_sheet.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The sheet of one rhythm of a kind of waste.
void main() {
  setUpAll(initializeDateFormatting);

  // A Wednesday, the second of its month.
  final today = DateTime.utc(2026, 12, 9);
  // Every second Wednesday until the end of June.
  final weekly = WasteSchedule(
    id: 7,
    typeId: 3,
    kind: WasteRecurrence.weekly,
    anchor: DateTime.utc(2026, 12, 16),
    interval: 2,
    weekdays: const {3},
    validUntil: DateTime.utc(2027, 6, 30),
  );

  final saved = <(WasteScheduleDraft?, WasteScheduleDraft)>[];
  final keys = <String>[];
  var deleted = 0;
  WasteFailure? answer;
  WasteScheduleStep? closed;

  setUp(() {
    saved.clear();
    keys.clear();
    deleted = 0;
    answer = null;
    closed = null;
  });

  Future<void> open(
    WidgetTester tester, {
    WasteSchedule? schedule,
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(1080, 2600);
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
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                closed = await showModalBottomSheet<WasteScheduleStep>(
                  context: context,
                  isScrollControlled: true,
                  builder: (context) => WasteScheduleSheet(
                    typeName: 'Glas',
                    today: today,
                    schedule: schedule,
                    save: (before, draft, key) async {
                      saved.add((before, draft));
                      keys.add(key);
                      return answer;
                    },
                    delete: schedule == null
                        ? null
                        : () async {
                            deleted++;
                            return answer;
                          },
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  String sentence(WidgetTester tester) => tester
      .widget<Text>(find.byKey(const ValueKey('waste-rhythm-sentence')))
      .data!;

  Future<void> pickKind(WidgetTester tester, String name) async {
    await tester.tap(find.byType(DropdownButtonFormField<WasteRecurrence>));
    await tester.pumpAndSettle();
    await tester.tap(find.text(name).last);
    await tester.pumpAndSettle();
  }

  Future<void> pickDay(WidgetTester tester, String label, String day) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(day));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
  }

  testWidgets('a new rhythm is every week on the weekday of today, and '
      'is sent as that', (tester) async {
    await open(tester);

    expect(find.text('Neuer Rhythmus'), findsOneWidget);
    expect(find.text('Glas'), findsOneWidget);
    expect(sentence(tester), 'Wöchentlich: Mi');
    expect(find.text('Kein Ende'), findsOneWidget);
    expect(find.text('Löschen'), findsNothing);

    await save(tester);

    expect(saved.single.$1, isNull);
    expect(saved.single.$2.fields, {
      'recurrence_kind': 'weekly',
      'anchor_date': '2026-12-09',
      'interval': 1,
      'weekdays': ['WE'],
      'month_day': null,
      'valid_until': null,
      'active': true,
    });
    expect(closed, WasteScheduleStep.saved);
  });

  testWidgets('the distance counts up and down within what the way of '
      'repeating allows', (tester) async {
    await open(
      tester,
      schedule: WasteSchedule(
        id: 1,
        typeId: 3,
        kind: WasteRecurrence.weekly,
        anchor: today,
        interval: 51,
        weekdays: const {3},
      ),
    );
    IconButton button(String tooltip) => tester.widget<IconButton>(
      find.widgetWithIcon(
        IconButton,
        tooltip == 'Abstand erhöhen'
            ? Icons.add_circle_outline
            : Icons.remove_circle_outline,
      ),
    );

    await tester.tap(find.byTooltip('Abstand erhöhen'));
    await tester.pump();
    expect(sentence(tester), 'Alle 52 Wochen: Mi');
    expect(button('Abstand erhöhen').onPressed, isNull);

    await pickKind(tester, 'Monatlich am Tag');
    expect(sentence(tester), 'Alle 24 Monate am 9.');
    expect(button('Abstand erhöhen').onPressed, isNull);

    for (var i = 0; i < 23; i++) {
      await tester.tap(find.byTooltip('Abstand verringern'));
      await tester.pump();
    }
    expect(sentence(tester), 'Monatlich am 9.');
    expect(button('Abstand verringern').onPressed, isNull);
  });

  testWidgets('a weekly rhythm takes the weekdays chosen and needs '
      'one', (tester) async {
    await open(tester);

    await tester.tap(find.widgetWithText(FilterChip, 'Fr'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'Mo'));
    await tester.pump();
    expect(sentence(tester), 'Wöchentlich: Mo, Mi, Fr');

    for (final day in ['Mo', 'Mi', 'Fr']) {
      await tester.tap(find.widgetWithText(FilterChip, day));
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('waste-rhythm-sentence')), findsNothing);
    await save(tester);

    expect(find.text('Wähle mindestens einen Wochentag.'), findsOneWidget);
    expect(saved, isEmpty);
  });

  testWidgets('the weekday of a new rhythm follows the first collection '
      'until the person chooses days', (tester) async {
    await open(tester);

    // The 18th is a Friday.
    await pickDay(tester, 'Erste Abholung', '18');
    expect(sentence(tester), 'Wöchentlich: Fr');

    await tester.tap(find.widgetWithText(FilterChip, 'Di'));
    await tester.pump();
    await pickDay(tester, 'Erste Abholung', '21');
    expect(sentence(tester), 'Wöchentlich: Di, Fr');
  });

  testWidgets('a rhythm by day of the month takes the day of the first '
      'collection; on the last day "always on the last" is offered', (
    tester,
  ) async {
    await open(tester);
    await pickKind(tester, 'Monatlich am Tag');

    expect(sentence(tester), 'Monatlich am 9.');
    expect(find.text('An diesen Tagen'), findsNothing);
    expect(find.text('Immer am letzten Tag des Monats'), findsNothing);

    await pickDay(tester, 'Erste Abholung', '31');
    expect(sentence(tester), 'Monatlich am 31.');
    await tester.tap(find.text('Immer am letzten Tag des Monats'));
    await tester.pump();
    expect(sentence(tester), 'Monatlich am letzten Tag');
    await save(tester);

    expect(saved.single.$2.fields['month_day'], -1);
    expect(saved.single.$2.fields['anchor_date'], '2026-12-31');
    expect(saved.single.$2.fields['weekdays'], isNull);
  });

  testWidgets('a rhythm by weekday of the month takes weekday and place '
      'of the first collection; a fifth one is the last', (tester) async {
    await open(tester);
    await pickKind(tester, 'Monatlich am Wochentag');

    expect(sentence(tester), 'Monatlich am zweiten Mittwoch');

    // The fourth Wednesday of five.
    await pickDay(tester, 'Erste Abholung', '23');
    expect(sentence(tester), 'Monatlich am vierten Mittwoch');
    expect(find.textContaining('Immer am letzten'), findsNothing);

    await pickDay(tester, 'Erste Abholung', '30');
    expect(sentence(tester), 'Monatlich am letzten Mittwoch');
    expect(find.textContaining('Immer am letzten'), findsNothing);
    await save(tester);

    expect(saved.single.$2.fields['weekdays'], ['WE']);
    expect(saved.single.$2.fields['month_day'], -1);
  });

  testWidgets('where the fourth weekday is the last of its month, the '
      'person chooses which is meant', (tester) async {
    await open(
      tester,
      schedule: WasteSchedule(
        id: 2,
        typeId: 3,
        kind: WasteRecurrence.monthWeekday,
        anchor: DateTime.utc(2027, 2, 23),
        weekdays: const {2},
        monthDay: 4,
      ),
    );

    expect(sentence(tester), 'Monatlich am vierten Dienstag');
    await tester.tap(find.text('Immer am letzten Dienstag des Monats'));
    await tester.pump();
    expect(sentence(tester), 'Monatlich am letzten Dienstag');
    await save(tester);

    final (before, draft) = saved.single;
    expect(draft.changesOver(before!), {'month_day': -1});
  });

  testWidgets('a rhythm that exists opens with what it holds; pausing '
      'sends that alone', (tester) async {
    await open(tester, schedule: weekly);

    expect(find.text('Rhythmus bearbeiten'), findsOneWidget);
    expect(sentence(tester), 'Alle 2 Wochen: Mi');
    // The beginning, and the first of the next pickups.
    expect(find.textContaining('16. Dez. 2026'), findsWidgets);
    expect(find.textContaining('30. Juni 2027'), findsOneWidget);
    expect(
      find.text('Pausiert bringt der Rhythmus keine Abholungen.'),
      findsNothing,
    );

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(
      find.text('Pausiert bringt der Rhythmus keine Abholungen.'),
      findsOneWidget,
    );
    await save(tester);

    final (before, draft) = saved.single;
    expect(before!.changesOver(WasteScheduleDraft.of(weekly)), isEmpty);
    expect(draft.changesOver(before), {'active': false});
    expect(closed, WasteScheduleStep.saved);
  });

  testWidgets('the end is set and taken away, and may not be before the '
      'first collection', (tester) async {
    await open(tester, schedule: weekly);

    await tester.tap(find.byTooltip('Ende entfernen'));
    await tester.pump();
    expect(find.text('Kein Ende'), findsOneWidget);

    await pickDay(tester, 'Endet am', '28');
    expect(find.textContaining('28. Dez. 2026'), findsOneWidget);
    await save(tester);
    expect(saved.single.$2.fields['valid_until'], '2026-12-28');

    await open(tester, schedule: weekly);
    await pickDay(tester, 'Endet am', '30');
    // July: after the end.
    await tester.tap(find.text('Erste Abholung'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 7; i++) {
      await tester.tap(find.byTooltip('Nächster Monat'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('7'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await save(tester);

    expect(
      find.text('Das Ende liegt vor der ersten Abholung.'),
      findsOneWidget,
    );
    expect(saved, hasLength(1));
  });

  testWidgets('a rhythm of the web app that starts and ends far from '
      'today opens its calendars all the same', (tester) async {
    await open(
      tester,
      schedule: WasteSchedule(
        id: 9,
        typeId: 3,
        kind: WasteRecurrence.monthDay,
        anchor: DateTime.utc(2030, 5, 15),
        monthDay: 15,
        validUntil: DateTime.utc(2045, 5, 15),
      ),
    );

    await tester.tap(find.text('Erste Abholung'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Abbrechen').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Endet am'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('OK'), findsOneWidget);
  });

  testWidgets('the same rhythm goes again under the same key, another '
      'one under a new key; a refusal stands in the sheet', (tester) async {
    answer = WasteFailure.unanswered;
    await open(tester);

    await save(tester);
    expect(find.textContaining('Es kam keine Antwort.'), findsOneWidget);
    expect(find.text('Neuer Rhythmus'), findsOneWidget);
    await save(tester);
    await tester.tap(find.byTooltip('Abstand erhöhen'));
    await tester.pump();
    answer = null;
    await save(tester);

    expect(keys[1], keys[0]);
    expect(keys[2], isNot(keys[0]));
    expect(closed, WasteScheduleStep.saved);
  });

  testWidgets('deleting asks first and says what goes with it', (tester) async {
    await open(tester, schedule: weekly);

    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    expect(find.text('Diesen Rhythmus löschen?'), findsOneWidget);
    expect(
      find.text(
        'Verschobene und übersprungene Abholungen dieses Rhythmus gehen '
        'mit verloren.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Abbrechen').last);
    await tester.pumpAndSettle();
    expect(deleted, 0);

    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen').last);
    await tester.pumpAndSettle();

    expect(deleted, 1);
    expect(closed, WasteScheduleStep.deleted);
  });

  testWidgets('speaks English', (tester) async {
    await open(tester, schedule: weekly, locale: 'en');

    expect(find.text('Edit schedule'), findsOneWidget);
    expect(sentence(tester), 'Every 2 weeks: Wed');
    expect(find.text('First collection'), findsOneWidget);
    expect(find.text('Ends on'), findsOneWidget);

    await tester.tap(find.byType(DropdownButtonFormField<WasteRecurrence>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monthly on a weekday').last);
    await tester.pumpAndSettle();
    expect(sentence(tester), 'Every 2 months on the third Wednesday');
  });
}
