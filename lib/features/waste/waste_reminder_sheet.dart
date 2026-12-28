import 'package:material_ui/material_ui.dart';

import '../../core/reminders/area_reminder_settings.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../../core/look/clock.dart';

/// "Am Vortag um 08:00", or "Aus".
String wasteReminderText(AppLocalizations l, WasteReminderSetting setting) =>
    setting.enabled
    ? l.wasteReminderLine(
        l.wasteReminderDays(setting.offsetDays),
        clockOfText(setting.time, l.localeName),
      )
    : l.reminderSettingOff;

/// Whether the sheet stays open after [failure]: something that can be
/// tried again or put right there.
bool settingStaysOpen(SettingFailure failure) => const {
  SettingFailure.offline,
  SettingFailure.unanswered,
  SettingFailure.temporary,
  SettingFailure.invalid,
}.contains(failure);

/// Lets the person set whether and when they are reminded of one kind of
/// waste, and saves it with [save].
Future<void> showWasteReminderSheet(
  BuildContext context, {
  required WasteReminderSetting setting,
  required Future<SettingFailure?> Function(WasteReminderSetting) save,
}) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => WasteReminderSheet(setting: setting, save: save),
);

class WasteReminderSheet extends StatefulWidget {
  const WasteReminderSheet({
    super.key,
    required this.setting,
    required this.save,
  });

  final WasteReminderSetting setting;
  final Future<SettingFailure?> Function(WasteReminderSetting) save;

  @override
  State<WasteReminderSheet> createState() => _WasteReminderSheetState();
}

class _WasteReminderSheetState extends State<WasteReminderSheet> {
  late WasteReminderSetting _setting = widget.setting;
  bool _saving = false;
  SettingFailure? _failure;

  Future<void> _pickTime() async {
    final parts = _setting.time.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts.first) ?? 8,
        minute: int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0,
      ),
    );
    if (picked == null || !mounted) return;
    String two(int value) => value.toString().padLeft(2, '0');
    setState(
      () => _setting = _setting.copyWith(
        time: '${two(picked.hour)}:${two(picked.minute)}',
      ),
    );
  }

  Future<void> _save() async {
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _failure = null;
    });
    final failure = await widget.save(_setting);
    if (!mounted) return;
    if (failure != null && settingStaysOpen(failure)) {
      setState(() {
        _saving = false;
        _failure = failure;
      });
      return;
    }
    navigator.pop();
    // The sign-in screen says itself why it shows.
    if (failure == null || failure == SettingFailure.signedOut) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.settingFailure(failure.name))));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final failure = _failure;
    final on = _setting.enabled;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          8,
          0,
          8,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                l.wasteReminderSheetTitle(_setting.name),
                style: theme.textTheme.titleLarge,
              ),
            ),
            SwitchListTile(
              title: Text(l.wasteReminderSwitch),
              value: on,
              onChanged: _saving
                  ? null
                  : (value) => setState(
                      () => _setting = _setting.copyWith(enabled: value),
                    ),
            ),
            ListTile(
              enabled: on && !_saving,
              title: Text(l.wasteReminderWhen),
              trailing: DropdownButton<int>(
                value: _setting.offsetDays.clamp(0, maxWasteReminderDays),
                onChanged: on && !_saving
                    ? (days) => setState(
                        () => _setting = _setting.copyWith(offsetDays: days),
                      )
                    : null,
                items: [
                  for (var days = 0; days <= maxWasteReminderDays; days++)
                    DropdownMenuItem(
                      value: days,
                      child: Text(l.wasteReminderDays(days)),
                    ),
                ],
              ),
            ),
            ListTile(
              enabled: on && !_saving,
              title: Text(l.wasteReminderTime),
              trailing: Text(
                clockOfText(_setting.time, l.localeName),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: on ? null : scheme.onSurfaceVariant,
                ),
              ),
              onTap: _pickTime,
            ),
            if (failure != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline, color: scheme.error, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l.settingFailure(failure.name),
                        style: TextStyle(color: scheme.error),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l.cancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(l.save),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
