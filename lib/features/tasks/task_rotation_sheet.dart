import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/tasks/task_rotation.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// What the row of the form says about [rotation]: "Ohne Rotation", or the
/// mode with the people in their order. Who is no longer a member is
/// counted, without a name.
String describeTaskRotation(
  AppLocalizations l,
  TaskRotation rotation,
  List<MemberRow> members,
) {
  if (!rotation.isOn) return l.taskRotationNone;
  final names = [
    for (final id in rotation.pool)
      ?members.where((m) => m.id == id).firstOrNull?.displayName,
  ];
  // Somebody of the pool the household no longer lists as a member: the
  // row says that there is one more, without a name to give.
  final gone = rotation.pool.length - names.length;
  return l.taskRotationSummary(
    [...names, if (gone > 0) l.taskRotationGoneShort(gone)].join(', '),
  );
}

/// The fields of a rotation, as the web app has them: none or turns, and
/// the people in the order the series goes round. Pops the chosen
/// [TaskRotation]; a rotation needs two people at least.
class TaskRotationSheet extends StatefulWidget {
  const TaskRotationSheet({
    super.key,
    required this.rotation,
    required this.members,
  });

  final TaskRotation rotation;
  final List<MemberRow> members;

  @override
  State<TaskRotationSheet> createState() => _TaskRotationSheetState();
}

class _TaskRotationSheetState extends State<TaskRotationSheet> {
  late bool _on = widget.rotation.isOn;

  /// The members as the list shows them: those of the pool first, in its
  /// order, then the rest.
  late final List<MemberRow> _order = [
    for (final id in widget.rotation.pool)
      ?widget.members.where((m) => m.id == id).firstOrNull,
    ...widget.members.where((m) => !widget.rotation.pool.contains(m.id)),
  ];
  late final Set<int> _picked = {
    for (final m in _order)
      if (widget.rotation.pool.contains(m.id)) m.id,
  };

  /// How many of the pool the household no longer lists as members.
  late final int _gone = widget.rotation.pool
      .where((id) => !widget.members.any((m) => m.id == id))
      .length;

  List<int> get _pool => [
    for (final m in _order)
      if (_picked.contains(m.id)) m.id,
  ];

  /// Swaps the member at [index] with the next one picked in direction
  /// [step], so the order of the pool changes and the rest stays put.
  void _move(int index, int step) {
    var other = index + step;
    while (other >= 0 &&
        other < _order.length &&
        !_picked.contains(_order[other].id)) {
      other += step;
    }
    if (other < 0 || other >= _order.length) return;
    setState(() {
      final member = _order[index];
      _order[index] = _order[other];
      _order[other] = member;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final pool = _pool;
    final tooFew = _on && pool.length < 2;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.taskRotationLabel, style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(l.taskRotationNone)),
                ButtonSegment(
                  value: true,
                  label: Text(l.taskRotationRoundRobin),
                ),
              ],
              selected: {_on},
              onSelectionChanged: (chosen) =>
                  setState(() => _on = chosen.single),
            ),
            if (_on) ...[
              const SizedBox(height: 16),
              Text(l.taskRotationPeople, style: theme.textTheme.titleSmall),
              for (final (index, member) in _order.indexed)
                _member(l, index, member, pool),
              if (tooFew)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    l.taskRotationNeedsPool,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              if (_gone > 0)
                Padding(
                  key: const ValueKey('rotation gone'),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(l.taskRotationGone(_gone), style: muted),
                ),
              Text(l.taskRotationPoolHint, style: muted),
              const SizedBox(height: 4),
              Text(l.taskRotationAdvancesHint, style: muted),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: tooFew
                  ? null
                  : () => Navigator.pop(
                      context,
                      _on
                          ? TaskRotation(mode: roundRobin, pool: pool)
                          : TaskRotation.none,
                    ),
              child: Text(l.taskRepeatApply),
            ),
          ],
        ),
      ),
    );
  }

  Widget _member(
    AppLocalizations l,
    int index,
    MemberRow member,
    List<int> pool,
  ) {
    final picked = _picked.contains(member.id);
    final place = pool.indexOf(member.id);
    final full = !picked && pool.length >= maxTaskRotationPool;
    // An arrow that does nothing steps well back, so that it is told
    // from one that moves.
    final locked = Theme.of(context).colorScheme.onSurface
        .withValues(alpha: 0.15);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Checkbox(
        value: picked,
        onChanged: full
            ? null
            : (value) => setState(() {
                if (value ?? false) {
                  _picked.add(member.id);
                } else {
                  _picked.remove(member.id);
                }
              }),
      ),
      title: Text(member.displayName),
      onTap: full
          ? null
          : () => setState(() {
              if (!_picked.remove(member.id)) _picked.add(member.id);
            }),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_up),
            disabledColor: locked,
            tooltip: l.taskRotationMoveUp(member.displayName),
            onPressed: picked && place > 0 ? () => _move(index, -1) : null,
          ),
          IconButton(
            icon: const Icon(Icons.keyboard_arrow_down),
            disabledColor: locked,
            tooltip: l.taskRotationMoveDown(member.displayName),
            onPressed: picked && place < pool.length - 1
                ? () => _move(index, 1)
                : null,
          ),
        ],
      ),
    );
  }
}
