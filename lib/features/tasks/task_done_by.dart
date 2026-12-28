import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/displays/display_people.dart';
import '../../core/providers.dart';
import '../../l10n/app_localizations.dart';
import 'tasks_repository.dart';
import 'tasks_screen.dart' show MemberAvatar, membersProvider;

/// How long „Erledigt von Ben.“ offers to take it back, as in the web app.
const taskDoneByUndoTime = Duration(seconds: 5);

/// Whether a task may be ticked off for somebody else: with the right to
/// write tasks, while it is not done, and once there are two members to
/// choose from (with one there is nothing to ask). As in the web app, also on
/// a locked task, whose status everybody may set.
bool canNameDoer({
  required TaskRow task,
  required bool canWrite,
  required List<MemberRow> members,
}) => canWrite && task.status != TaskStatus.done && members.length >= 2;

/// The members a wall display may tick off tasks for, in the household's
/// order.
final displayDoersProvider = Provider<List<MemberRow>>((ref) {
  final members = ref.watch(membersProvider).value ?? const <MemberRow>[];
  final may = ref.watch(displayPeopleProvider).tickOff;
  return [
    for (final member in members)
      if (may.contains(member.id)) member,
  ];
});

/// Whether a wall display offers to tick [task] off: it is not done and
/// somebody may. A display cannot open a task again; the server refuses.
bool canDisplayTickOff(TaskRow task, List<MemberRow> doers) =>
    task.status != TaskStatus.done && doers.isNotEmpty;

/// Asks who did [task]; the person chosen, or `null`.
Future<MemberRow?> pickTaskDoer(
  BuildContext context,
  TaskRow task,
  List<MemberRow> members,
) => showModalBottomSheet<MemberRow>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => _DoerSheet(title: task.title, members: members),
);

/// Asks who did [task] and ticks it off for them, with „Erledigt von Ben.“
/// and a way back. A wall display gets no way back: it may not open a task
/// again.
Future<void> finishTaskForSomebody(
  BuildContext context,
  WidgetRef ref,
  TaskRow task,
  List<MemberRow> members, {
  bool undo = true,
}) async {
  final person = await pickTaskDoer(context, task, members);
  if (person == null || !context.mounted) return;
  final repository = ref.read(tasksRepositoryProvider);
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  await repository.setStatus(task.id, TaskStatus.done, doneBy: person.id);
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(l.taskDoneByToast(person.displayName)),
        persist: false,
        duration: taskDoneByUndoTime,
        action: undo
            ? SnackBarAction(
                label: l.undo,
                onPressed: () => repository.setStatus(task.id, task.status),
              )
            : null,
      ),
    );
}

class _DoerSheet extends StatelessWidget {
  const _DoerSheet({required this.title, required this.members});

  final String title;
  final List<MemberRow> members;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                l.taskDoneByPick(title),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final member in members)
              ListTile(
                leading: MemberAvatar(member: member),
                title: Text(member.displayName),
                onTap: () => Navigator.of(context).pop(member),
              ),
          ],
        ),
      ),
    );
  }
}
