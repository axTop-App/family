import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/areas/day_keys.dart';
import '../../core/reminders/area_reminder_settings.dart';
import '../../core/schedule/schedule_days.dart';
import '../../core/schedule/schedule_writer.dart';
import '../../core/widgets/common.dart';
import '../../core/look/clock.dart';
import '../../l10n/app_localizations.dart';

/// Why an entry did not go through: a [ScheduleFailure], or the sentence
/// of the administration, shown as it is. `null` where it went through.
typedef ScheduleRefusal = Object;

/// "1 Stunde vorher", "30 Minuten vorher", "Zum Beginn der Schicht", "Aus".
String shiftLeadText(AppLocalizations l, int? minutes) => switch (minutes) {
  null => l.reminderSettingOff,
  0 => l.shiftLeadAtStart,
  final int m when m % 60 == 0 => l.shiftLeadHours(m ~/ 60),
  final int m => l.shiftLeadMinutes(m),
};

/// What the app says when a change to the schedule did not go through.
String scheduleFailureText(AppLocalizations l, ScheduleFailure failure) =>
    switch (failure) {
      ScheduleFailure.offline => l.noteFailOffline,
      ScheduleFailure.unanswered => l.noteFailUnanswered,
      ScheduleFailure.temporary => l.noteFailTemporary,
      ScheduleFailure.signedOut => l.noteFailSignedOut,
      ScheduleFailure.readOnly => l.scheduleFailReadOnly,
      ScheduleFailure.noAccess => l.scheduleFailNoAccess,
      ScheduleFailure.typeGone => l.scheduleFailTypeGone,
      ScheduleFailure.typeMissing => l.scheduleFaultType,
      ScheduleFailure.extraGone => l.scheduleFailExtraGone,
      ScheduleFailure.reversed => l.scheduleFailReversed,
      ScheduleFailure.notCreator => l.scheduleFailNotCreator,
      ScheduleFailure.typeInUse => l.scheduleFailTypeInUse,
      ScheduleFailure.fieldGone => l.scheduleFailFieldGone,
      ScheduleFailure.patternGone => l.scheduleFailPatternGone,
      ScheduleFailure.cycleConflict => l.scheduleFailCycleConflict,
      ScheduleFailure.invalid => l.scheduleFailInvalid,
      ScheduleFailure.refused => l.noteFailRefused,
    };

/// "Fr., 11. Dez. 2026".
String scheduleDayText(AppLocalizations l, DateTime day) =>
    DateFormat.yMMMEd(l.localeName).format(day);

/// A kind of shift in a choice: its name and, where it keeps them, its
/// times.
String shiftTypeText(AppLocalizations l, ShiftType type) {
  final start = type.start;
  final end = type.end;
  if (start == null) return type.name;
  final times = end == null
      ? l.eventTimeFrom(clockOfText(start, l.localeName))
      : end.compareTo(start) <= 0
      ? l.todayShiftUntilTomorrow(
          clockOfText(start, l.localeName),
          clockOfText(end, l.localeName),
        )
      : l.eventTimeRange(
          clockOfText(start, l.localeName),
          clockOfText(end, l.localeName),
        );
  return '${type.name} · $times';
}

/// Asks what is to be entered: an exception or an extra shift. Closes
/// with the kind that was chosen.
class ScheduleAddSheet extends StatelessWidget {
  const ScheduleAddSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              l.scheduleAdd,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: const Icon(Icons.event_busy_outlined),
            title: Text(l.scheduleOverride),
            subtitle: Text(l.scheduleAddOverrideHint),
            onTap: () => Navigator.of(context).pop(ShiftSource.override),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: const Icon(Icons.more_time_outlined),
            title: Text(l.scheduleExtra),
            subtitle: Text(l.scheduleAddExtraHint),
            onTap: () => Navigator.of(context).pop(ShiftSource.extra),
          ),
        ],
      ),
    );
  }
}

