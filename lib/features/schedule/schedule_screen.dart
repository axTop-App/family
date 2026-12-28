import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/api/api_client.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/areas/area_providers.dart';
import '../../core/areas/day_keys.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/calendar/holidays.dart';
import '../../core/icons/lucide.dart';
import '../../core/providers.dart';
import '../../core/reminders/area_reminder_providers.dart';
import '../../core/reminders/area_reminder_settings.dart';
import '../../core/reminders/reminders_controller.dart';
import '../../core/schedule/schedule_admin.dart';
import '../../core/schedule/schedule_days.dart';
import '../../core/schedule/schedule_held.dart';
import '../../core/schedule/schedule_writer.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../../core/look/clock.dart';
import '../../l10n/app_localizations.dart';
import '../admin/account_action.dart';
import '../../core/widgets/holiday_marks.dart';
import 'schedule_sheets.dart';

/// What a shift says about its times, as the schedule keeps them.
String? shiftDayTimes(AppLocalizations l, ShiftDay shift) => shiftTimesText(
  l,
  start: shift.start,
  end: shift.end,
  crossesMidnight: shift.crossesMidnight,
);

/// The next shift of the signed-in person, for the line under "More";
/// `null` where none is known.
final nextOwnShiftProvider = Provider<({ShiftDay shift, int days})?>((ref) {
  final userId = ref.watch(authProvider).value?.account.user.id;
  if (userId == null) return null;
  final held = ref.watch(scheduleHeldProvider) ?? ScheduleHeld.empty;
  final today = householdToday(ref.watch(householdZoneProvider).value);
  final next = nextOwnShift(held.coming(today), userId);
  return next == null ? null : (shift: next, days: next.daysFrom(today));
});

/// Writes exceptions and extra shifts of the signed-in person; `null`
/// while nobody is signed in.
final scheduleWriterProvider = Provider<ScheduleWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return ScheduleWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    clock: DateTime.now,
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    replan: () => ref.read(remindersControllerProvider).refreshNow(),
  );
});

/// The schedule of the coming months: the own days, and who of the
/// household has which shift. Who may write the area enters exceptions and
/// extra shifts for the own days.
class ScheduleScreen extends ConsumerWidget {
  const ScheduleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final zone = ref.watch(householdZoneProvider).value;
    final userId = ref.watch(authProvider).value?.account.user.id;
    // Only who may write the area may change days.
    final writes =
        ref.watch(authProvider).value?.canWrite(scheduleArea) ?? false;
    // The days of the others an admin changes, with the administration.
    final admin =
        writes &&
        (ref.watch(authProvider).value?.account.user.isAdmin ?? false);
    final held = ref.watch(scheduleHeldProvider) ?? ScheduleHeld.empty;
    return AreaScaffold(
      module: scheduleArea,
      title: l.moduleSchedule,
      menu: [
        (
          label: l.scheduleComparePeople,
          onTap: () => context.push('/more/schedule/compare'),
        ),
        (
          label: l.schedulePastTitle,
          onTap: () => context.push('/more/schedule/past'),
        ),
        (
          label: l.scheduleStatsTitle,
          onTap: () => context.push('/more/schedule/statistics'),
        ),
        (
          label: l.schedulePatternsTitle,
          onTap: () => context.push('/more/schedule/patterns'),
        ),
        (
          label: l.scheduleSetupTitle,
          onTap: () => context.push('/more/schedule/setup'),
        ),
      ],
      builder: (context) => ScheduleList(
        held: held,
        today: householdToday(zone),
        userId: userId ?? -1,
        // What an account sets for itself, it may set with read access.
        onLead: (current) => _chooseLead(context, ref, current),
        onDay: writes
            ? (day) => editShiftEntry(
                context,
                ref,
                day: day,
                extra: day.source == ShiftSource.extra,
              )
            : null,
        onAdd: writes ? () => addShiftEntry(context, ref) : null,
        onOther: admin
            ? (day) => editShiftEntry(
                context,
                ref,
                day: day,
                extra: day.source == ShiftSource.extra,
                person: held.members
                    .where((m) => m.id == day.userId)
                    .firstOrNull,
              )
            : null,
        onAddFor: admin
            ? () => addShiftEntryFor(context, ref, held, userId ?? -1)
            : null,
      ),
    );
  }
}

