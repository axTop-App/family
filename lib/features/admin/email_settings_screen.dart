import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/email/email_settings.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';

/// What the page says about a test mail.
String emailTestText(AppLocalizations l, EmailTestResult result) =>
    switch (result.outcome) {
      EmailTestOutcome.sent => l.smtpTestSent,
      EmailTestOutcome.notConfigured => l.smtpTestNotConfigured,
      EmailTestOutcome.auth => l.smtpTestAuth,
      EmailTestOutcome.connection => l.smtpTestConnection,
      EmailTestOutcome.tls => l.smtpTestTls,
      EmailTestOutcome.rejected => l.smtpTestRejected,
      EmailTestOutcome.greeting => l.smtpTestGreeting,
      EmailTestOutcome.stalled => l.smtpTestStalled(result.step ?? ''),
      EmailTestOutcome.unknown => l.smtpTestUnknown,
      EmailTestOutcome.noRecipient => l.smtpTestNoRecipient,
    };

/// A line under the test button: how the last step went.
class _Note {
  const _Note(this.text, {this.failed = true, this.toProfile = false});

  final String text;
  final bool failed;

  /// The account lacks its own address: the line leads to the profile.
  final bool toProfile;
}

/// The SMTP access of the server: read, change and test it.
class EmailSettingsScreen extends ConsumerStatefulWidget {
  const EmailSettingsScreen({super.key});

  @override
  ConsumerState<EmailSettingsScreen> createState() =>
      _EmailSettingsScreenState();
}

class _EmailSettingsScreenState extends ConsumerState<EmailSettingsScreen> {
  EmailConfig? _config;
  String? _failed;
  bool _busy = false;
  bool _closing = false;

  late EmailSecurity _security;
  final _host = TextEditingController();
  final _port = TextEditingController();
  final _user = TextEditingController();
  final _password = TextEditingController();
  final _fromAddress = TextEditingController();
  final _fromName = TextEditingController();

  String? _portError;
  String? _fromError;
  _Note? _note;
  final _noteKey = GlobalKey();

  EmailSettings get _service => ref.read(emailSettingsProvider);

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  @override
  void dispose() {
    for (final field in [
      _host,
      _port,
      _user,
      _password,
      _fromAddress,
      _fromName,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  String _errorText(AccountException e) => adminErrorText(
    context.l10n,
    e,
    ref.read(adminUnlockProvider).stage,
    signedOut: context.l10n.smtpNeedsAdmin,
  );

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final config = await withAdministration(
        ref,
        context.l10n,
        _service.config,
      );
      if (mounted) _show(config);
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  /// Puts [config] into the fields; the password field stays empty.
  void _show(EmailConfig config) {
    final draft = EmailDraft.of(config);
    setState(() {
      _config = config;
      _security = draft.security;
      _host.text = draft.host;
      _port.text = draft.port;
      _user.text = draft.user;
      _password.clear();
      _fromAddress.text = draft.fromAddress;
      _fromName.text = draft.fromName;
    });
  }

  EmailDraft _draftOf(EmailConfig config) => EmailDraft(
    loaded: config,
    host: _host.text,
    port: _port.text,
    security: _security,
    user: _user.text,
    password: _password.text,
    fromAddress: _fromAddress.text,
    fromName: _fromName.text,
  );

  /// Shows [note] under the test button and scrolls to it.
  void _tell(_Note note) {
    setState(() => _note = note);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final shown = _noteKey.currentContext;
      if (shown != null && shown.mounted) {
        unawaited(
          Scrollable.ensureVisible(
            shown,
            alignment: 1,
            duration: const Duration(milliseconds: 200),
          ),
        );
      }
    });
  }

  /// Saves the entries; `true` where the server took them.
  Future<bool> _store(EmailConfig config, {required bool quiet}) async {
    final l = context.l10n;
    final draft = _draftOf(config);
    setState(() {
      _portError = null;
      _fromError = null;
    });
    switch (draft.check()) {
      case EmailDraftProblem.portInvalid:
        setState(
          () => _portError = l.smtpPortInvalid(emailPortMin, emailPortMax),
        );
        return false;
      case EmailDraftProblem.fromInvalid:
        setState(() => _fromError = l.smtpFromInvalid);
        return false;
      case null:
    }
    try {
      final saved = await withAdministration(
        ref,
        l,
        () => _service.save(draft),
      );
      if (!mounted) return false;
      _show(saved);
      if (!quiet) _tell(_Note(l.smtpSaved, failed: false));
      return true;
    } on EmailSettingsException catch (e) {
      if (!mounted) return false;
      switch (e.refusal) {
        case EmailRefusal.port:
          setState(
            () => _portError = l.smtpPortInvalid(emailPortMin, emailPortMax),
          );
        case EmailRefusal.fromAddress:
          setState(() => _fromError = l.smtpFromInvalid);
        case EmailRefusal.other:
          _tell(_Note(l.smtpRefused));
      }
    } on AccountException catch (e) {
      if (mounted) _tell(_Note(_errorText(e)));
    }
    return false;
  }

  Future<void> _save() async {
    final config = _config;
    if (_busy || config == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _note = null;
    });
    await _store(config, quiet: false);
    if (mounted) setState(() => _busy = false);
  }

