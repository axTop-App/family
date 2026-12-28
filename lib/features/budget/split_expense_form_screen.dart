import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/money/money.dart';
import '../../core/share/shared_content.dart';
import '../../core/time/clock.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart';
import 'budget_providers.dart';
import 'split_expenses_screen.dart';
import 'split_receipts_field.dart';
import '../../core/look/clock.dart';

/// What the app says when a change to the shared expenses did not go
/// through; [action] for a tap without inputs to keep.
String splitWriteFailureText(
  AppLocalizations l,
  BudgetWriteFailure failure, {
  bool action = false,
}) => switch (failure) {
  BudgetWriteFailure.notOwner => l.splitNotOwner,
  BudgetWriteFailure.gone => l.splitGone,
  BudgetWriteFailure.offline when action => l.budgetActionOffline,
  _ => budgetWriteFailureText(l, failure),
};

String splitFrequencyLabel(AppLocalizations l, String frequency) =>
    switch (frequency) {
      'weekly' => l.splitIntervalWeekly,
      'yearly' => l.splitIntervalYearly,
      _ => l.splitIntervalMonthly,
    };

/// A day key (`YYYY-MM-DD`) as the app shows a date: "29.11.2026".
String splitDateText(String? key) =>
    switch (key == null ? null : DateTime.tryParse(key)) {
      final date? => numericDate(date),
      null => key ?? '',
    };

/// The question of the web app about dates a series missed: from the
/// next date on, or book the missed ones. Answers `skip`, `book` or
/// `null` for neither.
Future<String?> askSplitMissed(
  BuildContext context, {
  required String title,
  required String detail,
  required String skip,
  required String book,
}) => showDialog<String>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(title),
    content: Text(detail),
    actions: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop('skip'),
            child: Text(skip, textAlign: TextAlign.center),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop('book'),
            child: Text(book, textAlign: TextAlign.center),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.cancel),
          ),
        ],
      ),
    ],
  ),
);

String splitMethodHint(AppLocalizations l, String method) => switch (method) {
  'percentage' => l.splitHintPercentage,
  'exact' => l.splitHintExact,
  'shares' => l.splitHintShares,
  _ => l.splitHintEqual,
};

/// Adds an expense to a group or, with [expense], changes it, with the
/// fields of the web app's dialog. With [recurring] the same for a
/// recurring expense, [series] to change. Only with a connection.
class SplitExpenseFormScreen extends ConsumerStatefulWidget {
  const SplitExpenseFormScreen({
    required this.groupId,
    this.expense,
    this.recurring = false,
    this.series,
    this.prefill,
    super.key,
  });

  final int groupId;
  final SplitExpense? expense;
  final bool recurring;
  final SplitRecurring? series;

  /// What a budget entry hands over to a new expense.
  final SplitPrefill? prefill;

  @override
  ConsumerState<SplitExpenseFormScreen> createState() =>
      _SplitExpenseFormScreenState();
}