/// Asks what is to be entered and opens the sheet for it. [earliest] and
/// [start] are the earliest day to choose and the day the entry starts
/// with; today where nothing is named.
Future<void> addShiftEntry(
  BuildContext context,
  WidgetRef ref, {
  DateTime? earliest,
  DateTime? start,
  ScheduleMember? person,
}) async {
  final kind = await showModalBottomSheet<ShiftSource>(
    context: context,
    showDragHandle: true,
    builder: (context) => const ScheduleAddSheet(),
  );
  if (kind == null || !context.mounted) return;
  await editShiftEntry(
    context,
    ref,
    extra: kind == ShiftSource.extra,
    earliest: earliest,
    start: start,
    person: person,
  );
}

/// Asks for whom and what is to be entered, and opens the sheet for it:
/// for an admin, the days of another member.
Future<void> addShiftEntryFor(
  BuildContext context,
  WidgetRef ref,
  ScheduleHeld held,
  int me,
) async {
  final l = context.l10n;
  final others = [
    for (final member in held.members)
      if (member.id != me) member,
  ];
  final person = await showDialog<ScheduleMember>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(l.schedulePickPerson),
      children: [
        for (final member in others)
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(member),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(member.name),
            ),
          ),
      ],
    ),
  );
  if (person == null || !context.mounted) return;
  final kind = await showModalBottomSheet<ShiftSource>(
    context: context,
    showDragHandle: true,
    builder: (context) => const ScheduleAddSheet(),
  );
  if (kind == null || !context.mounted) return;
  await editShiftEntry(
    context,
    ref,
    extra: kind == ShiftSource.extra,
    person: person,
  );
}

/// Opens the sheet of an exception or, with [extra], of an extra shift:
/// for [day] where one was tapped, else for a new entry. The kinds of
/// shift in it follow what the device holds. With [person] the days are
/// theirs, written with the administration.
Future<void> editShiftEntry(
  BuildContext context,
  WidgetRef ref, {
  ShiftDay? day,
  required bool extra,
  DateTime? earliest,
  DateTime? start,
  ScheduleMember? person,
}) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final today = householdToday(ref.read(householdZoneProvider).value);
  final until = await showModalBottomSheet<DateTime>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => Consumer(
      builder: (context, ref, _) {
        final writer = ref.watch(scheduleWriterProvider);
        final held = ref.watch(scheduleHeldProvider) ?? ScheduleHeld.empty;
        final types = held.types;
        // Nobody is signed in any more: the sheet is about to go.
        Future<ScheduleFailure?> send(
          Future<ScheduleFailure?> Function(ScheduleWriter writer) change,
        ) async => writer == null ? ScheduleFailure.signedOut : change(writer);
        final extraId = day?.extraId;
        // The days filed with it in a row, to change in one go.
        final run = day == null || extraId == null
            ? const <ShiftDay>[]
            : extraRunOf(held.days, day);
        final whom = person;
        if (whom != null) {
          return _sheetFor(
            ref,
            l,
            whom,
            today: today,
            types: types,
            day: day,
            extra: extra,
            writer: writer,
            earliest: earliest,
            start: start,
            run: run,
          );
        }
        if (extra) {
          return ExtraShiftSheet(
            today: today,
            types: types,
            extra: day,
            earliest: earliest,
            start: start,
            save: (draft, key) => send(
              (writer) => extraId == null
                  ? writer.addExtra(draft, key)
                  : writer.changeExtra(extraId, draft),
            ),
            run: run,
            saveRun: (drafts) => send((writer) async {
              for (final (id, draft) in drafts) {
                final failure = await writer.changeExtra(id, draft);
                if (failure != null) return failure;
              }
              return null;
            }),
            onDelete: extraId == null
                ? null
                : () => send((writer) => writer.deleteExtra(extraId)),
          );
        }
        return ShiftOverrideSheet(
          today: today,
          types: types,
          day: day,
          earliest: earliest,
          start: start,
          save: (draft, key) =>
              send((writer) => writer.setOverride(draft, key)),
          clear: day?.source == ShiftSource.override
              ? (from, to) => send((writer) => writer.clearOverride(from, to))
              : null,
        );
      },
    ),
  );
  // What ends behind the days the app holds is saved and not to be seen.
  final last = parseDayKey(scheduleWindow(DateTime.now()).to);
  if (until == null || last == null || !until.isAfter(last)) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(content: Text(l.scheduleBeyond(scheduleDayText(l, last)))),
    );
}