/// What both sheets ask alike: the days, the kind of shift, what its
/// fields hold and a note; and how they send what was entered.
mixin _ShiftEntry<T extends StatefulWidget> on State<T> {
  /// The day of the household, whatever the hour.
  DateTime get _now;

  /// The kinds of shift to choose from. They may change while the sheet
  /// is open.
  List<ShiftType> get _types;

  /// The day the sheet was opened with; `null` for a new entry.
  ShiftDay? get _held;

  /// The earliest day that may be chosen; `null` for today.
  DateTime? get _earliest;

  /// The day a new entry starts with; `null` for today.
  DateTime? get _start;

  late final DateTime _today = DateTime.utc(_now.year, _now.month, _now.day);
  late DateTime _from = _held?.day ?? _start ?? _today;
  late DateTime _to = _from;

  /// The number of the kind that is chosen, `0` for a day off, `null` as
  /// long as nothing is chosen.
  int? _choice;
  late final _note = TextEditingController(text: _held?.note);
  final _fields = <int, TextEditingController>{};
  var _busy = false;
  String? _error;

  // Names the try. A second try of the same entry carries the same key, so
  // the server carries it out once; a changed entry is a new one.
  String _key = const Uuid().v4();
  String? _sent;

  // It is open whether the server took a new extra shift. Until that is
  // known it stays as it was sent: a changed one would count as a second.
  var _open = false;

  bool get _fixed => _busy || _open;

  /// The choice, as long as the household still has the kind.
  int? get _picked =>
      _choice == 0 || _types.any((type) => type.id == _choice) ? _choice : null;

  ShiftType? get _chosen =>
      _types.where((type) => type.id == _picked).firstOrNull;

  /// How many days the span covers.
  int get _days => daysBetween(_from, _to) + 1;

  TextEditingController _valueOf(ShiftField field) => _fields.putIfAbsent(
    field.id,
    () => TextEditingController(
      text: _held?.values
          .where((value) => value.id == field.id)
          .firstOrNull
          ?.value,
    ),
  );

  /// What the fields of the chosen kind hold.
  Map<int, String> get _values => {
    for (final field in _chosen?.fields ?? const <ShiftField>[])
      field.id: _valueOf(field).text,
  };

  /// What the day held when the sheet opened, by the number of its fields.
  Map<int, String> get _heldValues => {
    for (final value in _held?.values ?? const <ShiftValue>[])
      value.id: value.value,
  };

  @override
  void dispose() {
    _note.dispose();
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  /// Lets the person choose the first day, the last one, or with [both]
  /// the one day of the entry.
  Future<void> _pickDay({required bool first, bool both = false}) async {
    final current = first ? _from : _to;
    final earliest = first ? (_earliest ?? _today) : _from;
    final low = current.isBefore(earliest) ? current : earliest;
    // Two years ahead is as far as the server lets a plan reach.
    final latest = DateTime.utc(_today.year + 2, _today.month, _today.day);
    final high = current.isAfter(latest) ? current : latest;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(current.year, current.month, current.day),
      firstDate: DateTime(low.year, low.month, low.day),
      lastDate: DateTime(high.year, high.month, high.day),
    );
    if (picked == null || !mounted) return;
    final day = DateTime.utc(picked.year, picked.month, picked.day);
    setState(() {
      _error = null;
      if (both) {
        _from = _to = day;
      } else if (first) {
        _from = day;
        // The end follows where the start overtakes it.
        if (_to.isBefore(day)) _to = day;
      } else {
        _to = day;
      }
    });
  }

  /// Says what is in the way of sending; `false` where nothing is.
  bool _faulty({required bool needsType}) {
    final l = context.l10n;
    final choice = _picked;
    final fault = choice == null || (needsType && choice == 0)
        ? l.scheduleFaultType
        : _days > scheduleFillMaxDays
        ? l.scheduleFaultSpan(scheduleFillMaxDays)
        : null;
    if (fault != null) setState(() => _error = fault);
    return fault != null;
  }

  /// Keeps the key of the try as long as the same is sent.
  void _mark(String print) {
    if (_sent != null && _sent != print) _key = const Uuid().v4();
    _sent = print;
  }

  /// Sends and closes when it went through, with [done] where given. With
  /// [waits] an answer that did not come holds the entry as it was sent.
  Future<void> _run(
    Future<ScheduleRefusal?> Function() send, {
    DateTime? done,
    bool waits = false,
  }) async {
    final l = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await send();
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(done);
      return;
    }
    setState(() {
      _busy = false;
      _open = waits && failure == ScheduleFailure.unanswered;
      _error = failure is ScheduleFailure
          ? scheduleFailureText(l, failure)
          : '$failure';
    });
  }

  /// "Für Ben", under the title where the days are somebody else's.
  Widget _personLine(String person) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      context.l10n.scheduleForPerson(person),
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );

  Widget _dayTile(String label, DateTime day, VoidCallback pick) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: Text(scheduleDayText(context.l10n, day)),
    onTap: _fixed ? null : pick,
  );

  /// The first and the last day, side by side.
  Widget _span() {
    final l = context.l10n;
    return Row(
      children: [
        Expanded(
          child: _dayTile(l.scheduleFrom, _from, () => _pickDay(first: true)),
        ),
        Expanded(
          child: _dayTile(l.scheduleTo, _to, () => _pickDay(first: false)),
        ),
      ],
    );
  }

  Widget _typeField({required bool withFree}) {
    final l = context.l10n;
    return DropdownButtonFormField<int>(
      // A field holds on to its value: where the kinds change, it starts
      // again with what is still there.
      key: ValueKey(_types.map((type) => type.id).join(',')),
      initialValue: _picked,
      isExpanded: true,
      decoration: InputDecoration(labelText: l.scheduleShiftType),
      items: [
        if (withFree) DropdownMenuItem(value: 0, child: Text(l.scheduleFree)),
        for (final type in _types)
          DropdownMenuItem(
            value: type.id,
            child: Text(
              shiftTypeText(l, type),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: _fixed
          ? null
          : (choice) => setState(() {
              _choice = choice;
              _error = null;
            }),
    );
  }

  /// What the chosen kind asks for besides its times.
  List<Widget> _valueFields() => [
    for (final field in _chosen?.fields ?? const <ShiftField>[])
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextField(
          controller: _valueOf(field),
          enabled: !_fixed,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(scheduleValueMax)],
          decoration: InputDecoration(labelText: field.name),
        ),
      ),
  ];

  Widget _noteField() => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextField(
      controller: _note,
      enabled: !_fixed,
      minLines: 1,
      maxLines: 4,
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: [LengthLimitingTextInputFormatter(scheduleNoteMax)],
      decoration: InputDecoration(labelText: context.l10n.scheduleNote),
    ),
  );

  List<Widget> _errorLine() => [
    if (_error case final error?) ...[
      const SizedBox(height: 12),
      Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ],
  ];

  /// "Abbrechen" and "Speichern", after [leading] where given.
  Widget _actions({Widget? leading, required VoidCallback? onSave}) {
    final l = context.l10n;
    return Row(
      children: [
        ?leading,
        const Spacer(),
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: _busy ? null : onSave,
          child: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l.save),
        ),
      ],
    );
  }

  Widget _frame(List<Widget> children) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// Asks what the own days from one to another have instead of what the
