import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/health/health.dart';
import '../../core/health/health_held.dart';
import '../../core/health/health_overview.dart';
import '../../core/health/vital_trends.dart';
import '../../core/health/health_failure.dart';
import '../../core/providers.dart';
import '../../core/time/clock.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../../core/db/database.dart' show MemberRow;
import '../tasks/tasks_screen.dart' show membersProvider;
import 'dose_sheet.dart';
import 'health_providers.dart';
import 'activity_pane.dart';
import 'nutrition_pane.dart';
import 'cycle_pane.dart';
import 'cycle_parts.dart';
import 'fasting_pane.dart';
import 'health_export_screen.dart';
import 'health_overview.dart';
import 'health_person.dart';
import 'vital_trend_sheet.dart';
import 'lab_pane.dart';
import 'prevention_pane.dart';
import 'vital_sheet.dart';
import '../../core/look/clock.dart';

/// Medications and measurements of the household.
class HealthScreen extends ConsumerWidget {
  const HealthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final zone = ref.watch(householdZoneProvider).value;
    // Moves on with every minute: a dose becomes overdue, a day ends.
    final clock = ref.watch(clockProvider);
    final session = ref.watch(authProvider).value;
    final writer = ref.watch(healthWriterProvider);
    final members = ref.watch(membersProvider).value ?? const <MemberRow>[];
    final cycleShown = ref.watch(cycleShownProvider).value ?? false;
    final today = householdToday(zone, clock);
    // How the parts stand that only the server knows, for the overview.
    final HealthStatusKey? statusKey = session == null
        ? null
        : (
            userId: session.account.user.id,
            today: dayKey(today),
            cycle: cycleShown,
            fasting: session.mayFast,
          );
    final statuses = statusKey == null
        ? null
        : ref.watch(healthStatusesProvider(statusKey)).value;
    final health = ref.watch(healthHeldProvider) ?? HealthHeld.empty;
    return AreaScaffold(
      module: healthArea,
      title: l.moduleHealth,
      menu: [
        if (session != null)
          (
            label: l.healthExportTitle,
            onTap: () => context.push(
              '/more/health/export',
              extra: HealthExportArgs(
                person:
                    healthPersonOf(
                      ref.read(healthPersonProvider),
                      session.account.user.id,
                      {
                        for (final member in members)
                          member.id: member.displayName,
                      },
                    ) ??
                    session.account.user.id,
                today: householdToday(zone, clock),
              ),
            ),
          ),
      ],
      builder: (context) => HealthView(
        medications: health.medications,
        vitals: health.vitals,
        now: householdToday(zone, clock),
        userId: session?.account.user.id,
        access: session?.moduleAccess(healthArea) ?? 'none',
        cared: health.cared,
        names: {for (final member in members) member.id: member.displayName},
        actions: writer == null
            ? null
            : HealthActions(
                record: (dose, taken) => writer.record(dose, taken: taken),
                undo: writer.undo,
                takeNow: writer.takeNow,
                correctDose: (medication, log, status, takenAt) =>
                    writer.correctDose(
                      medication,
                      log,
                      status: status,
                      takenAt: takenAt,
                    ),
                addDose: (medication, takenAt, qty, key) => writer.addDose(
                  medication,
                  takenAt: takenAt,
                  qty: qty,
                  key: key,
                ),
                addVital: (draft, key) => writer.addVital(draft, key: key),
                updateVital: (vital, before, draft) =>
                    writer.updateVital(vital.id, before, draft),
                deleteVital: writer.deleteVital,
              ),
        overview: statusKey == null
            ? null
            : HealthOverview(
                statuses: statuses,
                onShown: () =>
                    ref.invalidate(healthStatusesProvider(statusKey)),
                onAddActivity: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final result = await context.push<ActivityFormResult>(
                    '/more/health/activities/new',
                    extra: ActivityFormArgs(now: today),
                  );
                  if (result == null) return;
                  messenger
                    ..clearSnackBars()
                    ..showSnackBar(SnackBar(content: Text(l.healthActSaved)));
                  ref.invalidate(healthStatusesProvider(statusKey));
                },
              ),
        onAddMedication: () => context.push('/more/health/medications/new'),
        onEditMedication: (medication) =>
            context.push('/more/health/medications/${medication.id}/edit'),
        cycle: session == null || !cycleShown
            ? null
            : CyclePane(
                userId: session.account.user.id,
                access: session.moduleAccess(healthArea),
                today: householdToday(zone, clock),
                names: {
                  for (final member in members) member.id: member.displayName,
                },
              ),
        fasting: session == null || !session.mayFast
            ? null
            : FastingPane(
                userId: session.account.user.id,
                access: session.moduleAccess(healthArea),
                names: {
                  for (final member in members) member.id: member.displayName,
                },
              ),
        prevention: session == null
            ? null
            : PreventionPane(
                userId: session.account.user.id,
                access: session.moduleAccess(healthArea),
                today: householdToday(zone, clock),
                cared: health.cared,
                names: {
                  for (final member in members) member.id: member.displayName,
                },
              ),
        labs: session == null
            ? null
            : LabPane(
                userId: session.account.user.id,
                access: session.moduleAccess(healthArea),
                today: householdToday(zone, clock),
                cared: health.cared,
                names: {
                  for (final member in members) member.id: member.displayName,
                },
              ),
        activity: session == null
            ? null
            : ActivityPane(
                userId: session.account.user.id,
                access: session.moduleAccess(healthArea),
                now: householdToday(zone, clock),
                cared: health.cared,
                names: {
                  for (final member in members) member.id: member.displayName,
                },
              ),
        nutrition: session == null
            ? null
            : NutritionPane(
                userId: session.account.user.id,
                access: session.moduleAccess(healthArea),
                now: householdToday(zone, clock),
                cared: health.cared,
                names: {
                  for (final member in members) member.id: member.displayName,
                },
              ),
      ),
    );
  }
}

