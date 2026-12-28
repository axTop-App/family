import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/displays/wall_displays.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';
import 'wall_display_settings_screen.dart';

/// The name of an area a wall display shows; an unknown one by its key.
String wallDisplayAreaName(AppLocalizations l, String key) => switch (key) {
  'calendar' => l.moduleCalendar,
  'tasks' => l.navTasks,
  'rewards' => l.moduleRewards,
  'weather' => l.permWidgetWeather,
  _ => key,
};

/// "Kalender, Aufgaben und Wetter".
String wallDisplayAreaList(AppLocalizations l, List<String> keys) {
  final names = [for (final key in keys) wallDisplayAreaName(l, key)];
  if (names.length < 2) return names.join();
  return l.wallDispAreaList(
    names.sublist(0, names.length - 1).join(', '),
    names.last,
  );
}

/// What the page says where a display action did not happen.
String wallDisplayText(
  AppLocalizations l,
  WallDisplayFailure failure, {
  bool device = false,
}) => switch (failure) {
  WallDisplayFailure.gone => device ? l.wallDispDeviceGone : l.wallDispGone,
  WallDisplayFailure.stillPaired => l.wallDispRemoveDeviceActive,
  WallDisplayFailure.refused => l.wallDispRefused,
};

/// The address a tablet pairs at: the server of the app with `/pair`.
String pairAddress(Uri server) {
  final base = server.path.endsWith('/')
      ? server.path.substring(0, server.path.length - 1)
      : server.path;
  return server.replace(path: '$base/pair', query: null).toString();
}

/// The wall tablets of the household: create, pair, revoke, set up.
class WallDisplaysScreen extends ConsumerStatefulWidget {
  const WallDisplaysScreen({super.key});

  @override
  ConsumerState<WallDisplaysScreen> createState() => _WallDisplaysScreenState();
}

class _WallDisplaysScreenState extends ConsumerState<WallDisplaysScreen> {
  WallDisplayList? _list;
  String? _failed;
  bool _busy = false;

  WallDisplays get _service => ref.read(wallDisplaysProvider);

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  String _errorText(Object e, {bool device = false}) => switch (e) {
    WallDisplayException() => wallDisplayText(
      context.l10n,
      e.failure,
      device: device,
    ),
    AccountException() => adminErrorText(
      context.l10n,
      e,
      ref.read(adminUnlockProvider).stage,
      signedOut: context.l10n.wallDispNeedsAdmin,
    ),
    _ => '$e',
  };

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final list = await withAdministration(ref, context.l10n, _service.list);
      if (mounted) setState(() => _list = list);
    } on WallDisplayException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Runs [action] with the administration, one at a time, says what it
  /// answers or why it did not happen and reads the page anew where the
  /// server was reached.
  Future<void> _act(
    Future<String> Function() action, {
    bool device = false,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    var reached = true;
    try {
      final said = await withAdministration(ref, context.l10n, action);
      if (mounted) _say(said);
    } on WallDisplayException catch (e) {
      if (mounted) _say(_errorText(e, device: device));
    } on AccountException catch (e) {
      reached = e.failure != AccountFailure.offline;
      if (mounted) _say(_errorText(e));
    }
    if (mounted) setState(() => _busy = false);
    if (reached && mounted) await _load();
  }

  Future<void> _create() async {
    if (_busy) return;
    final l = context.l10n;
    final name = await promptText(
      context,
      title: l.wallDispCreate,
      label: l.wallDispNameLabel,
      helper: l.wallDispNameHint,
      confirm: l.wallDispCreate,
      maxLength: 128,
    );
    if (name == null || !mounted) return;
    await _act(() async {
      await _service.create(name);
      return l.wallDispCreated(name);
    });
  }

  Future<void> _issueCode(WallDisplay display) async {
    if (_busy) return;
    final l = context.l10n;
    setState(() => _busy = true);
    PairingCode? code;
    var reached = true;
    try {
      code = await withAdministration(
        ref,
        l,
        () => _service.issueCode(display),
      );
    } on WallDisplayException catch (e) {
      if (mounted) _say(_errorText(e));
    } on AccountException catch (e) {
      reached = e.failure != AccountFailure.offline;
      if (mounted) _say(_errorText(e));
    }
    if (mounted) setState(() => _busy = false);
    if (!mounted) return;
    if (code == null) {
      if (reached) await _load();
      return;
    }
    final server = ref.read(connectionProvider)?.server;
    await showDialog<void>(
      context: context,
      builder: (_) => _CodeDialog(
        display: display,
        code: code!,
        address: server == null ? null : pairAddress(server),
      ),
    );
    // The tablet may have paired while the code was shown.
    if (mounted) await _load();
  }

  Future<void> _setScreensaver(WallDisplay display, bool on) {
    final l = context.l10n;
    return _act(() async {
      await _service.setScreensaver(display, on: on);
      return on
          ? l.wallDispScreensaverOn(display.name)
          : l.wallDispScreensaverOff(display.name);
    });
  }

  Future<void> _revoke(WallDisplay display, DisplayDevice device) async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.wallDispRevokeConfirm,
      detail: l.wallDispRevokeDetail,
      confirm: l.wallDispRevoke,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _act(() async {
      await _service.revoke(display, device);
      return l.wallDispRevoked;
    }, device: true);
  }

  Future<void> _removeDevice(WallDisplay display, DisplayDevice device) async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.wallDispRemoveDeviceConfirm,
      detail: l.wallDispRemoveDeviceDetail,
      confirm: l.wallDispRemoveDevice,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _act(() async {
      await _service.removeDevice(display, device);
      return l.wallDispRemoved;
    }, device: true);
  }

  Future<void> _delete(WallDisplay display) async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.wallDispDeleteConfirm(display.name),
      detail: l.wallDispDeleteDetail,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _act(() async {
      await _service.delete(display);
      return l.wallDispDeleted(display.name);
    });
  }

  Future<void> _settings(WallDisplay display) async {
    if (_busy) return;
    final said = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => WallDisplaySettingsScreen(display: display),
      ),
    );
    if (!mounted) return;
    if (said != null) _say(said);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final list = _list;
    final server = ref.watch(connectionProvider)?.server;
    TextStyle? hint() => theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(l.wallDispTitle),
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      floatingActionButton: list == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _create,
              icon: const Icon(Icons.add),
              label: Text(l.wallDispCreate),
            ),
      body: switch ((list, _failed)) {
        (_, final String failed) => AdminLoadFailed(
          text: failed,
          onRetry: _load,
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final WallDisplayList list, _) => AbsorbPointer(
          absorbing: _busy,
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.wallDispLead, style: hint()),
                      const SizedBox(height: 8),
                      Text(l.wallDispMore, style: hint()),
                      if (list.areas.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          l.wallDispAreas(wallDisplayAreaList(l, list.areas)),
                          style: hint(),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text('1. ${l.wallDispStepCode}'),
                      const SizedBox(height: 4),
                      Text('2. ${l.wallDispStepOpen}'),
                      if (server != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 16, top: 4),
                          child: SelectableText(
                            pairAddress(server),
                            style: const TextStyle(fontFamily: 'monospace'),
                          ),
                        ),
                      if (server != null)
                        Padding(
                          key: const ValueKey('wall address note'),
                          padding: const EdgeInsets.only(left: 16, top: 4),
                          child: Text(l.wallDispAddressNote, style: hint()),
                        ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
                if (list.displays.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(l.wallDispEmpty),
                  ),
                for (final display in list.displays)
                  _DisplayCard(
                    display: display,
                    onScreensaver: (on) => _setScreensaver(display, on),
                    onRevoke: (device) => _revoke(display, device),
                    onRemoveDevice: (device) => _removeDevice(display, device),
                    onSettings: () => _settings(display),
                    onCode: () => _issueCode(display),
                    onDelete: () => _delete(display),
                  ),
              ],
            ),
          ),
        ),
      },
    );
  }
}

