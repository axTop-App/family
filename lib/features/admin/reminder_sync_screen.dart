import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/calendar/caldav_accounts.dart';
import '../../core/widgets/common.dart';
import 'account_action.dart';
import 'assignees_dialog.dart';
import 'calendar_sync_screen.dart';

/// An account with its reminder lists, or why they did not load.
class _Entry {
  const _Entry(this.account, {this.lists, this.failed});

  final CaldavAccount account;
  final List<CaldavReminderList>? lists;
  final String? failed;
}

/// The page "Erinnerungs-Synchronisation": the reminder lists of each
/// CalDAV account; an admin picks which are synced, whether their entries go
/// to tasks or shopping and who new tasks from them are assigned to.
class ReminderSyncScreen extends ConsumerStatefulWidget {
  const ReminderSyncScreen({super.key});

  @override
  ConsumerState<ReminderSyncScreen> createState() => _ReminderSyncScreenState();
}

class _ReminderSyncScreenState extends ConsumerState<ReminderSyncScreen> {
  List<_Entry>? _entries;

  /// The members of the household; `null` where they did not load.
  Map<int, String>? _members;

  /// Why the last run with the lists had errors, by account; `null` where
  /// that could not be read.
  Map<int, CaldavRunFailure>? _failures = const {};

  /// Why the page could not load; `null` while it loads or once it did.
  String? _failed;
  bool _busy = false;

  CaldavAccounts get _service => ref.read(caldavAccountsProvider);

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  String _errorText(Object e) => switch (e) {
    CaldavException() => caldavErrorText(context.l10n, e),
    AccountException() => adminErrorText(
      context.l10n,
      e,
      ref.read(adminUnlockProvider).stage,
      signedOut: context.l10n.remSyncNeedsAdmin,
    ),
    _ => '$e',
  };

  /// Reads the accounts, the members and the lists of each account; what is
  /// shown stays until the new state is there.
  Future<void> _load() async {
    setState(() => _failed = null);
    final l = context.l10n;
    try {
      final accounts = await withAdministration(ref, l, _service.accounts);
      Map<int, String>? members;
      if (accounts.isNotEmpty) {
        try {
          members = {
            for (final member in await _service.householdMembers())
              member.id: member.name,
          };
        } on AccountException {
          // The lists still show; their people read "?".
        } on CaldavException {
          // As above.
        }
      }
      // How the runs with the lists ended; the account itself only tells of
      // the calendars. Without an answer the page says that it is unknown.
      Map<int, CaldavRunFailure>? failures = const {};
      if (accounts.isNotEmpty) {
        try {
          failures = await _service.reminderFailures();
        } on AccountException {
          failures = null;
        } on CaldavException {
          failures = null;
        }
      }
      final entries = <_Entry>[];
      for (final account in accounts) {
        try {
          entries.add(
            _Entry(account, lists: await _service.reminderLists(account)),
          );
        } on CaldavException catch (e) {
          if (!mounted) return;
          entries.add(_Entry(account, failed: _errorText(e)));
        } on AccountException catch (e) {
          if (!mounted) return;
          entries.add(_Entry(account, failed: _errorText(e)));
        }
      }
      if (mounted) {
        setState(() {
          _entries = entries;
          _members = members;
          _failures = failures;
        });
      }
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Runs [action] with the administration, one at a time, and says what it
  /// answers or why it did not happen. Where it happened, or the account or
  /// the list is gone meanwhile, the page is read anew; otherwise it stays
  /// as it was.
  Future<void> _act(Future<String> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    var changed = true;
    try {
      final said = await withAdministration(ref, context.l10n, action);
      if (mounted) _say(said);
    } on CaldavException catch (e) {
      changed =
          e.failure == CaldavFailure.gone ||
          e.failure == CaldavFailure.listGone;
      if (mounted) _say(_errorText(e));
    } on AccountException catch (e) {
      changed = false;
      if (mounted) _say(_errorText(e));
    }
    if (changed && mounted) await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _toggle(
    CaldavAccount account,
    CaldavReminderList list,
    bool enabled,
  ) {
    final l = context.l10n;
    return _act(() async {
      await _service.setReminderList(account, list, enabled: enabled);
      return enabled ? l.remListOn : l.remListOff;
    });
  }

  Future<void> _target(
    CaldavAccount account,
    CaldavReminderList list,
    String target,
  ) {
    if (target == list.target) return Future.value();
    final l = context.l10n;
    return _act(() async {
      final released = await _service.setReminderList(
        account,
        list,
        target: target,
      );
      return released > 0 ? l.remMapReleased : l.remMapUpdated;
    });
  }

  Future<void> _assignees(
    CaldavAccount account,
    CaldavReminderList list,
  ) async {
    if (_busy) return;
    final members = _members;
    if (members == null) {
      // Without the members there is nothing to choose from; reading the
      // page anew may bring them.
      await _load();
      return;
    }
    final chosen = await showDialog<List<int>>(
      context: context,
      builder: (_) => AssigneesDialog(
        members: members,
        chosen: list.assignees,
        hint: context.l10n.remAssigneesHint,
      ),
    );
    if (chosen == null || !mounted) return;
    if (sameAssignees(list.assignees, chosen)) return;
    final l = context.l10n;
    await _act(() async {
      await _service.setReminderList(account, list, assignees: chosen);
      return l.remMapUpdated;
    });
  }

  Future<void> _syncNow() {
    final l = context.l10n;
    return _act(() async {
      final failed = await _service.syncReminders();
      return failed.isEmpty ? l.remSynced : l.remSyncFailed;
    });
  }

  Future<void> _refresh(CaldavAccount account) {
    final l = context.l10n;
    return _act(() async {
      await _service.reminderLists(account, refresh: true);
      return l.remRefreshed;
    });
  }

  Future<void> _toCalendarSync() async {
    await context.push('/more/admin/calendar-sync');
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final entries = _entries;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.remSyncTitle),
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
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
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  l.remHint,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (entries.isEmpty) ...[
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l.remNoAccounts),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.tonal(
                      onPressed: _toCalendarSync,
                      child: Text(l.calSyncTitle),
                    ),
                  ),
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.tonalIcon(
                      onPressed: _syncNow,
                      icon: const Icon(Icons.sync),
                      label: Text(l.remSyncNow),
                    ),
                  ),
                ),
              for (final entry in entries)
                _AccountCard(
                  entry: entry,
                  members: _members,
                  failure: _failures?[entry.account.id],
                  unknown: _failures == null,
                  onToggle: (list, enabled) =>
                      _toggle(entry.account, list, enabled),
                  onTarget: (list, target) =>
                      _target(entry.account, list, target),
                  onAssignees: (list) => _assignees(entry.account, list),
                  onRefresh: () => _refresh(entry.account),
                ),
            ],
          ),
        ),
      },
    );
  }
}

