import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/housekeeping/housekeeping.dart';
import '../../core/inventory/inventory_photos.dart' show photoBytesOf;
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/time/clock.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/square_photo_flow.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart' show documentSourceProvider;
import 'housekeeping_screen.dart';

/// The suggestions for a new task, read when its form opens.
final housekeepingTemplatesProvider =
    FutureProvider.autoDispose<List<TaskTemplate>>((ref) async {
      await ref.watch(authProvider.future);
      final api = ref.watch(apiClientProvider);
      if (api == null) throw const ApiException(ApiErrorKind.unauthorized);
      return readTaskTemplates(api);
    });

/// Gets a photo for a maintenance note, as the server takes it.
typedef PickHousekeepingPhoto = Future<String?> Function(
  BuildContext context,
  PhotoFrom from,
);

final housekeepingPhotoProvider = Provider<PickHousekeepingPhoto>(
  (ref) =>
      (context, from) => pickSquarePhoto(
        context,
        source: ref.read(documentSourceProvider),
        encoder: ref.read(jpegEncoderProvider),
        from: from,
      ),
);

/// The name of a suggestion in the language of the app, as the web app
/// has it; the server's English where the key is new.
String _templateName(AppLocalizations l, TaskTemplate template) =>
    switch (template.key) {
      'cleanBathrooms' => l.housekeepingTemplateCleanBathrooms,
      'mopKitchenFloor' => l.housekeepingTemplateMopKitchenFloor,
      'dustLivingRoom' => l.housekeepingTemplateDustLivingRoom,
      'changeBedLinens' => l.housekeepingTemplateChangeBedLinens,
      'cleanRefrigerator' => l.housekeepingTemplateCleanRefrigerator,
      'cleanWindows' => l.housekeepingTemplateCleanWindows,
      'deepCleanOven' => l.housekeepingTemplateDeepCleanOven,
      'washOutdoor' => l.housekeepingTemplateWashOutdoor,
      _ => template.name,
    };

String _templateArea(AppLocalizations l, TaskTemplate template) =>
    switch (template.key) {
      'cleanBathrooms' => l.housekeepingTemplateCleanBathroomsArea,
      'mopKitchenFloor' => l.housekeepingTemplateMopKitchenFloorArea,
      'dustLivingRoom' => l.housekeepingTemplateDustLivingRoomArea,
      'changeBedLinens' => l.housekeepingTemplateChangeBedLinensArea,
      'cleanRefrigerator' => l.housekeepingTemplateCleanRefrigeratorArea,
      'cleanWindows' => l.housekeepingTemplateCleanWindowsArea,
      'deepCleanOven' => l.housekeepingTemplateDeepCleanOvenArea,
      'washOutdoor' => l.housekeepingTemplateWashOutdoorArea,
      _ => template.area,
    };

/// What the form of a task answers: what to send, or that it goes.
typedef _TaskChoice = ({TaskDraft? draft, bool delete});

/// "Arbeiten": the cleaning tasks, what is missing and what needs repair.
class HousekeepingChores extends ConsumerStatefulWidget {
  const HousekeepingChores({super.key, required this.state});

  final HousekeepingState state;

  @override
  ConsumerState<HousekeepingChores> createState() => _HousekeepingChoresState();
}

class _HousekeepingChoresState extends ConsumerState<HousekeepingChores> {
  /// The tasks whose "done" is on its way.
  final _busy = <int>{};