class _DisplayCard extends StatelessWidget {
  const _DisplayCard({
    required this.display,
    required this.onScreensaver,
    required this.onRevoke,
    required this.onRemoveDevice,
    required this.onSettings,
    required this.onCode,
    required this.onDelete,
  });

  final WallDisplay display;
  final ValueChanged<bool> onScreensaver;
  final ValueChanged<DisplayDevice> onRevoke;
  final ValueChanged<DisplayDevice> onRemoveDevice;
  final VoidCallback onSettings;
  final VoidCallback onCode;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: Icon(
              Icons.tablet_outlined,
              color: display.paired ? scheme.primary : scheme.onSurfaceVariant,
            ),
            title: Text(display.name),
            subtitle: Text(
              display.paired ? l.wallDispPaired : l.wallDispNotPaired,
            ),
          ),
          for (final device in display.devices)
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 72, right: 8),
              title: Text(
                device.label.isEmpty ? l.wallDispDeviceUnnamed : device.label,
              ),
              subtitle: Text(switch ((device.revokedAt, device.lastSeenAt)) {
                (final DateTime revoked, _) => l.wallDispDeviceRevokedAt(
                  formatMoment(context, revoked),
                ),
                (null, final DateTime seen) => l.wallDispDeviceLastSeen(
                  formatMoment(context, seen),
                ),
                (null, null) => l.wallDispDeviceNeverSeen,
              }),
              trailing: device.revoked
                  ? TextButton(
                      onPressed: () => onRemoveDevice(device),
                      child: Text(l.wallDispRemoveDevice),
                    )
                  : TextButton(
                      onPressed: () => onRevoke(device),
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.error,
                      ),
                      child: Text(l.wallDispRevoke),
                    ),
            ),
          SwitchListTile(
            secondary: const Icon(Icons.image_outlined),
            title: Text(l.wallDispScreensaverLabel),
            subtitle: Text(l.wallDispScreensaverHint),
            isThreeLine: true,
            value: display.showScreensaver,
            onChanged: onScreensaver,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: onCode,
                  icon: const Icon(Icons.key_outlined),
                  label: Text(l.wallDispIssueCode),
                ),
                TextButton(
                  onPressed: onSettings,
                  child: Text(l.wallDispSettings),
                ),
                TextButton(
                  onPressed: onDelete,
                  style: TextButton.styleFrom(foregroundColor: scheme.error),
                  child: Text(l.delete),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The pairing code, shown this once.
class _CodeDialog extends StatefulWidget {
  const _CodeDialog({
    required this.display,
    required this.code,
    required this.address,
  });

  final WallDisplay display;
  final PairingCode code;
  final String? address;

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  /// The button says it itself: a snack bar would lie behind the dialog.
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final display = widget.display;
    final code = widget.code;
    final address = widget.address;
    return AlertDialog(
      title: Text('${l.wallDispCodeLabel}: ${display.name}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: SelectableText(
              code.grouped,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontFamily: 'monospace',
                letterSpacing: 2,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(l.wallDispCodeHint),
          if (address != null) ...[
            const SizedBox(height: 8),
            SelectableText(
              address,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ],
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            unawaited(Clipboard.setData(ClipboardData(text: code.code)));
            setState(() => _copied = true);
          },
          icon: Icon(_copied ? Icons.check : Icons.copy_outlined),
          label: Text(_copied ? l.wallDispCodeCopied : l.wallDispCopy),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.wallDispClose),
        ),
      ],
    );
  }
}
