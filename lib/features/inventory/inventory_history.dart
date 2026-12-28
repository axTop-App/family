import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/inventory/inventory.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/trend_chart.dart';
import '../../l10n/app_localizations.dart';
import 'inventory_providers.dart';
import '../../core/look/clock.dart' show numberLocale;

const _inset = EdgeInsets.symmetric(horizontal: 20);

/// The documents attached to a thing, each by its name. One the device
/// holds opens. Where the account may attach receipts, the section also
/// stands empty, with what to attach and the button for it.
class InventoryReceipts extends StatelessWidget {
  const InventoryReceipts({
    super.key,
    required this.receipts,
    this.held = const {},
    this.onOpen,
    this.onAdd,
    this.onDetach,
    this.busy = false,
    this.hint,
  });

  final List<InventoryReceipt> receipts;

  /// What the empty section suggests to attach; what a thing has unless
  /// said otherwise.
  final String? hint;

  /// The documents among them that the device holds.
  final Set<int> held;

  /// Opens the document of that number; `null` where documents do not open.
  final void Function(int document)? onOpen;

  /// Attaches a receipt; `null` where the account may not.
  final VoidCallback? onAdd;

  /// Detaches the receipt; `null` where the account may not.
  final void Function(InventoryReceipt receipt)? onDetach;

  /// A receipt is being attached or detached: the buttons rest.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final open = onOpen;
    final add = onAdd;
    final detach = onDetach;
    if (receipts.isEmpty && add == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l.inventoryReceiptsTitle),
        if (busy) const LinearProgressIndicator(),
        if (receipts.isEmpty)
          Padding(
            padding: _inset,
            child: Text(
              hint ?? l.inventoryReceiptsHint,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        for (final receipt in receipts)
          ListTile(
            dense: true,
            contentPadding: detach == null
                ? _inset
                : const EdgeInsets.only(left: 20, right: 8),
            leading: const Icon(Icons.attach_file),
            title: Text(receipt.name.isEmpty ? '–' : receipt.name),
            trailing: detach != null
                ? IconButton(
                    tooltip: l.inventoryReceiptDetach,
                    icon: const Icon(Icons.link_off),
                    onPressed: busy ? null : () => detach(receipt),
                  )
                : open != null && held.contains(receipt.documentId)
                ? const Icon(Icons.chevron_right)
                : null,
            onTap: open != null && held.contains(receipt.documentId)
                ? () => open(receipt.documentId)
                : null,
          ),
        if (add != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: busy ? null : add,
                icon: const Icon(Icons.add),
                label: Text(l.inventoryReceiptAdd),
              ),
            ),
          ),
      ],
    );
  }
}

/// The bookings of the budget linked to a thing.
class InventoryBookings extends StatelessWidget {
  const InventoryBookings({
    super.key,
    required this.bookings,
    this.currency,
    this.onOpen,
    this.onAdd,
    this.onUnlink,
    this.busy = false,
  });

  final List<InventoryBooking> bookings;

  /// The currency of the household.
  final String? currency;

  /// Shows the entry of the budget; `null` where the account cannot.
  final void Function(InventoryBooking booking)? onOpen;

  /// Links another booking; `null` where the account may not.
  final VoidCallback? onAdd;

  /// Takes a booking off the thing; `null` where the account may not.
  final void Function(InventoryBooking booking)? onUnlink;

  /// A booking is being linked or taken off.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l.inventoryBookingsTitle),
        for (final booking in bookings)
          ListTile(
            dense: true,
            contentPadding: _inset,
            leading: const Icon(Icons.receipt_long_outlined),
            title: Text(booking.title),
            subtitle: Text(
              [
                inventoryRoleName(l, booking.role),
                if (booking.day case final day?) inventoryDay(l, day),
              ].join(' · '),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(inventoryPrice(l, booking.amount, currency)),
                if (onUnlink case final unlink?)
                  IconButton(
                    tooltip: l.inventoryBookingUnlink,
                    icon: const Icon(Icons.link_off),
                    onPressed: busy ? null : () => unlink(booking),
                  ),
              ],
            ),
            onTap: onOpen == null ? null : () => onOpen!(booking),
          ),
        if (bookings.isEmpty)
          Padding(
            padding: _inset,
            child: Text(
              l.inventoryBookingsEmpty,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (onAdd case final add?)
          Padding(
            padding: _inset,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: busy ? null : add,
                icon: const Icon(Icons.add_link),
                label: Text(l.inventoryBookingAdd),
              ),
            ),
          ),
      ],
    );
  }
}

/// What happened to a thing, the newest first: its service log, what was
/// booked for maintenance and accessories, and when documents were
/// attached. Shows what the device holds; says so where it holds nothing.
class InventoryHistoryView extends StatelessWidget {
  const InventoryHistoryView({
    super.key,
    required this.history,
    this.loading = false,
    this.failed = false,
    this.currency,
    this.unit,
    this.odometer,
    this.odometerOn,
    this.onAdd,
    this.onOpen,
    this.onRetry,
  });

  /// `null` where the device never read the history.
  final InventoryHistory? history;

  /// A read is under way.
  final bool loading;

  /// The last read did not go through.
  final bool failed;

  /// The currency of the household.
  final String? currency;

  /// `km` or `mi`: what the readings of the thing are counted in.
  final String? unit;

