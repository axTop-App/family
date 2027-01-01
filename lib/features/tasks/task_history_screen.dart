import 'dart:async';

import 'package:clock/clock.dart' as system;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/tasks/task_filter.dart';
import '../../core/tasks/task_history.dart';
import '../../core/widgets/common.dart';
import 'task_history_view.dart';
import 'task_stats_section.dart';
import 'tasks_repository.dart';
import 'tasks_screen.dart' show allTasksProvider, membersProvider;

/// Who did which task when, by day, for everyone or one person; read from
/// the server page by page.
class TaskHistoryScreen extends ConsumerStatefulWidget {
  const TaskHistoryScreen({super.key, this.selection = const TaskSelection()});

  /// What the list of tasks shows; the three numbers count that.
  final TaskSelection selection;

  @override
  ConsumerState<TaskHistoryScreen> createState() => _TaskHistoryScreenState();
}

class _TaskHistoryScreenState extends ConsumerState<TaskHistoryScreen> {
  int? _person;
  var _entries = const <TaskCompletion>[];
  TaskHistoryCursor? _next;
  var _hasMore = false;
  var _loading = true;
  var _loadingMore = false;
  TaskHistoryException? _error;

  /// Counts the reads, so an answer to an earlier filter does not land
  /// under a later one.
  var _read = 0;

