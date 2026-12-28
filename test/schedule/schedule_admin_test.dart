import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/areas/day_keys.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_admin.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_patterns.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_writer.dart';
import 'package:yuvomi_mobile/features/schedule/schedule_screen.dart';

import '../account/account_pages.dart';

/// An admin writes the days of another member with the administration.
void main() {
  setUpAll(initializeDateFormatting);

  late AccountPages app;
  const ben = ScheduleMember(id: 2, name: 'Ben');

  setUp(() => app = AccountPages());

  /// The sheet reads the schedule as a stream of the database: it ends
  /// before the database does.
  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  Widget page({bool extra = false, DateTime? earliest, DateTime? start}) =>
      Consumer(
        builder: (context, ref, _) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => editShiftEntry(
                context,
                ref,
                extra: extra,
                person: ben,
                earliest: earliest,
                start: start,
              ),
              child: const Text('edit'),
            ),
          ),
        ),
      );

  List<Map<String, dynamic>> of(int person, String source) => [
    for (final row in app.server.scheduleEntries)
      if (row['user_id'] == person && row['source'] == source) row,
  ];

  testWidgets('a day off for Ben: the sheet says whose day, the server gets '
      'it for him, and the device reads the schedule again', (tester) async {
    await app.show(tester, page());
    await tester.tap(find.text('edit'));
    await app.settle(tester);

    expect(find.text('Für Ben'), findsOneWidget);
    await tester.tap(find.text('Speichern'));
    await app.settle(tester);

    expect(find.text('Für Ben'), findsNothing);
    expect(app.server.scheduleWritesFor, [2]);
    final row = of(2, 'override').single;
    expect(row['is_free'], isTrue);
    expect(
      app.server.requests.where((r) => r.contains('/schedule/entries')),
      isNotEmpty,
    );
    await done(tester);
  });

  testWidgets('a day gone by of Ben, as the page of the days gone by '
      'opens it', (tester) async {
    await app.show(
      tester,
      page(earliest: DateTime.utc(2026, 9), start: DateTime.utc(2026, 11, 20)),
    );
    await tester.tap(find.text('edit'));
    await app.settle(tester);

    expect(find.text('Für Ben'), findsOneWidget);
    expect(find.text('Fr., 20. Nov. 2026'), findsNWidgets(2));
    await tester.tap(find.text('Speichern'));
    await app.settle(tester);

    final row = of(2, 'override').single;
    expect(row['date_key'], '2026-11-20');
    expect(row['is_free'], isTrue);
    await done(tester);
  });

  testWidgets('without the administration the sheet says where it opens '
      'and keeps what was entered', (tester) async {
    await app.show(tester, page());
    await app.unlock.forget();
    expect(app.admin.stage, AdminStage.none);
    await tester.tap(find.text('edit'));
    await app.settle(tester);

    await tester.tap(find.text('Speichern'));
    await app.settle(tester);

    expect(
      find.text(
        'Die Tage und Muster anderer ändert ein Admin mit angemeldeter Verwaltung '
        '(Mehr → Verwaltung).',
      ),
      findsOneWidget,
    );
    expect(find.text('Für Ben'), findsOneWidget);
    expect(of(2, 'override'), isEmpty);
    await done(tester);
  });

  testWidgets('extra shifts, spans and clearing go with the administration '
      'for the member named', (tester) async {
    await app.show(tester, page());
    final account = app.container.read(ownAccountProvider);
    final today = DateTime.utc(2026, 12, 14);
    final type = app.server.scheduleShiftTypes.first['id'] as int;

    expect(
      await account.administered(
        (api) => addExtraFor(
          api,
          2,
          ExtraDraft(from: today, to: today, typeId: type),
          'k1',
        ),
      ),
      isNull,
    );
    final extra = of(2, 'extra').single;
    expect(extra['date_key'], '2026-12-14');
    expect(
      await account.administered(
        (api) => changeExtraOf(
          api,
          extra['extra_id'] as int,
          ExtraDraft(from: today, to: today, typeId: type, note: 'Einspringen'),
        ),
      ),
      isNull,
    );
    expect(of(2, 'extra').single['note'], 'Einspringen');
    expect(
      await account.administered(
        (api) => deleteExtraOf(api, extra['extra_id'] as int),
      ),
      isNull,
    );
    // Gone already counts as deleted.
    expect(
      await account.administered(
        (api) => deleteExtraOf(api, extra['extra_id'] as int),
      ),
      isNull,
    );
    expect(of(2, 'extra'), isEmpty);

    final end = today.add(const Duration(days: 2));
    expect(
      await account.administered(
        (api) =>
            setOverrideFor(api, 2, OverrideDraft(from: today, to: end), 'k2'),
      ),
      isNull,
    );
    expect(
      [for (final row in of(2, 'override')) row['date_key']],
      ['2026-12-14', '2026-12-15', '2026-12-16'],
    );
    expect(app.server.bodies['POST /schedule/overrides/fill']?['user_id'], 2);
    expect(
      await account.administered(
        (api) => clearOverrideFor(api, 2, today, today),
      ),
      isNull,
    );
    expect(
      await account.administered((api) => clearOverrideFor(api, 2, end, end)),
      isNull,
    );
    expect(
      [for (final row in of(2, 'override')) row['date_key']],
      ['2026-12-15'],
    );
    // Gone already counts as cleared.
    expect(
      await account.administered((api) => clearOverrideFor(api, 2, end, end)),
      isNull,
    );
    expect(app.server.scheduleWritesFor.toSet(), {2});
    expect(dayKey(today), '2026-12-14');
    await done(tester);
  });

  testWidgets('a refusal of the schedule comes back as its failure', (
    tester,
  ) async {
    await app.show(tester, page());
    final today = DateTime.utc(2026, 12, 14);
    expect(
      await app.container
          .read(ownAccountProvider)
          .administered(
            (api) => addExtraFor(
              api,
              2,
              ExtraDraft(from: today, to: today, typeId: 999),
              'k3',
            ),
          ),
      ScheduleFailure.typeGone,
    );
    await done(tester);
  });

  testWidgets('a pattern for Ben is filed, changed and deleted with the '
      'administration, the device writes none of his', (tester) async {
    await app.show(tester, page());
    final account = app.container.read(ownAccountProvider);
    final type = app.server.scheduleShiftTypes.first['id'] as int;
    final draft = PatternDraft(
      name: 'Schule',
      anchor: DateTime.utc(2026, 12, 7),
      cycle: 5,
      days: {
        0: [PatternShift(typeId: type)],
        1: [PatternShift(typeId: type)],
      },
    );

    final made = await account.administered(
      (api) => addPatternFor(api, 2, draft, 'p1'),
    );
    expect(made.failure, isNull);
    final pattern = app.server.schedulePatterns.single;
    expect(pattern['id'], made.id);
    expect(pattern['user_id'], 2);
    expect(pattern['name'], 'Schule');
    expect(pattern['days'], hasLength(2));

    final shorter = PatternDraft(
      name: 'Schule',
      anchor: draft.anchor,
      cycle: 1,
      days: draft.days,
    );
    expect(
      await account.administered(
        (api) => changePatternOf(api, made.id!, draft, shorter),
      ),
      isNull,
    );
    expect(pattern['cycle_length'], 1);
    expect(pattern['days'], hasLength(1));

    expect(
      await account.administered((api) => deletePatternOf(api, made.id!)),
      isNull,
    );
    // Gone already counts as deleted.
    expect(
      await account.administered((api) => deletePatternOf(api, made.id!)),
      isNull,
    );
    expect(app.server.schedulePatterns, isEmpty);

    // A kind of shift that is gone is the pattern's own refusal.
    final gone = await account.administered(
      (api) => addPatternFor(
        api,
        2,
        PatternDraft(
          name: 'Alt',
          anchor: draft.anchor,
          cycle: 2,
          days: {
            0: [PatternShift(typeId: 999)],
          },
        ),
        'p2',
      ),
    );
    expect(gone.id, isNotNull);
    expect(gone.failure, isNotNull);
    await done(tester);
  });
}
