import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/notifications/notification_channels.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';
import 'notification_channel_form_screen.dart';

/// The placeholders of a webhook template, as the hints name them.
final webhookPlaceholderList = webhookPlaceholders
    .map((p) => '{{$p}}')
    .join(', ');

/// The sentence of the app for a case the server names.
String notificationChannelText(
  AppLocalizations l,
  NotificationChannelFailure failure,
) => switch (failure) {
  NotificationChannelFailure.gone => l.notifChGone,
  NotificationChannelFailure.personal => l.notifChPersonalRefused,
  NotificationChannelFailure.privateNetwork => l.notifChPrivateNetwork,
  NotificationChannelFailure.refused => l.notifChRefused,
};

/// Why a delivery failed, in the app's words; the server's own sentence
/// never shows.
String channelErrorText(AppLocalizations l, ChannelError error) =>
    switch (error.problem) {
      ChannelProblem.authRejected => l.notifChErrAuth,
      ChannelProblem.notFound => l.notifChErrNotFound,
      ChannelProblem.httpStatus => l.notifChErrStatus(error.detail ?? '?'),
      ChannelProblem.unreachable => l.notifChErrUnreachable(
        error.detail ?? '?',
      ),
      ChannelProblem.noSmtp => l.notifChNoSmtp,
      ChannelProblem.timeout => l.notifChErrTimeout,
      ChannelProblem.tooLarge => l.notifChErrTooLarge,
      ChannelProblem.unknown => l.notifChErrUnknown,
    };

String channelServiceLabel(ChannelService service) => switch (service) {
  ChannelService.gotify => 'Gotify',
  ChannelService.ntfy => 'ntfy',
  ChannelService.webhook => 'Webhook',
  ChannelService.email => 'E-Mail',
};

/// The page "Haushaltskanäle": where the server sends reminders besides
/// the devices.
class NotificationChannelsScreen extends ConsumerStatefulWidget {
  const NotificationChannelsScreen({super.key});

  @override
  ConsumerState<NotificationChannelsScreen> createState() =>
      _NotificationChannelsScreenState();
}

