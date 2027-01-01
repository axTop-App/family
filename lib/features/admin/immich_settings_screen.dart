import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/displays/immich_settings.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import '../screensaver/screensaver_host.dart';
import 'account_action.dart';

/// What the page says about a test of the connection.
String immichTestText(AppLocalizations l, ImmichTestOutcome outcome) =>
    switch (outcome) {
      ImmichTestOk() => l.immichTestOk,
      ImmichTestNotConfigured() => l.immichErrorNotConfigured,
      ImmichTestKeyRejected() => l.immichErrorApiKeyRejected,
      ImmichTestStatus(:final status) => l.immichErrorStatus(status),
      ImmichTestUnreachable() => l.immichErrorUnreachable,
      ImmichTestFailed() => l.immichTestFailed,
    };

/// A line under the test button: how the last step went.
class _Note {
  const _Note(this.text, {this.failed = true});

  final String text;
  final bool failed;
}

/// The Immich server of the photo screensaver: read, change and test it,
/// and look at the photos at once, as the web app's settings page does.
class ImmichSettingsScreen extends ConsumerStatefulWidget {
  const ImmichSettingsScreen({super.key});

  @override
  ConsumerState<ImmichSettingsScreen> createState() =>
      _ImmichSettingsScreenState();
}

class _ImmichSettingsScreenState extends ConsumerState<ImmichSettingsScreen> {
  ImmichConfig? _config;
  String? _failed;
  bool _busy = false;
  bool _closing = false;

  final _url = TextEditingController();
  final _apiKey = TextEditingController();
  final _albumId = TextEditingController();

  /// What the checks found, per field.
  Set<ImmichProblem> _problems = const {};
  _Note? _note;
  final _noteKey = GlobalKey();

  ImmichSettings get _service => ref.read(immichSettingsProvider);

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  @override
  void dispose() {
    for (final field in [_url, _apiKey, _albumId]) {
      field.dispose();
    }
    super.dispose();
  }

  String _errorText(AccountException e) => adminErrorText(
    context.l10n,
    e,
    ref.read(adminUnlockProvider).stage,
    signedOut: context.l10n.immichNeedsAdmin,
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

  /// Puts [config] into the fields; the key field stays empty.
  void _show(ImmichConfig config) {
    setState(() {
      _config = config;
      _url.text = config.url;
      _albumId.text = config.albumId;
      _apiKey.clear();
      _problems = const {};
    });
  }

  ImmichDraft _draftOf(ImmichConfig config) => ImmichDraft(
    loaded: config,
    url: _url.text,
    apiKey: _apiKey.text,
    albumId: _albumId.text,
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
  Future<bool> _store(ImmichConfig config, {required bool quiet}) async {
    final l = context.l10n;
    final draft = _draftOf(config);
    final problems = draft.check();
    setState(() => _problems = problems);
    if (problems.isNotEmpty) return false;
    try {
      final saved = await withAdministration(
        ref,
        l,
        () => _service.save(draft),
      );
      if (!mounted) return false;
      _show(saved);
      if (!quiet) _tell(_Note(l.immichSaved, failed: false));
      return true;
    } on ImmichSettingsException catch (e) {
      if (!mounted) return false;
      final problem = e.problem;
      if (problem == null) {
        _tell(_Note(l.immichSaveFailed));
      } else {
        setState(() => _problems = {problem});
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

  /// Saves first, as the web app does, then lets the server ask Immich.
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
      if (!await _store(config, quiet: true)) return;
      final outcome = await withAdministration(ref, l, _service.test);
      if (!mounted) return;
      _tell(
        _Note(immichTestText(l, outcome), failed: outcome is! ImmichTestOk),
      );
    } on AccountException catch (e) {
      if (mounted) _tell(_Note(_errorText(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Saves first, as the web app does, then lays the photos over the page
  /// at once. A touch ends them, as always.
  Future<void> _preview() async {
    final config = _config;
    if (_busy || config == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final l = context.l10n;
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      if (!await _store(config, quiet: true)) return;
      final opened = await ref.read(screensaverControlProvider).preview();
      if (mounted && !opened) _tell(_Note(l.immichPreviewUnavailable));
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
          title: Text(l.immichTitle),
          actions: [
            if (config != null)
              TextButton(
                key: const ValueKey('immich save'),
                onPressed: _busy ? null : _save,
                child: Text(l.save),
              ),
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
          (final ImmichConfig config, _) => AbsorbPointer(
            absorbing: _busy,
            child: _form(context, config),
          ),
        },
      ),
    );
  }

  Widget _form(BuildContext context, ImmichConfig config) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final note = _note;

    TextField field(
      TextEditingController controller,
      ImmichField which,
      String label, {
      required ImmichProblem problem,
      required String problemText,
      String? helper,
      String? hint,
      TextInputType? type,
      bool secret = false,
    }) => TextField(
      key: ValueKey('immich ${which.name}'),
      controller: controller,
      enabled: !config.locked(which),
      keyboardType: type,
      obscureText: secret,
      autocorrect: false,
      enableSuggestions: false,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: config.locked(which) ? l.smtpFromEnvironment : helper,
        helperMaxLines: 3,
        errorText: _problems.contains(problem) ? problemText : null,
        errorMaxLines: 3,
      ),
      onChanged: (_) => setState(() {}),
    );

    const gap = SizedBox(height: 16);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Text(
          l.immichPurpose,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Icon(
              config.enabled ? Icons.check_circle_outline : Icons.error_outline,
              color: config.enabled
                  ? theme.colorScheme.primary
                  : theme.colorScheme.error,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                config.enabled ? l.immichConfigured : l.immichNotConfigured,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        field(
          _url,
          ImmichField.url,
          '${l.immichServerUrl} *',
          problem: ImmichProblem.urlInvalid,
          problemText: l.immichErrorUrlInvalid,
          hint: 'https://photos.example.com',
          type: TextInputType.url,
        ),
        gap,
        field(
          _apiKey,
          ImmichField.apiKey,
          l.immichApiKey,
          problem: ImmichProblem.apiKeyInvalid,
          problemText: l.immichErrorApiKeyInvalid,
          helper: l.immichApiKeyKeep,
          hint: config.apiKeySet ? '••••••••' : null,
          secret: true,
        ),
        gap,
        field(
          _albumId,
          ImmichField.albumId,
          l.immichAlbumId,
          problem: ImmichProblem.albumIdInvalid,
          problemText: l.immichErrorAlbumIdInvalid,
          helper: l.immichAlbumHint,
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              key: const ValueKey('immich test'),
              onPressed: _busy ? null : _test,
              icon: const Icon(Icons.wifi_tethering),
              label: Text(l.immichTest),
            ),
            OutlinedButton.icon(
              key: const ValueKey('immich preview'),
              onPressed: _busy ? null : _preview,
              icon: const Icon(Icons.image_outlined),
              label: Text(l.immichPreview),
            ),
          ],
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
        ],
      ],
    );
  }
}
