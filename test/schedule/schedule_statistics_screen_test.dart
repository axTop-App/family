import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/reminders/area_reminder_settings.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_statistics.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_writer.dart';
import 'package:yuvomi_mobile/core/share/page_out.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_sheets.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_statistics_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// Takes what the page hands out of the app, and answers as it is told.
class _Out implements PageOut {
  /// Each text with its subject.
  final shared = <(String, String)>[];

  /// Each page with the name of its print job.
  final printed = <(String, String)>[];
  var outcome = OutOutcome.done;

  /// Holds the answer back until it is completed.
  Completer<void>? gate;

  Future<OutOutcome> _answer() async {
    await gate?.future;
    return outcome;
  }

  @override
  Future<OutOutcome> shareText(String text, {String subject = ''}) {
    shared.add((text, subject));
    return _answer();
  }

  @override
  Future<OutOutcome> printHtml(String html, {required String name}) {
    printed.add((html, name));
    return _answer();
  }
}

/// The page of the evaluation: which range it reads, what it shows of the
/// answer, what it says where nothing could be read, the sheet that sets
/// the weekly hours, and what it hands to the share menu and the print
/// dialog.
void main() {
  final today = DateTime.utc(2026, 12, 10);

  ShiftDay shift(
    int day, {
    int month = 12,
    String? name = 'Frühschicht',
    int type = 2,
    String? start = '06:00',
    String? end = '14:00',
    String color = '#EA580C',
  }) => ShiftDay(
    userId: 1,
    day: DateTime.utc(2026, month, day),
    source: ShiftSource.pattern,
    name: name,
    typeId: name == null ? null : type,
    start: name == null ? null : start,
    end: name == null ? null : end,
    color: color,
  );

  ShiftDay night(int day, {int month = 12}) => shift(
    day,
    month: month,
    name: 'Nachtschicht',
    type: 1,
    start: '22:00',
    end: '06:00',
  );

  ShiftDay standby(int day) =>
      shift(day, name: 'Bereitschaft', type: 3, start: null, end: null);

  /// What the server holds: the days the page gets for a range.
  late List<ShiftDay> days;

  /// The ranges the page asked for, as `2026-12-01..2026-12-31`.
  late List<String> asked;

  /// What the next readings answer instead of the days.
  late List<ScheduleFailure> failures;
  StatisticsSnapshot? kept;

  /// The days of the other members, and what was read of them last.
  late Map<int, List<ShiftDay>> daysOf;
  late Map<int, StatisticsSnapshot> keptOf;
  late List<Map<String, Object?>> saved;
  SettingFailure? refusal;
  late _Out out;

  String key(DateTime day) => day.toIso8601String().substring(0, 10);

  setUp(() {
    days = [];
    asked = [];
    failures = [];
    kept = null;
    daysOf = {};
    keptOf = {};
    saved = [];
    refusal = null;
    out = _Out();
  });

  Widget app(String locale, Widget home) => MaterialApp(
    locale: Locale(locale),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<StatisticsAnswer> read(
    DateTime from,
    DateTime to, [
    int? person,
  ]) async {
    asked.add('${key(from)}..${key(to)}${person == null ? '' : ' @$person'}');
    if (failures.isNotEmpty) {
      return (snapshot: null, failure: failures.removeAt(0));
    }
    final snapshot = StatisticsSnapshot(
      from: from,
      to: to,
      loadedAt: DateTime.utc(2026, 12, 10, 12),
      days: [
        for (final day in person == null ? days : daysOf[person] ?? [])
          if (!day.day.isBefore(from) && !day.day.isAfter(to)) day,
      ],
    );
    if (person == null) {
      kept = snapshot;
    } else {
      keptOf[person] = snapshot;
    }
    return (snapshot: snapshot, failure: null);
  }

  Future<void> open(
    WidgetTester tester, {
    OvertimeSetting setting = const OvertimeSetting(),
    String locale = 'de',
    bool settings = true,
    bool handsOut = true,
    Future<StatisticsAnswer> Function(DateTime, DateTime, int?)? reader,
    List<ScheduleMember> others = const [],
  }) async {
    tall(tester);
    await tester.pumpWidget(
      app(
        locale,
        ScheduleStatisticsPage(
          setting: setting,
          today: today,
          held: (person) async => person == null ? kept : keptOf[person],
          read: reader ?? read,
          onSave: settings
              ? ({int? weeklyHours, bool? enabled}) async {
                  saved.add({'weeklyHours': ?weeklyHours, 'enabled': ?enabled});
                  return refusal;
                }
              : null,
          out: handsOut ? out : null,
          name: 'Dev',
          me: const ScheduleMember(id: 1, name: 'Dev'),
          others: others,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Opens the choice that shows [from], the first of them unless [second],
  /// and takes [to].
  Future<void> choose(
    WidgetTester tester,
    String from,
    String to, {
    bool second = false,
  }) async {
    await tester.tap(second ? find.text(from).last : find.text(from).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(to).last);
    await tester.pumpAndSettle();
  }

  group('numbers', () {
    testWidgets('opens with the current month: shifts, days off and '
        'hours', (tester) async {
      days = [
        for (final day in [1, 2, 3, 4, 5, 8, 9, 10, 11]) shift(day),
        shift(12, name: null),
        shift(13, name: null),
        shift(30, month: 11),
      ];
      await open(tester);

      expect(asked, ['2026-12-01..2026-12-31']);
      expect(
        find.text('Di., 1. Dez. 2026 bis Do., 31. Dez. 2026'),
        findsOneWidget,
      );
      expect(find.text('9'), findsNWidgets(2));
      expect(find.text('Schichten · Freie Tage: 2'), findsOneWidget);
      expect(find.text('72 h'), findsNWidgets(2));
      expect(find.text('geplant'), findsOneWidget);
      expect(find.text('Frühschicht'), findsNWidgets(2));
      expect(find.text('Überstunden'), findsNothing);
    });

    testWidgets('a shift over midnight counts eight hours, half hours '
        'show with a comma', (tester) async {
      days = [night(1), shift(2, start: '08:00', end: '15:30')];
      await open(tester);

      expect(find.text('15,5 h'), findsOneWidget);
      expect(find.text('8 h'), findsOneWidget);
      expect(find.text('7,5 h'), findsOneWidget);
      expect(find.text('Schichten'), findsOneWidget);
    });

    testWidgets('a kind without times is counted and is not among the '
        'hours', (tester) async {
      days = [standby(1), standby(2), shift(3)];
      await open(tester);

      expect(find.text('Bereitschaft'), findsOneWidget);
      expect(find.text('Frühschicht'), findsNWidgets(2));
      expect(find.text('3'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('only kinds without times: the hours say so', (tester) async {
      days = [standby(1)];
      await open(tester);

      expect(
        find.text('Keine Schichtart in diesem Zeitraum hat Zeiten.'),
        findsOneWidget,
      );
      expect(find.text('0 h'), findsOneWidget);
    });

    testWidgets('the most frequent kind stands first', (tester) async {
      days = [night(1), shift(2), shift(3), standby(4), standby(5)];
      await open(tester);

      final early = tester.getTopLeft(find.text('Frühschicht').first).dy;
      final onCall = tester.getTopLeft(find.text('Bereitschaft')).dy;
      final late = tester.getTopLeft(find.text('Nachtschicht').first).dy;
      // Two and two: the name decides; one comes last.
      expect(onCall, lessThan(early));
      expect(early, lessThan(late));
    });

    testWidgets('a range without entries says so and shows no '
        'numbers', (tester) async {
      await open(tester);

      expect(
        find.text('Keine Schichteinträge im gewählten Zeitraum.'),
        findsOneWidget,
      );
      expect(
        find.text('Di., 1. Dez. 2026 bis Do., 31. Dez. 2026'),
        findsOneWidget,
      );
      expect(find.text('Schichtanzahl'), findsNothing);
      expect(find.text('0'), findsNothing);
    });

    testWidgets('a screen reader hears each number with what it '
        'counts', (tester) async {
      final handle = tester.ensureSemantics();
      days = [for (var day = 1; day <= 9; day++) shift(day)];
      await open(tester);

      expect(find.bySemanticsLabel('Schichtanzahl: 9, Schichten'), findsOne);
      expect(find.bySemanticsLabel('Stunden gesamt: 72 h, geplant'), findsOne);
      expect(find.bySemanticsLabel('Frühschicht: 9'), findsOne);
      expect(find.bySemanticsLabel('Frühschicht: 72 h'), findsOne);
      // The range and the headings stand for themselves.
      const period = 'Di., 1. Dez. 2026 bis Do., 31. Dez. 2026';
      expect(tester.getSemantics(find.text(period)).label, period);
      expect(
        find.bySemanticsLabel(
          'Schichtanzahl\nAnzahl der geplanten Schichten nach Schichtart.',
        ),
        findsOne,
      );
      expect(
        find.bySemanticsLabel(
          'Stunden je Schichtart\nGeplante Stunden nach Schichtart.',
        ),
        findsOne,
      );
      handle.dispose();
    });

    testWidgets('speaks English', (tester) async {
      days = [shift(1, start: '08:00', end: '15:30'), shift(2, name: null)];
      await open(tester, locale: 'en');

      expect(find.text('Statistics'), findsOneWidget);
      expect(find.text('Current month'), findsOneWidget);
      expect(find.text('Shifts · Days off: 1'), findsOneWidget);
      expect(find.text('7.5 h'), findsNWidgets(2));
      expect(find.text('Hours by shift type'), findsOneWidget);
    });
  });

  group('overtime', () {
    testWidgets('six days of eight hours are eight hours over '
        'forty', (tester) async {
      days = [for (var day = 1; day <= 6; day++) shift(day)];
      await open(tester);

      expect(find.text('Überstunden'), findsOneWidget);
      expect(find.text('+8 h'), findsOneWidget);
      expect(
        find.text(
          'Über 40 Std. in 7 aufeinanderfolgenden Tagen dieses Zeitraums',
        ),
        findsOneWidget,
      );
    });

    testWidgets('an own number of weekly hours is what counts', (tester) async {
      days = [for (var day = 1; day <= 5; day++) shift(day)];
      await open(tester, setting: const OvertimeSetting(weeklyHours: 30));

      expect(find.text('+10 h'), findsOneWidget);
      expect(
        find.text(
          'Über 30 Std. in 7 aufeinanderfolgenden Tagen dieses Zeitraums',
        ),
        findsOneWidget,
      );
    });

    testWidgets('switched off, nothing is said about it', (tester) async {
      days = [for (var day = 1; day <= 7; day++) shift(day)];
      await open(tester, setting: const OvertimeSetting(enabled: false));

      expect(find.text('Überstunden'), findsNothing);
      expect(find.textContaining('+'), findsNothing);
    });
  });

  group('range', () {
    testWidgets('full months read from the first of the one to the last of '
        'the other', (tester) async {
      await open(tester);
      await choose(tester, 'Aktueller Monat', 'Volle Monate');
      expect(asked.last, '2026-12-01..2026-12-31');

      await choose(tester, 'Dezember 2026', 'Oktober 2026');
      expect(asked.last, '2026-10-01..2026-12-31');
      await tester.tap(find.text('Dezember 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('November 2026').last);
      await tester.pumpAndSettle();
      expect(asked.last, '2026-10-01..2026-11-30');
      expect(
        find.text('Do., 1. Okt. 2026 bis Mo., 30. Nov. 2026'),
        findsOneWidget,
      );
    });

    testWidgets('a month to before the month from is said and not '
        'read', (tester) async {
      await open(tester);
      await choose(tester, 'Aktueller Monat', 'Volle Monate');
      final before = asked.length;
      await choose(tester, 'Dezember 2026', 'Oktober 2026', second: true);

      expect(find.text('Bitte wähle einen gültigen Zeitraum.'), findsOneWidget);
      expect(asked, hasLength(before));
      expect(find.text('Schichtanzahl'), findsNothing);
    });

    testWidgets('more than 731 days are said and not read', (tester) async {
      await open(tester);
      await choose(tester, 'Aktueller Monat', 'Volle Monate');
      await choose(tester, 'Dezember 2026', 'Dezember 2024');
      final before = asked.length;
      await tester.tap(find.text('Dezember 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Januar 2027').last);
      await tester.pumpAndSettle();

      expect(
        find.text('Der Zeitraum darf höchstens 731 Tage lang sein.'),
        findsOneWidget,
      );
      expect(asked, hasLength(before));
    });

    testWidgets('an own range starts with the current month and reads the '
        'days chosen', (tester) async {
      await open(tester);
      await choose(tester, 'Aktueller Monat', 'Eigener Zeitraum');
      expect(asked.last, '2026-12-01..2026-12-31');
      expect(find.text('Di., 1. Dez. 2026'), findsOneWidget);
      expect(find.text('Do., 31. Dez. 2026'), findsOneWidget);

      await tester.tap(find.text('Bis'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('18'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(asked.last, '2026-12-01..2026-12-18');

      await tester.tap(find.text('Von'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('20'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Bitte wähle einen gültigen Zeitraum.'), findsOneWidget);
      expect(asked.last, '2026-12-01..2026-12-18');
    });

    testWidgets('an answer overtaken by a later choice is '
        'dropped', (tester) async {
      final slow = Completer<StatisticsAnswer>();
      var calls = 0;
      days = [shift(1), shift(2)];
      await open(
        tester,
        reader: (from, to, _) {
          calls++;
          if (calls == 2) return slow.future;
          return read(from, to);
        },
      );
      await tester.tap(find.text('Aktueller Monat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Volle Monate').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // The second reading hangs; a third choice answers first.
      await tester.tap(find.text('Dezember 2026').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('November 2026').last);
      await tester.pumpAndSettle();
      expect(asked.last, '2026-11-01..2026-12-31');

      slow.complete((
        snapshot: StatisticsSnapshot(
          from: DateTime.utc(2020),
          to: DateTime.utc(2020, 1, 31),
          loadedAt: today,
          days: const [],
        ),
        failure: null,
      ));
      await tester.pumpAndSettle();
      expect(
        find.text('So., 1. Nov. 2026 bis Do., 31. Dez. 2026'),
        findsOneWidget,
      );
      expect(find.textContaining('2020'), findsNothing);
    });
  });

  group('failures', () {
    testWidgets('without a connection the page says so and shows what was '
        'read last, with its own range', (tester) async {
      kept = StatisticsSnapshot(
        from: DateTime.utc(2026, 11),
        to: DateTime.utc(2026, 11, 30),
        loadedAt: DateTime.utc(2026, 12, 1, 8),
        days: [shift(2, month: 11), shift(3, month: 11)],
      );
      failures = [ScheduleFailure.offline];
      await open(tester);

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('Erneut versuchen'), findsOneWidget);
      expect(find.text('Zuletzt geladene Auswertung'), findsOneWidget);
      expect(
        find.text('So., 1. Nov. 2026 bis Mo., 30. Nov. 2026'),
        findsOneWidget,
      );
      expect(find.text('16 h'), findsNWidgets(2));
    });

    testWidgets('never read and no connection: only the reason, no '
        'numbers', (tester) async {
      failures = [ScheduleFailure.offline];
      await open(tester);

      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('Erneut versuchen'), findsOneWidget);
      expect(find.text('Zuletzt geladene Auswertung'), findsNothing);
      expect(find.text('Schichtanzahl'), findsNothing);
      expect(find.textContaining('0'), findsNothing);
    });

    testWidgets('trying again reads the chosen range, and the hint is '
        'gone', (tester) async {
      days = [shift(1)];
      failures = [ScheduleFailure.temporary];
      await open(tester);
      expect(find.text('Erneut versuchen'), findsOneWidget);

      await tester.tap(find.text('Erneut versuchen'));
      await tester.pumpAndSettle();

      expect(asked, ['2026-12-01..2026-12-31', '2026-12-01..2026-12-31']);
      expect(find.text('Erneut versuchen'), findsNothing);
      expect(find.text('8 h'), findsNWidgets(2));
    });

    testWidgets('a failure after a reading keeps that reading on the '
        'page', (tester) async {
      days = [shift(1)];
      await open(tester);
      failures = [ScheduleFailure.unanswered];
      await choose(tester, 'Aktueller Monat', 'Volle Monate');

      expect(find.text('Erneut versuchen'), findsOneWidget);
      expect(find.text('Zuletzt geladene Auswertung'), findsOneWidget);
      expect(
        find.text('Di., 1. Dez. 2026 bis Do., 31. Dez. 2026'),
        findsOneWidget,
      );
    });

    testWidgets('no access any more: the reason, and nothing of what was '
        'read before', (tester) async {
      days = [shift(1)];
      await open(tester);
      expect(find.text('Schichtanzahl'), findsNWidgets(2));
      failures = [ScheduleFailure.noAccess];
      await choose(tester, 'Aktueller Monat', 'Volle Monate');

      expect(find.textContaining('keinen Zugriff'), findsOneWidget);
      expect(find.text('Zuletzt geladene Auswertung'), findsNothing);
      expect(find.text('Schichtanzahl'), findsNothing);
    });

    testWidgets('says each reason in its own words', (tester) async {
      for (final (failure, text) in [
        (ScheduleFailure.noAccess, 'Du hast keinen Zugriff'),
        (ScheduleFailure.temporary, 'Der Server kann gerade nicht.'),
        (ScheduleFailure.unanswered, 'Der Server hat nicht geantwortet.'),
        (ScheduleFailure.invalid, 'Die Auswertung ließ sich nicht lesen.'),
        (ScheduleFailure.refused, 'Die Auswertung ließ sich nicht lesen.'),
      ]) {
        failures = [failure];
        await open(tester);
        expect(find.textContaining(text), findsOneWidget, reason: '$failure');
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('sharing and printing', () {
    final share = find.byTooltip('Teilen');
    final print = find.byTooltip('Drucken');

    List<ShiftDay> nine() => [
      for (final day in [1, 2, 3, 4, 5, 8, 9, 10, 11]) shift(day),
      shift(12, name: null),
    ];

    testWidgets('sharing hands over what the page shows, as text', (
      tester,
    ) async {
      days = nine();
      await open(tester);

      await tester.tap(share);
      await tester.pumpAndSettle();

      expect(out.printed, isEmpty);
      expect(out.shared.single.$2, 'Auswertung des Schichtplans');
      expect(
        out.shared.single.$1,
        'Auswertung des Schichtplans\n'
        'Dev · Di., 1. Dez. 2026 bis Do., 31. Dez. 2026\n'
        '\n'
        'Schichtanzahl: 9 (Schichten · Freie Tage: 1)\n'
        'Stunden gesamt: 72 h (geplant)\n'
        '\n'
        'Schichtanzahl\n'
        'Frühschicht: 9\n'
        '\n'
        'Stunden je Schichtart\n'
        'Frühschicht: 72 h',
      );
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('printing hands over the sheet, named after its range', (
      tester,
    ) async {
      days = nine();
      await open(tester);

      await tester.tap(print);
      await tester.pumpAndSettle();

      expect(out.shared, isEmpty);
      final (page, name) = out.printed.single;
      expect(name, 'Schichtplan-Auswertung 2026-12-01 bis 2026-12-31');
      expect(page, contains('<h1>Auswertung des Schichtplans</h1>'));
      expect(page, contains('Dev · Di., 1. Dez. 2026 bis Do., 31. Dez. 2026'));
      expect(page, contains('<span class="name">Frühschicht</span>'));
    });

    testWidgets('overtime is in both, with the weekly hours', (tester) async {
      days = [for (var day = 1; day <= 6; day++) shift(day)];
      await open(tester, setting: const OvertimeSetting(weeklyHours: 35));

      await tester.tap(share);
      await tester.tap(print);
      await tester.pumpAndSettle();

      const said = 'Über 35 Std. in 7 aufeinanderfolgenden Tagen';
      expect(out.shared.single.$1, contains('Überstunden: +13 h ($said'));
      expect(out.printed.single.$1, contains(said));
    });

    testWidgets('switched off, overtime is in neither', (tester) async {
      days = [for (var day = 1; day <= 6; day++) shift(day)];
      await open(tester, setting: const OvertimeSetting(enabled: false));

      await tester.tap(share);
      await tester.tap(print);
      await tester.pumpAndSettle();

      expect(out.shared.single.$1, isNot(contains('Überstunden')));
      expect(out.printed.single.$1, isNot(contains('Überstunden')));
    });

    testWidgets('a range without entries offers neither', (tester) async {
      await open(tester);

      expect(
        find.text('Keine Schichteinträge im gewählten Zeitraum.'),
        findsOneWidget,
      );
      expect(share, findsNothing);
      expect(print, findsNothing);
    });

    testWidgets('a range that is not read offers neither', (tester) async {
      days = nine();
      await open(tester);
      expect(share, findsOneWidget);

      await choose(tester, 'Aktueller Monat', 'Volle Monate');
      await choose(tester, 'Dezember 2026', 'Oktober 2026', second: true);

      expect(find.text('Bitte wähle einen gültigen Zeitraum.'), findsOneWidget);
      expect(share, findsNothing);
      expect(print, findsNothing);
    });

    testWidgets('while the range is read, neither is offered', (tester) async {
      days = nine();
      final gate = Completer<void>();
      tall(tester);
      await tester.pumpWidget(
        app(
          'de',
          ScheduleStatisticsPage(
            setting: const OvertimeSetting(),
            today: today,
            held: (_) async => kept,
            read: (from, to, _) async {
              await gate.future;
              return read(from, to);
            },
            out: out,
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(share, findsNothing);

      gate.complete();
      await tester.pumpAndSettle();
      expect(share, findsOneWidget);
      expect(print, findsOneWidget);
    });

    testWidgets('without a connection, what was read last goes out with its '
        'own range', (tester) async {
      kept = StatisticsSnapshot(
        from: DateTime.utc(2026, 11),
        to: DateTime.utc(2026, 11, 30),
        loadedAt: DateTime.utc(2026, 12, 1, 8),
        days: [shift(2, month: 11), shift(3, month: 11)],
      );
      failures = [ScheduleFailure.offline];
      await open(tester);
      expect(find.text('Zuletzt geladene Auswertung'), findsOneWidget);

      await tester.tap(share);
      await tester.tap(print);
      await tester.pumpAndSettle();

      expect(
        out.shared.single.$1,
        contains('Dev · So., 1. Nov. 2026 bis Mo., 30. Nov. 2026'),
      );
      expect(out.shared.single.$1, contains('Stunden gesamt: 16 h'));
      expect(
        out.printed.single.$2,
        'Schichtplan-Auswertung 2026-11-01 bis 2026-11-30',
      );
    });

    testWidgets('never read and no connection: neither', (tester) async {
      failures = [ScheduleFailure.offline];
      await open(tester);

      expect(share, findsNothing);
      expect(print, findsNothing);
    });

    testWidgets('no access any more: neither', (tester) async {
      days = nine();
      await open(tester);
      expect(share, findsOneWidget);
      failures = [ScheduleFailure.noAccess];
      await choose(tester, 'Aktueller Monat', 'Volle Monate');

      expect(find.textContaining('keinen Zugriff'), findsOneWidget);
      expect(share, findsNothing);
      expect(print, findsNothing);
    });

    testWidgets('a page that cannot save settings still hands out', (
      tester,
    ) async {
      days = nine();
      await open(tester, settings: false);

      expect(find.byTooltip('Überstunden einstellen'), findsNothing);
      expect(share, findsOneWidget);
      expect(print, findsOneWidget);
    });

    testWidgets('without a way out, the page offers neither', (tester) async {
      days = nine();
      await open(tester, handsOut: false);

      expect(find.text('Schichtanzahl'), findsNWidgets(2));
      expect(share, findsNothing);
      expect(print, findsNothing);
    });

    testWidgets('no app takes the text: the page says so', (tester) async {
      days = nine();
      out.outcome = OutOutcome.noApp;
      await open(tester);

      await tester.tap(share);
      await tester.pumpAndSettle();

      expect(
        find.text('Auf diesem Gerät nimmt keine App den Text an.'),
        findsOneWidget,
      );
    });

    testWidgets('a device that does not print: the page says so', (
      tester,
    ) async {
      days = nine();
      out.outcome = OutOutcome.noApp;
      await open(tester);

      await tester.tap(print);
      await tester.pumpAndSettle();

      expect(find.text('Dieses Gerät kann nicht drucken.'), findsOneWidget);
    });

    testWidgets('a handing over that fails is said', (tester) async {
      days = nine();
      out.outcome = OutOutcome.failed;
      await open(tester);

      await tester.tap(print);
      await tester.pumpAndSettle();

      expect(
        find.text('Die Auswertung ließ sich nicht weitergeben.'),
        findsOneWidget,
      );
    });

    testWidgets('while one is on its way, a second is not taken', (
      tester,
    ) async {
      days = nine();
      out.gate = Completer<void>();
      await open(tester);

      await tester.tap(share);
      await tester.tap(share);
      await tester.tap(print);
      await tester.pump();
      expect(out.shared, hasLength(1));
      expect(out.printed, isEmpty);

      out.gate!.complete();
      await tester.pumpAndSettle();
      await tester.tap(print);
      await tester.pumpAndSettle();
      expect(out.printed, hasLength(1));
    });

    testWidgets('speaks English', (tester) async {
      days = nine();
      await open(tester, locale: 'en');

      await tester.tap(find.byTooltip('Share'));
      await tester.tap(find.byTooltip('Print'));
      await tester.pumpAndSettle();

      expect(out.shared.single.$1, startsWith('Schedule statistics\nDev · '));
      expect(out.shared.single.$2, 'Schedule statistics');
      expect(
        out.printed.single.$2,
        'Schedule statistics 2026-12-01 to 2026-12-31',
      );
    });
  });

  group('settings', () {
    Future<void> sheet(
      WidgetTester tester, {
      OvertimeSetting setting = const OvertimeSetting(),
    }) async {
      await open(tester, setting: setting);
      await tester.tap(find.byTooltip('Überstunden einstellen'));
      await tester.pumpAndSettle();
    }

    testWidgets('without a way to save, the page offers no '
        'settings', (tester) async {
      await open(tester, settings: false);
      expect(find.byTooltip('Überstunden einstellen'), findsNothing);
    });

    testWidgets('shows forty where nothing is set, and saving unchanged '
        'sends nothing', (tester) async {
      await sheet(tester);
      expect(find.widgetWithText(TextField, '40'), findsOneWidget);
      expect(find.text('Überstunden verfolgen'), findsOneWidget);

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(saved, isEmpty);
      expect(find.text('Überstunden verfolgen'), findsNothing);
    });

    testWidgets('new weekly hours go alone', (tester) async {
      await sheet(tester, setting: const OvertimeSetting(weeklyHours: 40));
      await tester.enterText(find.byType(TextField), '35');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(saved, [
        {'weeklyHours': 35},
      ]);
      expect(find.text('Überstunden verfolgen'), findsNothing);
    });

    testWidgets('switching off sends only the switch and locks the '
        'field', (tester) async {
      await sheet(tester, setting: const OvertimeSetting(weeklyHours: 35));
      await tester.enterText(find.byType(TextField), '20');
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(saved, [
        {'enabled': false},
      ]);
    });

    testWidgets('switching on and new hours go together', (tester) async {
      await sheet(
        tester,
        setting: const OvertimeSetting(weeklyHours: 35, enabled: false),
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '38');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(saved, [
        {'weeklyHours': 38, 'enabled': true},
      ]);
    });

    testWidgets('hours that are no whole number from 1 to 168 are named '
        'and not sent', (tester) async {
      await sheet(tester);
      for (final text in ['0', '169', '38,5', '']) {
        await tester.enterText(find.byType(TextField), text);
        await tester.tap(find.text('Speichern'));
        await tester.pumpAndSettle();
        expect(
          find.text('Gib eine ganze Zahl von 1 bis 168 ein.'),
          findsOneWidget,
          reason: text,
        );
      }
      expect(saved, isEmpty);

      await tester.enterText(find.byType(TextField), '168');
      await tester.pumpAndSettle();
      expect(find.text('Gib eine ganze Zahl von 1 bis 168 ein.'), findsNothing);
    });

    testWidgets('without a connection the sheet says so and keeps what was '
        'typed', (tester) async {
      refusal = SettingFailure.offline;
      await sheet(tester);
      await tester.enterText(find.byType(TextField), '35');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(
        find.text('Dafür ist eine Verbindung nötig. Es wurde nichts geändert.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextField, '35'), findsOneWidget);

      refusal = null;
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(saved, hasLength(2));
      expect(find.text('Überstunden verfolgen'), findsNothing);
    });

    testWidgets('new settings count at once', (tester) async {
      days = [for (var day = 1; day <= 5; day++) shift(day)];
      await open(tester);
      expect(find.text('Überstunden'), findsNothing);

      await open(tester, setting: const OvertimeSetting(weeklyHours: 30));
      expect(find.text('+10 h'), findsOneWidget);
      // The page was not read again for it.
      expect(asked, hasLength(1));
    });
  });

  group('another member', () {
    const ben = ScheduleMember(id: 2, name: 'Ben');
    final choice = find.byType(SchedulePersonChoice);

    Future<void> chooseBen(WidgetTester tester) async {
      await tester.tap(find.text('Dev').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ben').last);
      await tester.pumpAndSettle();
    }

    testWidgets('without others there is no choice', (tester) async {
      await open(tester);
      expect(choice, findsNothing);
    });

    testWidgets('Ben\'s shifts are counted without overtime and without '
        'the own settings, and sharing names him', (tester) async {
      days = [shift(1)];
      daysOf = {
        2: [for (var day = 1; day <= 6; day++) shift(day)],
      };
      await open(tester, others: const [ben]);
      expect(find.byIcon(Icons.tune), findsOneWidget);

      await chooseBen(tester);
      expect(asked.last, '2026-12-01..2026-12-31 @2');
      expect(find.text('Überstunden'), findsNothing);
      expect(find.text('6'), findsWidgets);
      expect(find.byIcon(Icons.tune), findsNothing);

      await tester.tap(find.byTooltip('Teilen'));
      await tester.pumpAndSettle();
      expect(out.shared.single.$1, contains('Ben'));
      expect(out.shared.single.$1, isNot(contains('Überstunden')));

      await tester.tap(find.text('Ben').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dev').last);
      await tester.pumpAndSettle();
      expect(asked.last, '2026-12-01..2026-12-31');
      expect(find.byIcon(Icons.tune), findsOneWidget);
    });

    testWidgets('without a connection the page shows what was read of Ben '
        'last, not the own', (tester) async {
      days = [shift(1)];
      keptOf[2] = StatisticsSnapshot(
        from: DateTime.utc(2026, 11),
        to: DateTime.utc(2026, 11, 30),
        loadedAt: DateTime.utc(2026, 12),
        days: [shift(3, month: 11), shift(4, month: 11)],
      );
      await open(tester, others: const [ben]);
      failures = [ScheduleFailure.offline];

      await chooseBen(tester);
      expect(find.text('Das geht nur mit Verbindung.'), findsOneWidget);
      expect(find.text('Zuletzt geladene Auswertung'), findsOneWidget);
      expect(
        find.text('So., 1. Nov. 2026 bis Mo., 30. Nov. 2026'),
        findsOneWidget,
      );
      expect(find.text('16 h'), findsNWidgets(2));
    });
  });
}
