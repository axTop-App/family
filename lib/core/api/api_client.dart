import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'api_exception.dart';

const _defaultTimeout = Duration(seconds: 20);

/// How the app names itself to the server. The platform is in it because the
/// server reads the kind of device from it where it records a change of a
/// sign-in method; neither the model nor the version of Android is.
const userAgent = 'YuvomiMobile/0.1 (Android)';

/// Talks to `/api/v1` of one Yuvomi server.
///
/// With a [credential] every request is sent as `Authorization: Bearer`.
/// Without one the client keeps the cookies the server sets, which is what
/// the password sign-in needs until it has been exchanged for a device
/// credential.
///
/// A wall display ([display]) holds its credential as the cookie
/// [displayCookie], the only way the server takes it. It keeps the other
/// cookies the server sets beside it and sends the token against forged
/// requests with every change, as a browser on the tablet does.
class ApiClient {
  ApiClient({
    required this.server,
    this.credential,
    this.display = false,
    http.Client? httpClient,
    this.timeout = _defaultTimeout,
    this.hasNetwork,
  }) : _http = httpClient ?? http.Client();

  /// Origin of the server, for example `https://yuvomi.example.org`.
  final Uri server;
  final String? credential;

  /// Whether [credential] is that of a paired wall display.
  final bool display;
  final http.Client _http;

  /// How long a request may take before it counts as unanswered.
  final Duration timeout;

  /// Says whether the device has a network; asked before every request.
  final Future<bool> Function()? hasNetwork;
  final Map<String, String> _cookies = {};

  /// Sent as `X-CSRF-Token` on cookie requests once a sign-in returned it.
  String? csrfToken;

  /// What the server set as the cookie [name]; `null` for none. A sign-in
  /// that is to outlive this client is kept as its cookie.
  String? cookie(String name) => _cookies[name];

  /// Puts a cookie kept from an earlier sign-in back. It only counts
  /// without a [credential].
  void setCookie(String name, String value) => _cookies[name] = value;

