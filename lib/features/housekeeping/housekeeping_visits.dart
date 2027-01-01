import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/api/api_exception.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/budget/budget_draft.dart' show budgetCentsOf;
import '../../core/documents/document_draft.dart' show documentNameMax;
import '../../core/documents/document_types.dart' show documentUploadTypes;
import '../../core/documents/document_uploader.dart' show DocumentUploadFailure;
import '../../core/documents/documents.dart' show documentsArea;
import '../../core/housekeeping/housekeeping.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/share/shared_content.dart';
import '../../core/time/household_time.dart';
import '../admin/account_action.dart' show adminErrorText;
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart';
import '../inventory/inventory_receipt_sheets.dart'
    show ReceiptSource, showReceiptSourceSheet;
import 'housekeeping_screen.dart';

/// The visits of another month, read when somebody turns to it; the
/// running month comes from the device.
final housekeepingMonthProvider = FutureProvider.autoDispose
    .family<HousekeepingState, String>((ref, month) async {
      await ref.watch(authProvider.future);
      final api = ref.watch(apiClientProvider);
      if (api == null) throw const ApiException(ApiErrorKind.unauthorized);
      return readHousekeepingMonth(api, month);
    });

/// [month] (`YYYY-MM`) moved by [by] months.
String shiftHousekeepingMonth(String month, int by) {
  final parts = month.split('-');
  final shifted = DateTime(
    int.tryParse(parts.first) ?? 2000,
    (int.tryParse(parts.last) ?? 1) + by,
  );
  return '${shifted.year}-${'${shifted.month}'.padLeft(2, '0')}';
}

DateTime _monthStart(String month) {
  final parts = month.split('-');
  return DateTime(
    int.tryParse(parts.first) ?? 2000,
    int.tryParse(parts.last) ?? 1,
  );
}

/// What the report and the form do once the sheet is closed.
enum _VisitAction { pay, unpay, edit, delete }

/// The visits month by month, what a month costs, the payments of the last
/// months, and what may be done with a visit.
class HousekeepingVisitsSection extends ConsumerStatefulWidget {
  const HousekeepingVisitsSection({
    super.key,
    required this.state,
    required this.writes,
  });

  /// What the device holds: the running month.
  final HousekeepingState state;
  final bool writes;

  @override
  ConsumerState<HousekeepingVisitsSection> createState() =>
      _HousekeepingVisitsSectionState();
}