/// What the page can ask the server for. Every call answers `null` when it
/// went through.
class HealthActions {
  const HealthActions({
    required this.record,
    required this.undo,
    required this.takeNow,
    required this.correctDose,
    required this.addDose,
    required this.addVital,
    required this.updateVital,
    required this.deleteVital,
  });

  final Future<HealthFailure?> Function(Dose dose, bool taken) record;
  final Future<HealthFailure?> Function(Medication medication, DoseLog log)
  undo;
  final Future<HealthFailure?> Function(Medication medication) takeNow;

  /// Sets right what was filed of a dose: `taken` at a time, `skipped` or
  /// `pending`.
  final Future<HealthFailure?> Function(
    Medication medication,
    DoseLog log,
    String status,
    DateTime? takenAt,
  )
  correctDose;

  /// Files a dose that was taken earlier, outside the plan, under a key
  /// that names the try.
  final Future<HealthFailure?> Function(
    Medication medication,
    DateTime takenAt,
    num? qty,
    String key,
  )
  addDose;

  /// Files a new measurement under a key that names the try.
  final Future<HealthFailure?> Function(VitalDraft draft, String key) addVital;

  /// Writes what the person changed of a measurement: `before` is what the
  /// sheet opened with.
  final Future<HealthFailure?> Function(
    Vital vital,
    VitalDraft before,
    VitalDraft draft,
  )
  updateVital;
  final Future<HealthFailure?> Function(Vital vital) deleteVital;
}

/// The content of the page: medications or measurements.
class HealthView extends StatefulWidget {
  const HealthView({
    super.key,
    required this.medications,
    required this.vitals,
    required this.now,
    required this.userId,
    required this.access,
    this.cared = const {},
    this.names = const {},
    this.actions,
    this.onAddMedication,
    this.onEditMedication,
    this.overview,
    this.cycle,
    this.fasting,
    this.prevention,
    this.labs,
    this.activity,
    this.nutrition,
  });

  final List<Medication> medications;
  final List<Vital> vitals;

  /// What the clock of the household shows.
  final DateTime now;
  final int? userId;

  /// The account's right on the health area: `write`, `read` or `none`.
  final String access;

  /// The persons the account cares for.
  final Set<int> cared;

  /// The names of the members of the household, by id.
  final Map<int, String> names;

  /// `null` while nobody is signed in.
  final HealthActions? actions;

  /// Opens the form for a new medication, and for one there is.
  final VoidCallback? onAddMedication;
  final void Function(Medication medication)? onEditMedication;

  /// What the part "Übersicht" needs beside the rest; with it the page
  /// has that part and opens with it, without it it starts with the
  /// medications.
  final HealthOverview? overview;

