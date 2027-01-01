import 'dart:async';

import 'package:clock/clock.dart' as system;
import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/server_since.dart';
import '../../core/tasks/routine.dart';
import '../../core/account/own_defaults.dart';
import '../../core/auth/session.dart';
import '../../core/calendar/sync_targets.dart' show SyncTargetChoice;
import '../../core/auth/auth_controller.dart';
import '../../core/tasks/task_repeat.dart';
import '../../core/tasks/task_rotation.dart';
import '../../core/db/database.dart';
import '../../core/documents/documents.dart' show documentsArea;
import '../../core/notes/note_format.dart';
import '../../core/notes/notes.dart';
import '../../core/providers.dart';
import '../../core/reminders/reminders_controller.dart';
import '../../core/reminders/task_reminder_notes.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../core/widgets/reminder_sheet.dart';
import '../notes/note_format_bar.dart';
import '../../core/quick_add/quick_add.dart';
import '../quick_add/quick_title.dart';
import '../../core/tasks/task_archive.dart';
import '../../core/tasks/task_filter.dart';
import '../../core/tasks/task_history.dart';
import 'task_archive_screen.dart' show taskArchiveErrorText;
import 'task_description.dart';
import 'task_done_by.dart';
import 'task_finish.dart';
import 'task_history_view.dart';
import 'task_reminder.dart';
import '../comments/comments_section.dart';
import 'task_documents_section.dart';
import 'task_repeat_sheet.dart';
import 'task_rotation_sheet.dart';
import 'task_tags_field.dart';
import 'tasks_repository.dart';
import 'task_templates_screen.dart';
import 'tasks_screen.dart';
import '../../core/look/clock.dart';

/// Creates a task ([taskId] is `null`) or shows and edits an existing one.
class TaskScreen extends ConsumerStatefulWidget {
  const TaskScreen({super.key, this.taskId, this.startsAsRoutine = false});

  final int? taskId;

  /// A new task begins as a daily routine.
  final bool startsAsRoutine;

  @override
  ConsumerState<TaskScreen> createState() => _TaskScreenState();
}