class _HousekeepingVisitsSectionState
    extends ConsumerState<HousekeepingVisitsSection> {
  /// The month shown; `null` for the running one.
  String? _month;

  /// Visits deleted but not yet sent: "Rückgängig" still stands.
  final _hidden = <int>{};

  String get _current {
    final month = widget.state.month;
    if (month != null) return month;
    final today = householdToday(ref.read(householdZoneProvider).value);
    return '${today.year}-${'${today.month}'.padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final current = _current;
    final shown = _month ?? current;
    final other = shown != current;
    final read = other ? ref.watch(housekeepingMonthProvider(shown)) : null;
    final data = other ? read!.value : widget.state;
    final visits = [
      for (final visit in data?.visits ?? const <HousekeepingVisit>[])
        if (!_hidden.contains(visit.id)) visit,
    ];
    final start = _monthStart(shown);
    final totals = data?.totals;
    String money(num amount) => housekeepingMoney(ref, l, amount);
    final payments = other ? null : widget.state.payments;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('housekeeping month previous'),
                tooltip: l.housekeepingPrevMonth,
                icon: const Icon(Icons.chevron_left),
                onPressed: () =>
                    setState(() => _month = shiftHousekeepingMonth(shown, -1)),
              ),
              Expanded(
                child: Text(
                  l.housekeepingVisitsIn(
                    DateFormat.yMMMM(l.localeName).format(start),
                  ),
                  key: const ValueKey('housekeeping month'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              if (other)
                TextButton(
                  onPressed: () => setState(() => _month = null),
                  child: Text(l.housekeepingCurrentMonth),
                ),
              IconButton(
                key: const ValueKey('housekeeping month next'),
                tooltip: l.housekeepingNextMonth,
                icon: const Icon(Icons.chevron_right),
                // The running month is the last with visits.
                onPressed: other
                    ? () => setState(() {
                        final next = shiftHousekeepingMonth(shown, 1);
                        _month = next == current ? null : next;
                      })
                    : null,
              ),
            ],
          ),
        ),
        if (data != null && visits.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              totals == null
                  ? l.housekeepingMonthCount(visits.length)
                  : l.housekeepingMonthLine(
                      visits.length,
                      money(totals.pending),
                      money(totals.paid),
                    ),
              key: const ValueKey('housekeeping month line'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (read != null && read.isLoading && data == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (read != null && read.hasError && data == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                Text(
                  switch (read.error) {
                    final ApiException error => housekeepingFailureText(
                      l,
                      housekeepingFailureOf(error),
                    ),
                    _ => l.noteFailTemporary,
                  },
                  key: const ValueKey('housekeeping month failed'),
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: () =>
                      ref.invalidate(housekeepingMonthProvider(shown)),
                  child: Text(l.retry),
                ),
              ],
            ),
          )
        else if (visits.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              other
                  ? l.housekeepingNoVisitsInMonth(
                      DateFormat.MMMM(l.localeName).format(start),
                    )
                  : l.housekeepingNoVisits,
              textAlign: TextAlign.center,
            ),
          )
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final visit in visits)
                  HousekeepingVisitTile(
                    visit: visit,
                    onTap: () => _open(visit, shown),
                  ),
              ],
            ),
          ),
        if (payments != null && payments.isNotEmpty) ...[
          SectionHeader(l.housekeepingPayments),
          Card(
            key: const ValueKey('housekeeping payments'),
            child: Column(
              children: [
                for (final month in payments)
                  ListTile(
                    title: Text(
                      month.pending > 0
                          ? l.housekeepingPaymentsOpen(
                              DateFormat.yMMMM(l.localeName)
                                  .format(_monthStart(month.month)),
                              money(month.total),
                              money(month.pending),
                            )
                          : l.housekeepingPaymentsAllPaid(
                              DateFormat.yMMMM(l.localeName)
                                  .format(_monthStart(month.month)),
                              money(month.total),
                            ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _dateOf(HousekeepingVisit visit) => numericDate(
    wallClockAt(visit.checkIn, zone: ref.read(householdZoneProvider).value),
    ref.read(householdFormatsProvider).value,
  );

  Future<void> _open(HousekeepingVisit visit, String month) async {
    final action = await showModalBottomSheet<_VisitAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _VisitReport(
        visit: visit,
        writes: widget.writes,
        admin: ref.read(authProvider).value?.account.user.isAdmin ?? false,
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case _VisitAction.pay:
        await _pay(visit, month);
      case _VisitAction.unpay:
        await _unpay(visit, month);
      case _VisitAction.edit:
        await _edit(visit, month);
      case _VisitAction.delete:
        _delete(visit, month);
    }
  }

  /// After a change: the running month is read again by the writer,
  /// another month here.
  void _reload(String month) {
    if (month != _current) ref.invalidate(housekeepingMonthProvider(month));
  }

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// A paid visit the device may not touch: it goes with the
  /// administration.
  bool _settled(HousekeepingVisit visit) =>
      visit.paidAt != null && !visit.canEdit;

  /// Runs [send] and says what came of it: [done] or why not, also where
  /// the administration refused.
  Future<void> _report(
    Future<HousekeepingFailure?> Function() send,
    String done,
    String month,
  ) async {
    final text = await _failureOf(context.l10n, send) ?? done;
    if (!mounted) return;
    _reload(month);
    _say(text);
  }

  /// Runs [send] and answers why it did not go through, or `null`.
  Future<String?> _failureOf(
    AppLocalizations l,
    Future<HousekeepingFailure?> Function() send,
  ) async {
    final stage = ref.read(adminUnlockProvider).stage;
    try {
      final failure = await send();
      return failure == null ? null : housekeepingFailureText(l, failure);
    } on AccountException catch (e) {
      return adminErrorText(
        l,
        e,
        mounted ? ref.read(adminUnlockProvider).stage : stage,
        signedOut: l.housekeepingSettledNeedsAdmin,
      );
    }
  }

  Future<void> _unpay(HousekeepingVisit visit, String month) async {
    final l = context.l10n;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.housekeepingMarkUnpaidConfirm),
        content: Text(l.housekeepingMarkUnpaidConfirmDetail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.housekeepingMarkUnpaid),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final writer = await _writer();
    if (!mounted) return;
    await _report(
      () async => writer == null
          ? HousekeepingFailure.signedOut
          : writer.unpaySettled(visit.id),
      l.housekeepingVisitUnpaidNamed(_dateOf(visit)),
      month,
    );
  }

  Future<HousekeepingWriter?> _writer() async {
    await ref.read(authProvider.future);
    return ref.read(housekeepingWriterProvider);
  }

  Future<void> _pay(HousekeepingVisit visit, String month) async {
    final l = context.l10n;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.housekeepingMarkPaidConfirm),
        content: Text(
          visit.paymentTaskId != null
              ? l.housekeepingMarkPaidDetailTask
              : l.housekeepingMarkPaidDetail,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.housekeepingMarkPaid),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final writer = await _writer();
    final failure = writer == null
        ? HousekeepingFailure.signedOut
        : await writer.pay(visit.id);
    if (!mounted) return;
    _reload(month);
    _say(
      failure == null
          ? l.housekeepingVisitPaidNamed(_dateOf(visit))
          : housekeepingFailureText(l, failure),
    );
  }

  Future<void> _edit(HousekeepingVisit visit, String month) async {
    final l = context.l10n;
    final zone = ref.read(householdZoneProvider).value;
    final day = wallClockAt(visit.checkIn, zone: zone);
    Future<String?>? sent;
    var open = false;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _VisitForm(
        visit: visit,
        day: DateTime(day.year, day.month, day.day),
        today: householdToday(zone),
        save: (draft) async {
          open = true;
          try {
            return await (sent = _sendVisit(visit, draft));
          } finally {
            open = false;
          }
        },
      ),
    );
    // Closed while it was on its way: what came of it is said here.
    if (saved != true && !open) return;
    final failure = await sent;
    if (!mounted) return;
    _reload(month);
    _say(failure ?? l.housekeepingVisitSaved);
  }

  /// Saves [visit] as [draft]; answers why not, or `null`.
  Future<String?> _sendVisit(HousekeepingVisit visit, VisitDraft draft) async {
    final l = context.l10n;
    final name = visit.workerName ?? l.housekeepingUnnamed;
    final rate = visit.hourly
        ? (draft.minutes ?? visit.minutesWorked ?? 0) /
              60 *
              (visit.hourlyRate ?? 0)
        : (draft.dailyRate ?? 0);
    final texts = (
      event: l.housekeepingCalendarTitle(name),
      payment: l.housekeepingPaymentTitle(name),
      description: l.housekeepingPaymentDescription(
        numericDate(
          DateTime.parse(draft.date),
          ref.read(householdFormatsProvider).value,
        ),
        housekeepingMoney(ref, l, rate + (draft.extras ?? 0)),
      ),
    );
    final writer = await _writer();
    return _failureOf(
      l,
      () async => writer == null
          ? HousekeepingFailure.signedOut
          : _settled(visit)
          ? writer.updateSettled(visit, draft, texts)
          : writer.update(visit, draft, texts),
    );
  }

  /// Hides [visit] and deletes it once "Rückgängig" is gone.
  void _delete(HousekeepingVisit visit, String month) {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final writer = ref.read(housekeepingWriterProvider);
    if (writer == null) return;
    var settled = false;
    setState(() => _hidden.add(visit.id));

    final stage = ref.read(adminUnlockProvider).stage;
    Future<void> commit() async {
      if (settled) return;
      settled = true;
      String? text;
      try {
        final failure = _settled(visit)
            ? await writer.deleteSettled(visit.id)
            : await writer.delete(visit.id);
        if (failure != null) text = housekeepingFailureText(l, failure);
      } on AccountException catch (e) {
        text = adminErrorText(
          l,
          e,
          stage,
          signedOut: l.housekeepingSettledNeedsAdmin,
        );
      }
      if (!mounted) return;
      setState(() => _hidden.remove(visit.id));
      _reload(month);
      if (text != null) {
        messenger.showSnackBar(SnackBar(content: Text(text)));
      }
    }

    final clock = Timer(housekeepingUndoTime, commit);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l.housekeepingVisitDeletedNamed(_dateOf(visit))),
          persist: false,
          duration: housekeepingUndoTime,
          action: SnackBarAction(
            label: l.undo,
            onPressed: () {
              if (settled) return;
              settled = true;
              clock.cancel();
              if (mounted) setState(() => _hidden.remove(visit.id));
            },
          ),
        ),
      );
  }
}

