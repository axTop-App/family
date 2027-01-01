import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/icons/category_icon.dart';
import '../../core/icons/lucide.dart';
import '../../core/documents/documents_held.dart';
import '../../core/inventory/inventory_held.dart';
import '../../core/widgets/pull_to_sync.dart';
import '../../core/areas/day_keys.dart' show daysBetween;
import '../../core/auth/auth_controller.dart';
import '../../core/budget/budget.dart' show budgetArea, budgetMonthOf;
import '../../core/documents/document_types.dart';
import '../../core/documents/documents.dart';
import '../../core/inventory/inventory.dart';
import '../../core/inventory/inventory_failure.dart';
import '../../core/inventory/inventory_receipts.dart';
import '../../core/inventory/inventory_writer.dart';
import '../../core/providers.dart';
import '../../core/share/shared_content.dart';
import '../../core/time/clock.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../documents/documents_providers.dart';
import '../budget/budget_providers.dart' show budgetHeldProvider;
import 'inventory_bookings.dart';
import 'inventory_form_screen.dart';
import 'inventory_history.dart';
import 'inventory_log_sheet.dart';
import 'inventory_providers.dart';
import 'inventory_receipt_sheets.dart';
import 'inventory_screen.dart';

/// Files that a date was done; answers `null` when it went through.
typedef CompleteDate = Future<InventoryFailure?> Function(
  TrackedDate date,
  CompletionDraft draft,
  String key,
);

/// Writes into the service log of a thing: a new entry under the key that
/// names the try, [entry] changed to [draft], or [entry] deleted. Each
/// answers `null` when it went through.
typedef LogWriter = ({
  Future<InventoryFailure?> Function(CompletionDraft draft, String key) add,
  Future<InventoryFailure?> Function(HistoryLog entry, CompletionDraft draft)
  change,
  Future<InventoryFailure?> Function(HistoryLog entry) delete,
});

/// One thing of the household.
class InventoryItemScreen extends ConsumerStatefulWidget {
  const InventoryItemScreen({super.key, required this.itemId});

  final int itemId;

  @override
  ConsumerState<InventoryItemScreen> createState() =>
      _InventoryItemScreenState();
}

class _InventoryItemScreenState extends ConsumerState<InventoryItemScreen> {
  /// The form to change the thing lies over this page. What becomes of the
  /// thing meanwhile is looked at when the form closes.
  bool _editing = false;

  /// The person had the thing deleted: it leaves the device because of
  /// that, not because somebody else took it away.
  bool _deleting = false;

  /// The page is on its way out. It hears of the thing leaving more than
  /// once, and closes once.
  bool _left = false;

  /// A receipt is being attached or detached.
  bool _receiptsBusy = false;
  bool _bookingsBusy = false;

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _edit() async {
    final l = context.l10n;
    _editing = true;
    final result = await context.push<InventoryFormResult>(
      '/more/inventory/${widget.itemId}/edit',
    );
    _editing = false;
    if (!mounted) return;
    final held = ref.read(inventoryHeldProvider);
    if (result == InventoryFormResult.gone ||
        (held != null && held.item(widget.itemId) == null)) {
      _leave(l.inventoryFailItemGone);
      return;
    }
    if (result == InventoryFormResult.saved) _say(l.inventorySaved);
  }

  /// Closes the page because the thing is gone, and says [text] on the way
  /// out: what a sheet says goes with the sheet.
  void _leave(String text) {
    if (_left) return;
    _left = true;
    _say(text);
    // A sheet open over the page goes first, or it would go instead.
    Navigator.of(
      context,
      rootNavigator: true,
    ).popUntil((route) => route is! PopupRoute);
    if (context.canPop()) context.pop();
  }

