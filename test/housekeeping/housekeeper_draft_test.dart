import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/housekeeping/housekeeper_draft.dart';
import 'package:yuvomi_mobile/core/housekeeping/housekeeping.dart';
import 'package:yuvomi_mobile/features/housekeeping/housekeeping_screen.dart';

import '../account/account_pages.dart';

/// Setting up and changing a help, with the administration, as measured
/// on 19.12.2026.
void main() {
  group('the draft', () {
    test('sends every field, empty ones as null', () {
      const draft = HousekeeperDraft(name: ' Maria ', dailyRate: 80);
      expect(draft.body(), {
        'display_name': 'Maria',
        'username': null,
        'phone': null,
        'email': null,
        'birth_date': null,
        'birth_year_unknown': false,
        'daily_rate': 80,
        'rate_type': 'daily',
        'hourly_rate': 0,
        'payment_schedule': 'monthly',
        'calendar_color': '#0891B2',
        'avatar_color': '#0891B2',
        'avatar_data': null,
        'notes': null,
      });
      expect(draft.body(id: 3)['id'], 3);
    });

    test('a birthday without its year goes in the year 2000', () {
      final draft = HousekeeperDraft(
        name: 'Maria',
        birthDate: DateTime(1987, 5, 4),
        yearUnknown: true,
      );
      expect(draft.body()['birth_date'], '2000-05-04');
      expect(draft.body()['birth_year_unknown'], true);
      expect(
        draft.copyWith(yearUnknown: false).body()['birth_date'],
        '1987-05-04',
      );
      expect(
        draft.copyWith(birthDate: () => null).body()['birth_year_unknown'],
        false,
      );
    });

    test('what the form checks before sending', () {
      expect(const HousekeeperDraft(name: '  ').nameMissing, isTrue);
      expect(const HousekeeperDraft(username: '').usernameInvalid, isFalse);
      expect(const HousekeeperDraft(username: 'jo').usernameInvalid, isTrue);
      expect(
        const HousekeeperDraft(username: 'maria.k').usernameInvalid,
        isFalse,
      );
      expect(
        const HousekeeperDraft(username: 'Jürgen').usernameInvalid,
        isTrue,
      );
    });

    test('a help as the device reads it', () {
      final worker = Housekeeper.of({
        'id': 2,
        'display_name': 'Jonas',
        'username': 'jonas.k',
        'avatar_color': '#34C759',
        'avatar_data': 'data:image/png;base64,AAAA',
        'phone': '0221 1',
        'email': 'j@example.org',
        'birth_date': '2000-05-04',
        'birth_year_unknown': true,
        'daily_rate': 0,
        'rate_type': 'hourly',
        'hourly_rate': 15.5,
        'payment_schedule': 'twice_monthly',
        'calendar_color': '#FF2D55',
        'notes': 'Schlüssel',
      })!;
      final draft = HousekeeperDraft.of(worker);
      expect(draft.username, 'jonas.k');
      expect(draft.birthDate, DateTime(2000, 5, 4));
      expect(draft.yearUnknown, isTrue);
      expect(draft.calendarColor, '#FF2D55');
      expect(draft.avatarColor, '#34C759');
      expect(draft.picture, 'data:image/png;base64,AAAA');
      expect(draft.hourly, isTrue);
      expect(draft.hourlyRate, 15.5);
      expect(draft.schedule, 'twice_monthly');
      expect(draft.hasMore, isTrue);
      expect(draft.body(id: 2)['birth_date'], '2000-05-04');
    });
  });

  group('with the administration', () {
    late AccountPages app;

    setUp(() => app = AccountPages(modules: const {'housekeeping': 'write'}));

    HousekeepingWriter writer() =>
        app.container.read(housekeepingWriterProvider)!;

    Future<T> run<T>(WidgetTester tester, Future<T> Function() action) async {
      late T result;
      await tester.runAsync(() async => result = await action());
      return result;
    }

    Future<Object?> refusal(
      WidgetTester tester,
      Future<Object?> Function() action,
    ) async {
      Object? error;
      await tester.runAsync(() async {
        try {
          await action();
        } catch (e) {
          error = e;
        }
      });
      return error;
    }

    testWidgets('a new help is set up and read again', (tester) async {
      await app.show(tester, const SizedBox());

      final problem = await run(
        tester,
        () => writer().saveWorker(
          const HousekeeperDraft(name: 'Jonas', dailyRate: 60),
        ),
      );

      expect(problem, isNull);
      final saved = app.server.housekeepers.single;
      expect(saved['display_name'], 'Jonas');
      // The server names the account after its number.
      expect(saved['username'], 'housekeeper_${saved['user_id']}');
      expect(app.server.housekeeperBodies.single, isNot(contains('id')));
      final rows = await run(
        tester,
        () => AreaStore(app.db).read(housekeepingArea),
      );
      expect([for (final w in housekeepingOf(rows).workers) w.name], ['Jonas']);
    });

    testWidgets('a help is changed; what is left out is cleared', (
      tester,
    ) async {
      final maria = app.server.addHousekeeper('Maria', phone: '0221 123');
      await app.show(tester, const SizedBox());

      final problem = await run(
        tester,
        () => writer().saveWorker(
          const HousekeeperDraft(name: 'Maria K', dailyRate: 90),
          id: maria,
        ),
      );

      expect(problem, isNull);
      final saved = app.server.housekeepers.single;
      expect(saved['display_name'], 'Maria K');
      expect(saved['daily_rate'], 90);
      expect(saved['phone'], isNull);
      expect(saved['username'], 'housekeeper_101');
      expect(app.server.housekeeperBodies.single['id'], maria);
    });

    testWidgets('the refusals about the help', (tester) async {
      final maria = app.server.addHousekeeper('Maria');
      await app.show(tester, const SizedBox());

      Future<WorkerProblem?> save(HousekeeperDraft draft, {int? id}) =>
          run(tester, () => writer().saveWorker(draft, id: id));

      expect(
        await save(const HousekeeperDraft(name: 'Jonas', username: 'ben')),
        WorkerProblem.usernameTaken,
      );
      expect(
        await save(const HousekeeperDraft(name: 'Jonas', username: 'jo')),
        WorkerProblem.usernameInvalid,
      );
      expect(
        await save(const HousekeeperDraft(name: 'Jonas'), id: 99),
        WorkerProblem.gone,
      );
      expect(
        await save(const HousekeeperDraft(name: 'Jonas', dailyRate: -1)),
        WorkerProblem.invalid,
      );
      expect(app.server.housekeepers.single['id'], maria);
    });

    testWidgets('without the administration nothing is sent', (tester) async {
      await app.show(tester, const SizedBox());
      await app.unlock.forget();
      expect(app.admin.stage, AdminStage.none);

      expect(
        await refusal(
          tester,
          () => writer().saveWorker(const HousekeeperDraft(name: 'Jonas')),
        ),
        isA<AccountException>().having(
          (e) => e.failure,
          'failure',
          AccountFailure.locked,
        ),
      );
      expect(app.server.housekeeperBodies, isEmpty);
    });

    testWidgets('the device itself is refused', (tester) async {
      await app.show(tester, const SizedBox());
      final device = app.container.read(housekeepingWriterProvider)!.api;

      final error = await refusal(
        tester,
        () => device.post('/housekeeping/worker', body: {'display_name': 'J'}),
      );

      expect('$error', contains('device_credential'));
      expect(app.server.housekeepers, isEmpty);
    });
  });
}
