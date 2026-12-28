import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/icons/icon_picker_sheet.dart';
import '../../core/icons/lucide.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/providers.dart';
import '../../core/time/household_time.dart';
import '../../core/waste/waste_held.dart';
import '../../core/waste/waste_pickups.dart';
import '../../core/waste/waste_schedules.dart';
import '../../core/waste/waste_types.dart';
import '../../core/waste/waste_writer.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'waste_providers.dart';
import 'waste_schedule_sheet.dart';

/// What the page of the kinds of waste can ask the server for. Every call
/// answers `null` when it went through.
class WasteTypeActions {
  const WasteTypeActions({
    required this.add,
    required this.update,
    required this.archive,
    required this.delete,
    required this.order,
    required this.addSchedule,
    required this.updateSchedule,
    required this.deleteSchedule,
  });

  /// Files a kind under a key that names the try.
  final Future<WasteFailure?> Function(WasteTypeDraft draft, String key) add;

  /// Writes what changed since the sheet opened with `before`.
  final Future<WasteFailure?> Function(
    int id,
    WasteTypeDraft before,
    WasteTypeDraft draft,
  )
  update;
  final Future<WasteFailure?> Function(int id, bool archived) archive;
  final Future<WasteFailure?> Function(int id) delete;

  /// Puts the kinds that are not archived into this order.
  final Future<WasteFailure?> Function(List<WasteType> wanted) order;

  /// Files a rhythm for a kind under a key that names the try.
  final Future<WasteFailure?> Function(
    int typeId,
    WasteScheduleDraft draft,
    String key,
  )
  addSchedule;

  /// Writes what changed of a rhythm since its sheet opened with `before`.
  final Future<WasteFailure?> Function(
    int id,
    WasteScheduleDraft before,
    WasteScheduleDraft draft,
  )
  updateSchedule;
  final Future<WasteFailure?> Function(int id) deleteSchedule;
}

/// What a preset is called in the language of the app.
String wastePresetName(AppLocalizations l, WasteTypePreset preset) =>
    switch (preset) {
      WasteTypePreset.general => l.wastePresetGeneral,
      WasteTypePreset.recycling => l.wastePresetRecycling,
      WasteTypePreset.organic => l.wastePresetOrganic,
      WasteTypePreset.paper => l.wastePresetPaper,
      WasteTypePreset.glass => l.wastePresetGlass,
      WasteTypePreset.bulky => l.wastePresetBulky,
    };

/// The kinds of waste of the household: their names, colours and order,
/// the rhythms they are collected in, and those that are put away.
class WasteTypesScreen extends ConsumerWidget {
  const WasteTypesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final held = ref.watch(wasteHeldProvider);
    final writer = ref.watch(wasteWriterProvider);
    final mayWrite =
        ref.watch(authProvider).value?.canWrite(wasteArea) ?? false;
    final zone = ref.watch(householdZoneProvider).value;
    return Scaffold(
      appBar: AppBar(title: Text(l.wasteTypesTitle)),
      body: held == null
          ? const Center(child: CircularProgressIndicator())
          : WasteTypesPage(
              types: held.kinds,
              schedules: held.schedules,
              today: householdToday(zone),
              read: () async => ref.read(wasteWriterProvider)?.readAgain(),
              // Only who may write the area may change its kinds.
              actions: !mayWrite || writer == null
                  ? null
                  : WasteTypeActions(
                      add: (draft, key) => writer.addType(draft, key: key),
                      update: writer.updateType,
                      archive: (id, archived) =>
                          writer.archiveType(id, archived: archived),
                      delete: writer.deleteType,
                      order: writer.orderTypes,
                      addSchedule: (typeId, draft, key) =>
                          writer.addSchedule(typeId, draft, key: key),
                      updateSchedule: writer.updateSchedule,
                      deleteSchedule: writer.deleteSchedule,
                    ),
            ),
    );
  }
}

/// The kinds and their rhythms as the device holds them, read again when
/// the page opens and by pulling down: what is changed here should be
/// what the server holds now, and a device that read the area before it
/// knew of kinds or rhythms holds none, whatever the household keeps.
/// Until the first read is through, the page does not say that there are
/// no kinds.
class WasteTypesPage extends StatefulWidget {
  const WasteTypesPage({
    super.key,
    required this.types,
    required this.today,
    required this.read,
    this.schedules = const [],
    this.actions,
  });

  final List<WasteType> types;
  final List<WasteSchedule> schedules;

  /// The day in the household's calendar; UTC midnight.
  final DateTime today;

  /// Reads the area again; completes when that is through, however it
  /// went.
  final Future<void> Function() read;
  final WasteTypeActions? actions;

  @override
  State<WasteTypesPage> createState() => _WasteTypesPageState();
}

