import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/providers.dart';
import '../../core/schedule/schedule_admin.dart';
import '../../core/schedule/schedule_days.dart';
import '../../core/schedule/schedule_held.dart';
import '../../core/schedule/schedule_patterns.dart';
import '../../core/schedule/schedule_writer.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import 'schedule_screen.dart';
import 'schedule_sheets.dart';

/// What the page of a pattern can ask the server for. Every call answers
/// `null`, or without a failure, when it went through; a failure is one of
/// the schedule or a sentence of the administration.
class SchedulePatternActions {
  const SchedulePatternActions({
    required this.add,
    required this.change,
    required this.delete,
  });

  /// Files a pattern under a key that names the try; names the pattern as
  /// soon as there is one, even where its days could not be set.
  final Future<({int? id, ScheduleRefusal? failure})> Function(
    PatternDraft draft,
    String key,
  )
  add;

  /// Writes what differs between `before` and the draft.
  final Future<ScheduleRefusal?> Function(
    int id,
    PatternDraft before,
    PatternDraft draft,
  )
  change;
  final Future<ScheduleRefusal?> Function(int id) delete;
}

/// One pattern with the days of its cycle: a new one, or the one with the
/// number [patternId]. A new one is for [userId] where one is named, else
/// for the signed-in person. Who may only read sees it as it is; the
/// pattern of somebody else only an admin changes, with the
/// administration.
class SchedulePatternScreen extends ConsumerWidget {
  const SchedulePatternScreen({super.key, this.patternId, this.userId});

  final int? patternId;
  final int? userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final plan = ref.watch(scheduleHeldProvider);
    final writer = ref.watch(scheduleWriterProvider);
    final session = ref.watch(authProvider).value;
    final zone = ref.watch(householdZoneProvider).value;
    final mayWrite = session?.canWrite(scheduleArea) ?? false;
    final user = session?.account.user;
    if (plan == null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            patternId == null ? l.schedulePatternNew : l.schedulePatternEdit,
          ),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    // An existing pattern names whose it is; a new one the address.
    final held = plan.patterns
        .where((pattern) => pattern.id == patternId)
        .firstOrNull;
    final owner = held?.userId ?? userId ?? user?.id;
    final other = user != null && owner != null && owner != user.id
        ? plan.members.where((member) => member.id == owner).firstOrNull
        : null;
    final foreign = owner != user?.id;
    return PatternEditor(
      id: patternId,
      patterns: plan.patternsOf(owner),
      types: plan.types,
      today: householdToday(zone),
      person: other?.name,
      actions: !mayWrite || writer == null
          ? null
          : !foreign
          ? SchedulePatternActions(
              add: writer.addPattern,
              change: writer.changePattern,
              delete: writer.deletePattern,
            )
          : other == null || !user!.isAdmin
          ? null
          : SchedulePatternActions(
              add: (draft, key) async {
                int? id;
                final failure = await writeForOther(ref, l, (api) async {
                  final made = await addPatternFor(api, other.id, draft, key);
                  id = made.id;
                  return made.failure;
                });
                return (id: id, failure: failure);
              },
              change: (id, before, draft) => writeForOther(
                ref,
                l,
                (api) => changePatternOf(api, id, before, draft),
              ),
              delete: (id) =>
                  writeForOther(ref, l, (api) => deletePatternOf(api, id)),
            ),
      onClose: () => context.pop(),
    );
  }
}

/// A shift of a day of the cycle while it is being entered.
class _Shift {
  _Shift(this.typeId, [Map<int, String> held = const {}])
    : uid = _next++,
      values = {
        for (final value in held.entries)
          value.key: TextEditingController(text: value.value),
      };

  static var _next = 0;

  /// Tells the rows of a day apart, whatever their order.
  final int uid;
  int typeId;

  /// Number of an extra field → what it holds.
  final Map<int, TextEditingController> values;

  TextEditingController valueOf(int field) =>
      values.putIfAbsent(field, TextEditingController.new);

  void dispose() {
    for (final value in values.values) {
      value.dispose();
    }
  }
}

/// The form of a pattern. Without [actions] it only shows the pattern.
class PatternEditor extends StatefulWidget {
  const PatternEditor({
    super.key,
    required this.id,
    required this.patterns,
    required this.types,
    required this.today,
    required this.actions,
    required this.onClose,
    this.person,
  });

