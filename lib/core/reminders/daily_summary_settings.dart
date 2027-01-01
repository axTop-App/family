import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../api/server_since.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import 'daily_summary.dart';
import 'reminders_controller.dart';

/// Whether and when the account wants its daily summary. It stands on the
/// server, for all devices of the account.
class DailySummarySettings {
  DailySummarySettings(this._ref);

  final Ref _ref;

  Future<DailySummary> read() =>
      _asked((api) => api.get('/push/daily-summary'));

  /// Sends what changes. [language] goes with it: the server words the
  /// messages to browsers and channels in the language of the device that
  /// spoke last.
  Future<DailySummary> save({
    bool? enabled,
    String? time,
    required String language,
  }) async {
    final kept = await _asked(
      (api) => api.put(
        '/push/daily-summary',
        body: {'enabled': ?enabled, 'time': ?time, 'locale': language},
      ),
    );
    await _ref.read(remindersControllerProvider).refreshNow();
    return kept;
  }

  /// Tells the server the language the app speaks from now on. Whether it
  /// got there decides nothing: the page of the settings says it again.
  Future<void> tellLanguage(String language) async {
    final held = DailySummary.decode(
      await _ref.read(databaseProvider).readMeta(dailySummaryKey),
    );
    if (held == null || !held.enabled || held.locale == language) return;
    try {
      await _asked(
        (api) => api.put('/push/daily-summary', body: {'locale': language}),
      );
    } on AccountException {
      // See above.
    }
  }

  Future<DailySummary> _asked(
    Future<Object?> Function(ApiClient api) ask,
  ) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const AccountException(AccountFailure.ended);
    final Object? answer;
    try {
      answer = await ask(api);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
      }
      throw AccountException.of(e);
    }
    final summary = DailySummary.of(answer) ?? const DailySummary();
    await _ref
        .read(databaseProvider)
        .writeMeta(dailySummaryKey, summary.encode());
    return summary;
  }
}

final dailySummarySettingsProvider = Provider<DailySummarySettings>(
  DailySummarySettings.new,
);

/// The choice as the server has it; `null` where the server knows no daily
/// summary.
final dailySummaryProvider = FutureProvider.autoDispose<DailySummary?>((
  ref,
) async {
  if (!await ref.watch(serverSinceProvider((2, 104)).future)) return null;
  return ref.read(dailySummarySettingsProvider).read();
});