class _NotificationChannelsScreenState
    extends ConsumerState<NotificationChannelsScreen> {
  List<NotificationChannel>? _channels;
  String? _failed;
  bool _busy = false;

  NotificationChannels get _service => ref.read(notificationChannelsProvider);

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  String _errorText(Object e) => switch (e) {
    NotificationChannelException() => notificationChannelText(
      context.l10n,
      e.failure,
    ),
    AccountException() => adminErrorText(
      context.l10n,
      e,
      ref.read(adminUnlockProvider).stage,
      signedOut: context.l10n.notifChNeedsAdmin,
    ),
    _ => '$e',
  };

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final channels = await withAdministration(
        ref,
        context.l10n,
        _service.channels,
      );
      if (mounted) setState(() => _channels = channels);
    } on NotificationChannelException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Runs [action] with the administration, one at a time, says what it
  /// answers or why it did not happen and reads the page anew where the
  /// server was reached.
  Future<void> _act(Future<String> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    var reached = true;
    try {
      final said = await withAdministration(ref, context.l10n, action);
      if (mounted) _say(said);
    } on NotificationChannelException catch (e) {
      if (mounted) _say(_errorText(e));
    } on AccountException catch (e) {
      reached = e.failure != AccountFailure.offline;
      if (mounted) _say(_errorText(e));
    }
    if (mounted) setState(() => _busy = false);
    if (reached && mounted) await _load();
  }

  Future<void> _test(NotificationChannel channel) async {
    if (_busy) return;
    final l = context.l10n;
    setState(() => _busy = true);
    var reached = true;
    var failed = false;
    try {
      await withAdministration(ref, l, () => _service.test(channel));
      if (mounted) _say(l.notifChTestSent);
    } on ChannelTestFailed {
      failed = true;
    } on NotificationChannelException catch (e) {
      if (mounted) _say(_errorText(e));
    } on AccountException catch (e) {
      reached = e.failure != AccountFailure.offline;
      if (mounted) _say(_errorText(e));
    }
    if (mounted) setState(() => _busy = false);
    if (!reached || !mounted) return;
    await _load();
    if (!failed || !mounted) return;
    // The reason is the one the server kept at the channel.
    final now = _channels?.where((c) => c.id == channel.id).firstOrNull;
    _say(
      l.notifChTestFailed(
        channelErrorText(
          l,
          now?.failure ?? const ChannelError(ChannelProblem.unknown),
        ),
      ),
    );
  }

  Future<void> _toggle(NotificationChannel channel) {
    final l = context.l10n;
    return _act(() async {
      await _service.setEnabled(channel, enabled: !channel.enabled);
      return l.notifChSaved;
    });
  }

  Future<void> _remove(NotificationChannel channel) async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.notifChDeleteTitle,
      detail: l.notifChDeleteDetail,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _act(() async {
      await _service.remove(channel);
      return l.notifChDeleted;
    });
  }

  Future<void> _open({NotificationChannel? channel}) async {
    if (_busy) return;
    final said = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => NotificationChannelFormScreen(channel: channel),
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
    final channels = _channels;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.notifChTitle),
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      floatingActionButton: channels == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _open,
              icon: const Icon(Icons.add),
              label: Text(l.notifChAdd),
            ),
      body: switch ((channels, _failed)) {
        (_, final String failed) => AdminLoadFailed(
          text: failed,
          onRetry: _load,
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<NotificationChannel> channels, _) => AbsorbPointer(
          absorbing: _busy,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  l.notifChIntro,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (channels.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l.notifChEmpty),
                ),
              for (final channel in channels)
                _ChannelCard(
                  channel: channel,
                  onTest: () => _test(channel),
                  onEdit: () => _open(channel: channel),
                  onToggle: () => _toggle(channel),
                  onRemove: () => _remove(channel),
                ),
            ],
          ),
        ),
      },
    );
  }
}

class _ChannelCard extends StatelessWidget {
  const _ChannelCard({
    required this.channel,
    required this.onTest,
    required this.onEdit,
    required this.onToggle,
    required this.onRemove,
  });

  final NotificationChannel channel;
  final VoidCallback onTest;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final failure = channel.failure;
    final tested = channel.lastTestAt;
    final success = channel.lastSuccessAt;
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: Icon(
              switch (channel.service) {
                ChannelService.email => Icons.mail_outline,
                ChannelService.webhook => Icons.webhook_outlined,
                _ => Icons.notifications_outlined,
              },
              color: failure != null
                  ? scheme.error
                  : channel.enabled
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            ),
            title: Text(channel.name),
            subtitle: Text(
              [
                [
                  channel.enabled ? l.notifChActive : l.notifChInactive,
                  channelServiceLabel(channel.service),
                  if (channel.personal) l.notifChPersonal,
                ].join(' · '),
                channel.target,
                if (failure == null)
                  success != null
                      ? l.notifChTestedOk(formatMoment(context, success))
                      : l.notifChNeverTested,
              ].join('\n'),
            ),
            isThreeLine: true,
          ),
          if (failure != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                l.notifChTestedFailed(
                  tested == null ? '?' : formatMoment(context, tested),
                  channelErrorText(l, failure),
                ),
                style: TextStyle(color: scheme.error),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: onTest,
                  icon: const Icon(Icons.send_outlined),
                  label: Text(l.notifChTest),
                ),
                if (!channel.personal) ...[
                  TextButton(
                    onPressed: onEdit,
                    child: Text(l.notifChEditTitle),
                  ),
                  TextButton(
                    onPressed: onToggle,
                    child: Text(
                      channel.enabled
                          ? l.recipeProvDisable
                          : l.recipeProvEnable,
                    ),
                  ),
                ],
                TextButton(
                  onPressed: onRemove,
                  style: TextButton.styleFrom(foregroundColor: scheme.error),
                  child: Text(l.delete),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
