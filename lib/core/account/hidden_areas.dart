import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import '../sync/sync_engine.dart' show hiddenModulesKey;
import 'own_account.dart';

/// Takes areas out of the own navigation and back in. The server keeps the
/// list for the account, so the web app and the other devices follow.
class HiddenAreas {
  HiddenAreas(this._ref);

  final Ref _ref;

  /// Hides exactly [names] from now on; answers what the server kept.
  Future<Set<String>> save(Set<String> names) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    final Object? answer;
    try {
      answer = await api.put(
        '/preferences',
        body: {'hidden_modules': names.toList()..sort()},
      );
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        // The server no longer knows this device: back to the sign-in.
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const AccountException(AccountFailure.ended);
      }
      throw AccountException.of(e);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final kept = data is Map<String, dynamic> ? data['hidden_modules'] : null;
    final hidden = kept is List ? kept.whereType<String>().toSet() : names;
    // Kept where the sync keeps it too, so that a sync already under way
    // does not bring back the list before.
    await _ref
        .read(databaseProvider)
        .writeMeta(hiddenModulesKey, jsonEncode(hidden.toList()..sort()));
    await _ref.read(authProvider.notifier).updateHiddenModules(hidden);
    return hidden;
  }
}

final hiddenAreasProvider = Provider<HiddenAreas>(HiddenAreas.new);
