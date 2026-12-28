import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/icons/icon_picker_sheet.dart';
import '../../core/icons/lucide.dart';
import '../../core/providers.dart';
import '../../core/schedule/schedule_days.dart';
import '../../core/schedule/schedule_held.dart';
import '../../core/schedule/schedule_presets.dart';
import '../../core/schedule/schedule_writer.dart';
import '../../core/widgets/common.dart';
import '../../core/look/clock.dart';
import '../../l10n/app_localizations.dart';
import 'schedule_screen.dart';
import 'schedule_sheets.dart';

/// The ready-made templates the household does not offer, as the last
/// sync read them; none until then.
final scheduleHiddenTemplatesProvider = StreamProvider<Set<String>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)
        ..where((m) => m.key.equals(scheduleHiddenTemplatesKey)))
      .watchSingleOrNull()
      .map((row) {
        try {
          final keys = jsonDecode(row?.value ?? '[]');
          return keys is List ? keys.whereType<String>().toSet() : <String>{};
        } on FormatException {
          return <String>{};
        }
      });
});

/// How the web app names a ready-made kind of shift.
String shiftPresetLabel(AppLocalizations l, String key) => switch (key) {
  'early' => l.shiftPresetEarly,
  'late' => l.shiftPresetLate,
  'night' => l.shiftPresetNight,
  'day' => l.shiftPresetDay,
  'fullDay' => l.shiftPresetFullDay,
  'vacation' => l.shiftPresetVacation,
  'sick' => l.shiftPresetSick,
  'period1' => l.shiftPresetPeriod1,
  'period2' => l.shiftPresetPeriod2,
  'period3' => l.shiftPresetPeriod3,
  'period4' => l.shiftPresetPeriod4,
  'exam' => l.shiftPresetExam,
  'lecture' => l.shiftPresetLecture,
  'seminar' => l.shiftPresetSeminar,
  'lab' => l.shiftPresetLab,
  _ => '',
};

/// Its short code in the language of the app; figures are the same in
/// every language.
String shiftPresetCode(AppLocalizations l, ShiftPreset preset) =>
    shiftPresetFigures[preset.key] ??
    switch (preset.key) {
      'early' => l.shiftPresetCodeEarly,
      'late' => l.shiftPresetCodeLate,
      'night' => l.shiftPresetCodeNight,
      'day' => l.shiftPresetCodeDay,
      'vacation' => l.shiftPresetCodeVacation,
      'sick' => l.shiftPresetCodeSick,
      'exam' => l.shiftPresetCodeExam,
      'lecture' => l.shiftPresetCodeLecture,
      'seminar' => l.shiftPresetCodeSeminar,
      'lab' => l.shiftPresetCodeLab,
      _ => preset.code,
    };

/// How the web app names a template.
String shiftTemplateLabel(AppLocalizations l, String key) => switch (key) {
  'work' => l.householdOptionsTemplateWork,
  'school' => l.householdOptionsTemplateSchool,
  _ => l.householdOptionsTemplateUniversity,
};

/// [preset] as a kind of shift to file.
ShiftTypeDraft shiftPresetDraft(AppLocalizations l, ShiftPreset preset) =>
    ShiftTypeDraft(
      name: shiftPresetLabel(l, preset.key),
      shortCode: shiftPresetCode(l, preset),
      start: preset.start,
      end: preset.end,
      color: preset.color,
      icon: preset.icon,
    );

/// What the page of the kinds of shift can ask the server for. Every call
/// answers `null`, or without a failure, when it went through.
class ScheduleSetupActions {
  const ScheduleSetupActions({
    required this.addType,
    required this.changeType,
    required this.deleteType,
    required this.addField,
    required this.renameField,
    required this.deleteField,
    this.addTypes,
  });

  /// Files several kinds at once, each under its key, and answers how
  /// many there are now; without it the page offers no templates.
  final Future<({int made, ScheduleFailure? failure})> Function(
    List<ShiftTypeDraft> drafts,
    List<String> keys,
  )?
  addTypes;

  /// Files a kind under a key that names the try; names the kind as soon
  /// as there is one, even where its fields could not be attached.
  final Future<({int? id, ScheduleFailure? failure})> Function(
    ShiftTypeDraft draft,
    String key,
  )
  addType;

