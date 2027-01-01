import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/server_since.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/birthdays/birthdays.dart' show YearlyDayKind;
import '../../core/birthdays/birthdays_held.dart';
import '../../core/calendar/calendar_reader.dart';
import '../../core/calendar/event_icons.dart';
import '../../core/calendar/event_rights.dart';
import '../../core/calendar/event_scope.dart';
import '../../core/calendar/event_time.dart';
import '../../core/calendar/event_writer.dart';
import '../../core/calendar/repeat.dart';
import '../../core/calendar/write_failure.dart';
import '../../core/comments/comments.dart';
import '../../core/db/database.dart';
import '../../core/documents/documents.dart';
import '../../core/documents/documents_held.dart';
import '../../core/housekeeping/housekeeping.dart' show housekeepingArea;
import '../../core/icons/lucide.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/no_access.dart';
import '../birthdays/birthdays_screen.dart' show yearlyDayIcon;
import '../comments/comments_section.dart';
import '../tasks/tasks_screen.dart' show MemberAvatar;
import '../../core/places/place.dart';
import '../places/copy_address.dart';
import 'calendar_links.dart';
import 'calendar_providers.dart';
import 'event_look.dart';
import 'event_repeat_sheet.dart';
import 'event_scope_sheet.dart';
import 'event_tile.dart';

/// The housekeeping visit behind an appointment, or `null`: only the
/// server's answer for the one appointment names it
/// (`housekeeping_visit_id`), so it is asked while the page is open and
/// nothing is said where that fails.
final eventVisitProvider = FutureProvider.autoDispose.family<int?, int>((
  ref,
  eventId,
) async {
  final api = ref.watch(apiClientProvider);
  final session = ref.watch(authProvider).value;
  if (api == null ||
      eventId <= 0 ||
      !(session?.canRead(housekeepingArea) ?? false)) {
    return null;
  }
  try {
    final answer = await api.get('/calendar/$eventId');
    final data = answer is Map ? answer['data'] : null;
    final visit = data is Map ? data['housekeeping_visit_id'] : null;
    return visit is int ? visit : null;
  } on Object {
    return null;
  }
});

/// One appointment with everything the app knows of it. Where the account
/// may, it can be changed and deleted from here; for everything the app does
/// not offer the page leads to the web app.
class EventScreen extends ConsumerStatefulWidget {
  const EventScreen({
    super.key,
    required this.eventId,
    required this.occurrence,
    this.opened,
  });

  final int eventId;

  /// `recurrence_id` of the occurrence; empty for a single appointment.
  final String occurrence;

  /// The appointment as it was when somebody tapped it. Only an
  /// appointment of a month the device does not keep is shown from this;
  /// every other one comes from the device and follows each sync.
  final CalendarEventRow? opened;

  @override
  ConsumerState<EventScreen> createState() => _EventScreenState();
}

class _EventScreenState extends ConsumerState<EventScreen> {
  var _deleting = false;

  /// How far a change is to reach. A single appointment is not asked.
  Future<EventScope?> _scopeFor(
    CalendarEventRow row, {
    required bool deleting,
  }) async {
    if (!isOccurrence(row)) return EventScope.single;
    // Of such a series no occurrence can be changed alone.
    if (wholeSeriesOnly(row) != null) return EventScope.all;
    return askEventScope(context, deleting: deleting);
  }

  Future<CalendarEventRow?> _held(int id, String occurrence) {
    final db = ref.read(databaseProvider);
    return (db.select(
          db.calendarEvents,
        )..where((e) => e.eventId.equals(id) & e.occurrence.equals(occurrence)))
        .getSingleOrNull();
  }

  Future<void> _edit(CalendarEventRow row) async {
    final scope = await _scopeFor(row, deleting: false);
    if (scope == null || !mounted) return;
    final saved = await context.push<EventTarget>(
      editEventRoute(row, scope),
      extra: row,
    );
    if (saved == null || !mounted) return;

    // A changed occurrence and a series that was split or moved go by
    // another name afterwards. The page follows the appointment where it
    // can and steps back to the calendar where it cannot.
    if (await _held(widget.eventId, widget.occurrence) != null) return;
    final next = scope == EventScope.thisOnly || scope == EventScope.following
        ? await _held(saved.eventId, saved.occurrence)
        : null;
    if (!mounted) return;
    if (next != null) {
      context.pushReplacement(eventRoute(next), extra: next);
    } else {
      context.pop();
    }
  }

  /// Opens the form for a copy. Nothing is filed before it is saved; then
  /// the page goes on with the copy where the device holds it.
  Future<void> _duplicate(CalendarEventRow row) async {
    final saved = await context.push<EventTarget>(
      copyEventRoute(row),
      extra: row,
    );
    if (saved == null || !mounted) return;
    final copy = await _held(saved.eventId, saved.occurrence);
    if (!mounted || copy == null) return;
    context.pushReplacement(eventRoute(copy), extra: copy);
  }

