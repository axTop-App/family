import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/areas/day_keys.dart' show parseDayKey;
import '../../core/auth/auth_controller.dart';
import '../../core/health/fasting.dart';
import '../../core/health/health_failure.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/share/file_out.dart';
import '../../core/share/page_out.dart' show OutOutcome;
import '../../core/sync/sync_controller.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import 'fasting_form_screen.dart';
import 'fasting_parts.dart';
import 'fasting_settings_sheet.dart';
import 'health_person.dart';
import 'health_providers.dart';

/// Reads fasts, starts and finishes one; `null` while nobody is signed in.
final fastingClientProvider = Provider<FastingClient?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return FastingClient(
    api: api,
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
  );
});

/// The reasons after which the state on the screen is no longer the
/// server's.
const _stale = {
  'FASTING_ACTIVE_EXISTS',
  'FASTING_REVISION_CONFLICT',
  'FASTING_ALREADY_FINISHED',
  'FASTING_OVERLAP',
};

/// How long a deleted fast can be taken back.
const _undoTime = Duration(seconds: 5);

/// The part "Fasten" of the health page: the timer, the goal, the finished
/// fasts and the statistics. Only with a connection.
class FastingPane extends ConsumerStatefulWidget {
  const FastingPane({
    super.key,
    required this.userId,
    required this.access,
    this.names = const {},
    this.now = DateTime.now,
    this.tick = const Duration(seconds: 1),
  });

  final int? userId;
  final String access;
  final Map<int, String> names;

  /// The device's clock, which the timer follows as in the web app.
  final DateTime Function() now;

  /// How often the timer moves on; `null` keeps it still.
  final Duration? tick;

  @override
  ConsumerState<FastingPane> createState() => _FastingPaneState();
}

class _FastingPaneState extends ConsumerState<FastingPane> {
  FastingState? _state;
  FastingStats? _stats;
  var _statsFailed = false;
  var _history = <Fast>[];
  FastCursor? _more;
  HealthFailure? _failed;
  var _busy = false;
  var _moreBusy = false;
  var _moreFailed = false;
  String? _error;

  /// The view's choice between remaining and elapsed; `null` follows the
  /// saved one.
  bool? _remaining;
  Timer? _ticker;
  var _round = 0;

  /// How far the server's clock is ahead of the device's.
  var _skew = Duration.zero;

  /// Fasts deleted but still to be taken back.
  final _hidden = <int>{};

  /// The days the history is cut to (`YYYY-MM-DD`), as the web app's
  /// "Abgeschlossen ab" and "bis".
  String? _from;
  String? _to;
  var _exporting = false;

  bool get _filtered => _from != null || _to != null;

  bool get _filterWrong =>
      _from != null && _to != null && _from!.compareTo(_to!) > 0;

  DateTime _serverNow() => widget.now().add(_skew);

  int? get _person => healthPersonOf(
    ref.read(healthPersonProvider),
    widget.userId,
    widget.names,
  );

  bool get _own => _person != null && _person == widget.userId;

  /// Only for oneself, as in the web app.
  bool get _mayWrite =>
      _own && widget.access == 'write' && (_state?.canWrite ?? false);

