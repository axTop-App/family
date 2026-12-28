import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../core/budget/budget.dart';
import '../../core/inventory/inventory.dart';
import '../../core/widgets/common.dart';
import '../budget/budget_entry_sheet.dart';
import '../budget/budget_providers.dart';
import 'inventory_providers.dart';

/// What a booking can be for a thing, in the order of the web app.
const inventoryBookingRoles = [
  'purchase',
  'refund',
  'instalment',
  'maintenance',
  'accessory',
];

/// Lets the person choose a booked entry of the budget, month by month,
/// starting at [month] (`YYYY-MM`); `null` where they leave without one.
Future<BudgetEntry?> pickInventoryBooking(
  BuildContext context, {
  required String month,
}) => showModalBottomSheet<BudgetEntry>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => InventoryBookingPicker(month: month),
);

/// What the chosen booking is for the thing; `null` where the person
/// leaves without choosing.
Future<String?> pickInventoryBookingRole(BuildContext context) =>
    showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final l = context.l10n;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  l.inventoryBookingRole,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              for (final role in inventoryBookingRoles)
                ListTile(
                  title: Text(inventoryRoleName(l, role)),
                  onTap: () => Navigator.of(context).pop(role),
                ),
            ],
          ),
        );
      },
    );

/// Shows the entry of the budget [booking] names, as the budget does. The
/// device holds the running month; another one is read.
Future<void> openInventoryBooking(
  BuildContext context,
  WidgetRef ref,
  InventoryBooking booking,
) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final day = booking.day;
  if (day == null) return;
  final month = '${day.year}-${day.month.toString().padLeft(2, '0')}';
  BudgetEntry? entry;
  try {
    entry = await findBudgetEntry(ref, booking.entryId, month);
  } on Object catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text(budgetFailureText(l, error))),
    );
    return;
  }
  if (!context.mounted) return;
  if (entry == null) {
    messenger.showSnackBar(SnackBar(content: Text(l.budgetWriteGone)));
    return;
  }
  await showBudgetEntrySheet(context, entry);
}

/// The booked entries of one month to choose from.
class InventoryBookingPicker extends ConsumerStatefulWidget {
  const InventoryBookingPicker({super.key, required this.month});

  /// `YYYY-MM` to start at.
  final String month;

  @override
  ConsumerState<InventoryBookingPicker> createState() =>
      _InventoryBookingPickerState();
}

class _InventoryBookingPickerState
    extends ConsumerState<InventoryBookingPicker> {
  late String _month = widget.month;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final found = ref.watch(budgetLinkableProvider(_month));
    final label = DateFormat(
      'MMMM y',
      l.localeName,
    ).format(budgetMonthStart(_month));
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                l.inventoryBookingPick,
                style: theme.textTheme.titleLarge,
              ),
            ),
            Row(
              children: [
                IconButton(
                  tooltip: l.budgetPreviousMonth,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () =>
                      setState(() => _month = budgetMonthShift(_month, -1)),
                ),
                Expanded(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: l.budgetNextMonth,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () =>
                      setState(() => _month = budgetMonthShift(_month, 1)),
                ),
              ],
            ),
            Expanded(
              child: switch (found) {
                AsyncData(:final value) when value.isEmpty => Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(l.inventoryBookingNone),
                ),
                AsyncData(:final value) => ListView(
                  children: [
                    for (final entry in value)
                      BudgetEntryTile(
                        entry: entry,
                        onTap: () => Navigator.of(context).pop(entry),
                      ),
                  ],
                ),
                AsyncError(:final error) => Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        // Linking takes a connection anyway: the month the
                        // device holds is no help here.
                        budgetFailureOf(error) == BudgetFailure.offline
                            ? l.inventoryBookingOffline
                            : budgetFailureText(l, error),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonal(
                        onPressed: () =>
                            ref.invalidate(budgetLinkableProvider(_month)),
                        child: Text(l.retry),
                      ),
                    ],
                  ),
                ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ],
        ),
      ),
    );
  }
}
