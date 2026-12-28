import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import 'reminder_service.dart';

/// What the section "Reminders" under "More" has to say.
enum ReminderStatus {
  /// Turned off on this device.
  off,

  /// The system does not let the app show notifications.
  blocked,

  /// The server refuses the account the reminders.
  noAccess,

  /// Working, but the system does not allow exact timing.
  inexact,

  active,
}

/// In the foreground the plan is brought in line at most this often.
const _refreshMaxAge = Duration(minutes: 5);

final reminderStatusProvider = FutureProvider<ReminderStatus>((ref) async {
  final store = ref.watch(sessionStoreProvider);
  final service = ref.watch(reminderServiceProvider);
  if (!await store.remindersEnabled()) return ReminderStatus.off;
  final rights = await service.notifier.permissions();
  if (!rights.notifications) return ReminderStatus.blocked;
  if (await service.accessDenied()) return ReminderStatus.noAccess;
  return rights.exactTiming ? ReminderStatus.active : ReminderStatus.inexact;
});

/// Starts anew with every sign-in, so the first sync after it plans.
final remindersControllerProvider = Provider<RemindersController>(
  (ref) => RemindersController(ref, ref.watch(reminderServiceProvider)),
);

/// Decides when the open app brings the plan in line, and carries out what
/// the person sets under "More".
class RemindersController {
  RemindersController(this._ref, this._service);

  final Ref _ref;
  final ReminderService _service;
  DateTime? _refreshedAt;

  /// After a sync that got through: often enough to notice what changed on
  /// the server, rarely enough not to ask with every sync.
  Future<void> afterSync() async {
    final last = _refreshedAt;
    if (last != null && DateTime.now().difference(last) < _refreshMaxAge) {
      return;
    }
    await refreshNow();
  }

  /// Right away: after the permission was given or the switch was moved.
  Future<void> refreshNow() async {
    try {
      final outcome = await _service.refresh();
      // Busy: the sync that holds the database calls again when it is done.
      if (outcome != RefreshOutcome.busy) _refreshedAt = DateTime.now();
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        await _ref.read(authProvider.notifier).sessionEnded();
      }
      // Anything else leaves the plan as it is; the next sync tries again.
    } finally {
      if (_ref.mounted) _ref.invalidate(reminderStatusProvider);
    }
  }

  /// The switch "Reminders on this device". It changes nothing on the
  /// server and nothing on other devices.
  Future<void> setEnabled(bool enabled) async {
    final store = _ref.read(sessionStoreProvider);
    await store.setRemindersEnabled(enabled);
    if (enabled) {
      // Turning it on is the person asking, so the system may ask back.
      final rights = await _service.notifier.permissions();
      if (!rights.notifications) {
        await store.markNotificationPermissionAsked();
        await _service.notifier.requestPermission();
      }
    }
    await refreshNow();
  }

  /// Whether to explain once what notifications are for and then ask. Not
  /// again after an answer, also not after signing out and in.
  Future<bool> shouldExplainPermission() async {
    if (_ref.read(isDisplayProvider)) return false;
    final store = _ref.read(sessionStoreProvider);
    if (await store.notificationPermissionAsked()) return false;
    if (!await store.remindersEnabled()) return false;
    final rights = await _service.notifier.permissions();
    if (!rights.notifications) return true;
    // Nothing to ask where the system allows notifications from the start.
    await store.markNotificationPermissionAsked();
    return false;
  }

  /// The person read the explanation. With [proceed] the system asks for
  /// the permission; either way the app does not bring it up again.
  Future<void> permissionExplained({required bool proceed}) async {
    await _ref.read(sessionStoreProvider).markNotificationPermissionAsked();
    if (proceed) await _service.notifier.requestPermission();
    await refreshNow();
  }
}