  /// The pattern to change; `null` for a new one.
  final int? id;

  /// The patterns of the person the pattern is for, as the device holds
  /// them.
  final List<ShiftPattern> patterns;

  /// The name of the member the pattern is for; `null` for the own.
  final String? person;

  /// The kinds of shift to choose from. They may change while the page
  /// is open.
  final List<ShiftType> types;

  /// The day of the household.
  final DateTime today;
  final SchedulePatternActions? actions;

  /// Leaves the page.
  final VoidCallback onClose;

  @override
  State<PatternEditor> createState() => _PatternEditorState();
}

class _PatternEditorState extends State<PatternEditor> {
  /// The pattern this page filed while its days could not be set, and
  /// what the server holds of it since.
  int? _made;
  PatternDraft? _madeAs;

  /// The pattern as the device held it last; it stays where the device
  /// loses it while the page is open.
  late ShiftPattern? _last = _pattern;

  late final DateTime _today = DateTime.utc(
    widget.today.year,
    widget.today.month,
    widget.today.day,
  );
  late final _name = TextEditingController(text: _last?.name);
  late final _cycle = TextEditingController(text: '${_last?.cycle ?? 7}');
  late DateTime _anchor = _last?.anchor ?? _today;
  late DateTime? _from = _last?.validFrom;
  late DateTime? _until = _last?.validUntil;
  late bool _active = _last?.active ?? true;

  /// Place in the cycle → the shifts entered there. Days behind the end
  /// of the cycle stay until the pattern is saved.
  late final Map<int, List<_Shift>> _days = {
    for (final day in (_last?.days ?? const {}).entries)
      day.key: [
        for (final shift in day.value) _Shift(shift.typeId, shift.values),
      ],
  };

  /// How many days the page shows: the length that was entered last and
  /// made sense.
  late int _shown = _last?.cycle ?? 7;

  /// What the form held when it opened.
  late final String _opened = _print();

  var _busy = false;
  var _closing = false;
  String? _error;

  // Names the try of filing. A second try of the same pattern carries the
  // same key, so the server files it once; a changed one is a new one.
  String _key = const Uuid().v4();
  String? _sent;

  // It is open whether the server took the new pattern. Until that is
  // known it stays as it was sent: a changed one would count as a second.
  var _open = false;

  int? get _id => _made ?? widget.id;

  ShiftPattern? get _pattern {
    final id = _made ?? widget.id;
    if (id == null) return null;
    return widget.patterns.where((pattern) => pattern.id == id).firstOrNull;
  }

  bool get _fixed => widget.actions == null || _busy || _open || _closing;

  bool get _dirty => _print() != _opened;

  /// The length that is entered, where it is one.
  int? get _length {
    final length = int.tryParse(_cycle.text.trim());
    return length != null && length >= 1 && length <= patternCycleMax
        ? length
        : null;
  }

  ShiftType? _typeOf(int id) =>
      widget.types.where((type) => type.id == id).firstOrNull;

  /// The shifts of the place [position] whose kind the household still
  /// has.
  List<_Shift> _shiftsAt(int position) => [
    for (final shift in _days[position] ?? const <_Shift>[])
      if (_typeOf(shift.typeId) != null) shift,
  ];

  /// What is entered for the days, each shift with the fields of its kind.
  Map<int, List<PatternShift>> _entered() => {
    for (final position in _days.keys)
      if (_shiftsAt(position) case final shifts when shifts.isNotEmpty)
        position: [
          for (final shift in shifts)
            PatternShift(
              typeId: shift.typeId,
              values: {
                for (final field in _typeOf(shift.typeId)!.fields)
                  field.id: shift.valueOf(field.id).text,
              },
            ),
        ],
  };

  PatternDraft _draft(int cycle) => PatternDraft(
    name: _name.text,
    anchor: _anchor,
    cycle: cycle,
    validFrom: _from,
    validUntil: _until,
    active: _active,
    days: _entered(),
  );

  /// Everything the form holds, to tell whether it was changed.
  String _print() {
    final days = _entered();
    return [
      _name.text.trim(),
      _cycle.text.trim(),
      _anchor,
      _from,
      _until,
      _active,
      for (final position in days.keys.toList()..sort())
        for (final shift in days[position]!) shift.row(position),
    ].join('|');
  }

