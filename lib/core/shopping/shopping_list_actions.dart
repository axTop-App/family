import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../db/database.dart';
import '../providers.dart';
import '../sync/sync_controller.dart';

/// Why a list could not be duplicated or sent.
enum ShoppingListActionFailure {
  /// No connection to the server.
  offline,

  /// The account may only read the shopping lists.
  notAllowed,

  /// The list is gone.
  gone,

  /// The server no longer knows this device.
  ended,

  /// The recipient has no email address on their contact.
  noEmail,

  /// The household has not set up SMTP.
  smtpMissing,

  /// The list has no open items to send.
  nothingOpen,

  /// Sent too often in a short time.
  tooMany,

  /// The server failed; the action's own sentence says so.
  failed,

  /// Refused for another reason; the server's text is the detail.
  refused,
}

class ShoppingListActionException implements Exception {
  const ShoppingListActionException(this.failure, {this.detail});

  final ShoppingListActionFailure failure;
  final String? detail;

  @override
  String toString() => 'ShoppingListActionException(${failure.name}, $detail)';
}

/// A member a list can be sent to: one with a single valid address.
class ShoppingRecipient {
  const ShoppingRecipient({required this.id, required this.name});

  final int id;
  final String name;
}

/// Duplicating a list and sending it by email, as the web app does from
/// the menu of a list; both only with a connection. What waits on the
/// device is sent first, so that the server copies or mails the list as
/// the device shows it.
class ShoppingListActions {
  ShoppingListActions(this._ref);

  final Ref _ref;

  /// Duplicates [list] and gives the local id of the new list once it is
  /// on the device, `null` if the sync afterwards did not bring it yet.
  Future<int?> duplicate(
    ShoppingListRow list, {
    required String name,
    bool resetChecked = true,
    bool keepQuantities = true,
    bool keepNotes = true,
  }) async {
    final serverId = _serverId(list);
    await _syncFirst();
    final answer = await _call(
      (api) => api.post(
        '/shopping/$serverId/duplicate',
        body: {
          'name': name,
          'resetChecked': resetChecked,
          'keepQuantities': keepQuantities,
          'keepNotes': keepNotes,
        },
      ),
    );
    final data = answer is Map ? answer['data'] : null;
    final newId = data is Map ? data['id'] : null;
    if (newId is! int) return null;
    await _ref.read(syncProvider.notifier).syncNow();
    final db = _ref.read(databaseProvider);
    final row = await (db.select(
      db.shoppingLists,
    )..where((l) => l.serverId.equals(newId))).getSingleOrNull();
    return row?.id;
  }

  /// The members the household can send a list to.
  Future<List<ShoppingRecipient>> recipients() async {
    final answer = await _call((api) => api.get('/shopping/send-recipients'));
    final data = answer is Map ? answer['data'] : null;
    return [
      if (data is List)
        for (final r in data.whereType<Map>())
          if (r['id'] is int)
            ShoppingRecipient(
              id: r['id'] as int,
              name: r['display_name'] as String? ?? '',
            ),
    ];
  }

  /// Mails the open items of [list] to [userId]; how many went.
  Future<int> send(ShoppingListRow list, int userId) async {
    final serverId = _serverId(list);
    await _syncFirst();
    final answer = await _call(
      (api) => api.post('/shopping/$serverId/send', body: {'userId': userId}),
    );
    final data = answer is Map ? answer['data'] : null;
    return data is Map && data['items'] is int ? data['items'] as int : 0;
  }

  int _serverId(ShoppingListRow list) {
    final id = list.serverId;
    if (id == null) {
      // Not on the server yet: nothing there to copy or send.
      throw const ShoppingListActionException(ShoppingListActionFailure.gone);
    }
    return id;
  }

  /// Whatever the device still holds goes first; a failed sync is told by
  /// the call that follows.
  Future<void> _syncFirst() => _ref.read(syncProvider.notifier).syncNow();

  Future<dynamic> _call(Future<dynamic> Function(ApiClient api) send) async {
    var api = _ref.read(apiClientProvider);
    if (api == null) {
      await _ref.read(authProvider.future);
      api = _ref.read(apiClientProvider);
    }
    if (api == null) {
      throw const ShoppingListActionException(ShoppingListActionFailure.ended);
    }
    try {
      return await send(api);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const ShoppingListActionException(
          ShoppingListActionFailure.ended,
        );
      }
      throw ShoppingListActionException(switch (e) {
        _ when e.kind == ApiErrorKind.rateLimited =>
          ShoppingListActionFailure.tooMany,
        _ when e.kind == ApiErrorKind.network =>
          ShoppingListActionFailure.offline,
        _ when e.kind == ApiErrorKind.server =>
          ShoppingListActionFailure.failed,
        _ when e.reason == 'shopping_list_not_found' =>
          ShoppingListActionFailure.gone,
        _ when e.reason == 'recipient_no_email' =>
          ShoppingListActionFailure.noEmail,
        _ when e.reason == 'smtp_unconfigured' =>
          ShoppingListActionFailure.smtpMissing,
        _ when e.reason == 'nothing_open' =>
          ShoppingListActionFailure.nothingOpen,
        _ when e.kind == ApiErrorKind.forbidden =>
          ShoppingListActionFailure.notAllowed,
        _ => ShoppingListActionFailure.refused,
      }, detail: e.message);
    }
  }
}

final shoppingListActionsProvider = Provider<ShoppingListActions>(
  ShoppingListActions.new,
);