  /// Writes what differs between `before` and the draft.
  final Future<ScheduleFailure?> Function(
    int id,
    ShiftTypeDraft before,
    ShiftTypeDraft draft,
  )
  changeType;
  final Future<ScheduleFailure?> Function(int id) deleteType;

  /// Files an extra field under a key that names the try.
  final Future<ScheduleFailure?> Function(String name, String key) addField;
  final Future<ScheduleFailure?> Function(int id, String name) renameField;
  final Future<ScheduleFailure?> Function(int id) deleteField;
}

/// The kinds of shift and the extra fields of the household. Who may write
/// the schedule files new ones and changes those the account filed.
class ScheduleSetupScreen extends ConsumerWidget {
  const ScheduleSetupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final held = ref.watch(scheduleHeldProvider);
    final writer = ref.watch(scheduleWriterProvider);
    final session = ref.watch(authProvider).value;
    final mayWrite = session?.canWrite(scheduleArea) ?? false;
    return Scaffold(
      appBar: AppBar(title: Text(l.scheduleSetupTitle)),
      body: held == null
          ? const Center(child: CircularProgressIndicator())
          : ScheduleSetupPage(
              types: held.types,
              fields: held.fields,
              members: held.members,
              userId: session?.account.user.id ?? -1,
              hiddenTemplates:
                  ref.watch(scheduleHiddenTemplatesProvider).value ?? const {},
              actions: !mayWrite || writer == null
                  ? null
                  : ScheduleSetupActions(
                      addTypes: writer.addTypes,
                      addType: writer.addType,
                      changeType: writer.changeType,
                      deleteType: writer.deleteType,
                      addField: writer.addField,
                      renameField: writer.renameField,
                      deleteField: writer.deleteField,
                    ),
            ),
    );
  }
}

/// The two lists of the page. Without [actions] it only shows them.
class ScheduleSetupPage extends StatefulWidget {
  const ScheduleSetupPage({
    super.key,
    required this.types,
    required this.fields,
    required this.members,
    required this.userId,
    required this.actions,
    this.hiddenTemplates = const {},
  });

  final List<ShiftType> types;
  final List<CustomField> fields;
  final List<ScheduleMember> members;

  /// The ready-made templates the household does not offer.
  final Set<String> hiddenTemplates;

  /// The signed-in person: only what they filed is theirs to change.
  final int userId;
  final ScheduleSetupActions? actions;

  @override
  State<ScheduleSetupPage> createState() => _ScheduleSetupPageState();
}

class _ScheduleSetupPageState extends State<ScheduleSetupPage> {
  /// What an open sheet follows while the device reads the schedule again.
  late final _held = ValueNotifier((
    types: widget.types,
    fields: widget.fields,
  ));

