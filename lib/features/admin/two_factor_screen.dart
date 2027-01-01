import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/account/own_account.dart';
import '../../core/account/two_factor.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/share/file_out.dart';
import '../../core/share/page_out.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../core/widgets/svg_squares.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';

/// Opens [link] in the app that takes it; `false` where none does.
typedef OpenAuthenticator = Future<bool> Function(Uri link);

Future<bool> _openOnDevice(Uri link) async {
  try {
    return await launchUrl(link, mode: LaunchMode.externalApplication);
  } on PlatformException {
    return false;
  }
}

enum _Stage { loading, unread, off, setup, codes, on }

/// The second factor of the own account: set it up with an authenticator
/// app, see the recovery codes once, get new ones, switch it off. Read and
/// changed with the sign-in of the administration.
class TwoFactorScreen extends ConsumerStatefulWidget {
  const TwoFactorScreen({super.key, this.openAuthenticator});

  /// How the link reaches the authenticator app, unless a test says
  /// otherwise.
  final OpenAuthenticator? openAuthenticator;

  @override
  ConsumerState<TwoFactorScreen> createState() => _TwoFactorScreenState();
}

class _TwoFactorScreenState extends ConsumerState<TwoFactorScreen> {
  final _code = TextEditingController();

  _Stage _stage = _Stage.loading;
  TwoFactorStatus? _status;
  TwoFactorSetup? _setup;
  List<String> _codes = const [];

  /// Whether the codes shown are the first ones, after switching it on.
  bool _firstCodes = false;

  /// The device could not sign in anew after switching it on.
  bool _deviceLeft = false;
  bool _busy = false;
  String? _error;
  String? _codeError;
  String? _appMissing;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(_load);
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  OwnAccount get _own => ref.read(ownAccountProvider);

  String _said(AccountException e) =>
      accountErrorText(context.l10n, e, ref.read(adminUnlockProvider).stage);

