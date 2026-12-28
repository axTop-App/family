import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/waste/waste_held.dart';
import 'package:yuvomi_mobile/core/reminders/area_reminder_settings.dart';
import 'package:yuvomi_mobile/features/waste/waste_reminder_sheet.dart';
import 'package:yuvomi_mobile/features/waste/waste_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// The reminders in the waste area: one line for each kind, and the sheet
/// that changes one.
void main() {
  setUpAll(initializeDateFormatting);

  final today = DateTime.utc(2026, 11, 28);

  Map<String, dynamic> pickup(String day, int type, String name) => {
    'key': '$type:$day',
    'date_key': day,
    'type_id': type,
    'type_name': name,
    'type_color': '#22C55E',
  };

  Map<String, dynamic> setting(
    int type,
    String name, {
    bool enabled = true,
    int days = 1,
    String time = '08:00',
  }) => {
    'type_id': type,
    'type_name': name,
    'enabled': enabled,
    'offset_days': days,
    'delivery_time': time,
  };

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 2;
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
    await tester.pump();
  }

  group('the lines', () {
    testWidgets('say for each kind when the account is reminded, or that it '
        'is not', (tester) async {
      await show(
        tester,
        WasteList(
          today: today,
          held: WasteHeld([
            pickup('2026-11-29', 1, 'Gelbe Tonne'),
            setting(1, 'Gelbe Tonne'),
            setting(2, 'Papier', enabled: false),
            setting(3, 'Restmüll', days: 0, time: '07:00'),
            setting(4, 'Bio', days: 2, time: '18:30'),
          ]),
        ),
      );
      expect(find.text('Erinnerungen'), findsOneWidget);
      expect(find.text('Am Vortag um 08:00'), findsOneWidget);
      expect(find.text('Aus'), findsOneWidget);
      expect(find.text('Am Tag der Abholung um 07:00'), findsOneWidget);
      expect(find.text('2 Tage vorher um 18:30'), findsOneWidget);
    });

    testWidgets('a tap asks to change that kind', (tester) async {
      final tapped = <WasteReminderSetting>[];
      await show(
        tester,
        WasteList(
          today: today,
          onSetting: tapped.add,
          held: WasteHeld([
            pickup('2026-11-29', 1, 'Gelbe Tonne'),
            setting(2, 'Papier', enabled: false),
          ]),
        ),
      );
      await tester.tap(find.text('Papier'));
      expect([for (final s in tapped) (s.typeId, s.enabled)], [(2, false)]);
    });

    testWidgets('an account that may only read sees them and changes '
        'nothing', (tester) async {
      await show(
        tester,
        WasteList(
          today: today,
          held: WasteHeld([
            pickup('2026-11-29', 1, 'Gelbe Tonne'),
            setting(1, 'Gelbe Tonne'),
          ]),
        ),
      );
      expect(find.text('Am Vortag um 08:00'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
      expect(
        tester
            .widget<ListTile>(
              find.ancestor(
                of: find.text('Am Vortag um 08:00'),
                matching: find.byType(ListTile),
              ),
            )
            .onTap,
        isNull,
      );
    });

    testWidgets('with kinds of waste and no collection ahead the reminders '
        'stand alone', (tester) async {
      await show(
        tester,
        WasteList(today: today, held: WasteHeld([setting(1, 'Gelbe Tonne')])),
      );
      expect(find.text('Erinnerungen'), findsOneWidget);
      expect(find.text('Am Vortag um 08:00'), findsOneWidget);
      expect(find.text('Als Nächstes'), findsNothing);
    });

    testWidgets('without settings there is no section', (tester) async {
      await show(
        tester,
        WasteList(
          today: today,
          held: WasteHeld([pickup('2026-11-29', 1, 'Gelbe Tonne')]),
        ),
      );
      expect(find.text('Erinnerungen'), findsNothing);
    });

    testWidgets('in English', (tester) async {
      await show(
        tester,
        WasteList(
          today: today,
          held: WasteHeld([
            setting(1, 'Gelbe Tonne'),
            setting(2, 'Papier', enabled: false),
            setting(3, 'Bio', days: 3, time: '18:30'),
          ]),
        ),
        locale: 'en',
      );
      expect(find.text('Reminders'), findsOneWidget);
      expect(find.text('The day before at 08:00'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
      expect(find.text('3 days before at 18:30'), findsOneWidget);
    });
  });

  group('the sheet', () {
    late List<WasteReminderSetting> saved;
    late List<SettingFailure?> answers;

    setUp(() {
      saved = [];
      answers = [];
    });

    Widget sheet({bool enabled = false, int days = 1}) => Builder(
      builder: (context) => Center(
        child: TextButton(
          onPressed: () => showWasteReminderSheet(
            context,
            setting: WasteReminderSetting(
              typeId: 2,
              name: 'Papier',
              enabled: enabled,
              offsetDays: days,
              time: '08:00',
            ),
            save: (setting) async {
              saved.add(setting);
              return answers.isEmpty ? null : answers.removeAt(0);
            },
          ),
          child: const Text('open'),
        ),
      ),
    );

    Future<void> open(WidgetTester tester, Widget child) async {
      await show(tester, child);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('switching the reminder on, choosing the days and saving', (
      tester,
    ) async {
      await open(tester, sheet());
      expect(find.text('Erinnerung an „Papier“'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.tap(find.text('Am Vortag'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 Tage vorher').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(
        [for (final s in saved) (s.typeId, s.enabled, s.offsetDays, s.time)],
        [(2, true, 2, '08:00')],
      );
      expect(find.text('Erinnerung an „Papier“'), findsNothing);
    });

    testWidgets('choosing another time with the clock of the system', (
      tester,
    ) async {
      await open(tester, sheet(enabled: true));
      await tester.tap(find.text('08:00'));
      await tester.pumpAndSettle();
      // The picker opens at the time that holds; confirming keeps it.
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(saved.single.time, '08:00');
    });

    testWidgets('switching it off keeps days and time, which cannot be '
        'changed while it is off', (tester) async {
      await open(tester, sheet(enabled: true, days: 3));
      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(
        tester
            .widget<DropdownButton<int>>(find.byType(DropdownButton<int>))
            .onChanged,
        isNull,
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect((saved.single.enabled, saved.single.offsetDays), (false, 3));
    });

    testWidgets('closing the sheet saves nothing', (tester) async {
      await open(tester, sheet());
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(saved, isEmpty);
    });

    testWidgets('without a connection the sheet stays and says so', (
      tester,
    ) async {
      answers = [SettingFailure.offline, SettingFailure.invalid];
      await open(tester, sheet());
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Verbindung nötig'), findsOneWidget);
      expect(find.text('Erinnerung an „Papier“'), findsOneWidget);

      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.textContaining('nicht angenommen'), findsOneWidget);
      expect(find.text('Erinnerung an „Papier“'), findsOneWidget);
    });

    testWidgets('a refusal the sheet cannot put right closes it and is said '
        'on the page', (tester) async {
      answers = [SettingFailure.gone];
      await open(tester, sheet());
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.text('Erinnerung an „Papier“'), findsNothing);
      expect(find.textContaining('gibt es nicht mehr'), findsOneWidget);
    });
  });
}
