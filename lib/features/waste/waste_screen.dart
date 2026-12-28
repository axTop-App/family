import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/providers.dart';
import '../../core/reminders/area_reminder_providers.dart';
import '../../core/reminders/area_reminder_settings.dart';
import '../../core/time/household_time.dart';
import '../../core/waste/waste_held.dart';
import '../../core/waste/waste_pickups.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'waste_pickup_sheets.dart';
import 'waste_providers.dart';
import 'waste_reminder_sheet.dart';
import 'waste_types_screen.dart' show wasteTypeIcon;
import '../../core/look/clock.dart';

/// How far away a collection is: "heute", "morgen", "in 3 Tagen".
String wasteDistance(AppLocalizations l, int days) => switch (days) {
  0 => l.today,
  1 => l.tomorrow,
  _ => l.wasteInDays(days),
};

/// The next collection of all, for the line under "More"; `null` where
/// none is known.
final nextWastePickupProvider = Provider<({WastePickupDay pickup, int days})?>((
  ref,
) {
  final held = ref.watch(wasteHeldProvider) ?? WasteHeld.empty;
  final today = householdToday(ref.watch(householdZoneProvider).value);
  final coming = held.coming(today);
  if (coming.isEmpty) return null;
  return (pickup: coming.first, days: coming.first.daysFrom(today));
});

/// The collections of the coming months: the next of every kind, then all
/// of them by day.
class WasteScreen extends ConsumerWidget {
  const WasteScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final zone = ref.watch(householdZoneProvider).value;
    final mayWrite =
        ref.watch(authProvider).value?.canWrite(wasteArea) ?? false;
    final writer = ref.watch(wasteWriterProvider);
    return AreaScaffold(
      module: wasteArea,
      title: l.moduleWaste,
      menu: [
        (
          label: l.wasteTypesTitle,
          onTap: () => context.push('/more/waste/types'),
        ),
        (
          label: l.wasteSourcesTitle,
          onTap: () => context.push('/more/waste/sources'),
        ),
      ],
      builder: (context) => WasteList(
        held: ref.watch(wasteHeldProvider) ?? WasteHeld.empty,
        today: householdToday(zone),
        // Only who may write the area may change its collections.
        actions: !mayWrite || writer == null
            ? null
            : WasteActions(
                move: writer.move,
                skip: writer.skip,
                reset: writer.reset,
                addPickup: (draft, key) => writer.addPickup(draft, key: key),
                loadPickup: writer.loadPickup,
                updatePickup: writer.updatePickup,
                deletePickup: writer.deletePickup,
              ),
        // Only who may write the area may set its reminders.
        onSetting: ref.watch(authProvider).value?.canWrite(wasteArea) ?? false
            ? (setting) {
                final writer = ref.read(reminderSettingsWriterProvider);
                if (writer == null) return;
                showWasteReminderSheet(
                  context,
                  setting: setting,
                  save: writer.setWaste,
                );
              }
            : null,
      ),
    );
  }
}

/// The content of the page: what is coming of [held], seen from [today].
class WasteList extends StatelessWidget {
  const WasteList({
    super.key,
    required this.held,
    required this.today,
    this.onSetting,
    this.actions,
  });

  /// What the device holds of the collection.
  final WasteHeld held;
  final DateTime today;

  /// Moves, skips and enters collections; `null` where the account may
  /// not change them.
  final WasteActions? actions;

