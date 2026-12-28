import 'dart:async';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import 'money.dart';
import 'money_failure.dart';

/// Asks for a withdrawal or a deposit and takes a request back, with a
/// connection only. Filing a request books nothing, so the device has
/// nothing to work out: it puts the answer of the server among its rows and
/// reads again. Every call answers `null` when it went through.
class MoneyWriter {
  MoneyWriter({
    required this.api,
    required this.store,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
  });

  final ApiClient api;
  final AreaStore store;

  /// Reads the pocket money again.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Files a request over [minor] in the smallest unit of a currency with
  /// [digits] places. [key] names the try: sent again with the same
  /// content, the server files one request.
  Future<MoneyFailure?> request({
    required MoneyRequestKind kind,
    required int minor,
    required int digits,
    required String key,
    String? note,
  }) => _send(
    digits,
    () => api.post(
      '/rewards/redemptions',
      body: {
        'kind': kind.name,
        'amount': amountText(minor, digits),
        'note': ?note,
      },
      idempotencyKey: key,
    ),
  );

  /// Takes the person's own open request back.
  Future<MoneyFailure?> cancel(MoneyRequest request, {required int digits}) =>
      _send(
        digits,
        () => api.patch(
          '/rewards/redemptions/${request.id}',
          body: {'action': 'cancel'},
        ),
      );

  /// Takes back the person's own withdrawal of [request], within ten
  /// minutes of it: the request is open again. Open already counts as done.
  Future<MoneyFailure?> reopen(MoneyRequest request, {required int digits}) =>
      _send(digits, () async {
        try {
          return await api.patch(
            '/rewards/redemptions/${request.id}',
            body: {'action': 'reopen'},
          );
        } on ApiException catch (error) {
          if (error.reason == 'rewards_redemption_open') return null;
          rethrow;
        }
      });

  Future<MoneyFailure?> _send(
    int digits,
    Future<dynamic> Function() send,
  ) async {
    final Object? answer;
    try {
      answer = await send();
    } on ApiException catch (error) {
      return _failed(error);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is Map<String, dynamic>) {
      // The answer does not say how many places its amount has.
      final row = {...moneyRow(data), 'minor_unit': digits};
      final id = moneyRowId(row);
      if (id != null && id.startsWith('r')) {
        await store.put(moneyArea, id, row);
      }
    }
    // Also where the answer could not be read: the next read tells.
    unawaited(refresh());
    return null;
  }

  /// What a failure sets in motion besides its message.
  Future<MoneyFailure> _failed(ApiException error) async {
    final failure = moneyFailureOf(error);
    switch (failure) {
      case MoneyFailure.signedOut:
        await sessionEnded();
      case MoneyFailure.readOnly || MoneyFailure.noAccess:
        await refreshRights();
      case MoneyFailure.unanswered ||
          MoneyFailure.insufficientFunds ||
          MoneyFailure.noAccount ||
          MoneyFailure.alreadyDecided ||
          MoneyFailure.gone ||
          MoneyFailure.undoExpired ||
          MoneyFailure.refused:
        unawaited(refresh());
      case MoneyFailure.offline ||
          MoneyFailure.temporary ||
          MoneyFailure.invalid:
        break;
    }
    return failure;
  }
}
