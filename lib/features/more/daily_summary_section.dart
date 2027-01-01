import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/look/clock.dart';
import '../../core/reminders/daily_summary.dart';
import '../../core/reminders/daily_summary_settings.dart';
import '../../core/widgets/common.dart';
import '../admin/account_action.dart';

/// The daily summary of the account: whether it comes and when. Nothing
/// where the server has none.
class DailySummarySection extends ConsumerStatefulWidget {
  const DailySummarySection({super.key});

  @override
  ConsumerState<DailySummarySection> createState() =>
      _DailySummarySectionState();
}

class _DailySummarySectionState extends ConsumerState<DailySummarySection> {
  /// What the server answered last, newer than what the page began with.
  DailySummary? _kept;

  /// The choice on its way, shown until the server answered.
  DailySummary? _saving;
  bool _told = false;

  Future<void> _save(DailySummary now, {bool? enabled, String? time}) async {
    if (_saving != null) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(
      () => _saving = DailySummary(
        enabled: enabled ?? now.enabled,
        time: time ?? now.time,
      ),
    );
    try {
      final kept = await ref
          .read(dailySummarySettingsProvider)
          .save(enabled: enabled, time: time, language: l.localeName);
      if (mounted) setState(() => _kept = kept);
    } on AccountException catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              accountErrorText(l, e, ref.read(adminUnlockProvider).stage),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  Future<void> _chooseTime(DailySummary now) async {
    final chosen = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: now.hour, minute: now.minute),
    );
    if (chosen == null || !mounted) return;
    String two(int n) => '$n'.padLeft(2, '0');
    final time = '${two(chosen.hour)}:${two(chosen.minute)}';
    if (time != now.time) await _save(now, time: time);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final read = ref.watch(dailySummaryProvider);
    final summary = _saving ?? _kept ?? read.value;
    if (summary == null && !read.hasError) return const SizedBox.shrink();
    if (summary != null && !_told) {
      _told = true;
      unawaited(
        ref.read(dailySummarySettingsProvider).tellLanguage(l.localeName),
      );
    }
    final busy = _saving != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l.dailySummaryTitle),
        Card(
          clipBehavior: Clip.antiAlias,
          child: summary == null
              ? ListTile(
                  title: Text(l.errorServer),
                  trailing: TextButton(
                    onPressed: () => ref.invalidate(dailySummaryProvider),
                    child: Text(l.retry),
                  ),
                )
              : Column(
                  children: [
                    SwitchListTile(
                      key: const ValueKey('daily summary'),
                      title: Text(l.dailySummarySwitch),
                      value: summary.enabled,
                      onChanged: busy
                          ? null
                          : (on) => _save(summary, enabled: on),
                    ),
                    if (summary.enabled)
                      ListTile(
                        key: const ValueKey('daily summary time'),
                        leading: const Icon(Icons.schedule_outlined),
                        title: Text(l.dailySummaryTime),
                        trailing: Text(
                          clockOfText(summary.time, l.localeName),
                          style: theme.textTheme.bodyLarge,
                        ),
                        onTap: busy ? null : () => _chooseTime(summary),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Text(
                        l.dailySummaryHint,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
