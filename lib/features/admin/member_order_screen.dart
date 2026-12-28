import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/areas/area_providers.dart';
import '../../core/db/database.dart';
import '../../core/members/member_order.dart';
import '../../core/members/member_pictures.dart';
import '../../core/widgets/common.dart';
import '../tasks/tasks_screen.dart' show MemberAvatar;
import 'account_action.dart';

/// The one order of the household's members; an admin drags it with the
/// administration.
class MemberOrderScreen extends ConsumerStatefulWidget {
  const MemberOrderScreen({super.key});

  @override
  ConsumerState<MemberOrderScreen> createState() => _MemberOrderScreenState();
}

class _MemberOrderScreenState extends ConsumerState<MemberOrderScreen> {
  /// The order being saved; the list keeps it until the server answered.
  List<Map<String, dynamic>>? _saving;

  @override
  void initState() {
    super.initState();
    // Someone may have joined since the device last read the members.
    unawaited(
      ref.read(memberOrderProvider).refresh().catchError((Object _) {}),
    );
  }

  Future<void> _move(
    List<Map<String, dynamic>> members,
    int from,
    int to,
  ) async {
    if (_saving != null || from == to) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final next = [...members];
    next.insert(to, next.removeAt(from));
    setState(() => _saving = next);
    void say(String text) => messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
    try {
      final saved = await withAdministration(
        ref,
        l,
        () => ref.read(memberOrderProvider).save([
          for (final member in next) member['id'] as int,
        ]),
      );
      if (saved == false && mounted) say(l.memberOrderChanged);
    } on AccountException catch (e) {
      if (mounted) {
        say(
          adminErrorText(
            l,
            e,
            ref.read(adminUnlockProvider).stage,
            signedOut: l.memberOrderNeedsAdmin,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final rows = ref.watch(areaRowsProvider(membersArea)).value ?? const [];
    final members =
        _saving ??
        inMemberOrder([
          for (final row in rows)
            if (row['id'] is int) row,
        ]);
    final orderable = members.length > 1;
    return Scaffold(
      appBar: AppBar(title: Text(l.memberOrderTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            orderable ? l.memberOrderHint : l.memberOrderSingle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          if (members.isNotEmpty)
            Card(
              clipBehavior: Clip.antiAlias,
              child: ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                onReorderItem: (from, to) => _move(members, from, to),
                children: [
                  for (final (position, member) in members.indexed)
                    ListTile(
                      key: ValueKey(member['id']),
                      leading: MemberAvatar(
                        radius: 18,
                        member: MemberRow(
                          id: member['id'] as int,
                          displayName: '${member['display_name'] ?? ''}',
                          avatarColor:
                              member['avatar_color'] as String? ?? '#6C3AED',
                        ),
                      ),
                      title: Text('${member['display_name'] ?? ''}'),
                      trailing: !orderable || _saving != null
                          ? null
                          : ReorderableDragStartListener(
                              index: position,
                              child: Icon(
                                Icons.drag_handle,
                                semanticLabel: l.memberOrderHandle(
                                  '${member['display_name'] ?? ''}',
                                ),
                              ),
                            ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
