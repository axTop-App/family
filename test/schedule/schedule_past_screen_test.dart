import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_held.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/widgets/holiday_marks.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_past_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// What the page of the days gone by lists and offers.
void main() {
  setUpAll(initializeDateFormatting);

  // A Thursday.
  final today = DateTime.utc(2026, 12, 10);

  const early = {
    'name': 'Frühschicht',
    'short_code': 'F',
    'start_time': '06:00',
    'end_time': '14:00',
    'color': '#FF9500',
  };
  const night = {
    'name': 'Nachtschicht',
    'short_code': null,
    'start_time': '22:00',
    'end_time': '06:00',
    'color': '#0A84FF',
  };
  const onCall = {
    'name': 'Bereitschaft',
    'short_code': 'B',
    'start_time': null,
    'end_time': null,
    'color': '#34C759',
  };

  var next = 0;
  Map<String, dynamic> entry(
    int user,
    String day, {
    Map<String, dynamic>? type,
    String source = 'pattern',
    String? note,
    Map<String, dynamic>? values,
  }) => {
    'user_id': user,
    'date_key': day,
    'source': source,
    '${source == 'pattern' ? 'pattern_day' : source}_id': ++next,
    'note': note,
    'is_free': type == null,
    'shift_type': type,
    'crosses_midnight': identical(type, night),
    'field_values': ?values,
  };

  List<Map<String, dynamic>> household() => [
    {'id': 1, 'display_name': 'Dev Admin', 'avatar_color': '#FF2D55'},
    {'id': 4, 'display_name': 'Kind', 'avatar_color': '#FF2D55'},
    entry(1, '2026-12-01', type: night),
    entry(1, '2026-12-07', type: early, source: 'override', note: 'getauscht'),
    entry(1, '2026-12-08'),
    entry(1, '2026-12-09', type: early),
    entry(1, '2026-12-09', type: onCall, source: 'extra', note: 'ab 18 Uhr'),
    entry(1, '2026-12-10', type: night, note: 'heute'),
    entry(1, '2026-12-11', type: early, note: 'morgen'),
    entry(4, '2026-12-09', type: night, note: 'Praktikum'),
  ];

  Future<void> show(
    WidgetTester tester,
    List<Map<String, dynamic>> rows, {
    String locale = 'de',
    void Function(ShiftDay day)? onDay,
    VoidCallback? onAdd,
    int userId = 1,
    String? person,
    Widget? choice,
  }) async {
    tester.view.physicalSize = const Size(800, 2600);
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
          body: SchedulePastPage(
            held: ScheduleHeld(rows),
            today: today,
            userId: userId,
            person: person,
            choice: choice,
            onDay: onDay,
            onAdd: onAdd,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// The top edge of the one widget that shows [text].
  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  testWidgets('lists the own days before today, the latest first, week by '
      'week: shift with times, day off, exception with note, extra shift', (
    tester,
  ) async {
    await show(tester, household());

    expect(
      find.textContaining('Deine Tage der letzten drei Monate'),
      findsOneWidget,
    );
    expect(find.text('Gestern · Mi., 9. Dez.'), findsNWidgets(2));
    expect(find.text('Frühschicht · 06:00 – 14:00'), findsOneWidget);
    expect(find.text('Bereitschaft\nab 18 Uhr'), findsOneWidget);
    expect(find.text('Zusatzschicht'), findsOneWidget);
    expect(find.text('Di., 8. Dez.'), findsOneWidget);
    expect(find.text('Frei'), findsOneWidget);
    expect(find.text('Frühschicht · 06:00 – 14:00\ngetauscht'), findsOneWidget);
    expect(find.text('Ausnahme'), findsOneWidget);
    expect(find.text('Nachtschicht · 22:00 – morgen 06:00'), findsOneWidget);

    // The week that is running stands above the one before.
    expect(find.text('7. Dez. – 13. Dez.'), findsOneWidget);
    expect(find.text('30. Nov. – 6. Dez.'), findsOneWidget);
    expect(
      top(tester, '7. Dez. – 13. Dez.'),
      lessThan(top(tester, '30. Nov. – 6. Dez.')),
    );
    // Within the day the extra shift comes after what the day has anyway.
    expect(
      top(tester, 'Frühschicht · 06:00 – 14:00'),
      lessThan(top(tester, 'Bereitschaft\nab 18 Uhr')),
    );
    expect(
      top(tester, 'Bereitschaft\nab 18 Uhr'),
      lessThan(top(tester, 'Di., 8. Dez.')),
    );
    expect(top(tester, 'Di., 8. Dez.'), lessThan(top(tester, 'Mo., 7. Dez.')));
    expect(top(tester, 'Mo., 7. Dez.'), lessThan(top(tester, 'Di., 1. Dez.')));

    // Nothing of today, of what is to come or of the others.
    expect(find.textContaining('heute'), findsNothing);
    expect(find.textContaining('morgen\n'), findsNothing);
    expect(find.textContaining('11. Dez.'), findsNothing);
    expect(find.textContaining('Praktikum'), findsNothing);
  });

  testWidgets('a day names the holidays that fell on it, once, the public '
      'holiday first; a day without one stays as it was', (tester) async {
    await show(tester, [
      ...household(),
      {
        'type': 'school',
        'start_date': '2026-12-08',
        'end_date': '2026-12-12',
        'name': 'Ferien',
        'color': '#34C759',
      },
      {
        'type': 'public',
        'start_date': '2026-12-09',
        'end_date': '2026-12-09',
        'name': 'Feiertag',
        'color': '#FF3B30',
      },
    ]);

    // Yesterday has a shift and an extra shift, the 8th a day off.
    expect(find.text('Gestern · Mi., 9. Dez.'), findsNWidgets(2));
    expect(find.text('Feiertag'), findsOneWidget);
    expect(find.text('Ferien'), findsNWidgets(2));
    final yesterday = find.ancestor(
      of: find.text('Feiertag'),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(
        of: yesterday,
        matching: find.text('Frühschicht · 06:00 – 14:00'),
      ),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.text('Feiertag')).dx,
      lessThan(
        tester
            .getTopLeft(
              find.descendant(of: yesterday, matching: find.text('Ferien')),
            )
            .dx,
      ),
    );
    expect(find.byType(HolidayMarks), findsNWidgets(2));
  });

  testWidgets('a shift says what its fields hold, under its note', (
    tester,
  ) async {
    await show(tester, [
      {
        ...entry(1, '2026-12-08', type: early, note: 'Vertretung'),
        'shift_type': {
          ...early,
          'id': 2,
          'fields': [
            {'id': 7, 'name': 'Station'},
          ],
        },
        'field_values': {'7': '4A'},
      },
    ]);

    expect(
      find.text('Frühschicht · 06:00 – 14:00\nVertretung\nStation: 4A'),
      findsOneWidget,
    );
  });

  testWidgets('says that there are no days gone by where none is loaded', (
    tester,
  ) async {
    await show(tester, [
      entry(1, '2026-12-10', type: night),
      entry(4, '2026-12-09', type: night),
    ]);

    expect(find.text('Keine früheren Tage geplant'), findsOneWidget);
    expect(find.textContaining('Dez.'), findsNothing);
  });

  testWidgets('says the same in English', (tester) async {
    await show(tester, household(), locale: 'en', onAdd: () {});

    expect(
      find.textContaining('Your days of the last three months'),
      findsOneWidget,
    );
    expect(find.text('Yesterday · Wed, Dec 9'), findsNWidgets(2));
    expect(find.text('Off'), findsOneWidget);
    expect(find.text('Add entry'), findsOneWidget);

    await show(tester, const [], locale: 'en');
    expect(find.text('No earlier days planned'), findsOneWidget);
  });

  group('who may write', () {
    testWidgets('finds "Eintrag hinzufügen", also where nothing is listed', (
      tester,
    ) async {
      var added = 0;
      await show(tester, const [], onAdd: () => added++);

      await tester.tap(find.text('Eintrag hinzufügen'));
      expect(added, 1);
    });

    testWidgets('taps a day, an exception and an extra shift', (tester) async {
      final tapped = <ShiftDay>[];
      await show(tester, household(), onDay: tapped.add, onAdd: () {});

      await tester.tap(find.text('Di., 8. Dez.'));
      await tester.tap(find.text('Mo., 7. Dez.'));
      await tester.tap(find.text('Bereitschaft\nab 18 Uhr'));

      expect(
        [for (final day in tapped) (day.day.day, day.source)],
        [
          (8, ShiftSource.pattern),
          (7, ShiftSource.override),
          (9, ShiftSource.extra),
        ],
      );
      expect(tapped.last.extraId, isNotNull);
    });
  });

  testWidgets('the days of another member, under the choice, with his '
      'name in the hint', (tester) async {
    final tapped = <ShiftDay>[];
    await show(
      tester,
      household(),
      userId: 4,
      person: 'Kind',
      choice: const Text('choice'),
      onDay: tapped.add,
    );

    expect(find.text('choice'), findsOneWidget);
    expect(
      find.textContaining('Die Tage von Kind in den letzten drei Monaten'),
      findsOneWidget,
    );
    expect(find.textContaining('Deine Tage'), findsNothing);
    expect(
      find.text('Nachtschicht · 22:00 – morgen 06:00\nPraktikum'),
      findsOneWidget,
    );
    expect(find.text('Frühschicht · 06:00 – 14:00'), findsNothing);
    expect(
      tester.getTopLeft(find.text('choice')).dy,
      lessThan(top(tester, 'Gestern · Mi., 9. Dez.')),
    );

    await tester.tap(
      find.text('Nachtschicht · 22:00 – morgen 06:00\nPraktikum'),
    );
    expect(tapped.single.userId, 4);
  });

  testWidgets('who may only read finds nothing to add and nothing to tap', (
    tester,
  ) async {
    await show(tester, household());

    expect(find.text('Eintrag hinzufügen'), findsNothing);
    for (final tile in tester.widgetList<ListTile>(find.byType(ListTile))) {
      expect(tile.onTap, isNull);
    }
  });
}
