import 'package:material_ui/material_ui.dart';

import '../../core/calendar/event_scope.dart';
import '../../core/widgets/common.dart';

/// Asks how far a change to an occurrence of a series reaches: only this
/// appointment, this and all following, or all of the series. `null` when
/// the person backed out.
Future<EventScope?> askEventScope(
  BuildContext context, {
  required bool deleting,
}) {
  return showModalBottomSheet<EventScope>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final l = context.l10n;
      final theme = Theme.of(context);
      Widget option(EventScope scope, IconData icon) => ListTile(
        leading: Icon(icon),
        title: Text(l.eventScope(scope.name)),
        onTap: () => Navigator.of(context).pop(scope),
      );
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                deleting ? l.eventScopeDeleteTitle : l.eventScopeEditTitle,
                style: theme.textTheme.titleMedium,
              ),
            ),
            option(EventScope.thisOnly, Icons.event_outlined),
            option(EventScope.following, Icons.arrow_forward),
            option(EventScope.all, Icons.repeat),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
}
