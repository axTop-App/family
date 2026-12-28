import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_controller.dart';
import '../providers.dart';
import '../sync/sync_controller.dart';
import '../sync/sync_engine.dart' show disabledModulesKey;
import 'own_account.dart';

/// Switches areas off and on for the whole household. Only the session of
/// an admin sets it (measured: 403 `device_credential` for every device,
/// 403 `admin_required` for a member).
class HouseholdAreas {
  HouseholdAreas(this._ref);

  final Ref _ref;

  /// Switches off exactly [names] from now on, with the administration;
  /// answers what the server kept. The own device follows at once: the
  /// list is kept where the sync keeps it, and a sync reads an area that
  /// came on and drops one that went off.
  Future<Set<String>> save(Set<String> names) async {
    final answer = await _ref
        .read(ownAccountProvider)
        .administered(
          (api) => api.put(
            '/preferences',
            body: {'disabled_modules': names.toList()..sort()},
          ),
        );
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final kept = data is Map<String, dynamic> ? data['disabled_modules'] : null;
    final off = kept is List ? kept.whereType<String>().toSet() : names;
    await _ref
        .read(databaseProvider)
        .writeMeta(disabledModulesKey, jsonEncode(off.toList()..sort()));
    await _ref.read(authProvider.notifier).updateDisabledModules(off);
    unawaited(_ref.read(syncProvider.notifier).syncNow());
    return off;
  }
}

final householdAreasProvider = Provider<HouseholdAreas>(HouseholdAreas.new);
