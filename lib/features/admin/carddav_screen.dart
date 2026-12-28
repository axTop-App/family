import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/contacts/carddav_accounts.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';
import 'carddav_account_form_screen.dart';

/// What the pages say where the server refused a CardDAV account; [sync]
/// where a run failed.
String carddavErrorText(
  AppLocalizations l,
  CarddavException e, {
  bool sync = false,
}) => switch (e.failure) {
  CarddavFailure.internal => sync ? l.carddavSyncFailed : l.carddavFailed,
  CarddavFailure.duplicate => l.caldavDuplicate,
  CarddavFailure.passwordRequired => l.carddavPasswordRequired,
  CarddavFailure.gone => l.caldavGone,
  CarddavFailure.remote => switch (e.detail) {
    final detail? => l.caldavFailedDetail(detail),
    null => l.carddavFailed,
  },
};

/// An account with its address books, or why they did not load.
class _Entry {
  const _Entry(this.account, {this.books, this.failed});

  final CarddavAccount account;
  final List<CarddavAddressbook>? books;
  final String? failed;
}

/// The page "CardDAV Kontakte": the household's CardDAV accounts with their
/// address books; an admin connects, edits and disconnects them, picks the
/// address books and syncs.
class CarddavScreen extends ConsumerStatefulWidget {
  const CarddavScreen({super.key});

  @override
  ConsumerState<CarddavScreen> createState() => _CarddavScreenState();
}

class _CarddavScreenState extends ConsumerState<CarddavScreen> {
  List<_Entry>? _entries;
  String? _failed;
  bool _busy = false;

  CarddavAccounts get _service => ref.read(carddavAccountsProvider);

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  String _errorText(Object e, {bool sync = false}) => switch (e) {
    CarddavException() => carddavErrorText(context.l10n, e, sync: sync),
    AccountException() => adminErrorText(
      context.l10n,
      e,
      ref.read(adminUnlockProvider).stage,
      signedOut: context.l10n.carddavNeedsAdmin,
    ),
    _ => '$e',
  };

  Future<void> _load() async {
    setState(() => _failed = null);
    final l = context.l10n;
    try {
      final accounts = await withAdministration(ref, l, _service.accounts);
      final entries = <_Entry>[];
      for (final account in accounts) {
        try {
          final books = await withAdministration(
            ref,
            l,
            () => _service.addressbooks(account),
          );
          entries.add(_Entry(account, books: books));
        } on CarddavException catch (e) {
          if (!mounted) return;
          entries.add(_Entry(account, failed: _errorText(e)));
        } on AccountException catch (e) {
          if (!mounted) return;
          entries.add(_Entry(account, failed: _errorText(e)));
        }
      }
      if (mounted) setState(() => _entries = entries);
    } on CarddavException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Runs [action] with the administration, one at a time, and says what
  /// it answers or why it did not happen. The page reads anew after
  /// [reload] actions, also where they failed: a failed run leaves its
  /// reason at the account.
  Future<bool> _act(
    Future<String> Function() action, {
    bool reload = true,
    bool sync = false,
  }) async {
    if (_busy) return false;
    setState(() => _busy = true);
    var done = false;
    var reached = true;
    try {
      final said = await withAdministration(ref, context.l10n, action);
      done = true;
      if (mounted) _say(said);
    } on CarddavException catch (e) {
      if (mounted) _say(_errorText(e, sync: sync));
    } on AccountException catch (e) {
      reached = e.failure != AccountFailure.offline;
      if (mounted) _say(_errorText(e));
    }
    if (mounted) setState(() => _busy = false);
    if (reload && reached && mounted) await _load();
    return done;
  }

  void _setBooks(CarddavAccount account, List<CarddavAddressbook> books) =>
      setState(() {
        _entries = [
          for (final entry in _entries ?? const <_Entry>[])
            entry.account.id == account.id
                ? _Entry(account, books: books)
                : entry,
        ];
      });

  Future<void> _toggle(
    _Entry entry,
    CarddavAddressbook book, {
    required bool enabled,
  }) async {
    final l = context.l10n;
    final done = await _act(() async {
      await _service.setEnabled(book, enabled: enabled);
      return enabled ? l.carddavBookOn : l.carddavBookOff;
    }, reload: false);
    if (!done || !mounted) return;
    _setBooks(entry.account, [
      for (final b in entry.books ?? const <CarddavAddressbook>[])
        b.id == book.id ? b.copyWith(enabled: enabled) : b,
    ]);
  }

  /// Switches every address book of [entry] that is not yet as [enabled],
  /// one after the other; what went through stays switched.
  Future<void> _toggleAll(_Entry entry, {required bool enabled}) async {
    final l = context.l10n;
    final books = [...?entry.books];
    await _act(() async {
      for (final (i, book) in books.indexed) {
        if (book.enabled == enabled) continue;
        await _service.setEnabled(book, enabled: enabled);
        books[i] = book.copyWith(enabled: enabled);
      }
      return enabled ? l.carddavAllOn : l.carddavAllOff;
    });
  }

  Future<void> _refresh(_Entry entry) {
    final l = context.l10n;
    return _act(() async {
      await _service.refresh(entry.account);
      return l.carddavRefreshed;
    });
  }

  Future<void> _sync(_Entry entry) {
    final l = context.l10n;
    return _act(() async {
      await _service.sync(entry.account);
      return l.carddavSynced;
    }, sync: true);
  }

  Future<void> _disconnect(_Entry entry) async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.caldavDisconnectTitle(entry.account.name),
      detail: l.carddavDisconnectDetail,
      confirm: l.carddavDisconnect,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _act(() async {
      await _service.remove(entry.account);
      return l.carddavRemoved;
    });
  }

