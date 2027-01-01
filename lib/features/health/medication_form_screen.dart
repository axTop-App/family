import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/health/health_held.dart';
import '../../core/widgets/failure_to_top.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/db/database.dart' show MemberRow;
import '../../core/health/health.dart';
import '../../core/health/health_failure.dart';
import '../../core/health/medication_draft.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import '../tasks/tasks_screen.dart' show membersProvider;
import 'health_providers.dart';
import '../../core/look/clock.dart';

/// Somebody a new medication can be for.
typedef MedicationPerson = ({int id, String name});

/// Files a new medication, or changes the one named [medicationId].
class MedicationFormScreen extends ConsumerStatefulWidget {
  const MedicationFormScreen({super.key, this.medicationId});

  final int? medicationId;

  @override
  ConsumerState<MedicationFormScreen> createState() =>
      _MedicationFormScreenState();
}

class _MedicationFormScreenState extends ConsumerState<MedicationFormScreen> {
  /// The draft as it was when the form opened; what is read later does not
  /// write over what the person is typing.
  MedicationDraft? _initial;

  // Names one try to file a medication: the same draft sent again is
  // filed once.
  String _key = const Uuid().v4();
  String? _sent;

  Medication? _held() {
    final id = widget.medicationId;
    return id == null ? null : ref.read(healthHeldProvider)?.medication(id);
  }

  Future<HealthFailure?> _save(MedicationDraft draft) async {
    final writer = ref.read(healthWriterProvider);
    if (writer == null) return HealthFailure.signedOut;
    final id = widget.medicationId;
    final initial = _initial;
    if (id != null && initial != null) {
      // Against what the form opened with: only what the person changed
      // goes, whatever has been read from the server since.
      return _held() == null
          ? HealthFailure.gone
          : writer.updateMedication(id, initial, draft);
    }
    if (_sent != null && _sent != draft.print) _key = const Uuid().v4();
    _sent = draft.print;
    return writer.createMedication(draft, key: _key);
  }

  Future<HealthFailure?> _delete() async {
    final writer = ref.read(healthWriterProvider);
    final held = _held();
    if (writer == null) return HealthFailure.signedOut;
    return held == null ? null : writer.deleteMedication(held);
  }

  void _close(String? message) {
    final messenger = ScaffoldMessenger.of(context);
    if (context.canPop()) context.pop();
    if (message == null) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final id = widget.medicationId;
    final title = id == null ? l.healthMedNew : l.healthMedEdit;
    final health = ref.watch(healthHeldProvider);
    final userId = ref.watch(authProvider).value?.account.user.id;
    final members = ref.watch(membersProvider).value ?? const <MemberRow>[];
    if (health == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    String? nameOf(int? person) {
      for (final member in members) {
        if (member.id == person) return member.displayName;
      }
      return null;
    }

    var initial = _initial;
    final medication = id == null ? null : health.medication(id);
    if (initial == null) {
      if (id != null && medication == null) {
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: EmptyState(
            icon: Icons.medication_outlined,
            title: l.healthMedGone,
          ),
        );
      }
      initial = _initial = medication == null
          ? const MedicationDraft()
          : MedicationDraft.of(medication);
    }
    final owner = medication?.userId;
    return MedicationForm(
      title: title,
      initial: initial,
      existing: id != null,
      persons: id != null
          ? const []
          : [
              for (final person in health.cared)
                if (nameOf(person) case final name?) (id: person, name: name),
            ],
      ownerName: owner == null || owner == userId ? null : nameOf(owner),
      onSave: _save,
      onDelete: id == null ? null : _delete,
      onSaved: () => _close(l.healthMedSaved),
      onDeleted: () => _close(l.healthMedDeleted),
      onGone: () => _close(l.healthMedGone),
      onLeave: () => _close(null),
    );
  }
}