class _WasteTypesPageState extends State<WasteTypesPage> {
  bool _reading = true;

  @override
  void initState() {
    super.initState();
    _readOnce();
  }

  Future<void> _readOnce() async {
    await widget.read();
    if (mounted) setState(() => _reading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.types.isEmpty && _reading) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: widget.read,
      child: WasteTypesView(
        types: widget.types,
        schedules: widget.schedules,
        today: widget.today,
        actions: widget.actions,
      ),
    );
  }
}

/// The sign of a kind of waste: the same for all, in the colour of the
/// kind.
class WasteTypeMark extends StatelessWidget {
  const WasteTypeMark({super.key, required this.color, this.icon});

  final String color;

  /// The name of the kind's icon in the Lucide set; the bin where the app
  /// does not know it.
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final tone = parseHexColor(
      color,
      fallback: Theme.of(context).colorScheme.primary,
    );
    return CircleAvatar(
      backgroundColor: tone.withValues(alpha: 0.15),
      child: wasteTypeIcon(icon, tone),
    );
  }
}

/// The icon of a kind of waste in [color]: the one the household chose,
/// the bin where the app does not know its name.
Widget wasteTypeIcon(String? name, Color color) => lucideKnows(name)
    ? LucideIcon(name!, size: 24, color: color)
    : Icon(Icons.delete_outline, color: color);

/// What stands before the name of a kind on a chip: its icon in its
/// colour. Two kinds of the same name are told apart by it.
Widget wasteTypeChipMark(BuildContext context, WasteType type) {
  final tone = parseHexColor(
    type.color,
    fallback: Theme.of(context).colorScheme.primary,
  );
  return lucideKnows(type.icon)
      ? LucideIcon(type.icon!, size: 18, color: tone)
      : Icon(Icons.delete_outline, size: 18, color: tone);
}

/// What became of a kind in its sheet.
enum WasteTypeStep { saved, archived, restored, deleted }

/// The kinds in the order of the household, each with its rhythms, to tap
/// and to drag for an account that may write, and the archived ones under
/// them.
class WasteTypesView extends StatefulWidget {
  const WasteTypesView({
    super.key,
    required this.types,
    required this.today,
    this.schedules = const [],
    this.actions,
  });

  /// All kinds, in the order of the household.
  final List<WasteType> types;

  /// All rhythms, of every kind.
  final List<WasteSchedule> schedules;

  /// The day in the household's calendar; UTC midnight.
  final DateTime today;

  /// Changes the kinds; `null` where the account may not.
  final WasteTypeActions? actions;

  @override
  State<WasteTypesView> createState() => _WasteTypesViewState();
}

class _WasteTypesViewState extends State<WasteTypesView> {
  /// The order the person just dragged, shown until the server answered.
  List<int>? _order;

  List<WasteType> get _listed {
    final listed = [
      for (final type in widget.types)
        if (!type.archived) type,
    ];
    final order = _order;
    if (order == null) return listed;
    return [
      for (final id in order) ...listed.where((type) => type.id == id),
      ...listed.where((type) => !order.contains(type.id)),
    ];
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _move(int from, int to) async {
    final actions = widget.actions;
    if (actions == null || _order != null || to == from) return;
    final wanted = _listed;
    wanted.insert(to, wanted.removeAt(from));
    final l = context.l10n;
    setState(() => _order = [for (final type in wanted) type.id]);
    final failure = await actions.order(wanted);
    if (!mounted) return;
    setState(() => _order = null);
    if (failure != null) _say(wasteFailureText(l, failure));
  }

  /// Opens the sheet of [type], or of a new kind, and says what became of
  /// it.
  Future<void> _open([WasteType? type]) async {
    final actions = widget.actions;
    if (actions == null) return;
    final l = context.l10n;
    final step = await showModalBottomSheet<WasteTypeStep>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => WasteTypeSheet(
        type: type,
        taken: {for (final held in widget.types) held.name},
        actions: actions,
      ),
    );
    if (step == null || !mounted) return;
    final name = type?.name ?? '';
    _say(switch (step) {
      WasteTypeStep.saved => l.wasteTypeSaved,
      WasteTypeStep.archived => l.wasteTypeArchivedDone(name),
      WasteTypeStep.restored => l.wasteTypeRestoredDone(name),
      WasteTypeStep.deleted => l.wasteTypeDeleted,
    });
  }

