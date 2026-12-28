import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/calendar/calendar_exports.dart';
import '../../core/calendar/own_calendars.dart';
import '../../core/feeds/feed_links.dart';
import '../../core/widgets/common.dart';
import '../admin/account_action.dart';
import '../more/feed_links_screen.dart'
    show feedCopierProvider, feedSubscriberProvider;

/// The export feeds of the household's own calendars, as the web app
/// offers them in "Kalender verwalten": an admin switches them on and off
/// with the administration.
class CalendarExportsScreen extends ConsumerStatefulWidget {
  const CalendarExportsScreen({super.key});

  @override
  ConsumerState<CalendarExportsScreen> createState() =>
      _CalendarExportsScreenState();
}

class _CalendarExportsScreenState extends ConsumerState<CalendarExportsScreen> {
  List<CalendarExport>? _exports;

  /// Why the page could not load; `null` while it loads or once it did.
  String? _failed;

  /// The calendars that wait for the server.
  final _busy = <int>{};

  CalendarExports get _service => ref.read(calendarExportsProvider);

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  String _errorText(AccountException e) => adminErrorText(
    context.l10n,
    e,
    ref.read(adminUnlockProvider).stage,
    signedOut: context.l10n.calendarExportsNeedsAdmin,
  );

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final exports = await withAdministration(
        ref,
        context.l10n,
        _service.read,
      );
      if (!mounted) return;
      // A member's sign-in reads the calendars too, only never their
      // exports (measured): the page says why instead of showing them off.
      if (!ref.read(adminUnlockProvider).admin) {
        throw const CalendarExportAdminOnly();
      }
      setState(() => _exports = exports);
    } on CalendarExportAdminOnly {
      if (!mounted) return;
      setState(() => _failed = context.l10n.calendarExportsAdminOnly);
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// Sends [action] for [calendar] and puts the address it answers in
  /// place.
  Future<void> _send(
    OwnCalendar calendar,
    Future<String?> Function() action, {
    String? done,
  }) async {
    final l = context.l10n;
    setState(() => _busy.add(calendar.id));
    try {
      final url = await withAdministration(ref, l, action);
      if (!mounted) return;
      setState(() {
        _exports = [
          for (final export in _exports ?? const <CalendarExport>[])
            export.calendar.id == calendar.id
                ? CalendarExport(export.calendar, url: url)
                : export,
        ];
      });
      if (done != null) _say(done);
    } on CalendarExportGone {
      if (!mounted) return;
      _say(l.ownCalendarGone);
      unawaited(_load());
    } on CalendarExportAdminOnly {
      if (mounted) _say(l.calendarExportsAdminOnly);
    } on AccountException catch (e) {
      if (mounted) _say(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy.remove(calendar.id));
    }
  }

  Future<void> _enable(OwnCalendar calendar) =>
      _send(calendar, () => _service.renew(calendar));

  Future<void> _disable(OwnCalendar calendar) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.feedDisableConfirm,
      detail: l.feedDisableConfirmDetail,
      confirm: l.feedDisable,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _send(calendar, () async {
      await _service.disable(calendar);
      return null;
    });
  }

  Future<void> _renew(OwnCalendar calendar) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.feedRegenerateConfirm,
      detail: l.feedRegenerateConfirmDetail,
      confirm: l.feedRegenerate,
    );
    if (!sure || !mounted) return;
    await _send(
      calendar,
      () => _service.renew(calendar),
      done: l.feedRegenerateDone,
    );
  }

  Future<void> _copy(String url) async {
    final l = context.l10n;
    await ref.read(feedCopierProvider)(url);
    if (mounted) _say(l.calendarExportCopied);
  }

  Future<void> _subscribe(String url) async {
    final l = context.l10n;
    final taken = await ref.read(feedSubscriberProvider)(feedSubscribeUri(url));
    if (!taken && mounted) _say(l.feedSubscribeNone);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(title: Text(l.calendarExportsTitle)),
      body: switch ((_exports, _failed)) {
        (_, final String failed) => AdminLoadFailed(
          text: failed,
          onRetry: _load,
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<CalendarExport> exports, _) => RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(l.calendarExportsHint, style: muted),
              ),
              for (final export in exports) _card(export, theme),
            ],
          ),
        ),
      },
    );
  }

  Widget _card(CalendarExport export, ThemeData theme) {
    final l = context.l10n;
    final calendar = export.calendar;
    final busy = _busy.contains(calendar.id);
    final url = export.url;
    return Card(
      key: ValueKey('export ${calendar.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              leading: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: parseHexColor(
                    calendar.color,
                    fallback: theme.colorScheme.primary,
                  ),
                ),
              ),
              title: Text(calendar.name, style: theme.textTheme.titleMedium),
            ),
            SwitchListTile(
              key: ValueKey('export switch ${calendar.id}'),
              title: Text(l.calendarExportEnable),
              value: export.on,
              onChanged: busy
                  ? null
                  : (on) => on ? _enable(calendar) : _disable(calendar),
            ),
            if (url != null) ...[
              ListTile(
                title: Text(l.feedUrlLabel),
                subtitle: Text(
                  feedShortUrl(url),
                  key: ValueKey('export url ${calendar.id}'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _copy(url),
                      icon: const Icon(Icons.copy_outlined),
                      label: Text(l.calendarExportCopy),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => _subscribe(url),
                      icon: const Icon(Icons.event_available_outlined),
                      label: Text(l.feedSubscribe),
                    ),
                    TextButton.icon(
                      onPressed: busy ? null : () => _renew(calendar),
                      icon: const Icon(Icons.autorenew),
                      label: Text(l.feedRegenerate),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
