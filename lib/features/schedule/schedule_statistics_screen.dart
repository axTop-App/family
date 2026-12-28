import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/providers.dart';
import '../../core/reminders/area_reminder_providers.dart';
import '../../core/reminders/area_reminder_settings.dart';
import '../../core/schedule/schedule_days.dart';
import '../../core/schedule/schedule_held.dart';
import '../../core/schedule/schedule_statistics.dart';
import '../../core/schedule/schedule_writer.dart';
import '../../core/share/page_out.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'schedule_sheets.dart';
import 'statistics_report.dart';

/// Reads the evaluation of the signed-in person; `null` while nobody is
/// signed in.
final scheduleStatisticsReaderProvider = Provider<ScheduleStatisticsReader?>((
  ref,
) {
  final api = ref.watch(apiClientProvider);
  final userId = ref.watch(authProvider).value?.account.user.id;
  if (api == null || userId == null) return null;
  return ScheduleStatisticsReader(
    api: api,
    store: ref.watch(areaStoreProvider),
    userId: userId,
    clock: DateTime.now,
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// What reading a range answers: the days, or why they could not be read.
typedef StatisticsAnswer = ({
  StatisticsSnapshot? snapshot,
  ScheduleFailure? failure,
});

/// Saves what a person set about overtime; only what is named changes.
typedef OvertimeSave = Future<SettingFailure?> Function({
  int? weeklyHours,
  bool? enabled,
});

/// What the page says when a range could not be read.
String statisticsFailureText(AppLocalizations l, ScheduleFailure failure) =>
    switch (failure) {
      ScheduleFailure.offline => l.noteFailOffline,
      ScheduleFailure.unanswered => l.scheduleStatsFailUnanswered,
      ScheduleFailure.temporary => l.noteFailTemporary,
      ScheduleFailure.signedOut => l.noteFailSignedOut,
      ScheduleFailure.noAccess => l.scheduleFailNoAccess,
      _ => l.scheduleStatsFailRead,
    };

/// The evaluation of the own shifts over a range of days.
class ScheduleStatisticsScreen extends ConsumerWidget {
  const ScheduleStatisticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final plan = ref.watch(scheduleHeldProvider);
    final reader = ref.watch(scheduleStatisticsReaderProvider);
    final writer = ref.watch(reminderSettingsWriterProvider);
    final zone = ref.watch(householdZoneProvider).value;
    final user = ref.watch(authProvider).value?.account.user;
    if (plan == null || reader == null || user == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l.scheduleStatsTitle)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final name = user.displayName.trim().isNotEmpty
        ? user.displayName
        : user.username;
    final members = plan.members;
    return ScheduleStatisticsPage(
      setting: plan.overtime,
      today: householdToday(zone),
      held: reader.held,
      read: reader.read,
      onSave: writer?.setOvertime,
      out: ref.watch(pageOutProvider),
      name: name,
      // Whose shifts to count, an admin chooses, as in the web app.
      me: ScheduleMember(id: user.id, name: name),
      others: user.isAdmin
          ? [
              for (final member in members)
                if (member.id != user.id) member,
            ]
          : const [],
    );
  }
}

/// Which range the page reads.
enum StatisticsMode { current, months, custom }

/// The page of the evaluation: the choice of the range, the numbers of the
/// range read last, and the settings of overtime. Without [onSave] it
/// offers no settings, without [out] neither sharing nor printing.
class ScheduleStatisticsPage extends StatefulWidget {
  const ScheduleStatisticsPage({
    super.key,
    required this.setting,
    required this.today,
    required this.held,
    required this.read,
    this.onSave,
    this.out,
    this.name = '',
    this.me,
    this.others = const [],
  });

  final OvertimeSetting setting;
  final DateTime today;

  /// What the device holds of a person; the own where [person] is `null`.
  final Future<StatisticsSnapshot?> Function(int? person) held;

  /// Reads the days of a person; the own where [person] is `null`.
  final Future<StatisticsAnswer> Function(
    DateTime from,
    DateTime to,
    int? person,
  )
  read;
  final OvertimeSave? onSave;
  final PageOut? out;

  /// The own person, as the text and the sheet name them.
  final String name;

  /// The own person and the other members to choose from; with none, the
  /// page offers no choice.
  final ScheduleMember? me;
  final List<ScheduleMember> others;

  @override
  State<ScheduleStatisticsPage> createState() => _ScheduleStatisticsPageState();
}

class _ScheduleStatisticsPageState extends State<ScheduleStatisticsPage> {
  var _mode = StatisticsMode.current;
  late DateTime _monthFrom;
  late DateTime _monthTo;
  late DateTime _from;
  late DateTime _to;

  /// Whose shifts the page counts; `null` for the own.
  ScheduleMember? _person;

  /// The evaluation on the page: the one read last.
  StatisticsSnapshot? _shown;
  var _loading = false;
  ScheduleFailure? _failure;
  RangeFault? _fault;

  /// Counts the readings, so that an answer overtaken by a later choice
  /// is dropped.
  var _run = 0;

  /// Whether the evaluation is on its way out of the app.
  var _handing = false;

  DateTime get _thisMonth =>
      DateTime.utc(widget.today.year, widget.today.month);

  @override
  void initState() {
    super.initState();
    _monthFrom = _monthTo = _thisMonth;
    final month = monthRange(widget.today.year, widget.today.month);
    _from = month.from;
    _to = month.to;
    _load();
  }

  /// The first and the last day the choice names.
  ({DateTime from, DateTime to}) get _range => switch (_mode) {
    StatisticsMode.current => monthRange(_thisMonth.year, _thisMonth.month),
    StatisticsMode.months => (
      from: _monthFrom,
      to: monthRange(_monthTo.year, _monthTo.month).to,
    ),
    StatisticsMode.custom => (from: _from, to: _to),
  };

  Future<void> _load() async {
    final run = ++_run;
    final range = _range;
    final fault = rangeFault(range.from, range.to);
    if (fault != null) {
      setState(() {
        _fault = fault;
        _loading = false;
        _failure = null;
      });
      return;
    }
    setState(() {
      _fault = null;
      _loading = true;
      _failure = null;
    });
    final person = _person?.id;
    final answer = await widget.read(range.from, range.to, person);
    // What the device holds stands in for a range that could not be read,
    // but not for an account that may no longer see it.
    final lost =
        answer.failure == ScheduleFailure.noAccess ||
        answer.failure == ScheduleFailure.signedOut;
    final last = lost
        ? null
        : answer.snapshot ?? _shown ?? await widget.held(person);
    if (!mounted || run != _run) return;
    setState(() {
      _loading = false;
      _failure = answer.failure;
      _shown = last;
    });
  }

  void _choose(VoidCallback change) {
    setState(change);
    _load();
  }

  /// What overtime counts against: only the own, as the server names only
  /// the own weekly hours.
  OvertimeSetting get _setting =>
      _person == null ? widget.setting : const OvertimeSetting(enabled: false);

  /// The person the text and the sheet name.
  String get _name => _person?.name ?? widget.name;

  /// The months to choose from: two years back, one ahead.
  List<DateTime> get _months => [
    for (var offset = -24; offset <= 12; offset++)
      DateTime.utc(_thisMonth.year, _thisMonth.month + offset),
  ];

  Future<void> _pick(DateTime current, ValueChanged<DateTime> take) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(current.year, current.month, current.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(widget.today.year + 10, 12, 31),
    );
    if (picked == null) return;
    _choose(() => take(DateTime.utc(picked.year, picked.month, picked.day)));
  }

  Future<void> _settings() async {
    final save = widget.onSave;
    if (save == null) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) =>
          OvertimeSheet(setting: widget.setting, onSave: save),
    );
  }

  /// What the page shows in numbers now; `null` where it shows none.
  StatisticsReport? _told(AppLocalizations l) {
    final shown = _shown;
    if (_loading || _fault != null || shown == null) return null;
    final report = StatisticsReport.of(l, shown, _setting);
    return report.isEmpty ? null : report;
  }

  /// Gives the evaluation out with [give] and says so where that did not
  /// work; [noApp] is what to say where nothing on the device does it.
  Future<void> _hand(
    Future<OutOutcome> Function(PageOut out) give,
    String noApp,
  ) async {
    final out = widget.out;
    if (out == null || _handing) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    _handing = true;
    final outcome = await give(out);
    _handing = false;
    if (outcome == OutOutcome.done || !mounted) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            outcome == OutOutcome.noApp ? noApp : l.scheduleStatsOutFailed,
          ),
        ),
      );
  }

  Widget _month(String label, DateTime value, ValueChanged<DateTime> take) {
    final l = context.l10n;
    final months = _months;
    return DropdownButtonFormField<DateTime>(
      initialValue: months.contains(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final month in months)
          DropdownMenuItem(
            value: month,
            child: Text(DateFormat.yMMMM(l.localeName).format(month)),
          ),
      ],
      onChanged: (month) {
        if (month != null) _choose(() => take(month));
      },
    );
  }

  Widget _day(String label, DateTime value, ValueChanged<DateTime> take) {
    final l = context.l10n;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event_outlined),
      title: Text(label),
      subtitle: Text(scheduleDayText(l, value)),
      trailing: const Icon(Icons.edit_calendar_outlined),
      onTap: () => _pick(value, take),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final failure = _failure;
    final shown = _shown;
    final told = widget.out == null ? null : _told(l);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.scheduleStatsTitle),
        actions: [
          if (told != null && shown != null) ...[
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: l.scheduleStatsShare,
              onPressed: () => _hand(
                (out) => out.shareText(
                  statisticsReportText(l, told, name: _name),
                  subject: l.scheduleStatsDocTitle,
                ),
                l.scheduleStatsNoShare,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.print_outlined),
              tooltip: l.scheduleStatsPrint,
              onPressed: () => _hand(
                (out) => out.printHtml(
                  statisticsReportHtml(l, told, name: _name),
                  name: l.scheduleStatsDocName(
                    dayKey(shown.from),
                    dayKey(shown.to),
                  ),
                ),
                l.scheduleStatsNoPrint,
              ),
            ),
          ],
          if (widget.onSave != null && _person == null)
            IconButton(
              icon: const Icon(Icons.tune),
              tooltip: l.scheduleOvertimeTitle,
              onPressed: _settings,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (widget.me case final me? when widget.others.isNotEmpty) ...[
            SchedulePersonChoice(
              me: me,
              others: widget.others,
              chosen: _person,
              onChanged: (person) => _choose(() {
                _person = person;
                // What was shown is of the person before.
                _shown = null;
              }),
            ),
            const SizedBox(height: 12),
          ],
          DropdownButtonFormField<StatisticsMode>(
            initialValue: _mode,
            isExpanded: true,
            decoration: InputDecoration(labelText: l.scheduleStatsRange),
            items: [
              DropdownMenuItem(
                value: StatisticsMode.current,
                child: Text(l.scheduleStatsRangeCurrent),
              ),
              DropdownMenuItem(
                value: StatisticsMode.months,
                child: Text(l.scheduleStatsRangeMonths),
              ),
              DropdownMenuItem(
                value: StatisticsMode.custom,
                child: Text(l.scheduleStatsRangeCustom),
              ),
            ],
            onChanged: (mode) {
              if (mode != null && mode != _mode) _choose(() => _mode = mode);
            },
          ),
          if (_mode == StatisticsMode.months) ...[
            const SizedBox(height: 12),
            _month(
              l.scheduleStatsMonthFrom,
              _monthFrom,
              (month) => _monthFrom = month,
            ),
            const SizedBox(height: 12),
            _month(
              l.scheduleStatsMonthTo,
              _monthTo,
              (month) => _monthTo = month,
            ),
          ],
          if (_mode == StatisticsMode.custom) ...[
            _day(l.scheduleFrom, _from, (day) => _from = day),
            _day(l.scheduleTo, _to, (day) => _to = day),
          ],
          const SizedBox(height: 16),
          if (_fault case final fault?)
            Semantics(
              liveRegion: true,
              child: Text(
                fault == RangeFault.reversed
                    ? l.scheduleStatsInvalidRange
                    : l.scheduleStatsTooLong(statisticsMaxDays),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            )
          else if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            if (failure != null) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  statisticsFailureText(l, failure),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  icon: const Icon(Icons.refresh),
                  label: Text(l.retry),
                  onPressed: _load,
                ),
              ),
              if (shown != null) ...[
                const Divider(),
                Text(
                  l.scheduleStatsLast,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ],
            if (shown != null)
              StatisticsResults(snapshot: shown, setting: _setting),
          ],
        ],
      ),
    );
  }
}

