import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../support/compare/probe.dart';
import '../support/compare/scenario.dart';
import '../support/fake_server.dart';
import '../support/server_schema.dart';
import '../support/settings_rules.dart';

/// What the fake takes from the real server to refuse as it does: the
/// schemas of the requests, the rights at the routes, the rules of the
/// settings; and how the comparison makes requests to be refused.
void main() {
  group('the schema', () {
    final schema = ServerSchema.read();
    List<String> broken(
      String route,
      String body, [
      Map<String, List<String>> query = const {},
    ]) {
      final [method, path] = route.split(' ');
      return [
        for (final field in schema.refusalOf(method, path, query, body))
          '${field.path} ${field.rule}',
      ];
    }

    test('takes what the app sends', () {
      expect(broken('POST /shopping', '{"name":"Woche"}'), isEmpty);
      expect(broken('GET /tasks/7', ''), isEmpty);
    });

    test('names the field and the rule that is broken', () {
      expect(broken('POST /shopping', '{"name":7}'), ['body/name type']);
      expect(broken('PATCH /health/activities/7', '{"type":"${'x' * 51}"}'), [
        'body/type maxLength',
      ]);
      expect(broken('POST /shopping', '{}'), ['body/name required']);
      expect(broken('POST /shopping', ''), ['body required']);
    });

    test('an id of the path is written in digits only', () {
      expect(broken('GET /tasks/x', ''), ['path/id type']);
    });

    test('a day has to be one', () {
      expect(
        broken('GET /health/fasting', '', {
          'from': ['2026-02-30'],
        }),
        ['query/from format'],
      );
      expect(
        broken('GET /health/fasting', '', {
          'from': ['2028-02-29'],
        }),
        isEmpty,
      );
    });

    test('a route nobody measured is let through', () {
      expect(broken('POST /gibt/es/nicht', '{"a":1}'), isEmpty);
    });

    test('names the areas a route asks for', () {
      expect(schema.rightsOf('POST', '/shopping')?.writes, ['shopping']);
      expect(schema.rightsOf('GET', '/shopping')?.modules, ['shopping']);
      expect(
        schema.rightsOf('GET', '/auth/invites')?.browser,
        'admin_required',
      );
    });
  });

  group('the fake', () {
    test('refuses what the server would not take', () async {
      // The switch says that this test means it.
      final server = FakeServer()..wrongOnPurpose = true;
      final answer = await server.client.post(
        Uri.parse('https://yuvomi.test/api/v1/shopping'),
        headers: {
          'Authorization': 'Bearer ${server.credential}',
          'Content-Type': 'application/json',
        },
        body: '{"name":7}',
      );
      expect(answer.statusCode, 400);
      expect(answer.body, contains('"path":"body/name"'));
    });

    test('takes the rights the administration set', () async {
      final server = FakeServer();
      server.memberRights[server.userId] = {
        'modules': {'shopping': 'read', 'health': 'none', 'calendar': 'none'},
        'capabilities': {'notes_edit_others': 'none'},
      };
      server.takeRights();
      Future<http.Response> ask(String method, String path) async {
        final request =
            http.Request(method, Uri.parse('https://yuvomi.test/api/v1$path'))
              ..headers['Authorization'] = 'Bearer ${server.credential}'
              ..headers['Content-Type'] = 'application/json';
        if (method == 'POST') request.body = '{"name":"Woche"}';
        return http.Response.fromStream(await server.client.send(request));
      }

      expect((await ask('GET', '/shopping')).statusCode, 200);
      expect(
        (await ask('POST', '/shopping')).body,
        contains('module_read_only'),
      );
      expect(
        (await ask('GET', '/health/vitals')).body,
        contains('module_access_denied'),
      );
      expect(server.calendar, 'none');
      expect(server.notesEditOthers, isFalse);
      expect(server.inventoryEditOthers, isTrue);

      // Without an entry of their own the role decides.
      server.memberRights.clear();
      server.takeRights();
      expect((await ask('GET', '/health/vitals')).statusCode, 200);
      expect(server.notesEditOthers, isTrue);
    });
  });

  group('settingsRefusal', () {
    test('lets good values pass', () {
      expect(
        settingsRefusal({
          'currency': 'EUR',
          'timezone': 'Europe/Berlin',
          'region': 'de-DE',
          'calendar_default_duration': 60,
          'calendar_default_target': 'caldav:3|https://a.example/cal',
          'holiday_country': null,
        }),
        isNull,
      );
    });

    test('says the sentence of the server', () {
      final wrong = {
        {'timezone': 'Mars/Nord'}:
            'Invalid time zone. Expected an IANA zone such as '
            '"Europe/Berlin".',
        {'calendar_default_duration': 4}:
            'calendar_default_duration must be an integer between 5 and 1440',
        {'visible_meal_types': <String>[]}:
            'At least one meal type must be active.',
        {
          'calendar_default_reminders': [7],
        }: 'calendar_default_reminders: allowed offsets (minutes): '
            '0, 15, 60, 1440, 2880, 10080, 20160.',
        {'holiday_public_color': 'rot'}:
            'holiday_public_color must be a valid hex color (e.g. #FF3B30).',
        {'weather_lat': 91}: 'Invalid latitude (-90 to 90).',
        {
          'weather_user': {'lat': 1, 'lon': 2, 'units': 'kelvin'},
        }: 'Invalid unit. Allowed: metric, imperial',
        {
          'meal_type_names': {'lunch': 'x' * 41},
        }: 'meal_type_names.lunch may be at most 40 characters long.',
        {'tasks_default_target': 'google:1'}:
            'tasks_default_target: expected "caldav:<accountId>|<url>".',
      };
      for (final MapEntry(key: body, value: sentence) in wrong.entries) {
        expect(settingsRefusal(body), sentence, reason: '$body');
      }
    });

    test('of several wrong values the first in the order of the server', () {
      expect(
        settingsRefusal({'timezone': 'x', 'visible_meal_types': 1}),
        'visible_meal_types must be an array.',
      );
    });
  });

  group('probesOf', () {
    List<Probe> probes(String line) =>
        probesOf(readScenario(line).steps.single);
    List<String> names(String line) => [for (final p in probes(line)) p.what];

    test(
      'asks for something unknown, without a sign-in and without a body',
      () {
        expect(names('ben PATCH /tasks/{task}/status {"status":"done"}'), [
          'ohne Anmeldung',
          'unbekannt: {task}',
          'ohne Inhalt',
          'leerer Inhalt',
          'ohne status',
          'status=null',
          'status leer',
          'status=???',
          'noch einmal',
        ]);
        expect(names('ben GET /tasks/{task}'), [
          'ohne Anmeldung',
          'unbekannt: {task}',
        ]);
      },
    );

    test('changes one thing and leaves the rest', () {
      final all = probes('ben POST /pantry {"name":"Mehl","list_id":4}');
      final unknown = all.singleWhere((p) => p.what == 'list_id unbekannt');
      expect(
        unknown.body!('{"name":"Mehl","list_id":4}'),
        '{"name":"Mehl","list_id":$nobodysId}',
      );
      final gone = probes('ben GET /tasks/{task}?all=1')
          .singleWhere((p) => p.what.startsWith('unbekannt'));
      expect(gone.path!('/tasks/7?all=1'), '/tasks/$nobodysId?all=1');
    });

    test('does not sign the one out who asks', () {
      expect(names('ben POST /auth/logout {}'), ['ohne Anmeldung']);
      expect(
        names('admin POST /auth/devices/pairing-code'),
        isNot(contains('noch einmal')),
      );
    });
  });

  test('a scenario sets up the server and makes long texts', () {
    final read = readScenario('''
env SSO_ONLY=true=1
ben POST /tasks {"title":"{x201}"} !400
''');
    expect(read.env, {'SSO_ONLY': 'true=1'});
    final step = read.steps.single;
    expect(step.status, 400);
    final now = DateTime(2026, 12, 23);
    expect(fill(step.body!, const {}, now), '{"title":"${'x' * 201}"}');
    expect(fill('{rows2}', const {}, now), '2026-01-01,2026-01-03\n' * 2);
  });
}
