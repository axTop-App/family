import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/health/fasting.dart';
import '../../core/health/health_failure.dart';
import '../../core/widgets/common.dart';
import 'fasting_pane.dart' show fastingClientProvider;
import 'fasting_parts.dart';
import 'health_providers.dart';

/// "Fasten - Einstellungen": the goal, the notifications, the timer's
/// default and the phases on the dial. Every change is saved at once; the
/// sheet then reads the state again, so that a goal change carries the
/// running fast's latest revision.
class FastingSettingsSheet extends ConsumerStatefulWidget {
  const FastingSettingsSheet({
    super.key,
    required this.userId,
    required this.state,
  });

  final int userId;
  final FastingState state;

  @override
  ConsumerState<FastingSettingsSheet> createState() =>
      _FastingSettingsSheetState();
}

class _FastingSettingsSheetState extends ConsumerState<FastingSettingsSheet> {
  late FastingState _state = widget.state;
  var _busy = false;
  String? _status;
  var _failed = false;

  Future<void> _save(Future<void> Function(FastingClient client) change) async {
    final client = ref.read(fastingClientProvider);
    if (client == null || _busy) return;
    final l = context.l10n;
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      await change(client);
      final fresh = await client.state(widget.userId);
      if (!mounted) return;
      setState(() {
        _state = fresh;
        _status = l.fastingSettingsSaved;
        _failed = false;
      });
    } on FastingException catch (e) {
      if (!mounted) return;
      final stale = e.reason == 'FASTING_REVISION_CONFLICT';
      setState(() {
        _failed = true;
        _status = stale
            ? l.fastingConflict
            : switch (e.failure) {
                HealthFailure.refused ||
                HealthFailure.invalid ||
                HealthFailure.notYours => l.fastingSaveError,
                final failure => healthFailureText(l, failure),
              };
      });
      if (stale) {
        try {
          final fresh = await client.state(widget.userId);
          if (mounted) setState(() => _state = fresh);
        } on FastingException {
          // The line above says enough.
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final goal = _state.defaultGoalMinutes ?? 0;
    final status = _status;
    final hint = TextStyle(color: scheme.onSurfaceVariant);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.fastingSettingsTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            FastingGoalChoice(
              key: const ValueKey('fasting settings goal'),
              minutes: _state.defaultGoalMinutes,
              enabled: !_busy,
              onChosen: (minutes) => _save(
                (client) => client.setGoal(minutes, active: _state.active),
              ),
            ),
            const SizedBox(height: 4),
            Text(l.fastingGoalHint, style: hint),
            Text(l.fastingGoalNextHint, style: hint),
            const SizedBox(height: 16),
            Text(l.fastingNotifications, style: theme.textTheme.titleMedium),
            SwitchListTile(
              key: const ValueKey('fasting remind goal'),
              contentPadding: EdgeInsets.zero,
              value: _state.remindGoal,
              title: Text(l.fastingRemindGoalToggle),
              onChanged: _busy || goal <= 0
                  ? null
                  : (on) => _save(
                      (client) => client.saveSettings({'remind_goal': on}),
                    ),
            ),
            SwitchListTile(
              key: const ValueKey('fasting remind next'),
              contentPadding: EdgeInsets.zero,
              value: _state.remindNextStart,
              title: Text(l.fastingRemindNextToggle),
              onChanged: _busy || goal <= 0 || goal >= 1440
                  ? null
                  : (on) => _save(
                      (client) =>
                          client.saveSettings({'remind_next_start': on}),
                    ),
            ),
            Text(l.fastingReminderHint, style: hint),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: const ValueKey('fasting clock default'),
              initialValue: _state.clockMode,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.fastingClockDefault),
              items: [
                DropdownMenuItem(
                  value: 'auto',
                  child: Text(l.fastingClockAuto),
                ),
                DropdownMenuItem(
                  value: 'elapsed',
                  child: Text(l.fastingClockElapsed),
                ),
                DropdownMenuItem(
                  value: 'remaining',
                  child: Text(l.fastingClockRemaining),
                ),
              ],
              onChanged: _busy
                  ? null
                  : (mode) => _save(
                      (client) => client.saveSettings({'clock_mode': mode}),
                    ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: const ValueKey('fasting zone mode'),
              initialValue: _state.zoneMode,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.fastingZoneMode),
              items: [
                DropdownMenuItem(
                  value: 'timer',
                  child: Text(l.fastingZoneTimer),
                ),
                DropdownMenuItem(
                  value: 'educational',
                  child: Text(l.fastingZoneEducational),
                ),
              ],
              onChanged: _busy
                  ? null
                  : (mode) => _save(
                      (client) => client.saveSettings({'zone_mode': mode}),
                    ),
            ),
            if (status != null) ...[
              const SizedBox(height: 12),
              Text(
                status,
                key: const ValueKey('fasting settings status'),
                style: TextStyle(
                  color: _failed ? scheme.error : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