  Future<void> _delete(InventoryItem item) async {
    final writer = ref.read(inventoryWriterProvider);
    if (writer == null) return;
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.inventoryDeleteTitle(item.name),
      detail: l.inventoryDeleteBody,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    setState(() => _deleting = true);
    final failure = await writer.deleteItem(item.id);
    // The thing has left the device: the page says so and closes, see
    // [build].
    if (!mounted || failure == null || failure == InventoryFailure.itemGone) {
      return;
    }
    setState(() => _deleting = false);
    _say(inventoryFailureText(l, failure));
  }

  /// Attaches the document [attach] to the thing or detaches [detach],
  /// and says what did not go through.
  Future<void> _changeReceipts({int? attach, int? detach}) async {
    final writer = ref.read(inventoryWriterProvider);
    if (writer == null || _receiptsBusy) return;
    final l = context.l10n;
    setState(() => _receiptsBusy = true);
    final failure = await writer.changeReceipts(
      widget.itemId,
      attach: attach,
      detach: detach,
    );
    if (!mounted) return;
    setState(() => _receiptsBusy = false);
    // A thing that is gone has left the device: the page says so and
    // closes, see [build].
    if (failure == null || failure == InventoryFailure.itemGone) return;
    _say(inventoryFailureText(l, failure));
  }

  /// Links a booking the person chooses, in the role they choose; the
  /// choice starts at the month of the purchase.
  Future<void> _linkBooking(InventoryItem item) async {
    final DateTime now = ref.read(clockProvider);
    final DateTime from = item.purchaseDate ?? now;
    final entry = await pickInventoryBooking(
      context,
      month: budgetMonthOf(from, ref.read(budgetHeldProvider).startDay),
    );
    if (entry?.id == null || !mounted) return;
    final role = await pickInventoryBookingRole(context);
    if (role == null || !mounted) return;
    await _changeBookings(
      (writer) => writer.linkBooking(widget.itemId, entry!.id!, role),
    );
  }

  /// Links or takes off a booking and says what did not go through.
  Future<void> _changeBookings(
    Future<InventoryFailure?> Function(InventoryWriter writer) change,
  ) async {
    final writer = ref.read(inventoryWriterProvider);
    if (writer == null || _bookingsBusy) return;
    final l = context.l10n;
    setState(() => _bookingsBusy = true);
    final failure = await change(writer);
    if (!mounted) return;
    setState(() => _bookingsBusy = false);
    if (failure == null || failure == InventoryFailure.itemGone) return;
    _say(inventoryFailureText(l, failure));
  }

