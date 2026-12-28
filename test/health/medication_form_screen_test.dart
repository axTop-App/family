import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/areas/area_providers.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/health.dart';
import 'package:yuvomi_mobile/core/health/health_failure.dart';
import 'package:yuvomi_mobile/core/health/health_writer.dart';
import 'package:yuvomi_mobile/core/health/medication_draft.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/health/health_providers.dart';
import 'package:yuvomi_mobile/features/health/medication_form_screen.dart';
import 'package:yuvomi_mobile/features/tasks/tasks_screen.dart'
    show membersProvider;
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/memory_session_store.dart';

/// A writer that files nothing and keeps what it was asked for.
class RecordingWriter extends HealthWriter {
  RecordingWriter(AppDatabase db)
    : super(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: 'secret',
        ),
        store: AreaStore(db),
        refresh: () async {},
        refreshRights: () async {},
        sessionEnded: () async {},
      );

  final created = <(MedicationDraft, String)>[];
  final updated = <(int, MedicationDraft, MedicationDraft)>[];
  final deleted = <int>[];
  HealthFailure? answer;

  @override
  Future<HealthFailure?> createMedication(
    MedicationDraft draft, {
    required String key,
  }) async {
    created.add((draft, key));
    return answer;
  }

  @override
  Future<HealthFailure?> updateMedication(
    int id,
    MedicationDraft before,
    MedicationDraft draft,
  ) async {
    updated.add((id, before, draft));
    return answer;
  }

  @override
  Future<HealthFailure?> deleteMedication(Medication medication) async {
    deleted.add(medication.id);
    return answer;
  }
}

/// The page around the form of a medication: what it hands the writer.
void main() {
  setUpAll(initializeDateFormatting);

  late AppDatabase db;
  late RecordingWriter writer;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    writer = RecordingWriter(db);
  });
  tearDown(() => db.close());

  Map<String, dynamic> ibu({num stock = 20, String name = 'Ibuprofen'}) => {
    'id': 1,
    'user_id': 1,
    'name': name,
    'active': 1,
    'prn': 0,
    'stock_qty': stock,
    'visibility': 'private',
    'schedules': [
      {'id': 11, 'time_of_day': '08:00', 'days_mask': null, 'dose_qty': 1},
    ],
    'logs': const <Object>[],
  };

  Future<void> show(
    WidgetTester tester, {
    int? id,
    required Stream<List<Map<String, dynamic>>> rows,
  }) async {
    tester.view.physicalSize = const Size(1080, 4200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    // The form lies over the page it was opened from, and closes onto it.
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(body: Text('Gesundheit')),
        ),
        GoRoute(
          path: '/form',
          builder: (context, state) => MedicationFormScreen(medicationId: id),
        ),
      ],
    );
    final session = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'secret',
      account: Account(
        user: const SessionUser(
          id: 1,
          username: 'dev',
          displayName: 'Dev Admin',
          avatarColor: '#FF2D55',
        ),
        modules: const {'health': 'write'},
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStoreProvider.overrideWithValue(MemorySessionStore(session)),
          areaRowsProvider(healthArea).overrideWith((ref) => rows),
          membersProvider.overrideWith(
            (ref) => Stream.value(const [
              MemberRow(id: 4, displayName: 'Kind', avatarColor: '#000000'),
            ]),
          ),
          healthWriterProvider.overrideWithValue(writer),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pump();
    unawaited(router.push('/form'));
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);
  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('Speichern'));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('a new medication goes under one key for as long as what is '
      'sent stays the same', (tester) async {
    writer.answer = HealthFailure.unanswered;
    await show(
      tester,
      rows: Stream.value([
        careRow([4]),
      ]),
    );
    // Who cares for somebody is asked whom it is for.
    expect(find.text('Mich'), findsOneWidget);

    await tester.enterText(field('Name'), 'Zink');
    await save(tester);
    await save(tester);
    await tester.enterText(field('Name'), 'Zink forte');
    await save(tester);

    expect(
      [for (final (draft, _) in writer.created) draft.name],
      ['Zink', 'Zink', 'Zink forte'],
    );
    expect(writer.created[1].$2, writer.created[0].$2);
    expect(writer.created[2].$2, isNot(writer.created[0].$2));
    expect(find.text('Neues Medikament'), findsOneWidget);
  });

  testWidgets('a changed medication goes with what the form opened with, '
      'whatever is read while it stands', (tester) async {
    final rows = StreamController<List<Map<String, dynamic>>>();
    addTearDown(rows.close);
    rows.add([ibu()]);
    await show(tester, id: 1, rows: rows.stream);
    // Read again while the form stands: a dose was taken elsewhere.
    rows.add([ibu(stock: 19, name: 'Ibuprofen 400')]);
    await tester.pump();
    await tester.pump();

    // What the person sees is what the form opened with.
    expect(find.text('Ibuprofen'), findsOneWidget);
    await tester.enterText(field('Dosis'), '400 mg');
    await save(tester);

    final (id, before, draft) = writer.updated.single;
    expect(id, 1);
    expect(before.stockQty, '20');
    expect(before.name, 'Ibuprofen');
    expect(medicationPatchBody(draft, before), {'dosage_text': '400 mg'});
    final plan = scheduleChanges(draft.schedules, before.schedules);
    expect(plan.removed, isEmpty);
    expect(plan.changed, isEmpty);
    expect(plan.added, isEmpty);
    // Every time has a key, should it have to be filed anew.
    expect(draft.schedules.single.key, isNotNull);
  });

  testWidgets('a medication the device no longer holds says so', (
    tester,
  ) async {
    await show(tester, id: 7, rows: Stream.value([ibu()]));

    expect(find.text('Dieses Medikament gibt es nicht mehr.'), findsOneWidget);
    expect(find.text('Speichern'), findsNothing);
  });

  testWidgets('deleting hands the medication the device holds to the '
      'writer', (tester) async {
    await show(tester, id: 1, rows: Stream.value([ibu()]));

    await tester.tap(find.byTooltip('Löschen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();

    expect(writer.deleted, [1]);
    // The form is closed and says what happened.
    expect(find.text('Gesundheit'), findsOneWidget);
    expect(find.text('Medikament gelöscht.'), findsOneWidget);
  });
}
