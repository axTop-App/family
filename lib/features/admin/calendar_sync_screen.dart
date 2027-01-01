import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/calendar/caldav_accounts.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';
import 'assignees_dialog.dart';
import 'caldav_account_form_screen.dart';

/// What the page says where the household's CalDAV server or the foreign
/// one did not do what was asked.
String caldavErrorText(AppLocalizations l, CaldavException e) =>
    switch (e.failure) {
      CaldavFailure.duplicate => l.caldavDuplicate,
      CaldavFailure.passwordRequired => l.caldavPasswordRequired,
      CaldavFailure.accountChanged => l.caldavAccountChanged,
      CaldavFailure.noCalendars => l.caldavNoCalendars,
      CaldavFailure.gone => l.caldavGone,
      CaldavFailure.calendarGone => l.caldavCalendarGone,
      CaldavFailure.listGone => l.listGone,
      CaldavFailure.assigneeUnknown => l.remAssigneeUnknown,
      CaldavFailure.assigneeNotTasks => l.remAssigneeNotTasks,
      CaldavFailure.changed => l.calBackfillChanged,
      CaldavFailure.urlInvalid => l.appleUrlInvalid,
      CaldavFailure.notConnected => l.appleNotConnected,
      CaldavFailure.reauth => l.googleReauth,
      CaldavFailure.overrides => l.outlookOverrides,
      CaldavFailure.remote => switch (e.detail) {
        final detail? => l.caldavFailedDetail(detail),
        null => l.caldavFailed,
      },
    };

/// Why the last run of an account had errors.
String caldavRunText(AppLocalizations l, CaldavRunFailure failure) =>
    switch (failure.reason) {
      'remote_auth_failed' => l.caldavRemoteAuth,
      'remote_http_status' when failure.status != null => l.caldavRemoteStatus(
        '${failure.status}',
      ),
      'remote_unreachable' => l.caldavRemoteUnreachable,
      'remote_redirect_refused' => l.caldavRemoteRedirect,
      'remote_failed' || 'remote_http_status' => l.caldavRemoteFailed,
      'caldav_sync_calendar_unreadable' => l.caldavCalendarUnreadable,
      'caldav_sync_nothing_listed' => l.caldavNothingListed,
      _ => l.caldavRunFailed,
    };

/// An account with its calendars, or why they did not load.
class _Entry {
  const _Entry(this.account, {this.calendars, this.failed});

  final CaldavAccount account;
  final List<CaldavCalendar>? calendars;
  final String? failed;
}

/// The page "Kalender-Synchronisation": the household's CalDAV accounts
/// with their calendars; an admin connects and disconnects them, picks the
/// calendars and lets the server sync, all with the administration.
class CalendarSyncScreen extends ConsumerStatefulWidget {
  const CalendarSyncScreen({super.key});

  @override
  ConsumerState<CalendarSyncScreen> createState() => _CalendarSyncScreenState();
}