/// The sheet for a day of [person], written with the administration. The
/// device reads the schedule again afterwards.
/// Sends [change] of the days or patterns of somebody else with the
/// administration, asking for its password where it is locked, and reads
/// the schedule again. What the administration says comes back as a
/// sentence, what the schedule refuses as its failure.
Future<ScheduleRefusal?> writeForOther(
  WidgetRef ref,
  AppLocalizations l,
  Future<ScheduleFailure?> Function(ApiClient api) change,
) async {
  final ScheduleFailure? failure;
  try {
    failure = await withAdministration(
      ref,
      l,
      () => ref.read(ownAccountProvider).administered(change),
    );
  } on AccountException catch (e) {
    return adminErrorText(
      l,
      e,
      ref.read(adminUnlockProvider).stage,
      signedOut: l.scheduleAdminNeedsAdmin,
    );
  }
  // What the server did, the device reads; not where nothing was sent.
  if (failure != ScheduleFailure.offline) {
    await ref.read(scheduleWriterProvider)?.reread();
  }
  return failure;
}

Widget _sheetFor(
  WidgetRef ref,
  AppLocalizations l,
  ScheduleMember person, {
  required DateTime today,
  required List<ShiftType> types,
  required ShiftDay? day,
  required bool extra,
  required ScheduleWriter? writer,
  DateTime? earliest,
  DateTime? start,
  List<ShiftDay> run = const [],
}) {
  Future<ScheduleRefusal?> send(
    Future<ScheduleFailure?> Function(ApiClient api) change,
  ) => writeForOther(ref, l, change);

  final id = person.id;
  final extraId = day?.extraId;
  if (extra) {
    return ExtraShiftSheet(
      today: today,
      types: types,
      extra: day,
      earliest: earliest,
      start: start,
      person: person.name,
      save: (draft, key) => send(
        (api) => extraId == null
            ? addExtraFor(api, id, draft, key)
            : changeExtraOf(api, extraId, draft),
      ),
      run: run,
      saveRun: (drafts) => send((api) async {
        for (final (id, draft) in drafts) {
          final failure = await changeExtraOf(api, id, draft);
          if (failure != null) return failure;
        }
        return null;
      }),
      onDelete: extraId == null
          ? null
          : () => send((api) => deleteExtraOf(api, extraId)),
    );
  }
  return ShiftOverrideSheet(
    today: today,
    types: types,
    day: day,
    earliest: earliest,
    start: start,
    person: person.name,
    save: (draft, key) => send((api) => setOverrideFor(api, id, draft, key)),
    clear: day?.source == ShiftSource.override
        ? (from, to) => send((api) => clearOverrideFor(api, id, from, to))
        : null,
  );
}

/// Lets the person choose how long before a shift they are reminded, and
/// saves the choice.
Future<void> _chooseLead(
  BuildContext context,
  WidgetRef ref,
  ShiftLead current,
) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final chosen = await showModalBottomSheet<ShiftLead>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => ShiftLeadSheet(current: current),
  );
  if (chosen == null || chosen.minutes == current.minutes) return;
  final writer = ref.read(reminderSettingsWriterProvider);
  if (writer == null) return;
  final failure = await writer.setShiftLead(chosen.minutes);
  // The sign-in screen says itself why it shows.
  if (failure == null || failure == SettingFailure.signedOut) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(l.settingFailure(failure.name))));
}

/// The lead times to choose from, the one that holds marked. A value set
/// elsewhere that is none of the app's own stands among them.
class ShiftLeadSheet extends StatelessWidget {
  const ShiftLeadSheet({super.key, required this.current});

  final ShiftLead current;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final held = current.minutes;
    final choices = <int?>[
      null,
      ...{...shiftLeadChoices, ?held}.toList()..sort(),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                l.shiftLeadTitle,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            for (final minutes in choices)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(shiftLeadText(l, minutes)),
                trailing: minutes == held ? const Icon(Icons.check) : null,
                selected: minutes == held,
                onTap: () => Navigator.of(context).pop(ShiftLead(minutes)),
              ),
          ],
        ),
      ),
    );
  }
}

/// The content of the page: what is coming of [rows], seen from [today],
/// for the person [userId] or for everybody.
class ScheduleList extends StatefulWidget {
  const ScheduleList({
    super.key,
    required this.held,
    required this.today,
    required this.userId,
    this.onLead,
    this.onDay,
    this.onAdd,
    this.onOther,
    this.onAddFor,
  });