  @override
  void initState() {
    super.initState();
    // Reads the form as it opens.
    _opened;
  }

  @override
  void didUpdateWidget(PatternEditor old) {
    super.didUpdateWidget(old);
    _last = _pattern ?? _last;
  }

  @override
  void dispose() {
    _name.dispose();
    _cycle.dispose();
    for (final day in _days.values) {
      for (final shift in day) {
        shift.dispose();
      }
    }
    super.dispose();
  }

  void _unfocus() => FocusManager.instance.primaryFocus?.unfocus();

  void _close() {
    setState(() {
      _closing = true;
      _busy = false;
    });
    widget.onClose();
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (sure && mounted) _close();
  }

  Future<DateTime?> _pick(DateTime? current) async {
    _unfocus();
    final start = current ?? _today;
    final first = DateTime.utc(2000);
    final last = DateTime.utc(_today.year + 10, 12, 31);
    final low = start.isBefore(first) ? start : first;
    final high = start.isAfter(last) ? start : last;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(start.year, start.month, start.day),
      firstDate: DateTime(low.year, low.month, low.day),
      lastDate: DateTime(high.year, high.month, high.day),
    );
    return picked == null
        ? null
        : DateTime.utc(picked.year, picked.month, picked.day);
  }

  /// What is in the way of sending; `null` where nothing is.
  String? _fault(AppLocalizations l) {
    if (_name.text.trim().isEmpty) return l.scheduleFaultName;
    final length = _length;
    if (length == null) return l.schedulePatternFaultCycle(patternCycleMax);
    final from = _from;
    final until = _until;
    if (from != null && until != null && from.isAfter(until)) {
      return l.schedulePatternFaultWindow;
    }
    if (_draft(length).dayRows().length > patternShiftsMax) {
      return l.schedulePatternFaultShifts(patternShiftsMax);
    }
    return null;
  }

  Future<void> _save() async {
    final l = context.l10n;
    final actions = widget.actions;
    if (actions == null || _busy) return;
    _unfocus();
    final fault = _fault(l);
    if (fault != null) {
      setState(() => _error = fault);
      return;
    }
    final draft = _draft(_length!);
    final id = _id;
    final held = _pattern ?? _last;
    if (id != null && _made == null && !_dirty) {
      _close();
      return;
    }
    // A pattern that is new or switched on may hide another one. Where
    // the answer to filing is out, the person was asked already.
    final wasActive = id != null && (held?.active ?? _madeAs!.active);
    if (draft.active && !wasActive && !_open) {
      final other = overlappingPattern(
        widget.patterns,
        from: draft.validFrom,
        until: draft.validUntil,
        except: id,
      );
      if (other != null) {
        final sure = await confirmAction(
          context,
          title: l.schedulePatternOverlapTitle(other.name),
          detail: l.schedulePatternOverlapBody,
          confirm: l.schedulePatternOverlapConfirm,
        );
        if (!sure || !mounted) return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    ScheduleRefusal? failure;
    if (id == null) {
      final print = '${draft.details()}';
      if (_sent != null && _sent != print) _key = const Uuid().v4();
      _sent = print;
      final made = await actions.add(draft, _key);
      failure = made.failure;
      if (made.id != null && failure != null) {
        // From here on the page changes the pattern there is.
        _made = made.id;
        _madeAs = PatternDraft(
          name: draft.name,
          anchor: draft.anchor,
          cycle: draft.cycle,
          validFrom: draft.validFrom,
          validUntil: draft.validUntil,
          active: draft.active,
        );
      }
    } else {
      failure = await actions.change(
        id,
        held == null ? _madeAs! : PatternDraft.of(held),
        draft,
      );
    }
    if (!mounted) return;
    if (failure == null) {
      _close();
      return;
    }
    final text = failure is ScheduleFailure
        ? scheduleFailureText(l, failure)
        : '$failure';
    setState(() {
      _busy = false;
      _last = _pattern ?? _last;
      _open = _id == null && failure == ScheduleFailure.unanswered;
      // What is left of a pattern that was filed is a change of it.
      _error = id == null && _made != null
          ? '${l.schedulePatternMadeNoDays}\n$text'
          : text;
    });
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final actions = widget.actions;
    final id = _id;
    if (actions == null || id == null || _busy) return;
    _unfocus();
    final sure = await confirmAction(
      context,
      title: l.schedulePatternDeleteTitle(
        (_pattern ?? _last)?.name ?? _name.text.trim(),
      ),
      detail: l.schedulePatternDeleteBody,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await actions.delete(id);
    if (!mounted) return;
    if (failure == null) {
      _close();
      return;
    }
    setState(() {
      _busy = false;
      _error = failure is ScheduleFailure
          ? scheduleFailureText(l, failure)
          : '$failure';
    });
  }

  Future<void> _addShift(int position) async {
    final l = context.l10n;
    _unfocus();
    final picked = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(l.scheduleShiftType),
        children: [
          for (final type in widget.types)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(type.id),
              child: Text(shiftTypeText(l, type)),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _error = null;
      _days.putIfAbsent(position, () => []).add(_Shift(picked));
    });
  }

  void _removeShift(int position, _Shift shift) {
    setState(() {
      _error = null;
      _days[position]?.remove(shift);
    });
    // Its fields may still be on the screen for this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => shift.dispose());
  }

  /// Which days fall away with their shifts when the cycle is saved as
  /// short as it is entered; `null` where none does.
  String? _dropped(AppLocalizations l) {
    final behind = [
      for (final position in _days.keys)
        if (position >= _shown && _shiftsAt(position).isNotEmpty) position,
    ];
    if (behind.isEmpty) return null;
    var last = behind.reduce((a, b) => a > b ? a : b) + 1;
    final before = (_pattern ?? _last)?.cycle ?? 0;
    if (before > last) last = before;
    return last == _shown + 1
        ? l.schedulePatternDroppedOne(last)
        : l.schedulePatternDropped(_shown + 1, last);
  }

  Widget _dayTile(
    String label,
    DateTime? day, {
    required ValueChanged<DateTime?> onChanged,
    bool clears = false,
  }) {
    final l = context.l10n;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(
        day == null ? l.schedulePatternNoDay : scheduleDayText(l, day),
      ),
      trailing: clears && day != null && !_fixed
          ? IconButton(
              tooltip: l.schedulePatternClearDay(label),
              icon: const Icon(Icons.clear),
              onPressed: () => setState(() {
                _error = null;
                onChanged(null);
              }),
            )
          : null,
      onTap: _fixed
          ? null
          : () async {
              final picked = await _pick(day);
              if (picked == null || !mounted) return;
              setState(() {
                _error = null;
                onChanged(picked);
              });
            },
    );
  }

  /// One day of the cycle: its next date, its shifts, and a way to add
  /// one.
  Widget _day(int position) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final shifts = _shiftsAt(position);
    final next = cycleDayDate(
      _anchor,
      _shown,
      position,
      _today,
      from: _from,
      until: _until,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            // Read as the heading it is, not together with the first
            // shift of the day.
            container: true,
            header: true,
            child: Text(
              l.schedulePatternDayHeader(
                position + 1,
                DateFormat.MMMEd(l.localeName).format(next),
              ),
              style: theme.textTheme.titleSmall,
            ),
          ),
          if (shifts.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l.scheduleFree,
                style: theme.textTheme.bodyMedium?.copyWith(color: muted),
              ),
            ),
          for (final shift in shifts)
            _shiftRow(position, shift, _typeOf(shift.typeId)!),
          if (!_fixed && widget.types.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                // Its own node, also on a day off where nothing else of
                // the day can be tapped.
                container: true,
                label: l.schedulePatternShiftAddAt(position + 1),
                excludeSemantics: true,
                button: true,
                onTap: () => _addShift(position),
                child: TextButton.icon(
                  onPressed: () => _addShift(position),
                  icon: const Icon(Icons.add),
                  label: Text(l.schedulePatternShiftAdd),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _shiftRow(int position, _Shift shift, ShiftType type) {
    final l = context.l10n;
    return Padding(
      key: ValueKey(shift.uid),
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              children: [
                DropdownButtonFormField<int>(
                  // A field holds on to its value: where the kinds change,
                  // it starts again with what is still there.
                  key: ValueKey(
                    '${shift.uid}|'
                    '${widget.types.map((type) => type.id).join(',')}',
                  ),
                  initialValue: shift.typeId,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l.scheduleShiftType),
                  items: [
                    for (final each in widget.types)
                      DropdownMenuItem(
                        value: each.id,
                        child: Text(
                          shiftTypeText(l, each),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onTap: _unfocus,
                  onChanged: _fixed
                      ? null
                      : (choice) => setState(() {
                          _error = null;
                          if (choice != null) shift.typeId = choice;
                        }),
                ),
                for (final field in type.fields)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextField(
                      controller: shift.valueOf(field.id),
                      enabled: !_fixed,
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(patternValueMax),
                      ],
                      decoration: InputDecoration(labelText: field.name),
                      onChanged: (_) => setState(() => _error = null),
                    ),
                  ),
              ],
            ),
          ),
          if (!_fixed)
            IconButton(
              tooltip: l.schedulePatternShiftRemove(position + 1),
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _removeShift(position, shift),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final writes = widget.actions != null;
    final title = widget.id == null
        ? l.schedulePatternNew
        : l.schedulePatternEdit;
    // A pattern the device never held is none of the person's own.
    if (widget.id != null && _last == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              l.schedulePatternGoneTitle,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final error = _error;
    final dropped = _dropped(l);
    Widget note(String text, {Color? color}) => Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 4),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(color: color ?? muted),
      ),
    );
    final top = <Widget>[
      if (widget.person case final person?)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            l.scheduleForPerson(person),
            style: theme.textTheme.bodyMedium?.copyWith(color: muted),
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: TextField(
          controller: _name,
          enabled: !_fixed,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(patternNameMax)],
          decoration: InputDecoration(labelText: l.scheduleTypeName),
          onChanged: (_) => setState(() => _error = null),
        ),
      ),
      _dayTile(
        l.schedulePatternAnchor,
        _anchor,
        onChanged: (day) => _anchor = day ?? _anchor,
      ),
      TextField(
        controller: _cycle,
        enabled: !_fixed,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
        ],
        decoration: InputDecoration(labelText: l.schedulePatternCycle),
        onChanged: (_) => setState(() {
          _error = null;
          _shown = _length ?? _shown;
        }),
      ),
      if (dropped != null) note(dropped, color: scheme.error),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l.schedulePatternActive),
        subtitle: Text(l.schedulePatternActiveHint),
        value: _active,
        onChanged: _fixed
            ? null
            : (value) => setState(() {
                _error = null;
                _active = value;
              }),
      ),
      _dayTile(
        l.schedulePatternValidFrom,
        _from,
        clears: true,
        onChanged: (day) => _from = day,
      ),
      _dayTile(
        l.schedulePatternValidUntil,
        _until,
        clears: true,
        onChanged: (day) => _until = day,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Semantics(
          header: true,
          child: Text(
            l.schedulePatternDays,
            style: theme.textTheme.titleMedium,
          ),
        ),
      ),
      note(l.schedulePatternDaysHint(_shown)),
      if (writes && widget.types.isEmpty) note(l.schedulePatternNoTypes),
    ];
    return FormGuard(
      // While saving the page stays: what the server answers belongs to it.
      canPop: !_busy && (_closing || !writes || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: [
            // A page that is closing has nothing more to send.
            if (_closing)
              const SizedBox.shrink()
            else if (_busy)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (writes)
              TextButton(onPressed: _save, child: Text(l.save)),
          ],
        ),
        body: Column(
          children: [
            // What went wrong stays in sight, however long the cycle is.
            if (error != null)
              Semantics(
                liveRegion: true,
                child: Container(
                  width: double.infinity,
                  color: scheme.errorContainer,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Text(
                    error,
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
              ),
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList.list(children: top),
                  ),
                  SliverList.builder(
                    itemCount: _shown,
                    itemBuilder: (context, position) => _day(position),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                      child: writes && _id != null
                          ? Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: _busy || _closing ? null : _delete,
                                icon: const Icon(Icons.delete_outline),
                                label: Text(l.delete),
                                style: TextButton.styleFrom(
                                  foregroundColor: scheme.error,
                                ),
                              ),
                            )
                          : null,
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
