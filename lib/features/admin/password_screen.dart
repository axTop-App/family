import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/account/passkeys.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';

/// A new password for the own account. The server signs every device of
/// the account out with it; this one signs in anew at once.
class PasswordScreen extends ConsumerStatefulWidget {
  const PasswordScreen({super.key});

  @override
  ConsumerState<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends ConsumerState<PasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();

  /// What does not fit, per field (`current`, `next`, `again`).
  Map<String, PasswordProblem> _problems = const {};
  bool _wrong = false;
  bool _busy = false;

  /// The password is changed, but the server no longer knows this device:
  /// nothing more can be done here.
  bool _left = false;
  String? _error;

  /// Whether the account has passkeys: the server removes them with the
  /// password.
  bool _passkeys = false;

  @override
  void initState() {
    super.initState();
    _readPasskeys();
  }

  Future<void> _readPasskeys() async {
    final int count;
    try {
      count = await ref.read(ownAccountProvider).administered(ownPasskeyCount);
    } on AccountException {
      // Locked meanwhile, or no connection: the form says so on saving.
      return;
    }
    if (mounted && count > 0) setState(() => _passkeys = true);
  }

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _left) return;
    final l = context.l10n;
    final problems = passwordProblems(_current.text, _next.text, _again.text);
    setState(() {
      _problems = problems;
      _wrong = false;
      _error = null;
    });
    if (problems.isNotEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final auth = ref.read(authProvider.notifier);
    final current = _current.text;
    final next = _next.text;
    setState(() => _busy = true);
    try {
      await withAdministration(
        ref,
        l,
        () => ref
            .read(ownAccountProvider)
            .changePassword(current: current, next: next),
      );
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(l.passwordChanged)));
      if (navigator.canPop()) navigator.pop();
    } on AccountException catch (e) {
      if (!mounted) return;
      if (e.failure == AccountFailure.deviceLeft) {
        setState(() {
          _busy = false;
          _left = true;
        });
        await _deviceLeft(l);
        // The server no longer knows this device: back to the sign-in,
        // with everything the device holds.
        await auth.sessionEnded();
        return;
      }
      setState(() {
        _busy = false;
        if (e.failure == AccountFailure.wrongPassword) {
          _wrong = true;
        } else {
          _error = accountErrorText(l, e, ref.read(adminUnlockProvider).stage);
        }
      });
    }
  }

  Future<void> _deviceLeft(AppLocalizations l) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      title: Text(l.passwordDeviceLeftTitle),
      content: Text(l.passwordDeviceLeftText),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.passwordDeviceLeftConfirm),
        ),
      ],
    ),
  );

  String? _said(String field) {
    final l = context.l10n;
    if (field == 'current' && _wrong) return l.passwordCurrentWrong;
    return switch (_problems[field]) {
      PasswordProblem.missing => l.passwordMissing,
      PasswordProblem.tooShort => l.passwordTooShort,
      PasswordProblem.mismatch => l.passwordMismatch,
      null => null,
    };
  }

  Widget _field(
    String field,
    TextEditingController controller,
    String label, {
    required bool last,
  }) => TextField(
    controller: controller,
    obscureText: true,
    enableSuggestions: false,
    autocorrect: false,
    textInputAction: last ? TextInputAction.done : TextInputAction.next,
    onSubmitted: last ? (_) => _submit() : null,
    onChanged: (_) {
      if (!_problems.containsKey(field) && !(field == 'current' && _wrong)) {
        return;
      }
      setState(() {
        _problems = {..._problems}..remove(field);
        if (field == 'current') _wrong = false;
      });
    },
    decoration: InputDecoration(labelText: label, errorText: _said(field)),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return PopScope(
      // While the password changes the page stays: the device signs in
      // anew with what the server answers.
      canPop: !_busy && !_left,
      child: Scaffold(
        appBar: AppBar(title: Text(l.adminChangePassword)),
        body: AbsorbPointer(
          absorbing: _busy || _left,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Text(
                l.passwordHint,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (_passkeys) ...[
                const SizedBox(height: 12),
                Text(
                  l.passwordPasskeysWarning,
                  key: const ValueKey('password passkeys'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              _field('current', _current, l.passwordCurrent, last: false),
              const SizedBox(height: 12),
              _field('next', _next, l.passwordNew, last: false),
              const SizedBox(height: 12),
              _field('again', _again, l.passwordAgain, last: true),
              if (_error case final error?) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy || _left ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l.adminChangePassword),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