  /// What the device holds of the plan.
  final ScheduleHeld held;
  final DateTime today;
  final int userId;

  /// Somebody tapped the lead time of the reminders; `null` where the
  /// row only shows it.
  final void Function(ShiftLead current)? onLead;

  /// Somebody tapped a day or an extra shift of their own; `null` where
  /// the account may not write the schedule.
  final void Function(ShiftDay day)? onDay;

  /// Somebody wants to enter an exception or an extra shift; `null` where
  /// the account may not write the schedule.
  final VoidCallback? onAdd;

  /// An admin tapped a shift of somebody else; `null` for everybody else.
  final void Function(ShiftDay day)? onOther;

  /// An admin wants to enter something for somebody else.
  final VoidCallback? onAddFor;

  @override
  State<ScheduleList> createState() => _ScheduleListState();
}

class _ScheduleListState extends State<ScheduleList> {
  bool _everyone = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final coming = widget.held.coming(widget.today);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: false, label: Text(l.scheduleMine)),
              ButtonSegment(value: true, label: Text(l.scheduleAll)),
            ],
            selected: {_everyone},
            onSelectionChanged: (chosen) =>
                setState(() => _everyone = chosen.first),
          ),
        ),
        // How long before a shift the person is reminded, once it is read.
        if (!_everyone)
          if (widget.held.lead case final lead?)
            ListTile(
              leading: Icon(
                lead.minutes == null
                    ? Icons.notifications_off_outlined
                    : Icons.notifications_active_outlined,
              ),
              title: Text(l.shiftLeadTitle),
              subtitle: Text(shiftLeadText(l, lead.minutes)),
              trailing: widget.onLead == null
                  ? null
                  : const Icon(Icons.chevron_right),
              onTap: widget.onLead == null ? null : () => widget.onLead!(lead),
            ),
        if (!_everyone && widget.onAdd != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: widget.onAdd,
                icon: const Icon(Icons.add),
                label: Text(l.scheduleAdd),
              ),
            ),
          ),
        if (_everyone && widget.onAddFor != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: widget.onAddFor,
                icon: const Icon(Icons.person_add_alt_outlined),
                label: Text(l.scheduleAddFor),
              ),
            ),
          ),
        if (_everyone) ..._household(context, coming) else ..._own(coming),
      ],
    );
  }

  /// The own days, week by week, each with the holidays that fall on it.
  List<Widget> _own(List<ShiftDay> coming) {
    final l = context.l10n;
    final own = ownShiftDays(coming, widget.userId);
    if (own.isEmpty) return [_Empty(writes: widget.onDay != null)];
    final holidays = widget.held.holidays;
    final short = DateFormat.MMMd(l.localeName);
    final children = <Widget>[];
    final formats = FormatsScope.of(context);
    DateTime? shown;
    DateTime? marked;
    for (final entry in own) {
      // Weeks begin with the household's first day.
      final first = formats.weekOf(entry.day);
      if (first != shown) {
        shown = first;
        final last = DateTime(first.year, first.month, first.day + 6);
        children.add(
          SectionHeader('${short.format(first)} – ${short.format(last)}'),
        );
      }
      children.add(
        ShiftLine(
          entry: entry,
          title: shiftDayTitle(l, entry.day, widget.today),
          detail: [
            shiftDayName(entry) ?? l.scheduleFree,
            ?shiftDayTimes(l, entry),
          ].join(' · '),
          // Once a day: an extra shift stands under what the day has.
          holidays: entry.day == marked
              ? const []
              : holidaysOn(holidays, entry.day),
          onTap: _tapOf(entry),
        ),
      );
      marked = entry.day;
    }
    return children;
  }

  /// Who works when, day by day, the holidays of a day under its heading.
  List<Widget> _household(BuildContext context, List<ShiftDay> coming) {
    final l = context.l10n;
    final members = widget.held.members;
    final names = {for (final m in members) m.id: m.name};
    final shifts = householdShifts(coming, members);
    if (shifts.isEmpty) return [_Empty(writes: widget.onDay != null)];
    final holidays = widget.held.holidays;
    final children = <Widget>[];
    DateTime? shown;
    for (final entry in shifts) {
      if (entry.day != shown) {
        shown = entry.day;
        children.add(SectionHeader(shiftDayTitle(l, entry.day, widget.today)));
        final onDay = holidaysOn(holidays, entry.day);
        if (onDay.isNotEmpty) {
          children.add(
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 16, 4),
              child: HolidayMarks(onDay),
            ),
          );
        }
      }
      children.add(
        ShiftLine(
          entry: entry,
          title: names[entry.userId] ?? '',
          detail: [shiftDayName(entry)!, ?shiftDayTimes(l, entry)].join(' · '),
          // The days of the others only an admin changes.
          onTap: entry.userId == widget.userId
              ? _tapOf(entry)
              : _otherOf(entry),
        ),
      );
    }
    return children;
  }

  VoidCallback? _otherOf(ShiftDay entry) {
    final onOther = widget.onOther;
    return onOther == null ? null : () => onOther(entry);
  }

  VoidCallback? _tapOf(ShiftDay entry) {
    final onDay = widget.onDay;
    return onDay == null ? null : () => onDay(entry);
  }
}

