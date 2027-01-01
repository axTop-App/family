import 'dart:async';

import 'package:clock/clock.dart' as system;
import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_defaults.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../../core/tasks/subtask_display.dart';
import '../../core/tasks/task_archive.dart';
import '../../core/tasks/task_bulk.dart';
import '../../core/tasks/task_filter.dart';
import '../../core/tasks/recent_filters.dart';
import '../../core/tasks/routine.dart';
import '../../core/tasks/task_repeat.dart';
import '../../core/api/server_since.dart';
import '../../core/tasks/task_tags.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/row_group.dart';
import '../../core/widgets/member_circle.dart';
import '../../core/widgets/sync_status.dart';
import '../../core/widgets/no_access.dart';
import '../../l10n/app_localizations.dart';
import 'task_done_by.dart';
import 'task_finish.dart';
import 'task_order.dart';
import 'task_archive_screen.dart' show taskArchiveErrorText;
import 'task_order_sheet.dart';
import 'task_history_view.dart' show historyDayLabel;
import 'task_reminder.dart';
import 'task_repeat_sheet.dart' show describeTaskRepeat;
import 'task_templates_screen.dart';
import 'tasks_repository.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/search_field.dart';

final allTasksProvider = StreamProvider<List<TaskRow>>(
  (ref) => ref.watch(tasksRepositoryProvider).watchAll(),
);

final taskProvider = StreamProvider.autoDispose.family<TaskRow?, int>(
  (ref, id) => ref.watch(tasksRepositoryProvider).watchTask(id),
);

/// Whether the household shows who set a task up, as last read.
final taskCreatorShownProvider = StreamProvider<bool>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(taskCreatorShownKey)))
      .watchSingleOrNull()
      .map((row) => row?.value == '1');
});

/// Whether the household shows subtasks open in the list, as last read.
final subtasksExpandedProvider = StreamProvider<bool>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(subtasksExpandedKey)))
      .watchSingleOrNull()
      .map((row) => row?.value == '1');
});

final subtasksProvider = StreamProvider.autoDispose.family<List<TaskRow>, int>(
  (ref, id) => ref.watch(tasksRepositoryProvider).watchSubtasks(id),
);

/// The signed-in person's own reminder of a task, as far as the device
/// knows it.
final taskReminderProvider = StreamProvider.autoDispose
    .family<TaskReminderState, int>(
      (ref, id) => ref.watch(tasksRepositoryProvider).watchReminder(id),
    );

/// The tasks that carry the bell: a reminder of the signed-in person will go
/// off for them. None for an account that may not read the calendar, where
/// the server files the reminders.
final taskBellsProvider = StreamProvider.autoDispose<Set<int>>((ref) {
  final mayRead = ref.watch(
    authProvider.select((s) => s.value?.canRead('calendar') ?? false),
  );
  if (!mayRead) return Stream.value(const <int>{});
  return ref.watch(tasksRepositoryProvider).watchReminderMarks();
});

final membersProvider = StreamProvider<List<MemberRow>>(
  (ref) => ref.watch(tasksRepositoryProvider).watchMembers(),
);

final taskCategoriesProvider = StreamProvider<List<TaskCategoryRow>>(
  (ref) => ref.watch(tasksRepositoryProvider).watchCategories(),
);

String priorityLabel(AppLocalizations l, String priority) => switch (priority) {
  'low' => l.priorityLow,
  'medium' => l.priorityMedium,
  'high' => l.priorityHigh,
  'urgent' => l.priorityUrgent,
  _ => l.priorityNone,
};

/// Built-in categories arrive as keys and are named here; a household's own
/// categories carry their name.
String taskCategoryLabel(AppLocalizations l, String key, String? name) {
  if (name != null && name.isNotEmpty) return name;
  return switch (key) {
    'household' => l.categoryHousehold,
    'school' => l.categorySchool,
    'shopping' => l.categoryShopping,
    'repair' => l.categoryRepair,
    'health' => l.categoryHealth,
    'finance' => l.categoryFinance,
    'leisure' => l.categoryLeisure,
    'misc' => l.categoryMisc,
    _ => key,
  };
}