  /// Opens the sheet of [schedule], or of a new rhythm of [type], and says
  /// what became of it.
  Future<void> _openSchedule(WasteType type, [WasteSchedule? schedule]) async {
    final actions = widget.actions;
    if (actions == null) return;
    final l = context.l10n;
    final step = await showModalBottomSheet<WasteScheduleStep>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => WasteScheduleSheet(
        typeName: type.name,
        today: widget.today,
        schedule: schedule,
        save: (before, draft, key) => schedule == null || before == null
            ? actions.addSchedule(type.id, draft, key)
            : actions.updateSchedule(schedule.id, before, draft),
        delete: schedule == null
            ? null
            : () => actions.deleteSchedule(schedule.id),
      ),
    );
    if (step == null || !mounted) return;
    _say(switch (step) {
      WasteScheduleStep.saved => l.wasteRhythmSaved,
      WasteScheduleStep.deleted => l.wasteRhythmDeleted,
    });
  }

  /// The rhythms of [type], one line each, and for an account that may
  /// write the way to add one to a kind that is in use.
  List<Widget> _rhythms(WasteType type) {
    final l = context.l10n;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final canWrite = widget.actions != null;
    final date = DateFormat.yMMMd(l.localeName);
    return [
      for (final schedule in widget.schedules)
        if (schedule.typeId == type.id)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsetsDirectional.only(
              start: 72,
              end: 16,
            ),
            title: Text(
              wasteScheduleText(l, WasteScheduleDraft.of(schedule)),
              style: schedule.active ? null : TextStyle(color: muted),
            ),
            subtitle: switch ([
              if (!schedule.active) l.wasteRhythmPaused,
              if (schedule.anchor.isAfter(widget.today))
                l.wasteRhythmFrom(date.format(schedule.anchor)),
              if (schedule.validUntil case final end?)
                l.wasteRhythmUntil(date.format(end)),
            ]) {
              [] => null,
              final notes => Text(notes.join(' · ')),
            },
            onTap: canWrite ? () => _openSchedule(type, schedule) : null,
          ),
      if (canWrite && !type.archived)
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 60, bottom: 4),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => _openSchedule(type),
              icon: const Icon(Icons.add, size: 18),
              label: Text(l.wasteRhythmAdd),
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final canWrite = widget.actions != null;
    final listed = _listed;
    final archived = [
      for (final type in widget.types)
        if (type.archived) type,
    ];
    final add = canWrite
        ? Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: _open,
                icon: const Icon(Icons.add),
                label: Text(l.wasteTypeAdd),
              ),
            ),
          )
        : null;
    if (widget.types.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          ?add,
          Padding(
            padding: const EdgeInsets.only(top: 48),
            child: EmptyState(
              icon: Icons.delete_outline,
              title: l.wasteTypesEmptyTitle,
              description: canWrite ? l.wasteTypesEmptyBody : null,
            ),
          ),
        ],
      );
    }
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 32),
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?add,
          if (canWrite && listed.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Text(
                l.wasteTypesHint,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
        ],
      ),
      footer: archived.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(l.wasteTypeArchived),
                for (final type in archived) ...[
                  ListTile(
                    leading: WasteTypeMark(color: type.color, icon: type.icon),
                    title: Text(type.name, style: TextStyle(color: muted)),
                    onTap: canWrite ? () => _open(type) : null,
                  ),
                  ..._rhythms(type),
                ],
              ],
            ),
      itemCount: listed.length,
      onReorderItem: _move,
      itemBuilder: (context, index) {
        final type = listed[index];
        return Column(
          key: ValueKey(type.id),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              leading: WasteTypeMark(color: type.color, icon: type.icon),
              title: Text(type.name),
              trailing: canWrite && listed.length > 1
                  ? ReorderableDragStartListener(
                      index: index,
                      child: Tooltip(
                        message: l.wasteMove,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.drag_handle),
                        ),
                      ),
                    )
                  : null,
              onTap: canWrite ? () => _open(type) : null,
            ),
            ..._rhythms(type),
          ],
        );
      },
    );
  }
}

/// Name and colour of one kind of waste, to file it or to change it, and
/// the ways to put it away and to delete it. Closes with what became of
/// the kind.
class WasteTypeSheet extends StatefulWidget {
  const WasteTypeSheet({
    super.key,
    required this.type,
    required this.taken,
    required this.actions,
  });

  /// The kind to change; `null` for a new one.
  final WasteType? type;

  /// The names the household uses already: a preset of that name is not
  /// offered.
  final Set<String> taken;
  final WasteTypeActions actions;

  @override
  State<WasteTypeSheet> createState() => _WasteTypeSheetState();
}

class _WasteTypeSheetState extends State<WasteTypeSheet> {
  late final _name = TextEditingController(text: widget.type?.name ?? '');
  late String _color = widget.type?.color ?? wasteTypeColorDefault;
  late String? _icon = widget.type?.icon;

  /// What the sheet opened with; `null` for a new kind.
  late final WasteTypeDraft? _before = switch (widget.type) {
    final type? => WasteTypeDraft.of(type),
    null => null,
  };
  bool _busy = false;
  bool _nameMissing = false;
  String? _error;