/// The days a time of the plan holds on, in words: "täglich", "Mo, Mi".
String scheduleDaysText(AppLocalizations l, int? mask) {
  if (mask == null || mask & everyDay == everyDay) return l.healthScheduleDaily;
  // The first of January 2024 was a Monday.
  return [
    for (var day = 0; day < 7; day++)
      if ((mask >> day) & 1 == 1)
        DateFormat.E(l.localeName).format(DateTime.utc(2024, 1, 1 + day)),
  ].join(', ');
}

String _faultText(AppLocalizations l, MedicationFault fault) => switch (fault) {
  MedicationFault.missing => l.healthFaultNameMissing,
  MedicationFault.tooLong => l.inventoryFaultTooLong,
  MedicationFault.notANumber => l.healthFaultNumber,
  MedicationFault.negative => l.healthFaultNegative,
  MedicationFault.intervalRange => l.healthFaultInterval,
  MedicationFault.tooMany => l.healthFaultTooManyTimes,
};

/// The form of a medication: what it is, when it is taken, who sees it and
/// how much of it is left.
class MedicationForm extends StatefulWidget {
  const MedicationForm({
    super.key,
    required this.title,
    required this.initial,
    required this.onSave,
    required this.onSaved,
    this.existing = false,
    this.persons = const [],
    this.ownerName,
    this.onDelete,
    this.onDeleted,
    this.onGone,
    this.onLeave,
  });

  final String title;
  final MedicationDraft initial;

  /// The form changes a medication the server knows.
  final bool existing;

  /// Whom the account cares for: a new medication can be for one of them.
  /// Empty where it cares for nobody.
  final List<MedicationPerson> persons;

  /// Whose the medication is, where it is not the person's own.
  final String? ownerName;

  /// Sends the draft; `null` when it went through.
  final Future<HealthFailure?> Function(MedicationDraft draft) onSave;
  final VoidCallback onSaved;

  /// Deletes the medication; `null` for a new one.
  final Future<HealthFailure?> Function()? onDelete;
  final VoidCallback? onDeleted;

  /// The medication is gone: there is nothing left to change.
  final VoidCallback? onGone;

  /// The person leaves without saving. Where `null`, [onSaved] is called.
  final VoidCallback? onLeave;

  @override
  State<MedicationForm> createState() => _MedicationFormState();
}

class _MedicationFormState extends State<MedicationForm> {
  late final _name = TextEditingController(text: widget.initial.name);
  late final _dosage = TextEditingController(text: widget.initial.dosageText);
  late final _form = TextEditingController(text: widget.initial.form);
  late final _interval = TextEditingController(
    text: widget.initial.minIntervalHours,
  );
  late final _prnDose = TextEditingController(text: widget.initial.prnDoseQty);
  late final _stock = TextEditingController(text: widget.initial.stockQty);
  late final _unit = TextEditingController(text: widget.initial.stockUnit);
  late final _threshold = TextEditingController(
    text: widget.initial.refillThreshold,
  );
  late final _note = TextEditingController(text: widget.initial.note);
  late bool _active = widget.initial.active;
  late bool _prn = widget.initial.prn;
  late String? _visibility = widget.initial.visibility;
  late int? _person = widget.initial.userId;
  // Every time has a key of its own for as long as the form stands: one
  // that is filed again after an answer got lost is filed once.
  late final List<ScheduleDraft> _schedules = [
    for (final row in widget.initial.schedules)
      row.key == null ? row.keyed(const Uuid().v4()) : row,
  ];
  bool _saving = false;
  bool _closing = false;
  bool _showFaults = false;
  HealthFailure? _failure;

  List<TextEditingController> get _fields => [
    _name,
    _dosage,
    _form,
    _interval,
    _prnDose,
    _stock,
    _unit,
    _threshold,
    _note,
  ];

