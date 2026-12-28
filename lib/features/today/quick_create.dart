import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/area_order.dart';
import '../../core/auth/session.dart';
import '../../core/calendar/event_scope.dart' show newEventRoute;
import '../../core/look/area_look.dart';
import '../../core/reminders/reminder_origins.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/icon_tile.dart';
import '../calendar/new_event_button.dart';
import '../shopping/shopping_lists_screen.dart' show shoppingListsProvider;

/// What "Today" lets somebody make from where they stand.
enum QuickCreate { task, event, shopping, note }

/// What [session] may make: each only with the right to write its area,
/// the appointment also only with the calendar to read, as its own button
/// has it.
List<QuickCreate> quickCreateChoices(Session? session) => [
  if (session != null) ...[
    if (session.canWrite('tasks')) QuickCreate.task,
    if (session.canRead('calendar') && session.canWrite('calendar'))
      QuickCreate.event,
    if (session.canWrite('shopping')) QuickCreate.shopping,
    if (session.canWrite('notes')) QuickCreate.note,
  ],
];

/// The button of "Today" for something new, as the web app's quick add:
/// task, appointment, shopping item, note. With one choice alone it is
/// that one's button; without any there is none.
Widget? quickCreateButton(
  BuildContext context,
  WidgetRef ref,
  Session? session,
  String day,
) {
  final choices = quickCreateChoices(session);
  if (choices.isEmpty) return null;
  if (choices.length == 1 && choices.single == QuickCreate.event) {
    return newEventButton(context, session, day);
  }
  final l = context.l10n;

  void open(QuickCreate choice) {
    switch (choice) {
      case QuickCreate.task:
        context.push('/tasks/new');
      case QuickCreate.event:
        context.push(newEventRoute(day));
      case QuickCreate.note:
        context.push('/more/notes/new');
      case QuickCreate.shopping:
        // The list has the field for a new item at its top; with several
        // lists the person picks one first.
        final lists = ref.read(shoppingListsProvider).value ?? const [];
        if (lists.length == 1) {
          context.push('/shopping/${lists.single.list.id}');
        } else {
          context.go('/shopping');
        }
    }
  }

  return FloatingActionButton.extended(
    key: const ValueKey('quick create'),
    icon: const Icon(Icons.add),
    label: Text(l.quickCreate),
    onPressed: () async {
      final choice = await showModalBottomSheet<QuickCreate>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l.quickCreateTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              for (final choice in choices)
                ListTile(
                  key: ValueKey('quick ${choice.name}'),
                  leading: _tile(context, switch (choice) {
                    QuickCreate.task => WebArea.tasks,
                    QuickCreate.event => WebArea.calendar,
                    QuickCreate.shopping => WebArea.shopping,
                    QuickCreate.note => WebArea.notes,
                  }),
                  title: Text(switch (choice) {
                    QuickCreate.task => l.quickCreateTask,
                    QuickCreate.event => l.quickCreateEvent,
                    QuickCreate.shopping => l.quickCreateShopping,
                    QuickCreate.note => l.quickCreateNote,
                  }),
                  onTap: () => Navigator.of(context).pop(choice),
                ),
            ],
          ),
        ),
      );
      if (choice != null && context.mounted) open(choice);
    },
  );
}

/// The icon of [area] in its colour, as "More" shows it.
Widget _tile(BuildContext context, WebArea area) =>
    IconTile(areaIcon(area), color: areaColor(context, areaName(area)));