/// "Heute · Do., 10. Dez.": a day in a list of shifts, with what it is
/// called where it is close to [today].
String shiftDayTitle(AppLocalizations l, DateTime day, DateTime today) {
  final text = DateFormat.MMMEd(l.localeName).format(day);
  return switch (daysBetween(today, day)) {
    -1 => '${l.yesterday} · $text',
    0 => '${l.today} · $text',
    1 => '${l.tomorrow} · $text',
    _ => text,
  };
}

/// One shift or day off in a list: the kind in its colour, [title] and
/// under it [detail], the note, what the extra fields hold and the
/// [holidays] of the day.
/// The kind of shift of [entry] as the row names it: with its short code in
/// front where its icon takes the circle; `null` on a day off.
String? shiftDayName(ShiftDay entry) {
  final name = entry.name;
  if (name == null) return null;
  return lucideKnows(entry.icon) ? shiftKindLabel(name, entry.shortCode) : name;
}

class ShiftLine extends StatelessWidget {
  const ShiftLine({
    super.key,
    required this.entry,
    required this.title,
    required this.detail,
    this.holidays = const [],
    this.onTap,
  });

  final ShiftDay entry;
  final String title;
  final String detail;

  /// What falls on the day of the entry; nothing where the row is not to
  /// name it.
  final List<Holiday> holidays;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final color = entry.isFree
        ? muted
        : parseHexColor(entry.color ?? '', fallback: theme.colorScheme.primary);
    final code = entry.shortCode;
    // Under the shift: its note, then what its fields hold.
    final lines = [
      detail,
      ?entry.note,
      for (final value in entry.values) '${value.name}: ${value.value}',
    ];
    final mark = switch (entry.source) {
      ShiftSource.pattern => null,
      ShiftSource.override => l.scheduleOverride,
      ShiftSource.extra => l.scheduleExtra,
    };
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        // The icon of the kind where the app knows it, else its short code;
        // with its colour they tell the kinds apart.
        child: entry.isFree
            ? Icon(Icons.weekend_outlined, color: color)
            : lucideKnows(entry.icon)
            ? LucideIcon(entry.icon!, color: color, size: 22)
            : code != null && code.characters.length <= 3
            ? Text(
                code,
                style: theme.textTheme.labelLarge?.copyWith(color: color),
              )
            : Icon(Icons.work_history_outlined, color: color),
      ),
      title: Text(title, style: entry.isFree ? TextStyle(color: muted) : null),
      subtitle: holidays.isEmpty
          ? Text(lines.join('\n'))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(lines.join('\n')),
                const SizedBox(height: 4),
                HolidayMarks(holidays),
              ],
            ),
      isThreeLine: lines.length > 1 || holidays.isNotEmpty,
      onTap: onTap,
      trailing: mark == null
          ? null
          : Text(
              mark,
              style: theme.textTheme.labelMedium?.copyWith(color: muted),
            ),
    );
  }
}

/// Nothing is planned: says so and, to who [writes] the schedule, where a
/// pattern is made.
class _Empty extends StatelessWidget {
  const _Empty({required this.writes});

  final bool writes;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 32),
      child: EmptyState(
        icon: Icons.work_history_outlined,
        title: l.scheduleEmptyTitle,
        description: writes ? l.scheduleEmptyBody : null,
      ),
    );
  }
}