  MedicationDraft get _draft => MedicationDraft(
    name: _name.text,
    dosageText: _dosage.text,
    form: _form.text,
    active: _active,
    prn: _prn,
    minIntervalHours: _interval.text,
    prnDoseQty: _prnDose.text,
    visibility: _visibility,
    stockQty: _stock.text,
    stockUnit: _unit.text,
    refillThreshold: _threshold.text,
    note: _note.text,
    schedules: _schedules,
    userId: _person,
  );

  bool get _dirty => _draft.print != widget.initial.print;

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  void _done(HealthFailure? failure, VoidCallback? then) {
    final gone = failure == HealthFailure.gone;
    setState(() {
      _saving = false;
      _failure = gone ? null : failure;
      _closing = failure == null || gone;
    });
    if (gone) {
      (widget.onGone ?? widget.onSaved)();
    } else if (failure == null) {
      then?.call();
    }
  }

  Future<void> _save() async {
    final draft = _draft;
    if (draft.faults.isNotEmpty) {
      setState(() => _showFaults = true);
      return;
    }
    setState(() {
      _saving = true;
      _failure = null;
    });
    final failure = await widget.onSave(draft);
    if (mounted) _done(failure, widget.onSaved);
  }

  Future<void> _delete() async {
    final delete = widget.onDelete;
    if (delete == null) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.healthMedDeleteTitle,
      detail: l.healthMedDeleteBody,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    setState(() {
      _saving = true;
      _failure = null;
    });
    final failure = await delete();
    if (mounted) _done(failure, widget.onDeleted ?? widget.onSaved);
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    (widget.onLeave ?? widget.onSaved)();
  }