/// pattern says, and enters it. Opened with a [day] it shows what the day
/// has. Closes with the last day once the server took it.
class ShiftOverrideSheet extends StatefulWidget {
  const ShiftOverrideSheet({
    super.key,
    required this.today,
    required this.types,
    required this.save,
    this.day,
    this.clear,
    this.earliest,
    this.start,
    this.person,
  });

  final DateTime today;
  final List<ShiftType> types;

  /// Whose days these are, where they are not the own.
  final String? person;

  /// The earliest day that may be chosen, and the day a new exception
  /// starts with; today where nothing is named.
  final DateTime? earliest;
  final DateTime? start;

  /// The day that was tapped; `null` for a new exception.
  final ShiftDay? day;

  /// Enters what was chosen; answers `null` when it went through. The key
  /// names the try.
  final Future<ScheduleRefusal?> Function(OverrideDraft draft, String key) save;

  /// Takes the exceptions of the days away; `null` where the day has none.
  final Future<ScheduleRefusal?> Function(DateTime from, DateTime to)? clear;

  @override
  State<ShiftOverrideSheet> createState() => _ShiftOverrideSheetState();
}

class _ShiftOverrideSheetState extends State<ShiftOverrideSheet>
    with _ShiftEntry<ShiftOverrideSheet> {
  @override
  DateTime get _now => widget.today;

  @override
  DateTime? get _earliest => widget.earliest;

  @override
  DateTime? get _start => widget.start;

  @override
  List<ShiftType> get _types => widget.types;

  @override
  ShiftDay? get _held => widget.day;

  /// What the day had when the sheet opened; `null` for a new exception.
  String? _before;

  @override
  void initState() {
    super.initState();
    final day = widget.day;
    // A new exception is a day off more often than not.
    _choice = day == null || day.isFree ? 0 : day.typeId;
    if (day == null) return;
    _before =
        '${OverrideDraft(from: day.day, to: day.day, typeId: day.typeId, note: day.note ?? '', values: _heldValues).spanBody()}';
  }

  Future<void> _save() async {
    if (_busy || _faulty(needsType: false)) return;
    final l = context.l10n;
    final draft = OverrideDraft(
      from: _from,
      to: _to,
      typeId: _picked == 0 ? null : _picked,
      note: _note.text,
      values: _values,
    );
    final print = '${draft.spanBody()}';
    // Nothing was changed: there is nothing to send.
    if (print == _before) {
      Navigator.of(context).pop();
      return;
    }
    if (!draft.oneDay) {
      final sure = await confirmAction(
        context,
        title: l.scheduleFillTitle(draft.days),
        detail: l.scheduleFillOverrideBody,
        confirm: l.scheduleFillConfirm,
      );
      if (!sure || !mounted) return;
    }
    _mark(print);
    await _run(() => widget.save(draft, _key), done: _to);
  }

  Future<void> _clear() async {
    final l = context.l10n;
    final clear = widget.clear;
    if (_busy || clear == null) return;
    if (_days > scheduleFillMaxDays) {
      setState(() => _error = l.scheduleFaultSpan(scheduleFillMaxDays));
      return;
    }
    final one = _from == _to;
    final sure = await confirmAction(
      context,
      title: one ? l.scheduleClearTitle : l.scheduleClearSpanTitle(_days),
      detail: one ? l.scheduleClearBody : l.scheduleClearSpanBody,
      confirm: l.scheduleClearConfirm,
      destructive: true,
    );
    if (!sure || !mounted) return;
    final from = _from;
    final to = _to;
    await _run(() => clear(from, to));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return _frame([
      Text(l.scheduleOverride, style: theme.textTheme.titleLarge),
      if (widget.person case final person?) _personLine(person),
      _span(),
      _typeField(withFree: true),
      ..._valueFields(),
      _noteField(),
      ..._errorLine(),
      const SizedBox(height: 8),
      if (widget.clear != null)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: _busy ? null : _clear,
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            icon: const Icon(Icons.event_repeat_outlined),
            label: Text(l.scheduleClear),
          ),
        ),
      const SizedBox(height: 8),
      _actions(onSave: _save),
    ]);
  }
}

