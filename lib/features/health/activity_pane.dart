import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/health/activities.dart';
import '../../core/health/health.dart';
import '../../core/health/health_failure.dart';
import '../../core/icons/lucide.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'health_person.dart';

/// Reads and files activities; `null` while nobody is signed in.
final activityClientProvider = Provider<ActivityClient?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return ActivityClient(
    api: api,
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
  );
});

/// What the form for an activity gets.
class ActivityFormArgs {
  const ActivityFormArgs({required this.now, this.forUser, this.activity});

  /// What the clock of the household shows; a new activity starts there.
  final DateTime now;

  /// The person a new activity is for, where it is not the account.
  final int? forUser;

  /// The activity to change; `null` for a new one.
  final Activity? activity;
}

enum ActivityOutcome { saved, deleted, gone }

/// What the form answers when it closes after a change: for a new activity
/// also its day, so that the page can show its week.
class ActivityFormResult {
  const ActivityFormResult(this.outcome, {this.day});

  final ActivityOutcome outcome;
  final DateTime? day;
}

/// The kind of an activity in words; one the web app does not offer as it
/// was written.
String activityTypeLabel(AppLocalizations l, String type) => switch (type) {
  'running' => l.healthActTypeRunning,
  'cycling' => l.healthActTypeCycling,
  'swimming' => l.healthActTypeSwimming,
  'strength' => l.healthActTypeStrength,
  'yoga' => l.healthActTypeYoga,
  'walking' => l.healthActTypeWalking,
  'other' => l.healthActTypeOther,
  _ => type,
};

/// The Lucide icon of the kind, as in the web app.
String activityIcon(String type) => switch (type) {
  'running' => 'footprints',
  'cycling' => 'bike',
  'swimming' => 'waves',
  'strength' => 'dumbbell',
  'yoga' => 'flower',
  'walking' => 'move',
  _ => 'activity',
};

/// The three steps of the web app; any other text as it was written.
String activityIntensityLabel(AppLocalizations l, String value) =>
    switch (value.toLowerCase()) {
      'low' => l.healthActIntensityLow,
      'moderate' => l.healthActIntensityModerate,
      'high' => l.healthActIntensityHigh,
      _ => value,
    };

/// A number with at most one digit after the point, as the web app shows it.
String activityNumber(AppLocalizations l, num value) =>
    NumberFormat('#,##0.#', numberLocale(l.localeName)).format(value);

/// The day, without the year in the current one, and the time where there
/// is one.
String activityWhen(AppLocalizations l, Activity activity, DateTime today) {
  final at = activity.performedAt;
  final day = at.year == today.year ? numericDayMonth(at) : numericDate(at);
  return activity.hasTime ? '$day · ${clockText(at, l.localeName)}' : day;
}

/// Duration, distance, calories and intensity, where they are given.
String activityDetails(AppLocalizations l, Activity activity) => [
  if (activity.durationMin case final num value)
    l.healthActMin(activityNumber(l, value)),
  if (activity.distanceKm case final num value)
    l.healthActKm(activityNumber(l, value)),
  if (activity.calories case final num value)
    l.healthActKcal(activityNumber(l, value)),
  if (activity.intensity case final String value)
    activityIntensityLabel(l, value),
].join(' · ');

/// The part "Aktivität" of the health page: a week of a person with its
/// sums, the minutes per day and what was done. Only with a connection.
class ActivityPane extends ConsumerStatefulWidget {
  const ActivityPane({
    super.key,
    required this.userId,
    required this.access,
    required this.now,
    this.cared = const {},
    this.names = const {},
  });

  final int? userId;
  final String access;

  /// What the clock of the household shows.
  final DateTime now;
  final Set<int> cared;
  final Map<int, String> names;

  @override
  ConsumerState<ActivityPane> createState() => _ActivityPaneState();
}

class _ActivityPaneState extends ConsumerState<ActivityPane> {
  late DateTime _week = weekStart(widget.now);
  List<Activity>? _rows;
  HealthFailure? _failed;
  var _round = 0;

  int? get _person => healthPersonOf(
    ref.read(healthPersonProvider),
    widget.userId,
    widget.names,
  );