  Future<void> _detachReceipt(InventoryReceipt receipt) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.inventoryReceiptDetachTitle(receipt.name),
      detail: l.inventoryReceiptDetachBody,
      confirm: l.inventoryReceiptDetachConfirm,
    );
    if (!sure || !mounted) return;
    await _changeReceipts(detach: receipt.documentId);
  }

  /// Asks where the receipt comes from and goes on from there.
  Future<void> _addReceipt(InventoryItem item, {required bool upload}) async {
    final source = await showReceiptSourceSheet(context, upload: upload);
    if (source == null || !mounted) return;
    switch (source) {
      case ReceiptSource.existing:
        await _pickReceipt(item);
      case ReceiptSource.file || ReceiptSource.photo:
        await _uploadReceipt(item, photo: source == ReceiptSource.photo);
    }
  }

  /// Lets the person choose among the documents the device holds.
  Future<void> _pickReceipt(InventoryItem item) async {
    final l = context.l10n;
    final held = ref.read(documentsHeldProvider) ?? DocumentsHeld.empty;
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => ReceiptPickerSheet(
        documents: receiptChoices(
          held,
          attached: {
            for (final receipt in item.receipts ?? const <InventoryReceipt>[])
              receipt.documentId,
          },
          day: (day) => documentDay(l, day),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    await _changeReceipts(attach: picked);
  }

  /// Gets a file or a photo from the person and files it as a receipt.
  Future<void> _uploadReceipt(InventoryItem item, {required bool photo}) async {
    final l = context.l10n;
    final uploader = ref.read(documentUploaderProvider);
    final writer = ref.read(inventoryWriterProvider);
    if (uploader == null || writer == null) return;
    final source = ref.read(documentSourceProvider);
    final got = photo
        ? await source.photo()
        : await source.pick(documentUploadTypes, max: 1);
    if (!mounted) return;
    if (got.failure case final failure?) {
      _say(documentSourceFailureText(l, failure));
      return;
    }
    if (got.files.isEmpty) return;
    final file = got.files.first;
    final upload = ReceiptUpload(
      uploader: uploader,
      writer: writer,
      item: item.id,
      file: file,
    );
    try {
      await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => ReceiptUploadSheet(
          fileLine: l.documentFileLine(file.name, fileSizeText(l, file.size)),
          name: receiptName(l, item.name),
          folder: l.inventoryReceiptFolder,
          send: (name, category, key) async {
            final outcome = await upload.run(
              name: name,
              category: category,
              folderName: l.inventoryReceiptFolder,
              key: key,
            );
            if (outcome.upload case final failure?) {
              return (
                text: uploadFailureText(l, failure, maxSize: outcome.maxSize),
                filed: false,
              );
            }
            if (outcome.attach case final failure?) {
              return (
                text: l.inventoryReceiptFiledNotAttached(
                  inventoryFailureText(l, failure),
                ),
                filed: true,
              );
            }
            return null;
          },
        ),
      );
    } finally {
      // The file that was put down for the upload.
      await SharedContent.forget(got.files);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final itemId = widget.itemId;
    final held = ref.watch(inventoryHeldProvider);
    final session = ref.watch(authProvider).value;
    final zone = ref.watch(householdZoneProvider).value;
    final item = held?.item(itemId);
    // Read when the page opens; what is shown is what the device holds.
    final read = ref.watch(inventoryHistoryLoadProvider(itemId));
    final documents = ref.watch(documentsHeldProvider);

    // The thing is gone from the device: the page closes.
    ref.listen(inventoryHeldProvider, (previous, now) {
      if (_editing || now == null || now.item(itemId) != null) return;
      _leave(_deleting ? l.inventoryDeleted : l.inventoryFailItemGone);
    });

    InventoryCategory? category;
    for (final known in held?.categories ?? const <InventoryCategory>[]) {
      if (known.key == item?.category) category = known;
    }
    final writer = ref.watch(inventoryWriterProvider);
    final mayChange =
        item != null &&
        session != null &&
        writer != null &&
        canChangeItem(
          item,
          userId: session.account.user.id,
          access: session.moduleAccess(inventoryArea),
          editOthers: session.mayEditOthers(inventoryArea),
        );
    // Receipts are documents: attaching one takes the right to read them,
    // filing a new one the right to write them.
    final mayAttach =
        mayChange &&
        item.receipts != null &&
        session.canRead(documentsArea) &&
        !session.switchedOff(documentsArea);
    // The server names linked bookings only to who may read the budget.
    final readsBudget =
        session != null &&
        session.canRead(budgetArea) &&
        !session.switchedOff(budgetArea);
    final mayUpload =
        mayAttach &&
        session.canWrite(documentsArea) &&
        ref.watch(documentUploaderProvider) != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.moduleInventory),
        actions: [
          if (_deleting)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (mayChange)
            PopupMenuButton<String>(
              tooltip: l.more,
              onSelected: (choice) {
                switch (choice) {
                  case 'edit':
                    unawaited(_edit());
                  case 'delete':
                    unawaited(_delete(item));
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Text(l.inventoryEditAction),
                ),
                PopupMenuItem(value: 'delete', child: Text(l.delete)),
              ],
            ),
        ],
      ),
      body: held == null
          ? const Center(child: CircularProgressIndicator())
          : item == null
          ? EmptyState(
              icon: Icons.inventory_2_outlined,
              title: l.inventoryFailItemGone,
            )
          : PullToSync(
              child: InventoryItemView(
                item: item,
                category: category,
                today: householdToday(zone),
                photo: switch (item.photoKey) {
                  final key? =>
                    ref.watch(inventoryPhotoFileProvider((item.id, key))).value,
                  null => null,
                },
                complete: mayChange
                    ? (date, draft, key) =>
                          writer.complete(item, date, draft, key: key)
                    : null,
                currency: ref.watch(householdCurrencyProvider).value,
                history: held.history(itemId),
                historyLoading: read.isLoading,
                historyFailed: !read.isLoading && read.value != null,
                onRetryHistory: () =>
                    ref.invalidate(inventoryHistoryLoadProvider(itemId)),
                log: mayChange
                    ? (
                        add: (draft, key) =>
                            writer.addLog(itemId, draft, key: key),
                        change: (entry, draft) =>
                            writer.changeLog(itemId, entry.id, draft),
                        delete: (entry) => writer.deleteLog(itemId, entry.id),
                      )
                    : null,
                heldDocuments: {
                  if (documents != null &&
                      session != null &&
                      session.canRead(documentsArea) &&
                      !session.switchedOff(documentsArea))
                    for (final receipt in item.receipts ?? const [])
                      if (documents.document(receipt.documentId) != null)
                        receipt.documentId,
                },
                onOpenDocument: (document) =>
                    context.push('/more/documents/$document'),
                onAddReceipt: mayAttach
                    ? () => unawaited(_addReceipt(item, upload: mayUpload))
                    : null,
                onDetachReceipt: mayAttach
                    ? (receipt) => unawaited(_detachReceipt(receipt))
                    : null,
                receiptsBusy: _receiptsBusy,
                onOpenBooking: readsBudget
                    ? (booking) =>
                          unawaited(openInventoryBooking(context, ref, booking))
                    : null,
                onLinkBooking: mayChange && readsBudget
                    ? () => unawaited(_linkBooking(item))
                    : null,
                onUnlinkBooking: mayChange && readsBudget
                    ? (booking) => unawaited(
                        _changeBookings(
                          (writer) => writer.unlinkBooking(
                            widget.itemId,
                            booking.entryId,
                          ),
                        ),
                      )
                    : null,
                bookingsBusy: _bookingsBusy,
              ),
            ),
    );
  }
}