  Future<void> _delete(CalendarEventRow row, String title) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final writer = ref.read(eventWriterProvider);
    if (writer == null) return;
    final scope = await _scopeFor(row, deleting: true);
    if (scope == null || !mounted) return;
    // A series that goes as a whole says so, and where it comes from, as
    // the web app's questions do.
    final agreed = await switch (wholeSeriesOnly(row)) {
      null => confirmAction(
        context,
        title: l.eventDeleteConfirm(title),
        detail: l.eventDeleteConfirmDetail(scope.name),
        confirm: l.delete,
        destructive: true,
      ),
      SeriesOrigin.own => confirmAction(
        context,
        title: l.eventWholeSeriesDeleteTitle,
        detail: l.eventWholeSeriesDeleteDetail(title),
        confirm: l.eventWholeSeriesDeleteConfirm,
        destructive: true,
      ),
      SeriesOrigin.connected => confirmAction(
        context,
        title: l.eventConnectedSeriesDeleteTitle,
        detail: l.eventConnectedSeriesDeleteDetail(title),
        confirm: l.eventConnectedSeriesDeleteConfirm,
        destructive: true,
      ),
      SeriesOrigin.subscribed => confirmAction(
        context,
        title: l.eventSubscribedSeriesDeleteTitle,
        detail: l.eventSubscribedSeriesDeleteDetail(title),
        confirm: l.eventSubscribedSeriesDeleteConfirm,
        destructive: true,
      ),
    };
    if (!agreed || !mounted) return;

    setState(() => _deleting = true);
    var outcome = await writer.delete(EventTarget.of(row), scope);
    if (outcome case NotDeleted(failure: WriteFailure.foreignOccurrence)) {
      // It cannot go alone: offered is the series, where the account may
      // delete that.
      final series = await writer.foreignSeriesOf(EventTarget.of(row));
      if (!mounted) return;
      if (series != null) {
        final whole = await confirmAction(
          context,
          title: l.eventConnectedSeriesDeleteTitle,
          detail: l.eventConnectedSeriesDeleteDetail(series.title),
          confirm: l.eventConnectedSeriesDeleteConfirm,
          destructive: true,
        );
        if (!mounted) return;
        if (!whole) {
          setState(() => _deleting = false);
          return;
        }
        outcome = await writer.deleteForeignSeries(series, EventTarget.of(row));
      }
    }
    if (!mounted) return;
    setState(() => _deleting = false);
    switch (outcome) {
      case EventDeleted(:final calendarFresh):
        messenger
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text(
                calendarFresh ? l.eventDeleted : l.eventSavedCalendarLater,
              ),
            ),
          );
        navigator.pop();
      case NotDeleted(:final failure):
        if (failure == WriteFailure.signedOut) return;
        messenger
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(content: Text(l.eventDeleteFailure(failure.name))),
          );
    }
  }

  Future<void> _reset(CalendarEventRow row) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final writer = ref.read(eventWriterProvider);
    if (writer == null) return;
    setState(() => _deleting = true);
    final outcome = await writer.reset(EventTarget.of(row));
    if (!mounted) return;
    setState(() => _deleting = false);
    final String message;
    switch (outcome) {
      case EventReset(:final restored, :final calendarFresh):
        message = !restored
            ? l.eventResetPending
            : calendarFresh
            ? l.eventResetDone
            : l.eventSavedCalendarLater;
      case NotReset(:final failure):
        if (failure == WriteFailure.signedOut) return;
        message = failure == WriteFailure.offline
            ? l.eventResetOffline
            : l.eventWriteFailure(failure.name);
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final canRead = session?.canRead('calendar') ?? false;
    final held = ref.watch(
      heldEventProvider((id: widget.eventId, occurrence: widget.occurrence)),
    );
    final window = ref.watch(calendarWindowProvider);
    final zone = ref.watch(householdZoneProvider).value;

    final tapped = widget.opened;
    final row =
        held.value ??
        (tapped != null && (held.isLoading || !touchesWindow(tapped, window))
            ? tapped
            : null);
    final span = row == null
        ? null
        : eventSpan(
            start: row.startsAt,
            end: row.endsAt,
            allDay: row.allDay,
            zone: zone,
          );
    final lock = row == null ? null : eventLock(row, session);
    final changeable = canRead && row != null && span != null && lock == null;

    final Widget body;
    if (!canRead) {
      body = const NoAccessState(module: 'calendar');
    } else if (row == null || span == null) {
      body = held.isLoading
          ? const Center(child: CircularProgressIndicator())
          // It was on the device and the server lists it no more.
          : EmptyState(
              icon: Icons.event_busy_outlined,
              title: l.eventGoneTitle,
              description: l.eventGoneBody,
            );
    } else {
      // Pulling down asks the server whether the appointment still stands.
      body = RefreshIndicator(
        onRefresh: () => ref.read(syncProvider.notifier).syncNow(),
        child: _EventDetails(
          event: PlacedEvent(row, span),
          server: session?.server,
          lock: lock,
          visit: ref.watch(eventVisitProvider(row.eventId)).value != null,
          comments:
              row.eventId > 0 &&
                  (ref.watch(serverSinceProvider((2, 104))).value ?? false)
              ? CommentsSection(
                  key: ValueKey('event comments ${row.eventId}'),
                  place: CommentPlace.event,
                  recordId: row.eventId,
                  canWrite: session?.canWrite('calendar') ?? false,
                  me: session?.account.user.id,
                )
              : null,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l.eventScreenTitle),
        actions: [
          if (changeable) ...[
            IconButton(
              tooltip: l.eventEditAction,
              icon: const Icon(Icons.edit_outlined),
              onPressed: _deleting ? null : () => _edit(row),
            ),
            IconButton(
              tooltip: l.delete,
              icon: const Icon(Icons.delete_outline),
              onPressed: _deleting
                  ? null
                  : () => _delete(row, eventTitle(l, row, span.firstDay)),
            ),
          ],
          // Rare steps, as in the web app: in the menu, not beside editing
          // and deleting. A copy is a new appointment, so it takes the
          // right to write the calendar and none to the original.
          if (canRead &&
              row != null &&
              span != null &&
              (session?.canWrite('calendar') ?? false))
            PopupMenuButton<void>(
              tooltip: l.eventMoreActions,
              enabled: !_deleting,
              itemBuilder: (context) => [
                PopupMenuItem(
                  onTap: () => _duplicate(row),
                  child: Text(l.eventDuplicate),
                ),
                if (changeable && canResetEvent(row, session))
                  PopupMenuItem(
                    onTap: () => _reset(row),
                    child: Text(l.eventResetAction),
                  ),
              ],
            ),
        ],
        bottom: _deleting
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: body,
    );
  }
}

