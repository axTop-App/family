import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart' show ownColors;
import '../../core/api/api_exception.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/calendar/calendar_subscriptions.dart';
import '../../core/calendar/own_calendars.dart' show ownCalendarColorDefault;
import '../../core/db/database.dart' show MemberRow;
import '../../core/widgets/color_dots.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../admin/assignees_dialog.dart';
import '../tasks/tasks_screen.dart' show membersProvider;
import 'calendar_providers.dart';

/// What the page says when a change of a subscription did not go through,
/// in the words of the web app.
String subscriptionProblemText(
  AppLocalizations l,
  SubscriptionProblem problem,
) => switch (problem.kind) {
  SubscriptionFailure.offline => l.subscriptionsOffline,
  SubscriptionFailure.nameInvalid => l.subscriptionNameInvalid,
  SubscriptionFailure.urlInvalid => l.subscriptionUrlInvalid,
  SubscriptionFailure.urlScheme => l.subscriptionUrlScheme,
  SubscriptionFailure.privateAddress => l.subscriptionPrivateAddress,
  SubscriptionFailure.httpStatus => l.subscriptionHttpStatus(
    '${problem.param ?? '?'}',
  ),
  SubscriptionFailure.tooLarge => l.subscriptionTooLarge(
    '${problem.param ?? '?'}',
  ),
  SubscriptionFailure.tooMany => l.subscriptionTooMany,
  SubscriptionFailure.gone => l.subscriptionGone,
  SubscriptionFailure.notOwner => l.subscriptionNotOwner,
  SubscriptionFailure.calendarGone => l.importCalendarGone,
  SubscriptionFailure.notAllowed => l.ownCalendarNotAllowed,
  SubscriptionFailure.failed => l.ownCalendarFailed,
};

/// The ICS subscriptions the account may see, as the web app manages them
/// under "ICS-Abonnements": to file with the right to write the calendar,
/// and to change, sync and delete one's own. Only with a connection.
class CalendarSubscriptionsScreen extends ConsumerStatefulWidget {
  const CalendarSubscriptionsScreen({super.key});

  @override
  ConsumerState<CalendarSubscriptionsScreen> createState() =>
      _CalendarSubscriptionsScreenState();
}