/// Asks for an extra shift on the own days from one to another and files
/// it, or changes and deletes the one it was opened with. Closes with the
/// last day once the server took it.
class ExtraShiftSheet extends StatefulWidget {
  const ExtraShiftSheet({
    super.key,
    required this.today,
    required this.types,
    required this.save,
    this.extra,
    this.onDelete,
    this.earliest,
    this.start,
    this.person,
    this.run = const [],
    this.saveRun,
  });

  /// The extra shifts filed with [extra] over days in a row, [extra] among
  /// them; they can be changed in one go with [saveRun].
  final List<ShiftDay> run;
  final Future<ScheduleRefusal?> Function(List<(int id, ExtraDraft draft)>)?
  saveRun;

  final DateTime today;
  final List<ShiftType> types;

  /// Whose days these are, where they are not the own.
  final String? person;

  /// The earliest day that may be chosen, and the day a new extra shift
  /// starts with; today where nothing is named.
  final DateTime? earliest;
  final DateTime? start;

  /// The extra shift that is changed; `null` for a new one.
  final ShiftDay? extra;

  /// Files or changes what was entered; answers `null` when it went
  /// through. The key names the try of a new one.
  final Future<ScheduleRefusal?> Function(ExtraDraft draft, String key) save;

  /// Deletes [extra]; `null` where there is nothing to delete.
  final Future<ScheduleRefusal?> Function()? onDelete;

  @override
  State<ExtraShiftSheet> createState() => _ExtraShiftSheetState();
}