class _EventDetails extends StatelessWidget {
  const _EventDetails({
    required this.event,
    required this.server,
    required this.lock,
    this.visit = false,
    this.comments,
  });

  /// The thread of the appointment, where the server keeps one.
  final Widget? comments;

  /// Whether a housekeeping visit stands behind the appointment.
  final bool visit;

  final PlacedEvent event;
  final Uri? server;

  /// Why the app does not offer to change the appointment; `null` when it
  /// does.
  final EventLock? lock;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final row = event.event;
    final cancelled = isCancelled(row);
    final people = assigneesOf(row);
    final place = placeText(row.location);
    final map = placeUri(row.location);
    final description = row.description?.trim();
    final calendar = row.sourceName ?? row.localCalendarName;
    final attachment = row.attachmentName;
    final glyph = ownEventIcon(row.icon);
    final server = this.server;
    final lock = this.lock;
    final wholeSeries = wholeSeriesOnly(row);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // As the web app, which opens the visit instead of the appointment.
        if (visit)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              key: const ValueKey('event visit'),
              leading: const Icon(Icons.cleaning_services_outlined),
              title: Text(l.eventVisitTitle),
              subtitle: Text(l.eventVisitHint),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/more/housekeeping'),
            ),
          ),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 5,
                decoration: BoxDecoration(
                  color: eventTone(context, row),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 12),
              if (glyph != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 4, end: 10),
                  child: LucideIcon(
                    glyph,
                    size: 28,
                    color: eventTone(context, row),
                    extra: true,
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(
                      eventTitle(l, row, event.span.firstDay),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        decoration: cancelled
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    if (cancelled)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          l.eventCancelled,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: scheme.error,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Line(
          icon: Icons.schedule,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final line in eventWhen(l, event.span))
                Text(line, style: theme.textTheme.bodyLarge),
            ],
          ),
        ),
        if (row.recurrenceRule != null)
          _Line(
            icon: Icons.repeat,
            text: describeEventRepeat(l, repeatOf(row.recurrenceRule)),
          ),
        if (place.isNotEmpty)
          _Line(
            icon: Icons.place_outlined,
            text: place,
            trailing: map == null
                ? null
                : Icon(
                    Icons.open_in_new,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
            tooltip: l.eventLocationOpen,
            onTap: map == null
                ? null
                : () async {
                    final messenger = ScaffoldMessenger.of(context);
                    if (await openPlace(map)) return;
                    messenger
                      ..clearSnackBars()
                      ..showSnackBar(SnackBar(content: Text(l.eventNoMapsApp)));
                  },
            action: IconButton(
              key: const ValueKey('copy place'),
              icon: const Icon(Icons.copy_outlined, size: 20),
              tooltip: l.copyAddress,
              onPressed: () => copyAddress(context, placeToCopy(row.location!)),
            ),
          ),
        if (description != null && description.isNotEmpty)
          _Line(
            icon: Icons.notes,
            child: SelectableText(
              description,
              style: theme.textTheme.bodyLarge,
            ),
          ),
        if (people.isNotEmpty)
          _Line(
            icon: Icons.group_outlined,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final person in people)
                  Chip(
                    avatar: MemberAvatar(
                      radius: 12,
                      member: MemberRow(
                        id: person.id,
                        displayName: person.name,
                        avatarColor: person.color ?? '',
                      ),
                    ),
                    label: Text(person.name),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
        if (calendar != null && calendar.isNotEmpty)
          _Line(icon: Icons.calendar_month_outlined, text: calendar),
        if (row.visibility == 'private')
          _Line(icon: Icons.lock_outline, text: l.eventPrivate)
        else if (row.visibility == 'assignees')
          _Line(icon: Icons.visibility_outlined, text: l.eventAssigneesOnly),
        if (row.countdown)
          _Line(icon: Icons.hourglass_empty, text: l.eventCountdownDetail),
        if (row.isMarker)
          _Line(icon: Icons.horizontal_rule, text: l.eventMarkerDetail),
        if (attachment != null && attachment.isNotEmpty)
          _AttachmentLine(name: attachment, document: row.attachmentDocumentId),
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 12),
        if (lock != null) ...[
          Text(
            l.eventLock(lock.name),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (icsSourceHint(l, row) case final hint?) ...[
          Text(
            hint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (lock == EventLock.birthday) _BirthdayLink(eventId: row.eventId),
        if (lock == null && wholeSeries != null) ...[
          Text(
            l.eventWholeSeriesOnly,
            key: const ValueKey('event whole series'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
        ],
        // An own series the web app may still take apart; one of a
        // connected calendar it changes as a whole as well.
        if (server != null && lock == null && wholeSeries == SeriesOrigin.own)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => launchUrl(
                webCalendarEvent(server, event),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(l.eventEditInWeb),
            ),
          ),
        ?comments,
      ],
    );
  }
}

/// The way from the appointment of a birthday or a name day to the
/// birthday, where the device holds it.
class _BirthdayLink extends ConsumerWidget {
  const _BirthdayLink({required this.eventId});

  final int eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final birthday = ref.watch(birthdaysHeldProvider)?.ofEvent(eventId);
    if (birthday == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonalIcon(
          onPressed: () => context.push('/more/birthdays/${birthday.id}'),
          icon: Icon(yearlyDayIcon(birthday.kind), size: 18),
          label: Text(
            birthday.kind == YearlyDayKind.birthday
                ? context.l10n.birthdayOpen
                : context.l10n.yearlyDayOpen,
          ),
        ),
      ),
    );
  }
}