  /// The thing's own reading and its day: a point of the course where no
  /// entry lies on that day.
  final int? odometer;
  final DateTime? odometerOn;

  /// Starts a new entry of the service log; `null` where the account may
  /// not change the thing.
  final VoidCallback? onAdd;

  /// Opens an entry of the service log to change it.
  final void Function(HistoryLog entry)? onOpen;
  final VoidCallback? onRetry;

  Widget _line(BuildContext context, AppLocalizations l, HistoryEntry entry) {
    final day = entry.day;
    final open = onOpen;
    final (icon, parts, amount) = switch (entry) {
      HistoryLog() => (
        Icons.build_outlined,
        [
          ?entry.vendor,
          if (entry.odometer case final reading?)
            inventoryReading(l, reading, unit),
          ?entry.note,
        ],
        null,
      ),
      HistoryBooking() => (
        Icons.receipt_long_outlined,
        [inventoryRoleName(l, entry.role)],
        entry.amount,
      ),
      HistoryDocument() => (Icons.attach_file, const <String>[], null),
    };
    return ListTile(
      dense: true,
      contentPadding: _inset,
      leading: Icon(icon),
      title: Text(entry.label),
      subtitle: Text(
        [if (day != null) inventoryDay(l, day), ...parts].join(' · '),
      ),
      trailing: amount == null
          ? null
          : Text(inventoryPrice(l, amount, currency)),
      onTap: entry is HistoryLog && open != null ? () => open(entry) : null,
    );
  }

  /// The readings over time, from two on: the web app's "Kilometerstand
  /// über die Zeit". A screen reader hears every point.
  Widget _chart(
    BuildContext context,
    AppLocalizations l,
    List<({DateTime day, int value})> readings,
  ) {
    final theme = Theme.of(context);
    final first = readings.first.day;
    final span = readings.last.day.difference(first).inDays;
    final numbers = NumberFormat.decimalPattern(numberLocale(l.localeName));
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Semantics(
        container: true,
        label: [
          l.inventoryOdometerChartTitle,
          for (final point in readings)
            '${inventoryDay(l, point.day)}: '
                '${inventoryReading(l, point.value, unit)}',
        ].join(', '),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
              child: Text(
                l.inventoryOdometerChartTitle,
                style: theme.textTheme.titleSmall,
              ),
            ),
            const SizedBox(height: 8),
            TrendChart(
              key: const ValueKey('inventory odometer chart'),
              area: true,
              height: 160,
              start: inventoryDay(l, first),
              end: inventoryDay(l, readings.last.day),
              label: (value) => numbers.format(value.round()),
              points: [
                for (final point in readings)
                  TrendChartPoint(
                    at: span == 0
                        ? 0.5
                        : point.day.difference(first).inDays / span,
                    value: point.value,
                  ),
              ],
            ),
            ExcludeSemantics(
              child: Text(unit ?? 'km', style: theme.textTheme.bodySmall),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final history = this.history;
    if (history == null) {
      if (!loading && !failed) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(l.inventoryHistoryTitle),
          if (loading)
            const Padding(padding: _inset, child: LinearProgressIndicator())
          else ...[
            Padding(padding: _inset, child: Text(l.inventoryHistoryNotLoaded)),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: TextButton(onPressed: onRetry, child: Text(l.retry)),
              ),
            ),
          ],
        ],
      );
    }
    final add = onAdd;
    if (history.entries.isEmpty && add == null) return const SizedBox.shrink();
    final readings = odometerPoints(
      history,
      odometer: odometer,
      odometerOn: odometerOn,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l.inventoryHistoryTitle),
        if (readings.length >= 2) _chart(context, l, readings),
        if (history.entries.isEmpty)
          Padding(
            padding: _inset,
            child: Text(
              l.inventoryHistoryEmpty,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        // A long history is built a page at a time, not all at once.
        _HistoryLines(
          count: history.entries.length,
          line: (index) => _line(context, l, history.entries[index]),
        ),
        if (history.total != 0)
          ListTile(
            dense: true,
            contentPadding: _inset,
            title: Text(
              l.inventoryHistoryTotal,
              style: theme.textTheme.titleSmall,
            ),
            trailing: Text(
              inventoryPrice(l, history.total, currency),
              style: theme.textTheme.titleSmall,
            ),
          ),
        if (add != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: TextButton.icon(
                onPressed: add,
                icon: const Icon(Icons.add),
                label: Text(l.inventoryLogAdd),
              ),
            ),
          ),
      ],
    );
  }
}

/// How many lines of a history are built before "more" is asked for.
const inventoryHistoryPage = 20;

/// The lines of a history, a page of them and then more on request.
class _HistoryLines extends StatefulWidget {
  const _HistoryLines({required this.count, required this.line});

  final int count;
  final Widget Function(int index) line;

  @override
  State<_HistoryLines> createState() => _HistoryLinesState();
}

class _HistoryLinesState extends State<_HistoryLines> {
  var _shown = inventoryHistoryPage;

  @override
  Widget build(BuildContext context) {
    final shown = _shown < widget.count ? _shown : widget.count;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < shown; index++) widget.line(index),
        if (shown < widget.count)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: TextButton(
                key: const ValueKey('inventory history more'),
                onPressed: () => setState(() => _shown += inventoryHistoryPage),
                child: Text(context.l10n.healthLogMore),
              ),
            ),
          ),
      ],
    );
  }
}