class _CalendarSubscriptionsScreenState
    extends ConsumerState<CalendarSubscriptionsScreen> {
  /// The subscriptions being synced right now.
  final _syncing = <int>{};

  void _reload() => ref.invalidate(calendarSubscriptionsProvider);

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _open([CalendarSubscription? sub]) async {
    final said = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SubscriptionSheet(subscription: sub),
    );
    if (!mounted) return;
    _reload();
    if (said != null) _say(said);
  }

  Future<void> _sync(CalendarSubscription sub) async {
    final writer = ref.read(subscriptionWriterProvider);
    if (writer == null || _syncing.contains(sub.id)) return;
    final l = context.l10n;
    setState(() => _syncing.add(sub.id));
    final problem = await writer.sync(sub);
    if (!mounted) return;
    setState(() => _syncing.remove(sub.id));
    _reload();
    _say(
      problem == null
          ? l.subscriptionSynced
          : '${l.subscriptionSyncError}: ${subscriptionProblemText(l, problem)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final canWrite = session?.canWrite('calendar') ?? false;
    final me = session?.account.user.id;
    final subscriptions = ref.watch(calendarSubscriptionsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.subscriptionsTitle)),
      floatingActionButton: canWrite && subscriptions.hasValue
          ? FloatingActionButton.extended(
              onPressed: _open,
              icon: const Icon(Icons.add),
              label: Text(l.subscriptionAdd),
            )
          : null,
      // The list read before stays while it is read again.
      body: switch (subscriptions) {
        AsyncValue(:final error?, isLoading: false) => _NotLoaded(
          offline: error is ApiException && error.kind == ApiErrorKind.network,
          onRetry: _reload,
        ),
        AsyncValue(:final value?) => RefreshIndicator(
          onRefresh: () async {
            _reload();
            try {
              await ref.read(calendarSubscriptionsProvider.future);
            } catch (_) {}
          },
          child: _List(
            subscriptions: value,
            manages: (sub) => canWrite && sub.ownedBy(me),
            syncing: _syncing,
            onOpen: _open,
            onSync: _sync,
          ),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _List extends StatelessWidget {
  const _List({
    required this.subscriptions,
    required this.manages,
    required this.syncing,
    required this.onOpen,
    required this.onSync,
  });

  final List<CalendarSubscription> subscriptions;
  final bool Function(CalendarSubscription sub) manages;
  final Set<int> syncing;
  final void Function(CalendarSubscription sub) onOpen;
  final void Function(CalendarSubscription sub) onSync;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for the button over the last subscription.
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text(
            l.subscriptionsHint,
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        ),
        if (subscriptions.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(l.subscriptionsEmpty),
          ),
        for (final sub in subscriptions)
          _Row(
            subscription: sub,
            manages: manages(sub),
            syncing: syncing.contains(sub.id),
            onOpen: () => onOpen(sub),
            onSync: () => onSync(sub),
          ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.subscription,
    required this.manages,
    required this.syncing,
    required this.onOpen,
    required this.onSync,
  });

  final CalendarSubscription subscription;
  final bool manages;
  final bool syncing;
  final VoidCallback onOpen;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final sub = subscription;
    final last = sub.lastSync;
    return ListTile(
      leading: Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: parseHexColor(sub.color, fallback: scheme.primary),
        ),
      ),
      title: Text(sub.name),
      subtitle: Text(
        [
          sub.shared ? l.subscriptionShared : l.subscriptionPrivate,
          last == null
              ? l.subscriptionNeverSynced
              : '${l.subscriptionLastSync} ${formatMoment(context, last)}',
        ].join(' · '),
      ),
      trailing: manages
          ? syncing
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  )
                : IconButton(
                    icon: const Icon(Icons.sync),
                    tooltip: l.subscriptionSyncNamed(sub.name),
                    onPressed: onSync,
                  )
          : null,
      onTap: manages ? onOpen : null,
    );
  }
}

/// A subscription to file, or one's own to change or delete. Pops with what
/// the page then says.
class SubscriptionSheet extends ConsumerStatefulWidget {
  const SubscriptionSheet({super.key, this.subscription});

  /// `null` for a new one.
  final CalendarSubscription? subscription;

  @override
  ConsumerState<SubscriptionSheet> createState() => _SubscriptionSheetState();
}

class _SubscriptionSheetState extends ConsumerState<SubscriptionSheet> {
  late final _url = TextEditingController();
  late final _name = TextEditingController(text: widget.subscription?.name);
  late String _color = widget.subscription?.color ?? ownCalendarColorDefault;
  late bool _shared = widget.subscription?.shared ?? false;
  late List<int> _assignees = [...?widget.subscription?.assignees];

  /// Stays the same while the same new subscription is sent again.
  final _key = UniqueKey().toString();

  bool _busy = false;
  SubscriptionProblem? _problem;
  bool _nameMissing = false;
  bool _urlMissing = false;

  @override
  void dispose() {
    _url.dispose();
    _name.dispose();
    super.dispose();
  }

  SubscriptionDraft get _draft => SubscriptionDraft(
    name: _name.text,
    url: _url.text,
    color: _color,
    shared: _shared,
    assignees: _assignees,
  );

  Future<void> _people(Map<int, String> members) async {
    final chosen = await showDialog<List<int>>(
      context: context,
      builder: (_) => AssigneesDialog(
        members: members,
        chosen: _assignees,
        hint: context.l10n.calAssigneesHint,
      ),
    );
    if (chosen != null && mounted) setState(() => _assignees = chosen);
  }