  void _say(BuildContext context, String message, {VoidCallback? undo}) {
    final l = context.l10n;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: undo == null
              ? null
              : SnackBarAction(label: l.undo, onPressed: undo),
        ),
      );
  }

  /// Opens the sheet for a collection entered for one day: a new one, or
  /// the one named [id].
  Future<void> _oneOff(BuildContext context, {int? id, String? name}) async {
    final actions = this.actions;
    if (actions == null) return;
    final l = context.l10n;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => OneOffPickupSheet(
        types: held.types,
        today: today,
        actions: actions,
        editing: id,
        editingName: name,
      ),
    );
    if (saved == true && context.mounted) _say(context, l.wasteOneOffSaved);
  }

  /// Opens the sheet of [pickup] and says what became of it.
  Future<void> _open(BuildContext context, WastePickupDay pickup) async {
    final actions = this.actions;
    if (actions == null) return;
    final l = context.l10n;
    final done = await showModalBottomSheet<PickupDone>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) =>
          WastePickupSheet(pickup: pickup, today: today, actions: actions),
    );
    if (done == null || !context.mounted) return;
    final origin = done.origin;
    // Taking a step back: the collection goes onto the day of its rhythm.
    Future<void> back() async {
      final failure = await actions.reset(
        origin.scheduleId!,
        origin.originalDay!,
      );
      if (failure != null && context.mounted) {
        _say(context, wasteFailureText(l, failure));
      }
    }

    switch (done.step) {
      case PickupStep.moved:
        _say(context, l.wasteMoved, undo: back);
      case PickupStep.skipped:
        _say(context, l.wasteSkipped, undo: back);
      case PickupStep.reset:
        _say(context, l.wasteResetDone);
      case PickupStep.deleted:
        _say(context, l.wasteOneOffDeleted);
      case PickupStep.edit:
        await _oneOff(context, id: origin.pickupId, name: pickup.name);
    }
  }

  /// Somebody tapped the reminder of a kind of waste; `null` where the
  /// account may not change it.
  final void Function(WasteReminderSetting setting)? onSetting;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final coming = held.coming(today);
    final settings = held.reminders;
    final colors = held.colors;
    final reminders = <Widget>[
      if (settings.isNotEmpty) SectionHeader(l.wasteRemindersTitle),
      for (final setting in settings)
        ListTile(
          leading: Icon(
            setting.enabled
                ? Icons.notifications_active_outlined
                : Icons.notifications_off_outlined,
            color: parseHexColor(
              colors[setting.typeId] ?? '',
              fallback: Theme.of(context).colorScheme.primary,
            ),
          ),
          title: Text(setting.name),
          subtitle: Text(wasteReminderText(l, setting)),
          trailing: onSetting == null ? null : const Icon(Icons.chevron_right),
          onTap: onSetting == null ? null : () => onSetting!(setting),
        ),
    ];
    // A collection can be entered where there is a kind to enter it for.
    final add = actions == null || held.types.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: () => _oneOff(context),
                icon: const Icon(Icons.add),
                label: Text(l.wastePickupAdd),
              ),
            ),
          );
    if (coming.isEmpty && reminders.isNotEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 32),
        children: [?add, ...reminders],
      );
    }
    if (coming.isEmpty) {
      return AreaEmpty(
        icon: Icons.delete_outline,
        title: l.wasteEmptyTitle,
        description: l.wasteEmptyBody,
      );
    }
    final next = nextPerType(coming);
    final month = DateFormat.yMMMM(l.localeName);
    final onTap = actions == null
        ? null
        : (WastePickupDay pickup) => _open(context, pickup);
    final children = <Widget>[
      ?add,
      SectionHeader(l.wasteNextTitle),
      for (final pickup in next)
        _PickupLine(
          pickup: pickup,
          title: pickup.name,
          detail: _day(l, pickup.day),
          trailing: wasteDistance(l, pickup.daysFrom(today)),
          onTap: onTap,
        ),
      ...reminders,
      SectionHeader(l.wasteAllTitle),
    ];
    String? shown;
    for (final pickup in coming) {
      final name = month.format(pickup.day);
      if (name != shown) {
        shown = name;
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Text(name, style: Theme.of(context).textTheme.labelLarge),
          ),
        );
      }
      final movedFrom = pickup.movedFrom;
      children.add(
        _PickupLine(
          pickup: pickup,
          title: _day(l, pickup.day),
          detail: movedFrom == null
              ? pickup.name
              : '${pickup.name} · '
                    '${l.wasteMovedFrom(numericDayMonth(movedFrom))}',
          onTap: onTap,
        ),
      );
    }
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 32),
      children: children,
    );
  }

  static String _day(AppLocalizations l, DateTime day) =>
      DateFormat.MMMEd(l.localeName).format(day);
}

class _PickupLine extends StatelessWidget {
  const _PickupLine({
    required this.pickup,
    required this.title,
    required this.detail,
    this.trailing,
    this.onTap,
  });

  final WastePickupDay pickup;
  final String title;
  final String detail;
  final String? trailing;

  /// Opens the collection; `null` where the account may not change it.
  final void Function(WastePickupDay pickup)? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = parseHexColor(
      pickup.color ?? '',
      fallback: theme.colorScheme.primary,
    );
    final trailing = this.trailing;
    return ListTile(
      // The icon and the colour of the kind, as in the web app.
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        child: wasteTypeIcon(pickup.icon, color),
      ),
      title: Text(title),
      subtitle: Text(detail),
      trailing: trailing == null
          ? null
          : Text(trailing, style: theme.textTheme.bodyMedium),
      onTap: onTap == null ? null : () => onTap!(pickup),
    );
  }
}