class _CalendarSyncScreenState extends ConsumerState<CalendarSyncScreen>
    with WidgetsBindingObserver {
  List<_Entry>? _entries;

  /// The members of the household; `null` where they did not load.
  Map<int, String>? _members;

  /// Where the Apple calendar stands, or why that did not load.
  AppleStatus? _apple;
  String? _appleFailed;

  /// Where the Google calendar stands and its calendars, or why either did
  /// not load.
  GoogleStatus? _google;
  String? _googleFailed;
  List<GoogleCalendar>? _googleCalendars;
  String? _googleCalendarsFailed;

  /// The Outlook accounts and the calendars of each, or why they did not
  /// load.
  OutlookStatus? _outlook;
  String? _outlookFailed;
  Map<int, List<OutlookCalendar>> _outlookCalendars = const {};
  Map<int, String> _outlookCalendarsFailed = const {};

  /// Counts refused choices of an Outlook account, so its fields show what
  /// the server keeps again.
  int _outlookChoices = 0;

  /// Whether the web app was opened to sign in with Google; coming back to
  /// the app then reads the page anew.
  bool _away = false;

  /// Why the page could not load; `null` while it loads or once it did.
  String? _failed;
  bool _busy = false;

  CaldavAccounts get _service => ref.read(caldavAccountsProvider);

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
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_away || _busy) return;
    _away = false;
    unawaited(_load());
  }

  String _errorText(Object e) => switch (e) {
    CaldavException() => caldavErrorText(context.l10n, e),
    AccountException() => adminErrorText(
      context.l10n,
      e,
      ref.read(adminUnlockProvider).stage,
      signedOut: context.l10n.calSyncNeedsAdmin,
    ),
    _ => '$e',
  };

  /// Reads the accounts, then the calendars of each; what is shown stays
  /// until the new state is there.
  Future<void> _load() async {
    setState(() => _failed = null);
    final l = context.l10n;
    try {
      final accounts = await withAdministration(ref, l, _service.accounts);
      AppleStatus? apple;
      String? appleFailed;
      try {
        apple = await _service.appleStatus();
      } on CaldavException catch (e) {
        if (!mounted) return;
        appleFailed = _errorText(e);
      } on AccountException catch (e) {
        if (!mounted) return;
        appleFailed = _errorText(e);
      }
      GoogleStatus? google;
      String? googleFailed;
      try {
        google = await _service.googleStatus();
      } on CaldavException catch (e) {
        if (!mounted) return;
        googleFailed = _errorText(e);
      } on AccountException catch (e) {
        if (!mounted) return;
        googleFailed = _errorText(e);
      }
      final googleUsable = google?.usable ?? false;
      OutlookStatus? outlook;
      String? outlookFailed;
      try {
        outlook = await _service.outlookStatus();
      } on CaldavException catch (e) {
        if (!mounted) return;
        outlookFailed = _errorText(e);
      } on AccountException catch (e) {
        if (!mounted) return;
        outlookFailed = _errorText(e);
      }
      final outlookAccounts = outlook?.accounts ?? const <OutlookAccount>[];
      Map<int, String>? members;
      if (accounts.isNotEmpty || googleUsable || outlookAccounts.isNotEmpty) {
        try {
          members = {
            for (final member in await _service.householdMembers())
              member.id: member.name,
          };
        } on AccountException {
          // The calendars still show; their people read "?".
        } on CaldavException {
          // As above.
        }
      }
      final entries = <_Entry>[];
      for (final account in accounts) {
        try {
          entries.add(
            _Entry(account, calendars: await _service.calendars(account)),
          );
        } on CaldavException catch (e) {
          if (!mounted) return;
          entries.add(_Entry(account, failed: _errorText(e)));
        } on AccountException catch (e) {
          if (!mounted) return;
          entries.add(_Entry(account, failed: _errorText(e)));
        }
      }
      List<GoogleCalendar>? googleCalendars;
      String? googleCalendarsFailed;
      if (googleUsable) {
        try {
          googleCalendars = await _service.googleCalendars();
        } on CaldavException catch (e) {
          if (!mounted) return;
          if (e.failure == CaldavFailure.reauth) {
            // Google said so only now; the status has caught up meanwhile.
            google = await _service.googleStatus().catchError((_) => google!);
          } else {
            googleCalendarsFailed = _errorText(e);
          }
        } on AccountException catch (e) {
          if (!mounted) return;
          googleCalendarsFailed = _errorText(e);
        }
      }
      // What the server last read from Microsoft; Microsoft is not asked.
      final outlookCalendars = <int, List<OutlookCalendar>>{};
      final outlookCalendarsFailed = <int, String>{};
      for (final account in outlookAccounts) {
        try {
          outlookCalendars[account.id] = await _service.outlookCalendars(
            account,
          );
        } on CaldavException catch (e) {
          if (!mounted) return;
          outlookCalendarsFailed[account.id] = _errorText(e);
        } on AccountException catch (e) {
          if (!mounted) return;
          outlookCalendarsFailed[account.id] = _errorText(e);
        }
      }
      if (mounted) {
        setState(() {
          _outlook = outlook;
          _outlookFailed = outlookFailed;
          _outlookCalendars = outlookCalendars;
          _outlookCalendarsFailed = outlookCalendarsFailed;
          _entries = entries;
          _members = members;
          _apple = apple;
          _appleFailed = appleFailed;
          _google = google;
          _googleFailed = googleFailed;
          _googleCalendars = googleCalendars;
          _googleCalendarsFailed = googleCalendarsFailed;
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
  /// answers or why it did not happen. Where it happened, or the account is
  /// gone meanwhile, the page is read anew; otherwise it stays as it was.
  /// With [always] the page is read anew also where the server refused:
  /// a failed sync of the Apple calendar changes what it says about it.
  Future<void> _act(
    Future<String> Function() action, {
    bool always = false,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    var changed = true;
    try {
      final said = await withAdministration(ref, context.l10n, action);
      if (mounted) _say(said);
    } on CaldavException catch (e) {
      changed =
          always ||
          e.failure == CaldavFailure.gone ||
          e.failure == CaldavFailure.calendarGone ||
          e.failure == CaldavFailure.notConnected ||
          e.failure == CaldavFailure.reauth ||
          e.failure == CaldavFailure.overrides;
      if (mounted) _say(_errorText(e));
    } on AccountException catch (e) {
      changed = false;
      if (mounted) _say(_errorText(e));
    }
    if (changed && mounted) await _load();
    if (mounted) setState(() => _busy = false);
  }

  /// Asks whether the events something brought in go too; keeping them is
  /// the answer of every way out but "Löschen".
  Future<bool> _deleteEvents(String question, String detail) async {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(question),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l.caldavKeep),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l.delete),
          ),
        ],
      ),
    );
    return answer ?? false;
  }

  Future<void> _toggle(
    CaldavAccount account,
    CaldavCalendar calendar,
    bool enabled,
  ) async {
    if (_busy) return;
    final l = context.l10n;
    // Asked after unticking, as the web app does: what is in question is
    // only what happens to the events already brought in.
    var delete = false;
    if (!enabled && calendar.eventCount > 0) {
      delete = await _deleteEvents(
        l.caldavCleanupQuestion(calendar.eventCount),
        l.caldavCleanupDetail,
      );
      if (!mounted) return;
    }
    await _act(() async {
      final removed = await _service.select(
        account,
        calendar,
        enabled: enabled,
        deleteEvents: delete,
      );
      if (removed > 0) return l.caldavEventsRemoved(removed);
      return enabled ? l.caldavCalendarOn : l.caldavCalendarOff;
    });
  }

  Future<void> _assignees(CaldavCalendar calendar) => _choosePeople(
    calendar.assignees,
    (chosen) => _service.setCalendarAssignees(calendar, chosen),
  );

  Future<void> _googleAssignees(GoogleCalendar calendar) => _choosePeople(
    calendar.assignees,
    (chosen) => _service.setDefaultAssignees('google', calendar.id, chosen),
  );

  /// Lets the admin choose the people new events of a calendar get, now
  /// [assignees], and [save]s them where they changed.
  Future<void> _choosePeople(
    List<int> assignees,
    Future<void> Function(List<int> chosen) save,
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
        chosen: assignees,
        hint: context.l10n.calAssigneesHint,
      ),
    );
    if (chosen == null || !mounted) return;
    if (sameAssignees(assignees, chosen)) return;
    final l = context.l10n;
    await _act(() async {
      await save(chosen);
      return l.remMapUpdated;
    });
  }

  /// Opens the page of the web app where the Google calendar is connected;
  /// the sign-in at Google needs the browser's session.
  Future<void> _openWeb() async {
    final server = ref.read(authProvider).value?.server;
    if (server == null) return;
    _away = true;
    await ref.read(webOpenerProvider)(
      Uri.parse('$server/settings/modules/calendar-sync'),
    );
  }

  Future<void> _syncGoogle() {
    final l = context.l10n;
    return _act(() async {
      await _service.syncGoogle();
      return l.googleSynced;
    }, always: true);
  }

  Future<void> _toggleGoogle(GoogleCalendar calendar, bool on) async {
    if (_busy) return;
    final l = context.l10n;
    final before = _googleCalendars;
    // Shown ticked at once; the server keeps the tick even where Google
    // refuses the sync after it, so the page is read anew either way.
    setState(
      () => _googleCalendars = [
        for (final each in before ?? const <GoogleCalendar>[])
          each.id == calendar.id ? each.copyWith(enabled: on) : each,
      ],
    );
    setState(() => _busy = true);
    try {
      await withAdministration(
        ref,
        l,
        () => _service.selectGoogleCalendar(calendar, enabled: on),
      );
      if (mounted) _say(on ? l.googleCalendarOn : l.googleCalendarOff);
    } on CaldavException catch (e) {
      if (mounted) {
        _say(
          e.failure == CaldavFailure.remote ||
                  e.failure == CaldavFailure.notConnected
              ? l.googleTickKept(_errorText(e))
              : _errorText(e),
        );
      }
    } on AccountException catch (e) {
      if (mounted) {
        setState(() => _googleCalendars = before);
        _say(_errorText(e));
        setState(() => _busy = false);
      }
      return;
    }
    if (mounted) await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _googleReadonly(bool readonly) async {
    final done = await _quietly(() async {
      await _service.setGoogleReadonly(readonly);
      return true;
    });
    if (done == true && mounted) await _load();
  }

  Future<void> _disconnectGoogle(GoogleStatus status) async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.googleDisconnectTitle,
      detail: l.googleDisconnectDetail,
      confirm: l.appleDisconnect,
      destructive: true,
    );
    if (!sure || !mounted) return;
    var delete = false;
    if (status.mirroredEvents > 0) {
      delete = await _deleteEvents(
        l.caldavAccountCleanupQuestion(status.mirroredEvents),
        l.caldavAccountCleanupDetail,
      );
      if (!mounted) return;
    }
    await _act(() async {
      await _service.disconnectGoogle(deleteEvents: delete);
      return l.googleDisconnected;
    });
  }

  Future<void> _removeGoogleEvents(GoogleStatus status) async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.appleOrphanQuestion(status.mirroredEvents),
      detail: l.appleOrphanDetail,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _act(() async {
      final removed = await _service.removeGoogleEvents();
      return l.caldavEventsRemoved(removed);
    });
  }

  Future<void> _syncOutlook() {
    final l = context.l10n;
    return _act(() async {
      await _service.syncOutlook();
      return l.outlookSynced;
    }, always: true);
  }

  /// Asks Microsoft for the calendars of [account]; a refusal is kept as
  /// the account's last error, so the page is read anew either way.
  Future<void> _refreshOutlook(OutlookAccount account) {
    final l = context.l10n;
    return _act(() async {
      await _service.outlookCalendars(account, refresh: true);
      return l.caldavRefreshed;
    }, always: true);
  }

  Future<void> _toggleOutlook(
    OutlookAccount account,
    OutlookCalendar calendar,
    bool on,
  ) {
    final l = context.l10n;
    return _act(() async {
      await _service.selectOutlookCalendar(account, calendar, enabled: on);
      return on ? l.caldavCalendarOn : l.caldavCalendarOff;
    });
  }

  /// Saves a choice of an Outlook account; where it is refused, the
  /// fields show again what the server keeps.
  Future<void> _outlookChoice(Future<void> Function() save) async {
    final l = context.l10n;
    await _act(() async {
      await save();
      return l.outlookSaved;
    });
    if (mounted) setState(() => _outlookChoices++);
  }

  Future<void> _disconnectOutlook(OutlookAccount account) async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.caldavDisconnectTitle(account.name),
      detail: l.outlookDisconnectDetail,
      confirm: l.appleDisconnect,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _act(() async {
      await _service.disconnectOutlook(account);
      return l.outlookDisconnected;
    });
  }

  /// Runs [action] with the administration, one at a time; says why it did
  /// not happen and answers `null` then. The page stays as it is.
  Future<T?> _quietly<T>(Future<T> Function() action) async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      return await withAdministration(ref, context.l10n, action);
    } on CaldavException catch (e) {
      if (mounted) _say(_errorText(e));
    } on AccountException catch (e) {
      if (mounted) _say(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return null;
  }

  /// Fills in the default people on events already brought in, after
  /// counting them and asking, a page of moved events at a time.
  Future<void> _backfill() async {
    final l = context.l10n;
    var page = await _quietly(_service.backfillPreview);
    if (page == null || !mounted) return;
    if (page.empty) {
      _say(l.calBackfillNone);
      return;
    }
    if (page.moved.isEmpty) {
      final sure = await confirmAction(
        context,
        title: l.calBackfillQuestion(page.count),
        detail: l.calBackfillDetail,
        confirm: l.calBackfillConfirm,
      );
      if (sure && mounted) await _fillIn(page, const []);
      return;
    }
    while (true) {
      final shown = page!;
      final choice = await showDialog<_MovedChoice>(
        context: context,
        builder: (_) => _MovedDialog(page: shown),
      );
      if (choice == null || !mounted) return;
      if (choice.apply && !await _fillIn(shown, choice.moves)) return;
      final next = shown.next;
      if (next == null || !mounted) return;
      page = await _quietly(() => _service.backfillPreview(after: next));
      if (page == null || page.moved.isEmpty || !mounted) return;
    }
  }

  Future<bool> _fillIn(BackfillPage page, List<MovedEvent> moves) async {
    final l = context.l10n;
    final assigned = await _quietly(() => _service.backfill(page, moves));
    if (assigned == null || !mounted) return false;
    _say(l.calBackfillDone(assigned));
    return true;
  }

  Future<void> _syncNow(CaldavAccount account) {
    final l = context.l10n;
    return _act(() async {
      final failed = (await _service.syncNow())[account.id];
      return failed == null ? l.caldavSynced : caldavRunText(l, failed);
    });
  }

  Future<void> _refresh(CaldavAccount account) {
    final l = context.l10n;
    return _act(() async {
      await _service.calendars(account, refresh: true);
      return l.caldavRefreshed;
    });
  }

  Future<void> _disconnect(CaldavAccount account) async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.caldavDisconnectTitle(account.name),
      detail: l.caldavDisconnectDetail,
      confirm: l.caldavDisconnect,
      destructive: true,
    );
    if (!sure || !mounted) return;
    var delete = false;
    if (account.eventCount > 0) {
      delete = await _deleteEvents(
        l.caldavAccountCleanupQuestion(account.eventCount),
        l.caldavAccountCleanupDetail,
      );
      if (!mounted) return;
    }
    await _act(() async {
      final removed = await _service.disconnect(account, deleteEvents: delete);
      return removed > 0 ? l.caldavEventsRemoved(removed) : l.caldavRemoved;
    });
  }

  Future<void> _connectApple() async {
    final said = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const CaldavAccountFormScreen(apple: true),
      ),
    );
    if (!mounted) return;
    if (said != null) _say(said);
    await _load();
  }

  Future<void> _syncApple() {
    final l = context.l10n;
    return _act(() async {
      await _service.syncApple();
      return l.appleSynced;
    }, always: true);
  }

  Future<void> _disconnectApple(AppleStatus status) async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.appleDisconnectTitle,
      detail: l.appleDisconnectDetail,
      confirm: l.appleDisconnect,
      destructive: true,
    );
    if (!sure || !mounted) return;
    var delete = false;
    if (status.mirroredEvents > 0) {
      delete = await _deleteEvents(
        l.caldavAccountCleanupQuestion(status.mirroredEvents),
        l.caldavAccountCleanupDetail,
      );
      if (!mounted) return;
    }
    await _act(() async {
      await _service.disconnectApple(deleteEvents: delete);
      return l.appleDisconnected;
    });
  }

  Future<void> _removeAppleEvents(AppleStatus status) async {
    if (_busy) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.appleOrphanQuestion(status.mirroredEvents),
      detail: l.appleOrphanDetail,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _act(() async {
      final removed = await _service.removeAppleEvents();
      return l.caldavEventsRemoved(removed);
    });
  }

  Future<void> _add() => _form(const CaldavAccountFormScreen());

  Future<void> _edit(CaldavAccount account) =>
      _form(CaldavAccountFormScreen(account: account));

  Future<void> _form(CaldavAccountFormScreen form) async {
    final said = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => form));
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
        title: Text(l.calSyncTitle),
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
              onPressed: _busy ? null : _add,
              icon: const Icon(Icons.add),
              label: Text(l.caldavAdd),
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
              // A refused sign-in says so at the top, not only on its card
              // far down the page.
              if (_google case GoogleStatus(
                connected: true,
                reauth: true,
                :final configured,
              ))
                _ReauthBanner(
                  provider: l.googleTitle,
                  configured: configured,
                  onOpenWeb: _openWeb,
                ),
              if (_outlook
                  case OutlookStatus(:final configured, :final accounts)
                  when accounts.any((account) => account.reauth))
                _ReauthBanner(
                  provider: l.outlookTitle,
                  configured: configured,
                  onOpenWeb: _openWeb,
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(l.caldavTitle, style: theme.textTheme.titleMedium),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  l.caldavHint,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (entries.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l.caldavEmpty),
                ),
              for (final entry in entries)
                _AccountCard(
                  entry: entry,
                  members: _members,
                  onAssignees: _assignees,
                  onToggle: (calendar, enabled) =>
                      _toggle(entry.account, calendar, enabled),
                  onSync: () => _syncNow(entry.account),
                  onRefresh: () => _refresh(entry.account),
                  onEdit: () => _edit(entry.account),
                  onDisconnect: () => _disconnect(entry.account),
                ),
              _AppleCard(
                status: _apple,
                failed: _appleFailed,
                onRetry: _load,
                onConnect: _connectApple,
                onSync: _syncApple,
                onDisconnect: _disconnectApple,
                onRemoveEvents: _removeAppleEvents,
              ),
              _GoogleCard(
                status: _google,
                failed: _googleFailed,
                calendars: _googleCalendars,
                calendarsFailed: _googleCalendarsFailed,
                members: _members,
                onRetry: _load,
                onOpenWeb: _openWeb,
                onSync: _syncGoogle,
                onToggle: _toggleGoogle,
                onAssignees: _googleAssignees,
                onReadonly: _googleReadonly,
                onDisconnect: _disconnectGoogle,
                onRemoveEvents: _removeGoogleEvents,
              ),
              _OutlookCard(
                status: _outlook,
                failed: _outlookFailed,
                calendars: _outlookCalendars,
                calendarsFailed: _outlookCalendarsFailed,
                members: _members,
                choices: _outlookChoices,
                onRetry: _load,
                onOpenWeb: _openWeb,
                onSync: _syncOutlook,
                onRefresh: _refreshOutlook,
                onToggle: _toggleOutlook,
                onAutoSync: (account, calendar) => _outlookChoice(
                  () => _service.setOutlookAutoSync(account, calendar),
                ),
                onOwner: (account, owner) => _outlookChoice(
                  () => _service.setOutlookOwner(account, owner),
                ),
                onDisconnect: _disconnectOutlook,
              ),
              _BackfillSection(onApply: _backfill),
            ],
          ),
        ),
      },
    );
  }
}

