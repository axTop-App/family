import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/money/money.dart';
import '../../core/money/money_failure.dart';
import '../../core/money/money_writer.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../l10n/app_localizations.dart';

/// The pocket money of the signed-in person as the device holds it; `null`
/// until the rows are there.
final moneyBookProvider = Provider<MoneyBook?>((ref) {
  final rows = ref.watch(areaRowsProvider(moneyArea)).value;
  return rows == null ? null : MoneyBook.of(rows);
});

/// Files requests for pocket money; `null` while nobody is signed in.
final moneyWriterProvider = Provider<MoneyWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return MoneyWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// What the app says when a request did not go through. A request whose
/// answer is missing may be tried again and says so.
String moneyFailureText(
  AppLocalizations l,
  MoneyFailure failure, {
  bool filing = false,
}) => filing && failure == MoneyFailure.unanswered
    ? l.moneyRequestUnanswered
    : l.moneyFailure(failure.name);