  /// Runs [action] with the administration; a refusal is said on the page,
  /// a code that is not right at its field, and where the second factor
  /// stands otherwise than the page thought, it is read again.
  Future<T?> _act<T>(
    Future<T> Function() action, {
    bool codeField = false,
  }) async {
    final l = context.l10n;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _codeError = null;
    });
    try {
      final done = await withAdministration(ref, l, action);
      if (mounted) setState(() => _busy = false);
      return done;
    } on AccountException catch (e) {
      if (!mounted) return null;
      setState(() {
        _busy = false;
        if (codeField && e.failure == AccountFailure.invalidCode) {
          _codeError = _said(e);
        } else {
          _error = _said(e);
        }
      });
      if (e.failure == AccountFailure.twoFactorStale) {
        await _load(keepError: true);
      }
      return null;
    }
  }

  Future<void> _load({bool keepError = false}) async {
    if (!mounted) return;
    final l = context.l10n;
    setState(() {
      _stage = _Stage.loading;
      if (!keepError) _error = null;
    });
    try {
      final status = await withAdministration(ref, l, _own.twoFactor);
      if (!mounted) return;
      setState(() {
        _status = status;
        _stage = status.enabled ? _Stage.on : _Stage.off;
      });
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = _Stage.unread;
        _error = _said(e);
      });
    }
  }

  Future<void> _begin() async {
    final setup = await _act(_own.setUpTwoFactor);
    if (setup == null || !mounted) return;
    setState(() {
      _setup = setup;
      _appMissing = null;
      _code.clear();
      _stage = _Stage.setup;
    });
  }

  Future<void> _openApp(TwoFactorSetup setup) async {
    final link = Uri.tryParse(setup.uri);
    final open = widget.openAuthenticator ?? _openOnDevice;
    final opened = link != null && await open(link);
    if (!mounted) return;
    setState(() => _appMissing = opened ? null : context.l10n.twoFactorNoApp);
  }

  Future<void> _enable() async {
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _codeError = context.l10n.twoFactorCodeMissing);
      return;
    }
    final on = await _act(() => _own.enableTwoFactor(code), codeField: true);
    if (on == null || !mounted) return;
    setState(() {
      _codes = on.codes;
      _firstCodes = true;
      _deviceLeft = on.deviceLeft;
      _setup = null;
      _code.clear();
      _stage = _Stage.codes;
    });
  }

  /// Asks for a code of the app or a recovery code; `null` where the
  /// person gives up.
  Future<String?> _askCode(String title, String text, String confirm) =>
      showDialog<String>(
        context: context,
        builder: (context) =>
            _CodeDialog(title: title, text: text, confirm: confirm),
      );

  Future<void> _renew() async {
    final l = context.l10n;
    final code = await _askCode(
      l.twoFactorRenew,
      l.twoFactorRenewText,
      l.twoFactorRenewConfirm,
    );
    if (code == null || !mounted) return;
    final codes = await _act(() => _own.renewTwoFactorCodes(code));
    if (codes == null || !mounted) return;
    setState(() {
      _codes = codes;
      _firstCodes = false;
      _deviceLeft = false;
      _stage = _Stage.codes;
    });
  }

  Future<void> _disable() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final code = await _askCode(
      l.twoFactorDisable,
      l.twoFactorDisableText,
      l.twoFactorDisable,
    );
    if (code == null || !mounted) return;
    final status = await _act(() => _own.disableTwoFactor(code));
    if (status == null || !mounted) return;
    setState(() {
      _status = status;
      _stage = status.enabled ? _Stage.on : _Stage.off;
    });
    messenger.showSnackBar(SnackBar(content: Text(l.twoFactorDisabled)));
  }

  Future<void> _copy(String text) async {
    final messenger = ScaffoldMessenger.of(context);
    final copied = context.l10n.twoFactorCopied;
    await Clipboard.setData(ClipboardData(text: text));
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(copied)));
  }

  /// The codes as the file the web app offers to download; the system
  /// asks where it goes.
  Future<void> _download() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await ref
        .read(fileOutProvider)
        .shareFile(
          'yuvomi-recovery-codes.txt',
          utf8.encode('${_codes.join('\n')}\n'),
          'text/plain',
        );
    if (outcome != OutOutcome.done) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            outcome == OutOutcome.noApp
                ? l.twoFactorShareNoApp
                : l.accountErrorRefused,
          ),
        ),
      );
    }
  }

  Future<void> _share() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await ref
        .read(pageOutProvider)
        .shareText(_codes.join('\n'), subject: l.twoFactorCodesShareSubject);
    if (outcome != OutOutcome.done) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            outcome == OutOutcome.noApp
                ? l.twoFactorShareNoApp
                : l.accountErrorRefused,
          ),
        ),
      );
    }
  }

  /// The codes are put away: back to how the second factor stands.
  Future<void> _codesDone() async {
    if (_deviceLeft) {
      final l = context.l10n;
      final auth = ref.read(authProvider.notifier);
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Text(l.adminTwoFactor),
          content: Text(l.twoFactorDeviceLeftText),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l.passwordDeviceLeftConfirm),
            ),
          ],
        ),
      );
      // The server no longer knows this device: back to the sign-in, with
      // everything the device holds.
      await auth.sessionEnded();
      return;
    }
    if (!mounted) return;
    setState(() => _codes = const []);
    await _load();
  }

  Future<void> _leaveCodes() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.twoFactorLeaveTitle,
      detail: l.twoFactorLeaveText,
      confirm: l.twoFactorLeaveConfirm,
    );
    if (sure && mounted) await _codesDone();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return FormGuard(
      canPop: !_busy && _stage != _Stage.codes,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy && _stage == _Stage.codes) {
          unawaited(_leaveCodes());
        }
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l.adminTwoFactor)),
        body: switch (_stage) {
          _Stage.loading => const Center(child: CircularProgressIndicator()),
          _Stage.unread => _unread(l),
          _ => AbsorbPointer(
            absorbing: _busy,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                ...switch (_stage) {
                  _Stage.setup => _setUpView(l, _setup!),
                  _Stage.codes => _codesView(l),
                  _Stage.on => _onView(l, _status!),
                  _ => _offView(l),
                },
                if (_error case final error?) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        },
      ),
    );
  }

  Widget _unread(AppLocalizations l) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_error ?? l.accountErrorRefused, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton.tonal(onPressed: _load, child: Text(l.retry)),
        ],
      ),
    ),
  );

  Widget _progressOr(Widget label) => _busy
      ? const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        )
      : label;

  TextStyle? get _muted =>
      Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

  List<Widget> _offView(AppLocalizations l) => [
    Text(l.twoFactorOffText, style: _muted),
    if (_status?.required ?? false) ...[
      const SizedBox(height: 12),
      Text(
        l.twoFactorRequiredSetUp,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: Theme.of(context).colorScheme.error),
      ),
    ],
    const SizedBox(height: 20),
    FilledButton(
      onPressed: _busy ? null : _begin,
      child: _progressOr(Text(l.twoFactorSetUp)),
    ),
  ];

  List<Widget> _setUpView(AppLocalizations l, TwoFactorSetup setup) {
    final theme = Theme.of(context);
    final qr = SvgSquares.parse(setup.qr);
    // Groups of four, as an authenticator app shows a key.
    final key = [
      for (var i = 0; i < setup.secret.length; i += 4)
        setup.secret.substring(i, (i + 4).clamp(0, setup.secret.length)),
    ].join(' ');
    return [
      Text(l.twoFactorStepApp, style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      FilledButton.tonalIcon(
        onPressed: () => _openApp(setup),
        icon: const Icon(Icons.open_in_new),
        label: Text(l.twoFactorOpenApp),
      ),
      if (_appMissing case final missing?) ...[
        const SizedBox(height: 8),
        Text(missing, style: _muted),
      ],
      if (qr != null) ...[
        const SizedBox(height: 20),
        Text(l.twoFactorStepQr, style: _muted),
        const SizedBox(height: 8),
        Center(
          child: SizedBox(
            width: 220,
            child: SvgSquaresView(qr, semanticLabel: l.twoFactorQrLabel),
          ),
        ),
      ],
      const SizedBox(height: 20),
      Text(l.twoFactorStepKey, style: _muted),
      Row(
        children: [
          Expanded(
            child: SelectableText(
              key,
              style: theme.textTheme.titleMedium?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
          ),
          IconButton(
            tooltip: l.twoFactorCopyKey,
            icon: const Icon(Icons.copy),
            onPressed: () => _copy(setup.secret),
          ),
        ],
      ),
      const SizedBox(height: 20),
      Text(l.twoFactorStepCode, style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      TextField(
        controller: _code,
        keyboardType: TextInputType.number,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.done,
        inputFormatters: [LengthLimitingTextInputFormatter(twoFactorCodeMax)],
        onChanged: (_) {
          if (_codeError != null) setState(() => _codeError = null);
        },
        onSubmitted: (_) => _enable(),
        decoration: InputDecoration(
          labelText: l.twoFactorCode,
          errorText: _codeError,
        ),
      ),
      const SizedBox(height: 20),
      FilledButton(
        onPressed: _busy ? null : _enable,
        child: _progressOr(Text(l.twoFactorEnable)),
      ),
    ];
  }

  List<Widget> _codesView(AppLocalizations l) {
    final theme = Theme.of(context);
    return [
      Text(
        _firstCodes ? l.twoFactorCodesTitle : l.twoFactorCodesNewTitle,
        style: theme.textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      Text(l.twoFactorCodesText, style: _muted),
      const SizedBox(height: 16),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 24,
            runSpacing: 8,
            children: [
              for (final code in _codes)
                SelectableText(
                  code,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontFamily: 'monospace',
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        children: [
          TextButton.icon(
            onPressed: () => _copy(_codes.join('\n')),
            icon: const Icon(Icons.copy),
            label: Text(l.twoFactorCopyCodes),
          ),
          TextButton.icon(
            onPressed: _share,
            icon: const Icon(Icons.share_outlined),
            label: Text(l.twoFactorShareCodes),
          ),
          TextButton.icon(
            key: const ValueKey('two factor codes file'),
            onPressed: _download,
            icon: const Icon(Icons.download_outlined),
            label: Text(l.twoFactorDownloadCodes),
          ),
        ],
      ),
      const SizedBox(height: 12),
      FilledButton(onPressed: _codesDone, child: Text(l.twoFactorDone)),
    ];
  }

  List<Widget> _onView(AppLocalizations l, TwoFactorStatus status) {
    final scheme = Theme.of(context).colorScheme;
    return [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.verified_user_outlined, color: scheme.primary),
        title: Text(l.twoFactorOn),
        subtitle: Text(l.twoFactorRemaining(status.recoveryRemaining)),
      ),
      const SizedBox(height: 12),
      OutlinedButton(
        onPressed: _busy ? null : _renew,
        child: Text(l.twoFactorRenew),
      ),
      const SizedBox(height: 8),
      TextButton(
        style: TextButton.styleFrom(foregroundColor: scheme.error),
        onPressed: _busy || status.required ? null : _disable,
        child: Text(l.twoFactorDisable),
      ),
      if (status.required) Text(l.twoFactorRequiredText, style: _muted),
    ];
  }
}

/// Asks for a code of the authenticator app or a recovery code.
class _CodeDialog extends StatefulWidget {
  const _CodeDialog({
    required this.title,
    required this.text,
    required this.confirm,
  });

  final String title;
  final String text;
  final String confirm;

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _code = TextEditingController();
  bool _missing = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _done() {
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _missing = true);
      return;
    }
    Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.text),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              LengthLimitingTextInputFormatter(twoFactorCodeMax),
            ],
            onChanged: (_) {
              if (_missing) setState(() => _missing = false);
            },
            onSubmitted: (_) => _done(),
            decoration: InputDecoration(
              labelText: l.twoFactorCodeOrRecovery,
              errorText: _missing ? l.twoFactorCodeMissing : null,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(onPressed: _done, child: Text(widget.confirm)),
      ],
    );
  }
}
