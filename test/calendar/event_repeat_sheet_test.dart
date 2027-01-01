import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/calendar/repeat.dart';
import 'package:yuvomi_mobile/features/calendar/event_repeat_sheet.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

/// Opens the sheet over an empty page and hands back what it gave.
Future<List<Repeat?>> _open(
  WidgetTester tester,
  Repeat repeat, {
  bool offersNone = true,
  bool offersMonthWeekday = false,
}) async {
  final given = <Repeat?>[];
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('de'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async => given.add(
                await showModalBottomSheet<Repeat>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => EventRepeatSheet(
                    repeat: repeat,
                    // A Thursday.
                    startDay: '2026-12-17',
                    offersNone: offersNone,
                    offersMonthWeekday: offersMonthWeekday,
                  ),
                ),
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('öffnen'));
  await tester.pumpAndSettle();
  return given;
}

Future<void> _choose(WidgetTester tester, String from, String to) async {
  await tester.tap(find.text(from).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(to).last);
  await tester.pumpAndSettle();
}

bool _chosen(WidgetTester tester, String day) =>
    tester.widget<FilterChip>(find.widgetWithText(FilterChip, day)).selected;

void main() {
  final l = AppLocalizationsDe();

  group('the repetition in words', () {
    test('is that of the web app', () {
      expect(describeEventRepeat(l, const NoRepeat()), 'Keine Wiederholung');
      expect(
        describeEventRepeat(
          l,
          const RuleRepeat(
            RepeatFreq.weekly,
            interval: 2,
            days: ['MO', 'TH'],
            count: 6,
          ),
        ),
        'Alle 2 Wochen (Mo, Do) · 6 Termine',
      );
      expect(
        describeEventRepeat(
          l,
          const RuleRepeat(
            RepeatFreq.monthly,
            lastDay: true,
            until: '2027-06-30',
          ),
        ),
        'Monatlich (Am letzten Tag des Monats) · bis 30.06.2027',
      );
      expect(
        describeEventRepeat(l, const RuleRepeat(RepeatFreq.daily, count: 1)),
        'Täglich · 1 Termin',
      );
      expect(
        describeEventRepeat(l, const ForeignRepeat('FREQ=MONTHLY;BYDAY=MO')),
        'Wiederholt sich',
      );
    });
  });

  testWidgets('two weeks, Monday and Thursday, six times', (tester) async {
    final given = await _open(tester, const NoRepeat());
    await _choose(tester, 'Keine Wiederholung', 'Wöchentlich');

    // Nothing chosen yet: the weekday of the start shows.
    expect(_chosen(tester, 'Do'), isTrue);
    expect(_chosen(tester, 'Mo'), isFalse);

    await tester.enterText(find.byKey(const ValueKey('repeat interval')), '2');
    await tester.tap(find.widgetWithText(FilterChip, 'Mo'));
    await tester.pumpAndSettle();
    expect(_chosen(tester, 'Mo'), isTrue);
    expect(_chosen(tester, 'Do'), isTrue);

    await tester.tap(find.text('Nach Anzahl'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('repeat count')), '6');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();

    expect(given.single, isA<RuleRepeat>());
    expect(ruleOf(given.single!), 'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH;COUNT=6');
  });

  testWidgets('the start day alone stays out of the rule', (tester) async {
    final given = await _open(tester, const NoRepeat());
    await _choose(tester, 'Keine Wiederholung', 'Wöchentlich');
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();
    expect(ruleOf(given.single!), 'FREQ=WEEKLY');
  });

  testWidgets('a rule of the web app opens with its fields', (tester) async {
    final given = await _open(
      tester,
      const RuleRepeat(RepeatFreq.monthly, lastDay: true, until: '2027-06-30'),
    );
    expect(find.text('Monatlich'), findsOneWidget);
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Am letzten Tag des Monats'),
          )
          .value,
      isTrue,
    );
    expect(
      find.text('Die Serie beginnt am ersten Monatsletzten ab dem Startdatum.'),
      findsOneWidget,
    );
    expect(find.text('30.06.2027'), findsOneWidget);

    await tester.tap(find.text('Nie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();
    expect(ruleOf(given.single!), 'FREQ=MONTHLY;BYMONTHDAY=-1');
  });

  testWidgets('a weekday of the month: proposed by the start, then another '
      'one, with the first appointment named', (tester) async {
    final given = await _open(
      tester,
      const RuleRepeat(RepeatFreq.monthly, lastDay: true),
      offersMonthWeekday: true,
    );
    await tester.tap(find.byKey(const ValueKey('repeat month weekday')));
    await tester.pumpAndSettle();
    expect(find.text('Am dritten Donnerstag'), findsOneWidget);
    expect(find.byKey(const ValueKey('repeat first')), findsNothing);
    // Never both at once.
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Am letzten Tag des Monats'),
          )
          .value,
      isFalse,
    );

    await _choose(tester, 'Donnerstag', 'Montag');
    await _choose(tester, 'Am dritten Montag', 'Am letzten Montag');
    expect(find.byKey(const ValueKey('repeat first')), findsOneWidget);
    expect(find.textContaining('28.12.2026'), findsOneWidget);
    await tester.ensureVisible(find.text('Übernehmen'));
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();
    expect(ruleOf(given.single!), 'FREQ=MONTHLY;BYDAY=-1MO');
    expect(
      describeEventRepeat(l, given.single!),
      'Monatlich (Am letzten Montag)',
    );
  });

  testWidgets('an older server is offered no weekday of the month', (
    tester,
  ) async {
    await _open(tester, const RuleRepeat(RepeatFreq.monthly));
    expect(find.byKey(const ValueKey('repeat month weekday')), findsNothing);
  });

  testWidgets('a wrong interval or number is said and not taken', (
    tester,
  ) async {
    final given = await _open(tester, const RuleRepeat(RepeatFreq.daily));
    await tester.enterText(find.byKey(const ValueKey('repeat interval')), '0');
    await tester.pumpAndSettle();
    expect(find.text('1 bis 99'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Übernehmen'))
          .onPressed,
      isNull,
    );

    await tester.enterText(find.byKey(const ValueKey('repeat interval')), '3');
    await tester.tap(find.text('Nach Anzahl'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('repeat count')), '0');
    await tester.pumpAndSettle();
    expect(find.text('1 bis 9999'), findsOneWidget);
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();
    expect(given, isEmpty);

    await tester.enterText(find.byKey(const ValueKey('repeat count')), '9999');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Übernehmen'));
    await tester.pumpAndSettle();
    expect(ruleOf(given.single!), 'FREQ=DAILY;INTERVAL=3;COUNT=9999');
  });

  testWidgets('this and all following cannot be told to take place once', (
    tester,
  ) async {
    await _open(tester, const RuleRepeat(RepeatFreq.weekly), offersNone: false);
    await tester.tap(find.text('Wöchentlich').last);
    await tester.pumpAndSettle();
    expect(find.text('Keine Wiederholung'), findsNothing);
  });
}