/// One visit in the list: the day, the help, the span and, where the
/// account may see it, the amount and whether it is paid.
class HousekeepingVisitTile extends ConsumerWidget {
  const HousekeepingVisitTile({super.key, required this.visit, this.onTap});

  final HousekeepingVisit visit;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final zone = ref.watch(householdZoneProvider).value;
    final formats = ref.watch(householdFormatsProvider).value;
    String clock(DateTime instant) => housekeepingClock(ref, l, instant);
    final day = wallClockAt(visit.checkIn, zone: zone);
    final date =
        '${DateFormat.E(l.localeName).format(day)}, '
        '${numericDayMonth(day, formats)}';
    // Paid by the hour, the amount comes at going.
    final total = visit.open && visit.hourly ? null : visit.total;
    final amountsShown = visit.total != null;
    return ListTile(
      key: ValueKey('housekeeping visit ${visit.id}'),
      title: Text(date),
      subtitle: Text(
        [
          visit.workerName ?? l.housekeepingUnnamed,
          _span(l, visit, clock),
          if (total != null) housekeepingMoney(ref, l, total),
        ].join(' · '),
      ),
      trailing: amountsShown
          ? Text(
              visit.paidAt != null ? l.housekeepingPaid : l.housekeepingPending,
              style: theme.textTheme.labelMedium?.copyWith(
                color: visit.paidAt != null
                    ? theme.colorScheme.onSurfaceVariant
                    : theme.colorScheme.tertiary,
              ),
            )
          : null,
      onTap: onTap,
    );
  }
}

