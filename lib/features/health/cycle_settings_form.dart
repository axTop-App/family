import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/health/cycle.dart';
import '../../core/health/cycle_forecast.dart';
import '../../core/health/health_failure.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import 'cycle_parts.dart';
import 'cycle_period_form.dart' show CycleVisibilityField;
import 'health_providers.dart';

/// What the cycle's settings get.
class CycleSettingsArgs {
  const CycleSettingsArgs({
    required this.settings,
    required this.stats,
    required this.today,
  });

  final CycleSettings settings;

  /// What the forecast takes now: the lengths shown where none is set.
  final CycleStats stats;

  /// `YYYY-MM-DD`.
  final String today;
}

/// The choices for "Periode-Erinnerung"; `null` is off.
const cycleRemindDays = [null, 0, 1, 2, 3, 5, 7, 10, 14];

/// The choices for the reminder of the partner.
const cyclePartnerDays = [0, 1, 2, 3, 5, 7];

String cycleContraceptionText(AppLocalizations l, String? value) =>
    switch (value) {
      'none' => l.cycleContraceptionNone,
      'pill' => l.cycleContraceptionPill,
      'hormonal_iud' => l.cycleContraceptionHormonalIud,
      'copper_iud' => l.cycleContraceptionCopperIud,
      'implant' => l.cycleContraceptionImplant,
      'injection' => l.cycleContraceptionInjection,
      'patch' => l.cycleContraceptionPatch,
      'ring' => l.cycleContraceptionRing,
      'condom' => l.cycleContraceptionCondom,
      'other' => l.cycleContraceptionOther,
      _ => l.cycleSettingsContraceptionUnset,
    };

/// "Zyklus-Einstellungen": the fields of the web app's dialog, saved whole.
/// Pops `true` once saved.
class CycleSettingsForm extends ConsumerStatefulWidget {
  const CycleSettingsForm({super.key, required this.args});

  final CycleSettingsArgs args;

  @override
  ConsumerState<CycleSettingsForm> createState() => _CycleSettingsFormState();
}

class _CycleSettingsFormState extends ConsumerState<CycleSettingsForm> {
  late final TextEditingController _cycle;
  late final TextEditingController _period;
  late final TextEditingController _luteal;
  late bool _fertility;
  String? _contraception;
  late bool _perimenopause;
  late bool _pms;
  int? _partner;
  late int _partnerDays;
  late String _visibility;
  int? _remind;
  late bool _remindLog;
  late bool _pregnancy;
  String? _due;
  var _busy = false;
  var _tried = false;
  String? _error;

  /// Why setting all entries failed: shown at its button.
  String? _bulkError;
  final _scroll = ScrollController();

  CycleSettings get _before => widget.args.settings;

  @override
  void initState() {
    super.initState();
    final s = _before;
    _cycle = TextEditingController(text: s.cycleLength?.toString() ?? '');
    _period = TextEditingController(text: s.periodLength?.toString() ?? '');
    _luteal = TextEditingController(text: '${s.lutealLength ?? 14}');
    _fertility = s.trackFertility;
    _contraception = cycleContraception.contains(s.contraception)
        ? s.contraception
        : null;
    _perimenopause = s.perimenopause;
    _pms = s.showPms;
    _partner = s.eligiblePartners.containsKey(s.notifyPartnerUserId)
        ? s.notifyPartnerUserId
        : null;
    _partnerDays = cyclePartnerDays.contains(s.notifyPartnerDaysBefore)
        ? s.notifyPartnerDaysBefore!
        : 0;
    _visibility = s.defaultVisibility;
    _remind = cycleRemindDays.contains(s.remindPeriodDaysBefore)
        ? s.remindPeriodDaysBefore
        : null;
    _remindLog = s.remindLogDaily;
    _pregnancy = s.pregnancyMode;
    _due = s.pregnancyDueDate;
  }