/// The numbers of one range: its days, the totals, and the kinds of shift
/// by count and by hours.
class StatisticsResults extends StatelessWidget {
  const StatisticsResults({
    super.key,
    required this.snapshot,
    required this.setting,
  });

  final StatisticsSnapshot snapshot;
  final OvertimeSetting setting;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final report = StatisticsReport.of(l, snapshot, setting);
    // A node of its own: else a screen reader hears it with the hints of
    // the lists below.
    final period = Semantics(
      container: true,
      child: Text(
        report.period,
        style: theme.textTheme.bodyMedium?.copyWith(color: muted),
      ),
    );
    if (report.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          period,
          const SizedBox(height: 24),
          EmptyState(
            icon: Icons.bar_chart_outlined,
            title: l.scheduleStatsEmpty,
          ),
        ],
      );
    }
    final plain = [
      for (final metric in report.metrics)
        if (!metric.warning) metric,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        period,
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, metric) in plain.indexed) ...[
                if (index > 0) const SizedBox(width: 8),
                Expanded(child: _Metric(metric)),
              ],
            ],
          ),
        ),
        for (final metric in report.metrics)
          if (metric.warning) ...[const SizedBox(height: 8), _Metric(metric)],
        for (final section in report.sections) ...[
          const SizedBox(height: 20),
          _Section(section),
        ],
      ],
    );
  }
}