  @override
  void didUpdateWidget(ScheduleSetupPage old) {
    super.didUpdateWidget(old);
    // An open sheet is told once this page is built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _held.value = (types: widget.types, fields: widget.fields);
    });
  }

  @override
  void dispose() {
    _held.dispose();
    super.dispose();
  }

  /// The template whose kinds are being filed.
  String? _filing;

  /// Files what the household lacks of [template] and says how many kinds
  /// that were, as the web app does. A kind that is there already (by
  /// code, name or icon with colour) is left out, so that a second tap
  /// files nothing twice.
  Future<void> _quickStart(String template) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final addTypes = widget.actions?.addTypes;
    if (addTypes == null || _filing != null) return;
    final codes = {
      for (final presets in shiftPresetTemplates.values)
        for (final preset in presets) preset.key: shiftPresetCode(l, preset),
    };
    final drafts = [
      for (final preset
          in shiftPresetTemplates[template] ?? const <ShiftPreset>[])
        if (!shiftPresetThere(
          preset,
          widget.types,
          name: shiftPresetLabel(l, preset.key),
          code: codes[preset.key]!,
          otherCodes: {
            for (final MapEntry(:key, :value) in codes.entries)
              if (key != preset.key) value,
          },
        ))
          shiftPresetDraft(l, preset),
    ];
    var made = 0;
    ScheduleFailure? failure;
    if (drafts.isNotEmpty) {
      setState(() => _filing = template);
      final answer = await addTypes(drafts, [
        for (final _ in drafts) const Uuid().v4(),
      ]);
      made = answer.made;
      failure = answer.failure;
      if (mounted) setState(() => _filing = null);
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            failure != null
                ? scheduleFailureText(l, failure)
                : made > 0
                ? l.scheduleQuickStartCreated(made)
                : l.scheduleQuickStartNothingNew,
          ),
        ),
      );
  }

  /// Whose a kind or a field is, where it is not the person's own.
  String? _owner(int? by) {
    final l = context.l10n;
    if (by == widget.userId) return null;
    if (by == null) return l.scheduleOrphaned;
    for (final member in widget.members) {
      if (member.id == by) return l.scheduleOwnedBy(member.name);
    }
    return l.scheduleOwnedByOther;
  }

  // A sheet keeps the actions it was opened with: where the right to
  // write goes while it is open, the server says so.
  Future<void> _openType(ShiftType? type) {
    final actions = widget.actions!;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => ValueListenableBuilder(
        valueListenable: _held,
        builder: (context, held, _) => ShiftTypeSheet(
          type: type,
          types: held.types,
          fields: held.fields,
          actions: actions,
          hiddenTemplates: widget.hiddenTemplates,
        ),
      ),
    );
  }

  Future<void> _openField(CustomField? field) {
    final actions = widget.actions!;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => ShiftFieldSheet(field: field, actions: actions),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final writes = widget.actions != null;
    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Semantics(
        header: true,
        child: Text(text, style: theme.textTheme.titleSmall),
      ),
    );
    Widget hint(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(color: muted),
      ),
    );
    Widget add(String label, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonalIcon(
          onPressed: onTap,
          icon: const Icon(Icons.add),
          label: Text(label),
        ),
      ),
    );
    final templates = widget.actions?.addTypes == null
        ? const <String>[]
        : shownShiftTemplates(widget.hiddenTemplates);
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        header(l.scheduleTypesHeader),
        // As the web app's empty state: who may write is told how to
        // start, the others only that there is none.
        if (widget.types.isEmpty && writes) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              l.scheduleTypesEmptyTitle,
              style: theme.textTheme.titleMedium,
            ),
          ),
          hint(l.scheduleTypesEmptyDescription),
        ] else if (widget.types.isEmpty)
          hint(l.scheduleTypesEmpty),
        for (final type in widget.types)
          ListTile(
            leading: ShiftTypeMark(
              color: type.color,
              code: type.shortCode,
              icon: type.icon,
            ),
            title: Text(
              lucideKnows(type.icon)
                  ? shiftKindLabel(type.name, type.shortCode)
                  : type.name,
            ),
            subtitle: _lines([
              shiftTypeTimes(l, type),
              if (type.fields.isNotEmpty)
                [for (final field in type.fields) field.name].join(', '),
              _owner(type.createdBy),
            ]),
            onTap: writes && type.createdBy == widget.userId
                ? () => _openType(type)
                : null,
          ),
        if (writes) add(l.scheduleTypeAdd, () => _openType(null)),
        if (templates.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.scheduleQuickStart,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final template in templates)
                      OutlinedButton.icon(
                        key: ValueKey('quick start $template'),
                        onPressed: _filing != null
                            ? null
                            : () => _quickStart(template),
                        icon: _filing == template
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.auto_awesome_outlined, size: 18),
                        label: Text(shiftTemplateLabel(l, template)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        header(l.scheduleFieldsHeader),
        if (widget.fields.isEmpty) hint(l.scheduleFieldsEmpty),
        for (final field in widget.fields)
          ListTile(
            title: Text(field.name),
            subtitle: _lines([_owner(field.createdBy)]),
            onTap: writes && field.createdBy == widget.userId
                ? () => _openField(field)
                : null,
          ),
        if (writes) add(l.scheduleFieldAdd, () => _openField(null)),
      ],
    );
  }

  Widget? _lines(List<String?> lines) {
    final shown = lines.nonNulls.toList();
    return shown.isEmpty ? null : Text(shown.join('\n'));
  }
}