/// What the app knows of a thing; fields without content are left out.
class InventoryItemView extends StatelessWidget {
  const InventoryItemView({
    super.key,
    required this.item,
    required this.today,
    this.category,
    this.complete,
    this.photo,
    this.currency,
    this.history,
    this.historyLoading = false,
    this.historyFailed = false,
    this.onRetryHistory,
    this.log,
    this.heldDocuments = const {},
    this.onOpenDocument,
    this.onAddReceipt,
    this.onDetachReceipt,
    this.receiptsBusy = false,
    this.onOpenBooking,
    this.onLinkBooking,
    this.onUnlinkBooking,
    this.bookingsBusy = false,
  });

  final InventoryItem item;
  final InventoryCategory? category;

  /// The currency of the household, for what was booked.
  final String? currency;

  /// What happened to the thing, as the device holds it; `null` where it
  /// never read it.
  final InventoryHistory? history;

  /// The history is being read.
  final bool historyLoading;

  /// The last read of the history did not go through.
  final bool historyFailed;
  final VoidCallback? onRetryHistory;

  /// `null` where the account may not write into the service log.
  final LogWriter? log;

  /// The documents among the receipts that the device holds.
  final Set<int> heldDocuments;
  final void Function(int document)? onOpenDocument;

  /// `null` where the account may not attach receipts to the thing.
  final VoidCallback? onAddReceipt;

  /// `null` where the account may not detach receipts from the thing.
  final void Function(InventoryReceipt receipt)? onDetachReceipt;

  /// A receipt is being attached or detached.
  final bool receiptsBusy;

  /// Shows a linked booking; `null` where the account cannot read the
  /// budget.
  final void Function(InventoryBooking booking)? onOpenBooking;