  @override
  void dispose() {
    _cycle.dispose();
    _period.dispose();
    _luteal.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// `null` for empty; [_wrong] for a number out of [first]..[last].
  static const _wrong = -1;
  int? _number(TextEditingController field, int first, int last) {
    final text = field.text.trim();
    if (text.isEmpty) return null;
    final value = int.tryParse(text);
    return value == null || value < first || value > last ? _wrong : value;
  }

  String? _fault(TextEditingController field, int first, int last) =>
      _tried && _number(field, first, last) == _wrong
      ? context.l10n.cycleWholeDays(first, last)
      : null;

  Future<void> _pickDue() async {
    FocusScope.of(context).unfocus();
    final today = cycleDay(widget.args.today)!;
    final first = today.subtract(const Duration(days: 40));
    final last = today.add(const Duration(days: 300));
    var at = cycleDay(_due ?? widget.args.today)!;
    if (at.isBefore(first)) at = first;
    if (at.isAfter(last)) at = last;
    final day = await showDatePicker(
      context: context,
      initialDate: DateTime(at.year, at.month, at.day),
      firstDate: DateTime(first.year, first.month, first.day),
      lastDate: DateTime(last.year, last.month, last.day),
    );
    if (day == null || !mounted) return;
    setState(() => _due = cycleKey(DateTime.utc(day.year, day.month, day.day)));
  }

  /// Sets every own entry to the visibility chosen above, after asking;
  /// the form itself need not be saved for it.
  Future<void> _applyToAll() async {
    final l = context.l10n;
    final label = _visibility == 'family'
        ? l.healthVisibilityFamily
        : l.healthVisibilityPrivate;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l.cycleSettingsApplyToAllConfirm(label)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          TextButton(
            key: const ValueKey('cycle settings apply confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.fastingConfirm),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final client = ref.read(cycleClientProvider);
    if (client == null) return;
    setState(() {
      _busy = true;
      _bulkError = null;
    });
    try {
      final done = await client.applyVisibility(_visibility);
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              l.cycleSettingsApplyToAllDone(done.periods + done.logs),
            ),
          ),
        );
    } on CycleException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _bulkError = e.failure == HealthFailure.invalid
            ? l.cycleSaveError
            : healthFailureText(l, e.failure);
      });
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final l = context.l10n;
    setState(() => _tried = true);
    final cycle = _number(_cycle, 15, 60);
    final period = _number(_period, 1, 15);
    final luteal = _number(_luteal, 8, 18);
    if (cycle == _wrong || period == _wrong || luteal == _wrong) {
      // The three lengths are at the top: show what is wrong.
      await _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
      return;
    }
    final client = ref.read(cycleClientProvider);
    if (client == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await client.saveSettings(
        CycleSettings(
          cycleLength: cycle,
          periodLength: period,
          lutealLength: luteal ?? 14,
          trackFertility: _fertility,
          pregnancyMode: _pregnancy,
          pregnancyDueDate: _due,
          defaultVisibility: _visibility,
          remindPeriodDaysBefore: _remind,
          remindLogDaily: _remindLog,
          contraception: _contraception,
          perimenopause: _perimenopause,
          showPms: _pms,
          notifyPartnerUserId: _partner,
          notifyPartnerDaysBefore: _partner == null ? null : _partnerDays,
        ),
      );
      if (mounted) context.pop(true);
    } on CycleException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.failure == HealthFailure.invalid
            ? l.cycleSaveError
            : healthFailureText(l, e.failure);
      });
    }
  }

  Widget _days(
    String name,
    TextEditingController field,
    String label,
    int first,
    int last, {
    String? auto,
  }) => TextField(
    key: ValueKey('cycle settings $name'),
    controller: field,
    keyboardType: TextInputType.number,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(2),
    ],
    onChanged: (_) {
      if (_tried) setState(() {});
    },
    decoration: InputDecoration(
      labelText: label,
      hintText: auto,
      // So that the value reckoned shows while the field is empty.
      floatingLabelBehavior: auto == null ? null : FloatingLabelBehavior.always,
      suffixText: context.l10n.cycleSettingsDaysUnit,
      errorText: _fault(field, first, last),
    ),
  );

  Widget _switch(
    String name,
    String title,
    bool value,
    ValueChanged<bool> onChanged, {
    String? hint,
  }) => SwitchListTile(
    key: ValueKey('cycle settings $name'),
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: hint == null ? null : Text(hint),
    value: value,
    onChanged: _busy ? null : (on) => setState(() => onChanged(on)),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final stats = widget.args.stats;
    final partners = _before.eligiblePartners;
    String days(int? value) => switch (value) {
      null => l.cycleSettingsRemindOff,
      0 => l.cycleSettingsRemindSameDay,
      final n => l.cycleDays(n),
    };
    return UnsavedGuard(
      held: () => [
        _cycle.text,
        _period.text,
        _luteal.text,
        _fertility,
        _contraception,
        _perimenopause,
        _pms,
        _partner,
        _partnerDays,
        _visibility,
        _remind,
        _remindLog,
        _pregnancy,
        _due,
      ],
      fields: [_cycle, _period, _luteal],
      busy: _busy,
      child: Scaffold(
        appBar: AppBar(title: Text(l.cycleSettingsTitle)),
        body: SafeArea(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            children: [
              _days(
                'cycle',
                _cycle,
                l.cycleSettingsCycleLength,
                15,
                60,
                auto: '${stats.avgCycle}',
              ),
              const SizedBox(height: 12),
              _days(
                'period',
                _period,
                l.cycleSettingsPeriodLength,
                1,
                15,
                auto: '${stats.avgPeriod}',
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(l.cycleSettingsAutoHint, style: muted),
              ),
              const SizedBox(height: 12),
              _days('luteal', _luteal, l.cycleSettingsLutealLength, 8, 18),
              const SizedBox(height: 8),
              _switch(
                'fertility',
                l.cycleSettingsTrackFertility,
                _fertility,
                (on) => _fertility = on,
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                key: const ValueKey('cycle settings contraception'),
                initialValue: _contraception,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l.cycleSettingsContraception,
                  helperText: l.cycleSettingsContraceptionHint,
                  helperMaxLines: 3,
                ),
                items: [
                  for (final value in [null, ...cycleContraception])
                    DropdownMenuItem(
                      value: value,
                      child: Text(cycleContraceptionText(l, value)),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _contraception = value),
              ),
              const SizedBox(height: 8),
              _switch(
                'perimenopause',
                l.cycleSettingsPerimenopauseMode,
                _perimenopause,
                (on) => _perimenopause = on,
                hint: l.cycleSettingsPerimenopauseModeHint,
              ),
              _switch('pms', l.cycleSettingsShowPms, _pms, (on) => _pms = on),
              const SizedBox(height: 8),
              DropdownButtonFormField<int?>(
                key: const ValueKey('cycle settings partner'),
                initialValue: _partner,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l.cycleSettingsNotifyPartner,
                  helperText: partners.isEmpty
                      ? l.cycleSettingsNotifyPartnerNoEligible
                      : l.cycleSettingsNotifyPartnerHint,
                  helperMaxLines: 3,
                ),
                items: [
                  DropdownMenuItem(child: Text(l.cycleSettingsRemindOff)),
                  for (final MapEntry(:key, :value) in partners.entries)
                    DropdownMenuItem(value: key, child: Text(value)),
                ],
                onChanged: _busy || partners.isEmpty
                    ? null
                    : (value) => setState(() => _partner = value),
              ),
              if (_partner != null) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  key: const ValueKey('cycle settings partner days'),
                  initialValue: _partnerDays,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l.cycleSettingsNotifyPartnerDaysBefore,
                  ),
                  items: [
                    for (final value in cyclePartnerDays)
                      DropdownMenuItem(value: value, child: Text(days(value))),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _partnerDays = value ?? 0),
                ),
              ],
              const Divider(height: 32),
              CycleVisibilityField(
                value: _visibility,
                label: l.cycleSettingsDefaultVisibility,
                onChanged: (value) => setState(() => _visibility = value),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(l.cycleSettingsDefaultVisibilityHint, style: muted),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton(
                  key: const ValueKey('cycle settings apply'),
                  onPressed: _busy ? null : _applyToAll,
                  child: Text(
                    l.cycleSettingsApplyToAllValue(
                      _visibility == 'family'
                          ? l.healthVisibilityFamily
                          : l.healthVisibilityPrivate,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(l.cycleSettingsApplyToAllHint, style: muted),
              ),
              if (_bulkError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _bulkError!,
                    key: const ValueKey('cycle settings apply error'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              const Divider(height: 32),
              DropdownButtonFormField<int?>(
                key: const ValueKey('cycle settings remind'),
                initialValue: _remind,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l.cycleSettingsRemindPeriodDaysBefore,
                  helperText: l.cycleSettingsRemindPeriodDaysBeforeHint,
                  helperMaxLines: 3,
                ),
                items: [
                  for (final value in cycleRemindDays)
                    DropdownMenuItem(value: value, child: Text(days(value))),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _remind = value),
              ),
              _switch(
                'remind log',
                l.cycleSettingsRemindLogDaily,
                _remindLog,
                (on) => _remindLog = on,
              ),
              const Divider(height: 32),
              _switch(
                'pregnancy',
                l.cycleSettingsPregnancyMode,
                _pregnancy,
                (on) => _pregnancy = on,
                hint: l.cycleSettingsPregnancyHint,
              ),
              if (_pregnancy)
                InkWell(
                  key: const ValueKey('cycle settings due'),
                  onTap: _busy ? null : _pickDue,
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: l.cycleSettingsDueDate,
                      suffixIcon: const Icon(Icons.event_outlined),
                    ),
                    child: Text(_due == null ? '' : numericDateOfKey(_due!)),
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    _error!,
                    key: const ValueKey('cycle settings error'),
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              const SizedBox(height: 24),
              FilledButton(
                key: const ValueKey('cycle settings save'),
                onPressed: _busy ? null : _save,
                child: Text(l.save),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
