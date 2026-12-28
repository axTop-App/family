import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/health/health.dart';
import '../../core/health/health_failure.dart';
import '../../core/health/vital_trends.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/trend_chart.dart';
import '../../l10n/app_localizations.dart';
import 'health_providers.dart';

final vitalTrendClientProvider = Provider<VitalTrendClient?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return VitalTrendClient(
    api: api,
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
  );
});

/// A mean of [type] in words, rounded as a person reads it.
String trendValueText(
  AppLocalizations l,
  String type,
  num value, {
  num? value2,
  String? unit,
}) {
  num round(num v) => type == 'bp' ? v.round() : (v * 10).round() / 10;
  return vitalValueText(
    l,
    Vital(
      id: 0,
      type: type,
      measuredAt: DateTime.utc(2000),
      value: type == 'sleep' ? value : round(value),
      value2: value2 == null ? null : round(value2),
      unit: unit,
    ),
  );
}

/// The course of one kind of measurement: week, month or year, from the
/// server, or from what the device holds when there is no connection.
class VitalTrendSheet extends ConsumerStatefulWidget {
  const VitalTrendSheet({
    super.key,
    required this.type,
    required this.vitals,
    required this.today,
    this.userId,
    this.names = const {},
  });

  final String type;

  /// What the device holds of [type], of everybody it shows.
  final List<Vital> vitals;
  final DateTime today;

  /// The account's own.
  final int? userId;
  final Map<int, String> names;

  @override
  ConsumerState<VitalTrendSheet> createState() => _VitalTrendSheetState();
}

class _VitalTrendSheetState extends ConsumerState<VitalTrendSheet> {
  var _range = TrendRange.month;
  late DateTime _anchor = widget.today;
  late int? _person = _persons.contains(widget.userId)
      ? widget.userId
      : _persons.firstOrNull;
  List<Vital>? _loaded;
  HealthFailure? _failure;
  var _loading = false;
  var _ask = 0;

  /// Whose values the device holds of the kind, the account's first.
  List<int> get _persons {
    final ids = {
      for (final vital in widget.vitals)
        if (vital.type == widget.type) ?vital.userId,
    }.toList();
    ids.sort((a, b) {
      if (a == widget.userId) return -1;
      if (b == widget.userId) return 1;
      return (widget.names[a] ?? '').compareTo(widget.names[b] ?? '');
    });
    return ids;
  }

  int get _firstWeekday =>
      ref.read(householdFormatsProvider).value?.firstWeekday ??
      householdFormats.firstWeekday;