  /// "Zyklus"; `null` where the cycle is off for the account.
  final Widget? cycle;

  /// The part with the fasting timer; `null` leaves it out.
  final Widget? fasting;

  /// The part with vaccinations and check-ups; `null` leaves it out.
  final Widget? prevention;

  /// The part with lab reports; `null` leaves it out.
  final Widget? labs;

  /// The part with activities; `null` leaves it out.
  final Widget? activity;

  /// The part with nutrition; `null` leaves it out.
  final Widget? nutrition;

  @override
  State<HealthView> createState() => _HealthViewState();
}

/// The parts of the health page.
enum _Part {
  overview,
  medications,
  vitals,
  cycle,
  fasting,
  prevention,
  labs,
  activity,
  nutrition,
}

class _HealthViewState extends State<HealthView> {
  late var _part = widget.overview == null ? _Part.medications : _Part.overview;
  var _busy = false;

  /// How many entries of what was filed are shown.
  var _historyShown = _historyStep;
  static const _historyStep = 10;

  // Kept here, not in the tile: the list lets go of what is scrolled out
  // of sight, and the log would be closed when it comes back.
  var _historyOpen = false;

  bool _mayWrite(int? owner) =>
      widget.actions != null &&
      mayWriteHealthOf(
        owner,
        userId: widget.userId,
        access: widget.access,
        cared: widget.cared,
      );

  /// The name of whose something is, where it is not the person's own.
  String? _other(int? owner) =>
      owner == null || owner == widget.userId ? null : widget.names[owner];

