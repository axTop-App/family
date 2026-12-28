import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import 'meals.dart';

/// The longest name of a meal the server keeps.
const mealTypeNameMax = 40;

/// Which meals the household's plan shows and what it calls them. Every
/// member sets both for the household, with the credential of the device.
class MealTypeSettings {
  MealTypeSettings(this._ref);

  final Ref _ref;

  /// Sends [shown] (in the order of [mealTypes]) or all four [names]
  /// (empty for the built-in one) and keeps what the server answers;
  /// answers the names it kept.
  Future<Map<String, String>> save({
    List<String>? shown,
    Map<String, String>? names,
  }) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    final Object? answer;
    try {
      answer = await api.put(
        '/preferences',
        body: {
          'visible_meal_types': ?shown,
          if (names != null)
            'meal_type_names': {
              for (final type in mealTypes) type: names[type]?.trim() ?? '',
            },
        },
      );
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const AccountException(AccountFailure.ended);
      }
      throw AccountException.of(e);
    }
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final kept = data is Map<String, dynamic> ? data : const {};
    final db = _ref.read(databaseProvider);
    if (kept['visible_meal_types'] case final List<dynamic> list) {
      await db.writeMeta(mealTypesShownKey, jsonEncode(list));
    } else if (shown != null) {
      await db.writeMeta(mealTypesShownKey, jsonEncode(shown));
    }
    final named = switch (kept['meal_type_names']) {
      final Map<String, dynamic> map => jsonEncode(map),
      _ when names != null => jsonEncode(names),
      _ => null,
    };
    if (named != null) await db.writeMeta(mealTypeNamesKey, named);
    return mealTypeNames(named ?? await db.readMeta(mealTypeNamesKey));
  }
}

final mealTypeSettingsProvider = Provider<MealTypeSettings>(
  MealTypeSettings.new,
);
