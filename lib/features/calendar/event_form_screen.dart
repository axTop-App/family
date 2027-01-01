import 'dart:async';

import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/server_since.dart';
import '../../core/calendar/event_attachment.dart';
import '../../core/calendar/event_draft.dart';
import '../../core/calendar/event_editor.dart';
import '../../core/calendar/event_icons.dart';
import '../../core/calendar/event_form_loader.dart';
import '../../core/calendar/event_reminders.dart';
import '../../core/calendar/event_rights.dart';
import '../../core/calendar/event_scope.dart';
import '../../core/calendar/event_time.dart';
import '../../core/calendar/event_writer.dart';
import '../../core/calendar/repeat.dart';
import '../../core/calendar/write_failure.dart';
import '../../core/db/database.dart';
import '../../core/documents/documents.dart' show documentsArea;
import '../../core/share/shared_content.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/providers.dart';
import '../../core/reminders/reminder_choice.dart';
import '../../core/reminders/reminders_controller.dart';
import '../../core/icons/lucide.dart';
import '../../core/widgets/color_dots.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../core/widgets/reminder_sheet.dart';
import '../../core/look/clock.dart';
import '../../core/account/own_defaults.dart';
import '../../core/auth/auth_controller.dart';
import '../documents/documents_providers.dart';
import '../inventory/inventory_receipt_sheets.dart';
import '../tasks/tasks_screen.dart' show MemberAvatar;
import 'calendar_providers.dart';
import 'event_icon_sheet.dart';
import 'event_look.dart';
import 'event_repeat_sheet.dart';
import '../../core/calendar/sync_targets.dart';
import '../../core/quick_add/quick_add.dart';
import '../../core/time/clock.dart';
import '../quick_add/quick_title.dart';

/// Creates an appointment or changes one. Saving needs a connection; without
/// one the form keeps what was entered and says why it cannot save.
///
/// It closes with the appointment as the server names it after the save, so
/// that whoever opened it can go where the appointment now is.
class EventFormScreen extends ConsumerStatefulWidget {
  const EventFormScreen({
    super.key,
    this.day,
    this.people,
    this.eventId,
    this.occurrence = '',
    this.scope = EventScope.single,
    this.opened,
    this.copyId,
  });

  /// For a new appointment: the day chosen in the calendar.
  final String? day;

  /// For a new appointment opened for somebody: the people it starts with.
  final List<int>? people;

  /// For a new one that is a copy: the original, with [occurrence] and
  /// [opened] as for an existing one.
  final int? copyId;

  /// For an existing one: its row, as the page of the appointment knows it.
  final int? eventId;
  final String occurrence;
  final EventScope scope;

  /// The row as it was when somebody chose to edit it; needed for an
  /// appointment of a month the device does not keep.
  final CalendarEventRow? opened;

  @override
  ConsumerState<EventFormScreen> createState() => _EventFormScreenState();
}

class _EventFormScreenState extends ConsumerState<EventFormScreen> {
  final _title = TextEditingController();
  final _location = TextEditingController();
  final _description = TextEditingController();

  EventEditor? _editor;
  var _saving = false;
  var _showProblems = false;
  var _closing = false;

  /// What went wrong at the last try, said above the form until the next.
  String? _notice;

  late final _quick = QuickTitle(
    title: _title,
    read: (text) => parseQuickDateTime(
      text,
      locale: context.l10n.localeName,
      today: ref.read(clockProvider),
      dayFirst: householdFormats.date.startsWith('dmy'),
    ),
    fill: (found) => _change((draft) => withQuickTitle(draft, found)),
  );

