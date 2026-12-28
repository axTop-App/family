import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/money/money.dart';
import '../../core/money/money_admin.dart';
import '../../core/widgets/common.dart';
import '../admin/account_action.dart';

/// Opens "Buchen" for [account]; `true` once something was booked.
Future<bool?> showMoneyBookSheet(
  BuildContext context,
  HouseholdAccount account,
) => showModalBottomSheet<bool>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => MoneyBookSheet(account: account),
);

/// Books money onto an account or takes it off, with the administration.
/// The account of a former member is only paid out.
class MoneyBookSheet extends ConsumerStatefulWidget {
  const MoneyBookSheet({super.key, required this.account, this.newKey});

  final HouseholdAccount account;

  /// Makes the key of a try; a fresh UUID unless a test says otherwise.
  final String Function()? newKey;

  @override
  ConsumerState<MoneyBookSheet> createState() => _MoneyBookSheetState();
}

class _MoneyBookSheetState extends ConsumerState<MoneyBookSheet> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  late bool _debit = widget.account.former;
  bool _sending = false;
  String? _error;

  /// The key of the last try and the values it was sent with: the same
  /// values go again under the same key, so that they book once.
  String? _key;
  String? _keyFor;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  MoneyAccount get _account => widget.account.account;

  int? get _minor => parseAmount(_amount.text, _account.digits);

  String _money(int minor) => formatMoney(
    minor,
    _account.digits,
    _account.currency,
    Localizations.localeOf(context).toLanguageTag(),
  );

  Future<void> _send(int minor) async {
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final reason = _reason.text.trim();
    final values = '$_debit|$minor|$reason';
    if (_keyFor != values) {
      _key = (widget.newKey ?? () => const Uuid().v4())();
      _keyFor = values;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final outcome = await withBooking(
        ref,
        l,
        () => ref
            .read(moneyAdminProvider)
            .book(
              userId: widget.account.userId,
              credit: !_debit,
              minor: minor,
              digits: _account.digits,
              reason: reason.isEmpty ? null : reason,
              key: _key!,
            ),
      );
      if (!mounted) return;
      switch (outcome) {
        case MoneyBooked(:final balance):
          navigator.pop(true);
          messenger
            ..clearSnackBars()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  _debit
                      ? l.moneyAdminDebited(
                          _money(minor),
                          widget.account.name,
                          _money(balance),
                        )
                      : l.moneyAdminCredited(
                          _money(minor),
                          widget.account.name,
                          _money(balance),
                        ),
                ),
              ),
            );
        case MoneyNotCovered():
          setState(() {
            _sending = false;
            _error = l.moneyAmountTooMuch;
          });
        case MoneyDeactivated():
          setState(() {
            _sending = false;
            _debit = true;
            _error = l.moneyAdminFormerOnly;
          });
      }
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

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final minor = _minor;
    final balance = _account.balance;
    final tooMuch = _debit && minor != null && minor > balance;
    final after = minor == null || tooMuch
        ? null
        : balance + (_debit ? -minor : minor);
    final error = _error;
    final former = widget.account.former;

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
              l.moneyAdminBookTitle(widget.account.name),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              l.moneyAdminBalance(_money(balance)),
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            if (former)
              Text(l.moneyAdminFormerOnly)
            else
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: false,
                    label: Text(l.moneyAdminCredit),
                    icon: const Icon(Icons.add),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text(l.moneyAdminDebit),
                    icon: const Icon(Icons.remove),
                  ),
                ],
                selected: {_debit},
                onSelectionChanged: _sending
                    ? null
                    : (chosen) => setState(() => _debit = chosen.single),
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
                helperText: after == null
                    ? null
                    : l.moneyAdminAfter(_money(after)),
                errorText: tooMuch
                    ? l.moneyAmountTooMuch
                    : _amount.text.isNotEmpty && minor == null
                    ? l.moneyAdminAmountInvalid
                    : null,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              enabled: !_sending,
              maxLength: maxMoneyReason,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l.moneyAdminReason,
                border: const OutlineInputBorder(),
              ),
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
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  // Locked while a booking is on its way.
                  onPressed: _sending || minor == null || tooMuch
                      ? null
                      : () => _send(minor),
                  child: Text(_debit ? l.moneyAdminDebit : l.moneyAdminCredit),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
