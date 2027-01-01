import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/admin/admin_unlock.dart';
import '../../core/account/own_account.dart' show ownColors;
import '../../core/api/api_exception.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/calendar/own_calendars.dart';
import '../../core/db/database.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/name_sheet.dart';
import '../../l10n/app_localizations.dart';
import 'calendar_exports_screen.dart';
import '../tasks/tasks_screen.dart' show MemberAvatar, membersProvider;
import 'calendar_providers.dart';

/// What the page says when a change of the calendars did not go through.
String ownCalendarFailureText(AppLocalizations l, OwnCalendarFailure failure) =>
    switch (failure) {
      OwnCalendarFailure.offline => l.ownCalendarsOffline,
      OwnCalendarFailure.nameInvalid => l.ownCalendarNameInvalid(
        ownCalendarNameMax,
      ),
      OwnCalendarFailure.gone => l.ownCalendarGone,
      OwnCalendarFailure.orderChanged => l.ownCalendarOrderChanged,
      OwnCalendarFailure.feedAdminOnly => l.ownCalendarFeedAdminOnly,
      OwnCalendarFailure.notAllowed => l.ownCalendarNotAllowed,
      OwnCalendarFailure.failed => l.ownCalendarFailed,
    };

/// The household's own calendars, as the web app manages them: to file,
/// rename, colour, order and delete with the right to write the calendar.
/// Only with a connection.
class OwnCalendarsScreen extends ConsumerStatefulWidget {
  const OwnCalendarsScreen({super.key});

  @override
  ConsumerState<OwnCalendarsScreen> createState() => _OwnCalendarsScreenState();
}

class _OwnCalendarsScreenState extends ConsumerState<OwnCalendarsScreen> {
  /// The order the person just dragged, shown until the server answered.
  List<int>? _moved;

  void _reload() => ref.invalidate(ownCalendarsProvider);

