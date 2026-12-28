import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/household_options.dart';
import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';

/// What an admin sets for the whole household in the parts of the web app:
/// budgets, cycle, payment tasks, subtasks, the quick-start templates of
/// the shift plan, the length of a new event and how long an expired
/// countdown stays. Each change is saved at once with the administration.
class HouseholdOptionsScreen extends ConsumerStatefulWidget {
  const HouseholdOptionsScreen({super.key});

  @override
  ConsumerState<HouseholdOptionsScreen> createState() =>
      _HouseholdOptionsScreenState();
}

class _HouseholdOptionsScreenState
    extends ConsumerState<HouseholdOptionsScreen> {
  HouseholdOptions? _options;

  /// Why the page could not load; `null` while it loads or once it did.
  String? _failed;
  bool _saving = false;

  /// Counts the answers, so that a choice that did not happen is shown as
  /// the server keeps it.
  int _shown = 0;

  /// The grace period of the countdowns, saved when it is confirmed or
  /// left, as in the web app.
  final _grace = TextEditingController();
  final _graceFocus = FocusNode();
  String? _graceError;

  /// The name of the instance, saved with its button.
  final _name = TextEditingController();

  HouseholdOptionsService get _service => ref.read(householdOptionsProvider);

  @override
  void initState() {
    super.initState();
    _graceFocus.addListener(() {
      if (!_graceFocus.hasFocus) unawaited(_saveGrace());
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    _grace.dispose();
    _graceFocus.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _saveGrace() async {
    final options = _options;
    if (options == null || _saving || !mounted) return;
    final l = context.l10n;
    final days = parseGraceDays(_grace.text);
    if (days == null) {
      setState(() => _graceError = l.graceDaysInvalid(maxCountdownGraceDays));
      return;
    }
    setState(() => _graceError = null);
    _grace.text = '$days';
    if (days == options.graceDays) return;
    await _save({'countdown_grace_days': days}, l.graceDaysSaved);
    // What the server keeps, also where it refused.
    if (mounted) _grace.text = '${_options?.graceDays ?? days}';
  }

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final options = await _service.read();
      if (mounted) {
        _grace.text = '${options.graceDays}';
        _name.text = options.appName;
        setState(() => _options = options);
      }
    } on AccountException catch (e) {
      if (mounted) {
        setState(
          () => _failed = accountErrorText(
            context.l10n,
            e,
            ref.read(adminUnlockProvider).stage,
          ),
        );
      }
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Sends [name] as the name of the instance; an empty one makes the
  /// server take its own again. The field then shows what the server
  /// keeps, and what was typed where it refused.
  Future<void> _saveName(String name) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final kept = await _save({
      'app_name': name.trim(),
    }, context.l10n.appNameSaved);
    if (kept != null && mounted) _name.text = kept.appName;
  }

  /// Saves [change] and says [saved]; what the server keeps then, `null`
  /// where it did not take it.
  Future<HouseholdOptions?> _save(
    Map<String, Object?> change,
    String saved,
  ) async {
    if (_saving) return null;
    final l = context.l10n;
    setState(() => _saving = true);
    try {
      final kept = await withAdministration(
        ref,
        l,
        () => _service.save(change),
      );
      if (!mounted) return null;
      setState(() => _options = kept);
      _say(saved);
      return kept;
    } on AccountException catch (e) {
      if (mounted) {
        _say(
          adminErrorText(
            l,
            e,
            ref.read(adminUnlockProvider).stage,
            signedOut: l.householdOptionsNeedsAdmin,
          ),
        );
      }
      return null;
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _shown++;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final options = _options;
    return Scaffold(
      appBar: AppBar(title: Text(l.householdOptionsTitle)),
      body: switch ((options, _failed)) {
        (_, final String failed) => AdminLoadFailed(
          text: failed,
          onRetry: _load,
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final HouseholdOptions options, _) => AbsorbPointer(
          absorbing: _saving,
          child: ListView(
            key: const ValueKey('household options'),
            padding: const EdgeInsets.only(bottom: 24),
            children: _parts(context, l, options),
          ),
        ),
      },
    );
  }

  List<Widget> _parts(
    BuildContext context,
    AppLocalizations l,
    HouseholdOptions options,
  ) {
    final theme = Theme.of(context);
    Widget title(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
    Widget hint(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
    Widget toggle(
      String key,
      String label,
      bool value,
      Map<String, Object?> Function(bool on) change,
      String saved,
    ) => SwitchListTile(
      key: ValueKey('option $key'),
      title: Text(label),
      value: value,
      onChanged: (on) => unawaited(_save(change(on), saved)),
    );
    final lengths = {...eventLengths, options.eventLength}.toList()..sort();
    return [
      title(l.appNameTitle),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: TextField(
          key: const ValueKey('option app name'),
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          inputFormatters: [LengthLimitingTextInputFormatter(maxAppNameLength)],
          decoration: InputDecoration(
            labelText: l.appNameLabel,
            hintText: defaultAppName,
            helperText: l.appNameHint,
            helperMaxLines: 4,
          ),
          onSubmitted: (name) {
            if (name.trim() != options.appName) unawaited(_saveName(name));
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton(
              key: const ValueKey('option app name reset'),
              onPressed: () => unawaited(_saveName('')),
              child: Text(l.appNameReset),
            ),
            ValueListenableBuilder(
              valueListenable: _name,
              builder: (context, typed, _) => FilledButton.tonal(
                key: const ValueKey('option app name save'),
                onPressed: typed.text.trim() == options.appName
                    ? null
                    : () => unawaited(_saveName(typed.text)),
                child: Text(l.save),
              ),
            ),
          ],
        ),
      ),
      title(l.moduleBudget),
      toggle(
        'budget',
        l.householdOptionsBudgetLabel,
        options.personalBudgets,
        (on) => {'budget_mode': on ? 'personal' : 'shared'},
        l.householdOptionsBudgetSaved,
      ),
      hint(l.householdOptionsBudgetHint),
      title(l.moduleHealth),
      toggle(
        'cycle',
        l.householdOptionsCycleLabel,
        options.cycle,
        (on) => {'health_cycle_enabled': on},
        l.householdOptionsCycleSaved,
      ),
      hint(l.householdOptionsCycleHint),
      title(l.moduleHousekeeping),
      toggle(
        'payment tasks',
        l.householdOptionsPaymentTasksLabel,
        options.paymentTasks,
        (on) => {'housekeeping_payment_tasks': on},
        l.householdOptionsPaymentTasksSaved,
      ),
      hint(l.householdOptionsPaymentTasksHint),
      title(l.navTasks),
      toggle(
        'subtasks',
        l.householdOptionsSubtasksLabel,
        options.subtasksExpanded,
        (on) => {'tasks_subtasks_expanded': on},
        l.householdOptionsSubtasksSaved,
      ),
      hint(l.householdOptionsSubtasksHint),
      toggle(
        'creator',
        l.householdOptionsCreatorLabel,
        options.showCreator,
        (on) => {'tasks_show_creator': on},
        l.householdOptionsCreatorSaved,
      ),
      hint(l.householdOptionsCreatorHint),
      title('${l.moduleSchedule} · ${l.householdOptionsTemplatesTitle}'),
      for (final (key, label) in [
        ('work', l.householdOptionsTemplateWork),
        ('school', l.householdOptionsTemplateSchool),
        ('university', l.householdOptionsTemplateUniversity),
      ])
        toggle(
          'template $key',
          label,
          !options.hiddenTemplates.contains(key),
          (on) => options.showTemplate(key, on),
          l.householdOptionsTemplatesSaved,
        ),
      hint(l.householdOptionsTemplatesHint),
      title(l.moduleCalendar),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: DropdownButtonFormField<int>(
          key: ValueKey('option event length $_shown ${options.eventLength}'),
          initialValue: options.eventLength,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: l.householdOptionsEventLengthLabel,
            helperText: l.householdOptionsEventLengthHint,
            helperMaxLines: 3,
          ),
          items: [
            for (final minutes in lengths)
              DropdownMenuItem(
                value: minutes,
                child: Text(l.householdOptionsMinutes(minutes)),
              ),
          ],
          onChanged: (minutes) {
            if (minutes != null && minutes != options.eventLength) {
              unawaited(
                _save({
                  'calendar_default_duration': minutes,
                }, l.householdOptionsEventLengthSaved),
              );
            }
          },
        ),
      ),
      title(l.todayCountdowns),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: TextField(
          key: const ValueKey('option grace days'),
          controller: _grace,
          focusNode: _graceFocus,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(3),
          ],
          decoration: InputDecoration(
            labelText: l.graceDaysLabel,
            helperText: l.graceDaysHint,
            helperMaxLines: 4,
            errorText: _graceError,
            errorMaxLines: 2,
          ),
          onChanged: (_) {
            if (_graceError != null) setState(() => _graceError = null);
          },
          onSubmitted: (_) => unawaited(_saveGrace()),
        ),
      ),
      if (_saving) ...[
        const SizedBox(height: 16),
        const Center(child: CircularProgressIndicator()),
      ],
    ];
  }
}
