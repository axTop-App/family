import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../look/clock.dart';
import '../providers.dart';
import 'own_account.dart';

/// Changes how the household writes dates and times. Every member may, with
/// the device's sign-in; it applies to everybody.
class FormatSettings {
  FormatSettings(this._ref);

  final Ref _ref;

  /// Sends the [date] or [time] format or the [weekStart] that changes;
  /// keeps what the server answers.
  Future<void> save({String? date, String? time, String? weekStart}) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    final Object? answer;
    try {
      answer = await api.put(
        '/preferences',
        body: {
          'date_format': ?date,
          'time_format': ?time,
          'week_start': ?weekStart,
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
    if ((kept['date_format'] ?? date) case final String value) {
      await db.writeMeta(dateFormatKey, value);
    }
    if ((kept['time_format'] ?? time) case final String value) {
      await db.writeMeta(timeFormatKey, value);
    }
    if ((kept['week_start'] ?? weekStart) case final String value) {
      await db.writeMeta(weekStartKey, value);
    }
  }
}

final formatSettingsProvider = Provider<FormatSettings>(FormatSettings.new);