  Future<void> _save() async {
    final sub = widget.subscription;
    final missingName = _name.text.trim().isEmpty;
    final missingUrl = sub == null && _url.text.trim().isEmpty;
    setState(() {
      _nameMissing = missingName;
      _urlMissing = missingUrl;
    });
    if (missingName || missingUrl) return;
    final writer = ref.read(subscriptionWriterProvider);
    if (writer == null || _busy) return;
    final l = context.l10n;
    setState(() {
      _busy = true;
      _problem = null;
    });
    String? said;
    SubscriptionProblem? problem;
    if (sub == null) {
      final filed = await writer.create(_draft, key: _key);
      problem = filed.problem;
      final fetch = filed.fetchProblem;
      said = fetch == null
          ? l.subscriptionAdded
          : '${l.subscriptionSyncError}: ${subscriptionProblemText(l, fetch)}';
    } else {
      problem = await writer.change(sub, _draft);
      said = l.subscriptionUpdated;
    }
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop(said);
      return;
    }
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  Future<void> _delete(CalendarSubscription sub) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.subscriptionDeleteTitle,
      detail: l.subscriptionDeleteDetail,
      confirm: l.delete,
      destructive: true,
    );
    final writer = ref.read(subscriptionWriterProvider);
    if (!sure || !mounted || writer == null) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final problem = await writer.delete(sub);
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop(l.subscriptionDeleted);
      return;
    }
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sub = widget.subscription;
    final problem = _problem;
    final urlProblem =
        problem != null &&
        const {
          SubscriptionFailure.urlInvalid,
          SubscriptionFailure.urlScheme,
          SubscriptionFailure.privateAddress,
          SubscriptionFailure.httpStatus,
          SubscriptionFailure.tooLarge,
          SubscriptionFailure.tooMany,
        }.contains(problem.kind);
    final nameProblem = problem?.kind == SubscriptionFailure.nameInvalid;
    final members = {
      for (final member
          in ref.watch(membersProvider).value ?? const <MemberRow>[])
        member.id: member.displayName,
    };
    final url = sub?.url;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              sub == null ? l.subscriptionAdd : l.subscriptionEdit,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            if (sub == null)
              TextField(
                key: const Key('subscription url'),
                controller: _url,
                enabled: !_busy,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: l.subscriptionUrl,
                  hintText: 'https://...',
                  errorText: _urlMissing
                      ? l.subscriptionUrlInvalid
                      : urlProblem
                      ? subscriptionProblemText(l, problem)
                      : null,
                  errorMaxLines: 4,
                ),
              )
            else if (url != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.subscriptionUrl),
                subtitle: SelectableText(url),
              ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('subscription name'),
              controller: _name,
              enabled: !_busy,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(subscriptionNameMax),
              ],
              decoration: InputDecoration(
                labelText: l.subscriptionName,
                errorText: _nameMissing || nameProblem
                    ? l.subscriptionNameInvalid
                    : null,
              ),
            ),
            const SizedBox(height: 16),
            Text(l.subscriptionColor, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            ColorDots(
              tones: ownColors,
              chosen: _color,
              label: l.subscriptionColor,
              onChosen: _busy ? null : (tone) => setState(() => _color = tone),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.people_outline),
              title: Text(l.remAssignees),
              subtitle: Text(
                _assignees.isEmpty
                    ? l.remAssigneesNone
                    : [for (final id in _assignees) members[id] ?? '?']
                          .join(', '),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: _busy || members.isEmpty ? null : () => _people(members),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.subscriptionSharedSwitch),
              value: _shared,
              onChanged: _busy ? null : (on) => setState(() => _shared = on),
            ),
            if (problem != null && !urlProblem && !nameProblem) ...[
              const SizedBox(height: 8),
              Text(
                subscriptionProblemText(l, problem),
                style: TextStyle(color: scheme.error),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                if (sub != null)
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    onPressed: _busy ? null : () => _delete(sub),
                    child: Text(l.delete),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: _busy ? null : _save,
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(sub == null ? l.subscriptionSubmit : l.save),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NotLoaded extends StatelessWidget {
  const _NotLoaded({required this.offline, required this.onRetry});

  final bool offline;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              offline ? Icons.cloud_off_outlined : Icons.error_outline,
              size: 40,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              offline ? l.subscriptionsOffline : l.subscriptionsNotLoaded,
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: onRetry, child: Text(l.retry)),
          ],
        ),
      ),
    );
  }
}
