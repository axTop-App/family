import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/db/database.dart';
import '../../core/documents/paperless_admin.dart';
import '../../core/documents/paperless_folders.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../admin/account_action.dart';
import '../tasks/tasks_screen.dart' show membersProvider;
import 'documents_providers.dart' show documentVisibilityName;
import 'paperless_folders_screen.dart';

/// What a step of the administration over Paperless could not do, in
/// words; `null` for anything this page has no words for.
String? paperlessManageError(WidgetRef ref, AppLocalizations l, Object error) =>
    switch (error) {
      PaperlessFailure(:final kind) => paperlessFailureText(l, kind),
      final AccountException e => adminErrorText(
        l,
        e,
        ref.read(adminUnlockProvider).stage,
        signedOut: l.paperlessNeedsAdmin,
      ),
      _ => null,
    };

/// Makes a Paperless folder, or changes name and sharing of [folder]. Its
/// source (the view or the tags) stays what it was made with. Pops with
/// `true` once the server has it.
class PaperlessFolderFormScreen extends ConsumerStatefulWidget {
  const PaperlessFolderFormScreen({super.key, this.folder});

  final PaperlessFolder? folder;

  @override
  ConsumerState<PaperlessFolderFormScreen> createState() =>
      _PaperlessFolderFormScreenState();
}

