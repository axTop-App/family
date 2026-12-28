import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/money/money.dart';
import '../../core/money/money_admin.dart';
import '../../core/widgets/common.dart';
import '../admin/account_action.dart';
import '../../core/look/clock.dart' show FormatsScope;

/// Opens "Gutschrift nach Plan" for [account]; `true` once the plan was
/// saved or ended.
Future<bool?> showMoneyPlanSheet(
  BuildContext context,
  HouseholdAccount account,
) => showModalBottomSheet<bool>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => MoneyPlanSheet(account: account),
);

/// Sets how much an account gets every week or month, pauses or ends it,
/// with the administration.
class MoneyPlanSheet extends ConsumerStatefulWidget {
  const MoneyPlanSheet({super.key, required this.account});

  final HouseholdAccount account;

  @override
  ConsumerState<MoneyPlanSheet> createState() => _MoneyPlanSheetState();
}

class _MoneyPlanSheetState extends ConsumerState<MoneyPlanSheet> {
  late final MoneyPlan? _plan = widget.account.account.plan;
  late final _amount = TextEditingController(
    text: switch (_plan) {
      final plan? => _amountInput(plan.amount),
      null => '',
    },
  );
  late bool _monthly = _plan?.monthly ?? false;
  late int _weekday = !(_plan?.monthly ?? true)
      ? _plan?.anchorDay ?? DateTime.monday
      : DateTime.monday;
  late int _monthDay = (_plan?.monthly ?? false) ? _plan?.anchorDay ?? 1 : 1;
  late bool _paused = _plan?.paused ?? false;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  MoneyAccount get _account => widget.account.account;

  /// The amount as it is typed: "2,50", or "5" where nothing follows.
  String _amountInput(int minor) {
    final digits = widget.account.account.digits;
    final text = amountText(minor, digits);
    return text.endsWith('.${'0' * digits}') && digits > 0
        ? text.substring(0, text.length - digits - 1)
        : text.replaceAll('.', ',');
  }

  int? get _minor => parseAmount(_amount.text, _account.digits);

  Future<void> _run(Future<void> Function() change, String done) async {
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await withBooking(ref, l, change);
      if (!mounted) return;
      navigator.pop(true);
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(done)));
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.moneyAdminNeedsAdmin,
        );
      });
    }
  }

  void _save(int minor) {
    final l = context.l10n;
    _run(
      () => ref
          .read(moneyAdminProvider)
          .savePlan(
            userId: widget.account.userId,
            minor: minor,
            digits: _account.digits,
            monthly: _monthly,
            anchorDay: _monthly ? _monthDay : _weekday,
            paused: _paused,
          ),
      l.moneyPlanSaved(widget.account.name),
    );
  }

  Future<void> _end() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.moneyPlanEndTitle(widget.account.name),
      detail: l.moneyPlanEndBody,
      confirm: l.moneyPlanEnd,
    );
    if (!sure || !mounted) return;
    await _run(
      () => ref.read(moneyAdminProvider).endPlan(widget.account.userId),
      l.moneyPlanEnded(widget.account.name),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final minor = _minor;
    final error = _error;
    // 1 January 2024 was a Monday.
    final weekdays = DateFormat.EEEE(locale);

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.moneyPlanTitle(widget.account.name),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              enabled: !_sending,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                LengthLimitingTextInputFormatter(16),
              ],
              decoration: InputDecoration(
                labelText: l.moneyAmountLabel,
                suffixText: _account.currency,
                errorText: _amount.text.isNotEmpty && minor == null
                    ? l.moneyAdminAmountInvalid
                    : null,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: false,
                  label: Text(l.moneyPlanRhythmWeekly),
                ),
                ButtonSegment(
                  value: true,
                  label: Text(l.moneyPlanRhythmMonthly),
                ),
              ],
              selected: {_monthly},
              onSelectionChanged: _sending
                  ? null
                  : (chosen) => setState(() => _monthly = chosen.single),
            ),
            const SizedBox(height: 16),
            if (_monthly)
              DropdownMenu<int>(
                key: const ValueKey('month-day'),
                initialSelection: _monthDay,
                enabled: !_sending,
                expandedInsets: EdgeInsets.zero,
                label: Text(l.moneyPlanMonthDay),
                helperText: l.moneyPlanMonthDayHint,
                onSelected: (day) {
                  if (day != null) setState(() => _monthDay = day);
                },
                dropdownMenuEntries: [
                  for (var day = 1; day <= 31; day++)
                    DropdownMenuEntry(value: day, label: '$day.'),
                ],
              )
            else
              DropdownMenu<int>(
                key: const ValueKey('weekday'),
                initialSelection: _weekday,
                enabled: !_sending,
                expandedInsets: EdgeInsets.zero,
                label: Text(l.moneyPlanWeekday),
                onSelected: (day) {
                  if (day != null) setState(() => _weekday = day);
                },
                dropdownMenuEntries: [
                  for (final day in FormatsScope.of(context).weekdays)
                    DropdownMenuEntry(
                      value: day,
                      label: weekdays.format(DateTime(2024, 1, day)),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.moneyPlanPause),
              value: _paused,
              onChanged: _sending
                  ? null
                  : (value) => setState(() => _paused = value),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline, color: scheme.error, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(error, style: TextStyle(color: scheme.error)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (_plan != null)
                  TextButton(
                    onPressed: _sending ? null : _end,
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    child: Text(l.moneyPlanEnd),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _sending || minor == null
                      ? null
                      : () => _save(minor),
                  child: Text(l.save),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
