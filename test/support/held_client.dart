import 'dart:async';

import 'package:http/http.dart' as http;

/// Lets single requests wait on their way to [inner], as a slow network
/// does.
class HeldClient extends http.BaseClient {
  HeldClient(this.inner);

  final http.Client inner;
  final _held = <({String method, Pattern path, Completer<void> gate})>[];

  /// The next request with [method] whose path contains [path] waits until
  /// the answer of this is completed.
  Completer<void> hold(String method, Pattern path) {
    final gate = Completer<void>();
    _held.add((method: method, path: path, gate: gate));
    return gate;
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final waits = _held
        .where(
          (one) =>
              one.method == request.method &&
              request.url.path.contains(one.path),
        )
        .firstOrNull;
    if (waits != null) {
      _held.remove(waits);
      await waits.gate.future;
    }
    return inner.send(request);
  }
}
