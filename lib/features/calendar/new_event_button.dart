import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/calendar/event_scope.dart';
import '../../core/widgets/common.dart';

/// "New appointment", as the calendar and "Today" show it: opens the form
/// at [day] (`YYYY-MM-DD`). `null` where the account may not write the
/// calendar, or nobody is signed in.
Widget? newEventButton(BuildContext context, Session? session, String day) {
  if (session == null ||
      !session.canRead('calendar') ||
      !session.canWrite('calendar')) {
    return null;
  }
  return FloatingActionButton.extended(
    onPressed: () => context.push(newEventRoute(day)),
    icon: const Icon(Icons.add),
    label: Text(context.l10n.eventNew),
  );
}
