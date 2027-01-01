import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../contacts/contacts.dart' show contactNameOrderKey;
import '../look/clock.dart';
import '../providers.dart';
import 'own_account.dart';

/// Changes how the household writes dates and times. Every member may, with
/// the device's sign-in; it applies to everybody.
class FormatSettings {
  FormatSettings(this._ref);

  final Ref _ref;

  /// Sends the [date] or [time] format, the [weekStart] or the order of
  /// [contactNames] that changes;
  /// keeps what the server answers.
  Future<void> save({
    String? date,
    String? time,
    String? weekStart,
    String? contactNames,
  }) async {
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
          'contact_name_order': ?contactNames,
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
    if (kept['contact_name_order'] case final String value) {
      await db.writeMeta(contactNameOrderKey, value);
    }
  }
}

final formatSettingsProvider = Provider<FormatSettings>(FormatSettings.new);

/// The order of the contacts' names as last read, watched; `null` where the
/// server has no choice.
final contactNameOrderProvider = StreamProvider<String?>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(contactNameOrderKey)))
      .watchSingleOrNull()
      .map((row) => row?.value);
});