/// One account: its state and its reminder lists, each with its tick, where
/// its entries go and, for tasks, who they are assigned to.
class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.entry,
    required this.members,
    required this.failure,
    required this.unknown,
    required this.onToggle,
    required this.onTarget,
    required this.onAssignees,
    required this.onRefresh,
  });

  final _Entry entry;
  final Map<int, String>? members;

  /// Why the last run with the lists had errors, and whether that could not
  /// be read.
  final CaldavRunFailure? failure;
  final bool unknown;
  final void Function(CaldavReminderList list, bool enabled) onToggle;
  final void Function(CaldavReminderList list, String target) onTarget;
  final void Function(CaldavReminderList list) onAssignees;
  final VoidCallback onRefresh;

  String _people(BuildContext context, List<int> ids) {
    if (ids.isEmpty) return context.l10n.remAssigneesNone;
    return [for (final id in ids) members?[id] ?? '?'].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final account = entry.account;
    final lists = entry.lists;
    final last = account.lastSync;
    final connected = last != null && entry.failed == null;
    final active = lists?.where((list) => list.enabled).length ?? 0;
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: Icon(
              unknown
                  ? Icons.help_outline
                  : failure != null
                  ? Icons.sync_problem
                  : connected
                  ? Icons.cloud_done_outlined
                  : Icons.cloud_off_outlined,
              color: failure != null
                  ? scheme.error
                  : connected && !unknown
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            ),
            title: Text(account.name),
            subtitle: Text(
              [
                unknown
                    ? l.remStateUnknown
                    : failure != null
                    ? l.caldavLastFailed
                    : connected
                    ? l.caldavConnected
                    : l.caldavNotConnected,
                if (last != null)
                  l.caldavLastSync(formatMoment(context, last))
                else
                  l.caldavNeverSynced,
                if (lists != null) l.remEnabledCount(active),
              ].join('\n'),
            ),
            isThreeLine: true,
          ),
          if (unknown || failure != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                unknown ? l.remStateUnread : caldavRunText(l, failure!),
                style: TextStyle(color: scheme.error),
              ),
            ),
          if (account.url.toLowerCase().contains('icloud.com'))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(l.remAppleNote, style: hint),
            ),
          if (entry.failed case final failed?)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(failed, style: TextStyle(color: scheme.error)),
            ),
          if (lists != null && lists.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(l.remEmpty, style: hint),
            ),
          for (final list in lists ?? const <CaldavReminderList>[]) ...[
            CheckboxListTile(
              value: list.enabled,
              onChanged: (on) => onToggle(list, on ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(list.name),
              subtitle: list.writable
                  ? null
                  : Text(
                      list.waitingUploads > 0
                          ? l.remReadOnlyWaiting(list.waitingUploads)
                          : l.remReadOnly,
                    ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(56, 0, 16, 4),
              child: SegmentedButton<String>(
                segments: [
                  ButtonSegment(
                    value: 'tasks',
                    icon: const Icon(Icons.task_alt),
                    label: Text(l.remTargetTasks),
                  ),
                  ButtonSegment(
                    value: 'shopping',
                    icon: const Icon(Icons.shopping_cart_outlined),
                    label: Text(l.remTargetShopping),
                  ),
                ],
                selected: {list.target},
                showSelectedIcon: false,
                onSelectionChanged: (chosen) => onTarget(list, chosen.single),
              ),
            ),
            if (list.target == 'tasks')
              ListTile(
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  56,
                  0,
                  16,
                  0,
                ),
                leading: const Icon(Icons.people_outline),
                title: Text(l.remAssignees),
                subtitle: Text(_people(context, list.assignees)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onAssignees(list),
              ),
            const Divider(indent: 16, endIndent: 16),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: TextButton(onPressed: onRefresh, child: Text(l.remRefresh)),
          ),
        ],
      ),
    );
  }
}
