import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/documents/document_storage_admin.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';

/// What the page says where the document storage did not do what was
/// asked.
String storageErrorText(AppLocalizations l, StorageException e) =>
    switch (e.failure) {
      StorageFailure.confirm => l.docStoreConfirmExisting,
      StorageFailure.unreadable => l.docStoreUnreadable,
      StorageFailure.required => l.docStoreRequired,
      StorageFailure.webdavNotReady => l.docStoreWebdavNotReady,
      StorageFailure.driveNotReady => l.docStoreDriveNotReady,
      StorageFailure.privateNetwork => l.docStorePrivateNetwork,
      StorageFailure.unresolved => l.docStoreUnresolved,
      StorageFailure.invalidUrl => l.docStoreInvalidUrl,
      StorageFailure.invalidPath => l.docStoreInvalidPath,
      StorageFailure.remote => switch (e.detail) {
        final detail? => l.docStoreTestFailed(detail),
        null => l.docStoreFailed,
      },
      StorageFailure.other => l.docStoreChangeFailed(e.message ?? ''),
    };

/// The name of an upload target as the web app says it.
String storageBackendLabel(AppLocalizations l, StorageBackend backend) =>
    switch (backend) {
      StorageBackend.database => l.docStoreLocal,
      StorageBackend.webdav => l.docStoreWebdavTitle,
      StorageBackend.drive => l.docStoreDriveTitle,
      StorageBackend.localFolder => l.docStoreLocalFolder,
    };

/// The page "Dokumentenspeicher": where new documents go, WebDAV and
/// Google Drive, set by an admin with the administration.
class DocumentStorageScreen extends ConsumerStatefulWidget {
  const DocumentStorageScreen({super.key});

  @override
  ConsumerState<DocumentStorageScreen> createState() =>
      _DocumentStorageScreenState();
}

