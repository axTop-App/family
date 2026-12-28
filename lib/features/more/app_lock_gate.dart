import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/admin/admin_vault.dart';
import '../../core/lock/app_lock.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// What the system shows while it asks to open the app.
VaultPrompt appLockPrompt(AppLocalizations l) =>
    VaultPrompt(title: l.appLockPromptUnlock, subtitle: '');

/// What the lock says about its time: "Aus" or "Nach 5 Minuten im
/// Hintergrund".
String appLockSummary(AppLocalizations l, int? minutes) => switch (minutes) {
  null => l.appLockOff,
  60 => l.appLockAfterHour,
  final minutes => l.appLockAfterMinutes(minutes),
};

/// Why the lock let nobody in, for the person.
String? appLockProblemText(AppLocalizations l, AppLockProblem? problem) =>
    switch (problem) {
      null => null,
      AppLockProblem.lockout => l.appLockLockout,
      AppLockProblem.unavailable => l.appLockUnavailable,
    };

/// Lies over the whole app while the lock is on and shut. It sits above
/// the router, so what is open stays open beneath it, also what was typed
/// into a form; "Zurück" does nothing while it is shut.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({
    super.key,
    required this.child,
    this.backButtons,
    this.now = DateTime.now,
  });

  final Widget? child;

  /// The router's way back. While shut, the gate takes it before every
  /// page beneath; the router listens to "Zurück" before the gate could.
  final BackButtonDispatcher? backButtons;

  /// The clock the time in the background is measured with.
  final DateTime Function() now;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  /// Whether the system should ask by itself the next time the app is in
  /// sight: after a start and after the app was away, not after the person
  /// gave up on an asking.
  var _askOnReturn = true;

  /// Holds "Zurück" while the gate is shut.
  ChildBackButtonDispatcher? _back;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual(
      appLockProvider.select((lock) => lock.locked),
      (_, locked) => _holdBack(locked),
    );
    // The router takes its way back with its first frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _holdBack(ref.read(appLockProvider).locked);
      _askIfShut();
    });
  }

  @override
  void dispose() {
    _holdBack(false);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  static Future<bool> _swallow() async => true;

  void _holdBack(bool locked) {
    final root = widget.backButtons;
    final held = _back;
    if (locked && held == null && root != null && root.hasCallbacks) {
      _back = root.createChildBackButtonDispatcher()
        ..addCallback(_swallow)
        ..takePriority();
    } else if (!locked && held != null) {
      held.removeCallback(_swallow);
      root?.forget(held);
      _back = null;
    }
  }

  void _askIfShut() {
    if (!mounted || !_askOnReturn) return;
    final lock = ref.read(appLockProvider);
    if (!lock.locked || lock.asking) return;
    _askOnReturn = false;
    _unlock();
  }

  void _unlock() {
    ref.read(appLockProvider.notifier).unlock(appLockPrompt(context.l10n));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final lock = ref.read(appLockProvider.notifier);
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        if (!ref.read(appLockProvider).asking) _askOnReturn = true;
        lock.left(widget.now());
      case AppLifecycleState.resumed:
        lock.returned(widget.now());
        _askIfShut();
      case AppLifecycleState.inactive || AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(appLockProvider);
    final child = widget.child ?? const SizedBox.shrink();
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(excluding: lock.locked, child: child),
        if (lock.locked)
          _Shut(
            problem: appLockProblemText(context.l10n, lock.problem),
            onUnlock: lock.asking ? null : _unlock,
          ),
      ],
    );
  }
}

class _Shut extends StatelessWidget {
  const _Shut({required this.problem, required this.onUnlock});

  final String? problem;
  final VoidCallback? onUnlock;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final problem = this.problem;
    return Material(
      color: scheme.surface,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 56, color: scheme.primary),
                const SizedBox(height: 16),
                Text(
                  l.appLockLocked,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                if (problem != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    problem,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: onUnlock,
                  icon: const Icon(Icons.fingerprint),
                  label: Text(l.appLockUnlock),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