  /// The tasks deleted, while "Rückgängig" can still bring them back.
  final _hidden = <int>{};

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final writes = session?.canWrite(housekeepingArea) ?? false;
    final shopping = writes && (session?.canWrite('shopping') ?? false);
    final zone = ref.watch(householdZoneProvider).value;
    final now = ref.watch(clockProvider);
    final tasks = tasksByDue(
      widget.state.tasks.where((task) => !_hidden.contains(task.id)),
      zone,
      now,
    );
    final notes = widget.state.notes;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (shopping)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const ValueKey('housekeeping supply'),
              onPressed: _supply,
              icon: const Icon(Icons.add_shopping_cart_outlined),
              label: Text(l.housekeepingSupply),
            ),
          ),
        SectionHeader(
          l.housekeepingTasks,
          trailing: writes
              ? TextButton.icon(
                  key: const ValueKey('housekeeping add task'),
                  onPressed: () => _openTask(),
                  icon: const Icon(Icons.add),
                  label: Text(l.housekeepingAddTask),
                )
              : null,
        ),
        if (tasks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(l.housekeepingNoTasks, style: TextStyle(color: muted)),
          )
        else
          Card(
            child: Column(
              children: [
                for (final task in tasks)
                  _TaskTile(
                    task: task,
                    due: task.due(zone, now),
                    busy: _busy.contains(task.id),
                    onDone: writes ? () => _complete(task) : null,
                    onTap: writes ? () => _openTask(task) : null,
                  ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        SectionHeader(
          l.housekeepingMaintenance,
          trailing: writes
              ? TextButton.icon(
                  key: const ValueKey('housekeeping add note'),
                  onPressed: _addNote,
                  icon: const Icon(Icons.add),
                  label: Text(l.housekeepingAddMaintenance),
                )
              : null,
        ),
        if (notes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              l.housekeepingNoMaintenance,
              style: TextStyle(color: muted),
            ),
          )
        else
          Card(
            child: Column(
              children: [for (final note in notes) _NoteTile(note: note)],
            ),
          ),
      ],
    );
  }

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<HousekeepingWriter?> _writer() async {
    await ref.read(authProvider.future);
    return ref.read(housekeepingWriterProvider);
  }

  /// Notes that [task] was done, and offers to take it back: the time it
  /// was done before goes back to the server.
  Future<void> _complete(HousekeepingTask task) async {
    if (_busy.contains(task.id)) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final previous = task.lastCompleted;
    setState(() => _busy.add(task.id));
    final writer = await _writer();
    final failure = writer == null
        ? HousekeepingFailure.signedOut
        : await writer.completeTask(task.id);
    if (!mounted) return;
    setState(() => _busy.remove(task.id));
    if (failure != null || writer == null) {
      _say(housekeepingFailureText(l, failure!));
      return;
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l.housekeepingTaskDone(task.name)),
          persist: false,
          duration: housekeepingUndoTime,
          action: SnackBarAction(
            label: l.undo,
            onPressed: () async {
              final failure = await writer.restoreTask(task.id, previous);
              messenger
                ..clearSnackBars()
                ..showSnackBar(
                  SnackBar(
                    content: Text(
                      failure == null
                          ? l.housekeepingTaskUndone
                          : housekeepingFailureText(l, failure),
                    ),
                  ),
                );
            },
          ),
        ),
      );
  }

  /// Sets up a task, from a suggestion or by hand, or changes [task].
  Future<void> _openTask([HousekeepingTask? task]) async {
    final l = context.l10n;
    final choice = await showModalBottomSheet<_TaskChoice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _TaskForm(task: task),
    );
    if (choice == null || !mounted) return;
    if (choice.delete && task != null) {
      _deleteTask(task);
      return;
    }
    final draft = choice.draft;
    if (draft == null) return;
    final writer = await _writer();
    final failure = writer == null
        ? HousekeepingFailure.signedOut
        : await writer.saveTask(draft, task: task?.id);
    if (!mounted) return;
    _say(
      failure != null
          ? housekeepingFailureText(l, failure)
          : task == null
          ? l.housekeepingTaskCreated
          : l.housekeepingTaskSaved,
    );
  }

  /// Hides [task] and deletes it once "Rückgängig" is gone.
  void _deleteTask(HousekeepingTask task) {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final writer = ref.read(housekeepingWriterProvider);
    if (writer == null) return;
    var settled = false;
    setState(() => _hidden.add(task.id));

    Future<void> commit() async {
      if (settled) return;
      settled = true;
      final failure = await writer.deleteTask(task.id);
      if (!mounted) return;
      setState(() => _hidden.remove(task.id));
      if (failure != null) {
        messenger.showSnackBar(
          SnackBar(content: Text(housekeepingFailureText(l, failure))),
        );
      }
    }

    final clock = Timer(housekeepingUndoTime, commit);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l.housekeepingTaskDeleted(task.name)),
          persist: false,
          duration: housekeepingUndoTime,
          action: SnackBarAction(
            label: l.undo,
            onPressed: () {
              if (settled) return;
              settled = true;
              clock.cancel();
              if (mounted) setState(() => _hidden.remove(task.id));
            },
          ),
        ),
      );
  }

  /// Puts what is missing on the shopping list, and syncs so that the
  /// list shows it.
  Future<void> _supply() async {
    final l = context.l10n;
    final wish = await showDialog<({String name, String? quantity})>(
      context: context,
      builder: (context) => const _SupplyForm(),
    );
    if (wish == null || !mounted) return;
    final writer = await _writer();
    final failure = writer == null
        ? HousekeepingFailure.signedOut
        : await writer.requestSupply(wish.name, wish.quantity);
    if (!mounted) return;
    if (failure == null) {
      unawaited(ref.read(syncProvider.notifier).syncNow());
    }
    _say(
      failure == null
          ? l.housekeepingSupplyAdded
          : housekeepingFailureText(l, failure),
    );
  }

  /// Notes something to repair.
  Future<void> _addNote() async {
    final l = context.l10n;
    final note = await showModalBottomSheet<({String text, String? photo})>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => const _NoteForm(),
    );
    if (note == null || !mounted) return;
    final writer = await _writer();
    final failure = writer == null
        ? HousekeepingFailure.signedOut
        : await writer.addMaintenance(note.text, note.photo);
    if (!mounted) return;
    _say(
      failure == null
          ? l.housekeepingMaintenanceAdded
          : housekeepingFailureText(l, failure),
    );
  }
}