/// Google or Microsoft no longer takes the sign-in. Without the access of
/// the server at the provider the way there ends nowhere, so what is
/// missing stands in place of the button.
class _ReauthBanner extends StatelessWidget {
  const _ReauthBanner({
    required this.provider,
    required this.configured,
    required this.onOpenWeb,
  });

  final String provider;
  final bool configured;
  final VoidCallback onOpenWeb;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: ValueKey('reauth $provider'),
      color: scheme.errorContainer,
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.calReauthNotice(provider),
              style: TextStyle(color: scheme.onErrorContainer),
            ),
            if (configured)
              TextButton.icon(
                onPressed: onOpenWeb,
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onErrorContainer,
                  padding: EdgeInsets.zero,
                ),
                icon: const Icon(Icons.open_in_new),
                label: Text(l.googleReconnect),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  l.googleNotConfigured,
                  style: TextStyle(color: scheme.onErrorContainer),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One account: its state, its calendars with their ticks and what can be
/// done with it.
class _AccountCard extends StatelessWidget {
  const _AccountCard({
    required this.entry,
    required this.members,
    required this.onAssignees,
    required this.onToggle,
    required this.onSync,
    required this.onRefresh,
    required this.onEdit,
    required this.onDisconnect,
  });

  final _Entry entry;
  final Map<int, String>? members;
  final void Function(CaldavCalendar calendar) onAssignees;
  final void Function(CaldavCalendar calendar, bool enabled) onToggle;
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
    final calendars = entry.calendars;
    final last = account.lastSync;
    // Like the web app: an account that never synced, or whose calendars
    // did not load, is not connected.
    final connected = last != null && entry.failed == null;
    final active = calendars?.where((c) => c.enabled).length ?? 0;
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
              account.failure != null
                  ? Icons.sync_problem
                  : connected
                  ? Icons.cloud_done_outlined
                  : Icons.cloud_off_outlined,
              color: account.failure != null
                  ? scheme.error
                  : connected
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            ),
            title: Text(account.name),
            subtitle: Text(
              [
                account.failure != null
                    ? l.caldavLastFailed
                    : connected
                    ? l.caldavConnected
                    : l.caldavNotConnected,
                if (last != null)
                  l.caldavLastSync(formatMoment(context, last))
                else
                  l.caldavNeverSynced,
                if (account.url.isNotEmpty) account.url,
              ].join('\n'),
            ),
            isThreeLine: true,
          ),
          if (account.failure case final failure?)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                caldavRunText(l, failure),
                style: TextStyle(color: scheme.error),
              ),
            ),
          if (entry.failed case final failed?)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(failed, style: TextStyle(color: scheme.error)),
            ),
          if (calendars != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(
                l.caldavEnabledOfTotal(active, calendars.length),
                style: theme.textTheme.titleSmall,
              ),
            ),
            if (active == 0 && calendars.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(l.caldavNoneEnabled, style: hint),
              ),
            for (final calendar in calendars) ...[
              CheckboxListTile(
                value: calendar.enabled,
                onChanged: (on) => onToggle(calendar, on ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                secondary: Icon(
                  Icons.circle,
                  size: 16,
                  color: parseHexColor(
                    calendar.color ?? '',
                    fallback: scheme.primary,
                  ),
                ),
                title: Text(calendar.name),
                subtitle: calendar.writable
                    ? null
                    : Text(
                        calendar.waitingUploads > 0
                            ? l.caldavReadOnlyWaiting(calendar.waitingUploads)
                            : l.caldavReadOnly,
                      ),
              ),
              ListTile(
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  56,
                  0,
                  16,
                  0,
                ),
                leading: const Icon(Icons.people_outline),
                title: Text(l.remAssignees),
                subtitle: Text(
                  calendar.assignees.isEmpty
                      ? l.remAssigneesNone
                      : [
                          for (final id in calendar.assignees)
                            members?[id] ?? '?',
                        ].join(', '),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onAssignees(calendar),
              ),
            ],
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: onSync,
                  icon: const Icon(Icons.sync),
                  label: Text(l.caldavSyncNow),
                ),
                TextButton(onPressed: onRefresh, child: Text(l.caldavRefresh)),
                TextButton(onPressed: onEdit, child: Text(l.caldavEditAction)),
                TextButton(
                  onPressed: onDisconnect,
                  style: TextButton.styleFrom(foregroundColor: scheme.error),
                  child: Text(l.caldavDisconnect),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The Apple calendar: where it stands, why the last run failed, and what
/// can be done with it.
class _AppleCard extends StatelessWidget {
  const _AppleCard({
    required this.status,
    required this.failed,
    required this.onRetry,
    required this.onConnect,
    required this.onSync,
    required this.onDisconnect,
    required this.onRemoveEvents,
  });

  final AppleStatus? status;
  final String? failed;
  final VoidCallback onRetry;
  final VoidCallback onConnect;
  final VoidCallback onSync;
  final void Function(AppleStatus status) onDisconnect;
  final void Function(AppleStatus status) onRemoveEvents;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final status = this.status;
    final last = status?.lastSync;
    final when = last == null ? null : formatMoment(context, last);
    final state = switch (status) {
      null => null,
      AppleStatus(connected: true) =>
        when == null ? l.caldavConnected : l.appleConnectedLast(when),
      AppleStatus(configured: true) =>
        when == null ? l.appleConfigured : l.appleConfiguredLast(when),
      _ => l.caldavNotConnected,
    };
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: Icon(
              status?.configured ?? false
                  ? Icons.cloud_done_outlined
                  : Icons.cloud_off_outlined,
              color: status?.configured ?? false
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            ),
            title: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(l.appleTitle),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    child: Text(
                      l.appleLegacy,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onTertiaryContainer,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            subtitle: state == null ? null : Text(state),
          ),
          if (status?.lastError case final error?)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                l.appleLastError(error),
                style: TextStyle(color: scheme.error),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(l.appleLegacyHint, style: hint),
          ),
          if (failed case final failed?) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: Text(failed, style: TextStyle(color: scheme.error)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: TextButton(onPressed: onRetry, child: Text(l.retry)),
            ),
          ],
          if (status != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Wrap(
                spacing: 4,
                children: [
                  if (status.configured)
                    TextButton.icon(
                      onPressed: onSync,
                      icon: const Icon(Icons.sync),
                      label: Text(l.caldavSyncNow),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: FilledButton.tonal(
                        onPressed: onConnect,
                        child: Text(l.appleConnect),
                      ),
                    ),
                  if (status.connected)
                    TextButton(
                      onPressed: () => onDisconnect(status),
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.error,
                      ),
                      child: Text(l.appleDisconnect),
                    ),
                ],
              ),
            ),
          if (status != null &&
              !status.connected &&
              status.mirroredEvents > 0) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text(
                l.appleOrphanHint(status.mirroredEvents),
                style: hint,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: TextButton(
                onPressed: () => onRemoveEvents(status),
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                child: Text(l.appleOrphanAction),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The Google calendar: where it stands, its calendars with their people,
/// and what can be done with it; signing in happens in the web app.
class _GoogleCard extends StatelessWidget {
  const _GoogleCard({
    required this.status,
    required this.failed,
    required this.calendars,
    required this.calendarsFailed,
    required this.members,
    required this.onRetry,
    required this.onOpenWeb,
    required this.onSync,
    required this.onToggle,
    required this.onAssignees,
    required this.onReadonly,
    required this.onDisconnect,
    required this.onRemoveEvents,
  });

  final GoogleStatus? status;
  final String? failed;
  final List<GoogleCalendar>? calendars;
  final String? calendarsFailed;
  final Map<int, String>? members;
  final VoidCallback onRetry;
  final VoidCallback onOpenWeb;
  final VoidCallback onSync;
  final void Function(GoogleCalendar calendar, bool on) onToggle;
  final void Function(GoogleCalendar calendar) onAssignees;
  final void Function(bool readonly) onReadonly;
  final void Function(GoogleStatus status) onDisconnect;
  final void Function(GoogleStatus status) onRemoveEvents;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final status = this.status;
    final last = status?.lastSync;
    final when = last == null ? null : formatMoment(context, last);
    final state = switch (status) {
      null => null,
      GoogleStatus(reauth: true, connected: true) => l.googleReauth,
      GoogleStatus(connected: true) =>
        when == null ? l.caldavConnected : l.appleConnectedLast(when),
      GoogleStatus(configured: true) => l.caldavNotConnected,
      _ => l.googleNotConfigured,
    };
    final calendars = this.calendars;
    Widget pad(Widget child, {double top = 0, double bottom = 8}) => Padding(
      padding: EdgeInsets.fromLTRB(16, top, 16, bottom),
      child: child,
    );
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: Icon(
              status?.usable ?? false
                  ? Icons.cloud_done_outlined
                  : Icons.cloud_off_outlined,
              color: status?.usable ?? false
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
            ),
            title: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(l.googleTitle),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    child: Text(
                      l.googleBadge,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            subtitle: state == null ? null : Text(state),
          ),
          if (status?.lastError case final error?)
            pad(
              Text(
                l.appleLastError(error),
                style: TextStyle(color: scheme.error),
              ),
            ),
          if (failed case final failed?) ...[
            pad(Text(failed, style: TextStyle(color: scheme.error)), bottom: 0),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: TextButton(onPressed: onRetry, child: Text(l.retry)),
            ),
          ],
          if (status != null && !status.configured) ...[
            pad(Text(l.googleSetupMissing)),
            pad(
              SelectableText(
                status.missing.join('\n'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ),
            pad(Text(l.googleSetupWithout, style: hint)),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: TextButton.icon(
                onPressed: onOpenWeb,
                icon: const Icon(Icons.open_in_new),
                label: Text(l.googleSetupInWeb),
              ),
            ),
          ],
          if (status != null && status.configured && !status.usable) ...[
            pad(Text(l.googleBrowserHint, style: hint)),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Wrap(
                spacing: 4,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: FilledButton.tonalIcon(
                      onPressed: onOpenWeb,
                      icon: const Icon(Icons.open_in_new),
                      label: Text(
                        status.connected ? l.googleReconnect : l.googleConnect,
                      ),
                    ),
                  ),
                  if (status.connected)
                    TextButton(
                      onPressed: () => onDisconnect(status),
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.error,
                      ),
                      child: Text(l.appleDisconnect),
                    ),
                ],
              ),
            ),
          ],
          if (status != null && status.usable) ...[
            pad(Text(l.googleCalendars, style: theme.textTheme.titleSmall)),
            if (calendarsFailed case final failed?) ...[
              pad(
                Text(failed, style: TextStyle(color: scheme.error)),
                bottom: 0,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
                child: TextButton(onPressed: onRetry, child: Text(l.retry)),
              ),
            ] else if (calendars != null && calendars.isEmpty)
              pad(Text(l.googleNoCalendars))
            else
              for (final calendar in calendars ?? const <GoogleCalendar>[]) ...[
                CheckboxListTile(
                  value: calendar.enabled,
                  onChanged: (on) => onToggle(calendar, on ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  secondary: Icon(
                    Icons.circle,
                    size: 16,
                    color: parseHexColor(
                      calendar.color ?? '',
                      fallback: scheme.primary,
                    ),
                  ),
                  title: Text(calendar.name),
                  subtitle: calendar.writable ? null : Text(l.caldavReadOnly),
                ),
                ListTile(
                  contentPadding: const EdgeInsetsDirectional.fromSTEB(
                    56,
                    0,
                    16,
                    0,
                  ),
                  leading: const Icon(Icons.people_outline),
                  title: Text(l.remAssignees),
                  subtitle: Text(
                    calendar.assignees.isEmpty
                        ? l.remAssigneesNone
                        : [
                            for (final id in calendar.assignees)
                              members?[id] ?? '?',
                          ].join(', '),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => onAssignees(calendar),
                ),
              ],
            pad(Text(l.googleCalendarsHint, style: hint), top: 4, bottom: 4),
            pad(Text(l.googleRoutingHint, style: hint)),
            SwitchListTile(
              value: status.readonly,
              onChanged: onReadonly,
              title: Text(l.googleReadonly),
              subtitle: Text(l.googleReadonlyHint),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Wrap(
                spacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: onSync,
                    icon: const Icon(Icons.sync),
                    label: Text(l.caldavSyncNow),
                  ),
                  TextButton(
                    onPressed: () => onDisconnect(status),
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    child: Text(l.appleDisconnect),
                  ),
                ],
              ),
            ),
          ],
          if (status != null &&
              !status.connected &&
              status.mirroredEvents > 0) ...[
            pad(
              Text(l.appleOrphanHint(status.mirroredEvents), style: hint),
              bottom: 4,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: TextButton(
                onPressed: () => onRemoveEvents(status),
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                child: Text(l.appleOrphanAction),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The Outlook accounts: Yuvomi pushes events to them, one way, into the
/// auto-sync calendar of an account and into calendars new events name.
class _OutlookCard extends StatelessWidget {
  const _OutlookCard({
    required this.status,
    required this.failed,
    required this.calendars,
    required this.calendarsFailed,
    required this.members,
    required this.choices,
    required this.onRetry,
    required this.onOpenWeb,
    required this.onSync,
    required this.onRefresh,
    required this.onToggle,
    required this.onAutoSync,
    required this.onOwner,
    required this.onDisconnect,
  });

  final OutlookStatus? status;
  final String? failed;
  final Map<int, List<OutlookCalendar>> calendars;
  final Map<int, String> calendarsFailed;
  final Map<int, String>? members;
  final int choices;
  final VoidCallback onRetry;
  final VoidCallback onOpenWeb;
  final VoidCallback onSync;
  final void Function(OutlookAccount account) onRefresh;
  final void Function(OutlookAccount account, OutlookCalendar calendar, bool on)
  onToggle;
  final void Function(OutlookAccount account, String? calendar) onAutoSync;
  final void Function(OutlookAccount account, int? owner) onOwner;
  final void Function(OutlookAccount account) onDisconnect;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final status = this.status;
    final accounts = status?.accounts ?? const <OutlookAccount>[];
    Widget pad(Widget child, {double top = 0, double bottom = 8}) => Padding(
      padding: EdgeInsets.fromLTRB(16, top, 16, bottom),
      child: child,
    );
    final state = switch (status) {
      null => null,
      OutlookStatus(configured: false) => l.googleNotConfigured,
      OutlookStatus(accounts: []) => l.caldavNotConnected,
      _ => null,
    };
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: Icon(
              accounts.isEmpty
                  ? Icons.cloud_off_outlined
                  : Icons.cloud_upload_outlined,
              color: accounts.isEmpty
                  ? scheme.onSurfaceVariant
                  : scheme.primary,
            ),
            title: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(l.outlookTitle),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    child: Text(
                      l.googleBadge,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            subtitle: state == null ? null : Text(state),
          ),
          pad(Text(l.outlookPushHint, style: hint)),
          if (failed case final failed?) ...[
            pad(Text(failed, style: TextStyle(color: scheme.error)), bottom: 0),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: TextButton(onPressed: onRetry, child: Text(l.retry)),
            ),
          ],
          if (status != null && status.configured) ...[
            for (final account in accounts) ...[
              const Divider(height: 1),
              ..._account(context, account, pad, hint),
            ],
            if (accounts.isNotEmpty) const Divider(height: 1),
            pad(Text(l.outlookBrowserHint, style: hint), top: 8),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (accounts.isEmpty)
                    FilledButton.tonalIcon(
                      onPressed: onOpenWeb,
                      icon: const Icon(Icons.open_in_new),
                      label: Text(l.outlookConnect),
                    )
                  else ...[
                    TextButton.icon(
                      onPressed: onSync,
                      icon: const Icon(Icons.sync),
                      label: Text(l.caldavSyncNow),
                    ),
                    OutlinedButton.icon(
                      onPressed: onOpenWeb,
                      icon: const Icon(Icons.open_in_new),
                      label: Text(l.outlookConnect),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _account(
    BuildContext context,
    OutlookAccount account,
    Widget Function(Widget child, {double top, double bottom}) pad,
    TextStyle? hint,
  ) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final last = account.lastSync;
    final state = account.reauth
        ? l.googleReauth
        : last == null
        ? l.caldavConnected
        : l.appleConnectedLast(formatMoment(context, last));
    final own = calendars[account.id];
    final writable = [
      for (final calendar in own ?? const <OutlookCalendar>[])
        if (calendar.writable) calendar,
    ];
    final target = writable.any((c) => c.id == account.autoSyncCalendar)
        ? account.autoSyncCalendar!
        : '';
    final people = members ?? const <int, String>{};
    final owner = account.owner ?? 0;
    return [
      ListTile(
        leading: Icon(
          account.reauth ? Icons.warning_amber_outlined : Icons.mail_outline,
          color: account.reauth ? scheme.error : null,
        ),
        title: Text(account.name),
        subtitle: Text([state, ?account.email].join('\n')),
      ),
      if (account.lastError case final error?)
        pad(
          Text(l.appleLastError(error), style: TextStyle(color: scheme.error)),
        ),
      if (calendarsFailed[account.id] case final failed?) ...[
        pad(Text(failed, style: TextStyle(color: scheme.error)), bottom: 0),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          child: TextButton(onPressed: onRetry, child: Text(l.retry)),
        ),
      ] else if (own != null) ...[
        pad(
          DropdownButtonFormField<String>(
            key: ValueKey('outlook ${account.id} target $target $choices'),
            initialValue: target,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l.outlookAutoSyncCalendar,
              border: const OutlineInputBorder(),
            ),
            items: [
              DropdownMenuItem(value: '', child: Text(l.outlookAutoSyncOff)),
              for (final calendar in writable)
                DropdownMenuItem(
                  value: calendar.id,
                  child: Text(calendar.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) {
              if (value == null || value == target) return;
              onAutoSync(account, value.isEmpty ? null : value);
            },
          ),
          top: 4,
        ),
        pad(
          DropdownButtonFormField<int>(
            key: ValueKey('outlook ${account.id} owner $owner $choices'),
            initialValue: owner,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l.outlookOwner,
              border: const OutlineInputBorder(),
            ),
            items: [
              DropdownMenuItem(value: 0, child: Text(l.outlookOwnerNone)),
              for (final MapEntry(key: id, value: name) in people.entries)
                DropdownMenuItem(value: id, child: Text(name)),
              if (owner != 0 && !people.containsKey(owner))
                DropdownMenuItem(value: owner, child: const Text('?')),
            ],
            onChanged: (value) {
              if (value == null || value == owner) return;
              onOwner(account, value == 0 ? null : value);
            },
          ),
        ),
        pad(Text(l.outlookAutoSyncHint, style: hint)),
        pad(
          Text(
            l.caldavEnabledOfTotal(
              own.where((c) => c.enabled).length,
              own.length,
            ),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          bottom: 0,
        ),
        if (own.isEmpty)
          pad(Text(l.outlookNoCalendars), top: 8)
        else
          for (final calendar in own)
            CheckboxListTile(
              value: calendar.enabled,
              onChanged: (on) => onToggle(account, calendar, on ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              secondary: Icon(
                Icons.circle,
                size: 16,
                color: parseHexColor(
                  calendar.color ?? '',
                  fallback: scheme.primary,
                ),
              ),
              title: Text(calendar.name),
              subtitle: calendar.writable ? null : Text(l.caldavReadOnly),
            ),
        pad(Text(l.outlookCalendarsHint, style: hint), top: 4),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: Wrap(
          spacing: 4,
          children: [
            TextButton.icon(
              onPressed: () => onRefresh(account),
              icon: const Icon(Icons.refresh),
              label: Text(l.caldavRefresh),
            ),
            if (account.reauth)
              FilledButton.tonalIcon(
                onPressed: onOpenWeb,
                icon: const Icon(Icons.open_in_new),
                label: Text(l.googleReconnect),
              ),
            TextButton(
              onPressed: () => onDisconnect(account),
              style: TextButton.styleFrom(foregroundColor: scheme.error),
              child: Text(l.appleDisconnect),
            ),
          ],
        ),
      ),
    ];
  }
}

/// "Zuweisung nachtragen": what it does and the button that starts it.
class _BackfillSection extends StatelessWidget {
  const _BackfillSection({required this.onApply});

  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final hint = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.calBackfillTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(l.calBackfillDescription, style: hint),
          const SizedBox(height: 8),
          Text(l.calBackfillDescriptionMore, style: hint),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onApply, child: Text(l.calBackfillAction)),
        ],
      ),
    );
  }
}

