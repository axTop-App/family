import 'dart:io';

import 'package:collection/collection.dart';

import '../account/own_defaults.dart';
import '../api/api_exception.dart';
import '../db/database.dart';
import '../places/place.dart';
import '../reminders/reminder_choice.dart';
import '../time/household_time.dart';
import 'event_attachment.dart';
import 'event_draft.dart';
import 'event_form_loader.dart';
import 'event_reminders.dart';
import 'event_rights.dart';
import 'event_scope.dart';
import 'event_time.dart';
import 'event_writer.dart';
import 'repeat.dart';
import 'write_failure.dart';
import 'sync_targets.dart';

/// The form of an appointment without its widgets: what was read when it
/// opened, what the person entered since, what keeps it from being saved,
/// and what saving it sends. The page shows this and calls it; a test does
/// the same against a stand-in server.
/// Why the people of a new appointment chose no sync target.
enum TargetHint {
  /// Several calendars name exactly these people.
  ambiguous,

  /// Several people, and no calendar names exactly them.
  severalPeople,
}

class EventEditor {
  EventEditor({
    required this.loader,
    required this.writer,
    this.held,
    this.copyOf,
    this.scope = EventScope.single,
    this.day,
    this.people,
    this.zone,
    this.device = const Device(),
    this.defaults = const EventDefaults(),
    this.me,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final EventFormLoader loader;
  final EventWriter writer;

  /// The appointment as the device held it when the form was asked for;
  /// `null` for a new one.
  final CalendarEventRow? held;

  /// For a new appointment that is a copy: its original.
  final CalendarEventRow? copyOf;

  /// How far the change reaches. A new appointment and one that does not
  /// repeat are [EventScope.single].
  final EventScope scope;

  /// For a new appointment: the day chosen in the calendar (`YYYY-MM-DD`).
  final String? day;

  /// For a new appointment opened for somebody: the people it starts with,
  /// which count as chosen. `null` leaves it to the calendar and the own
  /// defaults.
  final List<int>? people;

  /// The household's time zone as far as the device knows it. The page
  /// keeps it up to date.
  String? zone;
  final Device device;

  /// What a new appointment starts with: its length, the own reminders
  /// and, where chosen, the own account [me] as its person.
  final EventDefaults defaults;
  final int? me;
  final DateTime Function() _clock;

  /// What was read when the form opened; `null` until then.
  EventFormData? data;

  /// The appointment as the form opened with it; `null` for a new one. A
  /// save sends what differs from this.
  EventDraft? before;

  /// What the form shows.
  late EventDraft draft;
  EventDraft? _opened;

  /// The reminders the form shows, and whether the person changed them.
  List<ReminderChoice> reminders = const [];
  bool remindersTouched = false;

  /// What the save does with the attachment, and the words it files a new
  /// one with.
  AttachmentChange attachment = const KeepAttachment();
  AttachmentWords? attachmentWords;

  /// The appointment is saved and its reminders are not: the next save
  /// sends only them.
  SavedWithoutReminders? pending;

  bool get isNew => held == null;
  bool get isOpen => data != null;

  /// The server no longer has the appointment the form was asked for.
  bool get gone => data?.gone ?? false;

  // --------------------------------------------------------------- opening

  /// Reads what the form needs and fills it. Never fails: what cannot be
  /// read is replaced by what the device knows.
  Future<void> open() async {
    final loaded = await loader.load(
      held: held,
      copyOf: copyOf,
      scope: scope,
      zone: zone,
    );
    data = loaded;
    if (loaded.signedOut) await writer.sessionEnded();
    if (loaded.rightsStale) await writer.refreshRights();
    if (loaded.gone) {
      await writer.refreshCalendar();
      writer.calendarChanged?.call();
    }

    _peopleChosen = false;
    _visibilityChosen = false;
    final row = loaded.row;
    final copied = loaded.copy;
    if (row == null && copied != null) {
      _openCopy(copied, loaded);
    } else if (row == null) {
      final proposed = newEventDraft(
        day: day ?? '',
        now: device.wallAt(_clock()),
        length: defaults.length,
      );
      // Where the household has several calendars the form shows which
      // one a new appointment goes into.
      final preset = loaded.calendars.length > 1
          ? loaded.calendars
                .firstWhere(
                  (c) => c.isDefault,
                  orElse: () => loaded.calendars.first,
                )
                .id
          : null;
      draft = proposed.withCalendar(preset);
      if (people case final people?) {
        final members = {for (final m in loaded.members) m.id};
        draft = draft.copyWith(
          assignees: [
            for (final id in people)
              if (members.contains(id)) id,
          ],
        );
        _peopleChosen = true;
      }
      before = null;
      targetByHand = false;
      // An own default that takes it out of the household's calendars
      // takes it out of what they say about new appointments, too.
      _preset(
        _offeredDefault?.leavesOwnCalendar ?? false ? null : _calendarOfDraft,
      );
      // Where the appointment is written to follows its people from the
      // start; that is where it begins, not a change.
      followPeople();
    } else {
      final read =
          draftOf(
            row,
            zone: zone,
            device: device,
            primaryAssignee: loaded.primaryAssignee,
            calendarId: loaded.calendarId,
          ) ??
          EventDraft(title: row.title, start: device.wallAt(_clock()));
      // Where it is written to now is where the form begins.
      final current = read.withTarget(loaded.currentTarget);
      before = current;
      draft = current;
      targetByHand = false;
    }
    _opened = draft;

    final stored = loaded.reminders.stored;
    reminders = copied != null
        ? [
            for (final minutes in copied.leads.take(maxEventReminders))
              LeadReminder(Duration(minutes: minutes)),
          ]
        : stored == null
        ? const []
        : row == null
        // A new appointment starts with the own reminders; saving sends
        // them as if chosen.
        ? [
            for (final lead in defaults.leads.take(maxEventReminders))
              LeadReminder(lead),
          ]
        : reminderChoices(stored, loaded.reminders.anchor);
    remindersTouched = false;
  }

  /// The form as a copy of an appointment: everything that says what, when,
  /// where and who, but no repetition, no countdown and no attachment.
  void _openCopy(EventCopy copy, EventFormData loaded) {
    final read =
        draftOf(
          copy.row,
          zone: zone,
          device: device,
          primaryAssignee: copy.primaryAssignee,
          calendarId: copy.calendarId,
        ) ??
        EventDraft(title: copy.row.title, start: device.wallAt(_clock()));
    // Only people of the household can be put on a new appointment.
    final members = {for (final m in loaded.members) m.id};
    draft = read
        .copyWith(
          repeat: const NoRepeat(),
          countdown: false,
          // The field has one line.
          location: placeToCopy(read.location)
              .replaceAll(RegExp(r'\s*\n\s*'), ' '),
          marker: loaded.offersMarker && read.marker,
          visibility: copy.private ? 'private' : null,
          assignees: [
            for (final id in read.assignees)
              if (members.contains(id)) id,
          ],
        )
        .withCalendar(
          loaded.calendars.length > 1
              ? (loaded.calendars.any((c) => c.id == copy.calendarId)
                    ? copy.calendarId
                    : _defaultCalendar?.id)
              : null,
        );
    before = null;
    // What the original had counts as chosen.
    _peopleChosen = true;
    _visibilityChosen = true;
    targetByHand = false;
    if (copy.target case final target?) {
      chooseTarget(target);
    } else {
      followPeople();
    }
  }

  // ------------------------------------------------- what a calendar says

  /// Whether the person chose the people and who sees it; until then a new
  /// appointment takes both from its calendar.
  bool _peopleChosen = false;
  bool _visibilityChosen = false;

  LocalCalendar? get _defaultCalendar {
    final calendars = data?.calendars ?? const <LocalCalendar>[];
    return calendars.where((c) => c.isDefault).firstOrNull ??
        calendars.firstOrNull;
  }

  /// The household's calendar the form files into; `null` where the
  /// appointment leaves for a connected one.
  LocalCalendar? get _calendarOfDraft {
    if (draft.target.leavesOwnCalendar) return null;
    final id = draft.calendarId;
    if (id == null) return _defaultCalendar;
    return data?.calendars.where((c) => c.id == id).firstOrNull;
  }

  /// The people [calendar] names, as far as they are in the household.
  List<int> _peopleOf(LocalCalendar? calendar) {
    final members = {
      for (final m in data?.members ?? const <MemberRow>[]) m.id,
    };
    return [
      for (final id in calendar?.people ?? const <int>[])
        if (members.contains(id)) id,
    ];
  }

  /// Fills what the person has not chosen: the people [calendar] names,
  /// otherwise, where the own defaults say so, the person; and who sees it.
  void _preset(LocalCalendar? calendar) {
    final named = _peopleOf(calendar);
    final mine = me;
    draft = draft.copyWith(
      assignees: _peopleChosen
          ? null
          : named.isNotEmpty
          ? named
          : [if (defaults.assignMe && mine != null) mine],
      visibility: _visibilityChosen ? null : calendar?.visibility ?? 'all',
    );
  }

  /// Takes what the person entered into the form, and what follows from it:
  /// another calendar brings its people, other people choose the sync
  /// target, and a weekday of the month moves along with the start.
  void edit(EventDraft Function(EventDraft draft) change) {
    final was = draft;
    draft = change(was);
    final people = !const ListEquality<int>().equals(
      was.assignees,
      draft.assignees,
    );
    if (people) _peopleChosen = true;
    if (was.visibility != draft.visibility) _visibilityChosen = true;
    if (isNew && was.calendarId != draft.calendarId) {
      _preset(_calendarOfDraft);
      followPeople();
    }
    // Until the person chooses a sync target, it follows the people.
    if (people) followPeople();
    final repeat = draft.repeat;
    if (repeat is RuleRepeat &&
        repeat.nth != null &&
        was.repeat == repeat &&
        !foreignRepeat) {
      draft = draft.copyWith(
        repeat: repeat.copyWith(
          nth: () => followedMonthWeekday(
            repeat.nth!,
            _ruleDayOf(was),
            _ruleDayOf(draft),
          ),
        ),
      );
    }
  }

  /// The day of the start on the clock of the household, where the server
  /// counts the weekdays of a rule.
  String get ruleDay => _ruleDayOf(draft);

  String _ruleDayOf(EventDraft draft) => dayOfClock(
    draft.allDay
        ? draft.start
        : householdWall(draft.start, zone: zone, device: device),
  );

  /// Reads the people and the calendars again, after the server refused
  /// what was entered: one of them may be gone. A person who is no longer
  /// in the household is taken out of the form; their names are returned so
  /// the form can say who.
  Future<List<String>> reloadChoices() async {
    final loaded = data;
    if (loaded == null) return const [];
    final fresh = await loader.load(scope: EventScope.single, zone: zone);
    // Nothing to compare with when the household could not be read.
    if (fresh.members.isEmpty) return const [];
    final known = {for (final m in loaded.members) m.id: m.displayName};
    final still = {for (final m in fresh.members) m.id};
    final dropped = [
      for (final id in draft.assignees)
        if (!still.contains(id)) id,
    ];
    data = EventFormData(
      row: loaded.row,
      fresh: loaded.fresh,
      gone: loaded.gone,
      primaryAssignee: loaded.primaryAssignee,
      calendarId: loaded.calendarId,
      seriesStart: loaded.seriesStart,
      members: fresh.members,
      calendars: fresh.calendars.isEmpty ? loaded.calendars : fresh.calendars,
      reminders: loaded.reminders,
      targets: loaded.targets,
      ownCalendar: loaded.ownCalendar,
      currentTarget: loaded.currentTarget,
      retargetable: loaded.retargetable,
      copy: loaded.copy,
      offersMarker: loaded.offersMarker,
      offersMonthWeekday: loaded.offersMonthWeekday,
    );
    if (dropped.isNotEmpty) {
      draft = draft.copyWith(
        assignees: [
          for (final id in draft.assignees)
            if (still.contains(id)) id,
        ],
      );
    }
    final calendars = data!.calendars;
    if (draft.calendarId != null &&
        calendars.isNotEmpty &&
        !calendars.any((c) => c.id == draft.calendarId)) {
      draft = draft.withCalendar(before?.calendarId);
    }
    return [for (final id in dropped) known[id] ?? '$id'];
  }

  // ------------------------------------------------------- sync target

  /// Whether the person chose the sync target; from then on the people no
  /// longer choose it.
  bool targetByHand = false;

  /// Why the people did not choose a target, for the form to say.
  TargetHint? targetHint;

  /// The person chooses where the appointment is written to.
  void chooseTarget(SyncTarget target) {
    targetByHand = true;
    targetHint = null;
    draft = draft.withTarget(target);
    // A calendar elsewhere never widens who sees the appointment.
    if (isNew && !target.leavesOwnCalendar) _preset(_calendarOfDraft);
  }

  /// The own default target, where the server offers it.
  SyncTarget? get _offeredDefault {
    final own = SyncTarget.parse(defaults.target);
    final offered = data?.targets.any((c) => c.target == own) ?? false;
    return offered ? own : null;
  }

  /// Sets the sync target of a new appointment after its people (#1060):
  /// the one calendar whose default people they are, otherwise the own
  /// default where it is offered, otherwise none. Not once the person
  /// chose one.
  void followPeople() {
    final targets = data?.targets ?? const <SyncTargetChoice>[];
    if (!isNew || targetByHand || targets.isEmpty) return;
    // A calendar made for its people keeps the appointment: they do not
    // pull it out again.
    final calendar = _calendarOfDraft;
    final kept =
        calendar != null &&
        (_peopleOf(calendar).isNotEmpty || calendar.visibility != 'all');
    final routed = assigneeTarget(targets, kept ? const [] : draft.assignees);
    final target = routed.target ?? _offeredDefault ?? const LocalTarget();
    draft = draft.withTarget(target);
    targetHint = routed.ambiguous
        ? TargetHint.ambiguous
        : routed.severalPeople
        ? TargetHint.severalPeople
        : null;
  }

  /// What the person may choose as the target. An appointment written into
  /// a Google or CalDAV calendar stays in one: the server does not take it
  /// back into Yuvomi, and Outlook is only written beside Yuvomi. Its target
  /// stays in the list where the server no longer offers it, as in the web
  /// app, so that saving does not move it.
  List<SyncTargetChoice> get targetChoices {
    final offered = data?.targets ?? const <SyncTargetChoice>[];
    final now = isNew ? null : data?.currentTarget;
    if (now == null || !now.leavesOwnCalendar) return offered;
    return [
      for (final choice in offered)
        if (choice.target.leavesOwnCalendar) choice,
      if (!offered.any((c) => c.target == now))
        switch (now) {
          GoogleTarget(:final id) => SyncTargetChoice(
            target: now,
            name: id,
            kind: SyncTargetKind.google,
          ),
          CaldavTarget(:final url) => SyncTargetChoice(
            target: now,
            name: url,
            kind: SyncTargetKind.caldav,
            account: '',
          ),
          _ => throw StateError('only Google and CalDAV leave'),
        },
    ];
  }

  /// Whether "Nur lokal speichern" is among the choices.
  bool get offersLocal =>
      isNew || !(data?.currentTarget.leavesOwnCalendar ?? false);

  /// Whether the form asks where the appointment is written to: for a new
  /// one where the server offers targets; for one that exists also only
  /// where it may move, and as a whole.
  bool get showsTarget {
    if ((data?.targets ?? const []).isEmpty) return false;
    if (isNew) return true;
    return (data?.retargetable ?? false) &&
        (scope == EventScope.single || scope == EventScope.all);
  }

  // ------------------------------------------------------- what is shown

  /// Whether the person entered anything that closing the form would lose.
  bool get dirty =>
      draft != _opened || remindersTouched || attachment is! KeepAttachment;

  bool get _timeChanged {
    final was = before;
    return was == null || !draft.sameTimeAs(was);
  }

  /// One occurrence takes no repetition.
  bool get showsRepeat => scope != EventScope.thisOnly;

  /// A rule of the web app is shown and not changed; so is a weekday of the
  /// month where the server takes none.
  bool get foreignRepeat => switch (before?.repeat) {
    ForeignRepeat() => true,
    RuleRepeat(nth: _?) => !(data?.offersMonthWeekday ?? false),
    _ => false,
  };

  /// This and all following are a series; they cannot be told to take place
  /// once.
  bool get offersNoRepeat => scope != EventScope.following;

  /// The calendar is asked where the household has several, and belongs to
  /// an appointment or a series as a whole; not for one that lies in no own
  /// calendar.
  bool get showsCalendar =>
      (scope == EventScope.single || scope == EventScope.all) &&
      (data?.ownCalendar ?? true) &&
      (data?.calendars.length ?? 0) > 1;

  /// Where the series comes from when saving reaches every occurrence
  /// because the server lets none be changed alone; `null` otherwise.
  SeriesOrigin? get wholeSeries => switch (data?.row) {
    final row? when !isNew => wholeSeriesOnly(row),
    _ => null,
  };

  /// A series that follows a rule of the web app keeps its days; the app
  /// would not know which weekdays the rule names.
  bool get dayFixed => scope == EventScope.all && foreignRepeat;

  /// The times in the form are those of the device. Worth saying where the
  /// household's clock shows another time for the same moment.
  bool get otherZoneThanHousehold {
    if (draft.allDay || zoneNamed(zone) == null) return false;
    return householdWall(draft.start, zone: zone, device: device) !=
        draft.start;
  }

  Set<DraftProblem> get problems => problemsOf(draft);

  // ------------------------------------------------------------ reminders

  bool get remindersReadable => data?.reminders.readable ?? false;

  /// Whether the person may change the reminders right now.
  bool get remindersEditable => remindersReadable;

  bool get canAddReminder =>
      remindersEditable && reminders.length < maxEventReminders;

  /// The moment the lead times count from, for what the form shows now.
  DateTime get reminderAnchorNow => _anchorWith(data?.seriesStart);

  DateTime _anchorWith(String? seriesStart) {
    if (scope != EventScope.all) {
      return draftAnchor(draft, zone: zone, device: device);
    }
    final was = before;
    final start = seriesStart != null && was != null && !draft.sameTimeAs(was)
        ? shiftedSeries(
            seriesStart: seriesStart,
            before: was,
            after: draft,
            zone: zone,
            device: device,
          ).start
        : seriesStart;
    final anchor = start == null
        ? null
        : reminderAnchor(start: start, allDay: draft.allDay, zone: zone);
    return anchor ??
        data?.reminders.anchor ??
        draftAnchor(draft, zone: zone, device: device);
  }

  /// The latest moment a reminder may be set for; `null` where any will do.
  /// One occurrence and this and all following take lead times only.
  DateTime? get latestReminder =>
      scope == EventScope.thisOnly || scope == EventScope.following
      ? reminderAnchorNow
      : null;

  /// What keeps the reminders in the form from being saved.
  ReminderProblem? get reminderIssue => reminderIssueOf(reminders);

  /// The problem [choices] would have, to refuse a choice before it is
  /// taken into the form.
  ReminderProblem? reminderIssueOf(List<ReminderChoice> choices) =>
      reminderProblem(
        scope: scope,
        touched: true,
        choices: choices,
        anchor: reminderAnchorNow,
        seriesLeads: data?.reminders.seriesLeads ?? const [],
      );

  /// A series reminds before its first appointment only. True where the
  /// reminders in the form are those of a series, old or new.
  bool get remindsBeforeFirstOnly =>
      scope == EventScope.all ||
      scope == EventScope.following ||
      (scope == EventScope.single && draft.repeat is! NoRepeat);

  /// One occurrence without reminders of its own, in a series that has
  /// some: they do not remind before this occurrence.
  bool get seriesRemindersElsewhere =>
      scope == EventScope.thisOnly &&
      (data?.reminders.inherited ?? false) &&
      (data?.reminders.seriesLeads.isNotEmpty ?? false);

  void setReminders(List<ReminderChoice> choices) {
    reminders = choices;
    remindersTouched = true;
  }

  // ---------------------------------------------------------------- saving

  Future<SaveOutcome>? _saving;

  /// Sends what the form shows. A form with [problems] or a
  /// [reminderIssue] is not sent at all: the server would take an end
  /// before the start. A second call while one is on its way joins it, so
  /// two quick taps save once.
  Future<SaveOutcome> save({required ConfirmCutLoose confirm}) {
    final running = _saving;
    if (running != null) return running;
    if (pending == null &&
        (problems.isNotEmpty || (remindersTouched && reminderIssue != null))) {
      throw StateError('the form cannot be saved as it is');
    }
    return _saving = _save(confirm).whenComplete(() => _saving = null);
  }

  Future<SaveOutcome> _save(ConfirmCutLoose confirm) async {
    final waiting = pending;
    if (waiting != null) {
      final outcome = await writer.saveReminders(waiting);
      pending = outcome is SavedWithoutReminders ? outcome : null;
      return outcome;
    }

    final loaded = data;
    final row = loaded?.row;
    final target = row == null ? null : EventTarget.of(row);
    final timeChanged = _timeChanged;

    var seriesStart = loaded?.seriesStart;
    var stored = loaded?.reminders.stored;
    var choices = reminders;
    try {
      // Moving a whole series takes its own start, and so do its reminders.
      if (scope == EventScope.all &&
          seriesStart == null &&
          target != null &&
          (timeChanged ||
              remindersTouched ||
              movesSeriesStart(before, draft))) {
        seriesStart = await loader.readSeriesStart(target);
      }
      // Reminders the form could not read when it opened are read now, so
      // that they move with the appointment.
      if (stored == null &&
          row != null &&
          timeChanged &&
          (scope == EventScope.single || scope == EventScope.all)) {
        final read = await loader.readForSave(
          row,
          scope,
          seriesStart: seriesStart,
          zone: zone,
        );
        stored = read.stored;
        choices = reminderChoices(read.stored ?? const [], read.anchor);
      }
    } on ApiException catch (error) {
      return NotSaved(writeFailureOf(error), error);
    }

    final Map<String, dynamic> attached;
    try {
      final words = attachmentWords;
      attached = words == null
          ? const {}
          : await attachmentFields(
              attachment,
              title: draft.title.trim(),
              words: words,
            );
    } on FileSystemException {
      return const NotSaved(WriteFailure.attachmentUnreadable);
    }

    final outcome = await writer.save(
      EventSave(
        target: target,
        scope: scope,
        body: {
          ...eventBody(
            before: before,
            after: draft,
            scope: scope,
            zone: zone,
            device: device,
            seriesStart: seriesStart,
          ),
          ...attached,
        },
        reminders: eventReminderChange(
          scope: scope,
          stored: stored,
          choices: choices,
          touched: remindersTouched,
          anchor: _anchorWith(seriesStart),
        ),
        timeChanged: timeChanged && before != null,
      ),
      confirm: confirm,
    );
    if (outcome is SavedWithoutReminders) {
      // The appointment is with the server: from here on only the
      // reminders are missing.
      pending = outcome;
      before = draft;
      _opened = draft;
      attachment = const KeepAttachment();
    }
    return outcome;
  }
}