/// One task: the ring that marks it done, what, where and how often, and
/// whether it is due.
class _TaskTile extends StatelessWidget {
  const _TaskTile({
    required this.task,
    required this.due,
    required this.busy,
    this.onDone,
    this.onTap,
  });

  final HousekeepingTask task;
  final TaskDue due;
  final bool busy;
  final VoidCallback? onDone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final status = switch (due) {
      TaskDue.overdue => l.housekeepingOverdue,
      TaskDue.today => l.housekeepingDueToday,
      TaskDue.ok => null,
    };
    final rest = [
      if (task.area.isNotEmpty) task.area,
      l.housekeepingEveryDays(task.frequencyDays),
    ].join(' · ');
    return ListTile(
      key: ValueKey('housekeeping task ${task.id}'),
      onTap: onTap,
      leading: onDone == null
          ? null
          : IconButton(
              key: ValueKey('housekeeping task done ${task.id}'),
              tooltip: l.housekeepingCompleteTask(task.name),
              onPressed: busy ? null : onDone,
              icon: Icon(
                busy ? Icons.check_circle : Icons.radio_button_unchecked,
                color: due == TaskDue.overdue ? scheme.error : null,
              ),
            ),
      title: Text(task.name),
      subtitle: Text.rich(
        TextSpan(
          children: [
            if (status != null)
              TextSpan(
                text: '$status · ',
                style: TextStyle(
                  color: due == TaskDue.overdue ? scheme.error : scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            TextSpan(text: rest),
          ],
        ),
      ),
    );
  }
}

/// The form of a task. A new one offers the server's suggestions first:
/// one tap sets it up.
class _TaskForm extends ConsumerStatefulWidget {
  const _TaskForm({this.task});

  final HousekeepingTask? task;

