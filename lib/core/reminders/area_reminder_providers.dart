import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../areas/area_providers.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import '../sync/sync_controller.dart';
import 'area_reminder_settings.dart';
import 'reminders_controller.dart';

/// Saves the reminder settings of waste and schedule; `null` while nobody
/// is signed in.
final reminderSettingsWriterProvider = Provider<ReminderSettingsWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return ReminderSettingsWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    replan: () => ref.read(remindersControllerProvider).refreshNow(),
  );
});
