import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/money/money.dart';
import '../../core/money/money_failure.dart';
import '../../core/widgets/common.dart';
import 'money_providers.dart';

/// Sends one request; `null` when the server filed it.
typedef SendMoneyRequest = Future<MoneyFailure?> Function({
  required MoneyRequestKind kind,
  required int minor,
  required String key,
  String? note,
});

/// Asks for the amount and the note of a withdrawal or a deposit and sends
/// the request. The sheet stays open while something about it can still be
/// put right or tried again; everything else closes it and is said on the
/// page.
Future<void> showMoneySheet(
  BuildContext context, {
  required MoneyAccount account,
  required MoneyRequestKind kind,
  required SendMoneyRequest send,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => MoneySheet(account: account, kind: kind, send: send),
  );
}

class MoneySheet extends StatefulWidget {
  const MoneySheet({
    super.key,
    required this.account,
    required this.kind,
    required this.send,
    this.newKey,
  });

  final MoneyAccount account;
  final MoneyRequestKind kind;
  final SendMoneyRequest send;

  /// Makes the key of a try; a test sets it.
  final String Function()? newKey;

  @override
  State<MoneySheet> createState() => _MoneySheetState();
}

class _MoneySheetState extends State<MoneySheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();

  /// The key of the last try and what it sent: the server takes a key only
  /// with the same content, so other content gets another key.
  String? _key;
  String? _sent;
  bool _sending = false;
  MoneyFailure? _failure;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  int? get _minor => parseAmount(_amount.text, widget.account.digits);

  bool get _tooMuch {
    final minor = _minor;
    return widget.kind == MoneyRequestKind.withdrawal &&
        minor != null &&
        minor > widget.account.balance;
  }

  Future<void> _confirm() async {
    final minor = _minor;
    if (minor == null || _tooMuch || _sending) return;
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final note = _note.text.trim();
    final content = '$minor|$note';
    if (_key == null || _sent != content) {
      _key = (widget.newKey ?? const Uuid().v4)();
      _sent = content;
    }
    setState(() {
      _sending = true;
      _failure = null;
    });
    final failure = await widget.send(
      kind: widget.kind,
      minor: minor,
      key: _key!,
      note: note.isEmpty ? null : note,
    );
    if (!mounted) return;
    // Shown in the sheet: it can be tried again or put right there.
    if (failure != null &&
        (moneyMayTryAgain(failure) ||
            failure == MoneyFailure.invalid ||
            failure == MoneyFailure.insufficientFunds)) {
      setState(() {
        _sending = false;
        _failure = failure;
      });
      return;
    }
    navigator.pop();
    // The sign-in screen says itself why it shows.
    if (failure == MoneyFailure.signedOut) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            failure == null ? l.moneyRequested : moneyFailureText(l, failure),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final account = widget.account;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final failure = _failure;
    // What was sent and not answered is what a further try has to send.
    final fixed = _sending || failure == MoneyFailure.unanswered;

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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.moneySheetTitle(widget.kind.name),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    l.moneySheetBalance,
                    style: TextStyle(color: muted),
                  ),
                ),
                Text(
                  formatMoney(
                    account.balance,
                    account.digits,
                    account.currency,
                    locale,
                  ),
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amount,
              enabled: !fixed,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                LengthLimitingTextInputFormatter(16),
              ],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: l.moneyAmountLabel,
                suffixText: account.currency,
                errorText: _tooMuch ? l.moneyAmountTooMuch : null,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              enabled: !fixed,
              maxLength: maxMoneyNoteLength,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l.rewardRedeemNoteLabel,
                border: const OutlineInputBorder(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l.moneySheetHint,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
            if (failure != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline, color: scheme.error, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        moneyFailureText(l, failure, filing: true),
                        style: TextStyle(color: scheme.error),
                      ),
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
                  // Locked while a request is on its way: a second tap
                  // would be a second request.
                  onPressed: _sending || _minor == null || _tooMuch
                      ? null
                      : _confirm,
                  child: Text(
                    _sending
                        ? l.rewardRedeemSending
                        : failure != null && moneyMayTryAgain(failure)
                        ? l.rewardRedeemRetry
                        : l.moneySheetSend,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
