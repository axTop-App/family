import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/api/server_since.dart';
import '../../core/displays/wall_displays.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'account_action.dart';
import 'wall_displays_screen.dart';

/// Night hours, screensaver wait, clock and photo fill of one wall
/// display; answers what the list says afterwards.
class WallDisplaySettingsScreen extends ConsumerStatefulWidget {
  const WallDisplaySettingsScreen({super.key, required this.display});

  final WallDisplay display;

  @override
  ConsumerState<WallDisplaySettingsScreen> createState() =>
      _WallDisplaySettingsScreenState();
}

class _WallDisplaySettingsScreenState
    extends ConsumerState<WallDisplaySettingsScreen> {
  /// What the form started with: the stored settings or the defaults.
  late final DisplaySettings _start =
      widget.display.settings ?? const DisplaySettings();
  late DisplaySettings _settings = _start;
  String? _error;
  bool _saving = false;
  bool _closing = false;

  Future<void> _save() async {
    if (_saving) return;
    final l = context.l10n;
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await withAdministration(
        ref,
        l,
        () => ref
            .read(wallDisplaysProvider)
            .saveSettings(widget.display, _settings),
      );
      if (!mounted) return;
      setState(() => _closing = true);
      Navigator.of(context).pop(l.wallDispSaved(widget.display.name));
    } on WallDisplayException catch (e) {
      if (mounted) setState(() => _error = wallDisplayText(l, e.failure));
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.wallDispNeedsAdmin,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final error = _error;
    final settings = _settings;
    // What is not saved yet counts as a change: saving it is the point.
    // "Never" and "only in the night hours" are new there; what is stored
    // shows before the server has said its version.
    final since104 = ref.watch(serverSinceProvider((2, 104))).value ?? false;
    final never = since104 || settings.idleSeconds == displayIdleNever;
    final nightOnly = since104 || settings.nightOnly;
    final changed = settings != _start || widget.display.settings == null;
    final hint = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    DropdownButtonFormField<int> hours({
      required String label,
      required int value,
      required int other,
      required ValueChanged<int> onChanged,
    }) => DropdownButtonFormField<int>(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: [
        for (var hour = 0; hour < 24; hour++)
          DropdownMenuItem(
            value: hour,
            // The two hours must differ, as on the server.
            enabled: hour != other,
            child: Text(
              l.wallDispHour(hour),
              style: hour == other
                  ? TextStyle(color: theme.disabledColor)
                  : null,
            ),
          ),
      ],
      onChanged: (hour) {
        if (hour != null) onChanged(hour);
      },
    );

    return FormGuard(
      canPop: !_saving && (_closing || settings == _start),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.display.name),
          actions: [
            TextButton(
              onPressed: _saving || !changed ? null : _save,
              child: Text(l.save),
            ),
          ],
          bottom: _saving
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(4),
                  child: LinearProgressIndicator(),
                )
              : null,
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Text(l.wallDispSettings, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(l.wallDispSettingsHint, style: hint),
              if (widget.display.settings == null) ...[
                const SizedBox(height: 8),
                Text(l.wallDispSettingsLocal, style: hint),
              ],
              const SizedBox(height: 20),
              Text(l.wallDispNightLabel, style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: hours(
                      label: l.wallDispNightFrom,
                      value: settings.nightFrom,
                      other: settings.nightUntil,
                      onChanged: (hour) => setState(
                        () => _settings = settings.copyWith(nightFrom: hour),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: hours(
                      label: l.wallDispNightUntil,
                      value: settings.nightUntil,
                      other: settings.nightFrom,
                      onChanged: (hour) => setState(
                        () => _settings = settings.copyWith(nightUntil: hour),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: settings.idleSeconds,
                decoration: InputDecoration(labelText: l.wallDispIdleLabel),
                items: [
                  for (final seconds in displayIdleSteps)
                    if (seconds != displayIdleNever || never)
                      DropdownMenuItem(
                        value: seconds,
                        child: Text(
                          seconds == displayIdleNever
                              ? l.screensaverIdleNever
                              : l.wallDispMinutes(seconds ~/ 60),
                        ),
                      ),
                ],
                onChanged: (seconds) => setState(
                  () => _settings = settings.copyWith(idleSeconds: seconds),
                ),
              ),
              const SizedBox(height: 8),
              if (nightOnly)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.screensaverNightOnlyLabel),
                  value: settings.nightOnly,
                  onChanged: (on) => setState(
                    () => _settings = settings.copyWith(nightOnly: on),
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.wallDispClockLabel),
                value: settings.showClock,
                onChanged: (on) => setState(
                  () => _settings = settings.copyWith(showClock: on),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.wallDispCoverLabel),
                value: settings.coverPhoto,
                onChanged: (on) => setState(
                  () => _settings = settings.copyWith(coverPhoto: on),
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(
                  error,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
