import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/auth_api.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/auth/session.dart';
import '../../core/auth/qr_scanner.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/privacy_policy.dart';
import 'password_reset_screen.dart';

/// A `yuvomi://pair?server=…&code=…` link that opened the app.
class PairLink {
  const PairLink({required this.server, required this.code});

  final Uri server;
  final String code;

  static PairLink? parse(Uri uri) {
    if (uri.scheme != 'yuvomi' || uri.host != 'pair') return null;
    final server = parseServerAddress(uri.queryParameters['server'] ?? '');
    final code = uri.queryParameters['code'];
    if (server == null || code == null || code.isEmpty) return null;
    return PairLink(server: server, code: code);
  }
}

final pendingPairLinkProvider = NotifierProvider<PendingPairLink, PairLink?>(
  PendingPairLink.new,
);

class PendingPairLink extends Notifier<PairLink?> {
  @override
  PairLink? build() => null;

  void set(PairLink? link) => state = link;
}

/// The server of an invitation link that was scanned, or shared by another
/// app while nobody was signed in.
final pendingInviteProvider = NotifierProvider<PendingInvite, Uri?>(
  PendingInvite.new,
);

class PendingInvite extends Notifier<Uri?> {
  @override
  Uri? build() => null;

  void set(Uri? server) => state = server;
}

enum _Step { server, signIn, secondFactor, display }