class _TaskScreenState extends ConsumerState<TaskScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  late final _descriptionFocus = FocusNode()..addListener(_showBar);

  // Tells when a keyboard moved the focus onto a button of the bar.
  late final _barFocus = FocusNode(canRequestFocus: false, skipTraversal: true)
    ..addListener(_showBar);

  /// The person writes the description: asked for the field or is in it.
  /// Until then it stands as the web app shows it and follows what the
  /// device holds.
  var _writing = false;

  /// The bar that writes the marks stands at the lower edge, above the
  /// keyboard, as long as the cursor is in the description.
  var _barShown = false;
  final _subtask = TextEditingController();
  final _subtaskFocus = FocusNode();
  final _points = TextEditingController();

  /// For a new task: the points the form put into the field itself, which
  /// is the household's default as far as the device knows it. They are
  /// only sent when the person changed them.
  var _suggestedPoints = 0;
  var _pointsTouched = false;
  var _pointsTooMany = false;

  var _category = 'misc';
  var _priority = 'none';
  String? _dueDate;

  /// From when the task shows up in the list; only a top-level task.
  String? _startDate;
  String? _dueTime;
  var _assignees = <int>[];

  /// Who sees the task and whether it is locked; a new task starts with the
  /// own defaults until the person chooses.
  var _visibility = TaskVisibility.all;
  var _locked = false;
  var _privacyTouched = false;

  /// Whether the overview counts down to the due date, and whether somebody
  /// tried it without one, which the warning under the switch answers.
  var _countdown = false;
  var _countdownAsked = false;

  /// How the task repeats, and whether from the day it is ticked off.
  late TaskRepeat _repeat = widget.startsAsRoutine
      ? const TaskRule(TaskRepeatFreq.daily)
      : const NoTaskRepeat();

  /// Whether the person chose a repeat here, "none" among them.
  bool _repeatChosen = false;

  /// The server keeps [task] as repeating and names no rule, and nothing
  /// was chosen here yet.
  bool _ruleMissing(TaskRow? task) =>
      !_repeatChosen && _repeat is NoTaskRepeat && (task?.isRecurring ?? false);
  var _fromCompletion = false;

  /// Whether the series is a routine (Yuvomi 2.104.0).
  late bool _routine = widget.startsAsRoutine;
  var _rotation = TaskRotation.none;
  var _tags = const <String>[];

  /// The reminder list chosen in the form; `null` until chosen, which for
  /// a new task means the own default where it is offered.
  String? _syncTarget;

  /// What the form shows for the reminder: taken from what the device knows
  /// until the person chooses. `null` while the device does not know the
  /// reminder and nobody chose.
  ReminderChoice? _reminder;
  var _reminderTouched = false;

  /// What became of asking the server about the reminder when the task was
  /// opened; `null` while the answer is out.
  TaskReminderRead? _reminderRead;

  late final _quick = QuickTitle(
    title: _title,
    read: (text) => parseQuickDateTime(
      text,
      locale: context.l10n.localeName,
      today: system.clock.now(),
      dayFirst: householdFormats.date.startsWith('dmy'),
    ),
    fill: (found) => setState(() {
      // A time alone is meant for the day it is set down.
      _dueDate = found.date ?? _dueDate ?? dayKey(system.clock.now());
      _dueTime = found.time ?? _dueTime;
    }),
  );

  /// The task as it was when its fields were loaded into the form.
  TaskRow? _loaded;
  var _titleMissing = false;

  bool get _isNew => widget.taskId == null;
  TasksRepository get _repository => ref.read(tasksRepositoryProvider);

  @override
  void initState() {
    super.initState();
    final id = widget.taskId;
    if (id != null) {
      unawaited(_readReminder(id));
    } else {
      // The default may arrive after the form opened; it fills the field
      // until the person writes into it.
      ref.listenManual(taskDefaultPointsProvider, (_, next) {
        final suggestion = next.value ?? 0;
        if (_pointsTouched || suggestion == _suggestedPoints) return;
        _suggestedPoints = suggestion;
        _points.text = suggestion > 0 ? '$suggestion' : '';
      }, fireImmediately: true);
      ref.listenManual(taskDefaultsProvider, (_, next) {
        final defaults = next.value;
        if (defaults == null || _privacyTouched) return;
        setState(() {
          _visibility = defaults.visibility;
          _locked = defaults.locked;
        });
      }, fireImmediately: true);
    }
  }

  /// The server only says per task what the person's reminder is, so it is
  /// asked when the task is opened.
  Future<void> _readReminder(int taskId) async {
    final session = ref.read(authProvider).value;
    final read = await ref
        .read(taskReminderNotesProvider)
        .refreshOnOpen(
          ref.read(apiClientProvider),
          taskId,
          calendarReadable: session?.canRead('calendar') ?? false,
        );
    if (mounted) setState(() => _reminderRead = read);
  }

  void _showBar() {
    final inField = _descriptionFocus.hasFocus;
    final show = inField || _barFocus.hasFocus;
    if (show == _barShown && (_writing || !inField)) return;
    setState(() {
      _barShown = show;
      if (inField) _writing = true;
    });
  }

  /// Puts the marks of [format] into the description, as the web app does,
  /// and leaves the cursor in the field.
  void _format(NoteFormat format) {
    setState(
      () =>
          applyNoteFormat(_description, format, noteFormatWords(context.l10n)),
    );
    _descriptionFocus.requestFocus();
  }

  void _writeDescription() {
    setState(() => _writing = true);
    _descriptionFocus.requestFocus();
  }

  /// Until the person writes the description, the field and what a save
  /// compares with follow the device: a tick in it must not be turned back
  /// by saving another field.
  void _follow(TaskRow? task) {
    final loaded = _loaded;
    if (task == null || loaded == null || _writing) return;
    if (task.description == loaded.description) return;
    _loaded = loaded.copyWith(description: Value(task.description));
    _description.text = task.description ?? '';
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _descriptionFocus.dispose();
    _barFocus.dispose();
    _subtask.dispose();
    _subtaskFocus.dispose();
    _points.dispose();
    super.dispose();
  }

  void _load(TaskRow task) {
    _loaded = task;
    _title.text = task.title;
    _description.text = task.description ?? '';
    _category = task.category;
    _priority = task.priority;
    _startDate = task.startDate;
    _dueDate = task.dueDate;
    _dueTime = task.dueTime;
    _assignees = decodeIds(task.assigneeIds);
    _points.text = task.points > 0 ? '${task.points}' : '';
    _visibility = TaskVisibility.of(task.visibility);
    _locked = task.locked;
    _countdown = task.countdown && task.dueDate != null;
    final kept = TaskDraft.of(task);
    _repeat = kept.repeat ?? const NoTaskRepeat();
    _fromCompletion = kept.fromCompletion ?? false;
    _routine = task.isRoutine;
    _rotation = kept.rotation ?? TaskRotation.none;
    _tags = kept.tags ?? const [];
    _syncTarget = kept.syncTarget;
  }

  /// [points] is what the field comes to, see [taskPointsOf].
  TaskDraft _draft(int points) => TaskDraft(
    title: _title.text,
    description: _description.text,
    category: _category,
    priority: _priority,
    startDate: _startDate,
    dueDate: _dueDate,
    dueTime: _dueTime,
    assigneeIds: _assignees,
    points: points,
    visibility: _visibility,
    locked: _locked,
    countdown: _countdown,
    repeat: _repeat,
    fromCompletion: _repeat is NoTaskRepeat ? false : _fromCompletion,
    rotation: _repeat is NoTaskRepeat ? TaskRotation.none : _rotation,
    tags: _tags,
    syncTarget: _targetFor(),
    routine: _isRoutine,
  );

  /// What the person may have changed here. What the household's defaults
  /// fill in meanwhile does not count.
  List<Object?> _held() => [
    _title.text,
    // A tick in the text is saved at once and not waiting here.
    _description.text == (_loaded?.description ?? '')
        ? null
        : _description.text,
    _subtask.text,
    _category,
    _priority,
    _startDate,
    _dueDate,
    _dueTime,
    '$_assignees',
    if (!_isNew || _pointsTouched) _points.text else null,
    if (!_isNew || _privacyTouched) ...[
      _visibility,
      _locked,
    ] else ...[
      null,
      null,
    ],
    _countdown,
    _repeat,
    _fromCompletion,
    _routine,
    _rotation,
    '$_tags',
    _syncTarget,
    _reminderTouched ? _reminder : null,
  ];

  /// Only a series is a routine.
  bool get _isRoutine => _routine && _repeat is! NoTaskRepeat;

  /// The reminder list the task goes to: the chosen one, for a new task
  /// otherwise the own default while it is offered, else none.
  String _targetFor([List<SyncTargetChoice>? offered]) {
    if (_syncTarget case final chosen?) return chosen;
    final own = ref.read(taskDefaultsProvider).value?.target ?? '';
    if (own.isEmpty) return '';
    final lists = offered ?? ref.read(taskSyncTargetsProvider).value ?? [];
    return lists.any((c) => c.target.value == own) ? own : '';
  }

  /// Which reminder list the server writes the task into, while it is not
  /// mirrored yet; afterwards it says it cannot move.
  List<Widget> _syncTargetField(TaskRow? task, bool editable) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    if (task?.externalSource == 'caldav') {
      return [
        const SizedBox(height: 16),
        Text(
          l.taskSyncTargetLabel,
          style: theme.textTheme.labelLarge?.copyWith(color: muted),
        ),
        const SizedBox(height: 4),
        if (TaskReminderList.of(task!) case final list?) ...[
          Text(list.label, key: const ValueKey('task reminder list')),
          const SizedBox(height: 4),
        ],
        Text(
          l.taskSyncTargetMirrored,
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
      ];
    }
    // Only with a connection, and only for whoever may write tasks.
    final offered = ref.watch(taskSyncTargetsProvider).value;
    if (offered == null) return const [];
    final current = _targetFor(offered);
    if (offered.isEmpty && current.isEmpty) return const [];
    final known = offered.any((c) => c.target.value == current);
    return [
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        key: ValueKey('task target $current'),
        initialValue: current,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: l.taskSyncTargetLabel,
          prefixIcon: const Icon(Icons.checklist_rtl),
          helperText: l.taskSyncTargetHint,
          helperMaxLines: 2,
          border: const OutlineInputBorder(),
        ),
        items: [
          DropdownMenuItem(value: '', child: Text(l.taskSyncTargetLocal)),
          for (final choice in offered)
            DropdownMenuItem(
              value: choice.target.value,
              child: Text(
                '${choice.name} · ${choice.account}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (current.isNotEmpty && !known)
            DropdownMenuItem(
              value: current,
              child: Text(
                l.taskSyncTargetUnavailable,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: editable
            ? (value) {
                if (value != null) setState(() => _syncTarget = value);
              }
            : null,
      ),
    ];
  }

  Future<void> _pickRepeat() async {
    final chosen = await showModalBottomSheet<TaskRepeatChoice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => TaskRepeatSheet(
        repeat: _repeat,
        fromCompletion: _fromCompletion,
        dueDate: _dueDate,
        routine: _isRoutine,
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _repeatChosen = true;
      _repeat = chosen.repeat;
      _fromCompletion = chosen.fromCompletion;
      // Without a series nothing goes round.
      if (_repeat is NoTaskRepeat) _rotation = TaskRotation.none;
    });
  }

  Future<void> _pickRotation(List<MemberRow> members) async {
    final chosen = await showModalBottomSheet<TaskRotation>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) =>
          TaskRotationSheet(rotation: _rotation, members: members),
    );
    if (chosen == null || !mounted) return;
    setState(() => _rotation = chosen);
  }

  Future<void> _save() async {
    final points = taskPointsOf(_points.text);
    if (_title.text.trim().isEmpty || points == null) {
      setState(() {
        _titleMissing = _title.text.trim().isEmpty;
        _pointsTooMany = points == null;
      });
      return;
    }
    // What the title says goes into the fields first, to be seen.
    if (_isNew && _quick.takeBeforeSaving()) return;
    final navigator = Navigator.of(context);
    final loaded = _loaded;
    // A task that does not exist yet has no reminder, and that is known.
    final known = loaded == null
        ? const TaskReminderState(known: true)
        : ref.read(taskReminderProvider(loaded.id)).value;
    final reminder = reminderChangeOnSave(
      known: known?.known ?? false,
      stored: known?.remindAt,
      choice: _reminder,
      touched: _reminderTouched,
      dueBefore: _due(loaded?.dueDate, loaded?.dueTime),
      dueAfter: _due(_dueDate, _dueTime),
      mayWrite: ref.read(authProvider).value?.canWrite('calendar') ?? false,
    );
    if (loaded == null) {
      await _repository.createTask(
        _draft(points),
        reminder: reminder,
        suggestedPoints: _suggestedPoints,
      );
    } else {
      await _repository.updateTask(loaded, _draft(points), reminder: reminder);
    }
    navigator.pop();
  }

  /// The moment a task with this date and time is due, in the household's
  /// time zone.
  DateTime? _due(String? date, String? time) => dueInstant(
    dueDate: date,
    dueTime: date == null ? null : time,
    zone: ref.read(householdZoneProvider).value,
  );

  bool get _hasReminder =>
      _reminder is LeadReminder || _reminder is MomentReminder;

  /// Whether the device knows of a reminder of the person's own that the
  /// server keeps for [task]: the moment noted when the task was opened, or,
  /// before anybody asked, what the list of tasks said.
  bool _remindsOnServer(TaskRow task, TaskReminderState? state) =>
      state?.known ?? false
      ? state!.remindAt != null
      : task.hasReminder ?? false;

  void _choose(ReminderChoice choice) => setState(() {
    _reminder = choice;
    _reminderTouched = true;
  });

  Future<void> _pickReminder() async {
    final l = context.l10n;
    final due = _due(_dueDate, _dueTime);
    final picked = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => ReminderSheet(
        title: l.taskReminderLabel,
        leadLabel: (lead) => l.taskReminderLead(reminderLeadKey(lead)),
        current: _reminder,
        anchor: due,
        now: DateTime.now(),
        note: due == null ? l.taskReminderNeedsDueDate : null,
        shorterThan: switch (_isRoutine
            ? routineLeadLimitDays(ruleOf(_repeat) ?? '')
            : null) {
          final days? => Duration(days: days),
          null => null,
        },
      ),
    );
    if (!mounted) return;
    if (picked is ReminderChoice) _choose(picked);
    if (picked == reminderOwnMoment) await _pickOwnMoment();
  }

  /// A day and a time of the person's own choosing, on this device's clock.
  Future<void> _pickOwnMoment() async {
    final now = DateTime.now();
    final current = _reminder;
    var start = current is MomentReminder ? current.at.toLocal() : null;
    if (start == null) {
      // The morning of the day it is due, where that is still ahead.
      final dueDay = parseDay(_dueDate);
      final morning = dueDay == null
          ? null
          : DateTime(dueDay.year, dueDay.month, dueDay.day, 9);
      start = isStillAhead(morning, now)
          ? morning!
          : now.add(const Duration(hours: 1));
    }
    final at = await pickReminderMoment(context, initial: start);
    if (at != null && mounted) _choose(MomentReminder(at));
  }

  /// The reminder in words: what was chosen and, where there is one, the
  /// moment it comes to. [stored] stands in while a lead time has no due
  /// date to count from.
  String _reminderValue(DateTime? due, DateTime? stored) {
    final l = context.l10n;
    final choice = _reminder;
    if (choice == null) {
      return !_isNew && _reminderRead == null
          ? l.taskReminderLoading
          : l.taskReminderUnknown;
    }
    final name = switch (choice) {
      NoReminder() => l.taskReminderNone,
      LeadReminder(:final lead) => l.taskReminderLead(reminderLeadKey(lead)),
      MomentReminder() => l.taskReminderOwnMoment,
    };
    final moment =
        momentOf(choice, due) ?? (choice is LeadReminder ? stored : null);
    return moment == null
        ? name
        : l.taskReminderWithMoment(name, formatMoment(context, moment));
  }

  Future<void> _delete(TaskRow task) async {
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final agreed = await confirmAction(
      context,
      title: l.deleteTaskConfirm(task.title),
      detail: l.deleteTaskConfirmDetail,
      confirm: l.delete,
      destructive: true,
    );
    if (!agreed) return;
    await _repository.deleteTask(task.id);
    navigator.pop();
    messenger.showSnackBar(SnackBar(content: Text(l.taskDeleted)));
  }

  /// Whether "Fälligkeit entfernen" is offered for [task], as in the web
  /// app: only where one tap finishes it. A series reckons its next turn
  /// from the due date, so that is decided in the form; and a reminder of
  /// the person's own that the account may not remove would be left behind
  /// without a date.
  bool _mayClearDue(TaskRow task, TaskReminderState? state, String calendar) =>
      task.dueDate != null &&
      !task.isRecurring &&
      (calendar == 'write' || !_remindsOnServer(task, state));

  /// Takes the due date away in one step, with the countdown and the
  /// person's own reminder, and offers the way back. Whose reminders went
  /// besides, the server says when the change is sent; the app passes that
  /// on then.
  Future<void> _clearDue(TaskRow task) async {
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repository = _repository;
    final state = ref.read(taskReminderProvider(task.id)).value;
    final reminded = _remindsOnServer(task, state);
    final own = (state?.known ?? false) ? state!.remindAt : null;
    final before = TaskDraft.of(task);
    await repository.updateTask(
      task,
      before.withDue(null, null),
      reminder: reminded ? const ClearReminder() : const KeepReminder(),
    );
    if (navigator.canPop()) navigator.pop();
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          persist: false,
          content: Text(
            reminded ? l.taskDueAndReminderCleared : l.taskDueCleared,
          ),
          action: SnackBarAction(
            label: l.undo,
            onPressed: () async {
              final now = await repository.watchTask(task.id).first;
              if (now == null) return;
              await repository.updateTask(
                now,
                TaskDraft.of(now).withDue(
                  before.dueDate,
                  before.dueTime,
                  countdown: before.countdown,
                ),
                reminder: own == null ? const KeepReminder() : SetReminder(own),
              );
              messenger
                ..clearSnackBars()
                ..showSnackBar(SnackBar(content: Text(l.taskDueRestored)));
            },
          ),
        ),
      );
  }

  /// "Ada · 12.12.2026": who set [task] up and when, where the household
  /// shows that, is more than one and the member is still known.
  String? _creatorLine(TaskRow? task) {
    if (task == null) return null;
    if (!(ref.watch(taskCreatorShownProvider).value ?? false)) return null;
    final members = ref.watch(membersProvider).value ?? const <MemberRow>[];
    if (members.length < 2) return null;
    final by = members.where((m) => m.id == task.createdBy).firstOrNull;
    if (by == null) return null;
    final at = DateTime.tryParse(task.createdAt ?? '');
    final formats = ref.watch(householdFormatsProvider).value;
    return at == null
        ? by.displayName
        : '${by.displayName} · ${numericDate(at.toLocal(), formats)}';
  }

  /// Something typed already is asked about before the template takes over.
  Future<void> _fromTemplate() async {
    final l = context.l10n;
    if (_title.text.trim().isNotEmpty || _description.text.trim().isNotEmpty) {
      final agreed = await confirmAction(
        context,
        title: l.eventDiscardTitle,
        confirm: l.eventDiscardConfirm,
      );
      if (!agreed || !mounted) return;
    }
    final made = await context.push<int>(taskTemplatesPath);
    if (made == null || !mounted) return;
    // Its own page where the device has it, else back to the list.
    if (made > 0) {
      context.pushReplacement('/tasks/$made');
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _archive(TaskRow task) async {
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(taskArchiveProvider).archive(task.serverId!);
    } on TaskArchiveException catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(taskArchiveErrorText(l, e))),
      );
      return;
    }
    if (navigator.canPop()) navigator.pop();
    messenger.showSnackBar(SnackBar(content: Text(l.taskArchivedDone)));
  }

  Future<void> _pickDate() async {
    final now = system.clock.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: parseDay(_dueDate) ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
    );
    if (picked == null) return;
    _quick.touched();
    setState(() => _dueDate = dayKey(picked));
  }

  Future<void> _pickStartDate() async {
    final now = system.clock.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: parseDay(_startDate) ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null) setState(() => _startDate = dayKey(picked));
  }

  Future<void> _pickTime() async {
    final parts = _dueTime?.split(':');
    final initial = parts != null && parts.length >= 2
        ? TimeOfDay(
            hour: int.tryParse(parts[0]) ?? 9,
            minute: int.tryParse(parts[1]) ?? 0,
          )
        : const TimeOfDay(hour: 9, minute: 0);
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    _quick.touched();
    setState(() {
      _dueTime =
          '${picked.hour.toString().padLeft(2, '0')}:'
          '${picked.minute.toString().padLeft(2, '0')}';
    });
  }

  Future<void> _addSubtask(TaskRow parent) async {
    final title = _subtask.text.trim();
    if (title.isEmpty) return;
    _subtask.clear();
    _subtaskFocus.requestFocus();
    await _repository.createTask(TaskDraft(title: title), parentId: parent.id);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final me = session?.account.user.id;
    final canWrite = session?.canWrite('tasks') ?? false;

    TaskRow? task;
    if (!_isNew) {
      ref.listen(
        taskProvider(widget.taskId!),
        (_, next) => _follow(next.value),
      );
      final value = ref.watch(taskProvider(widget.taskId!));
      task = value.value;
      if (task == null) {
        return Scaffold(
          appBar: AppBar(),
          body: value.isLoading
              ? const Center(child: CircularProgressIndicator())
              : EmptyState(icon: Icons.search_off, title: l.taskGone),
        );
      }
      if (_loaded == null) _load(task);
    }

    // A locked task may only be changed by whoever created it; ticking it
    // off stays open to everyone.
    final locked = task != null && task.locked && task.createdBy != me;
    final editable = canWrite && !locked;
    final since104 = ref.watch(serverSinceProvider((2, 104))).value ?? false;
    // A copy changes nothing about the task, so a lock is no hindrance.
    final copies =
        canWrite &&
        since104 &&
        task?.parentId == null &&
        task?.serverId != null;
    final readsDocuments =
        (session?.canRead(documentsArea) ?? false) &&
        !(session?.switchedOff(documentsArea) ?? true);

    // Watched so that a lead time counts from the right moment as soon as
    // the household's time zone is known.
    ref.watch(householdZoneProvider);
    final reminderState = task == null
        ? const TaskReminderState(known: true)
        : ref.watch(taskReminderProvider(task.id)).value;
    if (!_reminderTouched && (reminderState?.known ?? false)) {
      _reminder = choiceFor(
        due: _due(_loaded?.dueDate, _loaded?.dueTime),
        remindAt: reminderState!.remindAt,
      );
    }
    final calendar = session?.moduleAccess('calendar') ?? 'none';
    final reminderMode = reminderRowMode(
      calendarAccess: calendar,
      taskEditable: editable,
      hasDueDate: _dueDate != null,
      hasReminder: _hasReminder,
    );
    final reminderEditable = reminderMode == ReminderRowMode.editable;
    final deviceReminders = ref.watch(reminderStatusProvider).value;
    final hint = reminderMode == ReminderRowMode.hidden
        ? null
        : reminderHint(
            hasReminder: _hasReminder,
            waiting: reminderState?.waiting ?? false,
            deviceSilent:
                deviceReminders == ReminderStatus.off ||
                deviceReminders == ReminderStatus.blocked,
          );

    return UnsavedGuard(
      held: _held,
      fields: [_title, _description, _points, _subtask],
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNew ? l.newTask : ''),
          actions: [
            if (editable) TextButton(onPressed: _save, child: Text(l.save)),
            if (_isNew && canWrite && since104)
              IconButton(
                key: const ValueKey('task from template'),
                tooltip: l.taskTemplateNew,
                icon: const Icon(Icons.copy_outlined),
                onPressed: _fromTemplate,
              ),
            if (task != null && (editable || copies))
              PopupMenuButton<String>(
                tooltip: l.more,
                onSelected: (choice) => switch (choice) {
                  'template' => saveTaskAsTemplate(
                    context,
                    ref,
                    serverId: task!.serverId!,
                    title: task.title,
                  ),
                  'archive' => _archive(task!),
                  'clear due' => _clearDue(task!),
                  _ => _delete(task!),
                },
                itemBuilder: (context) => [
                  if (editable && _mayClearDue(task!, reminderState, calendar))
                    PopupMenuItem(
                      value: 'clear due',
                      child: Text(l.taskClearDue),
                    ),
                  if (copies)
                    PopupMenuItem(
                      value: 'template',
                      child: Text(l.taskTemplateSave),
                    ),
                  // Only a top-level task the server knows goes into the
                  // archive; a subtask stays in its parent there.
                  if (editable &&
                      task!.parentId == null &&
                      task.serverId != null)
                    PopupMenuItem(value: 'archive', child: Text(l.taskArchive)),
                  if (editable)
                    PopupMenuItem(value: 'delete', child: Text(l.deleteTask)),
                ],
              ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (locked)
                    _Banner(icon: Icons.lock_outline, text: l.taskLockedNotice),
                  // A wall display only reads; it is told nothing of rights.
                  if (!canWrite && !(session?.display ?? false))
                    _Banner(
                      icon: Icons.visibility_outlined,
                      text: l.readOnlyNotice,
                    ),
                  ..._titleAndDescription(
                    editable: editable,
                    task: task,
                    canWrite: canWrite,
                  ),
                  ..._dueRows(
                    task: task,
                    calendar: calendar,
                    editable: editable,
                    reminderState: reminderState,
                    reminderMode: reminderMode,
                    hint: hint,
                    reminderEditable: reminderEditable,
                  ),
                  ..._rhythmRows(task: task, editable: editable),
                  ..._weightFields(editable: editable, task: task),
                  ..._peopleAndSections(
                    editable: editable,
                    task: task,
                    me: me,
                    canWrite: canWrite,
                    readsDocuments: readsDocuments,
                    session: session,
                  ),
                ],
              ),
            ),
            // Below the fields, so above the keyboard: over the text the menu
            // of a selection would lie on it.
            if (_barShown)
              NoteFormatDock(focusNode: _barFocus, onFormat: _format),
          ],
        ),
      ),
    );
  }

  /// Title, who does it, description and who created it.
  List<Widget> _titleAndDescription({
    required bool editable,
    required TaskRow? task,
    required bool canWrite,
  }) {
    final l = context.l10n;
    return [
      TextField(
        controller: _title,
        enabled: editable,
        autofocus: _isNew,
        maxLength: 200,
        textCapitalization: TextCapitalization.sentences,
        style: Theme.of(context).textTheme.titleLarge,
        decoration: InputDecoration(
          labelText: l.taskTitleLabel,
          errorText: _titleMissing ? l.titleRequired : null,
          counterText: '',
          border: const OutlineInputBorder(),
        ),
        onChanged: (_) {
          _quick.typed();
          if (_isNew || _titleMissing) setState(() => _titleMissing = false);
        },
      ),
      if (_isNew && editable)
        QuickTitleLine(
          quick: _quick,
          hint: l.quickAddTaskHint,
          onTake: _quick.take,
        ),
      if (task != null && canWrite) ...[
        const SizedBox(height: 12),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: TaskStatus.open, label: Text(l.statusOpen)),
            ButtonSegment(
              value: TaskStatus.inProgress,
              label: Text(l.statusInProgress),
            ),
            ButtonSegment(value: TaskStatus.done, label: Text(l.statusDone)),
          ],
          selected: {task.status},
          onSelectionChanged: (value) =>
              setTaskStatus(context, ref, task, value.first),
        ),
        ..._doerButton(task, canWrite),
      ],
      if (task != null && !canWrite) ..._displayDoerButton(task),
      const SizedBox(height: 12),
      TaskDescription(
        controller: _description,
        focusNode: _descriptionFocus,
        stored: task?.description ?? '',
        writing: _writing,
        editable: editable,
        // Open to everybody who may write tasks, also where the task
        // is locked for the person.
        canCheck: canWrite,
        canCheckDeep:
            hasDeepChecklistLine(task?.description ?? '') &&
            (ref.watch(serverSinceProvider((2, 104))).value ?? false),
        onWrite: _writeDescription,
        onCheck: (line, checked) {
          final shown = task;
          if (shown == null) return;
          unawaited(_repository.checkDescription(shown, line.index, checked));
        },
        onFormat: _format,
      ),
      if (_creatorLine(task) case final by?)
        _Row(
          key: const ValueKey('task created by'),
          icon: Icons.edit_outlined,
          label: l.taskCreatedByLabel,
          value: by,
        ),
    ];
  }

  /// Day, time and reminder.
  List<Widget> _dueRows({
    required TaskRow? task,
    required String calendar,
    required bool editable,
    required TaskReminderState? reminderState,
    required ReminderRowMode reminderMode,
    required ReminderHint? hint,
    required bool reminderEditable,
  }) {
    final l = context.l10n;
    return [
      const SizedBox(height: 8),
      _Row(
        icon: Icons.event_outlined,
        label: l.taskDueDateLabel,
        value: _dueDate == null ? l.taskNoDate : formatDay(context, _dueDate!),
        // The save takes the person's own reminder along; say so
        // where the line "Reminder" has just gone.
        note:
            _dueDate == null &&
                task?.dueDate != null &&
                calendar == 'write' &&
                editable &&
                _remindsOnServer(task!, reminderState)
            ? l.taskDueClearReminderHint
            : null,
        onTap: editable ? _pickDate : null,
        onClear: editable && _dueDate != null
            ? () => setState(() {
                _dueDate = null;
                _dueTime = null;
                // Nothing left to count down to; the switch goes
                // with it and says why.
                if (_countdown) {
                  _countdown = false;
                  _countdownAsked = true;
                }
                // No due date, no reminder; where the account may not
                // change it, it stays what the server keeps.
                if (_hasReminder && calendar == 'write') {
                  _reminder = const NoReminder();
                  _reminderTouched = true;
                }
              })
            : null,
        clearTooltip: l.removeDate,
      ),
      if (_dueDate != null)
        _Row(
          icon: Icons.schedule,
          label: l.taskDueTimeLabel,
          value: switch (_dueTime) {
            final time? => clockOfText(time, l.localeName),
            null => l.taskNoTime,
          },
          onTap: editable ? _pickTime : null,
          onClear: editable && _dueTime != null
              ? () => setState(() => _dueTime = null)
              : null,
          clearTooltip: l.removeTime,
        ),
      if (reminderMode != ReminderRowMode.hidden)
        _Row(
          icon: Icons.notifications_outlined,
          label: l.taskReminderLabel,
          value: _reminderValue(
            _due(_dueDate, _dueTime),
            reminderState?.remindAt,
          ),
          note: switch (hint) {
            ReminderHint.waiting => l.taskReminderHintWaiting,
            ReminderHint.deviceSilent => l.taskReminderHintDeviceSilent,
            null => null,
          },
          onTap: reminderEditable ? _pickReminder : null,
          onClear: reminderEditable && _hasReminder
              ? () => _choose(const NoReminder())
              : null,
          clearTooltip: l.removeReminder,
        ),
      // Only a top-level task counts down on the overview.
    ];
  }

  /// Countdown, start, repetition and rotation: only for a task of the list.
  List<Widget> _rhythmRows({required TaskRow? task, required bool editable}) {
    final l = context.l10n;
    return [
      // The overview counts down to no routine.
      if ((task == null || task.parentId == null) && !_isRoutine)
        ..._countdownField(editable),
      // From when the list shows the task; a subtask is no row of
      // the list, so it has none.
      if (task == null || task.parentId == null)
        _Row(
          key: const ValueKey('task start date'),
          icon: Icons.not_started_outlined,
          label: l.taskStartDateLabel,
          value: _startDate == null
              ? l.taskNoDate
              : formatDay(context, _startDate!),
          onTap: editable ? _pickStartDate : null,
          onClear: editable && _startDate != null
              ? () => setState(() => _startDate = null)
              : null,
          clearTooltip: l.removeDate,
        ),
      // Only a top-level task repeats.
      if (task == null || task.parentId == null)
        _Row(
          icon: Icons.repeat,
          label: l.taskRepeatLabel,
          // Marked as repeating without a rule: "no repeat" would
          // be wrong, and so would a rule the app made up.
          value: _ruleMissing(task)
              ? l.taskRepeatUnknown
              : describeTaskRepeat(
                  l,
                  _repeat,
                  fromCompletion: _isRoutine
                      ? !routineMovesOn(ruleOf(_repeat) ?? '')
                      : _fromCompletion,
                ),
          note: _repeat is ForeignTaskRule
              ? l.taskRepeatForeignHint
              : _ruleMissing(task)
              ? l.taskRepeatUnknownHint
              : null,
          onTap: editable && _repeat is! ForeignTaskRule ? _pickRepeat : null,
          onClear: editable && _repeat is TaskRule
              ? () => setState(() {
                  _repeatChosen = true;
                  _repeat = const NoTaskRepeat();
                  _fromCompletion = false;
                  _rotation = TaskRotation.none;
                })
              : null,
          clearTooltip: l.taskRepeatRemove,
        ),
      // A task another app keeps in its list is none, and an older server
      // knows none.
      if ((task == null || task.parentId == null) &&
          _repeat is! NoTaskRepeat &&
          task?.externalSource != 'caldav' &&
          (_routine ||
              (ref.watch(serverSinceProvider((2, 104))).value ?? false)))
        SwitchListTile(
          key: const ValueKey('task routine'),
          contentPadding: const EdgeInsets.only(left: 4),
          secondary: const Icon(Icons.rotate_right),
          title: Text(l.taskRoutineToggle),
          subtitle: Text(l.taskRoutineHint),
          value: _routine,
          onChanged: editable ? (on) => setState(() => _routine = on) : null,
        ),
      if (task == null || task.parentId == null)
        ..._rotationRow(task, editable),
    ];
  }

  /// Priority, category and, for a task of the list, its points.
  List<Widget> _weightFields({required bool editable, required TaskRow? task}) {
    final l = context.l10n;
    return [
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(child: _priorityField(editable)),
          const SizedBox(width: 12),
          Expanded(child: _categoryField(editable)),
        ],
      ),
      // Only a top-level task carries points.
      if (task == null || task.parentId == null) ...[
        const SizedBox(height: 16),
        TextField(
          controller: _points,
          enabled: editable,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          decoration: InputDecoration(
            labelText: l.taskPointsLabel,
            prefixIcon: const Icon(Icons.emoji_events_outlined),
            errorText: _pointsTooMany
                ? l.taskPointsTooMany(maxTaskPoints)
                : null,
            // What was booked when the task was finished stays booked.
            helperText: task?.status == TaskStatus.done
                ? l.taskPointsDoneHint
                : null,
            helperMaxLines: 2,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) {
            _pointsTouched = true;
            if (_pointsTooMany) {
              setState(() => _pointsTooMany = false);
            }
          },
        ),
        const SizedBox(height: 16),
        TaskTagsField(
          tags: _tags,
          enabled: editable,
          onChanged: (tags) => setState(() => _tags = tags),
        ),
        // A routine is kept in no reminder list.
        if (!_isRoutine) ..._syncTargetField(task, editable),
      ],
    ];
  }

  /// Who does the task, who sees it, and what hangs on it: subtasks, history, documents and comments.
  List<Widget> _peopleAndSections({
    required bool editable,
    required TaskRow? task,
    required int? me,
    required bool canWrite,
    required bool readsDocuments,
    required Session? session,
  }) {
    return [
      const SizedBox(height: 16),
      _assigneeField(editable),
      // Only a top-level task says who sees it.
      if (task == null || task.parentId == null)
        ..._privacyFields(editable, creator: task?.createdBy ?? me),
      if (task != null) ..._subtasks(task, editable, canWrite),
      if (task != null &&
          task.isRecurring &&
          task.parentId == null &&
          task.serverId != null)
        _SeriesHistory(serverId: task.serverId!),
      // Documents are read on the server, and only by whoever may
      // read documents.
      if (task != null &&
          task.parentId == null &&
          task.serverId != null &&
          readsDocuments)
        TaskDocumentsSection(
          key: ValueKey(('documents', task.serverId)),
          task: task,
          mayChange: editable,
          mayUpload: editable && (session?.canWrite(documentsArea) ?? false),
        ),
      // Only what the server knows has comments there.
      if (task != null && task.parentId == null && task.serverId != null)
        CommentsSection(
          key: ValueKey(task.serverId),
          recordId: task.serverId!,
          canWrite: canWrite,
          me: me,
        ),
    ];
  }

  /// Who sees the task and whether only its creator may change it, with
  /// the warnings of the web app where the choice hides it from someone.
  /// „Erledigt von …“ under the status, for ticking it off for somebody else.
  List<Widget> _doerButton(TaskRow task, bool canWrite) {
    final members = ref.watch(membersProvider).value ?? const <MemberRow>[];
    if (!canNameDoer(task: task, canWrite: canWrite, members: members)) {
      return const [];
    }
    return [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          icon: const Icon(Icons.how_to_reg_outlined),
          label: Text(context.l10n.taskDoneByMenuItem),
          onPressed: () => finishTaskForSomebody(context, ref, task, members),
        ),
      ),
    ];
  }

  /// On a wall display: „Erledigt von …“ for an open task, the only change
  /// a display makes to it.
  List<Widget> _displayDoerButton(TaskRow task) {
    if (!ref.watch(isDisplayProvider)) return const [];
    final doers = ref.watch(displayDoersProvider);
    if (!canDisplayTickOff(task, doers)) return const [];
    return [
      const SizedBox(height: 12),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton.tonalIcon(
          key: const ValueKey('task display done'),
          icon: const Icon(Icons.person_add_alt),
          label: Text(context.l10n.taskDoneByMenuItem),
          onPressed: () =>
              finishTaskForSomebody(context, ref, task, doers, undo: false),
        ),
      ),
    ];
  }

  /// „Auf der Übersicht herunterzählen“, locked without a due date as in
  /// the web app; a tap on the locked switch says why.
  List<Widget> _countdownField(bool editable) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final hasDue = _dueDate != null;
    return [
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: editable && !hasDue
            ? () => setState(() => _countdownAsked = true)
            : null,
        child: SwitchListTile(
          key: const ValueKey('task countdown'),
          contentPadding: const EdgeInsets.only(left: 4),
          secondary: const Icon(Icons.hourglass_empty),
          title: Text(l.taskCountdownToggle),
          subtitle: Text(l.taskCountdownHint),
          value: _countdown && hasDue,
          onChanged: editable && hasDue
              ? (on) => setState(() => _countdown = on)
              : null,
        ),
      ),
      if (!hasDue && _countdownAsked)
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber_outlined, size: 20, color: scheme.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.taskCountdownNeedsDue,
                  style: TextStyle(color: scheme.error),
                ),
              ),
            ],
          ),
        ),
    ];
  }

  /// Who gets the next one of a series; only where there is a series, or a
  /// rotation left over, and somebody to hand it to.
  List<Widget> _rotationRow(TaskRow? task, bool editable) {
    final l = context.l10n;
    final members = ref.watch(membersProvider).value ?? const <MemberRow>[];
    if (members.length < 2) return const [];
    if (_repeat is NoTaskRepeat && !_rotation.isOn) return const [];
    // The server names who is next; after a change here it has not yet.
    final next =
        task != null &&
            _rotation.isOn &&
            _rotation == TaskRotation.of(task.rotationMode, task.rotationPool)
        ? members.where((m) => m.id == task.rotationNextUser).firstOrNull
        : null;
    return [
      _Row(
        icon: Icons.autorenew,
        label: l.taskRotationLabel,
        value: describeTaskRotation(l, _rotation, members),
        note: next == null ? null : l.taskRotationNext(next.displayName),
        onTap: editable && _repeat is! NoTaskRepeat
            ? () => _pickRotation(members)
            : null,
        onClear: editable && _rotation.isOn
            ? () => setState(() => _rotation = TaskRotation.none)
            : null,
        clearTooltip: l.taskRotationRemove,
      ),
    ];
  }

  List<Widget> _privacyFields(bool editable, {required int? creator}) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final others = _assignees.where((id) => id != creator);
    final warning = switch (_visibility) {
      TaskVisibility.assignees when _assignees.isEmpty =>
        l.taskVisibilityNobody,
      TaskVisibility.private when others.isNotEmpty =>
        l.taskVisibilityPrivateAssigned,
      _ => null,
    };
    return [
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        key: ValueKey(_visibility),
        initialValue: _visibility,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: l.taskVisibilityLabel,
          prefixIcon: const Icon(Icons.visibility_outlined),
          helperText: l.taskVisibilityHint,
          helperMaxLines: 2,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final visibility in TaskVisibility.values)
            DropdownMenuItem(
              value: visibility,
              child: Text(taskVisibilityLabel(l, visibility)),
            ),
        ],
        onChanged: editable
            ? (value) => setState(() {
                _visibility = value ?? _visibility;
                _privacyTouched = true;
              })
            : null,
      ),
      if (warning != null)
        Padding(
          padding: const EdgeInsets.only(top: 8, left: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber_outlined, size: 20, color: scheme.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(warning, style: TextStyle(color: scheme.error)),
              ),
            ],
          ),
        ),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: const EdgeInsets.only(left: 4),
        secondary: const Icon(Icons.lock_outline),
        title: Text(l.taskLockLabel),
        subtitle: Text(l.taskLockHint),
        value: _locked,
        onChanged: editable
            ? (on) => setState(() {
                _locked = on;
                _privacyTouched = true;
              })
            : null,
      ),
    ];
  }

  Widget _priorityField(bool editable) {
    final l = context.l10n;
    return DropdownButtonFormField<String>(
      initialValue: _priority,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: l.taskPriorityLabel,
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final priority in taskPriorities)
          DropdownMenuItem(
            value: priority,
            child: Text(priorityLabel(l, priority)),
          ),
      ],
      onChanged: editable
          ? (value) => setState(() => _priority = value ?? _priority)
          : null,
    );
  }

  Widget _categoryField(bool editable) {
    final l = context.l10n;
    final categories = ref.watch(taskCategoriesProvider).value ?? const [];
    final names = {for (final c in categories) c.key: c.name};
    final keys = {...names.keys, _category}.toList();
    return DropdownButtonFormField<String>(
      initialValue: _category,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: l.taskCategoryLabel,
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final key in keys)
          DropdownMenuItem(
            value: key,
            child: Text(
              taskCategoryLabel(l, key, names[key]),
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: editable
          ? (value) => setState(() => _category = value ?? _category)
          : null,
    );
  }

  Widget _assigneeField(bool editable) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final members = ref.watch(membersProvider).value ?? const [];
    if (members.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l.taskAssigneesLabel,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final member in members)
              FilterChip(
                avatar: MemberAvatar(member: member, radius: 10),
                // The tint says "selected"; a tick would cover the initials.
                showCheckmark: false,
                label: Text(member.displayName),
                selected: _assignees.contains(member.id),
                onSelected: editable
                    ? (selected) => setState(() {
                        _assignees = selected
                            ? [..._assignees, member.id]
                            : _assignees
                                  .where((id) => id != member.id)
                                  .toList();
                      })
                    : null,
              ),
          ],
        ),
      ],
    );
  }

  /// Asks for another title of [sub] and saves it; an empty one or the same
  /// one changes nothing.
  Future<void> _renameSubtask(TaskRow sub) async {
    final title = await showDialog<String>(
      context: context,
      builder: (context) => _SubtaskTitleDialog(title: sub.title),
    );
    final trimmed = title?.trim() ?? '';
    if (trimmed.isEmpty || trimmed == sub.title) return;
    await _repository.updateTask(sub, TaskDraft.of(sub).withTitle(trimmed));
  }

  List<Widget> _subtasks(TaskRow task, bool editable, bool canWrite) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final subtasks = ref.watch(subtasksProvider(task.id)).value ?? const [];
    if (subtasks.isEmpty && !editable) return const [];
    final muted = theme.colorScheme.onSurfaceVariant;
    return [
      const SizedBox(height: 20),
      Text(
        l.subtasksLabel,
        style: theme.textTheme.labelLarge?.copyWith(color: muted),
      ),
      for (final sub in subtasks)
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Checkbox(
            value: sub.status == TaskStatus.done,
            onChanged: canWrite
                ? (value) => _repository.setStatus(
                    sub.id,
                    value ?? false ? TaskStatus.done : TaskStatus.open,
                  )
                : null,
          ),
          title: Text(
            sub.title,
            style: sub.status == TaskStatus.done
                ? TextStyle(
                    color: muted,
                    decoration: TextDecoration.lineThrough,
                  )
                : null,
          ),
          trailing: editable
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: ValueKey('subtask rename ${sub.id}'),
                      tooltip: l.rename,
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      onPressed: () => _renameSubtask(sub),
                    ),
                    IconButton(
                      tooltip: l.delete,
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => _repository.deleteTask(sub.id),
                    ),
                  ],
                )
              : null,
        ),
      if (editable)
        TextField(
          controller: _subtask,
          focusNode: _subtaskFocus,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: l.addSubtaskHint,
            prefixIcon: const Icon(Icons.add),
            border: InputBorder.none,
          ),
          onEditingComplete: () => _addSubtask(task),
        ),
    ];
  }
}