/// "08:15 – 12:30", "seit 08:15", or the time of coming alone for a visit
/// the server changed.
String _span(
  AppLocalizations l,
  HousekeepingVisit visit,
  String Function(DateTime) clock,
) {
  final out = visit.checkOut;
  if (out == null) return l.housekeepingSince(clock(visit.checkIn));
  if (visit.corrected) return clock(visit.checkIn);
  return l.eventTimeRange(clock(visit.checkIn), clock(out));
}

/// "Besuchsbericht": what a visit was and cost, and what may be done.
class _VisitReport extends ConsumerWidget {
  const _VisitReport({
    required this.visit,
    required this.writes,
    required this.admin,
  });

  final HousekeepingVisit visit;
  final bool writes;

  /// An admin changes a paid visit too, with the administration.
  final bool admin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    String money(num amount) => housekeepingMoney(ref, l, amount);
    String clock(DateTime instant) => housekeepingClock(ref, l, instant);
    final zone = ref.watch(householdZoneProvider).value;
    final day = wallClockAt(visit.checkIn, zone: zone);
    final formats = ref.watch(householdFormatsProvider).value;
    final date =
        '${DateFormat.E(l.localeName).format(day)}, '
        '${numericDayMonth(day, formats)} · ${_span(l, visit, clock)}';
    final rate = visit.dailyRate;
    final extras = visit.extras;
    final total = visit.total;
    final receipt = visit.receiptId;
    Widget row(String label, String value, {Key? key}) => ListTile(
      key: key,
      dense: true,
      title: Text(value),
      subtitle: Text(label),
    );
    final settled = visit.paidAt != null && !visit.canEdit;
    final byAdmin = writes && admin && settled;
    final pay = writes && visit.canMarkPaid;
    final unpay = byAdmin && visit.total != null;
    final edit = writes && (visit.canEdit || byAdmin) && !visit.open;
    final delete = writes && (visit.canDelete || byAdmin);
    return SafeArea(
      child: ListView(
        key: ValueKey('housekeeping report ${visit.id}'),
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          ListTile(
            title: Text(
              l.housekeepingReport,
              style: theme.textTheme.titleLarge,
            ),
            subtitle: Text(visit.workerName ?? l.housekeepingUnnamed),
          ),
          row(l.housekeepingVisitDate, date),
          if (visit.hourly) ...[
            if (visit.minutesWorked case final minutes?)
              row(l.housekeepingMinutesWorked, '$minutes'),
            if (rate != null && !visit.open)
              row(l.housekeepingComputedAmount, money(rate)),
          ] else if (rate != null)
            row(l.housekeepingDailyRate, money(rate)),
          if (extras != null) row(l.housekeepingExtras, money(extras)),
          if (total != null && !(visit.open && visit.hourly))
            row(l.housekeepingTotal, money(total)),
          if (total != null)
            row(
              l.housekeepingPaymentStatus,
              visit.paidAt != null ? l.housekeepingPaid : l.housekeepingPending,
            ),
          if (visit.receiptHidden)
            ListTile(
              dense: true,
              leading: const Icon(Icons.lock_outline),
              title: Text(l.housekeepingReceiptPrivate),
              subtitle: Text(l.housekeepingReceipt),
            ),
          if (receipt != null)
            ListTile(
              dense: true,
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(visit.receiptName ?? l.housekeepingReceipt),
              subtitle: Text(l.housekeepingReceipt),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(context);
                context.push('/more/documents/$receipt');
              },
            ),
          if (writes && settled && !admin)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                l.housekeepingSettledAdminOnly,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (pay || unpay || edit || delete)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  if (delete)
                    TextButton(
                      key: const ValueKey('housekeeping delete'),
                      style: TextButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                      ),
                      onPressed: () =>
                          Navigator.pop(context, _VisitAction.delete),
                      child: Text(l.housekeepingDeleteVisit),
                    ),
                  if (edit)
                    OutlinedButton(
                      key: const ValueKey('housekeeping edit'),
                      onPressed: () =>
                          Navigator.pop(context, _VisitAction.edit),
                      child: Text(l.housekeepingEditVisit),
                    ),
                  if (unpay)
                    OutlinedButton(
                      key: const ValueKey('housekeeping unpay'),
                      onPressed: () =>
                          Navigator.pop(context, _VisitAction.unpay),
                      child: Text(l.housekeepingMarkUnpaid),
                    ),
                  if (pay)
                    FilledButton(
                      key: const ValueKey('housekeeping pay'),
                      onPressed: () => Navigator.pop(context, _VisitAction.pay),
                      child: Text(l.housekeepingMarkPaid),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// "Besuch bearbeiten": the day, the rate or the minutes, the extras and
/// the payment receipt. Without the right to amounts no amounts; without
/// the right to write documents no receipt.
class _VisitForm extends ConsumerStatefulWidget {
  const _VisitForm({
    required this.visit,
    required this.day,
    required this.today,
    required this.save,
  });

  final HousekeepingVisit visit;

  /// Sends what the form holds; answers why it did not go through. The form
  /// then stays, and with it the receipt that is filed already.
  final Future<String?> Function(VisitDraft draft) save;

  /// The day of the visit in the household's calendar.
  final DateTime day;
  final DateTime today;

  @override
  ConsumerState<_VisitForm> createState() => _VisitFormState();
}

class _VisitFormState extends ConsumerState<_VisitForm> {
  /// The receipt: one the account may not see as such, otherwise the one
  /// there and, where the account may write documents, the upload.
  List<Widget> _receiptPart(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final visit = widget.visit;
    if (visit.receiptHidden) {
      return [
        ListTile(
          key: const ValueKey('housekeeping receipt private'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.lock_outline),
          title: Text(l.housekeepingReceiptPrivate),
          subtitle: Text(l.housekeepingReceipt),
        ),
      ];
    }
    final uploads =
        (ref.watch(authProvider).value?.canWrite(documentsArea) ?? false) &&
        ref.watch(documentUploaderProvider) != null;
    final name = visit.receiptName;
    final file = _file;
    return [
      if (name != null && file == null)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.receipt_long_outlined),
          title: Text(name),
          subtitle: Text(l.housekeepingReceipt),
        ),
      if (uploads) ...[
        const SizedBox(height: 8),
        if (file != null)
          ListTile(
            key: const ValueKey('housekeeping receipt file'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.upload_file_outlined),
            title: Text(file.name),
            subtitle: Text(
              '${l.housekeepingReceipt} · ${fileSizeText(l, file.size)}',
            ),
            trailing: IconButton(
              tooltip: l.housekeepingReceiptDrop,
              icon: const Icon(Icons.close),
              onPressed: _sending
                  ? null
                  : () => setState(() {
                      _file = null;
                      _filed = null;
                      _receiptError = null;
                    }),
            ),
          )
        else
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const ValueKey('housekeeping receipt upload'),
              onPressed: _chooseReceipt,
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text(l.housekeepingReceiptUpload),
            ),
          ),
        const SizedBox(height: 4),
        Text(
          l.housekeepingReceiptUploadHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (_receiptError case final error?) ...[
          const SizedBox(height: 4),
          Text(
            error,
            key: const ValueKey('housekeeping receipt error'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
      ],
    ];
  }

  late DateTime _day = widget.day;
  late final _amount = TextEditingController(text: _initialAmount());
  late final _extras = TextEditingController(text: _shown(widget.visit.extras));
  String? _amountError;
  String? _extrasError;

  /// The file chosen as the receipt, and the try that files it: sent
  /// again, the server files it once.
  SharedFile? _file;
  String _uploadKey = '';

  /// The document the file became; a second try does not file it again.
  int? _filed;
  String? _receiptError;
  String? _saveError;
  bool _sending = false;

  /// Throws away the copy of a chosen file the app put down.
  final _dropped = <SharedFile>[];

  bool get _amounts => widget.visit.dailyRate != null;

  String _initialAmount() {
    final visit = widget.visit;
    if (visit.hourly) return '${visit.minutesWorked ?? 0}';
    return _shown(visit.dailyRate);
  }

  String _shown(num? amount) {
    if (amount == null) return '';
    return NumberFormat.decimalPatternDigits(
      locale: context.l10n.localeName,
      decimalDigits: 2,
    ).format(amount).replaceAll(RegExp(r'[^\d,.]'), '');
  }

  @override
  void dispose() {
    _amount.dispose();
    _extras.dispose();
    unawaited(SharedContent.forget(_dropped));
    super.dispose();
  }

  /// Gets a file or a photo from the person as the receipt.
  Future<void> _chooseReceipt() async {
    final l = context.l10n;
    final from = await showReceiptSourceSheet(
      context,
      upload: true,
      existing: false,
    );
    if (from == null || !mounted) return;
    final source = ref.read(documentSourceProvider);
    final got = from == ReceiptSource.photo
        ? await source.photo()
        : await source.pick(documentUploadTypes, max: 1);
    _dropped.addAll(got.files);
    if (!mounted) return;
    if (got.failure case final failure?) {
      setState(() => _receiptError = documentSourceFailureText(l, failure));
      return;
    }
    if (got.files.isEmpty) return;
    setState(() {
      _file = got.files.first;
      _filed = null;
      _uploadKey = const Uuid().v4();
      _receiptError = null;
    });
  }

  /// Files the chosen file as a document of the family in the folder of
  /// the household help, as the web app does; answers its number, or
  /// `null` where it did not go through and the form says why.
  Future<int?> _fileReceipt(SharedFile file) async {
    final l = context.l10n;
    final uploader = ref.read(documentUploaderProvider);
    if (uploader == null) return null;
    final name = widget.visit.workerName ?? l.housekeepingUnnamed;
    final date = numericDate(_day, ref.read(householdFormatsProvider).value);
    var title = l.housekeepingReceiptDocumentName(name, date);
    if (title.length > documentNameMax) {
      title = title.substring(0, documentNameMax).trimRight();
    }
    final outcome = await uploader.upload(
      File(file.path),
      name: title,
      fileName: file.name,
      mime: file.mime,
      fields: {
        'description': l.housekeepingReceiptDocumentDescription(name, date),
        'category': 'finance',
        'visibility': 'family',
        'folder_key': 'housekeeping',
        'folder_name': l.housekeepingReceiptFolder,
      },
      key: _uploadKey,
    );
    // Filed without a number in the answer: the same key asks again.
    final failure =
        outcome.failure ??
        (outcome.id == null ? DocumentUploadFailure.unanswered : null);
    if (failure != null) {
      if (mounted) {
        setState(
          () => _receiptError = uploadFailureText(
            l,
            failure,
            maxSize: outcome.maxSize,
          ),
        );
      }
      return null;
    }
    return _filed = outcome.id;
  }

  Future<void> _pickDay() async {
    final last = widget.today.isAfter(_day) ? widget.today : _day;
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: DateTime(last.year, last.month, last.day),
    );
    if (picked == null || !mounted) return;
    setState(() => _day = DateTime(picked.year, picked.month, picked.day));
  }

  Future<void> _save() async {
    if (_sending) return;
    final l = context.l10n;
    final visit = widget.visit;
    num? rate;
    int? minutes;
    num? extras;
    String? amountError;
    String? extrasError;
    if (_amounts) {
      if (visit.hourly) {
        minutes = int.tryParse(_amount.text.trim());
        if (minutes == null || minutes < 0) {
          amountError = l.housekeepingMinutesInvalid;
        }
      } else {
        final cents = budgetCentsOf(_amount.text);
        if (cents == null) {
          amountError = l.housekeepingAmountInvalid;
        } else {
          rate = cents / 100;
        }
      }
      final cents = _extras.text.trim().isEmpty
          ? 0
          : budgetCentsOf(_extras.text);
      if (cents == null) {
        extrasError = l.housekeepingAmountInvalid;
      } else {
        extras = cents / 100;
      }
    }
    setState(() {
      _amountError = amountError;
      _extrasError = extrasError;
    });
    if (amountError != null || extrasError != null) return;
    setState(() {
      _sending = true;
      _receiptError = null;
      _saveError = null;
    });
    var receipt = _filed;
    if (_file case final file? when receipt == null) {
      receipt = await _fileReceipt(file);
      if (!mounted) return;
      if (receipt == null) return setState(() => _sending = false);
    }
    final failure = await widget.save((
      date: dayKey(_day),
      originalDate: dayKey(widget.day),
      dailyRate: rate,
      minutes: minutes,
      extras: extras,
      receipt: receipt,
    ));
    if (!mounted) return;
    if (failure == null) return Navigator.pop(context, true);
    setState(() {
      _sending = false;
      _saveError = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final visit = widget.visit;
    final formats = ref.watch(householdFormatsProvider).value;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ListView(
          key: const ValueKey('housekeeping visit form'),
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(
              l.housekeepingEditVisit,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            ListTile(
              key: const ValueKey('housekeeping visit day'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(numericDate(_day, formats)),
              subtitle: Text(l.housekeepingVisitDate),
              onTap: _pickDay,
            ),
            if (_amounts) ...[
              TextField(
                key: const ValueKey('housekeeping visit amount'),
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: visit.hourly
                      ? l.housekeepingMinutesWorked
                      : l.housekeepingDailyRate,
                  errorText: _amountError,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('housekeeping visit extras'),
                controller: _extras,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: l.housekeepingExtras,
                  errorText: _extrasError,
                ),
              ),
            ],
            ..._receiptPart(context),
            if (_saveError case final error?) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  key: const ValueKey('housekeeping visit error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _sending ? null : () => Navigator.pop(context),
                  child: Text(l.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const ValueKey('housekeeping visit save'),
                  onPressed: _sending ? null : _save,
                  child: _sending
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l.save),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