enum _Method { password, pairingCode }

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _server = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _pairingCode = TextEditingController();
  final _secondFactor = TextEditingController();
  final _deviceName = TextEditingController();
  final _displayCode = TextEditingController();

  var _step = _Step.server;
  var _method = _Method.password;
  var _busy = false;
  String? _error;
  ServerInfo? _info;
  PasswordSignIn? _signIn;

  /// An invitation was brought here. Its account is set up in the browser;
  /// the app signs in with accounts that exist.
  bool _invited = false;

  @override
  void initState() {
    super.initState();
    _prefill();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _consumePairLink();
      _consumeInvite();
      _reopenDisplay();
    });
  }

  /// The server ended the pairing of this tablet: back to pairing it, at
  /// the same server.
  Future<void> _reopenDisplay() async {
    final server = ref.read(endedDisplayProvider);
    if (server == null || !mounted) return;
    _server.text = server.toString();
    await _connect(thenDisplay: true);
  }

  Future<void> _prefill() async {
    final last = await ref.read(sessionStoreProvider).lastServer();
    final name = await _defaultDeviceName();
    if (!mounted) return;
    if (_server.text.isEmpty && last != null) _server.text = last;
    if (_deviceName.text.isEmpty) _deviceName.text = name;
  }

  @override
  void dispose() {
    for (final c in [
      _server,
      _username,
      _password,
      _pairingCode,
      _secondFactor,
      _deviceName,
      _displayCode,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The way to the server; tests put their own in.
  http.Client _http() => ref.read(httpClientFactoryProvider)();

  Future<void> _consumePairLink() async {
    final link = ref.read(pendingPairLinkProvider);
    if (link == null || !mounted) return;
    ref.read(pendingPairLinkProvider.notifier).set(null);
    // A link can come from anywhere, so the person confirms the server
    // before the app talks to it.
    final l = context.l10n;
    final agreed = await confirmAction(
      context,
      title: l.pairLinkTitle,
      detail: l.pairLinkBody(link.server.toString()),
      confirm: l.pair,
    );
    if (!agreed || !mounted) return;
    _server.text = link.server.toString();
    _pairingCode.text = link.code;
    await _connect(thenPair: true);
  }

  void _consumeInvite() {
    final server = ref.read(pendingInviteProvider);
    if (server == null || !mounted) return;
    ref.read(pendingInviteProvider.notifier).set(null);
    _showInvite(server);
  }

  /// Says where the account is set up, and puts the address in place for the
  /// sign-in afterwards. Nothing is sent, and no way leads to the browser.
  void _showInvite(Uri server) {
    _backToServer();
    setState(() {
      _server.text = server.toString();
      _invited = true;
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = _describe(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _describe(ApiException e) {
    final l = context.l10n;
    if (e is UnencryptedServer) return l.serverInsecureRefused;
    if (e.kind == ApiErrorKind.unauthorized) {
      return _step == _Step.secondFactor
          ? l.errorSecondFactor
          : l.errorCredentials;
    }
    if (e.kind == ApiErrorKind.notFound && _step == _Step.server) {
      return l.errorNotYuvomi;
    }
    return describeError(l, e);
  }

  /// Reads a QR code: the pairing link of the web app goes on like a link
  /// that opened the app, with the server to confirm. An invitation is said
  /// to belong in the browser.
  Future<void> _scan() => _run(() async {
    final l = context.l10n;
    final String? text;
    try {
      text = await ref
          .read(qrScannerProvider)
          .scan(hint: l.scanHint, cancel: l.cancel);
    } on QrScanException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = switch (e.failure) {
          QrScanFailure.denied => l.cameraDenied,
          QrScanFailure.noCamera => l.scanNoCamera,
          QrScanFailure.failed => l.scanFailed,
        },
      );
      return;
    }
    if (text == null || !mounted) return;
    final uri = Uri.tryParse(text.trim());
    if (uri != null && PairLink.parse(uri) != null) {
      ref.read(pendingPairLinkProvider.notifier).set(PairLink.parse(uri));
    } else if (invitingServer(text) case final server?) {
      _showInvite(server);
    } else {
      setState(() => _error = l.scanForeign);
    }
  });

  Widget _scanButton() => OutlinedButton.icon(
    key: const ValueKey('scan'),
    onPressed: _busy ? null : _scan,
    icon: const Icon(Icons.qr_code_scanner),
    label: Text(context.l10n.scanOpen),
  );

  Future<void> _connect({bool thenPair = false, bool thenDisplay = false}) =>
      _run(() async {
        final l = context.l10n;
        if (invitingServer(_server.text) case final server? when !thenPair) {
          _showInvite(server);
          return;
        }
        final address = parseServerAddress(_server.text);
        if (address == null) {
          setState(() => _error = l.errorAddressInvalid);
          return;
        }
        final info = await probeServer(address, httpClient: _http());
        if (!mounted) return;
        if (!info.isSupported) {
          setState(() => _error = l.errorServerTooOld);
          return;
        }
        if (info.setupRequired) {
          setState(() => _error = l.errorSetupRequired);
          return;
        }
        setState(() {
          _info = info;
          _invited = false;
          _step = thenDisplay ? _Step.display : _Step.signIn;
          _method = thenPair || !info.passwordLoginEnabled
              ? _Method.pairingCode
              : _Method.password;
        });
        if (thenPair) await _redeem(info);
      });

  String get _name {
    final name = _deviceName.text.trim();
    return name.isEmpty ? 'Android' : name;
  }

  String get _platform => Platform.isIOS ? 'ios' : 'android';

  Future<void> _submitSignIn() => _run(() async {
    final info = _info!;
    if (_method == _Method.pairingCode) return _redeem(info);
    final signIn = PasswordSignIn(info.server, httpClient: _http());
    _signIn = signIn;
    try {
      await signIn.start(_username.text.trim(), _password.text);
    } on SecondFactorRequired {
      if (mounted) setState(() => _step = _Step.secondFactor);
      return;
    }
    await _finish(info, signIn);
  });

  Future<void> _submitSecondFactor() => _run(() async {
    final signIn = _signIn!;
    await signIn.verifySecondFactor(_secondFactor.text.trim());
    await _finish(_info!, signIn);
  });

  Future<void> _finish(ServerInfo info, PasswordSignIn signIn) async {
    final deviceId = await ref.read(sessionStoreProvider).deviceId();
    final credential = await signIn.finish(
      deviceName: _name,
      deviceId: deviceId,
      platform: _platform,
    );
    await _open(info, credential);
  }

  Future<void> _redeem(ServerInfo info) async {
    final deviceId = await ref.read(sessionStoreProvider).deviceId();
    final credential = await redeemPairingCode(
      info.server,
      httpClient: _http(),
      code: _pairingCode.text.trim(),
      deviceName: _name,
      deviceId: deviceId,
      platform: _platform,
    );
    await _open(info, credential);
  }

  Future<void> _submitDisplay() async {
    final l = context.l10n;
    final code = _displayCode.text.trim();
    // Checked here, so that a slip costs none of the few tries.
    if (code.isEmpty) {
      setState(() => _error = l.pairDisplayCodeRequired);
      return;
    }
    if (!displayCodeComplete(code)) {
      setState(() => _error = l.pairDisplayCodeLength);
      return;
    }
    await _run(() async {
      final info = _info!;
      final String credential;
      try {
        credential = await pairDisplay(
          info.server,
          code: code,
          label: _deviceName.text,
          httpClient: _http(),
        );
      } on ApiException catch (e) {
        if (e.statusCode != 400) rethrow;
        if (mounted) setState(() => _error = l.pairDisplayFailed);
        return;
      }
      final api = ApiClient(
        server: info.server,
        credential: credential,
        display: true,
        httpClient: _http(),
      );
      try {
        final account = await fetchAccount(api);
        await ref
            .read(authProvider.notifier)
            .signIn(
              Session(
                server: info.server,
                credential: credential,
                account: account,
                display: true,
              ),
            );
      } finally {
        api.close();
      }
    });
  }

  void _toDisplay() => setState(() {
    _step = _Step.display;
    _error = null;
  });

  Future<void> _open(ServerInfo info, DeviceCredential credential) async {
    final api = ApiClient(
      server: info.server,
      credential: credential.credential,
      httpClient: _http(),
    );
    try {
      final account = await fetchAccount(api);
      await ref
          .read(authProvider.notifier)
          .signIn(
            Session(
              server: info.server,
              credential: credential.credential,
              account: account,
            ),
          );
    } finally {
      api.close();
    }
  }

  void _backToServer() {
    setState(() {
      _step = _Step.server;
      _error = null;
      _info = null;
      _signIn = null;
      _displayCode.clear();
      _invited = false;
      _password.clear();
      _secondFactor.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(pendingPairLinkProvider, (_, link) {
      if (link != null) _consumePairLink();
    });
    ref.listen(pendingInviteProvider, (_, server) {
      if (server != null) _consumeInvite();
    });
    ref.listen(endedDisplayProvider, (_, server) {
      if (server != null) _reopenDisplay();
    });
    final theme = Theme.of(context);
    final l = context.l10n;
    final ended = ref.watch(sessionEndedProvider);
    final displayEnded = ref.watch(endedDisplayProvider) != null;

    return PopScope(
      canPop: _step == _Step.server,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backToServer();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Icon(
                        Icons.home_outlined,
                        size: 56,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(height: 16),
                      if (ended && _step == _Step.server) ...[
                        _Notice(text: l.sessionEndedNotice),
                        const SizedBox(height: 16),
                      ],
                      if (displayEnded &&
                          (_step == _Step.server ||
                              _step == _Step.display)) ...[
                        _Notice(
                          key: const ValueKey('display ended'),
                          text: l.pairDisplayEnded,
                          warning: true,
                        ),
                        const SizedBox(height: 16),
                      ],
                      ...switch (_step) {
                        _Step.server => _serverStep(theme),
                        _Step.signIn => _signInStep(theme),
                        _Step.secondFactor => _secondFactorStep(theme),
                        _Step.display => _displayStep(theme),
                      },
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _serverStep(ThemeData theme) {
    final l = context.l10n;
    final insecure = _server.text.trim().toLowerCase().startsWith('http://');
    return [
      Text(
        l.welcomeTitle,
        style: theme.textTheme.headlineSmall,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 8),
      Text(
        l.welcomeIntro,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 24),
      if (_invited) ...[
        _Notice(
          key: const ValueKey('invite in browser'),
          text: l.inviteInBrowser,
        ),
        const SizedBox(height: 20),
      ],
      TextField(
        controller: _server,
        keyboardType: TextInputType.url,
        autocorrect: false,
        textInputAction: TextInputAction.go,
        decoration: InputDecoration(
          labelText: l.serverAddressLabel,
          hintText: 'yuvomi.example.org',
          border: const OutlineInputBorder(),
          prefixIcon: const Icon(Icons.dns_outlined),
        ),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _connect(),
      ),
      if (insecure) ...[
        const SizedBox(height: 12),
        _Notice(text: l.serverInsecureWarning, warning: true),
      ],
      ..._errorAndButton(l.connect, _connect),
      const SizedBox(height: 12),
      _scanButton(),
      const SizedBox(height: 4),
      TextButton(
        key: const ValueKey('privacy'),
        onPressed: () => openPrivacyPolicy(context, ref),
        child: Text(l.privacyTitle),
      ),
    ];
  }

  List<Widget> _signInStep(ThemeData theme) {
    final l = context.l10n;
    final info = _info!;
    final password = _method == _Method.password;
    return [
      Text(
        l.signInAt(info.server.host),
        style: theme.textTheme.headlineSmall,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 24),
      if (info.passwordLoginEnabled) ...[
        SegmentedButton<_Method>(
          segments: [
            ButtonSegment(
              value: _Method.password,
              label: Text(l.methodPassword),
              icon: const Icon(Icons.password),
            ),
            ButtonSegment(
              value: _Method.pairingCode,
              label: Text(l.methodPairingCode),
              icon: const Icon(Icons.qr_code_2),
            ),
          ],
          selected: {_method},
          onSelectionChanged: _busy
              ? null
              : (value) => setState(() {
                  _method = value.first;
                  _error = null;
                }),
        ),
        const SizedBox(height: 20),
      ] else if (info.ssoEnabled) ...[
        _Notice(
          text: info.ssoHomeAssistant ? l.ssoHintHomeAssistant : l.ssoHint,
        ),
        const SizedBox(height: 20),
      ],
      if (password) ...[
        TextField(
          controller: _username,
          autocorrect: false,
          autofillHints: const [AutofillHints.username],
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: l.usernameLabel,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: l.passwordLabel,
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (_) => _submitSignIn(),
        ),
        if (info.passwordResetEnabled)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              key: const ValueKey('sign in forgot password'),
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (context) => PasswordResetScreen(
                          server: info.server,
                          username: _username.text.trim(),
                        ),
                      ),
                    ),
              child: Text(l.loginForgotPassword),
            ),
          ),
        // The web app has a button for it; here the way in is the code.
        if (info.ssoEnabled) ...[
          const SizedBox(height: 8),
          Text(
            info.ssoHomeAssistant
                ? l.ssoBesidePasswordHomeAssistant
                : l.ssoBesidePassword,
            key: const ValueKey('sign in sso beside'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ] else ...[
        TextField(
          controller: _pairingCode,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.done,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
          ],
          style: theme.textTheme.titleLarge?.copyWith(letterSpacing: 2),
          decoration: InputDecoration(
            labelText: l.pairingCodeLabel,
            border: const OutlineInputBorder(),
          ),
          onSubmitted: (_) => _submitSignIn(),
        ),
        const SizedBox(height: 8),
        Text(
          l.pairingHelp,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        _scanButton(),
      ],
      const SizedBox(height: 12),
      TextField(
        controller: _deviceName,
        maxLength: 100,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: l.deviceNameLabel,
          helperText: l.deviceNameHelp,
          helperMaxLines: 2,
          counterText: '',
          border: const OutlineInputBorder(),
        ),
      ),
      ..._errorAndButton(password ? l.signIn : l.pair, _submitSignIn),
      const SizedBox(height: 4),
      TextButton(
        key: const ValueKey('display pair open'),
        onPressed: _busy ? null : _toDisplay,
        child: Text(l.pairDisplayOpen),
      ),
      TextButton(
        onPressed: _busy ? null : _backToServer,
        child: Text(l.changeServer),
      ),
    ];
  }

  List<Widget> _displayStep(ThemeData theme) {
    final l = context.l10n;
    return [
      Text(
        l.pairDisplayTitle,
        style: theme.textTheme.headlineSmall,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 8),
      Text(
        l.pairDisplayIntro,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 24),
      TextField(
        key: const ValueKey('display code'),
        controller: _displayCode,
        autocorrect: false,
        enableSuggestions: false,
        maxLength: 14,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.next,
        style: theme.textTheme.titleLarge?.copyWith(letterSpacing: 2),
        decoration: InputDecoration(
          labelText: l.pairDisplayCodeLabel,
          helperText: l.pairDisplayCodeHint,
          counterText: '',
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('display label'),
        controller: _deviceName,
        maxLength: 120,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: l.pairDisplayLabelLabel,
          helperText: l.pairDisplayLabelHint,
          helperMaxLines: 2,
          counterText: '',
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _submitDisplay(),
      ),
      ..._errorAndButton(l.pairDisplaySubmit, _submitDisplay),
      const SizedBox(height: 4),
      TextButton(
        onPressed: _busy ? null : _backToServer,
        child: Text(l.changeServer),
      ),
    ];
  }

  List<Widget> _secondFactorStep(ThemeData theme) {
    final l = context.l10n;
    return [
      Text(
        l.secondFactorTitle,
        style: theme.textTheme.headlineSmall,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 8),
      Text(
        l.secondFactorHelp,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 24),
      TextField(
        controller: _secondFactor,
        autofocus: true,
        autocorrect: false,
        autofillHints: const [AutofillHints.oneTimeCode],
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: l.secondFactorLabel,
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _submitSecondFactor(),
      ),
      ..._errorAndButton(l.signIn, _submitSecondFactor),
      const SizedBox(height: 4),
      TextButton(onPressed: _busy ? null : _backToServer, child: Text(l.back)),
    ];
  }

  List<Widget> _errorAndButton(String label, Future<void> Function() action) {
    final scheme = Theme.of(context).colorScheme;
    return [
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(_error!, style: TextStyle(color: scheme.error)),
      ],
      const SizedBox(height: 20),
      FilledButton(
        onPressed: _busy ? null : action,
        child: _busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(label),
      ),
    ];
  }
}

class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.text, this.warning = false});

  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warning ? scheme.errorContainer : scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: warning
              ? scheme.onErrorContainer
              : scheme.onSecondaryContainer,
        ),
      ),
    );
  }
}

Future<String> _defaultDeviceName() async {
  try {
    if (Platform.isAndroid) {
      final info = await DeviceInfoPlugin().androidInfo;
      final brand = info.manufacturer.trim();
      final model = info.model.trim();
      if (model.isEmpty) return 'Android';
      if (brand.isEmpty ||
          model.toLowerCase().startsWith(brand.toLowerCase())) {
        return model;
      }
      return '${brand[0].toUpperCase()}${brand.substring(1)} $model';
    }
    if (Platform.isIOS) return (await DeviceInfoPlugin().iosInfo).name;
  } catch (_) {
    // Only a suggestion for a field the person can edit.
  }
  return 'Android';
}