  Future<void> _run(Future<HealthFailure?> Function() change) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    setState(() => _busy = true);
    final failure = await change();
    if (mounted) setState(() => _busy = false);
    if (failure == null) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(healthFailureText(l, failure))));
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  /// Opens the sheet that sets right what was filed of a dose.
  Future<void> _correct(Medication medication, DoseLog log) async {
    final actions = widget.actions;
    if (actions == null) return;
    final l = context.l10n;
    final done = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => DoseSheet(
        medication: medication,
        log: log,
        now: widget.now,
        save: (status, takenAt) async {
          // As the entry stands now, not as it stood when the sheet
          // opened: a try that got half way has changed it.
          for (final held in widget.medications) {
            if (held.id != medication.id) continue;
            for (final now in held.logs) {
              if (now.id == log.id) {
                return actions.correctDose(held, now, status, takenAt);
              }
            }
          }
          return HealthFailure.gone;
        },
      ),
    );
    if (done == null || !mounted) return;
    _say(done == 'gone' ? l.healthLogDeleted : l.healthLogSaved);
  }

  /// The medications a dose taken earlier can be filed for.
  List<Medication> get _fileable => [
    for (final medication in widget.medications)
      if (medication.active && _mayWrite(medication.userId)) medication,
  ];

  Future<void> _addDose() async {
    final actions = widget.actions;
    final medications = _fileable;
    if (actions == null || medications.isEmpty) return;
    final l = context.l10n;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => AddDoseSheet(
        medications: medications,
        now: widget.now,
        save: actions.addDose,
      ),
    );
    if (saved == true && mounted) _say(l.healthLogAdded);
  }

  /// Opens the sheet for a new measurement, or for [editing].
  Future<void> _addVital([Vital? editing]) async {
    final actions = widget.actions;
    if (actions == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => VitalSheet(
        now: widget.now,
        vitals: widget.vitals,
        userId: widget.userId,
        editing: editing,
        // Whom the account cares for, where it may write at all.
        persons: [
          if (widget.access == 'write')
            for (final person in widget.cared)
              if (widget.names[person] case final name?)
                (id: person, name: name),
        ],
        save: (draft, before, key) => editing == null || before == null
            ? actions.addVital(draft, key)
            : actions.updateVital(editing, before, draft),
      ),
    );
    if (saved != true) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.healthVitalSaved)));
  }

  Future<void> _deleteVital(Vital vital) async {
    final actions = widget.actions;
    if (actions == null) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.healthVitalDeleteTitle,
      detail:
          '${vitalTypeName(l, vital.type)}: ${vitalValueText(l, vital)}, '
          '${vitalWhenText(l, vital.measuredAt, widget.now)}',
      confirm: l.delete,
      destructive: true,
    );
    if (!sure) return;
    await _run(() => actions.deleteVital(vital));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final prevention = widget.prevention;
    final fasting = widget.fasting;
    final cycle = widget.cycle;
    final labs = widget.labs;
    final activity = widget.activity;
    final nutrition = widget.nutrition;
    final overview = widget.overview;
    final first = overview == null ? _Part.medications : _Part.overview;
    // A part that is no longer there, such as fasting after the right was
    // taken away, gives way to the first.
    final part = switch (_part) {
      _Part.overview when overview == null => first,
      _Part.cycle when cycle == null => first,
      _Part.fasting when fasting == null => first,
      _Part.prevention when prevention == null => first,
      _Part.labs when labs == null => first,
      _Part.activity when activity == null => first,
      _Part.nutrition when nutrition == null => first,
      final part => part,
    };
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 12, bottom: 32),
      children: [
        // Scrolls sideways: the web app has nine parts.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (final (shown, label) in [
                if (overview != null) (_Part.overview, l.healthTabOverview),
                (_Part.medications, l.healthTabMedications),
                (_Part.vitals, l.healthTabVitals),
                if (cycle != null) (_Part.cycle, l.healthTabCycle),
                if (fasting != null) (_Part.fasting, l.healthTabFasting),
                if (prevention != null)
                  (_Part.prevention, l.healthTabPrevention),
                if (labs != null) (_Part.labs, l.healthTabLabs),
                if (activity != null) (_Part.activity, l.healthTabActivity),
                if (nutrition != null) (_Part.nutrition, l.healthTabNutrition),
              ])
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: part == shown,
                    showCheckmark: false,
                    onSelected: (_) => _show(shown),
                  ),
                ),
            ],
          ),
        ),
        ...switch (part) {
          _Part.overview => _overview(context),
          _Part.medications => _medications(context),
          _Part.vitals => _vitals(context),
          _Part.cycle => [?cycle],
          _Part.fasting => [?fasting],
          _Part.prevention => [?prevention],
          _Part.labs => [?labs],
          _Part.activity => [?activity],
          _Part.nutrition => [?nutrition],
        },
      ],
    );
  }

  /// Chooses a part. The overview reads its statuses anew when it comes
  /// back: something may have been filed in between.
  void _show(_Part part) {
    if (part == _part) return;
    setState(() => _part = part);
    if (part == _Part.overview) widget.overview?.onShown?.call();
  }

  /// The doses of today, each with what can be done about it.
  List<Widget> _today(BuildContext context) {
    final l = context.l10n;
    final actions = widget.actions;
    final doses = dosesOn(widget.medications, widget.now);
    return [
      if (doses.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Text(l.healthNothingToday),
        ),
      for (final dose in doses)
        _DoseTile(
          dose: dose,
          person: _other(dose.medication.userId),
          busy: _busy,
          onRecord: actions != null && _mayWrite(dose.medication.userId)
              ? (taken) => _run(() => actions.record(dose, taken))
              : null,
          onUndo:
              actions != null &&
                  _mayWrite(dose.medication.userId) &&
                  dose.log != null
              ? () => _run(() => actions.undo(dose.medication, dose.log!))
              : null,
          onCorrect:
              actions != null &&
                  _mayWrite(dose.medication.userId) &&
                  dose.log != null
              ? () => _correct(dose.medication, dose.log!)
              : null,
        ),
    ];
  }

  /// What is taken when needed, under its heading; nothing without any.
  List<Widget> _whenNeeded(BuildContext context) {
    final l = context.l10n;
    final actions = widget.actions;
    final whenNeeded = [
      for (final medication in widget.medications)
        if (medication.prn && medication.currentOn(widget.now)) medication,
    ];
    return [
      if (whenNeeded.isNotEmpty) SectionHeader(l.healthPrnTitle),
      for (final medication in whenNeeded)
        _PrnTile(
          medication: medication,
          now: widget.now,
          person: _other(medication.userId),
          busy: _busy,
          onTake: actions != null && _mayWrite(medication.userId)
              ? () => _run(() => actions.takeNow(medication))
              : null,
          onUndo: actions != null && _mayWrite(medication.userId)
              ? (log) => _run(() => actions.undo(medication, log))
              : null,
        ),
    ];
  }

  /// "Übersicht": what is due today, how faithfully the own doses were
  /// taken, and every part with how it stands.
  List<Widget> _overview(BuildContext context) {
    final l = context.l10n;
    final overview = widget.overview;
    if (overview == null) return const [];
    final statuses = overview.statuses;
    final me = widget.userId;
    final own = [
      for (final medication in widget.medications)
        if (medication.userId == me) medication,
    ];
    final addActivity = widget.activity == null ? null : overview.onAddActivity;
    return [
      if (_mayWrite(me)) ...[
        SectionHeader(l.healthOverviewQuick),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: const ValueKey('quick vital'),
                onPressed: _busy ? null : _addVital,
                icon: const Icon(Icons.monitor_heart_outlined),
                label: Text(l.healthOverviewQuickVital),
              ),
              if (addActivity != null)
                FilledButton.tonalIcon(
                  key: const ValueKey('quick activity'),
                  onPressed: _busy ? null : addActivity,
                  icon: const Icon(Icons.fitness_center),
                  label: Text(l.healthOverviewQuickActivity),
                ),
              FilledButton.tonalIcon(
                key: const ValueKey('quick dose'),
                onPressed: () => _show(_Part.medications),
                icon: const Icon(Icons.medication_outlined),
                label: Text(l.healthOverviewQuickMeds),
              ),
              if (widget.cycle != null)
                FilledButton.tonalIcon(
                  key: const ValueKey('quick cycle'),
                  onPressed: () => _show(_Part.cycle),
                  icon: const Icon(Icons.water_drop_outlined),
                  label: Text(l.healthTabCycle),
                ),
            ],
          ),
        ),
      ],
      SectionHeader(l.healthOverviewDueToday),
      ..._today(context),
      ..._whenNeeded(context),
      if (own.any((m) => m.active && m.schedules.isNotEmpty))
        AdherenceCard(
          key: const ValueKey('overview adherence'),
          title: l.adherenceTitle,
          adherence: adherenceOf(own, widget.now),
          streak: doseStreak(own, widget.now),
        ),
      SectionHeader(l.healthOverviewAreas),
      for (final (part, icon, label, status) in [
        (
          _Part.medications,
          Icons.medication_outlined,
          l.healthTabMedications,
          healthMedsStatus(widget.medications, me, widget.now),
        ),
        (
          _Part.vitals,
          Icons.monitor_heart_outlined,
          l.healthTabVitals,
          healthVitalsStatus(l, widget.vitals, me),
        ),
        if (widget.cycle != null)
          (
            _Part.cycle,
            Icons.water_drop_outlined,
            l.healthTabCycle,
            healthCycleStatus(l, statuses?.cycle),
          ),
        if (widget.fasting != null)
          (
            _Part.fasting,
            Icons.timer_outlined,
            l.healthTabFasting,
            healthFastingStatus(l, statuses?.fastMinutes),
          ),
        if (widget.prevention != null)
          (
            _Part.prevention,
            Icons.vaccines_outlined,
            l.healthTabPrevention,
            healthPreventionStatus(l, statuses?.due),
          ),
        if (widget.labs != null)
          (
            _Part.labs,
            Icons.science_outlined,
            l.healthTabLabs,
            healthLabStatus(l, statuses?.lab, widget.now),
          ),
        if (widget.activity != null)
          (
            _Part.activity,
            Icons.fitness_center,
            l.healthTabActivity,
            healthActivityStatus(l, statuses?.activity, widget.now),
          ),
        if (widget.nutrition != null)
          (
            _Part.nutrition,
            Icons.restaurant_outlined,
            l.healthTabNutrition,
            healthNutritionStatus(l, statuses?.kcal),
          ),
      ])
        ListTile(
          key: ValueKey('health area ${part.name}'),
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          leading: Icon(icon),
          title: Text(label),
          subtitle: status == null
              ? null
              : Text(status, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _show(part),
        ),
    ];
  }

  List<Widget> _medications(BuildContext context) {
    final l = context.l10n;
    final actions = widget.actions;
    final add = _mayWrite(widget.userId) ? widget.onAddMedication : null;
    final addButton = add == null
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: _busy ? null : add,
                icon: const Icon(Icons.add),
                label: Text(l.healthMedAdd),
              ),
            ),
          );
    if (widget.medications.isEmpty) {
      return [
        ?addButton,
        Padding(
          padding: const EdgeInsets.only(top: 48),
          child: EmptyState(
            icon: Icons.medication_outlined,
            title: l.healthNoMedsTitle,
            description: l.healthNoMedsBody,
          ),
        ),
      ];
    }
    final history = doseHistory(widget.medications);
    final edit = widget.onEditMedication;
    return [
      ?addButton,
      ..._adherence(context),
      SectionHeader(l.today),
      ..._today(context),
      ..._whenNeeded(context),
      SectionHeader(l.healthAllMedsTitle),
      for (final medication in currentFirst(widget.medications, widget.now))
        _MedicationTile(
          medication: medication,
          now: widget.now,
          person: _other(medication.userId),
          onTap: edit != null && _mayWrite(medication.userId) && !_busy
              ? () => edit(medication)
              : null,
        ),
      ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 20),
        title: Text(l.healthLogTitle),
        initiallyExpanded: _historyOpen,
        // Built anew with what it is now: the list builds the tile from
        // this very widget when it comes back into sight.
        onExpansionChanged: (open) => setState(() => _historyOpen = open),
        children: [
          if (actions != null && _fileable.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: TextButton.icon(
                  onPressed: _busy ? null : _addDose,
                  icon: const Icon(Icons.add),
                  label: Text(l.healthLogAdd),
                ),
              ),
            ),
          if (history.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(l.healthLogEmpty),
              ),
            ),
          for (final entry in history.take(_historyShown))
            _HistoryTile(
              entry: entry,
              now: widget.now,
              person: _other(entry.medication.userId),
              onTap:
                  actions != null &&
                      _mayWrite(entry.medication.userId) &&
                      !_busy
                  ? () => _correct(entry.medication, entry.log)
                  : null,
            ),
          if (history.length > _historyShown)
            TextButton(
              onPressed: () => setState(() => _historyShown += _historyStep),
              child: Text(l.healthLogMore),
            ),
        ],
      ),
    ];
  }

  List<Widget> _vitals(BuildContext context) {
    final l = context.l10n;
    final groups = vitalGroups(widget.vitals);
    return [
      if (_mayWrite(widget.userId))
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              onPressed: _busy ? null : _addVital,
              icon: const Icon(Icons.add),
              label: Text(l.healthAddVital),
            ),
          ),
        ),
      if (groups.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 48),
          child: EmptyState(
            icon: Icons.monitor_heart_outlined,
            title: l.healthNoVitalsTitle,
            description: l.healthNoVitalsBody,
          ),
        ),
      for (final group in groups) ...[
        SectionHeader(vitalTypeName(l, group.type)),
        for (final (index, vital) in group.vitals.take(4).indexed)
          _VitalTile(
            vital: vital,
            latest: index == 0,
            now: widget.now,
            person: _other(vital.userId),
            onTap: _mayWrite(vital.userId) && !_busy
                ? () => _addVital(vital)
                : null,
            onDelete: _mayWrite(vital.userId) && !_busy
                ? () => _deleteVital(vital)
                : null,
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextButton.icon(
              key: ValueKey('vital trend open ${group.type}'),
              onPressed: () => _showTrend(group.type),
              icon: const Icon(Icons.show_chart),
              label: Text(l.vitalTrendTitle),
            ),
          ),
        ),
      ],
    ];
  }

  void _showTrend(String type) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => VitalTrendSheet(
        type: type,
        vitals: widget.vitals,
        today: widget.now,
        userId: widget.userId,
        names: widget.names,
      ),
    );
  }

  /// How faithfully each person took the planned doses of the last days,
  /// the account's own first; only who has a plan.
  List<Widget> _adherence(BuildContext context) {
    final l = context.l10n;
    final people =
        <int?>{
          for (final medication in widget.medications)
            if (medication.active && medication.schedules.isNotEmpty)
              medication.userId,
        }.toList()..sort((a, b) {
          if (a == b) return 0;
          if (a == widget.userId) return -1;
          if (b == widget.userId) return 1;
          return (_other(a) ?? '').compareTo(_other(b) ?? '');
        });
    return [
      for (final person in people)
        AdherenceCard(
          key: ValueKey('adherence $person'),
          title: person == widget.userId || _other(person) == null
              ? l.adherenceTitle
              : l.adherenceOf(_other(person)!),
          adherence: adherenceOf([
            for (final medication in widget.medications)
              if (medication.userId == person) medication,
          ], widget.now),
        ),
    ];
  }
}

