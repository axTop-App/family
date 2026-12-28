import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/health/cycle.dart';
import '../../core/health/health_failure.dart';
import '../../core/widgets/common.dart';
import '../../core/health/cycle_forecast.dart';
import '../../core/health/cycle_trends.dart';
import 'cycle_day_form.dart';
import 'cycle_hero.dart';
import 'cycle_parts.dart';
import 'cycle_period_form.dart';
import 'cycle_settings_form.dart';
import 'cycle_trends_view.dart';
import 'health_export_screen.dart' show shareHealthExport;
import 'health_person.dart';
import 'health_providers.dart';

const _undoTime = Duration(seconds: 5);

/// "Zyklus": today's buttons, the month and the periods of a person.
class CyclePane extends ConsumerStatefulWidget {
  const CyclePane({
    super.key,
    required this.userId,
    required this.access,
    required this.today,
    this.names = const {},
  });

  final int? userId;
  final String access;

  /// The household's today.
  final DateTime today;
  final Map<int, String> names;

  @override
  ConsumerState<CyclePane> createState() => _CyclePaneState();
}

class _CyclePaneState extends ConsumerState<CyclePane> {
  List<CyclePeriod>? _periods;
  List<CycleDay> _days = const [];
  var _settings = const CycleSettings();
  HealthFailure? _failed;
  var _round = 0;
  var _busy = false;

  /// The symptom picked in the pattern under the month.
  String? _patternSymptom;
  late DateTime _month = widget.today;

  /// Periods and days deleted, kept from sight while they may be undone.
  final _hiddenPeriods = <int>{};
  final _hiddenDays = <int>{};

  int? get _person => healthPersonOf(
    ref.read(healthPersonProvider),
    widget.userId,
    widget.names,
  );

  bool get _own => _person != null && _person == widget.userId;

  /// The cycle is only ever the person's own to write, never a cared-for
  /// person's.
  bool get _mayWrite => _own && widget.access == 'write';

  var _exporting = false;

  /// Shares the periods of the person shown as the web app's CSV file.
  Future<void> _export() async {
    final person = _person;
    if (person == null || _exporting) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      final said = await shareHealthExport(ref, l, 'cycle', person: person);
      if (said != null) {
        messenger
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(said)));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String get _today => cycleKey(
    DateTime.utc(widget.today.year, widget.today.month, widget.today.day),
  );

  List<CyclePeriod> get _shownPeriods => [
    for (final period in _periods ?? const <CyclePeriod>[])
      if (!_hiddenPeriods.contains(period.id)) period,
  ];

  List<CycleDay> get _shownDays => [
    for (final day in _days)
      if (!_hiddenDays.contains(day.id)) day,
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Sets nothing before the sign-in is there, so that it may run from
  /// [initState].
  Future<void> _load() async {
    final round = ++_round;
    await ref.read(authProvider.future);
    if (!mounted) return;
    final client = ref.read(cycleClientProvider);
    final person = _person;
    final own = _own;
    List<CyclePeriod>? periods;
    var days = const <CycleDay>[];
    var settings = const CycleSettings();
    HealthFailure? failed;
    // Each read holds its own failure, so that all three run at once.
    Future<T?> held<T>(Future<T> read) async {
      try {
        return await read;
      } on CycleException catch (e) {
        failed ??= e.failure;
        return null;
      }
    }

    if (client == null || person == null) {
      failed = HealthFailure.signedOut;
    } else {
      final (read, logged, set) = await (
        held(client.periods(person)),
        held(client.days(person)),
        own ? held(client.settings()) : Future.value(const CycleSettings()),
      ).wait;
      if (failed == null) {
        periods = read;
        days = logged ?? const [];
        settings = set ?? const CycleSettings();
      }
    }
    if (!mounted || round != _round) return;
    setState(() {
      _periods = periods;
      _days = days;
      _settings = settings;
      _failed = failed;
    });
  }

  void _reload() {
    setState(() {
      _periods = null;
      _days = const [];
      _failed = null;
    });
    _load();
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// "Periode gestartet" or "Periode beendet", for today.
  Future<void> _quick(CyclePeriod? open) async {
    final client = ref.read(cycleClientProvider);
    if (client == null || _busy) return;
    final l = context.l10n;
    setState(() => _busy = true);
    String? said;
    try {
      if (open == null) {
        await client.addPeriod(
          start: _today,
          visibility: _settings.defaultVisibility,
        );
        said = l.cycleTodayStartedToast;
      } else {
        await client.changePeriod(open, {'end_date': _today});
        said = l.cycleTodayEndedToast;
      }
    } on CycleException catch (e) {
      said = healthFailureText(l, e.failure);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _month = widget.today;
    });
    _say(said);
    await _load();
  }

  Future<void> _openPeriod([CyclePeriod? period]) async {
    final outcome = await context.push<CycleOutcome>(
      '/more/health/cycle/period',
      extra: CyclePeriodArgs(
        today: _today,
        periods: _shownPeriods,
        defaultVisibility: _settings.defaultVisibility,
        period: period,
      ),
    );
    if (!mounted || outcome == null) return;
    if (outcome == CycleOutcome.delete && period != null) {
      _deleteLater(
        hidden: _hiddenPeriods,
        id: period.id,
        said: context.l10n.cyclePeriodDeleted,
        delete: (client) => client.deletePeriod(period),
      );
      return;
    }
    _settled(outcome);
  }

  Future<void> _openDay(String date) async {
    final day = _shownDays.where((d) => d.date == date).firstOrNull;
    final outcome = await context.push<CycleOutcome>(
      '/more/health/cycle/day',
      extra: CycleDayArgs(
        date: date,
        defaultVisibility: _settings.defaultVisibility,
        day: day,
      ),
    );
    if (!mounted || outcome == null) return;
    if (outcome == CycleOutcome.delete && day != null) {
      _deleteLater(
        hidden: _hiddenDays,
        id: day.id,
        said: context.l10n.cycleLogDeleted,
        delete: (client) => client.deleteDay(day),
      );
      return;
    }
    _settled(outcome);
  }

  void _settled(CycleOutcome outcome) {
    final l = context.l10n;
    _say(outcome == CycleOutcome.gone ? l.healthFailGone : l.cycleSaved);
    _load();
  }

  /// Hides the entry and deletes it once the time to undo is over.
  void _deleteLater({
    required Set<int> hidden,
    required int id,
    required String said,
    required Future<void> Function(CycleClient client) delete,
  }) {
    final client = ref.read(cycleClientProvider);
    if (client == null) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => hidden.add(id));
    var settled = false;
    late final ScaffoldFeatureController<SnackBar, SnackBarClosedReason> bar;
    Future<void> commit() async {
      if (settled) return;
      settled = true;
      bar.close();
      String? failed;
      try {
        await delete(client);
      } on CycleException catch (e) {
        failed = healthFailureText(l, e.failure);
      }
      if (!mounted) return;
      setState(() => hidden.remove(id));
      if (failed != null) _say(failed);
      await _load();
    }

    final clock = Timer(_undoTime, commit);
    messenger.clearSnackBars();
    bar = messenger.showSnackBar(
      SnackBar(
        content: Text(said),
        persist: false,
        duration: _undoTime,
        action: SnackBarAction(
          label: l.undo,
          onPressed: () {
            if (settled) return;
            settled = true;
            clock.cancel();
            if (mounted) setState(() => hidden.remove(id));
          },
        ),
      ),
    );
  }