class _DocumentStorageScreenState extends ConsumerState<DocumentStorageScreen>
    with WidgetsBindingObserver {
  StorageConfig? _config;

  /// Why the page could not load; `null` while it loads or once it did.
  String? _failed;
  bool _busy = false;

  /// Whether the web app was opened to connect Google Drive; coming back to
  /// the app then reads the page anew.
  bool _away = false;

  /// Counts refused choices of the upload target, so the field shows what
  /// the server keeps again.
  int _choices = 0;

  final _url = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _path = TextEditingController();
  bool _enabled = false;
  bool _hidden = true;

  DocumentStorageAdmin get _service => ref.read(documentStorageAdminProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _url.dispose();
    _username.dispose();
    _password.dispose();
    _path.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_away || _busy) return;
    _away = false;
    unawaited(_load());
  }

  String _errorText(Object e) => switch (e) {
    StorageException() => storageErrorText(context.l10n, e),
    AccountException() => adminErrorText(
      context.l10n,
      e,
      ref.read(adminUnlockProvider).stage,
      signedOut: context.l10n.docStoreNeedsAdmin,
    ),
    _ => '$e',
  };

  /// Takes what the server keeps. The WebDAV fields only with [fields]:
  /// on the first load and after saving; reading anew after a test keeps
  /// what was typed. The password is never shown.
  void _take(StorageConfig config, {bool fields = false}) {
    _config = config;
    if (!fields) return;
    _enabled = config.enabled;
    _url.text = config.url;
    _username.text = config.username;
    _path.text = config.path;
    _password.clear();
  }

  Future<void> _load() async {
    setState(() => _failed = null);
    final l = context.l10n;
    try {
      final first = _config == null;
      final config = await withAdministration(ref, l, _service.load);
      if (mounted) setState(() => _take(config, fields: first));
    } on StorageException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Runs [action] with the administration, one at a time, and says what
  /// it answers or why it did not happen. A new state the server sends is
  /// taken; with [reload] the page is read anew, also after a refusal,
  /// because the server then keeps the last test or error.
  Future<StorageFailure?> _act(
    Future<(String, StorageConfig?)> Function() action, {
    bool reload = false,
    bool fields = false,
  }) async {
    if (_busy) return null;
    setState(() => _busy = true);
    StorageFailure? failure;
    try {
      final (said, config) = await withAdministration(
        ref,
        context.l10n,
        action,
      );
      if (mounted) {
        if (config != null) setState(() => _take(config, fields: fields));
        _say(said);
      }
    } on StorageException catch (e) {
      failure = e.failure;
      if (mounted && failure != StorageFailure.confirm) _say(_errorText(e));
    } on AccountException catch (e) {
      reload = false;
      if (mounted) _say(_errorText(e));
    }
    if (mounted) setState(() => _busy = false);
    if (reload && mounted) await _load();
    return failure;
  }

  WebdavDraft get _draft => WebdavDraft(
    enabled: _enabled,
    url: _url.text,
    username: _username.text,
    path: _path.text,
    password: _password.text,
  );

  Future<void> _test() {
    final l = context.l10n;
    final config = _config!;
    final draft = _draft;
    return _act(() async {
      await _service.test(draft, config);
      return (l.docStoreTestSuccess, null);
    }, reload: true);
  }

  Future<bool> _confirmExisting() => confirmAction(
    context,
    title: context.l10n.docStoreConfirmExisting,
    confirm: context.l10n.save,
  );

  /// Saves the WebDAV fields; where documents lie on WebDAV and their way
  /// changes, asks first like the web app, and asks then where the server
  /// wants it confirmed although the page did not know.
  Future<void> _save() async {
    if (_busy) return;
    final l = context.l10n;
    final config = _config!;
    final draft = _draft;
    var confirmed = false;
    if (draft.touchesDocuments(config)) {
      if (!await _confirmExisting() || !mounted) return;
      confirmed = true;
    }
    Future<StorageFailure?> send(bool confirmed) => _act(() async {
      final saved = await _service.save(draft, config, confirmed: confirmed);
      return (l.docStoreSaved, saved);
    }, fields: true);
    final failure = await send(confirmed);
    if (failure != StorageFailure.confirm || confirmed || !mounted) return;
    if (!await _confirmExisting() || !mounted) return;
    await send(true);
  }

  Future<void> _choose(StorageBackend backend) async {
    final l = context.l10n;
    await _act(() async {
      final saved = await _service.choose(backend);
      return (l.docStoreSaved, saved);
    });
    if (mounted) setState(() => _choices++);
  }

  Future<void> _testDrive() {
    final l = context.l10n;
    return _act(() async {
      await _service.testDrive();
      return (l.docStoreTestSuccess, null);
    }, reload: true);
  }

  Future<void> _disconnectDrive() async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.docStoreDriveDisconnectConfirm,
      confirm: l.appleDisconnect,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _act(() async {
      await _service.disconnectDrive();
      return (l.docStoreDriveDisconnected, null);
    }, reload: true);
  }

  Future<void> _openWeb() async {
    final server = ref.read(authProvider).value?.server;
    if (server == null) return;
    _away = true;
    await ref.read(webOpenerProvider)(
      Uri.parse('$server/settings/modules/documents'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final config = _config;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.docStoreTitle),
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
        (final StorageConfig config, _) => AbsorbPointer(
          absorbing: _busy,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  l.docStoreDescription,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              _StatusCard(config: config),
              _TargetCard(config: config, choices: _choices, onChoose: _choose),
              _DriveCard(
                drive: config.drive,
                onOpenWeb: _openWeb,
                onTest: _testDrive,
                onDisconnect: _disconnectDrive,
              ),
              _webdavCard(context, config),
            ],
          ),
        ),
      },
    );
  }

  Widget _webdavCard(BuildContext context, StorageConfig config) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    String? envHint(String field) =>
        config.fixed.contains(field) ? l.docStoreEnvHint : null;
    Widget field(
      String name,
      TextEditingController controller,
      String label, {
      TextInputType? type,
      bool secret = false,
      String? helper,
    }) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: TextField(
        controller: controller,
        enabled: !config.fixed.contains(name),
        keyboardType: type,
        obscureText: secret && _hidden,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          helperText: envHint(name) ?? helper,
          suffixIcon: secret
              ? IconButton(
                  onPressed: () => setState(() => _hidden = !_hidden),
                  icon: Icon(
                    _hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                )
              : null,
        ),
      ),
    );
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: Text(l.docStoreWebdavTitle),
          ),
          SwitchListTile(
            value: _enabled,
            onChanged: config.fixed.contains('enabled')
                ? null
                : (on) => setState(() => _enabled = on),
            title: Text(l.docStoreEnabled),
            subtitle: config.fixed.contains('enabled')
                ? Text(l.docStoreEnvHint)
                : null,
          ),
          const SizedBox(height: 8),
          field('url', _url, l.docStoreUrl, type: TextInputType.url),
          field('username', _username, l.docStoreUsername),
          field(
            'password',
            _password,
            l.docStorePassword,
            secret: true,
            helper: config.passwordSet
                ? '${l.docStorePasswordSet} ${l.docStorePasswordKeep}.'
                : null,
          ),
          field('path', _path, l.docStorePath),
          if (_enabled)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(l.docStoreBackupWarning, style: hint),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  onPressed: _test,
                  icon: const Icon(Icons.power_outlined),
                  label: Text(l.docStoreTest),
                ),
                FilledButton(onPressed: _save, child: Text(l.save)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Where new documents go and how many lie there, as the web app says it.
class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.config});

  final StorageConfig config;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final active = config.active;
    final where = switch (active) {
      StorageBackend.localFolder => config.localPath,
      StorageBackend.webdav => config.target ?? l.docStoreNotConfigured,
      StorageBackend.drive => config.drive.folder,
      StorageBackend.database => l.docStoreDatabase,
    };
    final tested = config.lastTest;
    final lines = [
      '${l.docStoreSelected}: ${storageBackendLabel(l, config.selected)}',
      '${l.docStoreEffective}: ${storageBackendLabel(l, active)}',
      if (active == StorageBackend.localFolder) ...[
        l.docStoreLocalEnvManaged,
        if (config.selected != active) l.docStoreOverride,
      ] else if (active == StorageBackend.webdav) ...[
        '${l.docStoreCount}: ${config.webdavDocuments}',
        '${l.docStoreLastTest}: '
            '${tested == null ? l.docStoreNeverTested : formatMoment(context, tested)}',
      ] else if (active == StorageBackend.drive)
        '${l.docStoreDriveCount}: ${config.drive.documents}',
    ];
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              storageBackendLabel(l, active),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 2),
            Text(where, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            for (final line in lines)
              Text(
                line,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            if (config.lastError case final error?)
              Text(
                '${l.docStoreLastError}: $error',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
          ],
        ),
      ),
    );
  }
}