/// The times a kind of shift keeps; `null` where it keeps none.
String? shiftTypeTimes(AppLocalizations l, ShiftType type) {
  final start = type.start;
  final end = type.end;
  if (start == null) return null;
  if (end == null) return l.eventTimeFrom(clockOfText(start, l.localeName));
  return end.compareTo(start) <= 0
      ? l.todayShiftUntilTomorrow(
          clockOfText(start, l.localeName),
          clockOfText(end, l.localeName),
        )
      : l.eventTimeRange(
          clockOfText(start, l.localeName),
          clockOfText(end, l.localeName),
        );
}

/// The colour of a kind of shift with its short code in it.
class ShiftTypeMark extends StatelessWidget {
  const ShiftTypeMark({super.key, required this.color, this.code, this.icon});

  final String? color;
  final String? code;

  /// A Lucide icon; where the app knows it, it stands instead of the code.
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final tone = parseHexColor(
      color ?? shiftTypeColorDefault,
      fallback: Theme.of(context).colorScheme.primary,
    );
    return CircleAvatar(
      backgroundColor: tone.withValues(alpha: 0.15),
      // The short code is read out with the row, the clock is not.
      child: lucideKnows(icon)
          ? LucideIcon(icon!, color: tone, size: 22)
          : code == null
          ? ExcludeSemantics(child: Icon(Icons.schedule, color: tone))
          : FittedBox(
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Text(
                  code!,
                  style: TextStyle(color: tone, fontWeight: FontWeight.w600),
                ),
              ),
            ),
    );
  }
}

/// What the two sheets share: sending, the message of a failure, the key
/// of a try, and holding what was sent while its answer is out.
mixin _SetupSheet<T extends StatefulWidget> on State<T> {
  var _busy = false;
  String? _error;

  /// A new row was sent and no answer came: it stays as it was sent, so
  /// that the next try is the same one.
  var _open = false;
  String _key = const Uuid().v4();

  bool get _fixed => _busy || _open;

  /// Sends and closes when it went through.
  Future<void> _run(
    Future<ScheduleFailure?> Function() send, {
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
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _open = waits && failure == ScheduleFailure.unanswered;
      if (!_open) _key = const Uuid().v4();
      _error = scheduleFailureText(l, failure);
    });
  }

  List<Widget> _errorLine() => [
    if (_error case final error?) ...[
      const SizedBox(height: 12),
      Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
    ],
  ];

  /// "Löschen" where [onDelete] is given, "Abbrechen" and "Speichern".
  Widget _actions({VoidCallback? onDelete, required VoidCallback onSave}) {
    final l = context.l10n;
    return Row(
      children: [
        if (onDelete != null)
          TextButton(
            onPressed: _busy ? null : onDelete,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(l.delete),
          ),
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

  Widget _frame(String title, List<Widget> children) => SingleChildScrollView(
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
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        const SizedBox(height: 12),
        ...children,
      ],
    ),
  );
}

/// Asks for a kind of shift: its name, short code, times, colour and the
/// extra fields it asks for at each shift. Opened with a [type] it changes
/// or deletes that one. [types] and [fields] are what the device holds
/// now; the sheet follows them.
class ShiftTypeSheet extends StatefulWidget {
  const ShiftTypeSheet({
    super.key,
    this.type,
    required this.types,
    required this.fields,
    required this.actions,
    this.hiddenTemplates = const {},
  });

  final ShiftType? type;
  final List<ShiftType> types;
  final List<CustomField> fields;
  final ScheduleSetupActions actions;

  /// The ready-made templates the household does not offer: their kinds
  /// are not offered for a new one either.
  final Set<String> hiddenTemplates;

  @override
  State<ShiftTypeSheet> createState() => _ShiftTypeSheetState();
}

