import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/text/nfc.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/auth_api.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';

/// "Passwort vergessen?": asks the household for a link, and sets the new
/// password with the link pasted from the e-mail. The link also opens in
/// the browser, where the web app does the same.
class PasswordResetScreen extends ConsumerStatefulWidget {
  const PasswordResetScreen({
    super.key,
    required this.server,
    this.username = '',
  });

  final Uri server;

  /// What the sign-in form held, to start the request with.
  final String username;

  @override
  ConsumerState<PasswordResetScreen> createState() =>
      _PasswordResetScreenState();
}

class _PasswordResetScreenState extends ConsumerState<PasswordResetScreen> {
  late final _identifier = TextEditingController(text: widget.username);
  final _link = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _busy = false;
  bool _sent = false;
  String? _requestError;

  /// The token of a link the server accepted; the new password goes with it.
  String? _token;
  String? _linkError;
  String? _passwordError;
  bool _done = false;

  @override
  void dispose() {
    _identifier.dispose();
    _link.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() => _busy = true);
    try {
      await work();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _request() => _run(() async {
    final l = context.l10n;
    if (_identifier.text.trim().isEmpty) {
      setState(() => _requestError = l.forgotPasswordIdentifierRequired);
      return;
    }
    final http = ref.read(httpClientFactoryProvider)();
    try {
      await requestPasswordReset(
        widget.server,
        _identifier.text,
        httpClient: http,
      );
      if (mounted) {
        setState(() {
          _sent = true;
          _requestError = null;
        });
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _requestError = describeError(l, error));
    } finally {
      http.close();
    }
  });

  Future<void> _check() => _run(() async {
    final l = context.l10n;
    final token = resetTokenOf(_link.text);
    if (token == null) {
      setState(() => _linkError = l.resetPasswordMissing);
      return;
    }
    final http = ref.read(httpClientFactoryProvider)();
    try {
      final valid = await checkPasswordReset(
        widget.server,
        token,
        httpClient: http,
      );
      if (mounted) {
        setState(() {
          _token = valid ? token : null;
          _linkError = valid ? null : l.resetPasswordInvalid;
        });
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _linkError = describeError(l, error));
    } finally {
      http.close();
    }
  });

  Future<void> _save() => _run(() async {
    final l = context.l10n;
    final password = _password.text;
    if (passwordTooShort(password)) {
      setState(() => _passwordError = l.resetPasswordTooShort);
      return;
    }
    if (password != _confirm.text) {
      setState(() => _passwordError = l.resetPasswordMismatch);
      return;
    }
    final http = ref.read(httpClientFactoryProvider)();
    try {
      final failure = await resetPassword(
        widget.server,
        token: _token!,
        password: password,
        httpClient: http,
      );
      if (!mounted) return;
      setState(() {
        switch (failure) {
          case null:
            _done = true;
            _passwordError = null;
          case PasswordResetFailure.tooShort:
            _passwordError = l.resetPasswordTooShort;
          case PasswordResetFailure.invalidLink:
            // Used meanwhile or expired: back to the link.
            _token = null;
            _password.clear();
            _confirm.clear();
            _passwordError = null;
            _linkError = l.resetPasswordInvalid;
        }
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _passwordError = describeError(l, error));
    } finally {
      http.close();
    }
  });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    Widget error(String? text) => text == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(text, style: TextStyle(color: theme.colorScheme.error)),
          );
    InputDecoration field(String label, {String? helper}) => InputDecoration(
      labelText: label,
      helperText: helper,
      border: const OutlineInputBorder(),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l.forgotPasswordTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          children: [
            if (_done) ...[
              _Notice(text: l.resetPasswordSuccess),
              const SizedBox(height: 24),
              FilledButton(
                key: const ValueKey('reset back to sign in'),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l.forgotPasswordBackToLogin),
              ),
            ] else ...[
              Text(l.forgotPasswordIntro),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('reset identifier'),
                controller: _identifier,
                autocorrect: false,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.send,
                decoration: field(l.forgotPasswordIdentifier),
                onSubmitted: (_) => _busy ? null : _request(),
              ),
              error(_requestError),
              const SizedBox(height: 12),
              if (_sent) ...[
                _Notice(text: l.forgotPasswordSent),
                const SizedBox(height: 12),
              ],
              OutlinedButton(
                key: const ValueKey('reset send'),
                onPressed: _busy ? null : _request,
                child: Text(l.forgotPasswordSubmit),
              ),
              const SizedBox(height: 32),
              Text(l.resetPasswordTitle, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(l.resetPasswordLinkHint),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('reset link'),
                controller: _link,
                autocorrect: false,
                enabled: _token == null,
                keyboardType: TextInputType.url,
                decoration: field(l.resetPasswordLink),
                onSubmitted: (_) => _busy ? null : _check(),
              ),
              error(_linkError),
              const SizedBox(height: 12),
              if (_token == null)
                FilledButton(
                  key: const ValueKey('reset check'),
                  onPressed: _busy ? null : _check,
                  child: Text(l.continueLabel),
                )
              else ...[
                TextField(
                  key: const ValueKey('reset password'),
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.next,
                  decoration: field(
                    l.resetPasswordNew,
                    helper: l.resetPasswordMinLength,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('reset confirm'),
                  controller: _confirm,
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.done,
                  decoration: field(l.resetPasswordConfirm),
                  onSubmitted: (_) => _busy ? null : _save(),
                ),
                error(_passwordError),
                const SizedBox(height: 12),
                FilledButton(
                  key: const ValueKey('reset save'),
                  onPressed: _busy ? null : _save,
                  child: Text(l.resetPasswordSubmit),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text, style: TextStyle(color: scheme.onSecondaryContainer)),
    );
  }
}
