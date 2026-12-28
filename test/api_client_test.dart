import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';

/// What a request that got no answer tells the app. These tests talk to
/// real sockets on this machine, because the difference lies in how a
/// connection fails.
void main() {
  Future<ApiException> failureOf(Future<Object?> request) async {
    try {
      await request;
    } on ApiException catch (e) {
      return e;
    }
    fail('the request went through');
  }

  test('on a device without a network it fails at once, and nothing was '
      'sent', () async {
    var tried = 0;
    final api = ApiClient(
      server: Uri.parse('http://yuvomi.test'),
      httpClient: MockClient((_) async {
        tried++;
        return http.Response('{}', 200);
      }),
      hasNetwork: () async => false,
    );
    final error = await failureOf(api.post('/tasks', body: {'title': 'X'}));
    api.close();

    expect(error.kind, ApiErrorKind.network);
    expect(error.maybeDelivered, isFalse);
    expect(tried, 0);
  });

  group('a request without an answer', () {
    test(
      'to a server that does not take the connection was never sent',
      () async {
        // A port nothing listens on: bound once to find it, then closed.
        final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final port = socket.port;
        await socket.close();

        final api = ApiClient(server: Uri.parse('http://127.0.0.1:$port'));
        final error = await failureOf(
          api.post('/calendar', body: {'title': 'Zahnarzt'}),
        );
        api.close();

        expect(error.kind, ApiErrorKind.network);
        expect(error.maybeDelivered, isFalse);
      },
    );

    test('to a host there is no way to was never sent', () async {
      final api = ApiClient(
        server: Uri.parse('http://yuvomi.invalid'),
        timeout: const Duration(seconds: 5),
      );
      final error = await failureOf(api.get('/calendar'));
      api.close();

      expect(error.kind, ApiErrorKind.network);
      expect(error.maybeDelivered, isFalse);
    });

    test('to a server that takes the request and hangs up may have taken '
        'effect', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final received = Completer<String>();
      server.listen((socket) {
        final bytes = <int>[];
        socket.listen((chunk) {
          bytes.addAll(chunk);
          final text = utf8.decode(bytes, allowMalformed: true);
          // The whole request is here once its body is.
          if (text.contains('Zahnarzt') && !received.isCompleted) {
            received.complete(text);
            socket.destroy();
          }
        }, onError: (_) {});
      });

      final api = ApiClient(
        server: Uri.parse('http://127.0.0.1:${server.port}'),
      );
      final error = await failureOf(
        api.post('/calendar', body: {'title': 'Zahnarzt'}),
      );
      api.close();
      await server.close();

      expect(await received.future, startsWith('POST /api/v1/calendar'));
      expect(error.kind, ApiErrorKind.network);
      expect(error.maybeDelivered, isTrue);
    });

    test('to a server that takes the request and stays silent may have '
        'taken effect', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final sockets = <Socket>[];
      server.listen((socket) {
        sockets.add(socket);
        socket.listen((_) {}, onError: (_) {});
      });

      final api = ApiClient(
        server: Uri.parse('http://127.0.0.1:${server.port}'),
        timeout: const Duration(milliseconds: 300),
      );
      final error = await failureOf(
        api.post('/calendar', body: {'title': 'Zahnarzt'}),
      );
      api.close();
      for (final socket in sockets) {
        socket.destroy();
      }
      await server.close();

      expect(error.kind, ApiErrorKind.network);
      expect(error.message, 'timeout');
      expect(error.maybeDelivered, isTrue);
    });
  });

  group('a file', () {
    ApiClient client(http.Response answer) => ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'device',
      httpClient: MockClient((request) async {
        expect(request.headers['Authorization'], 'Bearer device');
        expect(request.url.path, '/api/v1/documents/1/download');
        return answer;
      }),
    );

    test('is answered with as it is, also where it is no JSON', () async {
      final bytes = await client(
        http.Response.bytes([37, 80, 68, 70, 0, 255], 200),
      ).getBytes('/documents/1/download');

      expect(bytes, [37, 80, 68, 70, 0, 255]);
    });

    test('that the server refuses fails like every other call', () async {
      final error = await failureOf(
        client(
          http.Response(
            jsonEncode({'error': 'Document not found.', 'code': 404}),
            404,
          ),
        ).getBytes('/documents/1/download'),
      );

      expect(error.kind, ApiErrorKind.notFound);
      expect(error.message, 'Document not found.');
    });
  });

  group('a request that may be repeated', () {
    late http.Request sent;
    ApiClient recording() => ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'c',
      httpClient: MockClient((request) async {
        sent = request;
        return http.Response(
          '{"data":{"id":1}}',
          201,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    test('carries the key it was given', () async {
      await recording().post(
        '/rewards/redemptions',
        body: {'catalog_id': 3},
        idempotencyKey: 'f3b6c1d2-0000-4000-8000-000000000001',
      );

      expect(
        sent.headers['Idempotency-Key'],
        'f3b6c1d2-0000-4000-8000-000000000001',
      );
      expect(sent.headers['Authorization'], 'Bearer c');
      expect(jsonDecode(sent.body), {'catalog_id': 3});
    });

    test('carries none without one', () async {
      await recording().post('/rewards/redemptions', body: {'catalog_id': 3});

      expect(sent.headers.containsKey('Idempotency-Key'), isFalse);
      expect(sent.headers.keys.map((k) => k.toLowerCase()), [
        'accept',
        'user-agent',
        'authorization',
        'content-type',
      ]);
    });
  });

  test('every request names the app and its platform, nothing more', () async {
    final sent = <http.Request>[];
    final api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      httpClient: MockClient((request) async {
        sent.add(request);
        return http.Response(
          '{"data":{}}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await api.get('/version');
    await api.patch('/auth/me/password', body: const {'new_password': 'x'});

    // The server reads "Android" out of it for its history of changed
    // sign-in methods (server/services/sign-in-changes.js).
    expect(sent.map((request) => request.headers['User-Agent']), [
      'YuvomiMobile/0.1 (Android)',
      'YuvomiMobile/0.1 (Android)',
    ]);
  });

  group('an answer that refuses', () {
    ApiClient answering(int status, Map<String, dynamic> body) => ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'c',
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode(body),
          status,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );

    test('with 409 names what the request collides with and how many '
        'changed occurrences are concerned', () async {
      final error = await failureOf(
        answering(409, {
          'error': 'This change needs a current confirmation.',
          'code': 409,
          'conflict': 'calendar_override_orphans',
          'orphaned_override_count': 2,
        }).put('/calendar/26', body: {'start_datetime': '2026-12-08T18:00'}),
      );
      expect(error.kind, ApiErrorKind.rejected);
      expect(error.statusCode, 409);
      expect(error.conflict, 'calendar_override_orphans');
      expect(error.orphanedOverrides, 2);
      expect(error.reason, isNull);
      expect(error.maybeDelivered, isFalse);
    });

    test('without those details carries none', () async {
      final error = await failureOf(
        answering(400, {
          'error': 'An assigned person no longer exists.',
          'code': 400,
        }).post('/calendar', body: {}),
      );
      expect(error.conflict, isNull);
      expect(error.orphanedOverrides, isNull);
      expect(error.reason, isNull);
      expect(error.detail, isNull);
      expect(error.fieldPaths, isEmpty);
      expect(error.message, 'An assigned person no longer exists.');
    });

    test('that does not match the schema names the fields', () async {
      final error = await failureOf(
        answering(400, {
          'error': 'The request does not match the documented schema.',
          'code': 400,
          'reason': 'validation',
          'fields': [
            {'path': 'body/unit', 'rule': 'enum'},
            {'path': 'body/quantity', 'rule': 'minimum'},
            'kaputt',
          ],
        }).post('/pantry', body: {}),
      );
      expect(error.reason, 'validation');
      expect(error.fieldPaths, ['body/unit', 'body/quantity']);
    });

    test('for a foreign server names its class', () async {
      final error = await failureOf(
        answering(502, {
          'error':
              'The CalDAV server refused the request or could not be '
              'reached.',
          'code': 502,
          'reason': 'remote_auth_failed',
          'detail': 'HTTP 401',
        }).post('/calendar/caldav/accounts', body: {}),
      );
      expect(error.kind, ApiErrorKind.server);
      expect(error.reason, 'remote_auth_failed');
      expect(error.detail, 'HTTP 401');
    });
  });

  group('a sign-in that is carried by a cookie', () {
    test('can be read after signing in and put back into another '
        'client', () async {
      final seen = <http.Request>[];
      http.Client server() => MockClient((request) async {
        seen.add(request);
        return http.Response(
          '{}',
          200,
          headers: {
            if (request.url.path.endsWith('/auth/login'))
              'set-cookie':
                  'yuvomi.sid=s%3Aabc.def; Path=/; HttpOnly, '
                  'csrf-token=t1; Path=/',
          },
        );
      });
      final first = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        httpClient: server(),
      );
      expect(first.cookie('yuvomi.sid'), isNull);
      await first.post('/auth/login', body: {});
      final kept = first.cookie('yuvomi.sid');
      expect(kept, 's%3Aabc.def');

      final second =
          ApiClient(
              server: Uri.parse('https://yuvomi.test'),
              httpClient: server(),
            )
            ..setCookie('yuvomi.sid', kept!)
            ..csrfToken = 't1';
      await second.get('/auth/me');
      await second.post('/auth/logout');

      expect(seen[1].headers['Cookie'], 'yuvomi.sid=s%3Aabc.def');
      expect(seen[1].headers['X-CSRF-Token'], isNull);
      expect(seen[2].headers['Cookie'], 'yuvomi.sid=s%3Aabc.def');
      expect(seen[2].headers['X-CSRF-Token'], 't1');
    });

    test('is not sent beside the credential of a device', () async {
      late http.Request seen;
      final api = ApiClient(
        server: Uri.parse('https://yuvomi.test'),
        credential: 'device',
        httpClient: MockClient((request) async {
          seen = request;
          return http.Response('{}', 200);
        }),
      )..setCookie('yuvomi.sid', 'abc');

      await api.get('/auth/me');

      expect(seen.headers['Cookie'], isNull);
      expect(seen.headers['Authorization'], 'Bearer device');
    });
  });
}