class _DoseTile extends StatelessWidget {
  const _DoseTile({
    required this.dose,
    required this.busy,
    this.person,
    this.onRecord,
    this.onUndo,
    this.onCorrect,
  });

  final Dose dose;
  final String? person;
  final bool busy;

  /// `null` where the account may not file doses of this medication.
  final void Function(bool taken)? onRecord;
  final VoidCallback? onUndo;

  /// Opens what was filed, to set it right.
  final VoidCallback? onCorrect;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final qty = dose.schedule.doseQty;
    final takenAt = dose.log?.takenAt;
    final (state, color) = switch (dose.state) {
      DoseState.open => (l.healthDoseOpen, scheme.onSurfaceVariant),
      DoseState.overdue => (l.healthDoseOverdue, scheme.error),
      DoseState.taken => (
        takenAt == null
            ? l.healthDoseTaken
            : l.healthDoseTakenAt(clockText(takenAt, l.localeName)),
        scheme.primary,
      ),
      DoseState.skipped => (l.healthDoseSkipped, scheme.onSurfaceVariant),
    };
    final details = [
      if (qty != null && qty != 1) l.healthQty(healthNumber(l, qty)),
      ?dose.medication.dosageText,
      ?person,
    ].join(' · ');
    final filed =
        dose.state == DoseState.taken || dose.state == DoseState.skipped;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${clockText(dose.at, l.localeName)}  ${dose.medication.name}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (details.isNotEmpty)
            Text(details, style: TextStyle(color: scheme.onSurfaceVariant)),
          Text(
            state,
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
          if (filed && onUndo != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (onCorrect != null)
                  TextButton(
                    onPressed: busy ? null : onCorrect,
                    child: Text(l.healthLogCorrect),
                  ),
                TextButton(
                  onPressed: busy ? null : onUndo,
                  child: Text(l.healthUndo),
                ),
              ],
            ),
          if (!filed && onRecord != null)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: busy ? null : () => onRecord!(false),
                  child: Text(l.healthSkip),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: busy ? null : () => onRecord!(true),
                  child: Text(l.healthTake),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _PrnTile extends StatelessWidget {
  const _PrnTile({
    required this.medication,
    required this.now,
    required this.busy,
    this.person,
    this.onTake,
    this.onUndo,
  });

  final Medication medication;
  final DateTime now;
  final String? person;
  final bool busy;
  final VoidCallback? onTake;

  /// Takes back the dose taken last today.
  final void Function(DoseLog log)? onUndo;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final state = prnState(medication, now);
    final last = state.today.isEmpty ? null : state.today.last.takenAt;
    final next = state.nextFrom;
    final details = [?medication.dosageText, ?person].join(' · ');
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
      title: Text(medication.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (details.isNotEmpty) Text(details, style: TextStyle(color: muted)),
          Text(
            last == null
                ? l.healthPrnNone
                : l.healthPrnLast(clockText(last, l.localeName)),
          ),
          if (next != null) Text(l.healthPrnNext(vitalWhenText(l, next, now))),
        ],
      ),
      trailing: onTake == null
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onUndo != null && state.today.isNotEmpty)
                  IconButton(
                    tooltip: l.healthUndo,
                    icon: const Icon(Icons.undo),
                    onPressed: busy ? null : () => onUndo!(state.today.last),
                  ),
                TextButton(
                  onPressed: busy ? null : onTake,
                  child: Text(l.healthTakeNow),
                ),
              ],
            ),
    );
  }
}

