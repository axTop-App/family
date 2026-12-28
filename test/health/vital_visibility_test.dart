import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/health.dart';
import 'package:yuvomi_mobile/core/health/health_writer.dart';
import 'package:yuvomi_mobile/features/health/vital_sheet.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_server.dart';

/// Who may see a measurement, and what the sheet says about a value that
/// can be but is unusual.
void main() {
  final now = DateTime.utc(2026, 12, 20, 9, 30);

  VitalDraft draft(
    String type,
    String unit,
    String value, {
    String value2 = '',
    String value3 = '',
    String note = '',
    String? visibility,
  }) => VitalDraft(
    type: type,
    unit: unit,
    measuredAt: now,
    value: value,
    value2: value2,
    value3: value3,
    note: note,
    visibility: visibility,
  );

  group('who may see it', () {
    test('a row says so; anything else is private', () {
      Vital of(Object? visibility) => Vital.fromRow({
        'id': 1,
        'type': 'weight',
        'measured_at': '2026-12-20T08:00',
        'value_num': 70,
        'unit': 'kg',
        'visibility': visibility,
      })!;
      expect(of('family').visibility, 'family');
      expect(of('private').visibility, 'private');
      expect(of(null).visibility, 'private');
      expect(of('all').visibility, 'private');
    });

    test('a new one sends it only where it was chosen', () {
      expect(
        draft('weight', 'kg', '70').toBody().containsKey('visibility'),
        isFalse,
      );
      expect(
        draft('weight', 'kg', '70', visibility: 'family').toBody(),
        containsPair('visibility', 'family'),
      );
    });

    test('a change sends it only where it differs', () {
      final before = VitalDraft.of(
        Vital(
          id: 1,
          type: 'weight',
          measuredAt: now,
          value: 70,
          unit: 'kg',
          visibility: 'family',
        ),
      );
      expect(before.visibility, 'family');
      expect(
        vitalPatchBody(
          draft('weight', 'kg', '70', visibility: 'family'),
          before,
        ),
        isEmpty,
      );
      expect(
        vitalPatchBody(
          draft('weight', 'kg', '70', visibility: 'private'),
          before,
        ),
        {'visibility': 'private'},
      );
      // Nothing chosen leaves it as it is.
      expect(vitalPatchBody(draft('weight', 'kg', '70'), before), isEmpty);
    });
  });

  group('what is unusual', () {
    test('the ranges of the web app, per kind and unit', () {
      VitalUnusual? of(String type, String unit, String value) =>
          draft(type, unit, value).unusual;
      expect(of('weight', 'kg', '650'), VitalUnusual.high);
      expect(of('weight', 'kg', '250'), isNull);
      expect(of('weight', 'kg', '2'), isNull);
      expect(of('weight', 'kg', '1,9'), VitalUnusual.low);
      expect(of('weight', 'lb', '551'), VitalUnusual.high);
      expect(of('weight', 'lb', '4,4'), VitalUnusual.low);
      expect(of('temp', '°C', '34,9'), VitalUnusual.low);
      expect(of('temp', '°C', '37,5'), isNull);
      expect(of('temp', '°C', '41,1'), VitalUnusual.high);
      expect(of('temp', '°F', '105.9'), VitalUnusual.high);
      expect(of('glucose', 'mg/dL', '49'), VitalUnusual.low);
      expect(of('glucose', 'mg/dL', '351'), VitalUnusual.high);
      expect(of('glucose', 'mmol/L', '2,7'), VitalUnusual.low);
      expect(of('glucose', 'mmol/L', '19,5'), VitalUnusual.high);
      expect(of('spo2', '%', '87'), VitalUnusual.low);
      expect(of('spo2', '%', '100'), isNull);
    });

    test('blood pressure: systolic first, then diastolic, then the pulse', () {
      VitalUnusual? of(String sys, String dia, [String pulse = '']) =>
          draft('bp', 'mmHg', sys, value2: dia, value3: pulse).unusual;
      expect(of('128', '82', '64'), isNull);
      expect(of('221', '39'), VitalUnusual.high);
      expect(of('69', '45'), VitalUnusual.low);
      expect(of('120', '39'), VitalUnusual.low);
      expect(of('200', '131'), VitalUnusual.high);
      expect(of('120', '80', '181'), VitalUnusual.high);
      expect(of('120', '80', '39'), VitalUnusual.low);
      expect(of('120', '80'), isNull);
    });

    test('nothing while the draft cannot be sent, and nothing for kinds '
        'without a range', () {
      // Impossible, not unusual.
      expect(draft('weight', 'kg', '701').fault, VitalFault.outOfRange);
      expect(draft('weight', 'kg', '701').unusual, isNull);
      expect(draft('weight', 'kg', '').unusual, isNull);
      expect(draft('bp', 'mmHg', '80', value2: '90').unusual, isNull);
      expect(draft('height', 'cm', '300').unusual, isNull);
      expect(draft('sleep', 'h', '23').unusual, isNull);
      expect(draft('mood', '', '1').unusual, isNull);
      // A unit from elsewhere has no range, hard or soft.
      expect(draft('weight', 'stone', '90').unusual, isNull);
    });

    test('the same measurement, whatever else changed', () {
      final before = draft('weight', 'kg', '650', note: 'alt');
      expect(
        draft(
          'weight',
          'kg',
          '650,0',
          note: 'neu',
          visibility: 'family',
        ).measuresLike(before),
        isTrue,
      );
      expect(draft('weight', 'kg', '651').measuresLike(before), isFalse);
      expect(draft('weight', 'lb', '650').measuresLike(before), isFalse);
    });
  });

  group('the sheet', () {
    late List<(VitalDraft, VitalDraft?)> saved;

    Future<void> show(WidgetTester tester, {Vital? editing}) async {
      saved = [];
      tester.view.physicalSize = const Size(1080, 2600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<bool>(
                  context: context,
                  isScrollControlled: true,
                  builder: (context) => VitalSheet(
                    now: now,
                    vitals: const [],
                    userId: 1,
                    editing: editing,
                    save: (draft, before, key) async {
                      saved.add((draft, before));
                      return null;
                    },
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Finder field(String label) => find.widgetWithText(TextField, label);
    final hint = find.byKey(const ValueKey('vital unusual'));

    Future<void> save(WidgetTester tester) async {
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
    }

    Future<void> choose(WidgetTester tester, String label) async {
      await tester.tap(find.byKey(const ValueKey('vital visibility')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    testWidgets('a new one is left to what the owner set, unless the person '
        'chooses', (tester) async {
      await show(tester);
      await tester.tap(find.text('Gewicht'));
      await tester.pumpAndSettle();

      expect(find.text('Sichtbarkeit'), findsOneWidget);
      expect(find.text('Voreinstellung'), findsOneWidget);

      await tester.enterText(field('Wert (kg)'), '70');
      await save(tester);
      expect(saved.single.$1.toBody().containsKey('visibility'), isFalse);
    });

    testWidgets('"Familie" goes with a new one', (tester) async {
      await show(tester);
      await tester.tap(find.text('Gewicht'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Wert (kg)'), '70');
      await choose(tester, 'Familie');
      await save(tester);

      expect(saved.single.$1.toBody(), containsPair('visibility', 'family'));
    });

    testWidgets('one that is changed shows what it has, without '
        '"Voreinstellung", and sends only the change', (tester) async {
      await show(
        tester,
        editing: Vital(
          id: 7,
          userId: 1,
          type: 'weight',
          measuredAt: now,
          value: 70,
          unit: 'kg',
        ),
      );
      expect(find.text('Privat'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('vital visibility')));
      await tester.pumpAndSettle();
      expect(find.text('Voreinstellung'), findsNothing);
      await tester.tap(find.text('Familie').last);
      await tester.pumpAndSettle();
      await save(tester);

      final (draft, before) = saved.single;
      expect(vitalPatchBody(draft, before!), {'visibility': 'family'});
    });

    testWidgets('an unusual value: the first tap on save says so, the '
        'second saves', (tester) async {
      await show(tester);
      await tester.tap(find.text('Gewicht'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Wert (kg)'), '650');
      await tester.pump();
      // Not with every digit.
      expect(hint, findsNothing);

      await save(tester);
      expect(saved, isEmpty);
      expect(
        find.text(
          'Ungewöhnlich hoch. Bitte prüfe den Wert, speichern kannst du ihn '
          'trotzdem.',
        ),
        findsOneWidget,
      );

      await save(tester);
      expect(saved.single.$1.toBody(), containsPair('value_num', 650));
    });

    testWidgets('the hint comes once the field is left and goes once the '
        'value fits', (tester) async {
      await show(tester);
      await tester.tap(find.text('Gewicht'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Wert (kg)'), '1');
      await tester.pump();
      expect(hint, findsNothing);

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(
        find.text(
          'Ungewöhnlich niedrig. Bitte prüfe den Wert, speichern kannst du '
          'ihn trotzdem.',
        ),
        findsOneWidget,
      );

      // Typing on: it follows what is unusual, and goes once nothing is.
      await tester.enterText(field('Wert (kg)'), '650');
      await tester.pump();
      expect(find.textContaining('Ungewöhnlich hoch'), findsOneWidget);
      await tester.enterText(field('Wert (kg)'), '65');
      await tester.pump();
      expect(hint, findsNothing);

      // And it does not come back while the person types.
      await tester.enterText(field('Wert (kg)'), '650');
      await tester.pump();
      expect(hint, findsNothing);

      // Leaving the field shows it; saving then goes through at once.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      expect(hint, findsOneWidget);
      await save(tester);
      expect(saved, hasLength(1));
    });

    testWidgets('the unit decides what is unusual', (tester) async {
      await show(tester);
      await tester.tap(find.text('Gewicht'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Wert (kg)'), '300');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(hint, findsOneWidget);

      // 300 lb is nothing to ask about.
      await tester.tap(find.text('lb'));
      await tester.pumpAndSettle();
      expect(hint, findsNothing);
    });

    testWidgets('another kind starts without the hint', (tester) async {
      await show(tester);
      await tester.tap(find.text('Gewicht'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Wert (kg)'), '650');
      await save(tester);
      expect(hint, findsOneWidget);

      await tester.tap(find.text('Temperatur'));
      await tester.pumpAndSettle();
      expect(hint, findsNothing);
    });

    testWidgets('what is impossible stays an error, not a hint', (
      tester,
    ) async {
      await show(tester);
      await tester.tap(find.text('Gewicht'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Wert (kg)'), '701');
      await save(tester);

      expect(saved, isEmpty);
      expect(hint, findsNothing);
      expect(find.textContaining('Ungewöhnlich'), findsNothing);
    });

    testWidgets('an old unusual measurement takes a note at the first tap; '
        'a changed value is asked about', (tester) async {
      final old = Vital(
        id: 7,
        userId: 1,
        type: 'weight',
        measuredAt: now,
        value: 650,
        unit: 'kg',
      );
      await show(tester, editing: old);
      await tester.enterText(field('Notiz'), 'so gemessen');
      await save(tester);
      expect(saved, hasLength(1));
      expect(vitalPatchBody(saved.single.$1, saved.single.$2!), {
        'note': 'so gemessen',
      });

      await show(tester, editing: old);
      await tester.enterText(field('Wert (kg)'), '660');
      await save(tester);
      expect(saved, isEmpty);
      expect(hint, findsOneWidget);
      await save(tester);
      expect(saved, hasLength(1));
    });
  });

  group('against the server', () {
    late FakeServer server;
    late AppDatabase db;
    late HealthWriter writer;

    setUp(() {
      server = FakeServer()..clock = () => now;
      db = AppDatabase(NativeDatabase.memory());
      writer = HealthWriter(
        api: ApiClient(
          server: Uri.parse('https://yuvomi.test'),
          credential: server.credential,
          httpClient: server.client,
        ),
        store: AreaStore(db),
        refresh: () async {},
        refreshRights: () async {},
        sessionEnded: () async {},
        newKey: () => 'key',
      );
    });
    tearDown(() => db.close());

    Map<String, dynamic> last() => server.healthVitals.last;

    test('a new one takes what was chosen, else what the owner set for '
        'the kind', () async {
      expect(
        await writer.addVital(draft('weight', 'kg', '70'), key: 'a'),
        isNull,
      );
      expect(last()['visibility'], 'private');

      expect(
        await writer.addVital(
          draft('weight', 'kg', '71', visibility: 'family'),
          key: 'b',
        ),
        isNull,
      );
      expect(last()['visibility'], 'family');

      server.healthVisibilityDefaults['vital:weight'] = 'family';
      expect(
        await writer.addVital(draft('weight', 'kg', '72'), key: 'c'),
        isNull,
      );
      expect(last()['visibility'], 'family');
      expect(
        await writer.addVital(
          draft('weight', 'kg', '73', visibility: 'private'),
          key: 'd',
        ),
        isNull,
      );
      expect(last()['visibility'], 'private');
    });

    test('a change of who may see it is all that is sent', () async {
      final id = server.addVital('weight', '2026-12-20T08:00', 70, unit: 'kg');
      final row = server.healthVitals.firstWhere((v) => v['id'] == id);
      final before = VitalDraft.of(Vital.fromRow(row)!);

      expect(
        await writer.updateVital(
          id,
          before,
          draft('weight', 'kg', '70', visibility: 'family'),
        ),
        isNull,
      );
      expect(row['visibility'], 'family');
      expect(row['value_num'], 70);
    });

    test('the server knows only private and family', () async {
      server.wrongOnPurpose = true;
      expect(
        await writer.addVital(
          draft('weight', 'kg', '70', visibility: 'all'),
          key: 'x',
        ),
        isNotNull,
      );
      expect(server.healthVitals, isEmpty);
    });
  });
}