  /// Opens the sheet for the time at [index], or for a new one.
  Future<void> _editSchedule([int? index]) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final changed = await showModalBottomSheet<ScheduleDraft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) =>
          ScheduleSheet(initial: index == null ? null : _schedules[index]),
    );
    if (changed == null || !mounted) return;
    setState(() {
      if (index == null) {
        _schedules.add(changed.keyed(const Uuid().v4()));
      } else {
        // A time the server does not know yet becomes another try once it
        // is changed.
        final held = _schedules[index];
        _schedules[index] = changed.keyed(
          held.id == null || held.key == null ? const Uuid().v4() : held.key!,
        );
      }
      _schedules.sort(
        (a, b) => (a.hour * 60 + a.minute) - (b.hour * 60 + b.minute),
      );
    });
  }

  Widget _scheduleRow(BuildContext context, int index) {
    final l = context.l10n;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final row = _schedules[index];
    String day(DateTime date) => numericDate(date);
    final dose = row.dose;
    final details = [
      scheduleDaysText(l, row.daysMask),
      if (dose != null) l.healthQty(healthNumber(l, dose)),
      if (row.startDate case final start?) l.healthMedPlanFrom(day(start)),
      if (row.endDate case final end?) l.healthMedPlanUntil(day(end)),
      if (!row.active) l.healthMedPlanOff,
    ].join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.schedule),
      title: Text(clockOfText(row.time, l.localeName)),
      subtitle: Text(
        details,
        style: TextStyle(
          color: row.fault == null
              ? muted
              : Theme.of(context).colorScheme.error,
        ),
      ),
      trailing: IconButton(
        tooltip: l.healthMedPlanRemove,
        icon: const Icon(Icons.close),
        onPressed: () => setState(() => _schedules.removeAt(index)),
      ),
      onTap: () => _editSchedule(index),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final failure = _failure;
    const gap = SizedBox(height: 12);

    return FormGuard(
      // While saving the form stays: what the server answers belongs to it.
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          actions: [
            if (_saving)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else ...[
              if (widget.onDelete != null)
                IconButton(
                  tooltip: l.delete,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _delete,
                ),
              TextButton(onPressed: _save, child: Text(l.save)),
            ],
          ],
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: FailureToTop(
            failure: failure,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                if (failure != null)
                  Card(
                    color: scheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        healthFailureText(l, failure),
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ),
                ..._nameAndDose(gap: gap),
                ..._scheduleFields(gap: gap),
                ..._courseAndNotes(gap: gap),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// For whom, what and how much.
  List<Widget> _nameAndDose({required SizedBox gap}) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return [
      if (widget.ownerName case final owner?)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            l.healthMedOwner(owner),
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
      if (widget.persons.isNotEmpty) ...[
        DropdownButtonFormField<int?>(
          initialValue: _person,
          decoration: InputDecoration(labelText: l.healthMedPerson),
          items: [
            DropdownMenuItem(value: null, child: Text(l.healthMedPersonMe)),
            for (final person in widget.persons)
              DropdownMenuItem(value: person.id, child: Text(person.name)),
          ],
          onChanged: (person) => setState(() => _person = person),
        ),
        gap,
      ],
      _text(
        _name,
        l.healthMedName,
        field: MedicationField.name,
        capitals: TextCapitalization.sentences,
      ),
      gap,
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _text(
              _dosage,
              l.healthMedDosage,
              field: MedicationField.dosage,
              hint: l.healthMedDosageHint,
              max: medicationDosageMax,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _text(
              _form,
              l.healthMedForm,
              field: MedicationField.form,
              hint: l.healthMedFormHint,
              max: medicationUnitMax,
              capitals: TextCapitalization.sentences,
            ),
          ),
        ],
      ),
    ];
  }

  /// When the medication is taken.
  List<Widget> _scheduleFields({required SizedBox gap}) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;
    return [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l.healthMedActive),
        value: _active,
        onChanged: (value) => setState(() => _active = value),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l.healthPrnTitle),
        value: _prn,
        onChanged: (value) => setState(() => _prn = value),
      ),
      // A wait between two doses says something about a medication
      // taken when needed only.
      if (_prn) ...[
        _text(
          _interval,
          l.healthMedInterval,
          field: MedicationField.interval,
          number: true,
        ),
        gap,
        _text(
          _prnDose,
          l.healthMedPrnDose,
          field: MedicationField.prnDose,
          helper: l.healthMedPrnDoseHint,
          number: true,
        ),
        gap,
      ],
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(l.healthMedPlan, style: theme.textTheme.titleSmall),
      ),
      if (_schedules.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            l.healthMedPlanNone,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
      for (var index = 0; index < _schedules.length; index++)
        _scheduleRow(context, index),
      if (_at(MedicationField.schedules) case final fault?)
        Text(fault, style: TextStyle(color: scheme.error)),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: _editSchedule,
          icon: const Icon(Icons.add),
          label: Text(l.healthMedPlanAdd),
        ),
      ),
    ];
  }

  /// For whom, for how long and with which notes.
  List<Widget> _courseAndNotes({required SizedBox gap}) {
    final l = context.l10n;
    return [
      gap,
      DropdownButtonFormField<String?>(
        initialValue: _visibility,
        decoration: InputDecoration(labelText: l.healthMedVisibility),
        items: [
          // A new medication without a choice gets what the person
          // has set for medications.
          if (!widget.existing || widget.initial.visibility == null)
            DropdownMenuItem(value: null, child: Text(l.healthVisibilityAuto)),
          DropdownMenuItem(
            value: 'private',
            child: Text(l.healthVisibilityPrivate),
          ),
          DropdownMenuItem(
            value: 'family',
            child: Text(l.healthVisibilityFamily),
          ),
        ],
        onChanged: (value) => setState(() => _visibility = value),
      ),
      gap,
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _text(
              _stock,
              l.healthMedStock,
              field: MedicationField.stock,
              number: true,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _text(
              _unit,
              l.healthMedStockUnit,
              field: MedicationField.unit,
              max: medicationUnitMax,
            ),
          ),
        ],
      ),
      gap,
      _text(
        _threshold,
        l.healthMedThreshold,
        field: MedicationField.threshold,
        number: true,
      ),
      gap,
      _text(
        _note,
        l.healthVitalNote,
        field: MedicationField.note,
        max: medicationNoteMax,
        lines: true,
        capitals: TextCapitalization.sentences,
      ),
    ];
  }

  Widget _text(
    TextEditingController controller,
    String label, {
    MedicationField? field,
    String? hint,
    String? helper,
    int? max,
    bool number = false,
    bool lines = false,
    TextCapitalization capitals = TextCapitalization.none,
  }) => TextField(
    controller: controller,
    onChanged: (_) => setState(() {}),
    keyboardType: number
        ? const TextInputType.numberWithOptions(decimal: true)
        : lines
        ? TextInputType.multiline
        : null,
    textCapitalization: capitals,
    minLines: lines ? 2 : 1,
    maxLines: lines ? null : 1,
    inputFormatters: [if (max != null) LengthLimitingTextInputFormatter(max)],
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      errorText: field == null ? null : _at(field),
      alignLabelWithHint: lines,
    ),
  );

  String? _at(MedicationField field) {
    final faults = _showFaults
        ? _draft.faults
        : const <MedicationField, MedicationFault>{};
    final l = context.l10n;
    return switch (faults[field]) {
      null => null,
      final fault => _faultText(l, fault),
    };
  }
}