  void _say(OwnCalendarFailure failure) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(ownCalendarFailureText(context.l10n, failure))),
      );
  }

  NameSheetRefusal? _refusal(OwnCalendarFailure? failure) {
    if (failure == null) return null;
    if (failure == OwnCalendarFailure.gone) _reload();
    return (
      text: ownCalendarFailureText(context.l10n, failure),
      taken: failure == OwnCalendarFailure.nameInvalid,
    );
  }

  Future<void> _open([OwnCalendar? calendar]) async {
    final l = context.l10n;
    var color = calendar?.color ?? ownCalendarColorDefault;
    // Where the calendar has appointments and the server lets choose, the
    // person says what becomes of them.
    final others = <OwnCalendar>[
      for (final other
          in ref.read(ownCalendarsProvider).value ?? const <OwnCalendar>[])
        if (other.id != calendar?.id) other,
    ];
    final choice =
        calendar != null &&
        !calendar.isDefault &&
        calendar.eventCount > 0 &&
        others.isNotEmpty &&
        await (ref.read(ownCalendarWriterProvider)?.offersDeleteChoice() ??
            Future.value(false));
    if (!mounted) return;
    CalendarEventsChoice? events;
    // Where the server keeps it and there is somebody else, the sheet asks
    // what new appointments start with.
    final all = ref.read(ownCalendarsProvider).value ?? const <OwnCalendar>[];
    final members = ref.read(membersProvider).value ?? const <MemberRow>[];
    final offersPresets =
        members.length > 1 && all.any((c) => c.newEvents != null);
    final shown = (calendar?.newEvents ?? const NewEventPresets()).among({
      for (final m in members) m.id,
    });
    var presets = shown;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        child: NameSheet(
          title: calendar == null ? l.ownCalendarNew : l.ownCalendarEdit,
          name: calendar?.name ?? '',
          maxLength: ownCalendarNameMax,
          colors: ownColors,
          color: color,
          colorLabel: l.ownCalendarColor,
          onColor: (tone) => color = tone,
          extra: offersPresets
              ? _NewEventFields(
                  members: members,
                  presets: shown,
                  onChanged: (next) => presets = next,
                )
              : null,
          extraChanged: () => presets.changeFrom(shown).isNotEmpty,
          onSave: (name, key) async {
            final writer = ref.read(ownCalendarWriterProvider);
            if (writer == null) return _refusal(OwnCalendarFailure.failed);
            return _refusal(
              calendar == null
                  ? await writer.create(
                      name,
                      color,
                      key: key,
                      newEvents: presets,
                    )
                  : await writer.change(
                      calendar,
                      name: name,
                      color: color,
                      newEvents: presets.changeFrom(shown),
                    ),
            );
          },
          onDelete: calendar == null || calendar.isDefault
              ? null
              : () async {
                  final writer = ref.read(ownCalendarWriterProvider);
                  if (writer == null) {
                    return _refusal(OwnCalendarFailure.failed);
                  }
                  return _refusal(
                    await writer.delete(calendar, events: events),
                  );
                },
          confirmDelete: !choice
              ? null
              : (context) async {
                  events = await showDialog<CalendarEventsChoice>(
                    context: context,
                    builder: (context) =>
                        _DeleteChoiceDialog(calendar: calendar, others: others),
                  );
                  return events != null;
                },
          deleteTitle: l.ownCalendarDeleteTitle(calendar?.name ?? ''),
          deleteBody: l.ownCalendarDeleteDetail,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _move(List<OwnCalendar> shown, int from, int to) async {
    if (_moved != null || from == to) return;
    final ids = [for (final calendar in shown) calendar.id];
    ids.insert(to, ids.removeAt(from));
    setState(() => _moved = ids);
    final writer = ref.read(ownCalendarWriterProvider);
    final failure = writer == null
        ? OwnCalendarFailure.failed
        : await writer.reorder(ids);
    if (!mounted) return;
    _reload();
    try {
      await ref.read(ownCalendarsProvider.future);
    } catch (_) {
      // The page says itself that the calendars could not be read.
    }
    if (mounted) setState(() => _moved = null);
    if (failure != null) _say(failure);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final canWrite =
        ref.watch(authProvider).value?.canWrite('calendar') ?? false;
    final calendars = ref.watch(ownCalendarsProvider);
    // Exports are the admins' to switch: a member is not offered them, and
    // neither is an administration that signed in without admin rights.
    final admin = ref.watch(adminUnlockProvider);
    final exports =
        (ref.watch(authProvider).value?.account.user.isAdmin ?? false) &&
        (admin.stage != AdminStage.open || admin.admin);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.ownCalendarsTitle),
        actions: [
          if (exports)
            IconButton(
              key: const ValueKey('calendar exports'),
              tooltip: l.calendarExportsTitle,
              icon: const Icon(Icons.ios_share),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => const CalendarExportsScreen(),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: canWrite && calendars.hasValue
          ? FloatingActionButton.extended(
              onPressed: _open,
              icon: const Icon(Icons.add),
              label: Text(l.ownCalendarNew),
            )
          : null,
      // The list read before stays while it is read again.
      body: switch (calendars) {
        AsyncValue(:final error?, isLoading: false) => _NotLoaded(
          offline: error is ApiException && error.kind == ApiErrorKind.network,
          onRetry: _reload,
        ),
        AsyncValue(:final value?) => RefreshIndicator(
          onRefresh: () async {
            _reload();
            try {
              await ref.read(ownCalendarsProvider.future);
            } catch (_) {}
          },
          child: _List(
            calendars: _inOrder(value),
            canWrite: canWrite,
            onOpen: _open,
            onMove: (from, to) => _move(_inOrder(value), from, to),
          ),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  List<OwnCalendar> _inOrder(List<OwnCalendar> calendars) {
    final moved = _moved;
    if (moved == null) return calendars;
    return [
      for (final id in moved) ...calendars.where((c) => c.id == id),
      ...calendars.where((c) => !moved.contains(c.id)),
    ];
  }
}

/// What new appointments of a calendar start with: its people and who sees
/// them, chosen as in the form of an appointment.
class _NewEventFields extends StatefulWidget {
  const _NewEventFields({
    required this.members,
    required this.presets,
    required this.onChanged,
  });

  final List<MemberRow> members;
  final NewEventPresets presets;
  final ValueChanged<NewEventPresets> onChanged;

  @override
  State<_NewEventFields> createState() => _NewEventFieldsState();
}

class _NewEventFieldsState extends State<_NewEventFields> {
  late var _presets = widget.presets;

  void _set(NewEventPresets presets) {
    setState(() => _presets = presets);
    widget.onChanged(presets);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final people = _presets.people;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.ownCalendarNewEventsPeople, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final member in widget.members)
              FilterChip(
                key: ValueKey('calendar new events ${member.id}'),
                avatar: MemberAvatar(member: member, radius: 10),
                showCheckmark: false,
                label: Text(member.displayName),
                selected: people.contains(member.id),
                onSelected: (on) => _set(
                  NewEventPresets(
                    people: [
                      for (final id in people)
                        if (id != member.id) id,
                      if (on) member.id,
                    ],
                    visibility: _presets.visibility,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: const ValueKey('calendar new events visibility'),
          initialValue: _presets.visibility,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: l.ownCalendarNewEventsVisibility,
            helperText: l.ownCalendarNewEventsHint,
            helperMaxLines: 3,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final visibility in const ['all', 'assignees', 'private'])
              DropdownMenuItem(
                value: visibility,
                child: Text(l.eventVisibility(visibility)),
              ),
          ],
          onChanged: (visibility) => _set(
            NewEventPresets(
              people: people,
              visibility: visibility ?? _presets.visibility,
            ),
          ),
        ),
      ],
    );
  }
}

class _List extends StatelessWidget {
  const _List({
    required this.calendars,
    required this.canWrite,
    required this.onOpen,
    required this.onMove,
  });

  final List<OwnCalendar> calendars;
  final bool canWrite;
  final void Function(OwnCalendar calendar) onOpen;
  final void Function(int from, int to) onMove;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for the button over the last calendar.
      padding: const EdgeInsets.only(top: 8, bottom: 96),
      itemCount: calendars.length,
      onReorderItem: canWrite ? onMove : (_, _) {},
      itemBuilder: (context, index) {
        final calendar = calendars[index];
        final count = l.ownCalendarEventCount(calendar.eventCount);
        return ListTile(
          key: ValueKey(calendar.id),
          leading: Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: parseHexColor(calendar.color, fallback: scheme.primary),
            ),
          ),
          title: Text(calendar.name),
          subtitle: Text(
            calendar.isDefault ? '${l.ownCalendarDefault} · $count' : count,
          ),
          trailing: canWrite && calendars.length > 1
              ? ReorderableDragStartListener(
                  index: index,
                  child: Tooltip(
                    message: l.contactCategoryMove,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.drag_handle),
                    ),
                  ),
                )
              : null,
          onTap: canWrite ? () => onOpen(calendar) : null,
        );
      },
    );
  }
}