/// One entry of what was filed: which medication, when, how it stands.
class _HistoryTile extends StatelessWidget {
  const _HistoryTile({
    required this.entry,
    required this.now,
    this.person,
    this.onTap,
  });

  final FiledDose entry;
  final DateTime now;
  final String? person;

  /// `null` where the account may not set the entry right.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final log = entry.log;
    final (icon, state) = log.taken
        ? (Icons.check, l.healthDoseTaken)
        : log.skipped
        ? (Icons.block, l.healthDoseSkipped)
        : (Icons.radio_button_unchecked, l.healthLogPending);
    final details = [
      if (log.at case final at?) vitalWhenText(l, at, now),
      state,
      ?person,
    ].join(' · ');
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(
        icon,
        color: log.taken ? scheme.primary : scheme.onSurfaceVariant,
      ),
      title: Text(entry.medication.name),
      subtitle: Text(details),
      trailing: onTap == null
          ? null
          : Icon(Icons.edit_outlined, color: scheme.onSurfaceVariant),
      onTap: onTap,
    );
  }
}

class _MedicationTile extends StatelessWidget {
  const _MedicationTile({
    required this.medication,
    required this.now,
    this.person,
    this.onTap,
  });

  final Medication medication;
  final DateTime now;
  final String? person;

  /// Opens the form; `null` where the account may not change it.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final stock = medication.stockQty;
    final plan = planText(l, medication);
    final ended = medication.endedOn(now);
    final details = [
      ?medication.dosageText,
      ?medication.form,
      ?person,
    ].join(' · ');
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: const Icon(Icons.medication_outlined),
      title: Text(medication.name),
      trailing: onTap == null
          ? null
          : Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
      onTap: onTap,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!medication.active)
            Text(
              l.healthMedInactive,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          if (ended)
            Text(
              l.healthMedEnded,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          if (details.isNotEmpty) Text(details),
          if (medication.prn) Text(l.healthPrnTitle),
          if (plan.isNotEmpty) Text(plan),
          if (stock != null)
            Text(
              l.healthStock(
                [healthNumber(l, stock), ?medication.stockUnit].join(' '),
              ),
            ),
          // What has ended needs no more.
          if (medication.stockLow && !ended)
            Text(
              l.healthStockLow,
              style: TextStyle(
                color: scheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          if (medication.note case final note?)
            Text(note, style: TextStyle(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _VitalTile extends StatelessWidget {
  const _VitalTile({
    required this.vital,
    required this.latest,
    required this.now,
    this.person,
    this.onTap,
    this.onDelete,
  });

  final Vital vital;

  /// The latest of its kind stands out.
  final bool latest;
  final DateTime now;
  final String? person;
  final VoidCallback? onDelete;

  /// Opens the measurement, to change it.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final pulse = vital.type == 'bp' ? vital.value3 : null;
    final below = [
      vitalWhenText(l, vital.measuredAt, now),
      if (pulse != null) l.healthPulse(healthNumber(l, pulse)),
      ?person,
      ?vital.note,
    ].join(' · ');
    return ListTile(
      dense: !latest,
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
      title: Text(
        vitalValueText(l, vital),
        style: latest ? theme.textTheme.titleLarge : null,
      ),
      subtitle: Text(below),
      onTap: onTap,
      trailing: onDelete == null
          ? null
          : IconButton(
              tooltip: l.healthVitalDelete,
              icon: const Icon(Icons.delete_outline),
              onPressed: onDelete,
            ),
    );
  }
}

/// The share of the planned doses of the last seven days that was taken,
/// as the web app's card has it: no "0 %" before the first dose.
class AdherenceCard extends StatelessWidget {
  const AdherenceCard({
    super.key,
    required this.title,
    required this.adherence,
    this.streak = 0,
  });

  final String title;
  final Adherence adherence;

  /// The days in a row on which every planned dose was taken; said from
  /// the first day on.
  final int streak;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final rate = adherence.rate;
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
                Text(l.adherencePeriod(adherenceDays), style: muted),
              ],
            ),
            const SizedBox(height: 8),
            if (rate == null)
              Text(l.adherenceNoData, style: muted)
            else if (adherence.taken == 0)
              Text(l.adherenceNotStarted, style: muted)
            else ...[
              Text(
                NumberFormat.percentPattern(numberLocale(l.localeName))
                    .format(rate),
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              // The share stands above in words; read once.
              ExcludeSemantics(
                child: LinearProgressIndicator(value: rate, minHeight: 6),
              ),
              const SizedBox(height: 8),
              Text(l.adherenceSummary(adherence.taken, adherence.planned)),
              if (streak > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.local_fire_department_outlined,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        l.healthStreakDays(streak),
                        key: const ValueKey('dose streak'),
                        style: theme.textTheme.titleSmall,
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