class _PaperlessFolderFormScreenState
    extends ConsumerState<PaperlessFolderFormScreen> {
  late final _name = TextEditingController(text: widget.folder?.name ?? '');
  late String _visibility = widget.folder?.visibility ?? 'private';
  late final Set<int> _members = {...?widget.folder?.allowedMemberIds};
  bool _consent = false;

  List<PaperlessSettings>? _accounts;
  int? _account;
  bool _byTags = false;
  List<PaperlessTag>? _views;
  int? _view;
  List<PaperlessTag>? _tags;
  final Set<int> _chosenTags = {};
  bool _all = true;

  bool _busy = false;
  String? _error;

  /// What could not be read, to try it again: the connections, or as the
  /// administration the views and tags of the chosen one.
  _Unread? _unread;

  bool get _isNew => widget.folder == null;

  @override
  void initState() {
    super.initState();
    if (_isNew) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _readAccounts());
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _readAccounts() async {
    final service = ref.read(paperlessFoldersServiceProvider);
    if (service == null) return;
    final l = context.l10n;
    setState(() {
      _error = null;
      _unread = null;
    });
    try {
      final accounts = await service.settings();
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _account = accounts.firstOrNull?.accountId;
      });
      if (_account != null) await _readSources();
    } on PaperlessFailure catch (failure) {
      if (mounted) {
        setState(() {
          _error = paperlessFailureText(l, failure.kind);
          _unread = _Unread.accounts;
        });
      }
    }
  }

  /// The views and tags of the chosen connection, as the administration
  /// reads them.
  Future<void> _readSources() async {
    final account = _account;
    if (account == null) return;
    final l = context.l10n;
    final admin = ref.read(paperlessAdminProvider);
    setState(() {
      _busy = true;
      _error = null;
      _unread = null;
      _views = null;
      _tags = null;
      _view = null;
      _chosenTags.clear();
    });
    try {
      final views = await withAdministration(
        ref,
        l,
        () => admin.savedViews(account),
      );
      final tags = await withAdministration(
        ref,
        l,
        () => admin.filterTags(account),
      );
      if (!mounted) return;
      setState(() {
        _views = views;
        _tags = tags;
        _view = views.firstOrNull?.id;
      });
    } catch (error) {
      if (!mounted) return;
      final text = paperlessManageError(ref, l, error);
      if (text == null) rethrow;
      setState(() {
        _error = text;
        _unread = _Unread.sources;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  PaperlessFolderDraft get _draft => PaperlessFolderDraft(
    name: _name.text,
    accountId: _account,
    viewId: _byTags ? null : _view,
    tagFilter: _byTags && _chosenTags.isNotEmpty
        ? PaperlessTagFilter(all: _all, tagIds: _chosenTags.toList()..sort())
        : null,
    visibility: _visibility,
    memberIds: _members.toList(),
    shareConfirmed: _consent,
  );

  bool get _widens =>
      paperlessShareWidens(widget.folder, _visibility, _members.toList());

  Future<void> _save() async {
    if (_busy) return;
    final l = context.l10n;
    final draft = _draft;
    if (!(_isNew ? draft.complete : draft.valid)) {
      setState(() => _error = l.paperlessErrInvalid);
      return;
    }
    if (_widens && !_consent) {
      setState(() => _error = l.paperlessErrShare);
      return;
    }
    final admin = ref.read(paperlessAdminProvider);
    final navigator = Navigator.of(context);
    // Outlives the page, see the removal of a folder.
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final folder = widget.folder;
      await withAdministration(
        ref,
        l,
        () =>
            folder == null ? admin.create(draft) : admin.update(folder, draft),
      );
      container.invalidate(paperlessFoldersProvider);
      if (mounted) navigator.pop(true);
    } catch (error) {
      if (!mounted) return;
      final text = paperlessManageError(ref, l, error);
      if (text == null) rethrow;
      setState(() => _error = text);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final self = ref.watch(authProvider).value?.account.user.id;
    final others = [
      for (final member
          in ref.watch(membersProvider).value ?? const <MemberRow>[])
        if (member.id != self) member,
    ];
    final accounts = _accounts;
    final views = _views;
    final tags = _tags;
    const gap = SizedBox(height: 16);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? l.paperlessAdd : l.paperlessEdit),
        actions: [
          TextButton(
            key: const ValueKey('paperless folder save'),
            onPressed: _busy ? null : () => unawaited(_save()),
            child: Text(l.save),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                error,
                key: const ValueKey('paperless folder error'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          if (_unread case final unread?)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: switch (unread) {
                _Unread.accounts => FilledButton.tonal(
                  onPressed: () => unawaited(_readAccounts()),
                  child: Text(l.retry),
                ),
                _Unread.sources => AdminRetry(
                  onBack: () => unawaited(_readSources()),
                  retry: FilledButton.tonal(
                    onPressed: () => unawaited(_readSources()),
                    child: Text(l.retry),
                  ),
                ),
              },
            ),
          TextField(
            key: const ValueKey('paperless folder name'),
            controller: _name,
            maxLength: 200,
            decoration: InputDecoration(labelText: l.paperlessName),
          ),
          if (_isNew) ...[
            gap,
            if (accounts == null) ...[
              if (_unread == null)
                const Center(child: CircularProgressIndicator()),
            ] else if (accounts.isEmpty)
              Text(l.paperlessNoAccounts)
            else ...[
              DropdownButtonFormField<int>(
                key: ValueKey('paperless account $_account'),
                initialValue: _account,
                isExpanded: true,
                decoration: InputDecoration(labelText: l.paperlessAccount),
                items: [
                  for (final account in accounts)
                    DropdownMenuItem(
                      value: account.accountId,
                      child: Text(account.name),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (id) {
                        if (id == null || id == _account) return;
                        setState(() => _account = id);
                        unawaited(_readSources());
                      },
              ),
              gap,
              Text(l.paperlessSource, style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: false, label: Text(l.paperlessView)),
                  ButtonSegment(
                    value: true,
                    label: Text(l.paperlessSourceTags),
                  ),
                ],
                selected: {_byTags},
                onSelectionChanged: (chosen) =>
                    setState(() => _byTags = chosen.single),
              ),
              gap,
              if (!_byTags) ...[
                if (views != null && views.isEmpty)
                  Text(l.paperlessNoViews)
                else if (views != null)
                  DropdownButtonFormField<int>(
                    key: ValueKey('paperless view $_view'),
                    initialValue: _view,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l.paperlessView),
                    items: [
                      for (final view in views)
                        DropdownMenuItem(
                          value: view.id,
                          child: Text(view.name),
                        ),
                    ],
                    onChanged: (id) => setState(() => _view = id),
                  ),
                const SizedBox(height: 8),
                Text(l.paperlessViewHint, style: theme.textTheme.bodySmall),
              ] else ...[
                Text(
                  l.paperlessTagFilterHint,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final tag in tags ?? const <PaperlessTag>[])
                      FilterChip(
                        key: ValueKey('paperless filter tag ${tag.id}'),
                        label: Text(tag.name),
                        selected: _chosenTags.contains(tag.id),
                        onSelected: (on) => setState(
                          () => on
                              ? _chosenTags.add(tag.id)
                              : _chosenTags.remove(tag.id),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<bool>(
                  key: ValueKey('paperless match $_all'),
                  initialValue: _all,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l.paperlessTagMatch),
                  items: [
                    DropdownMenuItem(
                      value: true,
                      child: Text(l.paperlessMatchAll),
                    ),
                    DropdownMenuItem(
                      value: false,
                      child: Text(l.paperlessMatchAny),
                    ),
                  ],
                  onChanged: (all) => setState(() => _all = all ?? true),
                ),
              ],
            ],
          ],
          gap,
          DropdownButtonFormField<String>(
            key: ValueKey('paperless visibility $_visibility'),
            initialValue: _visibility,
            isExpanded: true,
            decoration: InputDecoration(labelText: l.paperlessVisibility),
            items: [
              for (final visibility in const [
                'private',
                'family',
                'restricted',
              ])
                DropdownMenuItem(
                  value: visibility,
                  child: Text(documentVisibilityName(l, visibility)),
                ),
            ],
            onChanged: (visibility) {
              if (visibility != null) setState(() => _visibility = visibility);
            },
          ),
          if (_visibility == 'restricted') ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final member in others)
                  FilterChip(
                    key: ValueKey('paperless member ${member.id}'),
                    label: Text(member.displayName),
                    selected: _members.contains(member.id),
                    onSelected: (on) => setState(
                      () => on
                          ? _members.add(member.id)
                          : _members.remove(member.id),
                    ),
                  ),
              ],
            ),
          ],
          // Asked for only where the folder opens to more people than
          // before; the server wants it then, and only then.
          if (_widens)
            CheckboxListTile(
              key: const ValueKey('paperless consent'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(l.paperlessShareConsent),
              value: _consent,
              onChanged: (on) => setState(() => _consent = on ?? false),
            ),
        ],
      ),
    );
  }
}

