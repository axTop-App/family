import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/calendar/calendar_reader.dart';
import 'package:yuvomi_mobile/core/calendar/event_icons.dart';
import 'package:yuvomi_mobile/core/calendar/event_time.dart';
import 'package:yuvomi_mobile/core/icons/extra_icons.dart';
import 'package:yuvomi_mobile/core/icons/icon_picker_sheet.dart';
import 'package:yuvomi_mobile/core/icons/lucide.dart';
import 'package:yuvomi_mobile/core/icons/lucide_license.dart';
import 'package:yuvomi_mobile/core/widgets/color_dots.dart';
import 'package:yuvomi_mobile/features/calendar/event_icon_sheet.dart';
import 'package:yuvomi_mobile/features/calendar/event_tile.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/events.dart';
import '../support/fake_server.dart';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('de'),
  localizationsDelegates: const [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);

void main() {
  setUpAll(initializeDateFormatting);
  final de = lookupAppLocalizations(const Locale('de'));
  final en = lookupAppLocalizations(const Locale('en'));

  group('Symbole der Termine', () {
    test('names resolve as in the web app', () {
      expect(eventIconName('tooth'), 'tooth');
      expect(eventIconName('drill'), 'tooth');
      expect(eventIconName('balloon'), 'balloon');
      expect(eventIconName(' music '), 'music');
      expect(eventIconName(''), 'calendar');
      expect(eventIconName(null), 'calendar');
      // The server takes it, the web app neither offers nor shows it.
      expect(eventIconName('ambulance'), 'calendar');
      expect(eventIconName('rocket'), 'calendar');
      expect(ownEventIcon('calendar'), isNull);
      expect(ownEventIcon('ambulance'), isNull);
      expect(ownEventIcon('drill'), 'tooth');
    });

    test('the choice is the web app\'s: ten groups, 74 icons the server '
        'takes and the app can draw', () {
      expect(eventIconGroups, hasLength(10));
      expect(eventIconChoice, hasLength(74));
      expect(eventIconChoice.toSet(), hasLength(74));
      expect(eventIconChoice.first, 'calendar');
      for (final name in eventIconChoice) {
        expect(FakeServer.validEventIcons, contains(name), reason: name);
        expect(
          extraIconDrawings.containsKey(name) || lucideKnows(name),
          isTrue,
          reason: name,
        );
      }
      expect(FakeServer.validEventIcons, contains('balloon'));
    });

    test('the drawings of the web app stay on their 24 × 24', () {
      for (final MapEntry(:key, :value) in extraIconDrawings.entries) {
        for (final (:path, filled: _) in lucidePaths(value)) {
          for (final metric in path.computeMetrics()) {
            for (var i = 0; i <= 16; i++) {
              final p = metric
                  .getTangentForOffset(metric.length * i / 16)!
                  .position;
              expect(p.dx, inInclusiveRange(0, 24), reason: key);
              expect(p.dy, inInclusiveRange(0, 24), reason: key);
            }
          }
        }
      }
    });

    test('search looks at the name in the app\'s language and at the icon\'s '
        'own name', () {
      expect(searchEventIcons(de, 'zahn'), ['tooth']);
      expect(searchEventIcons(de, 'Kaffee'), ['coffee']);
      expect(searchEventIcons(en, 'dentist'), ['tooth']);
      expect(searchEventIcons(de, 'cart'), ['shopping-cart']);
      expect(searchEventIcons(de, 'xyz'), isEmpty);
      expect(searchEventIcons(de, '  '), eventIconChoice);
      expect(eventIconLabel(de, 'paintbrush'), 'Reinigung');
      expect(eventIconLabel(de, 'ambulance'), 'ambulance');
      expect(eventIconGroupLabel(de, 'health'), 'Gesundheit & Sport');
    });

    test('the licences of the drawings are listed', () async {
      registerLucideLicense();
      final entries = await LicenseRegistry.licenses.toList();
      final packages = [for (final e in entries) ...e.packages];
      expect(packages.where((p) => p == 'Lucide'), hasLength(2));
      expect(packages, contains('Yuvomi'));
      expect(yuvomiWebLicense, contains('MIT License'));
      expect(lucideBalloonLicense, contains('Lucide Contributors 2025'));
    });
  });

  test('the device reads the countdown of an appointment', () {
    final row = eventFromJson({
      'id': 1,
      'title': 'Zahnarzt',
      'start_datetime': '2026-12-20T10:00',
      'icon': 'tooth',
      'countdown': 1,
    })!;
    expect(row.countdown, isTrue);
    expect(row.icon, 'tooth');
    expect(
      eventFromJson({
        'id': 2,
        'title': 'B',
        'start_datetime': '2026-12-20T10:00',
      })!.countdown,
      isFalse,
    );
  });

  group('Anzeige', () {
    Future<void> line(WidgetTester tester, String icon) async {
      final row = event('Zahnarzt', '2026-12-20T10:00', icon: icon);
      await tester.pumpWidget(
        _app(
          EventTile(
            event: placeEvents([row]).single,
            day: '2026-12-20',
            now: DateTime(2026, 12, 12, 10),
          ),
        ),
      );
    }

    testWidgets('an own icon stands before the title', (tester) async {
      await line(tester, 'tooth');
      final icon = tester.widget<LucideIcon>(find.byType(LucideIcon));
      expect(icon.name, 'tooth');
      expect(icon.extra, isTrue);
      expect(find.textContaining('Zahnarzt', findRichText: true), findsOne);
    });

    testWidgets('the place stands in one line, without signs of iCalendar', (
      tester,
    ) async {
      final row = eventFromJson({
        'id': 3,
        'title': 'Kino',
        'start_datetime': '2026-12-20T20:00',
        'location': 'Kino\\, Hauptstr. 5\nKöln',
      })!;
      await tester.pumpWidget(
        _app(
          EventTile(
            event: placeEvents([row]).single,
            day: '2026-12-20',
            now: DateTime(2026, 12, 12, 10),
          ),
        ),
      );
      expect(find.textContaining(' · Kino, Hauptstr. 5, Köln'), findsOne);
    });

    testWidgets('the calendar icon is none', (tester) async {
      await line(tester, 'calendar');
      expect(find.byType(LucideIcon), findsNothing);
      expect(find.text('Zahnarzt'), findsOne);
    });
  });

  group('Auswahl', () {
    Future<List<String?>> opened(WidgetTester tester, String current) async {
      final chosen = <String?>[];
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => chosen.add(
                await showEventIconSheet(context, current: current),
              ),
              child: const Text('öffnen'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('öffnen'));
      await tester.pumpAndSettle();
      return chosen;
    }

    testWidgets('the groups, then a search, then a choice', (tester) async {
      final chosen = await opened(tester, 'calendar');
      expect(find.text('Symbol wählen'), findsOne);
      expect(find.text('Allgemein'), findsOne);
      expect(find.byTooltip('Kalender'), findsOne);
      bool chosenTile(String label) => tester
          .widget<IconTile>(
            find.ancestor(
              of: find.byTooltip(label),
              matching: find.byType(IconTile),
            ),
          )
          .chosen;
      expect(chosenTile('Kalender'), isTrue);
      expect(chosenTile('Zahnarzt'), isFalse);

      await tester.enterText(find.byType(TextField), 'zahn');
      await tester.pumpAndSettle();
      expect(find.byType(IconTile), findsOne);
      await tester.tap(find.byTooltip('Zahnarzt'));
      await tester.pumpAndSettle();
      expect(chosen, ['tooth']);
    });

    testWidgets('nothing found, then back without a choice', (tester) async {
      final chosen = await opened(tester, 'tooth');
      await tester.enterText(find.byType(TextField), 'xyz');
      await tester.pumpAndSettle();
      expect(find.text('Kein Symbol gefunden.'), findsOne);
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(chosen, [null]);
    });
  });

  testWidgets('the colours offer none of its own first', (tester) async {
    final chosen = <String>[];
    Future<void> dots(String current) => tester.pumpWidget(
      _app(
        ColorDots(
          tones: eventColors,
          chosen: current,
          label: 'Farbe',
          noneLabel: 'Farbe der zugewiesenen Person',
          onChosen: chosen.add,
        ),
      ),
    );

    await dots('');
    expect(find.bySemanticsLabel('Farbe der zugewiesenen Person'), findsOne);
    expect(find.bySemanticsLabel(RegExp(r'^Farbe \d+$')), findsNWidgets(10));
    await tester.tap(find.bySemanticsLabel('Farbe 4'));
    expect(chosen, ['#CE5053']);

    // A colour of the appointment's own stays as a dot of its own.
    await dots('#123456');
    expect(find.bySemanticsLabel(RegExp(r'^Farbe \d+$')), findsNWidgets(11));
    await tester.tap(find.bySemanticsLabel('Farbe der zugewiesenen Person'));
    expect(chosen, ['#CE5053', '']);
  });
}