  bool get _isNew => widget.eventId == null;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _description.dispose();
    unawaited(SharedContent.forget(_dropped));
    super.dispose();
  }

  // ------------------------------------------------------------ attachment

  /// Where a chosen file was put down, to clean up on leaving.
  /// The files put down for this form.
  final _dropped = <SharedFile>[];

  /// Why the last chosen file was not taken.
  String? _attachmentNote;

  /// Whether the account may read documents, and file a new one.
  ({bool reads, bool upload}) _attachmentRights() {
    final session = ref.watch(authProvider).value;
    final reads =
        session != null &&
        session.canRead(documentsArea) &&
        !session.switchedOff(documentsArea);
    return (reads: reads, upload: reads && session.canWrite(documentsArea));
  }

  Future<void> _addAttachment() async {
    final editor = _editor;
    if (editor == null) return;
    final l = context.l10n;
    _dismissKeyboard();
    final source = await showReceiptSourceSheet(
      context,
      upload: true,
      existing: false,
    );
    if (source == null || !mounted) return;
    final device = ref.read(documentSourceProvider);
    final types = attachmentTypes(
      openDocument: await ref
          .read(serverSinceProvider((2, 104)).future)
          .catchError((Object _) => false),
    );
    if (!mounted) return;
    final got = source == ReceiptSource.photo
        ? await device.photo()
        : await device.pick(types.toList(), max: 1);
    _dropped.addAll(got.files);
    if (!mounted) return;
    if (got.failure case final failure?) {
      setState(() => _attachmentNote = documentSourceFailureText(l, failure));
      return;
    }
    final file = got.files.firstOrNull;
    if (file == null) return;
    int? maxSize;
    try {
      maxSize = (await ref.read(documentUploaderProvider)?.limits())?.maxSize;
    } catch (_) {
      maxSize = null;
    }
    if (!mounted) return;
    final fault = attachmentFault(file, types: types, maxSize: maxSize);
    setState(() {
      _attachmentNote = switch (fault) {
        AttachmentFault.type => l.eventAttachmentWrongType,
        AttachmentFault.size => l.eventAttachmentTooLarge(
          (maxSize! / (1024 * 1024)).round(),
        ),
        null => null,
      };
      if (fault == null) editor.attachment = NewAttachment(file);
    });
  }

  void _setAttachment(AttachmentChange change) => setState(() {
    _editor?.attachment = change;
    _attachmentNote = null;
  });

  List<Widget> _attachment(EventEditor editor) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final rights = _attachmentRights();
    final held = editor.data?.row?.attachmentName;
    final holds = held != null && held.isNotEmpty;
    final change = editor.attachment;
    if (!rights.upload && !(holds && rights.reads)) return const [];
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return [
      const SizedBox(height: 16),
      Text(l.eventAttachment, style: theme.textTheme.titleSmall),
      if (rights.upload) Text(l.eventAttachmentFormHint, style: quiet),
      switch (change) {
        NewAttachment(:final name, :final file) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.attach_file),
          title: Text(name),
          subtitle: Text(
            '${fileSizeText(l, file.size)} · ${l.eventAttachmentPending}',
          ),
          trailing: IconButton(
            tooltip: l.undo,
            icon: const Icon(Icons.close),
            onPressed: () => _setAttachment(const KeepAttachment()),
          ),
        ),
        RemoveAttachment() => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.attach_file),
          title: Text(
            held ?? '',
            style: const TextStyle(decoration: TextDecoration.lineThrough),
          ),
          subtitle: Text(l.eventAttachmentRemoved),
          trailing: IconButton(
            tooltip: l.undo,
            icon: const Icon(Icons.undo),
            onPressed: () => _setAttachment(const KeepAttachment()),
          ),
        ),
        KeepAttachment() when holds => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.attach_file),
          title: Text(held),
          trailing: rights.reads
              ? IconButton(
                  tooltip: l.eventAttachmentRemove,
                  icon: const Icon(Icons.close),
                  onPressed: () => _setAttachment(const RemoveAttachment()),
                )
              : null,
        ),
        _ => const SizedBox(height: 4),
      },
      if (_attachmentNote case final note?)
        Text(note, style: TextStyle(color: theme.colorScheme.error)),
      if (rights.upload)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            icon: const Icon(Icons.add),
            label: Text(
              holds || change is NewAttachment
                  ? l.eventAttachmentOther
                  : l.eventAttachmentAdd,
            ),
            onPressed: _saving ? null : _addAttachment,
          ),
        ),
    ];
  }

  Future<CalendarEventRow?> _heldRow() async {
    final id = widget.eventId ?? widget.copyId;
    if (id == null) return null;
    final db = ref.read(databaseProvider);
    final row =
        await (db.select(db.calendarEvents)..where(
              (e) =>
                  e.eventId.equals(id) & e.occurrence.equals(widget.occurrence),
            ))
            .getSingleOrNull();
    return row ?? widget.opened;
  }

  Future<void> _open() async {
    // Opened straight away, the page may come before the sign-in is read.
    await ref.read(authProvider.future);
    if (!mounted) return;
    final loader = ref.read(eventFormLoaderProvider);
    final writer = ref.read(eventWriterProvider);
    if (loader == null || writer == null) return;
    final row = await _heldRow();
    final held = _isNew ? null : row;
    final original = _isNew ? row : null;
    // Times in the form are worked out with the household's zone, so the
    // form waits until the device has said whether it knows one.
    String? zone;
    try {
      zone = await ref.read(householdZoneProvider.future);
    } catch (_) {
      zone = null;
    }
    // A new appointment starts as the own defaults say.
    final defaults = held == null
        ? await readEventDefaults(ref.read(databaseProvider))
        : const EventDefaults();
    final editor = EventEditor(
      loader: loader,
      writer: writer,
      held: held,
      copyOf: original,
      scope: held == null ? EventScope.single : widget.scope,
      day: widget.day,
      people: widget.people,
      zone: zone,
      defaults: defaults,
      me: ref.read(authProvider).value?.account.user.id,
    );
    // An appointment the device knows nothing of cannot be edited.
    if (row == null && (!_isNew || widget.copyId != null)) {
      if (mounted) setState(() => _closing = true);
      return;
    }
    await editor.open();
    if (!mounted) return;
    final l = context.l10n;
    editor.attachmentWords = (
      folder: l.eventAttachmentFolder,
      name: l.eventAttachmentDocumentName,
      description: l.eventAttachmentDocumentDescription,
    );
    _title.text = editor.draft.title;
    _location.text = editor.draft.location;
    _description.text = editor.draft.description;
    setState(() => _editor = editor);
  }

  void _change(EventDraft Function(EventDraft draft) change) {
    final editor = _editor;
    if (editor == null) return;
    setState(() => editor.edit(change));
  }

  // ---------------------------------------------------------------- saving

  Future<bool> _confirmCutLoose(int count) {
    final l = context.l10n;
    return confirmAction(
      context,
      title: l.eventCutLooseTitle(count),
      detail: l.eventCutLooseBody(count),
      confirm: l.eventCutLooseConfirm,
    );
  }

  Future<void> _save() async {
    final editor = _editor;
    if (editor == null || _saving) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    FocusScope.of(context).unfocus();
    if (editor.pending == null &&
        (editor.problems.isNotEmpty ||
            (editor.remindersTouched && editor.reminderIssue != null))) {
      setState(() => _showProblems = true);
      return;
    }
    // What the title says goes into the fields first, to be seen.
    if (_isNew && editor.pending == null && _quick.takeBeforeSaving()) return;

    // An own series that only goes as a whole asks first, as the web app
    // does; one of a connected calendar is saved as before.
    if (editor.wholeSeries == SeriesOrigin.own && editor.dirty) {
      final agreed = await confirmAction(
        context,
        title: l.eventWholeSeriesEditTitle,
        detail: l.eventWholeSeriesEditDetail(editor.data?.row?.title ?? ''),
        confirm: l.eventWholeSeriesEditConfirm,
      );
      if (!agreed || !mounted) return;
    }

    setState(() {
      _saving = true;
      _notice = null;
    });
    final files = editor.attachment is NewAttachment;
    final outcome = await editor.save(confirm: _confirmCutLoose);
    if (!mounted) return;
    setState(() => _saving = false);

    switch (outcome) {
      case EventSaved(:final target, :final calendarFresh):
        // The server filed a document the device does not hold yet.
        if (files) unawaited(ref.read(syncProvider.notifier).syncNow());
        if (!calendarFresh) {
          messenger.showSnackBar(
            SnackBar(content: Text(l.eventSavedCalendarLater)),
          );
        }
        _closing = true;
        navigator.pop(target);
      case SavedWithoutReminders(:final target, :final failure):
        // A refusal will not go away by trying again.
        if (rightsAreStale(failure) || failure == WriteFailure.refused) {
          messenger.showSnackBar(
            SnackBar(content: Text(l.eventRemindersRefused)),
          );
          _closing = true;
          navigator.pop(target);
        } else {
          setState(() => _notice = l.eventSavedRemindersMissing);
        }
      case NotSaved(:final failure):
        if (failure == WriteFailure.signedOut) return;
        final message = l.eventWriteFailure(failure.name);
        if (stateIsStale(failure)) {
          // The form has nothing left to offer; the calendar shows what
          // there is now.
          messenger.showSnackBar(SnackBar(content: Text(message)));
          _closing = true;
          navigator.pop();
          return;
        }
        var notice = message;
        if (failure == WriteFailure.refused ||
            failure == WriteFailure.calendarGone) {
          final dropped = await editor.reloadChoices();
          if (!mounted) return;
          if (dropped.isNotEmpty) {
            notice = [
              message,
              for (final name in dropped) l.eventPersonGone(name),
            ].join('\n');
          }
        }
        setState(() => _notice = notice);
      case SaveCancelled():
        break;
    }
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final discard = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
      destructive: true,
    );
    if (!discard || !mounted) return;
    setState(() => _closing = true);
    navigator.pop();
  }

  // ----------------------------------------------------------- day and time

  /// Takes the keyboard away before a choice opens. Otherwise the title
  /// would get the focus back once the choice closes, and the keyboard
  /// would cover the form again.
  void _dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  Future<DateTime?> _pickDay(DateTime current, {DateTime? notBefore}) async {
    _dismissKeyboard();
    final limit = notBefore ?? DateTime(current.year - 5);
    final first = DateTime(limit.year, limit.month, limit.day);
    final shown = DateTime(current.year, current.month, current.day);
    final picked = await showDatePicker(
      context: context,
      // An end that lies before the start is shown at the start.
      initialDate: shown.isBefore(first) ? first : shown,
      firstDate: first,
      lastDate: DateTime(first.year + 15),
    );
    return picked == null
        ? null
        : DateTime.utc(
            picked.year,
            picked.month,
            picked.day,
            current.hour,
            current.minute,
          );
  }

  Future<DateTime?> _pickTime(DateTime current) async {
    _dismissKeyboard();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
    );
    return picked == null
        ? null
        : DateTime.utc(
            current.year,
            current.month,
            current.day,
            picked.hour,
            picked.minute,
          );
  }

  Future<void> _pickStartDay() async {
    final picked = await _pickDay(_editor!.draft.start);
    if (picked != null) _quick.touched();
    if (picked != null) _change((draft) => withStart(draft, picked));
  }

  Future<void> _pickStartTime() async {
    final picked = await _pickTime(_editor!.draft.start);
    if (picked != null) _quick.touched();
    if (picked != null) _change((draft) => withStart(draft, picked));
  }

  /// The end the form starts from where the appointment has none yet.
  DateTime _proposedEnd(EventDraft draft) =>
      draft.allDay ? draft.start : draft.start.add(const Duration(hours: 1));

  Future<void> _pickEndDay() async {
    final draft = _editor!.draft;
    final picked = await _pickDay(
      draft.end ?? _proposedEnd(draft),
      notBefore: draft.start,
    );
    if (picked != null) _quick.touched();
    if (picked != null) {
      _change(
        (draft) =>
            draft.endDayOnly ? draft.withEndDay(picked) : draft.withEnd(picked),
      );
    }
  }

  Future<void> _pickEndTime() async {
    final draft = _editor!.draft;
    final picked = await _pickTime(draft.end ?? _proposedEnd(draft));
    if (picked != null) _quick.touched();
    if (picked != null) _change((draft) => draft.withEnd(picked));
  }

  /// Opens the web app's fields for the repetition.
  Future<void> _pickRepeat() async {
    _dismissKeyboard();
    final editor = _editor;
    if (editor == null) return;
    final chosen = await showModalBottomSheet<Repeat>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => EventRepeatSheet(
        repeat: editor.draft.repeat,
        startDay: dayOfClock(editor.draft.start),
        ruleDay: editor.ruleDay,
        offersMonthWeekday: editor.data?.offersMonthWeekday ?? false,
        offersNone: editor.offersNoRepeat,
      ),
    );
    if (chosen == null || !mounted) return;
    _change((draft) => draft.copyWith(repeat: chosen));
  }

  // ------------------------------------------------------------- reminders

  String _reminderName(ReminderChoice choice) {
    final l = context.l10n;
    return switch (choice) {
      LeadReminder(:final lead) => l.eventReminderLead(reminderLeadKey(lead)),
      _ => l.taskReminderOwnMoment,
    };
  }

  /// Takes [choices] into the form, unless they cannot be there at all.
  void _setReminders(List<ReminderChoice> choices) {
    final editor = _editor!;
    final l = context.l10n;
    final issue = editor.reminderIssueOf(choices);
    if (issue == ReminderProblem.tooMany ||
        issue == ReminderProblem.afterStart) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            issue == ReminderProblem.tooMany
                ? l.eventRemindersFull
                : l.eventReminderAfterStart,
          ),
        ),
      );
      return;
    }
    setState(() => editor.setReminders(choices));
  }

  /// Asks which reminder; [replacing] is the one being changed.
  Future<void> _chooseReminder([ReminderChoice? replacing]) async {
    _dismissKeyboard();
    final editor = _editor!;
    final l = context.l10n;
    final anchor = editor.reminderAnchorNow;
    final others = [
      for (final choice in editor.reminders)
        if (choice != replacing) choice,
    ];
    final picked = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => ReminderSheet(
        title: l.eventRemindersLabel,
        leadLabel: (lead) => l.eventReminderLead(reminderLeadKey(lead)),
        current: replacing,
        anchor: anchor,
        now: DateTime.now(),
        offerNone: false,
        taken: {
          for (final choice in others)
            if (choice is LeadReminder) choice.lead,
        },
      ),
    );
    if (!mounted) return;
    if (picked is ReminderChoice) {
      _setReminders([...others, picked]);
    } else if (picked == reminderOwnMoment) {
      final latest = editor.latestReminder?.toLocal();
      final hourBefore = anchor.toLocal().subtract(const Duration(hours: 1));
      final at = await pickReminderMoment(
        context,
        initial: replacing is MomentReminder
            ? replacing.at.toLocal()
            : hourBefore,
        notAfter: latest,
        tooLate: l.eventReminderAfterStart,
      );
      if (at != null && mounted) {
        _setReminders([...others, MomentReminder(at)]);
      }
    }
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    // Read while the page opens: nothing comes of it unless it is watched.
    final zone = ref.watch(householdZoneProvider).value;
    final l = context.l10n;
    final editor = _editor;
    final title = _isNew
        ? l.eventNew
        : widget.scope == EventScope.single
        ? l.eventEdit
        : l.eventScope(widget.scope.name);

    if (editor == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: _closing
            ? EmptyState(
                icon: Icons.event_busy_outlined,
                title: l.eventGoneTitle,
                description: l.eventGoneBody,
              )
            : Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(l.eventFormLoading),
                  ],
                ),
              ),
      );
    }
    editor.zone = zone;

    if (editor.gone) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: EmptyState(
          icon: Icons.event_busy_outlined,
          title: l.eventGoneTitle,
          description: l.eventChangedElsewhere,
        ),
      );
    }

    return FormGuard(
      canPop: _closing || !editor.dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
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
            else
              TextButton(onPressed: _save, child: Text(l.save)),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: _fields(editor),
          ),
        ),
      ),
    );
  }

  List<Widget> _fields(EventEditor editor) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final draft = editor.draft;
    final problems = _showProblems ? editor.problems : const <DraftProblem>{};
    final notice = _notice;

    Widget note(String text, {Color? color}) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(color: color ?? muted),
      ),
    );

    return [
      if (notice != null) _Banner(icon: Icons.error_outline, text: notice),
      TextField(
        controller: _title,
        autofocus: _isNew,
        maxLength: 200,
        textCapitalization: TextCapitalization.sentences,
        style: theme.textTheme.titleLarge,
        decoration: InputDecoration(
          labelText: l.eventTitleLabel,
          errorText: problems.contains(DraftProblem.titleMissing)
              ? l.titleRequired
              : null,
          counterText: '',
          border: const OutlineInputBorder(),
        ),
        onChanged: (text) {
          _quick.typed();
          _change((draft) => draft.copyWith(title: text));
        },
      ),
      if (_isNew)
        QuickTitleLine(
          quick: _quick,
          hint: l.quickAddEventHint,
          onTake: _quick.take,
        ),
      const SizedBox(height: 4),
      SwitchListTile(
        contentPadding: const EdgeInsets.only(left: 4),
        secondary: const Icon(Icons.wb_sunny_outlined),
        title: Text(l.eventAllDay),
        value: draft.allDay,
        onChanged: (value) {
          _quick.touched();
          _change((draft) => withAllDay(draft, value));
        },
      ),
      _WhenRow(
        icon: Icons.schedule,
        label: draft.allDay ? l.eventFirstDayLabel : l.eventStartLabel,
        day: draft.start,
        time: draft.allDay ? null : draft.start,
        onDay: editor.dayFixed ? null : _pickStartDay,
        onTime: _pickStartTime,
      ),
      _WhenRow(
        icon: Icons.flag_outlined,
        label: draft.allDay ? l.eventLastDayLabel : l.eventEndLabel,
        day: draft.end,
        time: draft.allDay || draft.endDayOnly ? null : draft.end,
        // An end that names only its day can be given a time.
        timeless: draft.endDayOnly ? l.eventEndWithoutTime : null,
        empty: draft.allDay ? l.eventSameDay : l.eventNoEnd,
        onDay: _pickEndDay,
        onTime: _pickEndTime,
        onClear: draft.end == null
            ? null
            : () => _change((draft) => draft.withEnd(null)),
        clearTooltip: l.eventRemoveEnd,
      ),
      if (problems.contains(DraftProblem.endBeforeStart))
        note(l.eventEndBeforeStart, color: theme.colorScheme.error),
      if (editor.otherZoneThanHousehold) note(l.eventTimesOfDevice),
      if (editor.dayFixed) note(l.eventDayFixed),
      if (editor.wholeSeries != null) note(l.eventWholeSeriesOnly),
      if (!editor.isNew)
        if (icsSourceHint(l, editor.data?.row) case final hint?) note(hint),
      if (editor.showsRepeat) ..._repeat(editor, problems, note),
      const SizedBox(height: 12),
      TextField(
        controller: _location,
        maxLength: 200,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: l.eventLocationLabel,
          prefixIcon: const Icon(Icons.place_outlined),
          counterText: '',
          border: const OutlineInputBorder(),
        ),
        onChanged: (text) => _change((draft) => draft.copyWith(location: text)),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _description,
        minLines: 2,
        maxLines: 8,
        maxLength: 5000,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: l.eventDescriptionLabel,
          counterText: '',
          alignLabelWithHint: true,
          border: const OutlineInputBorder(),
        ),
        onChanged: (text) =>
            _change((draft) => draft.copyWith(description: text)),
      ),
      const SizedBox(height: 16),
      ..._people(editor),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        key: ValueKey('visibility ${draft.visibility}'),
        initialValue: draft.visibility,
        onTap: _dismissKeyboard,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: l.eventVisibilityLabel,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final visibility in const ['all', 'assignees', 'private'])
            DropdownMenuItem(
              value: visibility,
              child: Text(l.eventVisibility(visibility)),
            ),
        ],
        onChanged: (value) => _change(
          (draft) => draft.copyWith(visibility: value ?? draft.visibility),
        ),
      ),
      const SizedBox(height: 16),
      ..._look(editor, note),
      ..._attachment(editor),
      if (editor.showsCalendar && !editor.draft.target.leavesOwnCalendar) ...[
        const SizedBox(height: 16),
        _calendar(editor),
      ],
      if (editor.showsTarget) ...[
        const SizedBox(height: 16),
        ..._target(editor),
      ],
      const SizedBox(height: 20),
      ..._reminders(editor, note),
    ];
  }

  /// Opens the web app's choice of icons for the appointment.
  Future<void> _pickIcon() async {
    _dismissKeyboard();
    final editor = _editor;
    if (editor == null) return;
    final chosen = await showEventIconSheet(
      context,
      current: editor.draft.icon,
    );
    if (chosen == null || !mounted) return;
    _change((draft) => draft.copyWith(icon: chosen));
  }

  /// Colour, icon, countdown and thin band, as the web app offers them.
  List<Widget> _look(
    EventEditor editor,
    Widget Function(String text, {Color? color}) note,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final draft = editor.draft;
    final icon = eventIconName(draft.icon);
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
    return [
      heading(l.eventColorField),
      ColorDots(
        tones: eventColors,
        chosen: draft.color ?? '',
        label: l.eventColorField,
        noneLabel: l.eventColorInherit,
        onChosen: (tone) =>
            _change((draft) => draft.withColor(tone.isEmpty ? null : tone)),
      ),
      const SizedBox(height: 8),
      if (draft.color == null) note(l.eventColorInheritHint),
      const SizedBox(height: 8),
      heading(l.eventIconField),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          onPressed: _pickIcon,
          icon: LucideIcon(icon, size: 20, extra: true),
          label: Text(eventIconLabel(l, icon)),
        ),
      ),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: const EdgeInsets.only(left: 4),
        secondary: const Icon(Icons.hourglass_empty),
        title: Text(l.eventCountdownToggle),
        subtitle: Text(l.eventCountdownHint),
        value: draft.countdown,
        onChanged: (on) => _change((draft) => draft.copyWith(countdown: on)),
      ),
      if (editor.data?.offersMarker ?? false)
        SwitchListTile(
          key: const ValueKey('event marker'),
          contentPadding: const EdgeInsets.only(left: 4),
          secondary: const Icon(Icons.horizontal_rule),
          title: Text(l.eventMarkerToggle),
          subtitle: Text(l.eventMarkerHint),
          value: draft.marker,
          onChanged: (on) => _change((draft) => draft.copyWith(marker: on)),
        ),
    ];
  }

  List<Widget> _repeat(
    EventEditor editor,
    Set<DraftProblem> problems,
    Widget Function(String text, {Color? color}) note,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    if (editor.foreignRepeat) {
      return [
        ListTile(
          contentPadding: const EdgeInsets.only(left: 4),
          leading: const Icon(Icons.repeat),
          title: Text(l.taskRepeatForeign),
          subtitle: Text(l.taskRepeatForeignHint),
        ),
      ];
    }
    return [
      ListTile(
        key: const ValueKey('event repeat'),
        contentPadding: const EdgeInsets.only(left: 4),
        leading: const Icon(Icons.repeat),
        title: Text(l.eventRepeatLabel),
        subtitle: Text(describeEventRepeat(l, editor.draft.repeat)),
        trailing: const Icon(Icons.chevron_right),
        onTap: _pickRepeat,
      ),
      if (problems.contains(DraftProblem.repeatEndsBeforeStart))
        note(l.eventRepeatEndsBeforeStart, color: theme.colorScheme.error),
    ];
  }

  List<Widget> _people(EventEditor editor) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final members = editor.data?.members ?? const <MemberRow>[];
    final chosen = editor.draft.assignees;
    // Somebody assigned whom the form cannot name still counts.
    final unknown = [
      for (final id in chosen)
        if (!members.any((m) => m.id == id))
          MemberRow(
            id: id,
            displayName: l.eventPersonUnknown(id),
            avatarColor: '',
          ),
    ];
    final people = [...members, ...unknown];
    if (people.isEmpty) return const [];
    return [
      Text(
        l.eventAssigneesLabel,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final member in people)
            FilterChip(
              avatar: MemberAvatar(member: member, radius: 10),
              showCheckmark: false,
              label: Text(member.displayName),
              selected: chosen.contains(member.id),
              onSelected: (selected) => _change(
                (draft) => draft.copyWith(
                  assignees: selected
                      ? [...draft.assignees, member.id]
                      : [
                          for (final id in draft.assignees)
                            if (id != member.id) id,
                        ],
                ),
              ),
            ),
        ],
      ),
    ];
  }

  /// Where the appointment is written to besides Yuvomi, grouped by
  /// account as in the web app.
  List<Widget> _target(EventEditor editor) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final choices = editor.targetChoices;
    final chosen = editor.draft.target;
    String group(SyncTargetChoice choice) => switch (choice.kind) {
      SyncTargetKind.google => l.eventSyncTargetGoogle,
      SyncTargetKind.caldav => '${l.eventSyncTargetCaldav} · ${choice.account}',
      SyncTargetKind.outlook =>
        '${l.eventSyncTargetOutlook} · ${choice.account}',
    };
    final named = {for (final c in choices) c.target.value: c};
    final items = <DropdownMenuItem<String>>[
      if (editor.offersLocal)
        DropdownMenuItem(value: '', child: Text(l.eventSyncTargetLocal)),
    ];
    String? last;
    for (final choice in choices) {
      final heading = group(choice);
      if (heading != last) {
        last = heading;
        items.add(
          DropdownMenuItem(
            enabled: false,
            value: 'group:$heading',
            child: Text(
              heading,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        );
      }
      items.add(
        DropdownMenuItem(
          value: choice.target.value,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 12),
            child: Text(choice.name, overflow: TextOverflow.ellipsis),
          ),
        ),
      );
    }
    final current = named.containsKey(chosen.value)
        ? chosen.value
        : editor.offersLocal || choices.isEmpty
        ? ''
        : choices.first.target.value;
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final instead = named[current]?.name ?? l.eventSyncTargetLocal;
    return [
      DropdownButtonFormField<String>(
        key: ValueKey('target $current'),
        initialValue: current,
        onTap: _dismissKeyboard,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: l.eventSyncTarget,
          helperText: l.eventSyncTargetHint,
          helperMaxLines: 2,
          prefixIcon: const Icon(Icons.cloud_sync_outlined),
          border: const OutlineInputBorder(),
        ),
        selectedItemBuilder: (context) => [
          for (final item in items)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(switch (named[item.value]) {
                final choice? => '${choice.name} · ${group(choice)}',
                null => l.eventSyncTargetLocal,
              }, overflow: TextOverflow.ellipsis),
            ),
        ],
        items: items,
        onChanged: (value) {
          final target = SyncTarget.parse(value);
          if (target == null) return;
          setState(() => editor.chooseTarget(target));
        },
      ),
      if (chosen is OutlookTarget)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(l.eventSyncTargetOutlookHint, style: hint),
        ),
      if (editor.targetHint case final why?)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(switch (why) {
            TargetHint.ambiguous => l.eventSyncTargetAmbiguous,
            TargetHint.severalPeople => l.eventSyncTargetSeveral(instead),
          }, style: hint),
        ),
    ];
  }

  Widget _calendar(EventEditor editor) {
    final l = context.l10n;
    final calendars = editor.data?.calendars ?? const <LocalCalendar>[];
    final chosen = editor.draft.calendarId;
    return DropdownButtonFormField<int>(
      key: ValueKey('calendar $chosen ${calendars.length}'),
      initialValue: calendars.any((c) => c.id == chosen) ? chosen : null,
      onTap: _dismissKeyboard,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: l.eventCalendarLabel,
        prefixIcon: const Icon(Icons.calendar_month_outlined),
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final calendar in calendars)
          DropdownMenuItem(
            value: calendar.id,
            child: Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: parseHexColor(calendar.color ?? ''),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(calendar.name, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
      ],
      onChanged: (value) => _change((draft) => draft.withCalendar(value)),
    );
  }

  List<Widget> _reminders(
    EventEditor editor,
    Widget Function(String text, {Color? color}) note,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final anchor = editor.reminderAnchorNow;
    final sorted = [...editor.reminders]
      ..sort(
        (a, b) => (momentOf(a, anchor) ?? anchor).compareTo(
          momentOf(b, anchor) ?? anchor,
        ),
      );
    final status = ref.watch(reminderStatusProvider).value;
    final silent =
        status == ReminderStatus.off || status == ReminderStatus.blocked;
    final issue = editor.remindersTouched ? editor.reminderIssue : null;

    return [
      Text(
        l.eventRemindersLabel,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      if (!editor.remindersReadable)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: note(l.eventRemindersUnreadable),
        )
      else ...[
        for (final choice in sorted)
          ListTile(
            contentPadding: const EdgeInsets.only(left: 4),
            leading: const Icon(Icons.notifications_outlined),
            title: Text(_reminderName(choice)),
            subtitle: Text(
              formatMoment(context, momentOf(choice, anchor) ?? anchor),
            ),
            trailing: IconButton(
              tooltip: l.removeReminder,
              icon: const Icon(Icons.close),
              onPressed: () => _setReminders([
                for (final other in editor.reminders)
                  if (other != choice) other,
              ]),
            ),
            onTap: () => _chooseReminder(choice),
          ),
        if (editor.canAddReminder)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _chooseReminder,
              icon: const Icon(Icons.add),
              label: Text(l.eventReminderAdd),
            ),
          )
        else
          note(l.eventRemindersFull),
        if (issue == ReminderProblem.sameAsSeries)
          note(l.eventReminderSameAsSeries, color: theme.colorScheme.error),
        if (editor.seriesRemindersElsewhere)
          note(l.eventRemindersInheritedHint),
        if (editor.remindsBeforeFirstOnly && sorted.isNotEmpty)
          note(l.eventRemindersSeriesHint),
        if (silent && sorted.isNotEmpty) note(l.taskReminderHintDeviceSilent),
      ],
    ];
  }
}