  /// Saves what changed first, as the web app does, then sends the test.
  Future<void> _test() async {
    final config = _config;
    if (_busy || config == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final l = context.l10n;
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      if (_draftOf(config).changed && !await _store(config, quiet: true)) {
        return;
      }
      final result = await withAdministration(ref, l, _service.test);
      if (!mounted) return;
      _tell(
        _Note(
          emailTestText(l, result),
          failed: result.outcome != EmailTestOutcome.sent,
          toProfile: result.outcome == EmailTestOutcome.noRecipient,
        ),
      );
    } on AccountException catch (e) {
      if (mounted) _tell(_Note(_errorText(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final config = _config;
    final changed = config != null && _draftOf(config).changed;
    return FormGuard(
      canPop: !_busy && (_closing || !changed),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.smtpTitle),
          actions: [
            if (config != null)
              TextButton(onPressed: _busy ? null : _save, child: Text(l.save)),
          ],
          bottom: _busy
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(4),
                  child: LinearProgressIndicator(),
                )
              : null,
        ),
        body: switch ((config, _failed)) {
          (_, final String failed) => AdminLoadFailed(
            text: failed,
            onRetry: _load,
          ),
          (null, _) => const Center(child: CircularProgressIndicator()),
          (final EmailConfig config, _) => AbsorbPointer(
            absorbing: _busy,
            child: _form(context, config),
          ),
        },
      ),
    );
  }

  Widget _form(BuildContext context, EmailConfig config) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final note = _note;

    String? envHint(EmailField field) =>
        config.locked(field) ? l.smtpFromEnvironment : null;

    TextField field(
      TextEditingController controller,
      EmailField which,
      String label, {
      String? helper,
      String? error,
      String? hint,
      TextInputType? type,
      bool secret = false,
    }) => TextField(
      controller: controller,
      enabled: !config.locked(which),
      keyboardType: type,
      obscureText: secret,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: envHint(which) ?? helper,
        helperMaxLines: 3,
        errorText: error,
        errorMaxLines: 3,
      ),
      onChanged: (_) => setState(() {}),
    );

    const gap = SizedBox(height: 16);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Text(
          l.smtpPurpose,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(
              config.configured
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
              color: config.configured
                  ? theme.colorScheme.primary
                  : theme.colorScheme.error,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                config.configured ? l.smtpConfigured : l.smtpNotConfigured,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        field(
          _host,
          EmailField.host,
          l.smtpHost,
          hint: 'smtp.example.org',
          type: TextInputType.url,
        ),
        gap,
        field(
          _port,
          EmailField.port,
          l.smtpPort,
          error: _portError,
          type: TextInputType.number,
        ),
        gap,
        DropdownButtonFormField<EmailSecurity>(
          initialValue: _security,
          // Closing the menu would give the focus back to a field typed in
          // before and open the keyboard.
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          decoration: InputDecoration(
            labelText: l.smtpSecurity,
            helperText: envHint(EmailField.secure),
          ),
          items: [
            for (final security in EmailSecurity.values)
              DropdownMenuItem(
                value: security,
                child: Text(switch (security) {
                  EmailSecurity.ssl => l.smtpSecuritySsl,
                  EmailSecurity.starttls => l.smtpSecurityStarttls,
                  EmailSecurity.none => l.smtpSecurityNone,
                }),
              ),
          ],
          onChanged: config.locked(EmailField.secure)
              ? null
              : (security) => setState(() => _security = security ?? _security),
        ),
        gap,
        field(_user, EmailField.user, l.smtpUser),
        gap,
        field(
          _password,
          EmailField.pass,
          l.smtpPassword,
          helper: config.passwordSet ? l.smtpPasswordKeep : null,
          secret: true,
        ),
        gap,
        field(
          _fromAddress,
          EmailField.fromAddress,
          l.smtpFromAddress,
          error: _fromError,
          hint: 'yuvomi@example.org',
          type: TextInputType.emailAddress,
        ),
        gap,
        field(_fromName, EmailField.fromName, l.smtpFromName),
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: _busy ? null : _test,
            icon: const Icon(Icons.send_outlined),
            label: Text(l.smtpTest),
          ),
        ),
        if (note != null) ...[
          const SizedBox(height: 12),
          Text(
            note.text,
            key: _noteKey,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: note.failed ? theme.colorScheme.error : null,
            ),
          ),
          if (note.toProfile)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => context.push('/more/admin/profile'),
                child: Text(l.smtpOpenProfile),
              ),
            ),
        ],
      ],
    );
  }
}