class _ShiftTypeSheetState extends State<ShiftTypeSheet>
    with _SetupSheet<ShiftTypeSheet> {
  late final _name = TextEditingController(text: widget.type?.name);
  late final _code = TextEditingController(text: widget.type?.shortCode);
  late var _timed = widget.type?.start != null && widget.type?.end != null;
  late String _start = widget.type?.start ?? '08:00';
  late String _end = widget.type?.end ?? '16:00';
  late String _color = widget.type?.color ?? shiftTypeColorDefault;

  /// The icon the person chose here; until then the sheet follows the
  /// device, so that one set elsewhere meanwhile is not written back.
  String? _chosenIcon;
  var _iconChosen = false;

  String? get _icon => _iconChosen ? _chosenIcon : _type?.icon;
  late var _attached = [...?widget.type?.fields];

  /// The ready-made kind chosen for a new one; empty for none.
  var _preset = '';

  /// Fills the form with the ready-made kind [key], as the web app does:
  /// name, short code, times, colour and icon. "Eigene Eingabe" leaves
  /// what stands there.
  void _applyPreset(String key) {
    final l = context.l10n;
    ShiftPreset? chosen;
    for (final group in shiftPresetGroups(widget.hiddenTemplates)) {
      for (final preset in group.presets) {
        if (preset.key == key) chosen = preset;
      }
    }
    final preset = chosen;
    setState(() {
      _preset = key;
      if (preset == null) return;
      _name.text = shiftPresetLabel(l, preset.key);
      _code.text = shiftPresetCode(l, preset);
      _timed = preset.start != null && preset.end != null;
      if (_timed) {
        _start = preset.start!;
        _end = preset.end!;
      }
      _color = preset.color;
      _chosenIcon = preset.icon;
      _iconChosen = true;
    });
  }

  /// The kind this sheet filed while its fields could not be attached,
  /// and what the server holds of it since.
  int? _made;
  ShiftTypeDraft? _madeAs;

  /// The kind the sheet is about, as the device holds it now.
  ShiftType? get _type {
    final id = _made ?? widget.type?.id;
    if (id == null) return null;
    for (final type in widget.types) {
      if (type.id == id) return type;
    }
    return widget.type;
  }

  /// The fields that hang at the kind and still exist, under the names
  /// they have now.
  List<ShiftField> get _fields {
    final known = {
      for (final field in [...?_type?.fields]) field.id: field.name,
      for (final field in widget.fields) field.id: field.name,
    };
    return [
      for (final field in _attached)
        if (known[field.id] case final name?)
          ShiftField(id: field.id, name: name, overlay: field.overlay),
    ];
  }

  ShiftTypeDraft get _draft => ShiftTypeDraft(
    name: _name.text,
    shortCode: _code.text,
    start: _timed ? _start : null,
    end: _timed ? _end : null,
    color: _color,
    icon: _icon,
    fields: _fields,
  );

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _pickIcon() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final choice = await showIconPicker(context, current: _icon);
    if (choice == null || !mounted) return;
    setState(() {
      _chosenIcon = choice.name;
      _iconChosen = true;
    });
  }

  /// Lets go of the text field, so that the keyboard does not come back
  /// once a choice is made.
  void _unfocus() => FocusManager.instance.primaryFocus?.unfocus();

  Future<void> _pickTime({required bool start}) async {
    _unfocus();
    final held = (start ? _start : _end).split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.parse(held[0]),
        minute: int.parse(held[1]),
      ),
      helpText: start
          ? context.l10n.scheduleTypeStart
          : context.l10n.scheduleTypeEnd,
    );
    if (picked == null || !mounted) return;
    final text =
        '${'${picked.hour}'.padLeft(2, '0')}:'
        '${'${picked.minute}'.padLeft(2, '0')}';
    setState(() => start ? _start = text : _end = text);
  }

  void _move(int index, int by) => setState(() {
    final fields = _fields;
    final field = fields.removeAt(index);
    fields.insert(index + by, field);
    _attached = fields;
  });

  Future<void> _save() async {
    final l = context.l10n;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = l.scheduleFaultName);
      return;
    }
    final draft = _draft;
    final id = _made ?? widget.type?.id;
    if (id != null) {
      final type = _type;
      final before = _made != null && type?.id != _made
          ? _madeAs!
          : ShiftTypeDraft.of(type!);
      if ('${before.details()}' == '${draft.details()}' &&
          '${before.attachment()}' == '${draft.attachment()}') {
        Navigator.of(context).pop();
        return;
      }
      await _run(() => widget.actions.changeType(id, before, draft));
      return;
    }
    await _run(() async {
      final made = await widget.actions.addType(draft, _key);
      if (made.id != null && made.failure != null) {
        // From here on the sheet changes the kind there is.
        _made = made.id;
        _madeAs = ShiftTypeDraft(
          name: draft.name,
          shortCode: draft.shortCode,
          start: draft.start,
          end: draft.end,
          color: draft.color,
          icon: draft.icon,
        );
      }
      return made.failure;
    }, waits: true);
    if (mounted && _made != null && _error != null) {
      setState(() {
        // What is left is a change, and that may be entered anew.
        _open = false;
        _error = '${l.scheduleTypeMadeNoFields}\n$_error';
      });
    }
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final type = _type!;
    final sure = await confirmAction(
      context,
      title: l.scheduleTypeDeleteTitle(type.name),
      detail: l.scheduleTypeDeleteBody,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run(() => widget.actions.deleteType(type.id));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fields = _fields;
    final rest = [
      for (final field in widget.fields)
        if (!fields.any((attached) => attached.id == field.id)) field,
    ];
    // A colour from elsewhere stays to choose beside those of the app.
    final own = _type?.color;
    final tones = [
      ...shiftTypeColors,
      if (own != null &&
          !shiftTypeColors.any((c) => c.toLowerCase() == own.toLowerCase()))
        own,
    ];
    return _frame(
      widget.type == null ? l.scheduleTypeNew : l.scheduleShiftType,
      [
        // Only a new kind starts from a ready-made one.
        if (widget.type == null && _made == null) ...[
          DropdownButtonFormField<String>(
            key: const ValueKey('shift preset'),
            initialValue: _preset,
            isExpanded: true,
            decoration: InputDecoration(labelText: l.schedulePreset),
            items: [
              DropdownMenuItem(value: '', child: Text(l.schedulePresetCustom)),
              for (final group in shiftPresetGroups(
                widget.hiddenTemplates,
              )) ...[
                DropdownMenuItem(
                  value: 'group ${group.template}',
                  enabled: false,
                  child: Text(
                    group.template == null
                        ? l.schedulePresetShared
                        : shiftTemplateLabel(l, group.template!),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                for (final preset in group.presets)
                  DropdownMenuItem(
                    value: preset.key,
                    child: Text(shiftPresetLabel(l, preset.key)),
                  ),
              ],
            ],
            onChanged: _fixed ? null : (key) => _applyPreset(key ?? ''),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _name,
          enabled: !_fixed,
          autofocus: widget.type == null,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(shiftTypeNameMax)],
          decoration: InputDecoration(labelText: l.scheduleTypeName),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _code,
          enabled: !_fixed,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [LengthLimitingTextInputFormatter(shiftTypeCodeMax)],
          decoration: InputDecoration(labelText: l.scheduleTypeCode),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l.scheduleTypeTimes),
          value: _timed,
          onChanged: _fixed ? null : (on) => setState(() => _timed = on),
        ),
        if (_timed)
          Row(
            children: [
              for (final start in const [true, false])
                Expanded(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      start ? l.scheduleTypeStart : l.scheduleTypeEnd,
                    ),
                    subtitle: Text(
                      clockOfText(start ? _start : _end, l.localeName),
                    ),
                    onTap: _fixed ? null : () => _pickTime(start: start),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 8),
        Text(l.scheduleTypeColor, style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (index, tone) in tones.indexed)
              Semantics(
                label: '${l.scheduleTypeColor} ${index + 1}',
                selected: tone.toLowerCase() == _color.toLowerCase(),
                button: true,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _fixed ? null : () => setState(() => _color = tone),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: tone.toLowerCase() == _color.toLowerCase()
                            ? scheme.onSurface
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: parseHexColor(tone),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(l.scheduleTypeIcon, style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          // One control, as in the web app: the icon, or the plus of the
          // picker it opens.
          child: OutlinedButton.icon(
            onPressed: _fixed ? null : _pickIcon,
            icon: lucideKnows(_icon)
                ? LucideIcon(_icon!, size: 20)
                : const Icon(Icons.add),
            label: Text(
              _icon == null || lucideKnows(_icon)
                  ? l.scheduleTypeChooseIcon
                  : _icon!,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(l.scheduleFieldsHeader, style: theme.textTheme.labelLarge),
        if (widget.fields.isEmpty && fields.isEmpty) ...[
          const SizedBox(height: 8),
          Text(
            l.scheduleTypeNoFields,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        for (final (index, field) in fields.indexed) ...[
          Row(
            children: [
              Expanded(
                child: Text(field.name, style: theme.textTheme.bodyLarge),
              ),
              IconButton(
                tooltip: l.scheduleTypeFieldUp(field.name),
                onPressed: _fixed || index == 0 ? null : () => _move(index, -1),
                icon: const Icon(Icons.arrow_upward),
              ),
              IconButton(
                tooltip: l.scheduleTypeFieldDown(field.name),
                onPressed: _fixed || index == fields.length - 1
                    ? null
                    : () => _move(index, 1),
                icon: const Icon(Icons.arrow_downward),
              ),
              IconButton(
                tooltip: l.scheduleTypeFieldDetach(field.name),
                onPressed: _fixed
                    ? null
                    : () => setState(
                        () => _attached = [...fields]..removeAt(index),
                      ),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(l.scheduleTypeFieldOverlay),
            value: field.overlay,
            onChanged: _fixed
                ? null
                : (on) => setState(
                    () => _attached = [
                      for (final each in fields)
                        each.id == field.id
                            ? ShiftField(
                                id: each.id,
                                name: each.name,
                                overlay: on,
                              )
                            : each,
                    ],
                  ),
          ),
        ],
        if (rest.isNotEmpty) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            // A new choice each time: what was picked leaves the list.
            key: ValueKey([for (final field in rest) field.id].join(',')),
            initialValue: null,
            isExpanded: true,
            decoration: InputDecoration(labelText: l.scheduleTypeFieldAttach),
            onTap: _unfocus,
            items: [
              for (final field in rest)
                DropdownMenuItem(value: field.id, child: Text(field.name)),
            ],
            onChanged: _fixed
                ? null
                : (id) {
                    final field = rest.where((f) => f.id == id).firstOrNull;
                    if (field == null) return;
                    setState(
                      () => _attached = [
                        ...fields,
                        ShiftField(id: field.id, name: field.name),
                      ],
                    );
                  },
          ),
        ],
        ..._errorLine(),
        const SizedBox(height: 16),
        _actions(onDelete: widget.type == null ? null : _delete, onSave: _save),
      ],
    );
  }
}

/// Asks for the name of an extra field. Opened with a [field] it renames
/// or deletes that one.
class ShiftFieldSheet extends StatefulWidget {
  const ShiftFieldSheet({super.key, this.field, required this.actions});

  final CustomField? field;
  final ScheduleSetupActions actions;

  @override
  State<ShiftFieldSheet> createState() => _ShiftFieldSheetState();
}

class _ShiftFieldSheetState extends State<ShiftFieldSheet>
    with _SetupSheet<ShiftFieldSheet> {
  late final _name = TextEditingController(text: widget.field?.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = context.l10n.scheduleFaultName);
      return;
    }
    final field = widget.field;
    if (field == null) {
      await _run(() => widget.actions.addField(name, _key), waits: true);
    } else if (name == field.name) {
      Navigator.of(context).pop();
    } else {
      await _run(() => widget.actions.renameField(field.id, name));
    }
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final field = widget.field!;
    final sure = await confirmAction(
      context,
      title: l.scheduleFieldDeleteTitle(field.name),
      detail: l.scheduleFieldDeleteBody,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run(() => widget.actions.deleteField(field.id));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return _frame(
      widget.field == null ? l.scheduleFieldNew : l.scheduleFieldEdit,
      [
        TextField(
          controller: _name,
          enabled: !_fixed,
          autofocus: widget.field == null,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [
            LengthLimitingTextInputFormatter(customFieldNameMax),
          ],
          decoration: InputDecoration(labelText: l.scheduleTypeName),
          onSubmitted: (_) => _save(),
        ),
        ..._errorLine(),
        const SizedBox(height: 16),
        _actions(
          onDelete: widget.field == null ? null : _delete,
          onSave: _save,
        ),
      ],
    );
  }
}