Color? priorityColor(ColorScheme scheme, String priority) => switch (priority) {
  'urgent' || 'high' => scheme.error,
  'medium' => const Color(0xFFC2410C),
  _ => null,
};

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  var _onlyMine = false;
  var _showDone = false;

  /// The tags a task must all carry to be listed; none for all.
  var _tags = const <String>[];

  /// How the open tasks are grouped, [_byDue] or [_byCategory], or another
  /// view, [_kanban] or [_routines]; the device
  /// keeps it, as the web app keeps it in the browser.
  var _groupMode = _byDue;

  /// The search and the filter sheet, for this visit.
  var _filter = const TaskFilter();
  var _searching = false;
  final _search = TextEditingController();

  /// The multiple selection of the web app: the local ids of the chosen
  /// top-level tasks, while it is on.
  var _selecting = false;
  var _selected = <int>{};

  /// The filter as it counts here: on the board the columns are the
  /// status, and the routines are the open ones, so a chosen status waits
  /// for the list.
  /// A reminder list no task is in any more is let go.
  TaskFilter get _shown {
    final lists = _filter.lists.isEmpty
        ? const <int>{}
        : {for (final list in _lists()) list.id};
    return _filter.copyWith(
      statuses: _withStatus ? null : const {},
      // Every open routine is listed, also one that only starts later.
      showPlanned: _groupMode == _routines ? false : null,
      lists: _filter.lists.intersection(lists),
    );
  }

  bool get _withStatus => _groupMode != _kanban && _groupMode != _routines;

  List<TaskReminderList> _lists() =>
      taskReminderLists(ref.read(allTasksProvider).value ?? const []);

  /// What the page lists of [all].
  TaskSelection _selection(List<TaskRow> all) => TaskSelection(
    filter: _shown,
    onlyMine: _onlyMine,
    tags: _chosenTags(all),
    routines: _groupMode == _routines,
  );

  /// Whether the done ones stand open: asked for, or chosen as a status.
  bool get _doneOpen => _showDone || _filter.statuses.contains(TaskStatus.done);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _closeSearch() => setState(() {
    _searching = false;
    _search.clear();
    _filter = _filter.copyWith(query: '');
  });

  /// Takes the search, the sheet's groups and the tags away.
  void _resetAll() {
    setState(() {
      _search.clear();
      _tags = const [];
    });
    _setFilter(const TaskFilter());
  }

  /// Sets the filter; whether the planned ones are shown the device keeps,
  /// as the web app keeps it in the browser.
  void _setFilter(TaskFilter filter) {
    final planned = filter.showPlanned != _filter.showPlanned;
    setState(() => _filter = filter);
    if (planned) {
      ref
          .read(databaseProvider)
          .writeMeta(_showPlannedKey, filter.showPlanned ? '1' : '0');
    }
  }

  void _endSelection() => setState(() {
    _selecting = false;
    _selected = {};
  });

  /// Whose subtasks the person opened or closed here.
  final _subtasksOpen = <int, bool>{};

  void _toggle(int id) => setState(() {
    _selected = _selected.contains(id)
        ? ({..._selected}..remove(id))
        : {..._selected, id};
  });

  /// The chosen tasks as the device has them now.
  List<TaskRow> _chosen() => [
    for (final task in ref.read(allTasksProvider).value ?? const <TaskRow>[])
      if (_selected.contains(task.id) && task.parentId == null) task,
  ];

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// "Erledigt", or "Offen" when all chosen are done, as in the web app;
  /// through the outbox, so also without a connection.
  Future<void> _bulkStatus() async {
    final l = context.l10n;
    final chosen = _chosen();
    if (chosen.isEmpty) return;
    final reopen = chosen.every((t) => t.status == TaskStatus.done);
    final target = reopen ? TaskStatus.open : TaskStatus.done;
    final tasks = ref.read(tasksRepositoryProvider);
    for (final task in chosen) {
      if (task.status != target) await tasks.setStatus(task.id, target);
    }
    if (!mounted) return;
    _endSelection();
    _say(l.taskBulkStatusChanged);
  }

  /// Whether [me] may change [task] beyond ticking it off.
  static bool _mayChange(TaskRow task, int? me) =>
      !task.locked || task.createdBy == me;

  Future<void> _bulkDelete(int? me) async {
    final l = context.l10n;
    final chosen = _chosen();
    if (chosen.isEmpty) return;
    final agreed = await confirmAction(
      context,
      title: l.taskBulkDeleteAsk(chosen.length),
      confirm: l.delete,
      destructive: true,
    );
    if (!agreed || !mounted) return;
    final tasks = ref.read(tasksRepositoryProvider);
    var skipped = 0;
    for (final task in chosen) {
      if (_mayChange(task, me)) {
        await tasks.deleteTask(task.id);
      } else {
        skipped++;
      }
    }
    if (!mounted) return;
    _endSelection();
    _say(
      [
        l.taskBulkDeleted,
        if (skipped > 0) l.taskBulkSkippedLocked(skipped),
      ].join(' '),
    );
  }

  Future<void> _bulkArchive(int? me) async {
    final l = context.l10n;
    final ids = [for (final task in _chosen()) ?task.serverId];
    if (ids.isEmpty) return _endSelection();
    try {
      final result = await ref.read(taskBulkProvider).archive(ids, me: me);
      if (!mounted) return;
      _endSelection();
      _say(
        [
          l.taskBulkArchived,
          if (result.skipped > 0) l.taskBulkSkippedLocked(result.skipped),
        ].join(' '),
      );
    } on TaskArchiveException catch (e) {
      if (mounted) _say(taskArchiveErrorText(l, e));
    }
  }

  /// „Alles Erledigte archivieren“: exactly the cards the column shows,
  /// after asking, as the web app does.
  Future<void> _archiveDone(List<TaskRow> done, int? me) async {
    final l = context.l10n;
    final ids = [for (final task in done) ?task.serverId];
    if (ids.isEmpty) return;
    final agreed = await confirmAction(
      context,
      title: l.taskKanbanArchiveDoneConfirm,
      confirm: l.taskKanbanArchiveDoneAction,
    );
    if (!agreed || !mounted) return;
    try {
      final result = await ref.read(taskBulkProvider).archive(ids, me: me);
      if (!mounted) return;
      _say(
        [
          l.taskBulkArchived,
          if (result.skipped > 0) l.taskBulkSkippedLocked(result.skipped),
        ].join(' '),
      );
    } on TaskArchiveException catch (e) {
      if (mounted) _say(taskArchiveErrorText(l, e));
    }
  }

  Future<void> _bulkTag({required bool add, required int? me}) async {
    final l = context.l10n;
    final chosen = _chosen();
    final ids = [for (final task in chosen) ?task.serverId];
    if (ids.isEmpty) return;
    final tag = await showDialog<String>(
      context: context,
      builder: (context) => _BulkTagDialog(
        add: add,
        count: chosen.length,
        offered: add
            ? const []
            : tagCounts([for (final task in chosen) decodeTags(task.tags)])
                  .map((entry) => entry.tag)
                  .toList(),
      ),
    );
    if (tag == null || normalizeTags([tag]).isEmpty || !mounted) return;
    try {
      final result = await ref
          .read(taskBulkProvider)
          .applyTag(ids, tag, add: add, me: me);
      if (!mounted) return;
      _endSelection();
      _say(
        [
          l.taskBulkTagsUpdated(result.changed),
          if (result.skipped > 0) l.taskBulkSkippedLocked(result.skipped),
        ].join(' '),
      );
    } on TaskArchiveException catch (e) {
      if (mounted) _say(taskArchiveErrorText(l, e));
    }
  }

  AppBar _selectionBar(AppLocalizations l, int? me) {
    final chosen = _chosen();
    final none = chosen.isEmpty;
    final reopen = !none && chosen.every((t) => t.status == TaskStatus.done);
    return AppBar(
      leading: IconButton(
        key: const ValueKey('bulk finish'),
        tooltip: l.taskBulkFinish,
        icon: const Icon(Icons.close),
        onPressed: _endSelection,
      ),
      title: Text(l.taskBulkCount(chosen.length)),
      actions: [
        TextButton.icon(
          key: const ValueKey('bulk status'),
          icon: Icon(
            reopen ? Icons.radio_button_unchecked : Icons.check_circle_outline,
          ),
          label: Text(reopen ? l.taskBulkMarkOpen : l.taskBulkMarkDone),
          onPressed: none ? null : _bulkStatus,
        ),
        PopupMenuButton<String>(
          key: const ValueKey('bulk menu'),
          tooltip: l.more,
          enabled: !none,
          onSelected: (action) => switch (action) {
            'archive' => _bulkArchive(me),
            'tag add' => _bulkTag(add: true, me: me),
            'tag remove' => _bulkTag(add: false, me: me),
            _ => _bulkDelete(me),
          },
          itemBuilder: (context) => [
            for (final (action, icon, label) in [
              ('archive', Icons.inventory_2_outlined, l.taskBulkArchive),
              ('tag add', Icons.sell_outlined, l.taskBulkTagAdd),
              ('tag remove', Icons.label_off_outlined, l.taskBulkTagRemove),
              ('delete', Icons.delete_outline, l.taskBulkDelete),
            ])
              PopupMenuItem(
                value: action,
                child: ListTile(
                  leading: Icon(icon),
                  title: Text(label),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _openFilter() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => _TaskFilterSheet(
      filter: _filter.copyWith(lists: _shown.lists),
      lists: _lists(),
      withStatus: _withStatus,
      withPlanned: _groupMode != _routines,
      members: ref.read(membersProvider).value ?? const [],
      categories: ref.read(taskCategoriesProvider).value ?? const [],
      creators: (ref.read(taskCreatorShownProvider).value ?? false)
          ? {
              for (final task
                  in ref.read(allTasksProvider).value ?? const <TaskRow>[])
                ?task.createdBy,
            }
          : const {},
      onChanged: _setFilter,
      recent: _recent,
    ),
  ).then((_) => _rememberFilter());

  /// The filters used last, the newest first.
  var _recent = const <TaskFilter>[];

  /// Keeps the groups the sheet was closed with.
  void _rememberFilter() {
    if (!mounted) return;
    final next = rememberTaskFilter(_recent, _filter);
    if (identical(next, _recent)) return;
    setState(() => _recent = next);
    ref
        .read(databaseProvider)
        .writeMeta(recentTaskFiltersKey, encodeRecentTaskFilters(next));
  }

  @override
  void initState() {
    super.initState();
    ref.read(databaseProvider).readMeta(_groupModeKey).then((mode) {
      if (mounted &&
          const [_byDue, _byCategory, _kanban, _routines].contains(mode)) {
        setState(() => _groupMode = mode!);
      }
    });
    ref.read(databaseProvider).readMeta(recentTaskFiltersKey).then((kept) {
      if (mounted) setState(() => _recent = decodeRecentTaskFilters(kept));
    });
    ref.read(databaseProvider).readMeta(_showPlannedKey).then((shown) {
      if (mounted && shown == '1') {
        setState(() => _filter = _filter.copyWith(showPlanned: true));
      }
    });
  }

  /// Opens the task made from a template, where the device has it.
  Future<void> _fromTemplate() async {
    final made = await context.push<int>(taskTemplatesPath);
    if (made != null && made > 0 && mounted) {
      unawaited(context.push('/tasks/$made'));
    }
  }

  void _setGroupMode(String mode) {
    setState(() => _groupMode = mode);
    ref.read(databaseProvider).writeMeta(_groupModeKey, mode);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final canRead = session?.canRead('tasks') ?? false;
    final canWrite = session?.canWrite('tasks') ?? false;
    final me = session?.account.user.id;
    final tasks = ref.watch(allTasksProvider);
    final since104 = ref.watch(serverSinceProvider((2, 104))).value ?? false;
    final members = {
      for (final m in ref.watch(membersProvider).value ?? const <MemberRow>[])
        m.id: m,
    };

    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _endSelection();
      },
      child: Scaffold(
        appBar: _selecting
            ? _selectionBar(l, me)
            : AppBar(
                title: Text(l.navTasks),
                actions: [
                  if (canRead && !_searching)
                    IconButton(
                      key: const ValueKey('task search open'),
                      tooltip: l.taskSearchOpen,
                      icon: const Icon(Icons.search),
                      onPressed: () => setState(() => _searching = true),
                    ),
                  if (canRead)
                    PopupMenuButton<String>(
                      key: const ValueKey('task view'),
                      tooltip: l.taskViewLabel,
                      icon: Icon(switch (_groupMode) {
                        _kanban => Icons.view_column_outlined,
                        _routines => Icons.rotate_right,
                        _ => Icons.view_agenda_outlined,
                      }),
                      initialValue: _groupMode,
                      onSelected: _setGroupMode,
                      itemBuilder: (context) => [
                        for (final (mode, label) in [
                          (_byDue, l.taskViewListDue),
                          (_byCategory, l.taskViewListCategory),
                          (_kanban, l.taskViewKanban),
                          // Older servers know no routines.
                          if (since104 || _groupMode == _routines)
                            (_routines, l.taskRoutinesView),
                        ])
                          CheckedPopupMenuItem(
                            key: ValueKey('task view $mode'),
                            value: mode,
                            checked: _groupMode == mode,
                            child: Text(label),
                          ),
                      ],
                    ),
                  const SyncStatusButton(),
                  if (canRead)
                    PopupMenuButton<String>(
                      tooltip: l.more,
                      onSelected: (path) => path == _bulkSelect
                          ? setState(() {
                              _selecting = true;
                              _selected = {};
                            })
                          : path == taskTemplatesPath
                          ? _fromTemplate()
                          // The history counts what the list shows.
                          : context.push(
                              path,
                              extra: path == '/tasks/history'
                                  ? _selection(tasks.value ?? const []).listed
                                  : null,
                            ),
                      itemBuilder: (context) => [
                        // The selection is there for changing, so only for whoever
                        // may write tasks.
                        if (canWrite)
                          PopupMenuItem(
                            key: const ValueKey('task bulk select'),
                            value: _bulkSelect,
                            child: ListTile(
                              leading: const Icon(Icons.checklist),
                              title: Text(l.taskBulkSelect),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        PopupMenuItem(
                          value: '/tasks/history',
                          child: ListTile(
                            leading: const Icon(Icons.history),
                            title: Text(l.taskHistoryTitle),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                        PopupMenuItem(
                          value: '/tasks/archive',
                          child: ListTile(
                            leading: const Icon(Icons.inventory_2_outlined),
                            title: Text(l.taskArchiveTitle),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                        // Renaming a tag changes it for the whole household, so
                        // only for whoever may write tasks.
                        if (canWrite) ...[
                          if (since104)
                            PopupMenuItem(
                              value: taskTemplatesPath,
                              child: ListTile(
                                leading: const Icon(Icons.copy_outlined),
                                title: Text(l.taskTemplateNew),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          PopupMenuItem(
                            value: '/tasks/categories',
                            child: ListTile(
                              leading: const Icon(Icons.category_outlined),
                              title: Text(l.categoryManagerTitle),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          PopupMenuItem(
                            value: '/tasks/tags',
                            child: ListTile(
                              leading: const Icon(Icons.sell_outlined),
                              title: Text(l.taskTagsManage),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ],
                      ],
                    )
                  else
                    const SizedBox(width: 4),
                ],
              ),
        floatingActionButton: canWrite && !_selecting
            ? FloatingActionButton.extended(
                // From the routines a new one starts as a routine.
                onPressed: () => context.push(
                  _groupMode == _routines
                      ? '/tasks/new?routine=1'
                      : '/tasks/new',
                ),
                icon: const Icon(Icons.add),
                label: Text(l.newTask),
              )
            : null,
        body: !canRead
            ? const NoAccessState(module: 'tasks')
            : Column(
                children: [
                  if (_searching)
                    PopScope(
                      canPop: false,
                      onPopInvokedWithResult: (didPop, _) {
                        if (!didPop) _closeSearch();
                      },
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                        child: TextField(
                          key: const ValueKey('task search'),
                          controller: _search,
                          autofocus: true,
                          textInputAction: TextInputAction.search,
                          decoration: searchDecoration(
                            context,
                            hint: l.taskSearchHint,
                            suffixIcon: IconButton(
                              tooltip: l.taskSearchClear,
                              icon: const Icon(Icons.close),
                              onPressed: () => _search.text.isEmpty
                                  ? _closeSearch()
                                  : setState(() {
                                      _search.clear();
                                      _filter = _filter.copyWith(query: '');
                                    }),
                            ),
                          ),
                          onChanged: (text) => setState(
                            () => _filter = _filter.copyWith(query: text),
                          ),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                    child: Row(
                      children: [
                        // A wall display has no "me".
                        if (!ref.watch(isDisplayProvider))
                          SegmentedButton<bool>(
                            showSelectedIcon: false,
                            segments: [
                              ButtonSegment(
                                value: false,
                                label: Text(l.filterAll),
                              ),
                              ButtonSegment(
                                value: true,
                                label: Text(l.filterMine),
                              ),
                            ],
                            selected: {_onlyMine},
                            onSelectionChanged: (value) =>
                                setState(() => _onlyMine = value.first),
                          ),
                        const Spacer(),
                        IconButton(
                          key: const ValueKey('task filter'),
                          tooltip: l.taskFilterOpen,
                          isSelected: _shown.active > 0,
                          // Read out as "2 Filter aktiv", not as a bare 2.
                          icon: Semantics(
                            value: _shown.active > 0
                                ? l.taskFiltersActive(_shown.active)
                                : null,
                            child: Badge(
                              isLabelVisible: _shown.active > 0,
                              label: ExcludeSemantics(
                                child: Text('${_shown.active}'),
                              ),
                              child: const Icon(Icons.filter_list),
                            ),
                          ),
                          onPressed: _openFilter,
                        ),
                      ],
                    ),
                  ),
                  if (_shown.dueToday)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: InputChip(
                          key: const ValueKey('due today chip'),
                          avatar: const Icon(Icons.event_available),
                          label: Text(l.taskFilterDueToday),
                          onDeleted: () =>
                              _setFilter(_filter.copyWith(dueToday: false)),
                        ),
                      ),
                    ),
                  ..._tagFilter(tasks.value ?? const []),
                  Expanded(
                    child: RefreshIndicator(
                      // On the board the column's list lies inside the pages.
                      notificationPredicate: (n) =>
                          n.depth == (_groupMode == _kanban ? 1 : 0),
                      onRefresh: () =>
                          ref.read(syncProvider.notifier).syncNow(),
                      child: tasks.when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (_, _) => ScrollableFill(
                          child: EmptyState(
                            icon: Icons.error_outline,
                            title: l.errorGeneric,
                          ),
                        ),
                        data: (all) => _list(
                          all,
                          members,
                          me,
                          canWrite,
                          mayReorder: session?.mayReorderTasks ?? false,
                          categories:
                              ref.watch(taskCategoriesProvider).value ??
                              const [],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  /// The chosen tags some task still carries; one no task carries any more
  /// is let go.
  List<String> _chosenTags(List<TaskRow> all) {
    if (_tags.isEmpty) return const [];
    final known = {
      for (final task in all)
        if (task.parentId == null) ...decodeTags(task.tags).map(taskTagKey),
    };
    return [
      for (final tag in _tags)
        if (known.contains(taskTagKey(tag))) tag,
    ];
  }

  /// One chip per tag the top-level tasks carry, most used first; several
  /// chosen ones count together, as `?tag=` on the server.
  List<Widget> _tagFilter(List<TaskRow> all) {
    final l = context.l10n;
    final counts = tagCounts([
      for (final task in all)
        if (task.parentId == null) decodeTags(task.tags),
    ]);
    final chosen = _chosenTags(all);
    if (counts.isEmpty) return const [];
    return [
      SizedBox(
        height: 48,
        child: Semantics(
          label: l.taskTagFilterLabel,
          container: true,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final entry in counts)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(entry.tag),
                    selected: chosen.any(
                      (t) => taskTagKey(t) == taskTagKey(entry.tag),
                    ),
                    onSelected: (on) => setState(() {
                      // What is chosen now, not when the chip was drawn.
                      final now = _chosenTags(all);
                      final key = taskTagKey(entry.tag);
                      _tags = [
                        for (final t in now)
                          if (taskTagKey(t) != key) t,
                        if (on) entry.tag,
                      ];
                    }),
                  ),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _list(
    List<TaskRow> all,
    Map<int, MemberRow> members,
    int? me,
    bool canWrite, {
    required bool mayReorder,
    required List<TaskCategoryRow> categories,
  }) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final subtasks = groupBy(
      all.where((t) => t.parentId != null),
      (TaskRow t) => t.parentId!,
    );
    final today = dayKey(system.clock.now());
    // A task that only starts later is no task of the list yet, as the
    // server leaves it out there; "Geplante anzeigen" brings it back.
    final selection = _selection(all);
    final top = [
      for (final task in all)
        if (selection.inScope(task, today: today, me: me)) task,
    ];
    final tagged = [
      for (final task in top)
        if (selection.matches(task, today: today, me: me)) task,
    ];

    if (top.isEmpty && _groupMode == _routines) {
      return ScrollableFill(
        child: EmptyState(
          icon: Icons.rotate_right,
          title: l.taskRoutinesEmpty,
          description: l.taskRoutinesEmptyHint,
        ),
      );
    }
    if (top.isEmpty) {
      return ScrollableFill(
        child: EmptyState(
          icon: Icons.task_alt,
          title: l.noTasks,
          description: l.noTasksDescription,
        ),
      );
    }
    if (tagged.isEmpty && !_shown.isEmpty) {
      return ScrollableFill(
        child: EmptyState(
          icon: Icons.search_off,
          title: l.taskFilterNoMatch,
          description: l.taskFilterNoMatchHint,
          action: FilledButton.tonal(
            key: const ValueKey('task filter reset'),
            onPressed: _resetAll,
            child: Text(l.taskFilterReset),
          ),
        ),
      );
    }
    if (tagged.isEmpty) {
      return ScrollableFill(
        child: EmptyState(
          icon: Icons.sell_outlined,
          title: l.taskTagFilterEmpty,
        ),
      );
    }

    if (_groupMode == _routines) {
      final groups = sortRoutines(tagged, today: today);
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          for (final (title, routines) in [
            (l.taskRoutinesNow, groups.now),
            (l.taskRoutinesLater, groups.later),
          ])
            if (routines.isNotEmpty) ...[
              SectionHeader(title, trailing: Text('${routines.length}')),
              ...rowGroupSlices([
                for (final task in routines)
                  _tile(
                    task,
                    subtasks[task.id] ?? const [],
                    members: members,
                    canWrite: canWrite,
                    today: today,
                    routineFacts: true,
                  ),
              ], indent: taskTileIndent),
            ],
        ],
      );
    }

    if (_groupMode == _kanban) {
      return _TaskBoard(
        key: const ValueKey('task board'),
        tasks: tagged,
        subtasks: subtasks,
        members: members,
        canWrite: canWrite,
        today: today,
        selecting: _selecting,
        selected: _selected,
        onSelect: _toggle,
        onArchiveDone: (done) => _archiveDone(done, me),
      );
    }

    final soon = dayKey(system.clock.now().add(const Duration(days: 7)));
    final sections = <String, List<TaskRow>>{
      'overdue': [],
      'today': [],
      'upcoming': [],
      'later': [],
      'none': [],
    };
    final done = <TaskRow>[];
    for (final task in tagged) {
      if (task.status == TaskStatus.done) {
        done.add(task);
        continue;
      }
      final due = task.dueDate;
      final key = due == null
          ? 'none'
          : isOverdueTask(task, today: today)
          ? 'overdue'
          // A routine whose day has passed waits, it is not overdue.
          : due.compareTo(today) <= 0
          ? 'today'
          : due.compareTo(soon) <= 0
          ? 'upcoming'
          : 'later';
      sections[key]!.add(task);
    }
    for (final list in sections.values) {
      list.sort(compareTasksByDue);
    }
    done.sort((a, b) => b.id.compareTo(a.id));
    if (_groupMode == _byCategory) {
      return _byCategoryList(
        [for (final list in sections.values) ...list],
        done,
        subtasks: subtasks,
        members: members,
        canWrite: canWrite,
        mayReorder: mayReorder,
        categories: categories,
        all: all,
        today: today,
      );
    }

    final titles = {
      'overdue': (l.sectionOverdue, scheme.error),
      'today': (l.sectionToday, null),
      'upcoming': (l.sectionUpcoming, null),
      'later': (l.sectionLater, null),
      'none': (l.sectionNoDate, null),
    };

    Widget tile(TaskRow task) => _tile(
      task,
      subtasks[task.id] ?? const [],
      members: members,
      canWrite: canWrite,
      today: today,
    );

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        for (final entry in sections.entries)
          if (entry.value.isNotEmpty) ...[
            SectionHeader(titles[entry.key]!.$1, color: titles[entry.key]!.$2),
            ...rowGroupSlices(
              entry.value.map(tile).toList(),
              indent: taskTileIndent,
            ),
          ],
        if (done.isNotEmpty) ...[
          SectionHeader(
            l.sectionDone(done.length),
            trailing: IconButton(
              tooltip: _doneOpen ? l.hideDoneTasks : l.showDoneTasks,
              icon: Icon(_doneOpen ? Icons.expand_less : Icons.expand_more),
              onPressed: () => setState(() {
                _showDone = !_doneOpen;
                // Closing them takes the chosen status "Erledigt" along.
                if (!_showDone) {
                  _filter = _filter.copyWith(
                    statuses: {..._filter.statuses}..remove(TaskStatus.done),
                  );
                }
              }),
            ),
          ),
          if (_doneOpen)
            ...rowGroupSlices(
              done.take(50).map(tile).toList(),
              indent: taskTileIndent,
            ),
        ],
      ],
    );
  }

  /// The line of a task with its subtasks below, where they are open: as
  /// the household chose, until the person opens or closes them here.
  Widget _tile(
    TaskRow task,
    List<TaskRow> subtasks, {
    required Map<int, MemberRow> members,
    required bool canWrite,
    required String today,
    bool routineFacts = false,
  }) {
    final l = context.l10n;
    final open =
        _subtasksOpen[task.id] ??
        ref.watch(subtasksExpandedProvider).value ??
        false;
    final offered = subtasks.isNotEmpty && !_selecting;
    final line = TaskTile(
      key: ValueKey('task line ${task.id}'),
      task: task,
      subtasks: subtasks,
      members: members,
      canWrite: canWrite,
      today: today,
      selecting: _selecting,
      selected: _selected.contains(task.id),
      onSelect: () => _toggle(task.id),
      routineFacts: routineFacts,
      more: offered
          ? IconButton(
              key: ValueKey('task subtasks ${task.id}'),
              tooltip: open ? l.taskSubtasksHide : l.taskSubtasksShow,
              icon: Icon(open ? Icons.expand_less : Icons.expand_more),
              onPressed: () => setState(() => _subtasksOpen[task.id] = !open),
            )
          : null,
    );
    if (!offered || !open) return line;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line,
        for (final sub in subtasks)
          CheckboxListTile(
            key: ValueKey('task list subtask ${sub.id}'),
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: const EdgeInsets.only(left: 44, right: 16),
            value: sub.status == TaskStatus.done,
            onChanged: canWrite
                ? (done) => ref
                      .read(tasksRepositoryProvider)
                      .setStatus(
                        sub.id,
                        done ?? false ? TaskStatus.done : TaskStatus.open,
                      )
                : null,
            title: Text(
              sub.title,
              style: sub.status == TaskStatus.done
                  ? TextStyle(
                      color: muted,
                      decoration: TextDecoration.lineThrough,
                    )
                  : null,
            ),
          ),
      ],
    );
  }

  /// The open tasks in a section per category, in the household's order of
  /// categories; within one the household's own order, then by when due.
  Widget _byCategoryList(
    List<TaskRow> open,
    List<TaskRow> done, {
    required Map<int, List<TaskRow>> subtasks,
    required Map<int, MemberRow> members,
    required bool canWrite,
    required bool mayReorder,
    required List<TaskCategoryRow> categories,
    required List<TaskRow> all,
    required String today,
  }) {
    final l = context.l10n;
    final known = {for (final c in categories) c.key: c};
    String label(String key) => taskCategoryLabel(l, key, known[key]?.name);
    final groups = groupBy(open, (TaskRow t) => t.category);
    final keys = groups.keys.toList()
      ..sort((a, b) {
        // Unknown keys go behind the household's categories, by their name.
        final left = known[a]?.sortOrder ?? 1 << 30;
        final right = known[b]?.sortOrder ?? 1 << 30;
        return left != right
            ? left.compareTo(right)
            : label(a).toLowerCase().compareTo(label(b).toLowerCase());
      });
    for (final list in groups.values) {
      list.sort(compareTasksByRank);
    }

    Widget tile(TaskRow task) => _tile(
      task,
      subtasks[task.id] ?? const [],
      members: members,
      canWrite: canWrite,
      today: today,
    );

    Widget? reorder(String key, List<TaskRow> tasks) {
      final known = tasks.where((t) => t.serverId != null).toList();
      final ranked = [
        for (final task in all)
          if (task.parentId == null &&
              task.category == key &&
              task.sortOrder != null &&
              task.serverId != null)
            task.serverId!,
      ];
      if (!mayReorder || (known.length < 2 && ranked.isEmpty)) return null;
      return IconButton(
        tooltip: l.taskOrderChange,
        icon: const Icon(Icons.swap_vert),
        onPressed: () => showTaskOrderSheet(
          context,
          group: label(key),
          tasks: known,
          ranked: ranked,
        ),
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        for (final key in keys) ...[
          SectionHeader(label(key), trailing: reorder(key, groups[key]!)),
          ...rowGroupSlices(
            groups[key]!.map(tile).toList(),
            indent: taskTileIndent,
          ),
        ],
        if (done.isNotEmpty) ...[
          SectionHeader(
            l.sectionDone(done.length),
            trailing: IconButton(
              tooltip: _doneOpen ? l.hideDoneTasks : l.showDoneTasks,
              icon: Icon(_doneOpen ? Icons.expand_less : Icons.expand_more),
              onPressed: () => setState(() {
                _showDone = !_doneOpen;
                // Closing them takes the chosen status "Erledigt" along.
                if (!_showDone) {
                  _filter = _filter.copyWith(
                    statuses: {..._filter.statuses}..remove(TaskStatus.done),
                  );
                }
              }),
            ),
          ),
          if (_doneOpen)
            ...rowGroupSlices(
              done.take(50).map(tile).toList(),
              indent: taskTileIndent,
            ),
        ],
      ],
    );
  }
}

/// The filter sheet of the list, as the web app's: due by today, status,
/// priority, person and category; each change counts at once.
class _TaskFilterSheet extends StatefulWidget {
  const _TaskFilterSheet({
    required this.filter,
    this.withStatus = true,
    this.withPlanned = true,
    required this.members,
    required this.categories,
    this.creators = const {},
    this.lists = const [],
    required this.onChanged,
    this.recent = const [],
  });

  /// The filters used last; each is offered as one chip.
  final List<TaskFilter> recent;

  final TaskFilter filter;

  /// Who set up the tasks of the list, where the household shows it.
  final Set<int> creators;

  /// The reminder lists the tasks are kept in.
  final List<TaskReminderList> lists;

  /// Whether the status can be chosen; not on the board, whose columns are
  /// the status.
  final bool withStatus;

  /// Whether the planned ones can be asked for; the routines list them
  /// anyway.
  final bool withPlanned;
  final List<MemberRow> members;
  final List<TaskCategoryRow> categories;
  final ValueChanged<TaskFilter> onChanged;

  @override
  State<_TaskFilterSheet> createState() => _TaskFilterSheetState();
}

class _TaskFilterSheetState extends State<_TaskFilterSheet> {
  late var _filter = widget.filter;

  void _set(TaskFilter filter) {
    setState(() => _filter = filter);
    widget.onChanged(filter);
  }

  Set<T> _toggled<T>(Set<T> values, T value, bool on) =>
      on ? {...values, value} : ({...values}..remove(value));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
    Widget chips<T>(
      String group,
      Set<T> chosen,
      List<(T, String)> values,
      TaskFilter Function(Set<T>) change,
    ) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final (value, label) in values)
            FilterChip(
              key: ValueKey('filter $group $value'),
              label: Text(label),
              selected: chosen.contains(value),
              onSelected: (on) => _set(change(_toggled(chosen, value, on))),
            ),
        ],
      ),
    );
    final known = {for (final c in widget.categories) c.key: c};
    // Every value of every group is named: a chip sets all of them.
    String? recentLabel(TaskFilter recent) {
      final parts = [
        if (widget.withStatus)
          for (final status in recent.statuses)
            switch (status) {
              TaskStatus.open => l.statusOpen,
              TaskStatus.inProgress => l.statusInProgress,
              TaskStatus.done => l.statusDone,
              _ => status,
            },
        for (final priority in recent.priorities) priorityLabel(l, priority),
        for (final id in recent.people)
          for (final m in widget.members)
            if (m.id == id) m.displayName,
        for (final key in recent.categories)
          if (known[key] case final category?)
            taskCategoryLabel(l, category.key, category.name),
        if (recent.creator case final creator?)
          for (final m in widget.members)
            if (m.id == creator) '${l.taskCreatedByLabel}: ${m.displayName}',
        for (final list in widget.lists)
          if (recent.lists.contains(list.id)) list.label,
      ];
      return parts.isEmpty ? null : parts.join(' · ');
    }

    final recent = [
      for (final filter in widget.recent)
        if (!sameTaskGroups(filter, recentPartOf(_filter)))
          if (recentLabel(filter) case final label?) (filter, label),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(l.taskFilterTitle, style: theme.textTheme.titleLarge),
            ),
            if (recent.isNotEmpty) ...[
              heading(l.taskFilterRecent),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final (index, (filter, label)) in recent.indexed)
                      ActionChip(
                        key: ValueKey('filter recent $index'),
                        avatar: const Icon(Icons.history, size: 18),
                        label: Text(label),
                        // The search and the two switches stay as they are.
                        onPressed: () => _set(
                          TaskFilter(
                            query: _filter.query,
                            dueToday: _filter.dueToday,
                            showPlanned: _filter.showPlanned,
                            statuses: widget.withStatus
                                ? filter.statuses
                                : _filter.statuses,
                            priorities: filter.priorities,
                            people: filter.people,
                            categories: filter.categories,
                            creator: filter.creator,
                            lists: filter.lists.intersection({
                              for (final list in widget.lists) list.id,
                            }),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            heading(l.taskFilterShow),
            SwitchListTile(
              key: const ValueKey('filter due today'),
              secondary: const Icon(Icons.event_available),
              title: Text(l.taskFilterDueToday),
              value: _filter.dueToday,
              onChanged: (on) => _set(_filter.copyWith(dueToday: on)),
            ),
            if (widget.withPlanned)
              SwitchListTile(
                key: const ValueKey('filter planned'),
                secondary: const Icon(Icons.not_started_outlined),
                title: Text(l.taskShowPlanned),
                value: _filter.showPlanned,
                onChanged: (on) => _set(_filter.copyWith(showPlanned: on)),
              ),
            if (widget.withStatus) ...[
              heading(l.taskFilterStatus),
              chips('status', _filter.statuses, [
                (TaskStatus.open, l.statusOpen),
                (TaskStatus.inProgress, l.statusInProgress),
                (TaskStatus.done, l.statusDone),
              ], (values) => _filter.copyWith(statuses: values)),
            ],
            heading(l.taskPriorityLabel),
            chips('priority', _filter.priorities, [
              for (final priority in taskPriorities.reversed)
                (priority, priorityLabel(l, priority)),
            ], (values) => _filter.copyWith(priorities: values)),
            if (widget.members.length > 1) ...[
              heading(l.taskFilterPerson),
              chips('person', _filter.people, [
                for (final m in widget.members) (m.id, m.displayName),
              ], (values) => _filter.copyWith(people: values)),
            ],
            // As in the web app: with two who set tasks up, and always while
            // the filter is set, so that it never hides its own way back.
            if (widget.creators.length > 1 || _filter.creator != null) ...[
              heading(l.taskCreatedByLabel),
              chips<int>(
                'creator',
                {?_filter.creator},
                [
                  for (final m in widget.members)
                    if (widget.creators.contains(m.id) ||
                        m.id == _filter.creator)
                      (m.id, m.displayName),
                ],
                (values) => _filter.withCreator(
                  values.where((id) => id != _filter.creator).firstOrNull,
                ),
              ),
            ],
            if (known.isNotEmpty) ...[
              heading(l.taskCategoryLabel),
              chips('category', _filter.categories, [
                for (final c in widget.categories)
                  (c.key, taskCategoryLabel(l, c.key, c.name)),
              ], (values) => _filter.copyWith(categories: values)),
            ],
            if (widget.lists.isNotEmpty) ...[
              heading(l.taskSyncTargetLabel),
              chips('list', _filter.lists, [
                for (final list in widget.lists) (list.id, list.label),
              ], (values) => _filter.copyWith(lists: values)),
            ],
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: TextButton.icon(
                key: const ValueKey('filter reset'),
                icon: const Icon(Icons.filter_list_off),
                label: Text(l.taskFilterReset),
                onPressed: _filter.active == 0
                    ? null
                    : () => _set(_filter.withoutGroups),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for the tag to add to the chosen tasks or to take from them;
/// taking one offers those they carry.
class _BulkTagDialog extends StatefulWidget {
  const _BulkTagDialog({
    required this.add,
    required this.count,
    required this.offered,
  });

  final bool add;
  final int count;
  final List<String> offered;

  @override
  State<_BulkTagDialog> createState() => _BulkTagDialogState();
}

class _BulkTagDialogState extends State<_BulkTagDialog> {
  final _tag = TextEditingController();

  @override
  void dispose() {
    _tag.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(_tag.text.trim());

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final title = widget.add ? l.taskBulkTagAdd : l.taskBulkTagRemove;
    return AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey('bulk tag'),
            controller: _tag,
            autofocus: true,
            textInputAction: TextInputAction.done,
            inputFormatters: [LengthLimitingTextInputFormatter(64)],
            decoration: InputDecoration(
              labelText: l.taskBulkTagsLabel,
              helperText: l.taskBulkTagHint(widget.count),
              helperMaxLines: 2,
            ),
            onSubmitted: (_) => _done(),
          ),
          if (widget.offered.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final tag in widget.offered)
                  ActionChip(
                    label: Text(tag),
                    onPressed: () => setState(() => _tag.text = tag),
                  ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(onPressed: _done, child: Text(title)),
      ],
    );
  }
}

const _bulkSelect = '__bulk_select';
const _groupModeKey = 'tasks_group_mode';
const _showPlannedKey = 'tasks_show_planned';
const _byDue = 'due';
const _byCategory = 'category';
const _kanban = 'kanban';
const _routines = 'routines';

/// Where the title of a [TaskTile] begins: behind its circle.
const taskTileIndent = 68.0;

/// One task in a list: ticked off with a tap on its circle, opened with a
/// tap on its line. The task list and "Today" show the same line.
class TaskTile extends ConsumerWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.subtasks,
    required this.members,
    required this.canWrite,
    required this.today,
    this.selecting = false,
    this.selected = false,
    this.onSelect,
    this.routineFacts = false,
    this.more,
  });

  final TaskRow task;
  final List<TaskRow> subtasks;
  final Map<int, MemberRow> members;
  final bool canWrite;
  final String today;

  /// In the multiple selection a tap chooses the task instead of opening
  /// it, and a box stands where the tick is.
  final bool selecting;
  final bool selected;
  final VoidCallback? onSelect;

  /// Whether the line of a routine says how often it comes round and when
  /// it was last done.
  final bool routineFacts;

  /// Stands at the end of the line, behind who does it.
  final Widget? more;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l = context.l10n;
    final done = task.status == TaskStatus.done;
    final muted = scheme.onSurfaceVariant;
    final flag = done ? null : priorityColor(scheme, task.priority);
    final assignees = decodeIds(task.assigneeIds)
        .map((id) => members[id])
        .nonNulls
        .toList();

    final meta = _taskMeta(
      context,
      task,
      subtasks,
      today,
      reminder: ref.watch(taskBellsProvider).value?.contains(task.id) ?? false,
      routineFacts: routineFacts,
    );
    // Who set it up, where the household shows that and is more than one.
    final creator =
        members.length > 1 &&
            (ref.watch(taskCreatorShownProvider).value ?? false)
        ? members[task.createdBy]
        : null;
    if (creator != null) {
      meta.add(
        Row(
          key: ValueKey('task creator ${task.id}'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.edit_outlined,
              size: 14,
              color: muted,
              semanticLabel: l.taskCreatedByLabel,
            ),
            const SizedBox(width: 4),
            Text(
              creator.displayName,
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ],
        ),
      );
    }

    if (selecting) {
      return ListTile(
        key: ValueKey('task select ${task.id}'),
        contentPadding: const EdgeInsets.only(left: 4, right: 16),
        selected: selected,
        leading: Checkbox(value: selected, onChanged: (_) => onSelect?.call()),
        title: Text(
          task.title,
          style: done
              ? TextStyle(color: muted, decoration: TextDecoration.lineThrough)
              : null,
        ),
        subtitle: meta.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(spacing: 12, runSpacing: 2, children: meta),
              ),
        trailing: assignees.isEmpty ? null : AvatarStack(members: assignees),
        onTap: onSelect,
      );
    }
    // A wall display ticks off for the person who did it, and only that.
    final doers = ref.watch(isDisplayProvider)
        ? ref.watch(displayDoersProvider)
        : null;
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 4, right: 16),
      leading: doers != null
          ? IconButton(
              key: ValueKey('task display done ${task.id}'),
              tooltip: done ? l.statusDone : l.taskDoneByPick(task.title),
              icon: Icon(
                done ? Icons.check_circle : Icons.person_add_alt,
                color: done ? scheme.primary : flag ?? muted,
              ),
              onPressed: canDisplayTickOff(task, doers)
                  ? () => finishTaskForSomebody(
                      context,
                      ref,
                      task,
                      doers,
                      undo: false,
                    )
                  : null,
            )
          : IconButton(
              tooltip: done ? l.taskReopen : l.taskMarkDone,
              icon: Icon(
                done ? Icons.check_circle : Icons.radio_button_unchecked,
                color: done ? scheme.primary : flag ?? muted,
              ),
              onPressed: canWrite
                  ? () => setTaskStatus(
                      context,
                      ref,
                      task,
                      done ? TaskStatus.open : TaskStatus.done,
                    )
                  : null,
              // A long press asks who did it, as the web app's person button.
              onLongPress:
                  canNameDoer(
                    task: task,
                    canWrite: canWrite,
                    members: members.values.toList(),
                  )
                  ? () => finishTaskForSomebody(
                      context,
                      ref,
                      task,
                      members.values.toList(),
                    )
                  : null,
            ),
      title: Text(
        task.title,
        style: done
            ? TextStyle(color: muted, decoration: TextDecoration.lineThrough)
            : null,
      ),
      subtitle: meta.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(spacing: 12, runSpacing: 2, children: meta),
            ),
      trailing: more == null
          ? assignees.isEmpty
                ? null
                : AvatarStack(members: assignees)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (assignees.isNotEmpty) AvatarStack(members: assignees),
                more!,
              ],
            ),
      onTap: () => context.push('/tasks/${task.id}'),
    );
  }
}

/// When the turn of a routine is, in place of a due date: waiting, today,
/// tomorrow or in so many days.
String routineTurnText(
  BuildContext context,
  TaskRow task, {
  required String today,
}) {
  final l = context.l10n;
  final left = routineDaysLeft(task, today: today) ?? 0;
  if (left < 0) return l.taskRoutineWaiting(-left);
  if (left > 1) return l.taskRoutineInDays(left);
  return left == 0 ? l.today : l.tomorrow;
}

/// Who did a routine last and when, or that nobody has yet.
String routineLastDoneText(BuildContext context, TaskRow task) {
  final l = context.l10n;
  final at = DateTime.tryParse(task.lastDoneAt ?? '')?.toLocal();
  if (at == null) return l.taskRoutineNeverDone;
  final day = historyDayLabel(context, at);
  return switch (task.lastDoneBy) {
    final name? => l.taskRoutineLastDone(day, name),
    null => l.taskRoutineLastDoneOn(day),
  };
}

/// What the line under a task says: when it is due, whether it is under
/// way, repeats, reminds the signed-in person ([reminder]), has subtasks,
/// its priority, who sees it, the lock, its tags and points. [withStatus]
/// leaves "In Bearbeitung" out where a column says it already.
List<Widget> _taskMeta(
  BuildContext context,
  TaskRow task,
  List<TaskRow> subtasks,
  String today, {
  bool withStatus = true,
  bool reminder = false,
  bool routineFacts = false,
}) {
  final scheme = Theme.of(context).colorScheme;
  final l = context.l10n;
  final done = task.status == TaskStatus.done;
  final muted = scheme.onSurfaceVariant;
  final due = task.dueDate;
  final overdue = isOverdueTask(task, today: today);
  final routine = task.isRoutine && !done;
  final flag = done ? null : priorityColor(scheme, task.priority);
  final subDone = subtasks.where((s) => s.status == TaskStatus.done).length;
  return <Widget>[
    // Only without a due date, as in the web app: the day it starts says
    // why the task was not there before.
    if (due == null && isPlannedTask(task, today: today))
      _Meta(
        icon: Icons.not_started_outlined,
        // The plain date: "Startet am Morgen" would read as a time of day.
        text: l.taskStartsOn(switch (parseDay(task.startDate)) {
          final day? => numericDate(day),
          null => task.startDate!,
        }),
        color: muted,
      ),
    if (due != null)
      _Meta(
        icon: Icons.event_outlined,
        text: [
          if (routine)
            routineTurnText(context, task, today: today)
          else
            formatDay(context, due),
          if (task.dueTime case final time?)
            clockOfText(time, context.l10n.localeName),
        ].join(', '),
        color: overdue ? scheme.error : muted,
      ),
    if (withStatus && task.status == TaskStatus.inProgress)
      _Meta(
        icon: Icons.timelapse,
        text: l.statusInProgress,
        color: scheme.primary,
      ),
    if (routine && routineFacts) ...[
      _Meta(
        icon: Icons.repeat,
        text: describeTaskRepeat(l, taskRepeatOf(task.recurrenceRule)),
        color: muted,
      ),
      _Meta(
        icon: Icons.history,
        text: routineLastDoneText(context, task),
        color: muted,
      ),
    ] else if (task.isRecurring)
      _Meta(icon: Icons.repeat, color: muted),
    // A done task reminds nobody; the server says so too once it knows.
    if (reminder && !done)
      _Meta(
        icon: Icons.notifications_outlined,
        color: muted,
        label: l.reminderBell,
      ),
    if (subtasks.isNotEmpty)
      _Meta(
        icon: Icons.checklist,
        text: l.subtaskProgress(subDone, subtasks.length),
        color: muted,
      ),
    if (flag != null)
      _Meta(
        icon: Icons.flag_outlined,
        text: priorityLabel(l, task.priority),
        color: flag,
      ),
    // Who sees it and who may change it, as the web app marks them.
    if (task.parentId == null && task.visibility != TaskVisibility.all)
      _Meta(
        icon: task.visibility == TaskVisibility.private
            ? Icons.visibility_off_outlined
            : Icons.group_outlined,
        text: taskVisibilityLabel(l, TaskVisibility.of(task.visibility)),
        color: muted,
      ),
    if (task.locked)
      _Meta(icon: Icons.lock_outline, text: l.taskLockedBadge, color: muted),
    // The first tag and how many more, as the web app's line shows them;
    // one named like the task's own priority would only repeat it.
    if (_shownTags(l, task) case [final first, ...final rest])
      _Meta(
        icon: Icons.sell_outlined,
        text: rest.isEmpty ? first : '$first ${l.taskTagsMore(rest.length)}',
        color: muted,
      ),
    // What finishing it earns; a finished task goes on saying so.
    if (task.points > 0 && task.parentId == null)
      _Meta(
        icon: Icons.emoji_events_outlined,
        text: l.rewardPoints(task.points),
        color: muted,
      ),
  ];
}

List<String> _shownTags(AppLocalizations l, TaskRow task) {
  final tags = decodeTags(task.tags);
  if (task.priority == 'none') return tags;
  final own = priorityLabel(l, task.priority).toLowerCase();
  return [
    for (final tag in tags)
      if (tag.trim().toLowerCase() != own) tag,
  ];
}

/// What [visibility] is called, one of [TaskVisibility.values].
String taskVisibilityLabel(AppLocalizations l, String visibility) =>
    switch (visibility) {
      TaskVisibility.assignees => l.taskVisibilityAssignees,
      TaskVisibility.private => l.taskVisibilityPrivate,
      _ => l.taskVisibilityAll,
    };

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, this.text, required this.color, this.label});

  final IconData icon;
  final String? text;
  final Color color;

  /// What a mark without [text] is called for a screen reader.
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color, semanticLabel: label),
        if (text != null) ...[
          const SizedBox(width: 4),
          Text(
            text!,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: color),
          ),
        ],
      ],
    );
  }
}