/// The upload target; only targets that are set up can be chosen.
class _TargetCard extends StatelessWidget {
  const _TargetCard({
    required this.config,
    required this.choices,
    required this.onChoose,
  });

  final StorageConfig config;
  final int choices;
  final void Function(StorageBackend backend) onChoose;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final selected = config.selected == StorageBackend.localFolder
        ? StorageBackend.database
        : config.selected;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<StorageBackend>(
              key: ValueKey('target ${selected.wire} $choices'),
              // Closing the menu gives the focus back to what had it; a
              // WebDAV field typed in before would open the keyboard again.
              onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
              initialValue: selected,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l.docStoreDestination,
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final backend in const [
                  StorageBackend.database,
                  StorageBackend.webdav,
                  StorageBackend.drive,
                ])
                  DropdownMenuItem(
                    value: backend,
                    enabled: config.offers(backend),
                    child: Text(
                      storageBackendLabel(l, backend),
                      style: config.offers(backend)
                          ? null
                          : TextStyle(color: theme.disabledColor),
                    ),
                  ),
              ],
              onChanged: (backend) {
                if (backend == null || backend == selected) return;
                onChoose(backend);
              },
            ),
            const SizedBox(height: 8),
            Text(
              l.docStoreDestinationHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Google Drive as storage: connected in the browser, tested and
/// disconnected here.
class _DriveCard extends StatelessWidget {
  const _DriveCard({
    required this.drive,
    required this.onOpenWeb,
    required this.onTest,
    required this.onDisconnect,
  });

  final DriveStorage drive;
  final VoidCallback onOpenWeb;
  final VoidCallback onTest;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    Widget pad(Widget child, {double bottom = 8}) =>
        Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, bottom), child: child);
    final state = drive.connected
        ? l.caldavConnected
        : drive.configured
        ? l.caldavNotConnected
        : l.googleNotConfigured;
    final tested = drive.lastTest;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: Icon(
              drive.connected ? Icons.cloud_done_outlined : Icons.cloud_off,
              color: drive.connected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            title: Text(l.docStoreDriveTitle),
            subtitle: Text(state),
          ),
          pad(Text(l.docStoreDriveDescription, style: hint)),
          if (drive.connected) ...[
            pad(
              Text(
                [
                  '${l.docStoreDriveAccount}: ${drive.email ?? '-'}',
                  '${l.docStoreDriveFolder}: ${drive.folder}',
                  '${l.docStoreDriveCount}: ${drive.documents}',
                  '${l.docStoreLastTest}: '
                      '${tested == null ? l.docStoreNeverTested : formatMoment(context, tested)}',
                ].join('\n'),
              ),
            ),
            if (drive.lastError case final error?)
              pad(
                Text(
                  '${l.docStoreLastError}: $error',
                  style: TextStyle(color: scheme.error),
                ),
              ),
          ],
          pad(Text(l.docStoreBackupWarning, style: hint)),
          pad(Text(l.docStoreDrivePrivacy, style: hint)),
          if (!drive.configured)
            pad(Text(l.docStoreDriveSetupHint, style: hint), bottom: 16)
          else ...[
            pad(Text(l.googleBrowserHint, style: hint)),
            if (drive.connected && !drive.canDisconnect)
              pad(Text(l.docStoreDriveDisconnectBlocked, style: hint)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (drive.connected) ...[
                    OutlinedButton.icon(
                      onPressed: onTest,
                      icon: const Icon(Icons.power_outlined),
                      label: Text(l.docStoreTest),
                    ),
                    OutlinedButton.icon(
                      onPressed: onOpenWeb,
                      icon: const Icon(Icons.open_in_new),
                      label: Text(l.googleReconnect),
                    ),
                    TextButton(
                      onPressed: drive.canDisconnect ? onDisconnect : null,
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.error,
                      ),
                      child: Text(l.appleDisconnect),
                    ),
                  ] else
                    FilledButton.tonalIcon(
                      onPressed: onOpenWeb,
                      icon: const Icon(Icons.open_in_new),
                      label: Text(l.docStoreDriveConnect),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