  Future<void> _openSettings(CycleStats stats) async {
    final saved = await context.push<bool>(
      '/more/health/cycle/settings',
      extra: CycleSettingsArgs(
        settings: _settings,
        stats: stats,
        today: _today,
      ),
    );
    if (!mounted) return;
    // Setting all entries' visibility changes them without saving.
    if (saved == true) _say(context.l10n.cycleSettingsSaved);
    await _load();
  }

  Future<void> _openImport() async {
    final done = await context.push<({int imported, int skipped})>(
      '/more/health/cycle/import',
    );
    if (done == null || !mounted) return;
    _say(
      context.l10n.cycleImportResultToast(
        '${done.imported}',
        '${done.skipped}',
      ),
    );
    await _load();
  }

  /// "Heute": the hint once the period is due, and with the right to
  /// write the buttons.
  Widget _todayCard(CyclePeriod? open, String? hint) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          key: const ValueKey('cycle today'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.cycleTodayTitle, style: theme.textTheme.titleMedium),
            if (hint != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(hint, key: const ValueKey('cycle today hint')),
              ),
            if (_mayWrite) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (open == null)
                    FilledButton.tonalIcon(
                      key: const ValueKey('cycle start'),
                      onPressed: _busy ? null : () => _quick(null),
                      icon: const Icon(Icons.water_drop_outlined),
                      label: Text(l.cycleTodayStartPeriod),
                    )
                  else
                    FilledButton.tonalIcon(
                      key: const ValueKey('cycle end'),
                      onPressed: _busy ? null : () => _quick(open),
                      icon: const Icon(Icons.check),
                      label: Text(l.cycleTodayEndPeriod),
                    ),
                  OutlinedButton.icon(
                    key: const ValueKey('cycle log today'),
                    onPressed: _busy ? null : () => _openDay(_today),
                    icon: const Icon(Icons.edit_note),
                    label: Text(l.cycleTodayLogDay),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // The part is one child of a list: without this a screen reader reads
  // every text of it as one node, before its buttons.
  @override
  Widget build(BuildContext context) =>
      Semantics(explicitChildNodes: true, child: _build(context));

  Widget _build(BuildContext context) {
    final l = context.l10n;
    ref.watch(healthPersonProvider);
    final failed = _failed;
    final periods = _shownPeriods;
    final days = _shownDays;
    final loaded = _periods != null;
    // Another's cycle is reckoned with the usual settings, as in the web
    // app: the server gives only the account's own.
    final reckoning = _own ? _settings : const CycleSettings();
    final plan = CycleCalendarPlan(
      periods: periods,
      days: days,
      settings: reckoning,
      today: _today,
    );
    final forecast = plan.forecast;
    final avgPeriod = forecast.stats.avgPeriod;
    final pregnant = forecast.isPregnant;
    final open = cycleOpenPeriod(periods, _today);
    // The PMS window and the hints only in the own cycle: the settings and
    // the opt-out belong to the person whose cycle it is.
    final signs = _own && loaded
        ? CycleSigns.of(days, periods, reckoning, _today)
        : null;
    final hint = _own
        ? cycleTodayHint(l, forecast, running: open != null, signs: signs)
        : null;
    final patternSymptoms = loaded
        ? cyclePatternSymptoms(days, periods, reckoning, _today)
        : const <String>[];
    final picked = patternSymptoms.contains(_patternSymptom)
        ? _patternSymptom
        : null;
    final settings = _own && _mayWrite
        ? () => _openSettings(forecast.stats)
        : null;
    final newestFirst = [...periods]
      ..sort((a, b) => b.start.compareTo(a.start));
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
            _hiddenPeriods.clear();
            _hiddenDays.clear();
            _patternSymptom = null;
            _reload();
          },
        ),
        if (failed != null)
          HealthLoadFailed(
            failure: failed,
            fallback: l.cycleLoadError,
            onRetry: _reload,
          )
        else if (!loaded)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          if (pregnant)
            CyclePregnancyCard(
              pregnancy: forecast.pregnancy,
              today: widget.today,
              onSettings: settings,
            )
          else if (_own && (_mayWrite || hint != null))
            _todayCard(open, hint),
          if (!pregnant && periods.isEmpty && days.isEmpty)
            CycleEmpty(onAdd: _mayWrite ? () => _openPeriod() : null)
          else ...[
            if (forecast.hasData && !pregnant)
              CycleHero(forecast: forecast, today: widget.today, own: _own),
            SectionHeader(l.cycleCalendarTitle),
            CycleCalendar(
              month: _month,
              today: _today,
              plan: plan,
              days: days,
              own: _own,
              onMonth: (step) => setState(
                () => _month = DateTime(_month.year, _month.month + step),
              ),
              onDay: _mayWrite ? _openDay : null,
              pms: signs?.pms,
              symptomDays: picked == null
                  ? null
                  : (
                      logged: {
                        for (final day in days)
                          if (cycleSymptomEntries(day).containsKey(picked))
                            day.date,
                      },
                      likely: cycleSymptomLikelihood(
                        days,
                        periods,
                        reckoning,
                        picked,
                        _today,
                      ).dates.toSet(),
                    ),
            ),
            if (patternSymptoms.isNotEmpty)
              CycleSymptomPatternPicker(
                symptoms: patternSymptoms,
                selected: picked,
                sentence: picked == null
                    ? ''
                    : cyclePatternSentence(
                        l,
                        cycleSymptomPattern(
                          days,
                          periods,
                          reckoning,
                          picked,
                          _today,
                        ),
                        cycleSymptomText(l, picked),
                      ),
                onSelect: (symptom) => setState(
                  () => _patternSymptom = _patternSymptom == symptom
                      ? null
                      : symptom,
                ),
              ),
            if (!pregnant || forecast.hasData)
              CycleTrendsView(
                periods: periods,
                days: days,
                settings: reckoning,
                today: _today,
                now: widget.today,
              ),
            SectionHeader(
              l.cycleHistoryTitle,
              trailing: _mayWrite
                  ? TextButton.icon(
                      key: const ValueKey('cycle add'),
                      onPressed: () => _openPeriod(),
                      icon: const Icon(Icons.add),
                      label: Text(l.cycleAdd),
                    )
                  : null,
            ),
            if (newestFirst.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(l.cycleNoPeriodsYet),
              ),
            for (final period in newestFirst)
              CyclePeriodTile(
                period: period,
                periods: periods,
                days: days,
                avgPeriod: avgPeriod,
                today: widget.today,
                onTap: _mayWrite ? () => _openPeriod(period) : null,
              ),
          ],
          if (settings != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('cycle import'),
                    onPressed: _openImport,
                    icon: const Icon(Icons.upload),
                    label: Text(l.cycleImportButton),
                  ),
                  // In pregnancy the card has it.
                  if (!pregnant)
                    OutlinedButton.icon(
                      key: const ValueKey('cycle settings'),
                      onPressed: settings,
                      icon: const Icon(Icons.tune),
                      label: Text(l.cycleSettingsOpen),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const ValueKey('cycle feed'),
                  onPressed: () =>
                      context.push('/more/settings/feeds?section=cycle'),
                  icon: const Icon(Icons.event_repeat),
                  label: Text(l.cycleFeedLink),
                ),
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 16, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('cycle export'),
                onPressed: _exporting ? null : _export,
                icon: const Icon(Icons.download),
                label: Text(l.cycleExportCsv),
              ),
            ),
          ),
          CycleFooterNote(forecast: forecast),
        ],
      ],
    );
  }
}