  /// How many days the chart shows, and the days; `null` until they are
  /// read, or where the server does not count them.
  var _range = 30;
  List<TaskDayCount>? _days;
  var _counted = false;
  var _statsFailed = false;
  var _statsRead = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_loadStats());
  }

  Future<void> _reload() => Future.wait([_load(), _loadStats()]);

  /// Only the latest range asked for is shown.
  Future<void> _loadStats() async {
    final read = ++_statsRead;
    setState(() => _statsFailed = false);
    try {
      final days = await ref.read(taskHistoryProvider).perDay(_range);
      if (!mounted || read != _statsRead) return;
      setState(() {
        _days = days;
        _counted = days != null;
      });
    } on TaskHistoryException {
      if (!mounted || read != _statsRead) return;
      setState(() {
        _days = null;
        _statsFailed = true;
      });
    }
  }

  void _chooseRange(int range) {
    if (range == _range) return;
    setState(() {
      _range = range;
      _days = null;
    });
    unawaited(_loadStats());
  }

  Widget _stats() {
    final me = ref.watch(authProvider).value?.account.user.id;
    final today = dayKey(system.clock.now());
    final selection = widget.selection.anyStatus;
    final counted = [
      for (final task in ref.watch(allTasksProvider).value ?? const <TaskRow>[])
        // The server counts no routines: every turn done would be one more.
        if (!task.isRoutine && selection.matches(task, today: today, me: me))
          task.status,
    ];
    int of(String status) => counted.where((s) => s == status).length;
    return TaskStatsSection(
      counts: (
        open: of(TaskStatus.open),
        inProgress: of(TaskStatus.inProgress),
        done: of(TaskStatus.done),
      ),
      filtered: selection.narrows,
      days: _days,
      range: _range,
      failed: _statsFailed,
      onRange: _chooseRange,
      onRetry: _loadStats,
    );
  }

  Future<void> _load() async {
    final read = ++_read;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref.read(taskHistoryProvider).page(person: _person);
      if (!mounted || read != _read) return;
      setState(() {
        _entries = page.entries;
        _hasMore = page.hasMore;
        _next = page.cursor;
      });
    } on TaskHistoryException catch (e) {
      if (!mounted || read != _read) return;
      setState(() {
        _error = e;
        _entries = const [];
        _hasMore = false;
      });
    } finally {
      if (mounted && read == _read) setState(() => _loading = false);
    }
  }

  Future<void> _more() async {
    final after = _next;
    if (after == null || _loadingMore) return;
    final read = _read;
    setState(() => _loadingMore = true);
    try {
      final page = await ref
          .read(taskHistoryProvider)
          .page(person: _person, after: after);
      if (!mounted || read != _read) return;
      setState(() {
        _entries = [..._entries, ...page.entries];
        _hasMore = page.hasMore;
        _next = page.cursor;
      });
    } on TaskHistoryException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.failure == TaskHistoryFailure.offline
                ? context.l10n.adminErrorOffline
                : context.l10n.taskHistoryLoadError,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _choose(int? person) {
    if (person == _person) return;
    setState(() => _person = person);
    unawaited(_load());
  }

  /// Opens the task when the device knows it; one in the archive or
  /// deleted opens nothing.
  Future<void> _open(TaskCompletion entry) async {
    final serverId = entry.taskId;
    if (serverId == null) return;
    final db = ref.read(databaseProvider);
    final task = await (db.select(
      db.tasks,
    )..where((t) => t.serverId.equals(serverId))).getSingleOrNull();
    if (task != null && mounted) unawaited(context.push('/tasks/${task.id}'));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final members = ref.watch(membersProvider).value ?? const <MemberRow>[];
    final byId = {for (final m in members) m.id: m};
    // Where nothing can be read at all, the history says so once.
    final stats = _counted || _statsFailed ? _stats() : null;

    final Widget body;
    if (_loading && _entries.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = ScrollableFill(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EmptyState(
              icon: Icons.cloud_off_outlined,
              title: l.taskHistoryLoadError,
              description: _error!.failure == TaskHistoryFailure.offline
                  ? l.adminErrorOffline
                  : l.taskLoadErrorHint,
            ),
            OutlinedButton(onPressed: _reload, child: Text(l.retry)),
          ],
        ),
      );
    } else if (_entries.isEmpty) {
      final empty = EmptyState(
        icon: Icons.history,
        title: _person == null ? l.taskHistoryEmpty : l.taskHistoryEmptyPerson,
        description: _person == null
            ? '${l.taskHistoryEmptyDescription}\n\n${l.taskHistoryEmptyHint}'
            : l.taskHistoryEmptyDescription,
      );
      body = stats == null
          ? ScrollableFill(child: empty)
          : ListView(children: [stats, empty]);
    } else {
      final days = completionsByDay(_entries);
      body = ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          ?stats,
          for (final (day, entries) in days) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: SectionHeader(
                historyDayLabel(context, day),
                trailing: Text('${entries.length}'),
              ),
            ),
            for (final entry in entries)
              CompletionTile(
                entry: entry,
                member: byId[entry.personId],
                onTap: () => _open(entry),
              ),
          ],
          if (_hasMore)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: _loadingMore
                    ? const CircularProgressIndicator()
                    : OutlinedButton(
                        onPressed: _more,
                        child: Text(l.taskHistoryLoadMore),
                      ),
              ),
            ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.taskHistoryTitle)),
      body: Column(
        children: [
          // A household of one has nobody to tell apart.
          if (members.length > 1)
            SizedBox(
              height: 56,
              child: Semantics(
                label: l.taskHistoryPerson,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  children: [
                    ChoiceChip(
                      label: Text(l.filterAll),
                      selected: _person == null,
                      onSelected: (_) => _choose(null),
                    ),
                    for (final member in members) ...[
                      const SizedBox(width: 8),
                      ChoiceChip(
                        avatar: MemberAvatarSmall(member: member),
                        label: Text(member.displayName),
                        selected: _person == member.id,
                        onSelected: (_) => _choose(member.id),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          Expanded(
            child: RefreshIndicator(onRefresh: _reload, child: body),
          ),
        ],
      ),
    );
  }
}

/// The picture of a member inside a chip.
class MemberAvatarSmall extends StatelessWidget {
  const MemberAvatarSmall({super.key, required this.member});

  final MemberRow member;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    backgroundColor: parseHexColor(member.avatarColor),
    foregroundColor: inkOn(parseHexColor(member.avatarColor)),
    child: Text(
      member.displayName.isEmpty ? '?' : member.displayName.characters.first,
      style: const TextStyle(fontSize: 11),
    ),
  );
}
