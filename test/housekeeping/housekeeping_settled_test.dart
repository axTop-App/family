import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/own_account.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/housekeeping/housekeeping.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/features/housekeeping/housekeeping_screen.dart';

import '../account/account_pages.dart';

/// A paid visit is an admin's: taking the payment back, changing and
/// deleting it go with the administration, as measured on 19.12.2026.
void main() {
  late AccountPages app;
  late int visit;
  final eight = DateTime.now().copyWith(hour: 8, minute: 15);
  final noon = DateTime.now().copyWith(hour: 12, minute: 30);
  const texts = (
    event: 'Haushaltshilfe: Maria',
    payment: 'Maria bezahlen',
    description: 'Besuch',
  );

  setUp(() {
    app = AccountPages(modules: const {'housekeeping': 'write'});
    final maria = app.server.addHousekeeper('Maria');
    visit = app.server.addHousekeepingVisit(
      maria,
      eight,
      checkOut: noon,
      paidAt: noon,
    );
  });

  Map<String, dynamic> row() => app.server.housekeepingVisits.single;

  HousekeepingWriter writer() =>
      app.container.read(housekeepingWriterProvider)!;

  Future<T> run<T>(WidgetTester tester, Future<T> Function() action) async {
    late T result;
    await tester.runAsync(() async => result = await action());
    return result;
  }

  /// What [action] threw, caught where it ran.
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

  HousekeepingVisit paid() => HousekeepingVisit(
    id: visit,
    workerId: 1,
    checkIn: eight,
    checkOut: noon,
    dailyRate: 80,
    extras: 0,
    total: 80,
    paidAt: noon,
  );

  testWidgets('the device may not touch a paid visit', (tester) async {
    await app.show(tester, const SizedBox());
    final ApiClient device = app.container.read(apiClientProvider)!;

    final listed = await run(tester, () => readHousekeepingRows(device));
    final state = housekeepingOf(listed);
    final shown = state.visits.single;
    expect(shown.paidAt, isNotNull);
    expect(shown.canEdit, isFalse);
    expect(shown.canDelete, isFalse);
    expect(shown.canMarkUnpaid, isFalse);

    final failure = await run(tester, () => writer().delete(visit));
    expect(failure, HousekeepingFailure.adminOnly);
    expect(app.server.housekeepingVisits, hasLength(1));
  });

  testWidgets('the payment is taken back with the administration', (
    tester,
  ) async {
    await app.show(tester, const SizedBox());

    final failure = await run(tester, () => writer().unpaySettled(visit));

    expect(failure, isNull);
    expect(row()['paid_at'], isNull);
    expect(
      app.server.requests,
      contains('POST /housekeeping/visits/$visit/unpay'),
    );
    // Read again by the device afterwards: the visit is open to pay.
    final shown = housekeepingOf(
      await run(tester, () => AreaStore(app.db).read(housekeepingArea)),
    ).visits.single;
    expect(shown.paidAt, isNull);
    expect(shown.canMarkPaid, isTrue);
  });

  testWidgets('a paid visit is changed and stays paid', (tester) async {
    await app.show(tester, const SizedBox());
    final day =
        '${eight.year}-${eight.month.toString().padLeft(2, '0')}-'
        '${eight.day.toString().padLeft(2, '0')}';

    final failure = await run(
      tester,
      () => writer().updateSettled(paid(), (
        date: day,
        originalDate: day,
        dailyRate: 90,
        minutes: null,
        extras: 5,
        receipt: null,
      ), texts),
    );

    expect(failure, isNull);
    expect(row()['daily_rate'], 90);
    expect(row()['extras'], 5);
    expect(row()['paid_at'], isNotNull);
    final sent = app.server.housekeepingEdits.single;
    expect(sent['original_date'], day);
    expect(sent['event_title'], 'Haushaltshilfe: Maria');
  });

  testWidgets('a paid visit is deleted', (tester) async {
    await app.show(tester, const SizedBox());

    final failure = await run(tester, () => writer().deleteSettled(visit));

    expect(failure, isNull);
    expect(app.server.housekeepingVisits, isEmpty);
  });

  testWidgets('without the administration nothing is sent', (tester) async {
    await app.show(tester, const SizedBox());
    await app.unlock.forget();
    expect(app.admin.stage, AdminStage.none);
    final before = app.server.requests.length;

    expect(
      await refusal(tester, () => writer().unpaySettled(visit)),
      isA<AccountException>().having(
        (e) => e.failure,
        'failure',
        AccountFailure.locked,
      ),
    );
    expect(row()['paid_at'], isNotNull);
    expect(
      app.server.requests.skip(before).where((r) => r.contains('/unpay')),
      isEmpty,
    );
  });

  testWidgets('what the server says about the visit is the visit\'s', (
    tester,
  ) async {
    await app.show(tester, const SizedBox());

    expect(
      await run(tester, () => writer().unpaySettled(99)),
      HousekeepingFailure.gone,
    );
    app.server.housekeepingAmounts = false;
    expect(
      await run(tester, () => writer().unpaySettled(visit)),
      HousekeepingFailure.amountsHidden,
    );
    expect(row()['paid_at'], isNotNull);
  });

  testWidgets('without the network the administration says so', (tester) async {
    await app.show(tester, const SizedBox());
    app.server.offline = true;

    expect(
      await refusal(tester, () => writer().unpaySettled(visit)),
      isA<AccountException>().having(
        (e) => e.failure,
        'failure',
        AccountFailure.offline,
      ),
    );
    app.server.offline = false;
    expect(row()['paid_at'], isNotNull);
  });
}
