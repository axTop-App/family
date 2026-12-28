import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/icons/lucide.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_presets.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_writer.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_setup_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';

/// The ready-made kinds of shift: the three templates filed at one tap,
/// and each kind as a start for the form of a new one.
void main() {
  final de = lookupAppLocalizations(const Locale('de'));
  final en = lookupAppLocalizations(const Locale('en'));

  // What the throwaway server held when this was measured.
  const early = ShiftType(
    id: 1,
    name: 'Frühschicht',
    shortCode: 'F',
    start: '06:00',
    end: '14:00',
    color: '#D97706',
    createdBy: 1,
  );
  const night = ShiftType(
    id: 2,
    name: 'Nachtschicht',
    shortCode: 'N',
    start: '22:00',
    end: '06:00',
    color: '#3B82F6',
    createdBy: 1,
  );
  const leave = ShiftType(
    id: 3,
    name: 'Urlaub',
    shortCode: 'U',
    color: '#16A34A',
    createdBy: 1,
  );

  group('Vorlagen', () {
    test('the three templates are those of the web app, absence at each', () {
      expect(shiftPresetTemplates.keys, ['work', 'school', 'university']);
      List<String> keys(String template) => [
        for (final preset in shiftPresetTemplates[template]!) preset.key,
      ];
      expect(keys('work'), [
        'early',
        'late',
        'night',
        'day',
        'fullDay',
        'vacation',
        'sick',
      ]);
      expect(keys('school'), [
        'period1',
        'period2',
        'period3',
        'period4',
        'exam',
        'vacation',
        'sick',
      ]);
      expect(keys('university'), [
        'lecture',
        'seminar',
        'lab',
        'exam',
        'vacation',
        'sick',
      ]);
      final night = shiftPresetTemplates['work']![2];
      expect(
        [night.start, night.end, night.color, night.icon],
        ['22:00', '06:00', '#3B82F6', 'moon'],
      );
      // An absence keeps no times.
      expect(shiftSharedPresets.every((p) => p.start == null), isTrue);
    });

    test('every kind has a name, a short code that is its own within its '
        'template in both languages, and an icon the app can draw', () {
      for (final l in [de, en]) {
        for (final MapEntry(key: template, value: presets)
            in shiftPresetTemplates.entries) {
          final codes = [for (final p in presets) shiftPresetCode(l, p)];
          expect(
            codes.toSet(),
            hasLength(codes.length),
            reason: '$template ${l.localeName}: $codes',
          );
          for (final preset in presets) {
            expect(shiftPresetLabel(l, preset.key), isNotEmpty);
            expect(shiftPresetCode(l, preset).length, lessThanOrEqualTo(12));
            expect(lucideKnows(preset.icon), isTrue, reason: preset.icon);
            expect(shiftTypeColors, contains(preset.color));
          }
        }
      }
      expect(
        [for (final p in shiftPresetTemplates['work']!) shiftPresetCode(de, p)],
        ['F', 'S', 'N', 'T', '24', 'U', 'K'],
      );
      expect(
        [
          for (final p in shiftPresetTemplates['school']!)
            shiftPresetCode(en, p),
        ],
        ['1', '2', '3', '4', 'EX', 'V', 'S'],
      );
    });

    test('no pair of icon and colour stands for two kinds: that is how one '
        'filed in another language is known', () {
      final looks = <String, String>{};
      for (final presets in shiftPresetTemplates.values) {
        for (final preset in presets) {
          final look = '${preset.icon}|${preset.color}';
          expect(looks[look] ?? preset.key, preset.key, reason: look);
          looks[look] = preset.key;
        }
      }
    });

    test('a kind is there by its code of today, its English one, its name '
        'or its icon with its colour', () {
      final late = shiftPresetTemplates['work']![1];
      bool there(ShiftType type) => shiftPresetThere(
        late,
        [early, type],
        name: shiftPresetLabel(de, late.key),
        code: shiftPresetCode(de, late),
      );
      ShiftType type({
        String name = 'Dienst',
        String? code,
        String? color,
        String? icon,
      }) => ShiftType(
        id: 9,
        name: name,
        shortCode: code,
        color: color,
        icon: icon,
      );
      expect(there(type()), isFalse);
      expect(there(type(code: 'S')), isTrue);
      // Filed by the web app before it spoke German.
      expect(there(type(code: 'L')), isTrue);
      expect(there(type(name: ' spätschicht ')), isTrue);
      // Filed in English: neither code nor name, but icon and colour.
      expect(
        there(type(name: 'Late shift', icon: 'sunset', color: '#d946ef')),
        isTrue,
      );
      expect(there(type(icon: 'sunset', color: '#3B82F6')), isFalse);
      expect(there(type(icon: 'moon', color: '#D946EF')), isFalse);

      // "S" is the late shift in German and was "Sick" in English: with a
      // late shift there, "Krank" is still to file. The web app leaves it
      // out; the app does not count an English code that is another
      // kind's code of today.
      final sick = shiftSharedPresets[1];
      const lateShift = ShiftType(id: 4, name: 'Spätschicht', shortCode: 'S');
      expect(
        shiftPresetThere(sick, [lateShift], name: 'Krank', code: 'K'),
        isTrue,
      );
      expect(
        shiftPresetThere(
          sick,
          [lateShift],
          name: 'Krank',
          code: 'K',
          otherCodes: const {'F', 'S', 'N'},
        ),
        isFalse,
      );
    });

    test('the form offers the kinds by template, the shared ones once; a '
        'template the household hides is left out', () {
      List<String> shown(Set<String> hidden) => [
        for (final group in shiftPresetGroups(hidden))
          '${group.template}: ${[for (final p in group.presets) p.key].join(' ')}',
      ];
      expect(shown(const {}), [
        'work: early late night day fullDay',
        'school: period1 period2 period3 period4',
        'university: lecture seminar lab',
        'null: vacation sick exam',
      ]);
      expect(shown(const {'school', 'university'}), [
        'work: early late night day fullDay',
        'null: vacation sick exam',
      ]);
      expect(shownShiftTemplates(const {'work'}), ['school', 'university']);
    });
  });

  group('Seite', () {
    late List<ShiftType> types;
    final filed = <List<ShiftTypeDraft>>[];
    final keys = <List<String>>[];
    final added = <ShiftTypeDraft>[];
    ({int made, ScheduleFailure? failure})? answer;

    setUp(() {
      types = const [early, night, leave];
      filed.clear();
      keys.clear();
      added.clear();
      answer = null;
    });

    Future<void> mount(
      WidgetTester tester, {
      bool writes = true,
      Set<String> hidden = const {},
      bool templates = true,
    }) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ScheduleSetupPage(
              types: types,
              fields: const [],
              members: const [ScheduleMember(id: 1, name: 'Ada')],
              userId: 2,
              hiddenTemplates: hidden,
              actions: !writes
                  ? null
                  : ScheduleSetupActions(
                      addTypes: !templates
                          ? null
                          : (drafts, tries) async {
                              filed.add(drafts);
                              keys.add(tries);
                              return answer ??
                                  (made: drafts.length, failure: null);
                            },
                      addType: (draft, key) async {
                        added.add(draft);
                        return (id: 9, failure: null);
                      },
                      changeType: (id, before, draft) async => null,
                      deleteType: (id) async => null,
                      addField: (name, key) async => null,
                      renameField: (id, name) async => null,
                      deleteField: (id) async => null,
                    ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('"Arbeit" files what the household lacks of it and says how '
        'many kinds that were', (tester) async {
      await mount(tester);
      expect(find.text('Typische Schichtarten anlegen:'), findsOneWidget);
      for (final name in ['Arbeit', 'Schule', 'Universität']) {
        expect(find.widgetWithText(OutlinedButton, name), findsOneWidget);
      }
      await tester.tap(find.text('Arbeit'));
      await tester.pumpAndSettle();

      // Early, night and leave are there by their codes F, N and U.
      expect(
        [for (final draft in filed.single) '${draft.details()}'],
        [
          '{name: Spätschicht, short_code: S, start_time: 14:00, '
              'end_time: 22:00, color: #D946EF, icon: sunset}',
          '{name: Tagschicht, short_code: T, start_time: 08:00, '
              'end_time: 16:00, color: #16A34A, icon: sun}',
          '{name: 24-Stunden-Schicht, short_code: 24, start_time: 10:00, '
              'end_time: 10:00, color: #D97706, icon: clock}',
          '{name: Krank, short_code: K, start_time: null, end_time: null, '
              'color: #EF4444, icon: thermometer}',
        ],
      );
      // Every kind goes under a key of its own.
      expect(keys.single.toSet(), hasLength(4));
      expect(find.text('4 Schichtarten angelegt.'), findsOneWidget);
    });

    testWidgets('one kind is counted as one; with all there nothing is '
        'sent', (tester) async {
      types = [
        ...types,
        const ShiftType(id: 4, name: 'Spät', shortCode: 'S'),
        const ShiftType(id: 5, name: 'Tagschicht'),
        const ShiftType(id: 6, name: 'Ganzer Tag', shortCode: '24'),
      ];
      await mount(tester);
      await tester.tap(find.text('Arbeit'));
      await tester.pumpAndSettle();
      expect([for (final draft in filed.single) draft.name], ['Krank']);
      expect(find.text('Eine Schichtart angelegt.'), findsOneWidget);

      filed.clear();
      types = [...types, const ShiftType(id: 7, name: 'krank')];
      await mount(tester);
      await tester.tap(find.text('Arbeit'));
      await tester.pumpAndSettle();
      expect(filed, isEmpty);
      expect(
        find.text('Bereits eingerichtet - nichts Neues anzulegen.'),
        findsOneWidget,
      );
    });

    testWidgets('where the server fails, the page says why and not how '
        'many', (tester) async {
      answer = (made: 2, failure: ScheduleFailure.offline);
      await mount(tester);
      await tester.tap(find.text('Schule'));
      await tester.pumpAndSettle();
      expect(filed.single, hasLength(6));
      expect(find.textContaining('angelegt'), findsNothing);
      expect(find.textContaining('Verbindung'), findsOneWidget);
      // The buttons are there again for the rest.
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Schule'),
            )
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('a template the household hides is not offered; with all '
        'hidden there is no quick start', (tester) async {
      await mount(tester, hidden: const {'school'});
      expect(find.text('Arbeit'), findsOneWidget);
      expect(find.text('Schule'), findsNothing);
      expect(find.text('Universität'), findsOneWidget);

      await mount(tester, hidden: const {'work', 'school', 'university'});
      expect(find.text('Typische Schichtarten anlegen:'), findsNothing);
      expect(find.text('Arbeit'), findsNothing);
    });

    testWidgets('who only reads sees no templates', (tester) async {
      await mount(tester, writes: false);
      expect(find.text('Typische Schichtarten anlegen:'), findsNothing);
      expect(find.text('Arbeit'), findsNothing);
      types = const [];
      await mount(tester, writes: false);
      expect(find.text('Noch keine Schichtart.'), findsOneWidget);
      expect(find.text('Noch keine Schichtarten'), findsNothing);
    });

    testWidgets('without a kind the page says how to start, as the web app '
        'does, and a template files all of its kinds', (tester) async {
      types = const [];
      await mount(tester);
      expect(find.text('Noch keine Schichtarten'), findsOneWidget);
      expect(
        find.text(
          'Lege ein paar gängige Schichtarten an, um loszulegen, oder '
          'erstelle eigene.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Universität'));
      await tester.pumpAndSettle();
      expect(
        [for (final draft in filed.single) draft.name],
        ['Vorlesung', 'Seminar', 'Praktikum', 'Prüfung', 'Urlaub', 'Krank'],
      );
      expect(find.text('6 Schichtarten angelegt.'), findsOneWidget);
    });

    testWidgets('the form of a new kind starts from a ready-made one: name, '
        'code, times, colour and icon', (tester) async {
      await mount(tester, hidden: const {'university'});
      await tester.tap(find.text('Schichtart hinzufügen'));
      await tester.pumpAndSettle();
      expect(find.text('Vorlage'), findsOneWidget);
      expect(find.text('Eigene Eingabe'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('shift preset')));
      await tester.pumpAndSettle();
      // The groups of the web app; what the household hides is left out.
      expect(find.text('Allgemein'), findsOneWidget);
      expect(find.text('Schule'), findsWidgets);
      expect(find.text('Vorlesung'), findsNothing);
      expect(find.text('1. Stunde'), findsOneWidget);
      await tester.tap(find.text('Nachtschicht').last);
      await tester.pumpAndSettle();

      final fields = tester.widgetList<TextField>(find.byType(TextField));
      expect(
        [for (final field in fields) field.controller!.text],
        ['Nachtschicht', 'N'],
      );
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        '${added.single.details()}',
        '{name: Nachtschicht, short_code: N, '
            'start_time: 22:00, end_time: 06:00, color: #3B82F6, icon: moon}',
      );
    });

    testWidgets('an absence chosen as a start keeps no times; a kind that '
        'is there is changed without the choice', (tester) async {
      await mount(tester);
      await tester.tap(find.text('Schichtart hinzufügen'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shift preset')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Krank').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(
        '${added.single.details()}',
        '{name: Krank, short_code: K, '
            'start_time: null, end_time: null, color: #EF4444, '
            'icon: thermometer}',
      );

      types = const [
        ShiftType(id: 8, name: 'Meine', shortCode: 'M', createdBy: 2),
      ];
      await mount(tester);
      await tester.tap(find.text('Meine'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('shift preset')), findsNothing);
    });
  });

  group('Schreiber und Abgleich', () {
    late FakeServer server;
    late AppDatabase db;
    late ApiClient api;
    final now = DateTime.utc(2026, 12, 10, 12);

    setUp(() {
      server = FakeServer()..clock = () => now;
      db = AppDatabase(NativeDatabase.memory());
      api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: server.credential,
        httpClient: server.client,
      );
    });

    tearDown(() async {
      await pumpEventQueue(times: 50);
      await db.close();
    });

    test('the kinds are filed one after the other and the schedule is read '
        'once; the first that fails ends it, what is filed stays', () async {
      final store = AreaStore(db);
      var replanned = 0;
      final writer = ScheduleWriter(
        api: api,
        store: store,
        clock: () => now,
        refresh: () async {},
        refreshRights: () async {},
        sessionEnded: () async {},
        replan: () async => replanned++,
      );
      int posts() => server.requests
          .where((r) => r == 'POST /schedule/shift-types')
          .length;
      int reads() =>
          server.requests.where((r) => r == 'GET /schedule/shift-types').length;
      Future<List<String>> names() async => [
        for (final type in shiftTypesOf(await store.read(scheduleArea)))
          type.name,
      ];

      final work = [
        for (final preset in shiftPresetTemplates['work']!)
          shiftPresetDraft(de, preset),
      ];
      final made = await writer.addTypes(work, [
        for (final (index, _) in work.indexed) 'k$index',
      ]);
      await pumpEventQueue(times: 50);
      expect(made.made, 7);
      expect(made.failure, isNull);
      expect(posts(), 7);
      expect(reads(), 1);
      expect(replanned, 1);
      expect(await names(), containsAll(['Spätschicht', 'Krank', 'Urlaub']));

      server.requests.clear();
      final broken = await writer.addTypes(
        const [
          ShiftTypeDraft(name: 'Erste'),
          ShiftTypeDraft(name: '   '),
          ShiftTypeDraft(name: 'Dritte'),
        ],
        ['a', 'b', 'c'],
      );
      await pumpEventQueue(times: 50);
      expect(broken.made, 1);
      expect(broken.failure, isNotNull);
      expect(posts(), 2);
      expect(await names(), contains('Erste'));
      expect(await names(), isNot(contains('Dritte')));

      // Nothing to file sends nothing.
      server.requests.clear();
      expect((await writer.addTypes(const [], const [])).made, 0);
      expect(server.requests, isEmpty);
    });

    test('a sync keeps which templates the household hides', () async {
      final engine = SyncEngine(
        db: db,
        queue: OutboxQueue(db),
        api: api,
        clock: () => now,
      )..readableModules = const {'shopping', 'tasks', 'schedule'};
      await engine.run();
      expect(await db.readMeta(scheduleHiddenTemplatesKey), '[]');
      server.hiddenTemplates = ['university', 'school'];
      await engine.run(fresh: true);
      expect(
        await db.readMeta(scheduleHiddenTemplatesKey),
        '["school","university"]',
      );
    });
  });
}