  @override
  ConsumerState<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends ConsumerState<_TaskForm> {
  late final _name = TextEditingController(text: widget.task?.name);
  late final _area = TextEditingController(text: widget.task?.area);
  late final _frequency = TextEditingController(
    text: '${widget.task?.frequencyDays ?? 7}',
  );
  String? _nameError;
  String? _areaError;
  String? _frequencyError;

  @override
  void dispose() {
    _name.dispose();
    _area.dispose();
    _frequency.dispose();
    super.dispose();
  }

  void _save() {
    final l = context.l10n;
    final name = _name.text.trim();
    final area = _area.text.trim();
    final days = int.tryParse(_frequency.text.trim());
    setState(() {
      _nameError = name.isEmpty ? l.housekeepingTaskFieldMissing : null;
      _areaError = area.isEmpty ? l.housekeepingTaskFieldMissing : null;
      _frequencyError = days == null || days < 1
          ? l.housekeepingTaskFrequencyInvalid
          : null;
    });
    if (_nameError != null || _areaError != null || _frequencyError != null) {
      return;
    }
    Navigator.pop<_TaskChoice>(context, (
      draft: (name: name, area: area, frequencyDays: days!),
      delete: false,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final task = widget.task;
    final templates = task == null
        ? ref.watch(housekeepingTemplatesProvider).value ?? const []
        : const <TaskTemplate>[];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              task == null ? l.housekeepingAddTask : l.housekeepingEditTask,
              style: theme.textTheme.titleLarge,
            ),
            if (templates.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                l.housekeepingTaskTemplates,
                style: theme.textTheme.titleSmall,
              ),
              Text(
                l.housekeepingTaskTemplatesHint,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final template in templates)
                    ActionChip(
                      key: ValueKey('housekeeping template ${template.key}'),
                      label: Text(_templateName(l, template)),
                      tooltip: [
                        _templateArea(l, template),
                        l.housekeepingEveryDays(template.frequencyDays),
                      ].join(' · '),
                      onPressed: () => Navigator.pop<_TaskChoice>(context, (
                        draft: (
                          name: _templateName(l, template),
                          area: _templateArea(l, template),
                          frequencyDays: template.frequencyDays,
                        ),
                        delete: false,
                      )),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(l.housekeepingOwnTask, style: theme.textTheme.titleSmall),
            ],
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('housekeeping task name'),
              controller: _name,
              maxLength: 200,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l.housekeepingTaskName,
                hintText: l.housekeepingTaskNameHint,
                errorText: _nameError,
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('housekeeping task area'),
              controller: _area,
              maxLength: 100,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l.housekeepingTaskArea,
                hintText: l.housekeepingTaskAreaHint,
                errorText: _areaError,
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('housekeeping task frequency'),
              controller: _frequency,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: l.housekeepingTaskFrequency,
                errorText: _frequencyError,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (task != null)
                  TextButton(
                    key: const ValueKey('housekeeping task delete'),
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                    ),
                    onPressed: () => Navigator.pop<_TaskChoice>(context, (
                      draft: null,
                      delete: true,
                    )),
                    child: Text(l.housekeepingDeleteTask),
                  ),
                const Spacer(),
                FilledButton(
                  key: const ValueKey('housekeeping task save'),
                  onPressed: _save,
                  child: Text(l.save),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// What is missing: a name and, if wanted, how much.
class _SupplyForm extends StatefulWidget {
  const _SupplyForm();

  @override
  State<_SupplyForm> createState() => _SupplyFormState();
}

class _SupplyFormState extends State<_SupplyForm> {
  final _name = TextEditingController();
  final _quantity = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    super.dispose();
  }

  void _send() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = context.l10n.housekeepingTaskFieldMissing);
      return;
    }
    final quantity = _quantity.text.trim();
    Navigator.pop<({String name, String? quantity})>(context, (
      name: name,
      quantity: quantity.isEmpty ? null : quantity,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.housekeepingSupply),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('housekeeping supply name'),
            controller: _name,
            autofocus: true,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: l.housekeepingSupplyName,
              hintText: l.housekeepingSupplyHint,
              errorText: _error,
              counterText: '',
            ),
          ),
          TextField(
            key: const ValueKey('housekeeping supply quantity'),
            controller: _quantity,
            maxLength: 100,
            decoration: InputDecoration(
              labelText: l.housekeepingSupplyQuantity,
              counterText: '',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const ValueKey('housekeeping supply send'),
          onPressed: _send,
          child: Text(l.housekeepingSupplyAdd),
        ),
      ],
    );
  }
}