class _SplitExpenseFormScreenState
    extends ConsumerState<SplitExpenseFormScreen> {
  final _scroll = ScrollController();
  final _key = const Uuid().v4();
  SplitExpenseDraft? _draft;
  SplitExpenseDraft? _initial;
  SplitFault? _fault;
  String? _message;
  bool _saving = false;
  bool _closing = false;

  /// The names of the documents chosen as receipts.
  final _names = <int, String>{};

  /// Files chosen as receipts, filed on saving.
  final _files = <SplitPendingFile>[];
  SplitReceiptFiling? _filing;

  /// Where chosen files were put down; cleared on leaving.
  Future<Directory> Function()? _cache;

  @override
  void dispose() {
    _scroll.dispose();
    if (_cache case final cache?) {
      unawaited(cache().then(SharedContent.discard));
    }
    super.dispose();
  }

  void _say(String text) {
    setState(() => _message = text);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      unawaited(
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  void _start(SplitGroup group, List<SplitMember> members) {
    if (_draft != null) return;
    final expense = widget.expense;
    final series = widget.series;
    final prefill = widget.prefill;
    final draft = series != null
        ? SplitExpenseDraft.ofRecurring(series, members)
        : expense == null && prefill != null
        ? SplitExpenseDraft.prefilled(
            group: group,
            members: members,
            me: ref.read(budgetMeProvider),
            prefill: prefill,
          )
        : expense == null
        ? SplitExpenseDraft.fresh(
            group: group,
            members: members,
            me: ref.read(budgetMeProvider),
            today: dayKey(ref.read(clockProvider)),
            recurring: widget.recurring,
          )
        : SplitExpenseDraft.of(expense, members);
    _draft = draft;
    _initial = draft;
    for (final receipt in expense?.receipts ?? const <BudgetReceipt>[]) {
      _names[receipt.documentId] = receipt.name;
    }
  }

  void _change(SplitExpenseDraft Function(SplitExpenseDraft) change) =>
      setState(() {
        _draft = change(_draft!);
        _fault = null;
      });

  bool get _dirty => _draft != _initial || _files.isNotEmpty;

  Future<void> _addReceipt({required bool upload}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final got = await chooseSplitReceipt(
      context,
      ref,
      upload: upload,
      attached: _draft!.receipts.toSet(),
      max: 10,
      say: _say,
      cache: (cache) => _cache = cache,
    );
    if (!mounted) return;
    if (got.document case final document?) {
      _names[document.documentId] = document.name;
      _change(
        (d) => d.copyWith(receipts: [...d.receipts, document.documentId]),
      );
    }
    if (got.files.isNotEmpty) setState(() => _files.addAll(got.files));
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    if (context.canPop()) context.pop();
  }

  Future<void> _pickDay() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final today = ref.read(clockProvider);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_draft!.date) ?? today,
      firstDate: DateTime(2000),
      lastDate: DateTime(today.year + 50, 12, 31),
      helpText: widget.recurring
          ? context.l10n.splitRecurringNextDate
          : context.l10n.splitDate,
    );
    if (picked == null || !mounted) return;
    _change((d) => d.copyWith(date: DateFormat('yyyy-MM-dd').format(picked)));
  }

  Future<void> _save(SplitGroup group, Set<int> inGroup) async {
    final l = context.l10n;
    final draft = _draft!;
    final fault =
        draft.fault ??
        (inGroup.contains(draft.payer) ? null : SplitFault.payer);
    if (fault != null) {
      setState(() => _fault = fault);
      if (fault == SplitFault.title || fault == SplitFault.amount) {
        unawaited(
          _scroll.animateTo(
            0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          ),
        );
      }
      return;
    }
    final writer = ref.read(budgetWriterProvider);
    if (writer == null) {
      _say(splitWriteFailureText(l, BudgetWriteFailure.signedOut));
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    if (widget.recurring) return _saveSeries(group, writer, draft);
    setState(() {
      _saving = true;
      _message = null;
    });
    final id = widget.expense?.id;
    var uploaded = const <int>[];
    if (_files.isNotEmpty) {
      final uploader = ref.read(documentUploaderProvider);
      if (uploader == null) {
        setState(() => _saving = false);
        _say(splitWriteFailureText(l, BudgetWriteFailure.signedOut));
        return;
      }
      final filing = _filing ??= SplitReceiptFiling(uploader);
      final outcome = await filing.file(
        _files,
        name: (file) => splitReceiptName(
          l,
          title: draft.title,
          group: group.name,
          file: file.name,
        ),
        folderName: l.splitReceiptFolder,
      );
      if (!mounted) return;
      if (outcome.failure case final failure?) {
        setState(() => _saving = false);
        _say(uploadFailureText(l, failure, maxSize: outcome.maxSize));
        return;
      }
      uploaded = outcome.documents;
    }
    final failure = await writer.saveSplitExpense(
      group: group.id,
      id: id,
      body: draft.expenseBody(
        shown: id == null ? null : _initial,
        uploaded: uploaded,
      ),
      key: _key,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure != null) {
      _say(
        failure == BudgetWriteFailure.category
            ? l.budgetWriteCategory
            : splitWriteFailureText(l, failure),
      );
      return;
    }
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.splitExpenseSaved)));
    setState(() => _closing = true);
    context.pop(true);
  }

  Future<void> _saveSeries(
    SplitGroup group,
    BudgetWriter writer,
    SplitExpenseDraft draft,
  ) async {
    final l = context.l10n;
    final series = widget.series;
    final body = series == null
        ? draft.recurringBody()
        : draft.changesFrom(_initial!);
    if (series != null && body.isEmpty) {
      setState(() => _closing = true);
      context.pop();
      return;
    }
    String? missed;
    if (body.containsKey('next_run_date') && !(series?.paused ?? false)) {
      final today = dayKey(ref.read(clockProvider));
      final next = splitNextRunNotBefore(
        draft.date,
        draft.frequency!,
        today,
        int.tryParse(draft.date.substring(8)),
      );
      if (next.skipped > 0) {
        missed = await askSplitMissed(
          context,
          title: l.splitRecurringPastQuestion,
          detail: l.splitRecurringPastDetail(
            next.skipped,
            splitDateText(draft.date),
          ),
          skip: l.splitRecurringPastSkip(splitDateText(next.date)),
          book: l.splitRecurringMissedBook(splitDateText(draft.date)),
        );
        if (missed == null || !mounted) return;
      }
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    final (:failure, :lastBooked) = await writer.saveSplitRecurring(
      group: group.id,
      id: series?.id,
      body: {...body, 'missed': ?missed},
      key: _key,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure != null) {
      _say(
        lastBooked != null
            ? l.splitRecurringDateBooked(splitDateText(lastBooked))
            : failure == BudgetWriteFailure.category
            ? l.budgetWriteCategory
            : splitWriteFailureText(l, failure),
      );
      return;
    }
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.splitRecurringSaved)));
    setState(() => _closing = true);
    context.pop(true);
  }

  Future<void> _deleteSeries(SplitRecurring series) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.splitRecurringDeleteConfirm,
      detail: l.splitRecurringDeleteConfirmDetail,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure || !mounted) return;
    final writer = ref.read(budgetWriterProvider);
    setState(() {
      _saving = true;
      _message = null;
    });
    final failure = writer == null
        ? BudgetWriteFailure.signedOut
        : await writer.deleteSplitRecurring(series.id);
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure != null) {
      _say(splitWriteFailureText(l, failure));
      return;
    }
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(l.splitDeletedNamed(series.title))),
      );
    setState(() => _closing = true);
    context.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final groups = ref.watch(splitGroupsProvider(false));
    final members = ref.watch(splitMembersProvider(widget.groupId));
    final meta = ref.watch(splitMetaProvider);
    final group = groups.value
        ?.where((g) => g.id == widget.groupId)
        .firstOrNull;
    final error = groups.error ?? members.error ?? meta.error;
    final ready = group != null && members.hasValue && meta.hasValue;
    if (ready && error == null) _start(group, members.value!);
    final draft = _draft;
    return PopScope(
      canPop: _closing || draft == null || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.recurring
                ? widget.series == null
                      ? l.splitRecurringAdd
                      : l.splitRecurringEdit
                : widget.expense == null
                ? l.splitAddExpense
                : l.splitEditExpense,
          ),
          actions: [
            if (draft != null && group != null)
              TextButton(
                onPressed: _saving
                    ? null
                    : () => _save(group, {
                        for (final m in members.value ?? <SplitMember>[])
                          m.userId,
                      }),
                child: Text(l.save),
              ),
          ],
        ),
        body: error != null && draft == null
            ? ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Text(
                          budgetFailureOf(error) == BudgetFailure.offline
                              ? l.splitOffline
                              : budgetFailureText(l, error),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => ref
                            ..invalidate(splitGroupsProvider(false))
                            ..invalidate(splitMembersProvider(widget.groupId))
                            ..invalidate(splitMetaProvider),
                          child: Text(l.retry),
                        ),
                      ],
                    ),
                  ),
                ],
              )
            : groups.hasValue && group == null
            ? EmptyState(icon: Icons.group_off_outlined, title: l.splitGone)
            : draft == null
            ? const Center(child: CircularProgressIndicator())
            : _form(context, draft, members.value!, meta.value!),
      ),
    );
  }

  Widget _form(
    BuildContext context,
    SplitExpenseDraft draft,
    List<SplitMember> members,
    ({List<String> currencies, String fallback}) meta,
  ) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final error = TextStyle(color: theme.colorScheme.error);
    final names = {for (final m in members) m.userId: m.name};
    final rights = splitReceiptRights(ref);
    final categories = [
      for (final category in ref.watch(budgetHeldProvider).categories.values)
        if (!category.income) category,
    ];
    final currencies = {...meta.currencies, draft.currency}.toList()..sort();
    final total = draft.total;
    // The exact shares of a conversion that stays stand in its currency,
    // with the places the server keeps for it.
    final kept = draft.kept;
    final totalText = total == null
        ? null
        : draft.method == 'percentage'
        ? '${NumberFormat('#,##0.##', numberLocale(l.localeName)).format(total / 100)} %'
        : formatMoney(
            total,
            draft.shareDigits,
            draft.shareCurrency,
            l.localeName,
          );
    final hint = [
      splitMethodHint(l, draft.method),
      if (draft.method == 'exact' && kept != null)
        l.splitExactSharesConverted(
          kept.to.currency,
          splitMoneyText(l, kept.from),
        ),
      if (totalText != null) l.splitCurrentTotal(totalText),
    ].join(' ');
    // What becomes of the conversion the expense came with: it stays, or
    // what was typed ends it.
    final conversionHint = draft.conversion == null
        ? null
        : kept != null
        ? l.splitConversionKept(splitMoneyText(l, kept.to))
        : l.splitConversionEnded(draft.currency);
    const gap = SizedBox(height: 16);
    final series = widget.series;
    final dateField = InkWell(
      onTap: _pickDay,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: widget.recurring ? l.splitRecurringNextDate : l.splitDate,
          suffixIcon: const Icon(Icons.event_outlined),
        ),
        child: Text(splitDateText(draft.date)),
      ),
    );
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        if (_message case final message?) ...[Text(message, style: error), gap],
        if (series != null) ...[
          Text(
            l.splitRecurringEditHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          gap,
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: TextFormField(
                initialValue: draft.amount,
                decoration: InputDecoration(
                  labelText: l.splitAmount,
                  hintText: splitShown(0, draft.digits),
                  errorText: _fault == SplitFault.amount
                      ? l.splitFaultAmount(draft.digits)
                      : null,
                  errorMaxLines: 3,
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (text) => _change((d) => d.copyWith(amount: text)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<String>(
                initialValue: draft.currency,
                decoration: InputDecoration(labelText: l.splitCurrency),
                items: [
                  for (final code in currencies)
                    DropdownMenuItem(value: code, child: Text(code)),
                ],
                onChanged: (code) => _change((d) => d.copyWith(currency: code)),
              ),
            ),
          ],
        ),
        if (conversionHint != null) ...[
          const SizedBox(height: 8),
          Text(
            conversionHint,
            key: const ValueKey('split conversion'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        gap,
        TextFormField(
          initialValue: draft.title,
          maxLength: 200,
          decoration: InputDecoration(
            labelText: l.splitTitleLabel,
            errorText: _fault == SplitFault.title ? l.budgetFaultTitle : null,
          ),
          textCapitalization: TextCapitalization.sentences,
          onChanged: (text) => _change((d) => d.copyWith(title: text)),
        ),
        gap,
        if (draft.frequency case final frequency?) ...[
          DropdownButtonFormField<String>(
            initialValue: frequency,
            decoration: InputDecoration(labelText: l.splitInterval),
            items: [
              for (final value in splitFrequencies)
                DropdownMenuItem(
                  value: value,
                  child: Text(splitFrequencyLabel(l, value)),
                ),
            ],
            onChanged: (value) => _change((d) => d.copyWith(frequency: value)),
          ),
          gap,
        ],
        dateField,
        gap,
        DropdownButtonFormField<int>(
          initialValue: draft.payer,
          decoration: InputDecoration(
            labelText: l.splitPaidBy,
            errorText: _fault == SplitFault.payer
                ? l.splitRecurringReasonNotAMember
                : null,
            errorMaxLines: 3,
          ),
          isExpanded: true,
          items: [
            for (final member in members)
              DropdownMenuItem(value: member.userId, child: Text(member.name)),
            if (!names.containsKey(draft.payer))
              DropdownMenuItem(
                value: draft.payer,
                child: Text(
                  '${series?.payerName ?? widget.expense?.payerName ?? ''} '
                  '(${l.splitFormerMember})',
                ),
              ),
          ],
          onChanged: (user) => _change((d) => d.copyWith(payer: user)),
        ),
        gap,
        DropdownButtonFormField<String>(
          initialValue: draft.method,
          decoration: InputDecoration(labelText: l.splitMethod),
          items: [
            for (final method in splitMethods)
              DropdownMenuItem(
                value: method,
                child: Text(splitMethodLabel(l, method)),
              ),
          ],
          onChanged: (method) => _change((d) => d.copyWith(method: method)),
        ),
        gap,
        DropdownButtonFormField<String>(
          initialValue: draft.category ?? '',
          decoration: InputDecoration(labelText: l.splitCategory),
          isExpanded: true,
          items: [
            DropdownMenuItem(value: '', child: Text(l.budgetNoCategory)),
            for (final category in categories)
              DropdownMenuItem(
                value: category.key,
                child: Text(category.label, overflow: TextOverflow.ellipsis),
              ),
            if (draft.category case final key?
                when !categories.any((c) => c.key == key))
              DropdownMenuItem(value: key, child: Text(key)),
          ],
          onChanged: (key) => _change(
            (d) => d.copyWith(
              category: () => key == null || key.isEmpty ? null : key,
            ),
          ),
        ),
        gap,
        Text(l.splitParticipants, style: theme.textTheme.titleSmall),
        for (final user in draft.members)
          Row(
            children: [
              Checkbox(
                value: draft.participants.contains(user),
                onChanged: (on) => _change(
                  (d) => d.copyWith(
                    participants: on == true
                        ? {...d.participants, user}
                        : ({...d.participants}..remove(user)),
                  ),
                ),
              ),
              Expanded(child: Text(names[user] ?? '$user')),
              if (draft.method != 'equal')
                SizedBox(
                  width: 128,
                  child: TextFormField(
                    key: ValueKey('${draft.method}-$user'),
                    initialValue: draft.valueOf(user),
                    enabled: draft.participants.contains(user),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: switch (draft.method) {
                        'percentage' => '30',
                        'shares' => '1',
                        _ => splitShown(0, draft.shareDigits),
                      },
                      suffixText: switch (draft.method) {
                        'percentage' => '%',
                        'exact' => draft.shareCurrency,
                        _ => null,
                      },
                    ),
                    keyboardType: draft.method == 'shares'
                        ? TextInputType.number
                        : const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: draft.method == 'shares'
                        ? [FilteringTextInputFormatter.digitsOnly]
                        : null,
                    onChanged: (text) =>
                        _change((d) => d.withValue(user, text)),
                  ),
                ),
            ],
          ),
        const SizedBox(height: 4),
        Text(
          _fault == SplitFault.participants
              ? l.splitParticipantsRequired
              : hint,
          style: _fault == SplitFault.participants || _fault == SplitFault.split
              ? error
              : theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
        ),
        gap,
        TextFormField(
          initialValue: draft.notes,
          maxLength: 5000,
          minLines: 2,
          maxLines: 6,
          decoration: InputDecoration(labelText: l.splitNotes),
          textCapitalization: TextCapitalization.sentences,
          onChanged: (text) => _change((d) => d.copyWith(notes: text)),
        ),
        if (!widget.recurring && rights.attach) ...[
          gap,
          SplitReceiptsField(
            title: l.splitReceipts,
            hint: l.splitReceiptsHint,
            pending: l.splitReceiptPending,
            addLabel: l.inventoryReceiptAdd,
            receipts: [
              for (final id in draft.receipts)
                (documentId: id, name: _names[id] ?? ''),
            ],
            files: _files,
            busy: _saving,
            onRemove: (document) => _change(
              (d) => d.copyWith(receipts: [...d.receipts]..remove(document)),
            ),
            onRemoveFile: (key) =>
                setState(() => _files.removeWhere((f) => f.key == key)),
            onAdd: () => unawaited(_addReceipt(upload: rights.upload)),
          ),
        ],
        if (series != null) ...[
          gap,
          OutlinedButton(
            onPressed: _saving ? null : () => _deleteSeries(series),
            child: Text(l.delete),
          ),
        ],
      ],
    );
  }
}

