import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/calendar/calendar_reader.dart';
import 'package:yuvomi_mobile/core/db/database.dart';

import '../support/fake_server.dart';

/// A month the device does not keep, read when a person turns to it.
void main() {
  late FakeServer server;
  late ApiClient api;

  setUp(() {
    server = FakeServer()..clock = () => DateTime.utc(2026, 11, 25, 12);
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
  });

  test('asks for that month, a day more on both sides', () async {
    await loadMonth(api, 2026, 8);
    expect(server.queries['GET /calendar'], {
      'from': '2026-07-31',
      'to': '2026-09-01',
    });

    await loadMonth(api, 2028, 2);
    expect(server.queries['GET /calendar'], {
      'from': '2028-01-31',
      'to': '2028-03-01',
    });
  });

  test('answers the appointments of the month and none of the earlier '
      'ones without an end', () async {
    server
      ..addEvent('Im Mai', '2026-05-04T09:00')
      ..addEvent('Sommerfest', '2026-08-15T15:00', end: '2026-08-15T22:00')
      ..addEvent('Ferien', '2026-07-20', end: '2026-08-28', allDay: true)
      ..addEvent('Ohne Ende im August', '2026-08-03T10:00')
      ..addEvent('Im Herbst', '2026-10-01T10:00');

    final rows = await loadMonth(api, 2026, 8);

    expect([
      for (final r in rows) r.title,
    ], unorderedEquals(['Sommerfest', 'Ferien', 'Ohne Ende im August']));
  });

  test('stores nothing', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    server.addEvent('Sommerfest', '2026-08-15T15:00');

    expect(await loadMonth(api, 2026, 8), hasLength(1));

    expect(await db.select(db.calendarEvents).get(), isEmpty);
    expect(await db.select(db.meta).get(), isEmpty);
  });

  test('fails without a connection', () async {
    server.offline = true;
    await expectLater(
      loadMonth(api, 2026, 8),
      throwsA(
        isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.network),
      ),
    );
  });

  test('fails when the server reports an error', () async {
    server.failures.add((method: 'GET', path: '/calendar', status: 500));
    await expectLater(
      loadMonth(api, 2026, 8),
      throwsA(
        isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.server),
      ),
    );
  });

  test('fails with a refusal for an account without the calendar', () async {
    server.calendar = 'none';
    await expectLater(
      loadMonth(api, 2026, 8),
      throwsA(
        isA<ApiException>().having(
          (e) => e.kind,
          'kind',
          ApiErrorKind.forbidden,
        ),
      ),
    );
  });
}