  TrendPeriod get _period =>
      trendPeriod(_range, _anchor, widget.today, _firstWeekday);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final person = _person;
    if (person == null) return;
    final ask = ++_ask;
    final period = _period;
    setState(() => _loading = true);
    await ref.read(authProvider.future);
    final client = ref.read(vitalTrendClientProvider);
    try {
      if (client == null) {
        throw const VitalTrendException(HealthFailure.offline);
      }
      final rows = await client.vitals(
        person,
        widget.type,
        period.from,
        period.to,
      );
      if (!mounted || ask != _ask) return;
      setState(() {
        _loaded = rows;
        _failure = null;
        _loading = false;
      });
    } on VitalTrendException catch (e) {
      if (!mounted || ask != _ask) return;
      setState(() {
        _loaded = null;
        _failure = e.failure;
        _loading = false;
      });
    }
  }

  void _show({TrendRange? range, DateTime? anchor, int? person}) {
    setState(() {
      if (range != null) {
        _range = range;
        _anchor = widget.today;
      }
      if (anchor != null) _anchor = anchor;
      if (person != null) _person = person;
      _loaded = null;
    });
    _load();
  }

  String _periodText(AppLocalizations l, TrendPeriod period) {
    final locale = l.localeName;
    if (_range == TrendRange.year) return '${period.from.year}';
    if (_range == TrendRange.day) {
      return DateFormat.yMMMEd(locale).format(period.from);
    }
    final rolling = isRollingTrend(
      _range,
      _anchor,
      widget.today,
      _firstWeekday,
    );
    if (_range == TrendRange.month && !rolling) {
      return DateFormat.yMMMM(locale).format(period.from);
    }
    final sameYear = period.from.year == period.to.year;
    final from = sameYear
        ? DateFormat.MMMd(locale).format(period.from)
        : DateFormat.yMMMd(locale).format(period.from);
    return l.healthActWeekRange(
      from,
      DateFormat.yMMMd(locale).format(period.to),
    );
  }

  String _bucketText(AppLocalizations l, TrendBucket bucket) => bucket.month
      ? DateFormat.yMMMM(l.localeName).format(bucket.day)
      : DateFormat.MMMEd(l.localeName).format(bucket.day);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final period = _period;
    final person = _person;
    final rows =
        _loaded ??
        [
          for (final vital in widget.vitals)
            if (vital.type == widget.type && vital.userId == person) vital,
        ];
    final series = vitalSeries(rows, widget.type, period);
    final shown = [
      for (final point in series.points)
        if (point.value != null) point,
    ];
    final span = period.to.difference(period.from).inDays;
    double at(TrendBucket bucket) =>
        span == 0 ? 0.5 : bucket.day.difference(period.from).inDays / span;
    final bp = widget.type == 'bp';
    final byDay = _range == TrendRange.day;
    final unit = series.unit;
    String text(num value, {num? value2}) =>
        trendValueText(l, widget.type, value, value2: value2, unit: unit);
    final synced = DateTime.utc(
      widget.today.year,
      widget.today.month,
      widget.today.day - healthVitalDays,
    );
    final failure = _failure;
    final persons = _persons;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.vitalTrendHeading(vitalTypeName(l, widget.type)),
              style: theme.textTheme.titleLarge,
            ),
            if (persons.length > 1) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final id in persons)
                    ChoiceChip(
                      key: ValueKey('vital trend person $id'),
                      label: Text(widget.names[id] ?? '$id'),
                      selected: id == person,
                      onSelected: (_) => _show(person: id),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            SegmentedButton<TrendRange>(
              key: const ValueKey('vital trend range'),
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: TrendRange.day,
                  label: Text(l.vitalTrendDay),
                ),
                ButtonSegment(
                  value: TrendRange.week,
                  label: Text(l.vitalTrendWeek),
                ),
                ButtonSegment(
                  value: TrendRange.month,
                  label: Text(l.vitalTrendMonth),
                ),
                ButtonSegment(
                  value: TrendRange.year,
                  label: Text(l.vitalTrendYear),
                ),
              ],
              selected: {_range},
              onSelectionChanged: (chosen) => _show(range: chosen.single),
            ),
            Row(
              children: [
                IconButton(
                  key: const ValueKey('vital trend previous'),
                  tooltip: l.vitalTrendPrevious,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _show(
                    anchor: stepTrendAnchor(
                      _range,
                      _anchor,
                      -1,
                      widget.today,
                      _firstWeekday,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    _periodText(l, period),
                    key: const ValueKey('vital trend period'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  key: const ValueKey('vital trend next'),
                  tooltip: l.vitalTrendNext,
                  icon: const Icon(Icons.chevron_right),
                  onPressed:
                      trendHasNext(_range, _anchor, widget.today, _firstWeekday)
                      ? () => _show(
                          anchor: stepTrendAnchor(
                            _range,
                            _anchor,
                            1,
                            widget.today,
                            _firstWeekday,
                          ),
                        )
                      : null,
                ),
              ],
            ),
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            const SizedBox(height: 8),
            if (!series.hasData)
              Text(
                l.vitalTrendNoData,
                key: const ValueKey('vital trend empty'),
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              )
            else if (byDay)
              // A day has no course: its measurements stand below.
              const SizedBox.shrink()
            else if (!series.enough)
              Text(
                l.vitalTrendSparse,
                key: const ValueKey('vital trend sparse'),
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              )
            else ...[
              if (bp)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    l.vitalTrendBars,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              TrendChart(
                key: const ValueKey('vital trend chart'),
                bars: bp,
                domain: widget.type == 'mood' ? (1, 5) : null,
                start: _bucketText(l, period.buckets.first),
                end: _bucketText(l, period.buckets.last),
                label: (value) => healthNumber(l, value),
                points: [
                  for (final point in shown)
                    TrendChartPoint(
                      at: at(point.bucket),
                      value: point.value!.mean,
                      low: point.value!.low,
                      high: point.value!.high,
                      value2: point.value2?.mean,
                    ),
                ],
              ),
              if (unit != null && unit.isNotEmpty)
                Text(unit, style: theme.textTheme.bodySmall),
            ],
            if (failure == HealthFailure.offline ||
                failure == HealthFailure.unanswered) ...[
              if (period.from.isBefore(synced))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    l.vitalTrendOffline,
                    key: const ValueKey('vital trend offline'),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ] else if (failure != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${l.vitalTrendFailed} ${healthFailureText(l, failure)}',
                        key: const ValueKey('vital trend failed'),
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    TextButton(onPressed: _load, child: Text(l.retry)),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (byDay)
                    for (final reading in dayReadings(
                      rows,
                      widget.type,
                      period.from,
                      unit,
                    ))
                      ListTile(
                        key: ValueKey(
                          'vital trend at ${reading.at.toIso8601String()}',
                        ),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(clockText(reading.at, l.localeName)),
                        trailing: Text(
                          text(reading.value, value2: reading.value2),
                        ),
                      )
                  else
                    for (final point in shown.reversed)
                      ListTile(
                        key: ValueKey('vital trend ${point.bucket.key}'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(_bucketText(l, point.bucket)),
                        subtitle: Text(
                          !bp && point.value!.low != point.value!.high
                              ? l.vitalTrendSpread(
                                  point.count,
                                  text(point.value!.low),
                                  text(point.value!.high),
                                )
                              : l.vitalTrendCount(point.count),
                        ),
                        trailing: Text(
                          text(point.value!.mean, value2: point.value2?.mean),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
