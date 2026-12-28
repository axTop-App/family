import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_providers.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_compare.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/time/clock.dart';
import 'package:yuvomi_mobile/features/calendar/calendar_time_grid.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_compare_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_jobs.dart';
import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';

/// Wednesday, 23 December 2026, at noon.
class _Noon extends ClockNotifier {
  @override
  DateTime build() => DateTime(2026, 12, 23, 12);
}

const _early = {
  'name': 'Frühschicht',
  'short_code': 'F',
  'start_time': '06:00',
  'end_time': '14:00',
  'color': '#D97706',
};
const _night = {
  'name': 'Nachtschicht',
  'short_code': 'N',
  'start_time': '22:00',
  'end_time': '06:00',
  'color': '#3B82F6',
};
const _leave = {
  'name': 'Urlaub',
  'short_code': 'U',
  'start_time': null,
  'end_time': null,
  'color': '#16A34A',
};

var _next = 0;
Map<String, dynamic> _entry(
  int user,
  String day, {
  Map<String, dynamic>? type,
  String source = 'pattern',
  String? note,
}) => {
  'user_id': user,
  'date_key': day,
  'source': source,
  '${source == 'pattern' ? 'pattern_day' : source}_id': ++_next,
  'note': note,
  'is_free': type == null,
  'shift_type': type,
  'crosses_midnight': identical(type, _night),
};

/// The household and the week measured at the throwaway server on
/// 19.12.2026.
List<Map<String, dynamic>> _measured() => [
  {'id': 1, 'display_name': 'Ada', 'avatar_color': '#FF9500'},
  {'id': 2, 'display_name': 'Ben', 'avatar_color': '#FF3B30'},
  {'id': 6, 'display_name': 'Clara', 'avatar_color': '#0A84FF'},
  _entry(1, '2026-12-20'),
  _entry(1, '2026-12-21', type: _early),
  _entry(1, '2026-12-22', type: _early),
  _entry(1, '2026-12-23', type: _night),
  _entry(1, '2026-12-24'),
  _entry(1, '2026-12-25', type: _early),
  _entry(1, '2026-12-26', type: _early),
  _entry(1, '2026-12-27', type: _night),
  _entry(1, '2026-12-23', type: _early, source: 'extra'),
  _entry(
    2,
    '2026-12-24',
    type: _night,
    source: 'override',
    note: 'Tausch mit Ada',
  ),
  _entry(2, '2026-12-22', type: _early, source: 'extra'),
  _entry(6, '2026-12-23', type: _leave, source: 'override'),
  _entry(6, '2026-12-24', type: _leave, source: 'override'),
  _entry(6, '2026-12-25', type: _leave, source: 'override'),
  {
    'type': 'public',
    'name': '1. Weihnachtstag',
    'start_date': '2026-12-25',
    'end_date': '2026-12-25',
    'color': null,
  },
];