  Future<void> _open({CarddavAccount? account}) async {
    final accounts = [
      for (final entry in _entries ?? const <_Entry>[]) entry.account,
    ];
    final said = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) =>
            CarddavAccountFormScreen(account: account, accounts: accounts),
      ),
    );
    if (!mounted) return;
    if (said != null) _say(said);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final entries = _entries;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.carddavTitle),
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      floatingActionButton: entries == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _open,
              icon: const Icon(Icons.add),
              label: Text(l.carddavAdd),
            ),
      body: switch ((entries, _failed)) {
        (_, final String failed) => AdminLoadFailed(
          text: failed,
          onRetry: _load,
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<_Entry> entries, _) => AbsorbPointer(
          absorbing: _busy,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  l.carddavDescription,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (entries.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l.carddavEmpty),
                ),
              for (final entry in entries)
                _AccountCard(
                  entry: entry,
                  onToggle: (book, on) => _toggle(entry, book, enabled: on),
                  onAll: (on) => _toggleAll(entry, enabled: on),
                  onSync: () => _sync(entry),
                  onRefresh: () => _refresh(entry),
                  onEdit: () => _open(account: entry.account),
                  onDisconnect: () => _disconnect(entry),
                ),
            ],
          ),
        ),
      },
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.entry,
    required this.onToggle,
    required this.onAll,
    required this.onSync,
    required this.onRefresh,
    required this.onEdit,
    required this.onDisconnect,
  });

  final _Entry entry;
  final void Function(CarddavAddressbook book, bool enabled) onToggle;
  final void Function(bool enabled) onAll;
  final VoidCallback onSync;
  final VoidCallback onRefresh;
  final VoidCallback onEdit;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final account = entry.account;
    final books = entry.books;
    final last = account.lastSync;
    final error = account.lastError;
    final active = books?.where((b) => b.enabled).length ?? 0;
    // As the web app words it.
    final status = switch (null) {
      _ when books != null && active == 0 => l.carddavNoneEnabled,
      _ when error != null => l.carddavPartlyFailed,
      _ when last != null => l.caldavConnected,
      _ => l.carddavNotSynced,
    };
    final good = error == null && last != null && active > 0;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: Icon(
              good ? Icons.contacts_outlined : Icons.sync_problem_outlined,
              color: error != null
                  ? scheme.error
                  : good
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            ),
            title: Text(account.name),
            subtitle: Text(
              [
                status,
                // "Noch nicht synchronisiert" says it already.
                if (last != null)
                  l.caldavLastSync(formatMoment(context, last))
                else if (status != l.carddavNotSynced)
                  l.caldavNeverSynced,
                [
                  account.url,
                  account.username,
                ].where((part) => part.isNotEmpty).join(' · '),
              ].join('\n'),
            ),
            isThreeLine: true,
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                l.appleLastError(error),
                style: TextStyle(color: scheme.error),
              ),
            ),
          if (entry.failed case final failed?)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(failed, style: TextStyle(color: scheme.error)),
            ),
          if (books != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                l.carddavBooksOfTotal(active, books.length),
                style: theme.textTheme.titleSmall,
              ),
            ),
            for (final book in books)
              CheckboxListTile(
                value: book.enabled,
                onChanged: (on) => onToggle(book, on ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(book.name),
                subtitle: book.lastError == null
                    ? null
                    : Text(
                        book.lastError!,
                        style: TextStyle(color: scheme.error),
                      ),
              ),
            if (books.length > 1)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: active == books.length
                          ? null
                          : () => onAll(true),
                      child: Text(l.carddavEnableAll),
                    ),
                    TextButton(
                      onPressed: active == 0 ? null : () => onAll(false),
                      child: Text(l.carddavDisableAll),
                    ),
                  ],
                ),
              ),
          ],
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  // Without an active address book there is nothing to
                  // sync; the status line says why.
                  onPressed: books != null && active > 0 ? onSync : null,
                  icon: const Icon(Icons.sync),
                  label: Text(l.caldavSyncNow),
                ),
                TextButton(onPressed: onRefresh, child: Text(l.carddavRefresh)),
                TextButton(onPressed: onEdit, child: Text(l.carddavEditAction)),
                TextButton(
                  onPressed: onDisconnect,
                  style: TextButton.styleFrom(foregroundColor: scheme.error),
                  child: Text(l.carddavDisconnect),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