/// "Zahlung eintragen": who paid whom how much, prefilled with the
/// person's first debt, else the first. Pops `true` once it went through.
class SplitPaymentSheet extends ConsumerStatefulWidget {
  const SplitPaymentSheet({
    required this.group,
    required this.debts,
    required this.members,
    required this.me,
    super.key,
  });

  final SplitGroup group;
  final List<SplitDebt> debts;
  final List<SplitMember> members;
  final int? me;

  @override
  ConsumerState<SplitPaymentSheet> createState() => _SplitPaymentSheetState();
}

class _SplitPaymentSheetState extends ConsumerState<SplitPaymentSheet> {
  final _key = const Uuid().v4();
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  int? _payer;
  int? _payee;
  late String _currency;
  String _filled = '';
  String? _fault;
  bool _saving = false;

  /// The proof: a document the household holds, or a file filed on
  /// registering the payment.
  BudgetReceipt? _proof;
  SplitPendingFile? _proofFile;
  SplitReceiptFiling? _filing;
  Future<Directory> Function()? _cache;

  @override
  void initState() {
    super.initState();
    final debts = widget.debts;
    final debt =
        debts.where((d) => d.fromId == widget.me).firstOrNull ??
        debts.firstOrNull;
    _currency = debt?.money.currency ?? widget.group.currency;
    _payer = debt?.fromId ?? widget.me;
    _payee =
        debt?.toId ??
        widget.members.where((m) => m.userId != _payer).firstOrNull?.userId;
    if (debt != null) _fill(debt);
  }

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    if (_cache case final cache?) {
      unawaited(cache().then(SharedContent.discard));
    }
    super.dispose();
  }

  Future<void> _addProof({required bool upload}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final got = await chooseSplitReceipt(
      context,
      ref,
      upload: upload,
      attached: const {},
      max: 1,
      say: (text) => setState(() => _fault = text),
      cache: (cache) => _cache = cache,
    );
    if (!mounted) return;
    setState(() {
      if (got.document case final document?) _proof = document;
      if (got.files.firstOrNull case final file?) _proofFile = file;
    });
  }

  void _fill(SplitDebt debt) {
    final (:minor, :digits) = debt.money.minor;
    _filled = splitShown(minor, digits);
    _amount.text = _filled;
    _currency = debt.money.currency;
  }

  /// A new payer takes over their debt, and its amount while the amount
  /// is still the one filled in.
  void _choosePayer(int? payer) => setState(() {
    _payer = payer;
    _fault = null;
    final debt = widget.debts.where((d) => d.fromId == payer).firstOrNull;
    if (debt == null) return;
    _payee = debt.toId;
    if (_amount.text == _filled) _fill(debt);
  });

  Future<void> _save() async {
    final l = context.l10n;
    final digits = currencyDigits(_currency);
    final minor = budgetSubscriptionMinor(_amount.text, digits);
    if (_payer == null || _payee == null || _payer == _payee) {
      setState(() => _fault = l.splitSettlementSamePerson);
      return;
    }
    if (minor == null || minor == 0) {
      setState(() => _fault = l.splitFaultAmount(digits));
      return;
    }
    final writer = ref.read(budgetWriterProvider);
    if (writer == null) {
      setState(
        () => _fault = splitWriteFailureText(l, BudgetWriteFailure.signedOut),
      );
      return;
    }
    setState(() {
      _saving = true;
      _fault = null;
    });
    var proof = _proof?.documentId;
    if (_proofFile case final file?) {
      final uploader = ref.read(documentUploaderProvider);
      if (uploader == null) {
        setState(() {
          _saving = false;
          _fault = splitWriteFailureText(l, BudgetWriteFailure.signedOut);
        });
        return;
      }
      final filing = _filing ??= SplitReceiptFiling(uploader);
      final outcome = await filing.file(
        [file],
        name: (file) =>
            splitProofName(l, group: widget.group.name, file: file.name),
        folderName: l.splitReceiptFolder,
      );
      if (!mounted) return;
      if (outcome.failure case final failure?) {
        setState(() {
          _saving = false;
          _fault = uploadFailureText(l, failure, maxSize: outcome.maxSize);
        });
        return;
      }
      proof = outcome.documents.first;
    }
    final notes = _notes.text.trim();
    final failure = await writer.settleSplit(
      group: widget.group.id,
      payer: _payer!,
      payee: _payee!,
      amount: splitDecimal(minor, digits),
      currency: _currency,
      notes: notes.isEmpty ? null : notes,
      proof: proof,
      key: _key,
    );
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _saving = false;
        _fault = splitWriteFailureText(l, failure);
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final same = _payer != null && _payer == _payee;
    final rights = splitReceiptRights(ref);
    final people = [
      for (final member in widget.members)
        DropdownMenuItem(value: member.userId, child: Text(member.name)),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.splitRegisterPayment, style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              initialValue: _payer,
              decoration: InputDecoration(labelText: l.splitPayer),
              items: people,
              onChanged: _choosePayer,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              key: ValueKey('payee-$_payee'),
              initialValue: _payee,
              decoration: InputDecoration(labelText: l.splitPayee),
              items: people,
              onChanged: (user) => setState(() {
                _payee = user;
                _fault = null;
              }),
            ),
            if (same) ...[
              const SizedBox(height: 8),
              Text(
                l.splitSettlementSamePerson,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              decoration: InputDecoration(
                labelText: l.splitAmount,
                suffixText: _currency,
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              maxLength: 5000,
              decoration: InputDecoration(labelText: l.splitNotes),
            ),
            if (rights.attach) ...[
              const SizedBox(height: 8),
              SplitReceiptsField(
                title: l.splitProof,
                hint: l.splitProofHint,
                pending: l.splitProofPending,
                addLabel: l.splitProofAdd,
                receipts: [?_proof],
                files: [?_proofFile],
                busy: _saving,
                onRemove: (_) => setState(() => _proof = null),
                onRemoveFile: (_) => setState(() => _proofFile = null),
                onAdd: _proof == null && _proofFile == null
                    ? () => unawaited(_addProof(upload: rights.upload))
                    : null,
              ),
            ],
            if (_fault case final fault?
                when fault != l.splitSettlementSamePerson || !same) ...[
              const SizedBox(height: 8),
              Text(fault, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving || same ? null : _save,
              child: Text(l.splitRegisterPayment),
            ),
          ],
        ),
      ),
    );
  }
}