/// One time of the plan: when, on which days, how much.
class ScheduleSheet extends StatefulWidget {
  const ScheduleSheet({super.key, this.initial});

  /// `null` for a new time.
  final ScheduleDraft? initial;

  @override
  State<ScheduleSheet> createState() => _ScheduleSheetState();
}

class _ScheduleSheetState extends State<ScheduleSheet> {
  late var _hour = widget.initial?.hour ?? 8;
  late var _minute = widget.initial?.minute ?? 0;

  // No day chosen means every day, as in the web app.
  late int _days = switch (widget.initial?.daysMask) {
    null => 0,
    final mask => mask & everyDay == everyDay ? 0 : mask & everyDay,
  };
  late final _dose = TextEditingController(text: widget.initial?.doseQty ?? '');
  String? _error;

  @override
  void dispose() {
    _dose.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _hour, minute: _minute),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _hour = picked.hour;
      _minute = picked.minute;
    });
  }

  void _done() {
    final held = widget.initial;
    final row = ScheduleDraft(
      id: held?.id,
      hour: _hour,
      minute: _minute,
      daysMask: _days == 0 ? null : _days,
      doseQty: _dose.text.trim(),
      startDate: held?.startDate,
      endDate: held?.endDate,
      active: held?.active ?? true,
    );
    final fault = row.fault;
    if (fault != null) {
      setState(() => _error = _faultText(context.l10n, fault));
      return;
    }
    Navigator.of(context).pop(row);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final time = clockText(DateTime(2000, 1, 1, _hour, _minute), l.localeName);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.healthScheduleTitle, style: theme.textTheme.titleMedium),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.schedule),
            title: Text(l.healthScheduleTime),
            subtitle: Text(time),
            onTap: _pickTime,
          ),
          Text(l.healthScheduleDays, style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            children: [
              // Bit 0 is Monday; the chips begin with the household's
              // first day of the week.
              for (final day in [
                for (final weekday in FormatsScope.of(context).weekdays)
                  weekday - 1,
              ])
                FilterChip(
                  // The first of January 2024 was a Monday.
                  label: Text(
                    DateFormat.E(l.localeName)
                        .format(DateTime.utc(2024, 1, 1 + day)),
                  ),
                  selected: (_days >> day) & 1 == 1,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _days ^= 1 << day),
                ),
            ],
          ),
          Text(
            l.healthScheduleDaysHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _dose,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: l.healthScheduleDose,
              errorText: _error,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l.cancel),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _done, child: Text(l.save)),
            ],
          ),
        ],
      ),
    );
  }
}