/// Asks for the title of a subtask, as the web app's prompt; pops the text.
class _SubtaskTitleDialog extends StatefulWidget {
  const _SubtaskTitleDialog({required this.title});

  final String title;

  @override
  State<_SubtaskTitleDialog> createState() => _SubtaskTitleDialogState();
}

class _SubtaskTitleDialogState extends State<_SubtaskTitleDialog> {
  late final _title = TextEditingController(text: widget.title);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.subtaskRenameTitle),
      content: TextField(
        key: const ValueKey('subtask title'),
        controller: _title,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        onSubmitted: (text) => Navigator.pop(context, text),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        // An empty title is none: the button waits for a text.
        ValueListenableBuilder(
          valueListenable: _title,
          builder: (context, value, _) => FilledButton(
            onPressed: value.text.trim().isEmpty
                ? null
                : () => Navigator.pop(context, _title.text),
            child: Text(l.save),
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.note,
    this.onTap,
    this.onClear,
    this.clearTooltip,
  });

  final IconData icon;
  final String label;
  final String value;

  /// Something the person should know about [value], below it.
  final String? note;
  final VoidCallback? onTap;
  final VoidCallback? onClear;
  final String? clearTooltip;

  @override
  Widget build(BuildContext context) {
    final note = this.note;
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 4),
      leading: Icon(icon),
      title: Text(label),
      isThreeLine: note != null,
      subtitle: note != null
          ? Text.rich(
              TextSpan(
                text: value,
                children: [
                  TextSpan(
                    text: '\n$note',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            )
          : value.isEmpty
          ? null
          : Text(value),
      trailing: onClear == null
          ? null
          : IconButton(
              tooltip: clearTooltip,
              icon: const Icon(Icons.close),
              onPressed: onClear,
            ),
      onTap: onTap,
    );
  }
}

/// "Last done": the last completions of the whole series, read from the
/// server when the task opens.
class _SeriesHistory extends ConsumerWidget {
  const _SeriesHistory({required this.serverId});

  final int serverId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final small = theme.textTheme.bodySmall?.copyWith(color: muted);
    final read = ref.watch(taskSeriesHistoryProvider(serverId));
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.history, size: 18, color: muted),
              const SizedBox(width: 8),
              Text(
                l.taskHistorySeries,
                style: theme.textTheme.labelLarge?.copyWith(color: muted),
              ),
            ],
          ),
          const SizedBox(height: 4),
          switch (read) {
            AsyncValue(hasError: true) => Text(
              l.taskHistorySeriesLoadError,
              style: small,
            ),
            AsyncValue(value: final entries?) when entries.isEmpty => Text(
              l.taskHistorySeriesEmpty,
              style: small,
            ),
            AsyncValue(value: final entries?) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final entry in entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      [
                        '${historyDayLabel(context, entry.completedAt)}, '
                            '${historyClock(context, entry.completedAt)}',
                        completionPerson(l, entry),
                        ?completionTickedBy(l, entry),
                      ].join(' · '),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
              ],
            ),
            _ => const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          },
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: scheme.onSecondaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: scheme.onSecondaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}