/// One fact of an appointment: a sign and what it stands for.
/// The attachment, which opens in the documents area where the device holds
/// its document; otherwise it opens in the web app.
class _AttachmentLine extends ConsumerWidget {
  const _AttachmentLine({required this.name, required this.document});

  final String name;
  final int? document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final session = ref.watch(authProvider).value;
    final document = this.document;
    final reads =
        document != null &&
        session != null &&
        session.canRead(documentsArea) &&
        !session.switchedOff(documentsArea);
    final documents = reads ? ref.watch(documentsHeldProvider) : null;
    final held = document != null && documents?.document(document) != null;
    return _Line(
      icon: Icons.attach_file,
      trailing: held ? const Icon(Icons.chevron_right) : null,
      onTap: held ? () => context.push('/more/documents/$document') : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${l.eventAttachment}: $name', style: theme.textTheme.bodyLarge),
          Text(
            held ? l.eventAttachmentOpen : l.eventAttachmentHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    this.text,
    this.child,
    this.trailing,
    this.tooltip,
    this.onTap,
    this.action,
  });

  final IconData icon;
  final String? text;
  final Widget? child;
  final Widget? trailing;
  final String? tooltip;
  final VoidCallback? onTap;

  /// A button of its own beside the line.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    final line = _line(context);
    return action == null
        ? line
        : Row(
            children: [
              Expanded(child: line),
              action,
            ],
          );
  }

  Widget _line(BuildContext context) {
    final theme = Theme.of(context);
    final line = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              icon,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: child ?? Text(text ?? '', style: theme.textTheme.bodyLarge),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
    if (onTap == null) return line;
    return Tooltip(
      message: tooltip ?? '',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: line,
      ),
    );
  }
}
