import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers.dart';
import '../sync/sync_controller.dart';
import '../theme/app_theme.dart';
import '../look/clock.dart';
import 'common.dart';

/// The cloud in the app bar: says at a glance whether everything is on the
/// server, and opens the details.
class SyncStatusButton extends ConsumerWidget {
  const SyncStatusButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncProvider);
    final pending = ref.watch(pendingChangesProvider).value ?? 0;
    final scheme = Theme.of(context).colorScheme;
    final l = context.l10n;

    final (icon, color, label) = switch (status.phase) {
      SyncPhase.offline => (
        Icons.cloud_off_outlined,
        scheme.warning,
        l.syncStatusOffline,
      ),
      SyncPhase.error => (
        Icons.sync_problem_outlined,
        scheme.error,
        l.syncStatusError,
      ),
      _ when pending > 0 => (
        Icons.cloud_upload_outlined,
        scheme.onSurfaceVariant,
        l.pendingChanges(pending),
      ),
      SyncPhase.syncing => (
        Icons.cloud_sync_outlined,
        scheme.onSurfaceVariant,
        l.syncStatusSyncing,
      ),
      SyncPhase.idle => (
        Icons.cloud_done_outlined,
        scheme.onSurfaceVariant,
        l.syncStatusSynced,
      ),
    };

    return IconButton(
      tooltip: label,
      icon: Badge(
        isLabelVisible: pending > 0,
        label: Text('$pending'),
        child: Icon(icon, color: color),
      ),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (context) => const SyncSheet(),
      ),
    );
  }
}

class SyncSheet extends ConsumerWidget {
  const SyncSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SyncSummary(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: () => ref.read(syncProvider.notifier).syncNow(),
                  icon: const Icon(Icons.sync),
                  label: Text(context.l10n.syncNow),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// State of the sync in words: phase, waiting changes, last success.
class SyncSummary extends ConsumerWidget {
  const SyncSummary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncProvider);
    final pending = ref.watch(pendingChangesProvider).value ?? 0;
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context).toLanguageTag();

    final (icon, color, title) = switch (status.phase) {
      SyncPhase.offline => (
        Icons.cloud_off_outlined,
        scheme.warning,
        l.syncStatusOffline,
      ),
      SyncPhase.error => (
        Icons.sync_problem_outlined,
        scheme.error,
        l.syncStatusError,
      ),
      SyncPhase.syncing => (
        Icons.cloud_sync_outlined,
        scheme.primary,
        l.syncStatusSyncing,
      ),
      SyncPhase.idle => (
        Icons.cloud_done_outlined,
        scheme.success,
        l.syncStatusSynced,
      ),
    };
    final last = status.lastSuccess;
    final lines = [
      if (status.phase == SyncPhase.error && status.error != null)
        describeError(l, status.error!),
      if (pending > 0) l.pendingChanges(pending),
      last == null
          ? l.neverSynced
          : l.lastSync('${numericDayMonth(last)} ${clockText(last, locale)}'),
    ];

    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(title),
      subtitle: Text(lines.join('\n')),
      isThreeLine: lines.length > 1,
    );
  }
}