/// A day and, where there is one, a time, each to be tapped on its own.
class _WhenRow extends StatelessWidget {
  const _WhenRow({
    required this.icon,
    required this.label,
    required this.day,
    required this.time,
    required this.onDay,
    required this.onTime,
    this.empty,
    this.timeless,
    this.onClear,
    this.clearTooltip,
  });

  final IconData icon;
  final String label;

  /// The day shown; `null` for an end the appointment does not have.
  final DateTime? day;

  /// The time shown; `null` for whole days.
  final DateTime? time;

  /// `null` where the day cannot be changed.
  final VoidCallback? onDay;
  final VoidCallback onTime;

  /// What stands in the place of a day there is not.
  final String? empty;

  /// What stands in the place of a time there is not.
  final String? timeless;
  final VoidCallback? onClear;
  final String? clearTooltip;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final day = this.day;
    final time = this.time;
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 4),
      leading: Icon(icon),
      title: Text(label),
      subtitle: Wrap(
        spacing: 4,
        children: [
          TextButton(
            onPressed: onDay,
            child: Text(
              day == null ? empty ?? '' : DateFormat.yMMMEd(locale).format(day),
            ),
          ),
          if (time != null)
            TextButton(onPressed: onTime, child: Text(clockText(time, locale)))
          else if (timeless case final timeless?)
            TextButton(onPressed: onTime, child: Text(timeless)),
        ],
      ),
      trailing: onClear == null
          ? null
          : IconButton(
              tooltip: clearTooltip,
              icon: const Icon(Icons.close),
              onPressed: onClear,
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
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: scheme.onErrorContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: TextStyle(color: scheme.onErrorContainer)),
          ),
        ],
      ),
    );
  }
}