/// One number of the evaluation with what it counts.
class _Metric extends StatelessWidget {
  const _Metric(this.metric);

  final ReportMetric metric;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final warning = metric.warning;
    final ink = warning ? scheme.onErrorContainer : scheme.onSurface;
    return Semantics(
      container: true,
      label: '${metric.label}: ${metric.value}, ${metric.note}',
      child: ExcludeSemantics(
        child: Card(
          margin: EdgeInsets.zero,
          color: warning ? scheme.errorContainer : null,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  metric.label,
                  style: theme.textTheme.labelLarge?.copyWith(color: ink),
                ),
                const SizedBox(height: 4),
                Text(
                  metric.value,
                  style: theme.textTheme.headlineMedium?.copyWith(color: ink),
                ),
                const SizedBox(height: 4),
                Text(
                  metric.note,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: warning ? ink : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The kinds of shift under one heading, each with a bar that compares it
/// with the largest of the list.
class _Section extends StatelessWidget {
  const _Section(this.section);

  final ReportSection section;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final rows = section.rows;
    final empty = section.empty;
    final largest = rows.fold(1, (max, row) => row.size > max ? row.size : max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          header: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(section.title, style: theme.textTheme.titleMedium),
              Text(
                section.hint,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty && empty != null)
          Semantics(
            container: true,
            child: Text(empty, style: TextStyle(color: muted)),
          ),
        for (final row in rows)
          Semantics(
            container: true,
            label: l.scheduleStatsRow(row.name, row.value),
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(row.name)),
                        const SizedBox(width: 12),
                        Text(row.value, style: theme.textTheme.titleSmall),
                      ],
                    ),
                    const SizedBox(height: 4),
                    _Bar(
                      // A floor keeps the smallest bar visible.
                      share: (row.size / largest).clamp(0.03, 1.0),
                      color: parseHexColor(
                        row.color ?? '',
                        fallback: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.share, required this.color});

  final double share;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(context).colorScheme.surfaceContainerHighest;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: Container(
        height: 8,
        color: track,
        alignment: AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
          widthFactor: share,
          child: Container(color: color),
        ),
      ),
    );
  }
}