  /// `null` where the account may not link bookings with the thing.
  final VoidCallback? onLinkBooking;
  final void Function(InventoryBooking booking)? onUnlinkBooking;

  /// A booking is being linked or taken off.
  final bool bookingsBusy;

  /// The photo of the thing where the device holds it.
  final File? photo;

  /// The day of the household.
  final DateTime today;

  /// `null` where the account may not mark dates as done.
  final CompleteDate? complete;

  Future<void> _copy(BuildContext context, String text) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    await Clipboard.setData(ClipboardData(text: text));
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.contactCopied)));
  }

  Future<void> _done(BuildContext context, TrackedDate date) async {
    final send = complete;
    if (send == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => CompletionSheet(
        date: date,
        today: today,
        odometerUnit: category?.tracksOdometer ?? false
            ? item.odometerUnit ?? 'km'
            : null,
        complete: (draft, key) => send(date, draft, key),
      ),
    );
    if (saved != true) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.inventoryDoneSaved)));
  }

  /// Opens the sheet for an entry of the service log: [entry] to change or
  /// delete it, none for a new one.
  Future<void> _log(BuildContext context, [HistoryLog? entry]) async {
    final write = log;
    if (write == null) return;
    final l = context.l10n;
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ServiceLogSheet(
        title: entry == null ? l.inventoryLogNewTitle : l.inventoryLogEditTitle,
        today: today,
        odometerUnit: category?.tracksOdometer ?? false
            ? item.odometerUnit ?? 'km'
            : null,
        withLabel: true,
        entry: entry,
        save: (draft, key) =>
            entry == null ? write.add(draft, key) : write.change(entry, draft),
        onDelete: entry == null ? null : () => write.delete(entry),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final end = warrantyEnd(item);
    final odometer = item.odometer;
    final odometerOn = item.odometerOn;
    final price = item.purchasePrice;
    final purchased = item.purchaseDate;
    final condition = item.condition;

    Widget field(
      String label,
      String value, {
      bool copy = false,
      Color? color,
    }) => ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      title: Text(label, style: TextStyle(color: muted)),
      subtitle: Text(
        value,
        style: theme.textTheme.bodyLarge?.copyWith(color: color),
      ),
      trailing: copy
          ? IconButton(
              tooltip: MaterialLocalizations.of(context).copyButtonLabel,
              icon: const Icon(Icons.copy_outlined),
              onPressed: () => _copy(context, value),
            )
          : null,
    );

    String? reading;
    if (odometer != null) {
      reading = inventoryReading(l, odometer, item.odometerUnit);
      if (odometerOn != null) {
        reading = l.inventoryOdometerOn(reading, inventoryDay(l, odometerOn));
      }
    }
    final purchase = [
      if (purchased != null)
        field(l.inventoryPurchaseDate, inventoryDay(l, purchased)),
      if (price != null)
        field(l.inventoryPrice, inventoryPrice(l, price, item.currency)),
      if (item.vendor case final vendor?) field(l.inventoryVendor, vendor),
      if (end != null)
        field(
          l.inventoryWarranty,
          inventoryDay(l, end),
          color: switch (dueState(end, today)) {
            DueState.later => null,
            final state => dueColor(context, state),
          },
        ),
    ];
    final photo = this.photo;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (photo != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Center(
              child: ClipOval(
                child: Image.file(
                  photo,
                  key: const Key('inventory-photo'),
                  width: 144,
                  height: 144,
                  fit: BoxFit.cover,
                  // A photo that came over the API can be large.
                  cacheWidth: 432,
                  gaplessPlayback: true,
                  semanticLabel: l.inventoryPhoto,
                  // A file that cannot be shown leaves no gap.
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Text(item.name, style: theme.textTheme.headlineSmall),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Row(
            children: [
              LucideIcon(
                iconOr(category?.icon, packageIcon),
                size: 16,
                color: muted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  inventoryCategoryName(l, category),
                  style: TextStyle(color: muted),
                ),
              ),
            ],
          ),
        ),
        if (item.dates.isNotEmpty) ...[
          SectionHeader(l.inventoryDatesTitle),
          for (final date in item.dates)
            _DateTile(
              date: date,
              today: today,
              onDone: complete == null ? null : () => _done(context, date),
            ),
        ],
        SectionHeader(l.inventoryItemTitle),
        if (item.locationPath case final path?)
          field(l.inventoryLocation, path),
        if (item.brand case final brand?) field(l.inventoryBrand, brand),
        if (item.model case final model?) field(l.inventoryModel, model),
        if (item.serialNumber case final serial?)
          field(l.inventorySerial, serial, copy: true),
        if (item.accountUsername case final account?)
          field(l.inventoryAccount, account, copy: true),
        if (condition != null)
          field(l.inventoryCondition, inventoryConditionName(l, condition)),
        field(l.inventoryStatus, inventoryStatusName(l, item.status)),
        if (reading != null) field(l.inventoryOdometer, reading),
        if (purchase.isNotEmpty) ...[
          SectionHeader(l.inventoryPurchaseTitle),
          ...purchase,
        ],
        if (item.notes case final notes?) ...[
          SectionHeader(l.inventoryNotesTitle),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SelectableText(notes),
          ),
        ],
        if (item.receipts case final receipts?)
          InventoryReceipts(
            receipts: receipts,
            held: heldDocuments,
            onOpen: onOpenDocument,
            onAdd: onAddReceipt,
            onDetach: onDetachReceipt,
            busy: receiptsBusy,
          ),
        if (item.bookings.isNotEmpty || onLinkBooking != null)
          InventoryBookings(
            bookings: item.bookings,
            currency: currency,
            onOpen: onOpenBooking,
            onAdd: onLinkBooking,
            onUnlink: onUnlinkBooking,
            busy: bookingsBusy,
          ),
        InventoryHistoryView(
          history: history,
          loading: historyLoading,
          failed: historyFailed,
          currency: currency,
          unit: item.odometerUnit,
          odometer: item.odometer,
          odometerOn: item.odometerOn,
          onAdd: log == null ? null : () => _log(context),
          onOpen: log == null ? null : (entry) => _log(context, entry),
          onRetry: onRetryHistory,
        ),
      ],
    );
  }
}