  @override
  void initState() {
    super.initState();
    _load();
    final tick = widget.tick;
    if (tick != null) {
      _ticker = Timer.periodic(tick, (_) {
        final state = _state;
        if (!mounted || state == null) return;
        if (state.active != null || _history.isNotEmpty) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// Sets nothing before the sign-in is there, so that it may run from
  /// [initState].
  Future<void> _load() async {
    final round = ++_round;
    await ref.read(authProvider.future);
    if (!mounted) return;
    final client = ref.read(fastingClientProvider);
    final person = _person;
    FastingState? state;
    FastingStats? stats;
    var statsFailed = false;
    HealthFailure? failed;
    ({List<Fast> fasts, FastCursor? more})? page;
    if (client == null || person == null) {
      failed = HealthFailure.signedOut;
    } else {
      final statsRead = client
          .stats(person)
          .then<FastingStats?>((stats) => stats, onError: (_) => null);
      try {
        state = await client.state(person);
        if (_filtered && !_filterWrong) {
          page = await client.history(person, null, _from, _to);
        }
        stats = await statsRead;
        statsFailed = stats == null;
      } on FastingException catch (e) {
        failed = e.failure;
        await statsRead;
      }
    }
    if (!mounted || round != _round) return;
    setState(() {
      _state = state;
      _stats = stats;
      _statsFailed = statsFailed;
      _history = page?.fasts ?? state?.history ?? const [];
      _more = page == null ? state?.more : page.more;
      if (state != null) _skew = state.serverNow.difference(widget.now());
      _moreFailed = false;
      _moreBusy = false;
      _failed = failed;
    });
  }

  void _reload() {
    setState(() {
      _state = null;
      _stats = null;
      _failed = null;
      _error = null;
      _remaining = null;
    });
    _load();
  }

  /// Runs [change]; a failure stays as a line under the buttons.
  Future<void> _act(Future<void> Function(FastingClient client) change) async {
    final client = ref.read(fastingClientProvider);
    if (client == null || _busy) return;
    final l = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await change(client);
    } on FastingException catch (e) {
      if (!mounted) return;
      final stale =
          _stale.contains(e.reason) || e.failure == HealthFailure.gone;
      setState(
        () => _error = stale
            ? l.fastingConflict
            : switch (e.failure) {
                HealthFailure.refused ||
                HealthFailure.invalid ||
                HealthFailure.notYours => l.fastingSaveError,
                final failure => healthFailureText(l, failure),
              },
      );
      if (stale) await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() => _act((client) async {
    final l = context.l10n;
    final own = widget.userId;
    if (own == null) return;
    final fresh = await client.state(own);
    if (!mounted) return;
    if (!fresh.acknowledged) {
      final sure = await confirmAction(
        context,
        title: l.fastingSafetyTitle,
        detail: l.fastingSafetyDialog,
        confirm: l.fastingConfirm,
      );
      if (!sure || !mounted) return;
    }
    await client.start(
      zone: fresh.zone ?? 'UTC',
      goalMinutes: fresh.defaultGoalMinutes,
      acknowledge: !fresh.acknowledged,
    );
    await _load();
  });

  /// Finishes the running fast and opens it to look back, as the web app
  /// does: times, rating, note, or "Beenden rückgängig".
  Future<void> _finish() async {
    Fast? finished;
    await _act((client) async {
      final active = _state?.active;
      if (active == null) return;
      final done = await client.finish(active);
      await _load();
      finished =
          done ?? _state?.history.where((f) => f.id == active.id).firstOrNull;
    });
    final fast = finished;
    if (fast == null || !mounted) return;
    await _openForm(FastFormKind.review, fast: fast);
  }

  /// Opens the form; a new fast first shows the safety notice where it was
  /// never confirmed.
  Future<void> _openForm(FastFormKind kind, {Fast? fast}) async {
    final state = _state;
    if (state == null || _busy) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    var acknowledge = false;
    if (fast == null && !state.acknowledged) {
      final sure = await confirmAction(
        context,
        title: l.fastingSafetyTitle,
        detail: l.fastingSafetyDialog,
        confirm: l.fastingConfirm,
      );
      if (!sure || !mounted) return;
      acknowledge = true;
    }
    messenger.clearSnackBars();
    final outcome = await context.push<FastOutcome>(
      '/more/health/fasting/form',
      extra: FastFormArgs(
        kind: kind,
        now: _serverNow,
        zone: state.zone,
        fast: fast,
        goalMinutes: state.defaultGoalMinutes,
        acknowledge: acknowledge,
      ),
    );
    if (!mounted || outcome == null) return;
    switch (outcome) {
      case FastOutcome.saved:
        await _load();
      case FastOutcome.undo:
        if (fast != null) await _reopen(fast);
      case FastOutcome.delete:
        if (fast != null) _deleteLater(fast);
      case FastOutcome.stale:
        setState(() => _error = l.fastingConflict);
        await _load();
      case FastOutcome.gone:
        messenger.showSnackBar(SnackBar(content: Text(l.healthFailGone)));
        await _load();
    }
  }

  /// Hides [fast] and deletes it after five seconds unless "Rückgängig"
  /// comes first, as the web app does. The clock is the part's own, so the
  /// deletion does not wait for the message to leave the screen.
  void _deleteLater(Fast fast) {
    final client = ref.read(fastingClientProvider);
    if (client == null) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _hidden.add(fast.id);
      _error = null;
    });
    var settled = false;
    late final ScaffoldFeatureController<SnackBar, SnackBarClosedReason> bar;
    Future<void> commit() async {
      if (settled) return;
      settled = true;
      bar.close();
      String? failed;
      try {
        await client.delete(fast);
      } on FastingException catch (e) {
        failed = _stale.contains(e.reason)
            ? l.fastingConflict
            : switch (e.failure) {
                HealthFailure.refused ||
                HealthFailure.invalid ||
                HealthFailure.notYours => l.fastingSaveError,
                final failure => healthFailureText(l, failure),
              };
      }
      if (!mounted) return;
      setState(() {
        _hidden.remove(fast.id);
        _error = failed;
      });
      await _load();
    }

    final clock = Timer(_undoTime, commit);
    messenger.clearSnackBars();
    bar = messenger.showSnackBar(
      SnackBar(
        content: Text(l.fastingDeleted),
        persist: false,
        duration: _undoTime,
        action: SnackBarAction(
          label: l.undo,
          onPressed: () {
            if (settled) return;
            settled = true;
            clock.cancel();
            if (mounted) setState(() => _hidden.remove(fast.id));
          },
        ),
      ),
    );
  }

  Future<void> _settings() async {
    final own = widget.userId;
    final state = _state;
    if (own == null || state == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => FastingSettingsSheet(userId: own, state: state),
    );
    if (!mounted) return;
    setState(() => _remaining = null);
    await _load();
  }

  Future<void> _pickFilter({required bool from}) async {
    final current = from ? _from : _to;
    final today = householdToday(_state?.zone, widget.now());
    final day = await showDatePicker(
      context: context,
      initialDate: (current == null ? null : parseDayKey(current)) ?? today,
      firstDate: DateTime(1900),
      lastDate: DateTime(today.year + 1, 12, 31),
    );
    if (day == null || !mounted) return;
    _setFilter(from: from, day: dayKey(day));
  }

  void _setFilter({required bool from, String? day}) {
    setState(() {
      if (from) {
        _from = day;
      } else {
        _to = day;
      }
    });
    if (!_filterWrong) _load();
  }

  /// Shares the finished fasts as the web app's CSV file, cut as the
  /// history is.
  Future<void> _export() async {
    final client = ref.read(fastingClientProvider);
    final person = _person;
    if (client == null || person == null || _exporting) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final out = ref.read(fileOutProvider);
    void say(String text) => messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
    _exporting = true;
    try {
      final List<int> bytes;
      try {
        bytes = await client.export(person, from: _from, to: _to);
      } on FastingException catch (e) {
        say(
          e.failure == HealthFailure.offline
              ? healthFailureText(l, e.failure)
              : l.fastingExportFailed,
        );
        return;
      }
      final outcome = await out.shareFile(
        'yuvomi-fasting.csv',
        bytes,
        'text/csv',
      );
      if (outcome == OutOutcome.done) return;
      say(
        outcome == OutOutcome.noApp
            ? l.fastingExportNoApp
            : l.fastingExportFailed,
      );
    } finally {
      _exporting = false;
    }
  }

  Future<void> _reopen(Fast fast) => _act((client) async {
    await client.reopen(fast);
    await _load();
  });

  Future<void> _goal(int? minutes) => _act((client) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    await client.setGoal(minutes);
    if (!mounted) return;
    setState(() => _state = _state?.withGoal(minutes));
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.fastingGoalSaved)));
  });

  Future<void> _loadMore() async {
    final client = ref.read(fastingClientProvider);
    final more = _more;
    final person = _person;
    if (client == null || more == null || person == null) return;
    // Another person or another span meanwhile: this page is not theirs.
    final round = _round;
    setState(() {
      _moreBusy = true;
      _moreFailed = false;
    });
    try {
      final page = await client.history(person, more, _from, _to);
      if (!mounted || round != _round) return;
      final known = {for (final fast in _history) fast.id};
      setState(() {
        _history = [
          ..._history,
          for (final fast in page.fasts)
            if (!known.contains(fast.id)) fast,
        ];
        _more = page.more;
      });
    } on FastingException {
      if (mounted && round == _round) setState(() => _moreFailed = true);
    } finally {
      if (mounted && round == _round) setState(() => _moreBusy = false);
    }
  }

  // The part is one child of a list: without this a screen reader reads
  // every text of it as one node, before its buttons.
  @override
  Widget build(BuildContext context) =>
      Semantics(explicitChildNodes: true, child: _build(context));

  Widget _build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    ref.watch(healthPersonProvider);
    final state = _state;
    final failed = _failed;
    final stats = _stats;
    final error = _error;
    final count = stats?.allTime.count ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HealthPersonPicker(
          userId: widget.userId,
          person: _person,
          names: widget.names,
          mayWrite: _mayWrite,
          onChanged: (chosen) {
            ref.read(healthPersonProvider.notifier).choose(chosen);
            _reload();
          },
        ),
        if (failed != null)
          HealthLoadFailed(
            failure: failed,
            fallback: l.fastingLoadError,
            onRetry: _reload,
          )
        else if (state == null)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          if (_own && !_mayWrite)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                l.fastingReadOnly,
                key: const ValueKey('fasting read only'),
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          _hero(context, state),
          if (_mayWrite && state.active == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: FastingGoalChoice(
                minutes: state.defaultGoalMinutes,
                enabled: !_busy,
                onChosen: _goal,
              ),
            ),
          if (_mayWrite) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: state.active == null
                  ? FilledButton.icon(
                      key: const ValueKey('fasting start'),
                      onPressed: _busy ? null : _start,
                      icon: const Icon(Icons.play_arrow),
                      label: Text(l.fastingStart),
                    )
                  : FilledButton.icon(
                      key: const ValueKey('fasting finish'),
                      onPressed: _busy ? null : _finish,
                      icon: const Icon(Icons.stop),
                      label: Text(l.fastingFinish),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
              child: Row(
                children: [
                  Expanded(
                    child: state.active == null
                        ? OutlinedButton(
                            key: const ValueKey('fasting earlier'),
                            onPressed: _busy
                                ? null
                                : () => _openForm(FastFormKind.earlier),
                            child: Text(l.fastingEarlier),
                          )
                        : OutlinedButton(
                            key: const ValueKey('fasting edit start'),
                            onPressed: _busy
                                ? null
                                : () => _openForm(
                                    FastFormKind.edit,
                                    fast: state.active,
                                  ),
                            child: Text(l.fastingEditStart),
                          ),
                  ),
                  PopupMenuButton<String>(
                    key: const ValueKey('fasting menu'),
                    tooltip: l.fastingMore,
                    enabled: !_busy,
                    onSelected: (choice) => choice == 'settings'
                        ? _settings()
                        : _openForm(FastFormKind.backfill),
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'settings',
                        child: Text(l.fastingSettingsMenu),
                      ),
                      PopupMenuItem(
                        value: 'backfill',
                        child: Text(l.fastingBackfill),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                error,
                key: const ValueKey('fasting error'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          if (stats != null && count > 0)
            FastingStatsView(stats: stats)
          else if (_statsFailed) ...[
            SectionHeader(l.fastingStatsTitle),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(l.fastingLoadError),
            ),
          ],
          if (_history.isEmpty &&
              count == 0 &&
              state.active == null &&
              !_filtered)
            Padding(
              padding: const EdgeInsets.only(top: 32),
              child: EmptyState(
                icon: Icons.timer_outlined,
                title: l.fastingNoHistory,
                description: l.fastingEmptyBody,
              ),
            )
          else ...[
            SectionHeader(
              l.fastingHistory,
              trailing: count > 0 || _history.isNotEmpty
                  ? IconButton(
                      key: const ValueKey('fasting export'),
                      tooltip: l.fastingExport,
                      onPressed: _export,
                      icon: const Icon(Icons.ios_share),
                    )
                  : null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final (from, label, day) in [
                    (true, l.fastingCompletedFrom, _from),
                    (false, l.fastingCompletedTo, _to),
                  ])
                    InputChip(
                      key: ValueKey(from ? 'fasting from' : 'fasting to'),
                      label: Text(
                        day == null
                            ? label
                            : '$label: ${numericDate(parseDayKey(day)!)}',
                      ),
                      selected: day != null,
                      showCheckmark: false,
                      onPressed: () => _pickFilter(from: from),
                      onDeleted: day == null
                          ? null
                          : () => _setFilter(from: from),
                      deleteButtonTooltipMessage: l.fastingFilterClear,
                    ),
                ],
              ),
            ),
            if (_filterWrong)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(
                  l.fastingFilterRange,
                  key: const ValueKey('fasting filter wrong'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              )
            else if (_history.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  _filtered ? l.fastingNoneInRange : l.fastingNoHistory,
                ),
              ),
            if (!_filterWrong)
              for (final fast in _history)
                if (!_hidden.contains(fast.id))
                  FastingHistoryTile(
                    key: ValueKey('fasting ${fast.id}'),
                    fast: fast,
                    today: householdToday(state.zone, widget.now()),
                    onTap: _mayWrite && !_busy
                        ? () => _openForm(FastFormKind.edit, fast: fast)
                        : null,
                  ),
            if (_more != null && !_filterWrong)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    key: const ValueKey('fasting more'),
                    onPressed: _moreBusy ? null : _loadMore,
                    child: Text(l.fastingLoadMore),
                  ),
                ),
              ),
            if (_moreFailed)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  l.fastingLoadError,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
          ],
        ],
      ],
    );
  }

  Widget _hero(BuildContext context, FastingState state) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final now = widget.now();
    final today = householdToday(state.zone, now);
    final active = state.active;
    final last = state.history
        .where((fast) => fast.endAt != null && !_hidden.contains(fast.id))
        .firstOrNull;
    if (active == null && last == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Text(
          l.fastingReady,
          key: const ValueKey('fasting ready'),
          style: theme.textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
      );
    }
    final Duration shown;
    final double progress;
    final String heading;
    final List<String> lines;
    Widget? choice;
    if (active != null) {
      final elapsed = active.length(now);
      final goal = active.goalMinutes == null
          ? null
          : Duration(minutes: active.goalMinutes!);
      final remaining =
          goal != null && (_remaining ?? state.clockMode != 'elapsed');
      heading = remaining ? l.fastingRemaining : l.fastingElapsed;
      shown = remaining ? goal - elapsed : elapsed;
      progress = goal != null
          ? elapsed.inSeconds / goal.inSeconds
          : (elapsed.inSeconds % 86400) / 86400;
      lines = [
        if (goal == null)
          l.fastingNoGoal
        else if (elapsed >= goal)
          l.fastingGoalReachedOver(fastingClock(elapsed - goal))
        else if (remaining)
          l.fastingLineElapsed(fastingClock(elapsed))
        else
          l.fastingLineRemaining(fastingClock(goal - elapsed)),
        l.fastingStartedAt(
          fastingStamp(l, active.startAt, active.startZone, today),
        ),
        if (goal != null)
          l.fastingTargetAt(
            fastingStamp(l, active.startAt.add(goal), active.startZone, today),
          ),
      ];
      choice = SegmentedButton<bool>(
        key: const ValueKey('fasting clock'),
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: false, label: Text(l.fastingClockElapsed)),
          ButtonSegment(
            value: true,
            label: Text(l.fastingClockRemaining),
            enabled: goal != null,
          ),
        ],
        selected: {remaining},
        onSelectionChanged: (chosen) =>
            setState(() => _remaining = chosen.first),
      );
      return _heroCard(
        context,
        heading: heading,
        shown: shown,
        progress: progress,
        days: elapsed.inDays + 1,
        lines: lines,
        choice: choice,
        phases: state.zoneMode == 'educational'
            ? fastingPhases(goal == null ? 24 : goal.inMinutes / 60)
            : null,
      );
    }
    return _heroCard(
      context,
      heading: l.fastingSinceLast,
      shown: now.difference(last!.endAt!),
      progress: 0,
      lines: const [],
    );
  }

  Widget _heroCard(
    BuildContext context, {
    required String heading,
    required Duration shown,
    required double progress,
    required List<String> lines,
    int? days,
    Widget? choice,
    List<(double, double)>? phases,
  }) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Card.outlined(
      key: const ValueKey('fasting hero'),
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(heading, style: theme.textTheme.titleMedium),
            if (choice != null) ...[const SizedBox(height: 8), choice],
            const SizedBox(height: 16),
            FastingDial(
              progress: progress,
              phases: phases ?? const [],
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    fastingClock(shown),
                    key: const ValueKey('fasting time'),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (days != null) Text(l.fastingElapsedDays(days)),
                ],
              ),
            ),
            if (phases != null)
              TextButton.icon(
                key: const ValueKey('fasting phases'),
                onPressed: () => showFastingPhases(context),
                icon: const Icon(Icons.info_outline),
                label: Text(l.fastingZoneDetails),
              ),
            if (lines.isNotEmpty) const SizedBox(height: 12),
            for (final line in lines) Text(line, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
