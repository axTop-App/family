import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/reminders/reminders_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';

/// "Reminders" under "More": the switch for this device, what state the
/// reminders are in, and the way into the system settings.
class RemindersSection extends ConsumerStatefulWidget {
  const RemindersSection({super.key});

  @override
  ConsumerState<RemindersSection> createState() => _RemindersSectionState();
}

class _RemindersSectionState extends ConsumerState<RemindersSection> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // The permission may have changed in the system settings meanwhile.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        final before = ref.read(reminderStatusProvider).value;
        ref.invalidate(reminderStatusProvider);
        if (before == ReminderStatus.blocked) {
          ref.read(remindersControllerProvider).refreshNow();
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = ref.watch(reminderStatusProvider).value;
    final on = status != null && status != ReminderStatus.off;

    final (icon, color, text) = switch (status) {
      ReminderStatus.blocked => (
        Icons.notifications_off_outlined,
        scheme.error,
        l.remindersStateBlocked,
      ),
      ReminderStatus.noAccess => (
        Icons.lock_outline,
        scheme.error,
        l.remindersStateNoAccess,
      ),
      ReminderStatus.inexact => (
        Icons.schedule_outlined,
        scheme.warning,
        l.remindersStateInexact,
      ),
      ReminderStatus.active => (
        Icons.notifications_active_outlined,
        scheme.success,
        l.remindersStateActive,
      ),
      _ => (
        Icons.notifications_paused_outlined,
        scheme.onSurfaceVariant,
        l.remindersStateOff,
      ),
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SwitchListTile(
            title: Text(l.remindersSwitch),
            subtitle: Text(l.remindersSwitchDetail),
            value: on,
            onChanged: status == null
                ? null
                : ref.read(remindersControllerProvider).setEnabled,
          ),
          if (status != null) ...[
            const Divider(indent: 16, endIndent: 16),
            ListTile(
              leading: Icon(icon, color: color),
              title: Text(text),
            ),
          ],
          if (on) ...[
            ListTile(
              leading: const Icon(Icons.tune_outlined),
              title: Text(l.remindersOpenSettings),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () => ref.read(reminderNotifierProvider).openSettings(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Text(
                [
                  l.remindersHintDuplicates,
                  // iOS has no such setting.
                  if (theme.platform != TargetPlatform.iOS)
                    l.remindersHintBattery,
                ].join('\n\n'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// After the sign-in, once: says what notifications are for and then lets
/// the system ask for the permission. Whatever the answer, the app does not
/// bring it up again on its own.
Future<void> explainNotificationsOnce(
  BuildContext context,
  WidgetRef ref,
) async {
  final controller = ref.read(remindersControllerProvider);
  if (!await controller.shouldExplainPermission()) return;
  if (!context.mounted) return;
  final l = context.l10n;
  final proceed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.notifications_active_outlined),
      title: Text(l.reminderPermissionTitle),
      content: Text(l.reminderPermissionBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l.reminderPermissionSkip),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l.continueLabel),
        ),
      ],
    ),
  );
  await controller.permissionExplained(proceed: proceed ?? false);
}