class _ExtraShiftSheetState extends State<ExtraShiftSheet>
    with _ShiftEntry<ExtraShiftSheet> {
  @override
  DateTime get _now => widget.today;

  @override
  DateTime? get _earliest => widget.earliest;

  @override
  DateTime? get _start => widget.start;

  @override
  List<ShiftType> get _types => widget.types;

  @override
  ShiftDay? get _held => widget.extra;

  /// How many minutes before it the shift reminds; `null` for the lead of
  /// all shifts.
  late int? _lead = widget.extra?.ownLead;

  /// What the shift had when the sheet opened; `null` for a new one.
  String? _before;

  /// Whether the change goes to every day of the run.
  bool _whole = false;

  Future<void> _saveWhole() async {
    final save = widget.saveRun;
    if (save == null || _busy || _faulty(needsType: true)) return;
    final drafts = [
      for (final day in widget.run)
        if (day.extraId case final id?)
          (
            id,
            ExtraDraft(
              from: day.day,
              to: day.day,
              typeId: _picked!,
              note: _note.text,
              lead: _lead,
              values: _values,
            ),
          ),
    ];
    await _run(() => save(drafts), done: widget.run.last.day);
  }

  @override
  void initState() {
    super.initState();
    final extra = widget.extra;
    final type = extra?.typeId;
    _choice = type;
    if (extra == null || type == null) return;
    _before =
        '${ExtraDraft(from: extra.day, to: extra.day, typeId: type, note: extra.note ?? '', lead: extra.ownLead, values: _heldValues).spanBody()}';
  }

  Future<void> _save() async {
    if (_whole) return _saveWhole();
    if (_busy || _faulty(needsType: true)) return;
    final l = context.l10n;
    final draft = ExtraDraft(
      from: _from,
      to: _to,
      typeId: _picked!,
      note: _note.text,
      lead: _lead,
      values: _values,
    );
    final print = '${draft.spanBody()}';
    // Nothing was changed: there is nothing to send.
    if (print == _before) {
      Navigator.of(context).pop();
      return;
    }
    if (!draft.oneDay && !_open) {
      final sure = await confirmAction(
        context,
        title: l.scheduleFillTitle(draft.days),
        detail: l.scheduleFillExtraBody,
        confirm: l.scheduleFillConfirm,
      );
      if (!sure || !mounted) return;
    }
    _mark(print);
    await _run(
      () => widget.save(draft, _key),
      done: _to,
      // A change that is sent twice does no harm: only a new one waits.
      waits: widget.extra == null,
    );
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final delete = widget.onDelete;
    final extra = widget.extra;
    if (_busy || delete == null || extra == null) return;
    final sure = await confirmAction(
      context,
      title: l.scheduleExtraDeleteTitle,
      detail: [?extra.name, scheduleDayText(l, extra.day)].join(' · '),
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run(delete);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final held = widget.extra?.ownLead;
    final leads = <int?>[
      null,
      ...{...shiftLeadChoices, ?held}.toList()..sort(),
    ];
    return _frame([
      Text(l.scheduleExtra, style: theme.textTheme.titleLarge),
      if (widget.person case final person?) _personLine(person),
      // An extra shift that is there lies on one day.
      if (widget.extra == null)
        _span()
      else ...[
        // One day of several filed in a row: all of them at once, or
        // this one alone, which may also move.
        if (widget.run.length > 1 && widget.saveRun != null)
          SwitchListTile(
            key: const ValueKey('extra whole run'),
            contentPadding: EdgeInsets.zero,
            value: _whole,
            title: Text(l.scheduleExtraWhole(widget.run.length)),
            subtitle: Text(
              l.scheduleExtraWholeSpan(
                scheduleDayText(l, widget.run.first.day),
                scheduleDayText(l, widget.run.last.day),
              ),
            ),
            onChanged: _busy ? null : (on) => setState(() => _whole = on),
          ),
        if (!_whole)
          _dayTile(
            l.scheduleDay,
            _from,
            () => _pickDay(first: true, both: true),
          ),
      ],
      if (_types.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(l.scheduleNoTypes),
        )
      else
        _typeField(withFree: false),
      ..._valueFields(),
      _noteField(),
      const SizedBox(height: 12),
      DropdownButtonFormField<int?>(
        initialValue: _lead,
        isExpanded: true,
        decoration: InputDecoration(labelText: l.scheduleExtraLead),
        items: [
          for (final minutes in leads)
            DropdownMenuItem(
              value: minutes,
              child: Text(
                minutes == null
                    ? l.scheduleExtraLeadDefault
                    : shiftLeadText(l, minutes),
              ),
            ),
        ],
        onChanged: _fixed ? null : (lead) => setState(() => _lead = lead),
      ),
      ..._errorLine(),
      const SizedBox(height: 16),
      _actions(
        leading: widget.onDelete == null
            ? null
            : TextButton(
                onPressed: _busy ? null : _delete,
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                child: Text(l.delete),
              ),
        onSave: _types.isEmpty ? null : _save,
      ),
    ]);
  }
}

/// The choice of whose days a page shows, for an admin: the own person
/// first, then the other members of the schedule. [chosen] is `null` for
/// the own person.
class SchedulePersonChoice extends StatelessWidget {
  const SchedulePersonChoice({
    super.key,
    required this.me,
    required this.others,
    required this.chosen,
    required this.onChanged,
  });

  final ScheduleMember me;
  final List<ScheduleMember> others;
  final ScheduleMember? chosen;
  final ValueChanged<ScheduleMember?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<int>(
    initialValue: chosen?.id ?? me.id,
    isExpanded: true,
    decoration: InputDecoration(labelText: context.l10n.schedulePerson),
    items: [
      for (final member in [me, ...others])
        DropdownMenuItem(value: member.id, child: Text(member.name)),
    ],
    onChanged: (id) {
      if (id == null || id == (chosen?.id ?? me.id)) return;
      onChanged(
        id == me.id ? null : others.firstWhere((member) => member.id == id),
      );
    },
  );
}