String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  if (parts.isEmpty) return '?';
  return parts.take(2).map((p) => p.characters.first.toUpperCase()).join();
}

class MemberAvatar extends StatelessWidget {
  const MemberAvatar({super.key, required this.member, this.radius = 14});

  final MemberRow member;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return MemberCircle(
      id: member.id,
      radius: radius,
      color: parseHexColor(member.avatarColor),
      child: Text(
        initialsOf(member.displayName),
        style: TextStyle(fontSize: radius * 0.8, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class AvatarStack extends StatelessWidget {
  const AvatarStack({super.key, required this.members});

  final List<MemberRow> members;

  @override
  Widget build(BuildContext context) {
    final shown = members.take(3).toList();
    return SizedBox(
      width: 28.0 + (shown.length - 1) * 18,
      height: 28,
      child: Stack(
        children: [
          for (final (index, member) in shown.indexed)
            Positioned(
              left: index * 18.0,
              child: MemberAvatar(member: member),
            ),
        ],
      ),
    );
  }
}

/// The tasks as the web app's board: Offen, In Bearbeitung and Erledigt,
/// one column a page as on a phone there, with the count in each tab.
class _TaskBoard extends StatefulWidget {
  const _TaskBoard({
    super.key,
    required this.tasks,
    required this.subtasks,
    required this.members,
    required this.canWrite,
    required this.today,
    required this.selecting,
    required this.selected,
    required this.onSelect,
    required this.onArchiveDone,
  });

  /// The top-level tasks the filters let through.
  final List<TaskRow> tasks;
  final Map<int, List<TaskRow>> subtasks;
  final Map<int, MemberRow> members;
  final bool canWrite;
  final String today;
  final bool selecting;
  final Set<int> selected;
  final ValueChanged<int> onSelect;
  final ValueChanged<List<TaskRow>> onArchiveDone;

  static const columns = [
    TaskStatus.open,
    TaskStatus.inProgress,
    TaskStatus.done,
  ];

  @override
  State<_TaskBoard> createState() => _TaskBoardState();
}

class _TaskBoardState extends State<_TaskBoard>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(
    length: _TaskBoard.columns.length,
    vsync: this,
  );

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final byStatus = {
      for (final status in _TaskBoard.columns) status: <TaskRow>[],
    };
    for (final task in widget.tasks) {
      (byStatus[task.status] ?? byStatus[TaskStatus.open]!).add(task);
    }
    byStatus[TaskStatus.open]!.sort(tasksByDueOn(widget.today));
    byStatus[TaskStatus.inProgress]!.sort(tasksByDueOn(widget.today));
    byStatus[TaskStatus.done]!.sort((a, b) => b.id.compareTo(a.id));
    String name(String status) => switch (status) {
      TaskStatus.inProgress => l.taskKanbanInProgress,
      TaskStatus.done => l.taskKanbanDone,
      _ => l.taskKanbanOpen,
    };

    return Column(
      children: [
        TabBar(
          controller: _tabs,
          tabs: [
            for (final status in _TaskBoard.columns)
              Tab(
                key: ValueKey('task board tab $status'),
                text: '${name(status)} ${byStatus[status]!.length}',
              ),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              for (final status in _TaskBoard.columns)
                _column(context, status, byStatus[status]!),
            ],
          ),
        ),
      ],
    );
  }

  Widget _column(BuildContext context, String status, List<TaskRow> tasks) {
    final l = context.l10n;
    final archive =
        status == TaskStatus.done &&
        tasks.isNotEmpty &&
        widget.canWrite &&
        !widget.selecting;
    return ListView(
      key: ValueKey('task board $status'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
      children: [
        if (archive)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              key: const ValueKey('task board archive done'),
              icon: const Icon(Icons.inventory_2_outlined),
              label: Text(l.taskKanbanArchiveDone),
              onPressed: () => widget.onArchiveDone(tasks),
            ),
          ),
        if (tasks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Text(
              l.noTasks,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        for (final task in tasks)
          _TaskCard(
            task: task,
            subtasks: widget.subtasks[task.id] ?? const [],
            members: widget.members,
            canWrite: widget.canWrite,
            today: widget.today,
            selecting: widget.selecting,
            selected: widget.selected.contains(task.id),
            onSelect: () => widget.onSelect(task.id),
          ),
      ],
    );
  }
}

/// One task on the board: title, the line of the list, who does it and,
/// for whoever may write, the step to the next column.
class _TaskCard extends ConsumerWidget {
  const _TaskCard({
    required this.task,
    required this.subtasks,
    required this.members,
    required this.canWrite,
    required this.today,
    required this.selecting,
    required this.selected,
    required this.onSelect,
  });

  final TaskRow task;
  final List<TaskRow> subtasks;
  final Map<int, MemberRow> members;
  final bool canWrite;
  final String today;
  final bool selecting;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final done = task.status == TaskStatus.done;
    final meta = _taskMeta(
      context,
      task,
      subtasks,
      today,
      withStatus: false,
      reminder: ref.watch(taskBellsProvider).value?.contains(task.id) ?? false,
    );
    final assignees = decodeIds(task.assigneeIds)
        .map((id) => members[id])
        .nonNulls
        .toList();
    final (next, verb, named, icon) = switch (task.status) {
      TaskStatus.open => (
        TaskStatus.inProgress,
        l.taskKanbanStart,
        l.taskKanbanToInProgressNamed(task.title),
        Icons.play_arrow_outlined,
      ),
      TaskStatus.inProgress => (
        TaskStatus.done,
        l.taskKanbanFinish,
        l.taskKanbanToDoneNamed(task.title),
        Icons.check,
      ),
      _ => (
        TaskStatus.open,
        l.taskReopen,
        l.taskKanbanToOpenNamed(task.title),
        Icons.replay,
      ),
    };

    return Card(
      key: ValueKey('task card ${task.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      color: selected ? scheme.secondaryContainer : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: selecting ? onSelect : () => context.push('/tasks/${task.id}'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      task.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: done ? scheme.onSurfaceVariant : null,
                        decoration: done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
                  if (selecting)
                    Checkbox(value: selected, onChanged: (_) => onSelect()),
                ],
              ),
              if (meta.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(spacing: 12, runSpacing: 2, children: meta),
                ),
              Row(
                children: [
                  if (assignees.isNotEmpty) AvatarStack(members: assignees),
                  const Spacer(),
                  if (canWrite && !selecting)
                    Semantics(
                      // Its own node, not merged into the card's: a screen
                      // reader reaches the card and the step apart.
                      container: true,
                      button: true,
                      label: named,
                      excludeSemantics: true,
                      child: TextButton.icon(
                        key: ValueKey('task card next ${task.id}'),
                        icon: Icon(icon),
                        label: Text(verb),
                        onPressed: () =>
                            setTaskStatus(context, ref, task, next),
                      ),
                    )
                  else if (ref.watch(isDisplayProvider) &&
                      canDisplayTickOff(task, ref.watch(displayDoersProvider)))
                    TextButton.icon(
                      key: ValueKey('task card display done ${task.id}'),
                      icon: const Icon(Icons.person_add_alt),
                      label: Text(l.taskDoneByMenuItem),
                      onPressed: () => finishTaskForSomebody(
                        context,
                        ref,
                        task,
                        ref.read(displayDoersProvider),
                        undo: false,
                      ),
                    )
                  else
                    const SizedBox(height: 40),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