void main() {
  setUpAll(initializeDateFormatting);

  late FakeServer server;
  late AppDatabase db;

  setUp(() {
    server = FakeServer()..userId = 2;
    db = AppDatabase(NativeDatabase.memory());
  });

  Future<void> show(
    WidgetTester tester, {
    List<Map<String, dynamic>>? rows,
    double width = 1000,
    double height = 1600,
    CompareChoice? kept,
  }) async {
    tester.view
      ..physicalSize = Size(width, height)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (kept != null) {
      await tester.runAsync(
        () => db.writeMeta(scheduleCompareKey, kept.encode()),
      );
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(
            MemorySessionStore(
              Session(
                server: Uri.parse('https://yuvomi.test'),
                credential: server.credential,
                account: Account(
                  user: const SessionUser(
                    id: 2,
                    username: 'ben',
                    displayName: 'Ben',
                    avatarColor: '#FF3B30',
                  ),
                  modules: const {'schedule': 'read'},
                ),
              ),
            ),
          ),
          databaseProvider.overrideWithValue(db),
          httpClientFactoryProvider.overrideWithValue(() => server.client),
          reminderNotifierProvider.overrideWithValue(FakeNotifier()),
          backgroundJobsProvider.overrideWithValue(FakeJobs()),
          clockProvider.overrideWith(_Noon.new),
          householdZoneProvider.overrideWith((ref) => Stream.value(null)),
          areaRowsProvider(scheduleArea)
              .overrideWith((ref) => Stream.value(rows ?? _measured())),
        ],
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ScheduleCompareScreen(),
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      await db.close();
    });
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pumpAndSettle();
  }

  String label(WidgetTester tester, String key) =>
      tester.getSemantics(find.byKey(ValueKey(key))).label;

  testWidgets('the own person until somebody chooses: one lane, no heads', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('Personen vergleichen'), findsOne);
    expect(find.byTooltip('Personen vergleichen (1)'), findsOne);
    // The week of the household, from Monday.
    expect(find.text('21. Dez. – 27. Dez.'), findsOne);
    expect(find.byKey(const ValueKey('compare today')), findsNothing);
    expect(
      label(tester, 'compare entry 2 2026-12-24 0'),
      'Nachtschicht, Ben, 22:00 – morgen 06:00 · Tausch mit Ada',
    );
    expect(
      label(tester, 'compare entry 2 2026-12-25 0'),
      'Nachtschicht, Ben, …geht bis 06:00 · Tausch mit Ada',
    );
    // Nobody else's shifts.
    expect(
      find.byKey(const ValueKey('compare entry 1 2026-12-23 0')),
      findsNothing,
    );
    expect(find.text('Urlaub'), findsNothing);
    // The holiday stands above its day.
    expect(find.text('1. Weihnachtstag'), findsOne);
  });

  testWidgets('chosen people stand in the order of the household, a night '
      'goes on the next morning and takes the day off', (tester) async {
    await show(tester, kept: const CompareChoice(people: {6, 1, 2}));
    expect(find.byTooltip('Personen vergleichen (3)'), findsOne);
    // Ada before Ben before Clara, on every day.
    final ada = tester
        .getTopLeft(find.byKey(const ValueKey('compare entry 1 2026-12-22 0')))
        .dx;
    final ben = tester
        .getTopLeft(find.byKey(const ValueKey('compare entry 2 2026-12-22 0')))
        .dx;
    expect(ada, lessThan(ben));
    final clara = tester
        .getTopLeft(find.byKey(const ValueKey('compare entry 6 2026-12-23 0')))
        .dx;
    final ada23 = tester
        .getTopLeft(find.byKey(const ValueKey('compare entry 1 2026-12-23 0')))
        .dx;
    expect(ada23, lessThan(clara));
    expect(label(tester, 'compare entry 6 2026-12-23 0'), 'Urlaub, Clara');
    // The extra early shift and the night of Ada on the 23rd.
    expect(
      label(tester, 'compare entry 1 2026-12-23 0'),
      startsWith('Frühschicht, Ada'),
    );
    expect(
      label(tester, 'compare entry 1 2026-12-23 1'),
      startsWith('Nachtschicht, Ada'),
    );
    // On the 24th the rest of her night, no day off.
    expect(
      label(tester, 'compare entry 1 2026-12-24 0'),
      'Nachtschicht, Ada, …geht bis 06:00',
    );
    expect(
      find.byKey(const ValueKey('compare entry 1 2026-12-24 1')),
      findsNothing,
    );
    // Her day off on the 24th gave way; the 20th is in the week before.
    expect(find.bySemanticsLabel('Freier Tag, Ada'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('compare prev')));
    await tester.pumpAndSettle();
    expect(find.text('14. Dez. – 20. Dez.'), findsOne);
    expect(find.bySemanticsLabel('Freier Tag, Ada'), findsOne);
  });

  testWidgets('choosing in the sheet is kept; nobody chosen says so', (
    tester,
  ) async {
    await show(tester);
    await tester.tap(find.byKey(const ValueKey('compare people')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('compare person 6')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Personen vergleichen (2)'), findsOne);
    final kept = await tester.runAsync(() => db.readMeta(scheduleCompareKey));
    expect(CompareChoice.decode(kept).people, {2, 6});
    await tester.tap(find.byKey(const ValueKey('compare person 6')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('compare person 2')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Personen zum Vergleichen auswählen'), findsOne);
    expect(find.byTooltip('Personen vergleichen'), findsOne);
  });

  testWidgets('a block opens the shift details, only to read', (tester) async {
    await show(tester);
    await tester.tap(
      find.byKey(const ValueKey('compare entry 2 2026-12-24 0')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Schichtdetails'), findsOne);
    expect(find.text('Morgen · Do., 24. Dez.'), findsOne);
    expect(
      find.text('Nachtschicht · 22:00 – morgen 06:00\nTausch mit Ada'),
      findsOne,
    );
    expect(find.text('Ausnahme'), findsOne);
  });

  testWidgets('a day head opens the day; paging stops where the device '
      'holds nothing; "Heute" comes back', (tester) async {
    await show(tester);
    await tester.tap(find.byKey(const ValueKey('compare day 2026-12-25')));
    await tester.pumpAndSettle();
    expect(find.text('Fr., 25. Dez.'), findsOne);
    expect(find.byTooltip('Nächster Tag'), findsOne);
    final kept = await tester.runAsync(() => db.readMeta(scheduleCompareKey));
    expect(CompareChoice.decode(kept).byDay, isTrue);
    await tester.tap(find.byKey(const ValueKey('compare today')));
    await tester.pumpAndSettle();
    expect(find.text('Mi., 23. Dez.'), findsOne);
    // Back to the week, then to its edge.
    await tester.tap(find.text('Woche'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 20; i++) {
      final next = tester.widget<IconButton>(
        find.byKey(const ValueKey('compare next')),
      );
      if (next.onPressed == null) break;
      await tester.tap(find.byKey(const ValueKey('compare next')));
      await tester.pumpAndSettle();
    }
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('compare next')))
          .onPressed,
      isNull,
    );
    expect(find.byKey(const ValueKey('compare today')), findsOne);
  });

  testWidgets('a phone shows three days from the one chosen; each span '
      'opens on its own hours', (tester) async {
    await show(tester, width: 400, height: 800);
    expect(find.text('23. Dez. – 25. Dez.'), findsOne);
    expect(find.byKey(const ValueKey('compare day 2026-12-26')), findsNothing);
    double hours() => tester
        .widget<SingleChildScrollView>(
          find.byKey(const ValueKey('compare hours')),
        )
        .controller!
        .offset;
    const hour = CalendarTimeGrid.hourHeight;
    // Today is shown: an hour before noon.
    expect(hours(), 11 * hour - 12);
    await tester.tap(find.byKey(const ValueKey('compare next')));
    await tester.pumpAndSettle();
    expect(find.text('26. Dez. – 28. Dez.'), findsOne);
    // Nothing of Ben there and today not shown: at seven.
    expect(hours(), 7 * hour - 12);
  });

  testWidgets('a narrow lane shows the short code', (tester) async {
    await show(
      tester,
      width: 400,
      kept: const CompareChoice(people: {1, 2, 6}),
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('compare entry 6 2026-12-23 0')),
        matching: find.text('U'),
      ),
      findsOne,
    );
    expect(label(tester, 'compare entry 6 2026-12-23 0'), 'Urlaub, Clara');
  });

  testWidgets('without any entry the empty schedule says so', (tester) async {
    await show(
      tester,
      rows: [
        {'id': 2, 'display_name': 'Ben'},
      ],
    );
    expect(find.text('Keine Schichten geplant'), findsOne);
  });
}
