import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// The image of the Yuvomi server the fake is measured against; another one
/// with `YUVOMI_IMAGE`.
final image =
    Platform.environment['YUVOMI_IMAGE'] ?? 'ghcr.io/ulsklyc/yuvomi:2.104.0';

/// What an answer says, taken apart: JSON where the server sends JSON.
class Answer {
  Answer(http.Response response)
    : status = response.statusCode,
      contentType = (response.headers['content-type'] ?? '')
          .split(';')
          .first
          .trim(),
      headers = response.headers,
      text = utf8.decode(response.bodyBytes, allowMalformed: true),
      size = response.bodyBytes.length;

  final int status;
  final String contentType;
  final Map<String, String> headers;
  final String text;
  final int size;

  Object? get json {
    if (text.isEmpty) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  bool get isJson => contentType == 'application/json';
}

/// One of the two servers, asked the same way: as the device of Ben or Ada
/// (`ben`, `ada`), as a browser either signed in with (`benweb`, `admin`),
/// as a display on the wall once it paired (`wall`), as nobody (`nobody`),
/// or as the browser of Ada that kept an old token against forged requests
/// (`stale`).
class Side {
  Side(this.client, this.base);

  final http.Client client;
  final String base;
  final credentials = <String, String>{};
  final cookies = <String, String>{};
  final csrf = <String, String>{};
  int _asked = 0;

  Future<Answer> send(
    String actor,
    String method,
    String path, {
    String? body,
    String? key,
  }) async {
    final request = http.Request(method, Uri.parse('$base$path'))
      ..followRedirects = false;
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.bodyBytes = utf8.encode(body);
    }
    if (key != null) request.headers['Idempotency-Key'] = key;
    // The server slows down an address that asks more than 300 times a
    // minute; each 200 requests come from another one.
    request.headers['X-Forwarded-For'] = '10.9.${_asked++ ~/ 200}.1';
    if (credentials[actor] case final credential?) {
      request.headers['Authorization'] = 'Bearer $credential';
    }
    if (cookies[actor == 'stale' ? 'admin' : actor] case final cookie?) {
      request.headers['Cookie'] = cookie;
    }
    if (actor == 'stale') {
      request.headers['X-CSRF-Token'] = 'veraltet';
    } else if (method != 'GET' && csrf[actor] != null) {
      request.headers['X-CSRF-Token'] = csrf[actor]!;
    }
    final response = await http.Response.fromStream(await client.send(request));
    if (response.headers['set-cookie'] case final set? when actor != 'nobody') {
      final kept = {
        for (final pair in (cookies[actor] ?? '').split('; '))
          if (pair.isNotEmpty) pair.split('=').first: pair,
        for (final match in RegExp(r'(yuvomi[\w.-]*)=[^;,]+').allMatches(set))
          match[1]!: match[0]!,
      };
      cookies[actor] = kept.values.join('; ');
    }
    final answer = Answer(response);
    if (answer.json case {'csrfToken': final String token}) csrf[actor] = token;
    return answer;
  }

  /// Signs [actor] in with the password, as a browser does.
  Future<Answer> signIn(String actor, String user, String password) => send(
    actor,
    'POST',
    '/auth/login',
    body: jsonEncode({'username': user, 'password': password}),
  );
}

/// A fresh Yuvomi server in a container of its own, thrown away afterwards:
/// Ada runs the household, Ben is a member, both have a device and a
/// browser.
class RealServer {
  RealServer._(this.container, this.side);

  final String container;
  final Side side;