  // Names one try to file a kind: the same one sent again after an answer
  // got lost is filed once.
  String _key = const Uuid().v4();
  String? _sent;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _run(
    WasteTypeStep step,
    Future<WasteFailure?> Function() change,
  ) async {
    if (_busy) return;
    final l = context.l10n;
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await change();
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(step);
      return;
    }
    setState(() {
      _busy = false;
      _error = wasteFailureText(l, failure);
    });
  }

  Future<void> _save() async {
    final l = context.l10n;
    final draft = WasteTypeDraft(name: _name.text, color: _color, icon: _icon);
    if (draft.nameMissing) {
      setState(() => _nameMissing = true);
      return;
    }
    if (draft.nameTooLong) {
      setState(() => _error = l.inventoryFaultTooLong);
      return;
    }
    final type = widget.type;
    final before = _before;
    if (type != null && before != null) {
      await _run(
        WasteTypeStep.saved,
        () => widget.actions.update(type.id, before, draft),
      );
      return;
    }
    if (_sent != null && _sent != draft.print) _key = const Uuid().v4();
    _sent = draft.print;
    await _run(WasteTypeStep.saved, () => widget.actions.add(draft, _key));
  }

  Future<void> _delete(WasteType type) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.wasteTypeDeleteTitle(type.name),
      detail: l.wasteTypeDeleteBody,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    await _run(WasteTypeStep.deleted, () => widget.actions.delete(type.id));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final type = widget.type;
    final taken = {for (final name in widget.taken) name.trim().toLowerCase()};
    final presets = [
      if (type == null)
        for (final preset in WasteTypePreset.values)
          if (!taken.contains(wastePresetName(l, preset).toLowerCase())) preset,
    ];
    // A colour from elsewhere stays to choose beside those of the app.
    final own = type?.color;
    final tones = [
      ...wasteTypeColors,
      if (own != null &&
          !wasteTypeColors.any((c) => c.toLowerCase() == own.toLowerCase()))
        own,
    ];
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: AbsorbPointer(
        absorbing: _busy,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              type == null ? l.wasteTypeNew : l.wasteTypeEdit,
              style: theme.textTheme.titleLarge,
            ),
            if (presets.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(l.wasteTypePresets, style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                children: [
                  for (final preset in presets)
                    ActionChip(
                      label: Text(wastePresetName(l, preset)),
                      onPressed: () => setState(() {
                        _name.text = wastePresetName(l, preset);
                        _color = preset.color;
                        _icon = preset.icon;
                        _nameMissing = false;
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              onChanged: (_) => setState(() => _nameMissing = false),
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                // One more than the server takes, so that too much is said
                // instead of swallowed.
                LengthLimitingTextInputFormatter(wasteTypeNameMax + 1),
              ],
              decoration: InputDecoration(
                labelText: l.wasteTypeName,
                errorText: _nameMissing ? l.wasteTypeNameMissing : null,
              ),
            ),
            const SizedBox(height: 16),
            Text(l.wasteTypeColor, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final (index, tone) in tones.indexed)
                  Semantics(
                    label: '${l.wasteTypeColor} ${index + 1}',
                    selected: tone.toLowerCase() == _color.toLowerCase(),
                    button: true,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _color = tone),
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
            const SizedBox(height: 8),
            ListTile(
              key: const ValueKey('waste type icon'),
              contentPadding: EdgeInsets.zero,
              leading: WasteTypeMark(color: _color, icon: _icon),
              title: Text(l.preventionIcon),
              subtitle: Text(l.preventionIconChoose),
              trailing: const Icon(Icons.chevron_right),
              onTap: _busy
                  ? null
                  : () async {
                      final choice = await showIconPicker(
                        context,
                        current: _icon ?? wasteTypeIconDefault,
                      );
                      if (choice == null || !mounted) return;
                      // "No icon" is the bin every kind starts with.
                      setState(
                        () => _icon = choice.name ?? wasteTypeIconDefault,
                      );
                    },
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Text(error, style: TextStyle(color: scheme.error)),
            ],
            if (type != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: () => _run(
                      type.archived
                          ? WasteTypeStep.restored
                          : WasteTypeStep.archived,
                      () => widget.actions.archive(type.id, !type.archived),
                    ),
                    icon: Icon(
                      type.archived
                          ? Icons.unarchive_outlined
                          : Icons.archive_outlined,
                    ),
                    label: Text(
                      type.archived ? l.wasteTypeRestore : l.wasteTypeArchive,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _delete(type),
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    icon: const Icon(Icons.delete_outline),
                    label: Text(l.delete),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _save,
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l.save),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