class _DateTile extends StatelessWidget {
  const _DateTile({required this.date, required this.today, this.onDone});

  final TrackedDate date;
  final DateTime today;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final state = dueState(date.day, today);
    final months = date.intervalMonths;
    final when = [
      inventoryDay(l, date.day),
      if (months != null) l.inventoryEveryMonths(months),
      // When the household is reminded, as the form sets it.
      if (date.reminderDays case final lead?)
        l.inventoryDateRemindLine(l.inventoryDateOffsetLine(lead)),
    ].join(' · ');
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
      title: Text(date.label),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(when),
          if (state != DueState.later)
            Text(
              inventoryDistance(l, daysBetween(today, date.day)),
              style: TextStyle(
                color: dueColor(context, state),
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
      trailing: onDone == null
          ? null
          : TextButton(onPressed: onDone, child: Text(l.inventoryDone)),
    );
  }
}

/// Asks when a date was done and what belongs to it, and files it. Closes
/// with `true` once the server took it.
class CompletionSheet extends StatelessWidget {
  const CompletionSheet({
    super.key,
    required this.date,
    required this.today,
    required this.complete,
    this.odometerUnit,
  });

  final TrackedDate date;
  final DateTime today;

  /// `km` or `mi` where things of the category have a reading, else `null`.
  final String? odometerUnit;
  final Future<InventoryFailure?> Function(CompletionDraft draft, String key)
  complete;

  @override
  Widget build(BuildContext context) => ServiceLogSheet(
    title: context.l10n.inventoryDoneTitle(date.label),
    today: today,
    odometerUnit: odometerUnit,
    save: complete,
  );
}