/// A new note for the maintenance log: what is wrong, with a photo.
class _NoteForm extends ConsumerStatefulWidget {
  const _NoteForm();

  @override
  ConsumerState<_NoteForm> createState() => _NoteFormState();
}

class _NoteFormState extends ConsumerState<_NoteForm> {
  final _text = TextEditingController();
  String? _photo;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick(PhotoFrom from) async {
    final photo = await ref.read(housekeepingPhotoProvider)(context, from);
    if (photo == null || !mounted) return;
    setState(() => _photo = photo);
  }

  void _save() {
    final text = _text.text.trim();
    if (text.isEmpty) {
      setState(() => _error = context.l10n.housekeepingTaskFieldMissing);
      return;
    }
    Navigator.pop<({String text, String? photo})>(context, (
      text: text,
      photo: _photo,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final bytes = photoBytesOf(_photo);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l.housekeepingAddMaintenance,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('housekeeping note text'),
              controller: _text,
              maxLength: 5000,
              minLines: 2,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: l.housekeepingMaintenanceDescription,
                errorText: _error,
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            if (bytes != null)
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      bytes,
                      key: const ValueKey('housekeeping note photo'),
                      width: 84,
                      height: 84,
                      fit: BoxFit.cover,
                      semanticLabel: l.housekeepingMaintenancePhoto,
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () => setState(() => _photo = null),
                    child: Text(l.inventoryPhotoRemove),
                  ),
                ],
              )
            else
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('housekeeping note camera'),
                    onPressed: () => _pick(PhotoFrom.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(l.documentTakePhoto),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('housekeeping note gallery'),
                    onPressed: () => _pick(PhotoFrom.gallery),
                    icon: const Icon(Icons.image_outlined),
                    label: Text(l.inventoryPhotoPick),
                  ),
                ],
              ),
            const SizedBox(height: 16),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton(
                key: const ValueKey('housekeeping note save'),
                onPressed: _save,
                child: Text(l.save),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One note of the maintenance log: what, when, and its photo, which a
/// tap shows large.
class _NoteTile extends ConsumerWidget {
  const _NoteTile({required this.note});

  final MaintenanceEntry note;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final zone = ref.watch(householdZoneProvider).value;
    final formats = ref.watch(householdFormatsProvider).value;
    final bytes = photoBytesOf(note.photo);
    final when = wallClockAt(note.createdAt, zone: zone);
    return ListTile(
      key: ValueKey('housekeeping note ${note.id}'),
      leading: bytes == null
          ? const Icon(Icons.build_outlined)
          : ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.memory(
                bytes,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                cacheWidth: 144,
                semanticLabel: l.housekeepingMaintenancePhoto,
                errorBuilder: (_, _, _) =>
                    const Icon(Icons.broken_image_outlined),
              ),
            ),
      title: Text(note.description),
      subtitle: Text(
        '${numericDate(when, formats)}, '
        '${housekeepingClock(ref, l, note.createdAt)}',
      ),
      onTap: bytes == null
          ? null
          : () => showDialog<void>(
              context: context,
              builder: (context) => Dialog(
                clipBehavior: Clip.antiAlias,
                child: InteractiveViewer(
                  child: Image.memory(
                    bytes,
                    key: const ValueKey('housekeeping note photo large'),
                    fit: BoxFit.contain,
                    semanticLabel: l.housekeepingMaintenancePhoto,
                  ),
                ),
              ),
            ),
    );
  }
}
