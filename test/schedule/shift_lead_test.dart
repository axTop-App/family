import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_held.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/core/reminders/area_reminder_settings.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_screen.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_sheets.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

/// The lead time of the reminders before a shift: the line under the own
/// shifts and the choices.
void main() {
  setUpAll(initializeDateFormatting);

  final today = DateTime.utc(2026, 11, 28);
  final german = lookupAppLocalizations(const Locale('de'));
  final english = lookupAppLocalizations(const Locale('en'));

  Map<String, dynamic> preferences(int? minutes) => {
    'reminderOffsetMinutes': minutes,
    'weeklyHours': null,
    'overtimeEnabled': true,
  };

  const member = {
    'id': 1,
    'display_name': 'Dev Admin',
    'avatar_color': '#FF2D55',
  };

  Future<void> show(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          // Nobody is signed in: the list itself needs no account.
          sessionStoreProvider.overrideWithValue(MemorySessionStore(null)),
        ],
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pump();
  }

  test('a lead time in words', () {
    expect(shiftLeadText(german, null), 'Aus');
    expect(shiftLeadText(german, 0), 'Zum Beginn der Schicht');
    expect(shiftLeadText(german, 15), '15 Minuten vorher');
    expect(shiftLeadText(german, 45), '45 Minuten vorher');
    expect(shiftLeadText(german, 60), '1 Stunde vorher');
    expect(shiftLeadText(german, 1440), '24 Stunden vorher');
    expect(shiftLeadText(german, 90), '90 Minuten vorher');
    expect(shiftLeadText(english, null), 'Off');
    expect(shiftLeadText(english, 60), '1 hour before');
    expect(shiftLeadText(english, 30), '30 minutes before');
  });

  testWidgets('an empty schedule names the patterns only to who may write '
      'it', (tester) async {
    await show(
      tester,
      ScheduleList(held: ScheduleHeld(const [member]), today: today, userId: 1),
    );
    expect(find.text('Keine Schichten geplant'), findsOneWidget);
    expect(find.textContaining('Muster'), findsNothing);

    await show(
      tester,
      ScheduleList(
        held: ScheduleHeld(const [member]),
        today: today,
        userId: 1,
        onDay: (_) {},
      ),
    );
    expect(find.textContaining('Muster'), findsOneWidget);
  });

  group('the line', () {
    testWidgets('names the lead time that holds, and a tap asks to change '
        'it', (tester) async {
      final asked = <int?>[];
      await show(
        tester,
        ScheduleList(
          held: ScheduleHeld([member, preferences(60)]),
          today: today,
          userId: 1,
          onLead: (lead) => asked.add(lead.minutes),
        ),
      );
      expect(find.text('Erinnerung vor einer Schicht'), findsOneWidget);
      expect(find.text('1 Stunde vorher'), findsOneWidget);
      await tester.tap(find.text('Erinnerung vor einer Schicht'));
      expect(asked, [60]);
    });

    testWidgets('says "Aus" where none is set', (tester) async {
      await show(
        tester,
        ScheduleList(
          held: ScheduleHeld([member, preferences(null)]),
          today: today,
          userId: 1,
        ),
      );
      expect(find.text('Aus'), findsOneWidget);
    });

    testWidgets('without a way to change it the row only shows it', (
      tester,
    ) async {
      await show(
        tester,
        ScheduleList(
          held: ScheduleHeld([member, preferences(30)]),
          today: today,
          userId: 1,
        ),
      );
      expect(find.text('30 Minuten vorher'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });

    testWidgets('is missing until the setting is read, and under "Alle"', (
      tester,
    ) async {
      await show(
        tester,
        ScheduleList(
          held: ScheduleHeld(const [member]),
          today: today,
          userId: 1,
        ),
      );
      expect(find.text('Erinnerung vor einer Schicht'), findsNothing);

      await show(
        tester,
        ScheduleList(
          held: ScheduleHeld([member, preferences(30)]),
          today: today,
          userId: 1,
        ),
      );
      await tester.tap(find.text('Alle'));
      await tester.pump();
      expect(find.text('Erinnerung vor einer Schicht'), findsNothing);
    });
  });

  group('the choices', () {
    Future<ShiftLead?> choose(
      WidgetTester tester,
      int? held,
      String label,
    ) async {
      ShiftLead? chosen;
      var done = false;
      await show(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              chosen = await showModalBottomSheet<ShiftLead>(
                context: context,
                isScrollControlled: true,
                builder: (context) => ShiftLeadSheet(current: ShiftLead(held)),
              );
              done = true;
            },
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(done, isTrue);
      return chosen;
    }

    testWidgets('a lead time is chosen with one tap', (tester) async {
      final chosen = await choose(tester, null, '30 Minuten vorher');
      expect(chosen!.minutes, 30);
    });

    testWidgets('"Aus" is a choice as well', (tester) async {
      final chosen = await choose(tester, 60, 'Aus');
      expect(chosen, isNotNull);
      expect(chosen!.minutes, isNull);
    });

    testWidgets('the one that holds is marked, also a value the app does not '
        'offer itself', (tester) async {
      await show(tester, const ShiftLeadSheet(current: ShiftLead(45)));
      expect(find.text('45 Minuten vorher'), findsOneWidget);
      expect(
        tester
            .widget<ListTile>(
              find.ancestor(
                of: find.text('45 Minuten vorher'),
                matching: find.byType(ListTile),
              ),
            )
            .selected,
        isTrue,
      );
      expect(find.byIcon(Icons.check), findsOneWidget);
      for (final label in const [
        'Aus',
        'Zum Beginn der Schicht',
        '15 Minuten vorher',
        '30 Minuten vorher',
        '1 Stunde vorher',
        '2 Stunden vorher',
        '12 Stunden vorher',
        '24 Stunden vorher',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
    });
  });
}
