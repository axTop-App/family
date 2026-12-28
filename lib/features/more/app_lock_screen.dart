import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/admin/admin_unlock.dart'
    show adminUnlockProvider, adminVaultProvider;
import '../../core/admin/admin_vault.dart';
import '../../core/auth/session.dart';
import '../../core/lock/app_lock.dart';
import '../../core/widgets/common.dart';
import 'app_lock_gate.dart';

/// Whether the device can ask for fingerprint, face or its lock; read
/// again when the person comes back from the settings of the device.
final appLockReadyProvider = FutureProvider.autoDispose<VaultReady>(
  (ref) => ref.read(adminVaultProvider).ready(),
);

/// "App-Sperre": turns the lock of the whole app on and off and sets the
/// time in the background after which it locks.
class AppLockScreen extends ConsumerStatefulWidget {
  const AppLockScreen({super.key});

  @override
  ConsumerState<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends ConsumerState<AppLockScreen> {
  late final AppLifecycleListener _lifecycle;
  AppLockProblem? _problem;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(appLockReadyProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _switch(bool on) async {
    final l = context.l10n;
    final lock = ref.read(appLockProvider.notifier);
    setState(() => _problem = null);
    final problem = on
        ? await lock.turnOn(
            appLockMinutesDefault,
            VaultPrompt(title: l.appLockPromptOn, subtitle: ''),
          )
        : await lock.turnOff(
            VaultPrompt(title: l.appLockPromptOff, subtitle: ''),
          );
    if (mounted) setState(() => _problem = problem);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final lock = ref.watch(appLockProvider);
    final ready = ref.watch(appLockReadyProvider).value;
    final minutes = lock.minutes;
    final problem = appLockProblemText(l, _problem);

    Widget note(String text, {Color? color}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(color: color ?? muted),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l.appLockTitle)),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.lock_outline),
            title: Text(l.appLockSwitch),
            subtitle: Text(l.appLockSwitchHint),
            value: lock.on,
            onChanged: lock.asking || (!lock.on && ready != VaultReady.ok)
                ? null
                : _switch,
          ),
          if (problem != null) note(problem, color: theme.colorScheme.error),
          if (!lock.on && ready == VaultReady.noLock)
            note(l.appLockNoDeviceLock),
          if (!lock.on && ready == VaultReady.unsupported)
            note(l.appLockUnsupported),
          if (minutes != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                l.appLockTimeTitle,
                style: theme.textTheme.titleSmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Semantics(
                container: true,
                label: l.appLockTimeTitle,
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final choice in appLockMinutesChoices)
                      ChoiceChip(
                        label: Text(
                          choice == 60
                              ? l.adminHoldHour
                              : l.adminHoldMinutes(choice),
                        ),
                        selected: choice == minutes,
                        onSelected: (_) => ref
                            .read(appLockProvider.notifier)
                            .setMinutes(choice),
                      ),
                  ],
                ),
              ),
            ),
            note(l.appLockTimeHint),
            note(
              ref.watch(adminUnlockProvider.select((admin) => admin.strict))
                  ? l.appLockAdminHintStrict
                  : l.appLockAdminHint,
            ),
          ],
          const Divider(height: 24),
          note(
            // There is no widget for iOS yet.
            Theme.of(context).platform == TargetPlatform.iOS
                ? l.appLockStillShownNoWidget
                : l.appLockStillShown,
          ),
        ],
      ),
    );
  }
}