/// What was chosen in [_MovedDialog]: fill in with [moves], or go on to the
/// next page without writing.
typedef _MovedChoice = ({bool apply, List<MovedEvent> moves});

/// The question before filling in, with the moved events of one page to
/// choose from, all chosen at first.
class _MovedDialog extends StatefulWidget {
  const _MovedDialog({required this.page});

  final BackfillPage page;

  @override
  State<_MovedDialog> createState() => _MovedDialogState();
}

class _MovedDialogState extends State<_MovedDialog> {
  late final Set<int> _chosen = {for (final e in widget.page.moved) e.id};

  String _when(BuildContext context, MovedEvent event) {
    if (event.allDay || event.start.length <= 10) {
      return formatDay(context, event.start.split('T').first);
    }
    final moment = DateTime.tryParse(event.start);
    return moment == null ? event.start : formatMoment(context, moment);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final page = widget.page;
    final moved = page.moved;
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final all = _chosen.length == moved.length
        ? true
        : _chosen.isEmpty
        ? false
        : null;
    return AlertDialog(
      title: Text(l.calBackfillTitle),
      contentPadding: const EdgeInsets.fromLTRB(0, 16, 0, 0),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (page.count > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.calBackfillFillCount(page.count),
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(l.calBackfillDetail, style: hint),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                child: Text(
                  l.calBackfillMovedTitle,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                child: Text(l.calBackfillMovedHint, style: hint),
              ),
              if (page.next != null || page.total > moved.length)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 4),
                  child: Text(
                    l.calBackfillMovedPartial(
                      page.offset + 1,
                      page.offset + moved.length,
                      page.total,
                    ),
                    style: hint,
                  ),
                ),
              CheckboxListTile(
                value: all,
                tristate: true,
                onChanged: (_) => setState(
                  () => all == true
                      ? _chosen.clear()
                      : _chosen.addAll([for (final e in moved) e.id]),
                ),
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(l.calBackfillMovedAll),
              ),
              for (final event in moved)
                CheckboxListTile(
                  value: _chosen.contains(event.id),
                  onChanged: (on) => setState(
                    () => on ?? false
                        ? _chosen.add(event.id)
                        : _chosen.remove(event.id),
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(event.title),
                  subtitle: Text(
                    [
                      [
                        _when(context, event),
                        if (event.calendar.isNotEmpty) event.calendar,
                      ].join(' · '),
                      l.calBackfillMovedChange(
                        event.fromNames.join(', '),
                        event.toNames.join(', '),
                      ),
                    ].join('\n'),
                  ),
                  isThreeLine: true,
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        if (page.next != null)
          TextButton(
            onPressed: () =>
                Navigator.of(context)
                    .pop<_MovedChoice>((apply: false, moves: const [])),
            child: Text(l.calBackfillMovedNext),
          ),
        FilledButton(
          onPressed: page.count == 0 && _chosen.isEmpty
              ? null
              : () => Navigator.of(context).pop<_MovedChoice>((
                  apply: true,
                  moves: [
                    for (final e in moved)
                      if (_chosen.contains(e.id)) e,
                  ],
                )),
          child: Text(l.calBackfillConfirm),
        ),
      ],
    );
  }
}
