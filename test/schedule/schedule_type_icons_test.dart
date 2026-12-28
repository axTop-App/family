import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/icons/lucide.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_writer.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_screen.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_setup_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';

/// The icon of a kind of shift: read, sent where the person changed it,
/// chosen in the picker and shown in the list and the rows.
void main() {
  group('label', () {
    test('the short code goes in front where it adds something', () {
      expect(shiftKindLabel('Frühschicht', 'F'), 'F · Frühschicht');
      expect(shiftKindLabel('24-Stunden-Schicht', '24'), '24-Stunden-Schicht');
      expect(shiftKindLabel('1. Stunde', '1'), '1. Stunde');
      expect(shiftKindLabel('Nacht', 'nacht'), 'Nacht');
      expect(shiftKindLabel('Bereitschaft', ' '), 'Bereitschaft');
      expect(shiftKindLabel('Spät', 'SP'), 'SP · Spät');
    });
  });

  group('the server', () {
    late FakeServer server;
    late AppDatabase db;
    late AreaStore store;
    late ScheduleWriter writer;
    final now = DateTime.utc(2026, 12, 10, 12);

    ApiClient api() => ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );

    Future<void> pull() async => store.replace(
      scheduleArea,
      await readScheduleRows(api(), now),
      idOf: scheduleRowId,
    );

    Future<ShiftType> early() async =>
        shiftTypesOf(await store.read(scheduleArea))
            .firstWhere((type) => type.id == 2);

    Map<String, dynamic> early0() =>
        server.scheduleShiftTypes.firstWhere((t) => t['id'] == 2);

    setUp(() async {
      server = FakeServer()..clock = () => now;
      db = AppDatabase(NativeDatabase.memory());
      store = AreaStore(db);
      writer = ScheduleWriter(
        api: api(),
        store: store,
        clock: () => now,
        refresh: () async {},
        refreshRights: () async {},
        sessionEnded: () async {},
        replan: () async {},
      );
      server
        ..addScheduleMember(1, 'Dev Admin')
        ..addShiftDay(1, '2026-12-11', type: 2);
      early0()['icon'] = 'sunrise';
      await pull();
      server.requests.clear();
    });

    tearDown(() async {
      await pumpEventQueue(times: 50);
      await db.close();
    });

    test('the kind and its days carry the icon', () async {
      expect((await early()).icon, 'sunrise');
      final day = comingShiftDays(
        await store.read(scheduleArea),
        DateTime.utc(2026, 12, 10),
      ).firstWhere((d) => d.name == 'Frühschicht');
      expect(day.icon, 'sunrise');
      expect(shiftDayName(day), 'F · Frühschicht');
    });

    test('a new icon goes, a cleared one goes as none', () async {
      final before = ShiftTypeDraft.of(await early());
      expect(
        await writer.changeType(
          2,
          before,
          ShiftTypeDraft(
            name: before.name,
            shortCode: before.shortCode,
            start: before.start,
            end: before.end,
            color: before.color,
            icon: 'coffee',
            fields: before.fields,
          ),
        ),
        isNull,
      );
      expect(server.bodies['PUT /schedule/shift-types/2']!['icon'], 'coffee');
      expect(early0()['icon'], 'coffee');

      await pull();
      final now = ShiftTypeDraft.of(await early());
      await writer.changeType(
        2,
        now,
        ShiftTypeDraft(
          name: now.name,
          shortCode: now.shortCode,
          start: now.start,
          end: now.end,
          color: now.color,
          fields: now.fields,
        ),
      );
      expect(
        (server.bodies['PUT /schedule/shift-types/2'] as Map).containsKey(
          'icon',
        ),
        isTrue,
      );
      expect(early0()['icon'], null);
    });

    test('an icon left alone is not sent, one set elsewhere stays', () async {
      final before = ShiftTypeDraft.of(await early());
      early0()['icon'] = 'moon';
      await writer.changeType(
        2,
        before,
        ShiftTypeDraft(
          name: 'Früh',
          shortCode: before.shortCode,
          start: before.start,
          end: before.end,
          color: before.color,
          icon: before.icon,
          fields: before.fields,
        ),
      );
      expect(
        (server.bodies['PUT /schedule/shift-types/2'] as Map).containsKey(
          'icon',
        ),
        isFalse,
      );
      expect(early0()['icon'], 'moon');
    });

    test('a new kind is filed with its icon', () async {
      await writer.addType(
        const ShiftTypeDraft(name: 'Spät', icon: 'sunset'),
        'key-1',
      );
      expect(server.scheduleShiftTypes.last['icon'], 'sunset');
    });
  });

  group('the pages', () {
    setUpAll(initializeDateFormatting);

    const early = ShiftType(
      id: 2,
      name: 'Frühschicht',
      shortCode: 'F',
      start: '06:00',
      end: '14:00',
      color: '#EA580C',
      icon: 'sunrise',
      createdBy: 1,
    );
    const onCall = ShiftType(
      id: 3,
      name: 'Bereitschaft',
      shortCode: 'B',
      color: '#16A34A',
      icon: 'gibt-es-nicht',
      createdBy: 1,
    );

    final added = <ShiftTypeDraft>[];
    final changed = <({ShiftTypeDraft before, ShiftTypeDraft draft})>[];

    setUp(() {
      added.clear();
      changed.clear();
    });

    Future<void> mount(WidgetTester tester, {bool writes = true}) async {
      tester.view.physicalSize = const Size(800, 2200);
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
              types: const [onCall, early],
              fields: const [],
              members: const [ScheduleMember(id: 1, name: 'Dev Admin')],
              userId: 1,
              actions: writes
                  ? ScheduleSetupActions(
                      addType: (draft, key) async {
                        added.add(draft);
                        return (id: 9, failure: null);
                      },
                      changeType: (id, before, draft) async {
                        changed.add((before: before, draft: draft));
                        return null;
                      },
                      deleteType: (id) async => null,
                      addField: (name, key) async => null,
                      renameField: (id, name) async => null,
                      deleteField: (id) async => null,
                    )
                  : null,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    Finder iconIn(String text) => find.descendant(
      of: find.ancestor(of: find.text(text), matching: find.byType(ListTile)),
      matching: find.byType(LucideIcon),
    );

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
    }

    testWidgets('list: the icon in the circle, the code before the name', (
      tester,
    ) async {
      await mount(tester, writes: false);
      expect(find.text('F · Frühschicht'), findsOneWidget);
      expect(iconIn('F · Frühschicht'), findsOneWidget);
      // A name the app does not know: code and name as before.
      expect(find.text('Bereitschaft'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      expect(iconIn('Bereitschaft'), findsNothing);
    });

    testWidgets('sheet: search, choose, save', (tester) async {
      await mount(tester);
      await tester.tap(find.text('F · Frühschicht'));
      await tester.pumpAndSettle();
      expect(find.text('Symbol'), findsOneWidget);
      await tester.tap(find.text('Symbol wählen'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('film'), findsOneWidget);
      expect(find.byTooltip('gamepad-2'), findsNothing);
      await tester.enterText(find.byType(TextField).last, 'sun');
      await tester.pump();
      expect(find.byTooltip('film'), findsNothing);
      await tester.tap(find.byTooltip('sunset'));
      await tester.pumpAndSettle();

      expect(find.text('Symbol wählen'), findsOneWidget);
      await save(tester);
      expect(changed.single.before.icon, 'sunrise');
      expect(changed.single.draft.icon, 'sunset');
    });

    testWidgets('sheet: nothing found, then no icon', (tester) async {
      await mount(tester);
      await tester.tap(find.text('F · Frühschicht'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Symbol wählen'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'xyzzy');
      await tester.pump();
      expect(find.text('Kein Symbol gefunden.'), findsOneWidget);
      await tester.tap(find.text('Kein Symbol'));
      await tester.pumpAndSettle();
      await save(tester);
      expect(changed.single.draft.icon, isNull);
    });

    testWidgets('sheet: back out of the picker, nothing changes', (
      tester,
    ) async {
      await mount(tester);
      await tester.tap(find.text('F · Frühschicht'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Symbol wählen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abbrechen').last);
      await tester.pumpAndSettle();
      await save(tester);
      expect(changed, isEmpty);
    });

    testWidgets('sheet: a new kind with an icon of the start', (tester) async {
      await mount(tester);
      await tester.tap(find.text('Schichtart hinzufügen'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Spät');
      await tester.tap(find.text('Symbol wählen'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('coffee'));
      await tester.pumpAndSettle();
      await save(tester);
      expect(added.single.icon, 'coffee');
      expect(added.single.details()['icon'], 'coffee');
    });

    testWidgets('row: the icon, the code before the kind', (tester) async {
      final entry = ShiftDay(
        userId: 1,
        day: DateTime.utc(2026, 12, 11),
        source: ShiftSource.pattern,
        name: 'Frühschicht',
        shortCode: 'F',
        color: '#EA580C',
        icon: 'sunrise',
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ShiftLine(
              entry: entry,
              title: 'Fr., 11. Dez.',
              detail: shiftDayName(entry)!,
            ),
          ),
        ),
      );
      expect(find.byType(LucideIcon), findsOneWidget);
      expect(find.text('F · Frühschicht'), findsOneWidget);
      expect(find.text('F'), findsNothing);
    });
  });
}