  bool get _mayWrite => mayWriteHealthOf(
    _person,
    userId: widget.userId,
    access: widget.access,
    cared: widget.cared,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Reads the week shown. Sets nothing before the sign-in is there, so
  /// that it may run from [initState].
  Future<void> _load() async {
    final round = ++_round;
    await ref.read(authProvider.future);
    if (!mounted) return;
    final client = ref.read(activityClientProvider);
    final person = _person;
    final week = _week;
    List<Activity>? rows;
    HealthFailure? failed;
    if (client == null || person == null) {
      failed = HealthFailure.signedOut;
    } else {
      try {
        rows = await client.read(
          person,
          week,
          DateTime(week.year, week.month, week.day + 6),
        );
      } on ActivityException catch (e) {
        failed = e.failure;
      }
    }
    if (!mounted || round != _round) return;
    setState(() {
      _rows = rows;
      _failed = failed;
    });
  }

  void _reload({DateTime? week}) {
    setState(() {
      if (week != null) _week = week;
      _rows = null;
      _failed = null;
    });
    _load();
  }

  void _step(int weeks) =>
      _reload(week: DateTime(_week.year, _week.month, _week.day + 7 * weeks));

  Future<void> _open([Activity? activity]) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final person = _person;
    final result = await context.push<ActivityFormResult>(
      activity == null
          ? '/more/health/activities/new'
          : '/more/health/activities/edit',
      extra: ActivityFormArgs(
        now: widget.now,
        forUser: person == widget.userId ? null : person,
        activity: activity,
      ),
    );
    if (result == null || !mounted) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(switch (result.outcome) {
            ActivityOutcome.saved => l.healthActSaved,
            ActivityOutcome.deleted => l.healthActDeleted,
            ActivityOutcome.gone => l.healthFailGone,
          }),
        ),
      );
    final day = result.day;
    _reload(week: day == null ? null : weekStart(day));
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
    final rows = _rows;
    final failed = _failed;
    final sunday = DateTime(_week.year, _week.month, _week.day + 6);
    String day(DateTime d) =>
        d.year == widget.now.year ? numericDayMonth(d) : numericDate(d);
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
            _reload(week: weekStart(widget.now));
          },
        ),
        if (rows != null && _mayWrite)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                key: const ValueKey('activity add'),
                onPressed: () => _open(),
                icon: const Icon(Icons.add),
                label: Text(l.healthActAdd),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('activity previous week'),
                tooltip: l.healthActPrevWeek,
                onPressed: () => _step(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  l.healthActWeekRange(day(_week), day(sunday)),
                  key: const ValueKey('activity week'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                key: const ValueKey('activity next week'),
                tooltip: l.healthActNextWeek,
                onPressed: () => _step(1),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        if (failed != null)
          HealthLoadFailed(
            failure: failed,
            fallback: l.healthActLoadError,
            onRetry: _reload,
          )
        else if (rows == null)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          ..._content(context, rows),
      ],
    );
  }

  List<Widget> _content(BuildContext context, List<Activity> rows) {
    final l = context.l10n;
    final week = activityWeek(rows, _week);
    if (week.count == 0) {
      return [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            l.healthActNoData,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ];
    }
    final today = DateTime(widget.now.year, widget.now.month, widget.now.day);
    final todayIndex = today.difference(_week).inDays;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: Column(
          children: [
            Row(
              children: [
                _Total(label: l.healthActTotalCount, value: '${week.count}'),
                const SizedBox(width: 8),
                _Total(
                  label: l.healthActTotalDuration,
                  value: l.healthActMin(activityNumber(l, week.totalMinutes)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _Total(
                  label: l.healthActTotalDistance,
                  value: l.healthActKm(activityNumber(l, week.distanceKm)),
                ),
                const SizedBox(width: 8),
                _Total(
                  label: l.healthActTotalCalories,
                  value: l.healthActKcal(activityNumber(l, week.calories)),
                ),
              ],
            ),
          ],
        ),
      ),
      if (week.totalMinutes > 0)
        _WeekBars(
          minutes: week.minutes,
          today: todayIndex >= 0 && todayIndex < 7 ? todayIndex : null,
        ),
      SectionHeader(l.healthActLogTitle),
      for (final activity in rows)
        _ActivityTile(
          activity: activity,
          today: today,
          onTap: _mayWrite ? () => _open(activity) : null,
        ),
    ];
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Card.filled(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(value, style: theme.textTheme.titleMedium),
            ],
          ),
        ),
      ),
    );
  }
}

/// The minutes of each day of the week as bars, Monday first; only today
/// carries its number.
class _WeekBars extends StatelessWidget {
  const _WeekBars({required this.minutes, this.today});

  final List<num> minutes;
  final int? today;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final days = [
      l.healthActMon,
      l.healthActTue,
      l.healthActWed,
      l.healthActThu,
      l.healthActFri,
      l.healthActSat,
      l.healthActSun,
    ];
    final largest = minutes.fold<num>(0, (a, b) => b > a ? b : a);
    const tallest = 96.0;
    return Semantics(
      container: true,
      label: l.healthActChartTitle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Semantics(
                  label: l.healthActDayMinutes(
                    days[i],
                    l.healthActMin(activityNumber(l, minutes[i])),
                  ),
                  child: ExcludeSemantics(
                    child: Column(
                      key: ValueKey('activity bar $i'),
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (i == today && minutes[i] > 0)
                          Text(
                            l.healthActMin(activityNumber(l, minutes[i])),
                            style: theme.textTheme.labelSmall,
                          ),
                        const SizedBox(height: 4),
                        Container(
                          height: largest > 0 && minutes[i] > 0
                              ? (tallest * minutes[i] / largest).clamp(
                                  3.0,
                                  tallest,
                                )
                              : 0,
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            color: i == today
                                ? scheme.primary
                                : scheme.primary.withValues(alpha: 0.45),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          days[i],
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: i == today ? FontWeight.w700 : null,
                            color: i == today
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({
    required this.activity,
    required this.today,
    this.onTap,
  });

  final Activity activity;
  final DateTime today;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final details = activityDetails(l, activity);
    final lines = [
      activityWhen(l, activity, today),
      if (details.isNotEmpty) details,
      ?activity.note,
    ];
    return ListTile(
      key: ValueKey('activity ${activity.id}'),
      leading: LucideIcon(activityIcon(activity.type), size: 24),
      title: Text(activityTypeLabel(l, activity.type)),
      subtitle: Text(lines.join('\n')),
      isThreeLine: lines.length > 2,
      trailing: onTap == null ? null : const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