/// Asks whether overtime is marked and against how many hours a week, and
/// saves what was changed.
class OvertimeSheet extends StatefulWidget {
  const OvertimeSheet({super.key, required this.setting, required this.onSave});

  final OvertimeSetting setting;
  final OvertimeSave onSave;

  @override
  State<OvertimeSheet> createState() => _OvertimeSheetState();
}

class _OvertimeSheetState extends State<OvertimeSheet> {
  late var _enabled = widget.setting.enabled;
  late final _hours = TextEditingController(text: '${widget.setting.hours}');
  var _busy = false;
  String? _fault;
  String? _error;

  @override
  void dispose() {
    _hours.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = context.l10n;
    final navigator = Navigator.of(context);
    // With the marking off the hours cannot be changed and are not looked at.
    final hours = _enabled ? parseWeeklyHours(_hours.text) : null;
    if (_enabled && hours == null) {
      setState(
        () =>
            _fault = l.scheduleWeeklyHoursFault(weeklyHoursMin, weeklyHoursMax),
      );
      return;
    }
    final newHours = hours != null && hours != widget.setting.hours
        ? hours
        : null;
    final newSwitch = _enabled != widget.setting.enabled ? _enabled : null;
    if (newHours == null && newSwitch == null) {
      navigator.pop();
      return;
    }
    setState(() {
      _busy = true;
      _fault = null;
      _error = null;
    });
    final failure = await widget.onSave(
      weeklyHours: newHours,
      enabled: newSwitch,
    );
    if (!mounted) return;
    // The sign-in screen says itself why it shows.
    if (failure == null || failure == SettingFailure.signedOut) {
      navigator.pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = l.settingFailure(failure.name);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              l.scheduleStatsOvertime,
              style: theme.textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.scheduleOvertimeTrack),
            subtitle: Text(l.scheduleOvertimeTrackHint),
            value: _enabled,
            onChanged: _busy
                ? null
                : (value) => setState(() {
                    _enabled = value;
                    _fault = null;
                  }),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _hours,
            enabled: _enabled && !_busy,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l.scheduleWeeklyHours,
              helperText: l.scheduleWeeklyHoursHint,
              helperMaxLines: 4,
              errorText: _fault,
              errorMaxLines: 3,
            ),
            onChanged: (_) {
              if (_fault != null) setState(() => _fault = null);
            },
          ),
          if (_error case final error?) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l.save),
          ),
        ],
      ),
    );
  }
}