class _NotLoaded extends StatelessWidget {
  const _NotLoaded({required this.offline, required this.onRetry});

  final bool offline;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              offline ? Icons.cloud_off_outlined : Icons.error_outline,
              size: 40,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              offline ? l.ownCalendarsOffline : l.ownCalendarsNotLoaded,
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: onRetry, child: Text(l.retry)),
          ],
        ),
      ),
    );
  }
}

/// Asks what becomes of the appointments of [calendar] when it is deleted:
/// moved to one of the [others], the default one first, or deleted too.
class _DeleteChoiceDialog extends StatefulWidget {
  const _DeleteChoiceDialog({required this.calendar, required this.others});

  final OwnCalendar calendar;
  final List<OwnCalendar> others;

  @override
  State<_DeleteChoiceDialog> createState() => _DeleteChoiceDialogState();
}

class _DeleteChoiceDialogState extends State<_DeleteChoiceDialog> {
  bool _delete = false;
  late int _target =
      (widget.others.where((c) => c.isDefault).firstOrNull ??
              widget.others.first)
          .id;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant);
    return AlertDialog(
      title: Text(l.ownCalendarDeleteTitle(widget.calendar.name)),
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      content: SingleChildScrollView(
        child: RadioGroup<bool>(
          groupValue: _delete,
          onChanged: (delete) => setState(() => _delete = delete ?? false),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  l.ownCalendarEventCount(widget.calendar.eventCount),
                ),
              ),
              RadioListTile<bool>(
                key: const ValueKey('calendar delete move'),
                value: false,
                title: Text(l.ownCalendarDeleteMove),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(56, 0, 16, 0),
                child: DropdownButtonFormField<int>(
                  key: const ValueKey('calendar delete target'),
                  initialValue: _target,
                  isExpanded: true,
                  items: [
                    for (final other in widget.others)
                      DropdownMenuItem(
                        value: other.id,
                        child: Text(other.name),
                      ),
                  ],
                  onChanged: _delete
                      ? null
                      : (id) => setState(() => _target = id ?? _target),
                ),
              ),
              RadioListTile<bool>(
                key: const ValueKey('calendar delete events'),
                value: true,
                title: Text(l.ownCalendarDeleteEvents),
                subtitle: _delete ? Text(l.ownCalendarDeleteEventsNote) : null,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(l.ownCalendarDeleteExportNote, style: muted),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: () => Navigator.of(context).pop<CalendarEventsChoice>(
            _delete
                ? const DeleteCalendarEvents()
                : MoveCalendarEvents(_target),
          ),
          child: Text(l.delete),
        ),
      ],
    );
  }
}