  /// [env] is set besides what every server here is started with, and
  /// instead of it.
  static Future<RealServer> start(
    String name, [
    Map<String, String> env = const {},
  ]) async {
    final container = 'yuvomi-nachbau-$name';
    await Process.run('docker', ['rm', '-fv', container]);
    final run = await Process.run('docker', [
      'run', '-d', '--name', container, '-p', '127.0.0.1::3000', //
      for (final MapEntry(:key, :value) in {
        'TZ': 'Europe/Berlin',
        'SESSION_SECURE': 'false',
        'TRUST_PROXY': '1',
        // Without it the server sends no link to reset a password.
        'BASE_URL': 'https://yuvomi.test',
        'RATE_LIMIT_MAX_ATTEMPTS': '1000',
        'RECIPE_PROVIDER_ALLOW_PRIVATE_NETWORK': 'true',
        'ICS_SUBSCRIPTION_ALLOW_PRIVATE_NETWORK': 'true',
        'NOTIFICATION_ALLOW_PRIVATE_NETWORK': 'true',
        'WASTE_SOURCE_ALLOW_PRIVATE_NETWORK': 'true',
        'DOCUMENT_STORAGE_WEBDAV_ALLOW_PRIVATE_NETWORK': 'true',
        ...env,
      }.entries) ...['-e', '$key=$value'],
      image,
    ]);
    if (run.exitCode != 0) throw StateError('docker: ${run.stderr}');
    final port = await Process.run('docker', ['port', container, '3000']);
    final at = '${port.stdout}'.trim().split('\n').first.split(':').last;
    final side = Side(IOClient(HttpClient()), 'http://127.0.0.1:$at/api/v1');
    for (var i = 0; ; i++) {
      try {
        await side.send('nobody', 'GET', '/health');
        break;
      } on Object {
        if (i > 150) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
    final server = RealServer._(container, side);
    await server._household();
    return server;
  }

  Future<void> _household() async {
    Future<Answer> ok(Future<Answer> asked) async {
      final answer = await asked;
      if (answer.status >= 300) {
        throw StateError('Setup: ${answer.status} ${answer.text}');
      }
      return answer;
    }

    const adas = 'ada-passwort-123';
    const bens = 'ben-passwort-123';
    await ok(
      side.send(
        'nobody',
        'POST',
        '/auth/setup',
        body: jsonEncode({
          'username': 'ada',
          'display_name': 'Ada',
          'password': adas,
        }),
      ),
    );
    await ok(side.signIn('admin', 'ada', adas));
    await ok(
      side.send(
        'admin',
        'POST',
        '/auth/users',
        body: jsonEncode({
          'username': 'ben',
          'display_name': 'Ben',
          'password': bens,
          'role': 'member',
        }),
      ),
    );
    await ok(side.signIn('benweb', 'ben', bens));
    await ok(
      side.send(
        'admin',
        'PUT',
        '/preferences',
        body: jsonEncode({'disabled_modules': <String>[]}),
      ),
    );
    for (final (web, device) in [('admin', 'ada'), ('benweb', 'ben')]) {
      final made = await ok(
        side.send(
          web,
          'POST',
          '/auth/devices',
          body: jsonEncode({
            'name': 'Pixel',
            'platform': 'android',
            'device_id': 'vergleich-$device',
          }),
        ),
      );
      side.credentials[device] =
          (made.json! as Map<String, dynamic>)['credential'] as String;
    }
  }

  Future<void> stop() async {
    side.client.close();
    await Process.run('docker', ['rm', '-fv', container]);
  }
}

/// The codes an authenticator app shows for [secret] now (`totp`), one
/// step before (`totp-1`) and one after (`totp+1`): the server takes each
/// step once.
Future<Map<String, Object?>> codesOf(String secret) async {
  final run = await Process.run('python3', ['-c', _codes, secret]);
  final codes = '${run.stdout}'.trim().split(' ');
  if (codes.length != 3) throw StateError('Keine Codes: ${run.stderr}');
  return {'totp-1': codes[0], 'totp': codes[1], 'totp+1': codes[2]};
}

const _codes = '''
import base64, hashlib, hmac, struct, sys, time
key = base64.b32decode(sys.argv[1] + '=' * (-len(sys.argv[1]) % 8))
def code(step):
    d = hmac.new(key, struct.pack('>Q', step), hashlib.sha1).digest()
    at = d[-1] & 15
    return '%06d' % ((struct.unpack('>I', d[at:at + 4])[0] & 0x7fffffff) % 1000000)
now = int(time.time()) // 30
print(code(now - 1), code(now), code(now + 1))
''';

/// The token of the link to reset a password in the newest mail the server
/// sent; the stand-in for the mail server keeps each in a file.
Future<String> tokenFromMail() async {
  final box = Directory('../../../yuvomi/werkzeuge/.zustand/mails');
  for (var i = 0; i < 50; i++) {
    final files = [
      for (final file in box.listSync())
        if (file is File) file,
    ]..sort((a, b) => b.path.compareTo(a.path));
    final text = files.isEmpty
        ? ''
        : files.first.readAsStringSync().replaceAll('=\n', '');
    final found = RegExp(r'reset-password\?token=(?:3D)?([\w-]+)')
        .firstMatch(text);
    if (found != null) return found[1]!;
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  throw StateError('No mail with a reset link in ${box.path}');
}
