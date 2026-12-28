import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_held.dart';
import 'package:yuvomi_mobile/core/look/clock.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/widgets/holiday_marks.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

/// What the page of the schedule lists.
void main() {
  setUpAll(initializeDateFormatting);

  // A Saturday.
  final today = DateTime.utc(2026, 11, 28);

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
  }) => {
    'user_id': user,
    'date_key': day,
    'source': source,
    '${source == 'pattern' ? 'pattern_day' : source}_id': ++next,
    'note': note,
    'is_free': type == null,
    'shift_type': type,
    'crosses_midnight': identical(type, night),
  };

  Map<String, dynamic> member(int id, String name) => {
    'id': id,
    'display_name': name,
    'avatar_color': '#FF2D55',
  };

  List<Map<String, dynamic>> household() => [
    member(1, 'Dev Admin'),
    member(4, 'Kind'),
    member(3, 'Nur Lesen'),
    entry(1, '2026-11-27', type: night),
    entry(1, '2026-11-29'),
    entry(1, '2026-11-30', type: early),
    entry(1, '2026-12-02', source: 'override', note: 'Urlaub'),
    entry(1, '2026-12-03', type: night),
    entry(1, '2026-11-29', type: onCall, source: 'extra', note: 'ab 8 Uhr'),
    entry(4, '2026-11-30', type: early, source: 'override', note: 'Praktikum'),
    entry(3, '2026-11-30'),
  ];

  Future<void> show(
    WidgetTester tester,
    List<Map<String, dynamic>> rows, {
    String locale = 'de',
    void Function(ShiftDay day)? onDay,
    VoidCallback? onAdd,
    void Function(ShiftDay day)? onOther,
    VoidCallback? onAddFor,
    HouseholdFormats formats = const HouseholdFormats(),
  }) async {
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
          home: FormatsScope(
            formats: formats,
            child: Scaffold(
              body: ScheduleList(
                held: ScheduleHeld(rows),
                today: today,
                userId: 1,
                onDay: onDay,
                onAdd: onAdd,
                onOther: onOther,
                onAddFor: onAddFor,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('the weeks begin with the household\'s first day', (
    tester,
  ) async {
    await show(
      tester,
      household(),
      formats: const HouseholdFormats(weekStart: 'sunday'),
    );
    // The own days begin tomorrow, a Sunday.
    expect(find.text('29. Nov. – 5. Dez.'), findsOneWidget);
    expect(find.text('23. Nov. – 29. Nov.'), findsNothing);

    await show(
      tester,
      household(),
      formats: const HouseholdFormats(weekStart: 'saturday'),
    );
    expect(find.text('28. Nov. – 4. Dez.'), findsOneWidget);
    expect(find.text('23. Nov. – 29. Nov.'), findsNothing);
  });

  testWidgets('lists the own days by week: shift with times, day off, '
      'exception with note, extra shift', (tester) async {
    await show(tester, household());

    // The week that is running and the next one.
    expect(find.text('23. Nov. – 29. Nov.'), findsOneWidget);
    expect(find.text('30. Nov. – 6. Dez.'), findsOneWidget);
    // Yesterday's night shift is gone.
    expect(find.textContaining('27. Nov.'), findsNothing);
    expect(find.text('Morgen · So., 29. Nov.'), findsOneWidget);
    // The free day of the pattern gives way to the extra shift.
    expect(find.text('Frei'), findsNothing);
    expect(find.text('Bereitschaft\nab 8 Uhr'), findsOneWidget);
    expect(find.text('Zusatzschicht'), findsOneWidget);
    expect(find.text('Frühschicht · 06:00 – 14:00'), findsOneWidget);
    expect(find.text('Frei\nUrlaub'), findsOneWidget);
    expect(find.text('Ausnahme'), findsOneWidget);
    expect(find.text('Nachtschicht · 22:00 – morgen 06:00'), findsOneWidget);
    // Nothing of the others.
    expect(find.textContaining('Praktikum'), findsNothing);
  });

  testWidgets('lists who has which shift on a day, without who is off', (
    tester,
  ) async {
    await show(tester, household());
    await tester.tap(find.text('Alle'));
    await tester.pump();

    expect(find.text('Mo., 30. Nov.'), findsOneWidget);
    expect(find.text('Dev Admin'), findsNWidgets(3));
    expect(find.text('Kind'), findsOneWidget);
    expect(find.text('Frühschicht · 06:00 – 14:00\nPraktikum'), findsOneWidget);
    expect(find.text('Nur Lesen'), findsNothing);
    expect(find.textContaining('Frei'), findsNothing);
  });

  group('the holidays of the household', () {
    Map<String, dynamic> holiday(
      String name,
      String from, {
      String? to,
      bool school = false,
    }) => {
      'type': school ? 'school' : 'public',
      'start_date': from,
      'end_date': to ?? from,
      'name': name,
      'color': school ? '#34C759' : '#FF3B30',
    };

    List<Map<String, dynamic>> withHolidays() => [
      ...household(),
      // As the server orders them: by first day.
      holiday('Herbstferien', '2026-11-29', to: '2026-12-02', school: true),
      holiday('Stadtfest', '2026-11-30'),
    ];

    Finder tileOf(String text) =>
        find.ancestor(of: find.text(text), matching: find.byType(ListTile));

    testWidgets('stand at the own days they fall on, once a day, the '
        'public holiday before the school holidays', (tester) async {
      final handle = tester.ensureSemantics();
      await show(tester, withHolidays());

      expect(find.text('Morgen · So., 29. Nov.'), findsOneWidget);
      // The 29th, the 30th and the 2nd of December; the 3rd is after them.
      expect(find.text('Herbstferien'), findsNWidgets(3));
      expect(find.text('Stadtfest'), findsOneWidget);
      final monday = tileOf('Stadtfest');
      expect(
        find.descendant(of: monday, matching: find.text('Mo., 30. Nov.')),
        findsOneWidget,
      );
      final school = find.descendant(
        of: monday,
        matching: find.text('Herbstferien'),
      );
      expect(school, findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Stadtfest')).dx,
        lessThan(tester.getTopLeft(school).dx),
      );
      // Under what the shift says.
      expect(
        tester.getTopLeft(find.text('Frühschicht · 06:00 – 14:00')).dy,
        lessThan(tester.getTopLeft(find.text('Stadtfest')).dy),
      );
      expect(
        find.descendant(
          of: tileOf('Nachtschicht · 22:00 – morgen 06:00'),
          matching: find.byType(HolidayMarks),
        ),
        findsNothing,
      );
      // A screen reader hears which kind it is.
      final spoken = tester.getSemantics(monday).label;
      expect(spoken, contains('Feiertag: Stadtfest'));
      expect(spoken, contains('Ferien: Herbstferien'));
      handle.dispose();
    });

    testWidgets('stand under the heading of the day where everybody is '
        'listed', (tester) async {
      await show(tester, withHolidays());
      await tester.tap(find.text('Alle'));
      await tester.pump();

      // Tomorrow and Monday have shifts; the 2nd of December is off.
      expect(find.text('Herbstferien'), findsNWidgets(2));
      expect(find.text('Stadtfest'), findsOneWidget);
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      expect(
        top(find.text('Mo., 30. Nov.')),
        lessThan(top(find.text('Stadtfest'))),
      );
      expect(
        top(find.text('Stadtfest')),
        lessThan(top(find.text('Frühschicht · 06:00 – 14:00'))),
      );
      // Not in the rows of the shifts.
      expect(
        find.descendant(
          of: find.byType(ListTile),
          matching: find.byType(HolidayMarks),
        ),
        findsNothing,
      );
    });

    testWidgets('leave the days as they were where the household shows '
        'none', (tester) async {
      await show(tester, household());

      expect(find.byType(HolidayMarks), findsNothing);
      await tester.tap(find.text('Alle'));
      await tester.pump();
      expect(find.byType(HolidayMarks), findsNothing);
    });

    testWidgets('are spoken in English', (tester) async {
      final handle = tester.ensureSemantics();
      await show(tester, withHolidays(), locale: 'en');

      final spoken = tester.getSemantics(tileOf('Stadtfest')).label;
      expect(spoken, contains('Public holiday: Stadtfest'));
      expect(spoken, contains('School holidays: Herbstferien'));
      handle.dispose();
    });
  });

  testWidgets('says the same in English', (tester) async {
    await show(tester, household(), locale: 'en');

    expect(find.text('Mine'), findsOneWidget);
    expect(find.text('Everyone'), findsOneWidget);
    expect(find.textContaining('Off'), findsOneWidget);
    expect(find.text('Extra shift'), findsOneWidget);
    expect(find.text('Exception'), findsOneWidget);
    expect(find.text('Nachtschicht · 22:00 – tomorrow 06:00'), findsOneWidget);
  });

  testWidgets('says that nothing is planned where the person has no day '
      'coming', (tester) async {
    await show(tester, [
      member(1, 'Dev Admin'),
      member(4, 'Kind'),
      entry(1, '2026-11-27', type: night),
      entry(4, '2026-11-30', type: early),
    ]);

    expect(find.text('Keine Schichten geplant'), findsOneWidget);
    await tester.tap(find.text('Alle'));
    await tester.pump();
    expect(find.text('Keine Schichten geplant'), findsNothing);
    expect(find.text('Kind'), findsOneWidget);
  });

  testWidgets('a shift says what its fields hold, under its note', (
    tester,
  ) async {
    const ward = {
      ...early,
      'id': 2,
      'fields': [
        {'id': 7, 'name': 'Station', 'position': 0},
        {'id': 8, 'name': 'Fahrzeug', 'position': 1},
      ],
    };
    await show(tester, [
      member(1, 'Dev Admin'),
      {
        ...entry(1, '2026-11-30', type: ward, note: 'Vertretung'),
        'shift_type_id': 2,
        'field_values': {'8': 'RTW 2', '7': '3B'},
      },
    ]);

    expect(
      find.text(
        'Frühschicht · 06:00 – 14:00\nVertretung\n'
        'Station: 3B\nFahrzeug: RTW 2',
      ),
      findsOneWidget,
    );
  });

  group('who may write the schedule', () {
    testWidgets('finds "Eintrag hinzufügen" under the own days, also where '
        'nothing is planned, and not among everybody', (tester) async {
      var asked = 0;
      await show(tester, household(), onAdd: () => asked++);

      await tester.tap(find.text('Eintrag hinzufügen'));
      expect(asked, 1);

      await tester.tap(find.text('Alle'));
      await tester.pump();
      expect(find.text('Eintrag hinzufügen'), findsNothing);

      await show(tester, [member(1, 'Dev Admin')], onAdd: () => asked++);
      await tester.tap(find.text('Meine'));
      await tester.pump();
      expect(find.text('Keine Schichten geplant'), findsOneWidget);
      await tester.tap(find.text('Eintrag hinzufügen'));
      expect(asked, 2);
    });

    testWidgets('taps an own day, an exception and an extra shift', (
      tester,
    ) async {
      final tapped = <ShiftDay>[];
      await show(tester, household(), onDay: tapped.add);

      await tester.tap(find.text('Frühschicht · 06:00 – 14:00'));
      await tester.tap(find.text('Frei\nUrlaub'));
      await tester.tap(find.text('Bereitschaft\nab 8 Uhr'));

      expect(
        [for (final day in tapped) '${day.day.day}. ${day.source.name}'],
        ['30. pattern', '2. override', '29. extra'],
      );
    });

    testWidgets('among everybody taps the own shifts only', (tester) async {
      final tapped = <ShiftDay>[];
      await show(tester, household(), onDay: tapped.add);
      await tester.tap(find.text('Alle'));
      await tester.pump();

      await tester.tap(find.text('Frühschicht · 06:00 – 14:00\nPraktikum'));
      expect(tapped, isEmpty);

      await tester.tap(find.text('Frühschicht · 06:00 – 14:00'));
      expect([for (final day in tapped) day.userId], [1]);
    });

    testWidgets('an admin taps the shifts of the others as well, and enters '
        'for somebody from everybody only', (tester) async {
      final own = <ShiftDay>[];
      final others = <ShiftDay>[];
      var forSomebody = 0;
      await show(
        tester,
        household(),
        onDay: own.add,
        onOther: others.add,
        onAddFor: () => forSomebody++,
      );
      expect(find.text('Für jemanden eintragen'), findsNothing);
      await tester.tap(find.text('Alle'));
      await tester.pump();

      await tester.tap(find.text('Frühschicht · 06:00 – 14:00\nPraktikum'));
      expect(own, isEmpty);
      expect(
        [for (final day in others) (day.userId, day.note)],
        [(4, 'Praktikum')],
      );
      await tester.tap(find.text('Für jemanden eintragen'));
      expect(forSomebody, 1);
    });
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