enum _Unread { accounts, sources }

/// The settings of the Paperless folders: the own token of this account,
/// and for an admin how the household reads each connection.
class PaperlessSettingsScreen extends ConsumerStatefulWidget {
  const PaperlessSettingsScreen({super.key});

  @override
  ConsumerState<PaperlessSettingsScreen> createState() =>
      _PaperlessSettingsScreenState();
}

class _PaperlessSettingsScreenState
    extends ConsumerState<PaperlessSettingsScreen> {
  List<PaperlessSettings>? _accounts;

  /// The same connections as the administration sees them; `null` until
  /// an admin asked for them.
  Map<int, PaperlessSettings>? _managed;
  String? _error;
  bool _busy = false;

  /// Whether the connections themselves could not be read.
  bool _unread = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _read());
  }

  Future<void> _read() async {
    final service = ref.read(paperlessFoldersServiceProvider);
    if (service == null) return;
    final l = context.l10n;
    try {
      final accounts = await service.settings();
      if (mounted) {
        setState(() {
          _accounts = accounts;
          _error = null;
          _unread = false;
        });
      }
    } on PaperlessFailure catch (failure) {
      if (mounted) {
        setState(() {
          _accounts ??= const [];
          _error = paperlessFailureText(l, failure.kind);
          _unread = true;
        });
      }
    }
  }

  Future<void> _readManaged() async {
    if (_busy) return;
    final l = context.l10n;
    final admin = ref.read(paperlessAdminProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final rows = await withAdministration(ref, l, admin.settings);
      if (!mounted) return;
      setState(() => _managed = {for (final row in rows) row.accountId: row});
    } catch (error) {
      if (!mounted) return;
      final text = paperlessManageError(ref, l, error);
      if (text == null) rethrow;
      setState(() => _error = text);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final accounts = _accounts;
    final managed = _managed;
    final isAdmin =
        ref.watch(authProvider).value?.account.user.isAdmin ?? false;
    return Scaffold(
      appBar: AppBar(title: Text(l.paperlessSettings)),
      body: accounts == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (_error case final error?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: Text(
                      error,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                if (_unread)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilledButton.tonal(
                        onPressed: () => unawaited(_read()),
                        child: Text(l.retry),
                      ),
                    ),
                  ),
                if (accounts.isEmpty && _error == null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(l.paperlessNoAccounts),
                  ),
                for (final account in accounts) ...[
                  SectionHeader(account.name),
                  _OwnToken(
                    key: ValueKey('paperless token ${account.accountId}'),
                    account: account,
                    onChanged: () => unawaited(_read()),
                  ),
                  if (managed?[account.accountId] case final own?)
                    _HouseholdSettings(
                      key: ValueKey(
                        'paperless household ${own.accountId} ${own.revision}',
                      ),
                      settings: own,
                      onSaved: () {
                        unawaited(_readManaged());
                        unawaited(_read());
                      },
                    ),
                ],
                if (isAdmin && managed == null && accounts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: OutlinedButton(
                      key: const ValueKey('paperless settings load'),
                      onPressed: _busy ? null : () => unawaited(_readManaged()),
                      child: Text(l.paperlessSettingsLoad),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// The token this account reads one connection with.
class _OwnToken extends ConsumerStatefulWidget {
  const _OwnToken({super.key, required this.account, required this.onChanged});

  final PaperlessSettings account;
  final VoidCallback onChanged;

  @override
  ConsumerState<_OwnToken> createState() => _OwnTokenState();
}

class _OwnTokenState extends ConsumerState<_OwnToken> {
  final _token = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(
    Future<void> Function(PaperlessFolders service) action,
    String done,
  ) async {
    final service = ref.read(paperlessFoldersServiceProvider);
    if (service == null || _busy) return;
    final l = context.l10n;
    setState(() => _busy = true);
    try {
      await action(service);
      if (!mounted) return;
      _token.clear();
      _say(done);
      widget.onChanged();
    } on PaperlessFailure catch (failure) {
      if (mounted) {
        _say(
          failure.kind == PaperlessFailureKind.invalid
              ? l.paperlessTokenInvalid
              : paperlessFailureText(l, failure.kind),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final account = widget.account;
    if (!account.personal && !account.hasPersonalToken) {
      return ListTile(
        leading: const Icon(Icons.key_outlined),
        title: Text(l.paperlessMyToken),
        subtitle: Text(l.paperlessTokenSharedNote),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            account.hasPersonalToken
                ? l.paperlessTokenSet
                : l.paperlessTokenMissing,
          ),
          const SizedBox(height: 8),
          TextField(
            key: ValueKey('paperless token field ${account.accountId}'),
            controller: _token,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            maxLength: 500,
            decoration: InputDecoration(labelText: l.paperlessMyToken),
          ),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.tonal(
                key: ValueKey('paperless token save ${account.accountId}'),
                onPressed: _busy
                    ? null
                    : () {
                        final token = _token.text;
                        if (!paperlessTokenValid(token)) {
                          _say(l.paperlessTokenInvalid);
                          return;
                        }
                        unawaited(
                          _run(
                            (s) => s.saveToken(account.accountId, token),
                            l.paperlessTokenSaved,
                          ),
                        );
                      },
                child: Text(l.paperlessSaveToken),
              ),
              if (account.hasPersonalToken)
                TextButton(
                  key: ValueKey('paperless token remove ${account.accountId}'),
                  onPressed: _busy
                      ? null
                      : () => unawaited(
                          _run(
                            (s) => s.removeToken(account.accountId),
                            l.paperlessTokenRemoved,
                          ),
                        ),
                  child: Text(l.paperlessDeleteToken),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// How the household reads one connection: whose token, which tags may
/// change in folders, what stands beside a document's name.
class _HouseholdSettings extends ConsumerStatefulWidget {
  const _HouseholdSettings({
    super.key,
    required this.settings,
    required this.onSaved,
  });

  final PaperlessSettings settings;
  final VoidCallback onSaved;

  @override
  ConsumerState<_HouseholdSettings> createState() => _HouseholdSettingsState();
}

class _HouseholdSettingsState extends ConsumerState<_HouseholdSettings> {
  late bool _personal = widget.settings.personal;
  late final List<String> _fields = [...widget.settings.displayFields];
  late bool _allTags = widget.settings.allowedTagIds == null;
  late final Set<int> _allowed = {...?widget.settings.allowedTagIds};
  List<PaperlessTag>? _tags;
  bool _busy = false;

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  @override
  void initState() {
    super.initState();
    if (!_allTags) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _readTags());
    }
  }

  Future<void> _readTags() async {
    if (_tags != null) return;
    final l = context.l10n;
    final admin = ref.read(paperlessAdminProvider);
    try {
      final tags = await withAdministration(
        ref,
        l,
        () => admin.settingsTags(widget.settings.accountId),
      );
      if (mounted) setState(() => _tags = tags);
    } catch (error) {
      if (!mounted) return;
      final text = paperlessManageError(ref, l, error);
      if (text == null) rethrow;
      setState(() => _tags = const []);
      _say(text);
    }
  }

  Future<void> _save() async {
    if (_busy) return;
    final l = context.l10n;
    final admin = ref.read(paperlessAdminProvider);
    setState(() => _busy = true);
    try {
      await withAdministration(
        ref,
        l,
        () => admin.saveSettings(
          widget.settings,
          personal: _personal,
          allowedTagIds: _allTags ? null : _allowed.toList(),
          displayFields: _fields,
        ),
      );
      if (!mounted) return;
      _say(l.paperlessSettingsSaved);
      widget.onSaved();
    } catch (error) {
      if (!mounted) return;
      final text = paperlessManageError(ref, l, error);
      if (text == null) rethrow;
      _say(text);
      // Somebody else changed them: read what stands there now.
      if (error case PaperlessFailure(kind: PaperlessFailureKind.changed)) {
        widget.onSaved();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final tags = _tags;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.paperlessSettingsAdmin, style: theme.textTheme.titleSmall),
          const SizedBox(height: 12),
          Text(l.paperlessTokenMode, style: theme.textTheme.labelLarge),
          Text(l.paperlessTokenModeHint, style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          DropdownButtonFormField<bool>(
            key: ValueKey('paperless mode $_personal'),
            initialValue: _personal,
            isExpanded: true,
            items: [
              DropdownMenuItem(
                value: false,
                child: Text(l.paperlessModeShared),
              ),
              DropdownMenuItem(
                value: true,
                child: Text(l.paperlessModePersonal),
              ),
            ],
            onChanged: (personal) =>
                setState(() => _personal = personal ?? false),
          ),
          const SizedBox(height: 16),
          Text(l.paperlessDisplayFields, style: theme.textTheme.labelLarge),
          Text(l.paperlessDisplayFieldsHint, style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final field in paperlessDisplayFieldChoices)
                FilterChip(
                  key: ValueKey('paperless field $field'),
                  label: Text(paperlessFieldName(l, field)),
                  selected: _fields.contains(field),
                  onSelected: (on) => setState(
                    () => on ? _fields.add(field) : _fields.remove(field),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(l.paperlessAllowedTags, style: theme.textTheme.labelLarge),
          Text(l.paperlessAllowedTagsHint, style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          DropdownButtonFormField<bool>(
            key: ValueKey('paperless all tags $_allTags'),
            initialValue: _allTags,
            isExpanded: true,
            items: [
              DropdownMenuItem(value: true, child: Text(l.paperlessAllTags)),
              DropdownMenuItem(
                value: false,
                child: Text(l.paperlessSelectedTags),
              ),
            ],
            onChanged: (all) {
              setState(() => _allTags = all ?? true);
              if (!_allTags) unawaited(_readTags());
            },
          ),
          if (!_allTags) ...[
            const SizedBox(height: 8),
            if (tags == null)
              const LinearProgressIndicator()
            else
              Wrap(
                spacing: 8,
                children: [
                  for (final tag in tags)
                    FilterChip(
                      key: ValueKey('paperless allowed ${tag.id}'),
                      label: Text(tag.name),
                      selected: _allowed.contains(tag.id),
                      onSelected: (on) => setState(
                        () =>
                            on ? _allowed.add(tag.id) : _allowed.remove(tag.id),
                      ),
                    ),
                ],
              ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            key: ValueKey(
              'paperless settings save ${widget.settings.accountId}',
            ),
            onPressed: _busy ? null : () => unawaited(_save()),
            child: Text(l.save),
          ),
          const Divider(height: 32),
        ],
      ),
    );
  }
}