  Uri uri(String path, [Map<String, dynamic>? query]) {
    final base = server.path.endsWith('/')
        ? server.path.substring(0, server.path.length - 1)
        : server.path;
    final cleaned = <String, dynamic>{};
    query?.forEach((key, value) {
      if (value == null) return;
      cleaned[key] = value is Iterable
          ? value.map((e) => '$e').toList()
          : '$value';
    });
    return server.replace(
      path: '$base/api/v1$path',
      queryParameters: cleaned.isEmpty ? null : cleaned,
    );
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send('GET', uri(path, query));

  /// With an [idempotencyKey] the server carries the request out once: the
  /// same key with the same [body] answers what the first try answered,
  /// for 24 hours, instead of doing it a second time. An answer that the
  /// server itself may take long to give is awaited for [within].
  Future<dynamic> post(
    String path, {
    Object? body,
    String? idempotencyKey,
    Duration? within,
  }) => _send(
    'POST',
    uri(path),
    body: body,
    idempotencyKey: idempotencyKey,
    within: within,
  );

  Future<dynamic> put(
    String path, {
    Object? body,
    Map<String, dynamic>? query,
  }) => _send('PUT', uri(path, query), body: body);

  Future<dynamic> patch(String path, {Object? body}) =>
      _send('PATCH', uri(path), body: body);

  Future<dynamic> delete(
    String path, {
    Object? body,
    Map<String, dynamic>? query,
  }) => _send('DELETE', uri(path, query), body: body);

  /// The content of what [path] answers, as it is: a file. The same
  /// failures as every other call; the answer may take [within] to arrive.
  Future<Uint8List> getBytes(
    String path, {
    Map<String, dynamic>? query,
    Duration within = const Duration(minutes: 2),
  }) async {
    final response = await _exchange(
      'GET',
      uri(path, query),
      accept: '*/*',
      within: within,
    );
    return response.bodyBytes;
  }

  Future<dynamic> _send(
    String method,
    Uri url, {
    Object? body,
    String? idempotencyKey,
    Duration? within,
  }) async {
    final response = await _exchange(
      method,
      url,
      body: body,
      idempotencyKey: idempotencyKey,
      within: within,
    );
    final decoded = _decode(response);
    if (decoded == _notJson) {
      throw ApiException(
        ApiErrorKind.protocol,
        statusCode: response.statusCode,
        message: 'not JSON',
      );
    }
    return decoded;
  }

  /// Sends a request and answers with what came back where the server
  /// carried it out; every other answer is thrown as what it means.
  Future<http.Response> _exchange(
    String method,
    Uri url, {
    Object? body,
    String? idempotencyKey,
    String accept = 'application/json',
    Duration? within,
    bool again = false,
  }) async {
    final credential = this.credential;
    final asDisplay = display && credential != null;
    // The token against forged requests comes with any answer; a display
    // that has none yet asks for one before its first change.
    if (asDisplay && method != 'GET' && csrfToken == null) {
      await _exchange('GET', uri('/auth/me'));
    }
    if (hasNetwork case final ask? when !await ask()) {
      // Nothing left the device.
      throw const ApiException(ApiErrorKind.network, message: 'no network');
    }
    final timeout = within ?? this.timeout;
    final request = http.Request(method, url);
    request.headers['Accept'] = accept;
    request.headers['User-Agent'] = userAgent;
    if (idempotencyKey != null) {
      request.headers['Idempotency-Key'] = idempotencyKey;
    }
    if (credential != null && !asDisplay) {
      request.headers['Authorization'] = 'Bearer $credential';
    } else {
      final cookies = {
        if (asDisplay) displayCookie: credential,
        for (final entry in _cookies.entries)
          if (!asDisplay || entry.key != displayCookie) entry.key: entry.value,
      };
      if (cookies.isNotEmpty) {
        request.headers['Cookie'] = cookies.entries
            .map((e) => '${e.key}=${e.value}')
            .join('; ');
      }
      final csrf = csrfToken;
      if (csrf != null && method != 'GET') {
        request.headers['X-CSRF-Token'] = csrf;
      }
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      final streamed = await _http.send(request).timeout(timeout);
      response = await http.Response.fromStream(streamed).timeout(timeout);
    } on TimeoutException {
      // The request may be with the server; only the answer is missing.
      throw const ApiException(
        ApiErrorKind.network,
        message: 'timeout',
        maybeDelivered: true,
      );
    } on SocketException catch (e) {
      throw ApiException(
        ApiErrorKind.network,
        message: e.message,
        maybeDelivered: _brokeOffLate(e),
      );
    } on HandshakeException catch (e) {
      // No secure connection came about, so nothing was sent over it.
      throw ApiException(ApiErrorKind.network, message: e.message);
    } on http.ClientException catch (e) {
      // The connection was there and closed before the answer was read.
      throw ApiException(
        ApiErrorKind.network,
        message: e.message,
        maybeDelivered: true,
      );
    }

    if (credential == null || asDisplay) _rememberCookies(response);
    if (asDisplay) {
      final token = response.headers['x-csrf-token'];
      if (token != null && token.isNotEmpty) csrfToken = token;
    }

    final status = response.statusCode;
    if (status >= 200 && status < 300) return response;
    final decoded = _decode(response);

    final map = decoded is Map<String, dynamic> ? decoded : null;
    final reason = map?['reason'];
    // The server forgot the display's session (a restart, its age), and
    // with it the token: it did nothing, so the request goes once more
    // with a fresh one.
    if (asDisplay && !again && status == 403 && reason == 'csrf_invalid') {
      csrfToken = null;
      _cookies.remove('yuvomi.sid');
      return _exchange(
        method,
        url,
        body: body,
        idempotencyKey: idempotencyKey,
        accept: accept,
        within: within,
        again: true,
      );
    }
    final message = map?['error'];
    final detail = map?['detail'];
    final conflict = map?['conflict'];
    final orphaned = map?['orphaned_override_count'];
    final count = map?['count'];
    final limit = map?['max'];
    final storageCode = map?['storage_code'];
    final errorCode = map?['errorCode'];
    final lastBooked = map?['last_booked'];
    final params = map?['params'];
    final errors = map?['errors'];
    final fields = map?['fields'];
    throw ApiException(
      _kindFor(status),
      statusCode: status,
      reason: reason is String ? reason : null,
      message: message is String ? message : null,
      detail: detail is String && detail.trim().isNotEmpty
          ? detail.trim()
          : null,
      retryAfter: _retryAfter(response),
      conflict: conflict is String ? conflict : null,
      orphanedOverrides: orphaned is int ? orphaned : null,
      count: count is int ? count : null,
      limit: limit is int ? limit : null,
      storageCode: storageCode is String ? storageCode : null,
      errorCode: errorCode is String ? errorCode : null,
      lastBooked: lastBooked is String ? lastBooked : null,
      params: params is Map<String, dynamic> ? params : null,
      rowErrors: errors is List && errors.isNotEmpty
          ? [for (final error in errors) '$error']
          : null,
      fieldPaths: [
        if (fields is List)
          for (final field in fields)
            if (field is Map && field['path'] is String)
              field['path'] as String,
      ],
    );
  }

  void _rememberCookies(http.Response response) {
    final values = response.headersSplitValues['set-cookie'];
    if (values == null) return;
    for (final value in values) {
      final pair = value.split(';').first;
      final eq = pair.indexOf('=');
      if (eq <= 0) continue;
      final name = pair.substring(0, eq).trim();
      final cookieValue = pair.substring(eq + 1).trim();
      // A display holds its credential itself; the server renewing or
      // clearing the cookie changes nothing about which one it is.
      if (display && credential != null && name == displayCookie) continue;
      if (cookieValue.isEmpty) {
        _cookies.remove(name);
      } else {
        _cookies[name] = cookieValue;
      }
    }
  }

  void close() => _http.close();
}

const _notJson = Object();

/// The cookie a paired wall display carries its credential in.
const displayCookie = 'yuvomi.display';

/// Whether a failed connection had already carried the request: it was
/// reset, aborted or closed under the app. Every other failure of a socket
/// is a connection that never came about (no route, no such host, refused),
/// which is by far the usual one without a network.
bool _brokeOffLate(SocketException error) {
  final text = '${error.message} ${error.osError?.message ?? ''}'.toLowerCase();
  return text.contains('reset') ||
      text.contains('broken pipe') ||
      text.contains('abort');
}

Object? _decode(http.Response response) {
  if (response.bodyBytes.isEmpty) return null;
  try {
    return jsonDecode(utf8.decode(response.bodyBytes));
  } on FormatException {
    return _notJson;
  }
}

ApiErrorKind _kindFor(int status) {
  if (status == 401) return ApiErrorKind.unauthorized;
  if (status == 403) return ApiErrorKind.forbidden;
  if (status == 404) return ApiErrorKind.notFound;
  if (status == 429) return ApiErrorKind.rateLimited;
  if (status >= 500) return ApiErrorKind.server;
  if (status >= 400) return ApiErrorKind.rejected;
  return ApiErrorKind.protocol;
}

Duration? _retryAfter(http.Response response) {
  final raw =
      response.headers['retry-after'] ?? response.headers['ratelimit-reset'];
  final seconds = raw == null ? null : int.tryParse(raw.trim());
  return seconds == null ? null : Duration(seconds: seconds);
}
