import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/budget/budget.dart';
import '../../core/budget/budget_draft.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/api/server_since.dart';
import '../../core/db/database.dart';
import '../../core/providers.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../tasks/tasks_screen.dart' show MemberAvatar, membersProvider;
import 'budget_actions.dart';
import 'budget_providers.dart';
import 'budget_series_end_sheet.dart';
import 'budget_split_fields.dart';
import 'split_expenses_screen.dart';

/// A new entry or transfer, or [entry] changed. Only with a connection;
/// where the entry belongs to a series, saving asks whether for it alone
/// or for every coming one.
class BudgetFormScreen extends ConsumerStatefulWidget {
  const BudgetFormScreen({super.key, this.entry, this.rhythm});

  /// The form for what its route was given: an entry, or a transfer as it
  /// was read for the form, with the rhythm of its series.
  factory BudgetFormScreen.of(Object? extra) => switch (extra) {
    final BudgetTransferRead read => BudgetFormScreen(
      entry: read.entry,
      rhythm: read.rhythm,
    ),
    final BudgetEntry entry => BudgetFormScreen(entry: entry),
    _ => const BudgetFormScreen(),
  };

  final BudgetEntry? entry;

  /// The rhythm of the series the transfer [entry] is part of, read with
  /// it: an occurrence does not carry it.
  final BudgetRhythm? rhythm;

  @override
  ConsumerState<BudgetFormScreen> createState() => _BudgetFormScreenState();
}

class _BudgetFormScreenState extends ConsumerState<BudgetFormScreen> {
  late final BudgetDraft _initial = widget.entry == null
      ? BudgetDraft(date: dayKey(ref.read(budgetTodayProvider)))
      : BudgetDraft.of(
          widget.entry!,
          rhythm: widget.rhythm,
          digits: budgetEntryDigits(
            ref.read(budgetHeldProvider).currencyOf(widget.entry!.accountId) ??
                ref.read(householdCurrencyProvider).value,
          ),
        );
  late BudgetDraft _draft = _initial;
  late final _amount = TextEditingController(text: _initial.amount);
  late final _title = TextEditingController(text: _initial.title);
  late final _count = TextEditingController(text: _initial.count);

  /// Names the try of filing a new entry: the server files it once.
  final _key = const Uuid().v4();
  bool _saving = false;
  bool _closing = false;
  bool _showFault = false;
  BudgetWriteFailure? _failure;

  /// Whether the new entry is split in a group as well: in the group
  /// chosen, how, and what is wrong with it.
  bool _splits = false;
  int? _splitGroup;
  int? _lastGroup;
  SplitExpenseDraft? _split;
  SplitFault? _splitFault;

  @override
  void initState() {
    super.initState();
    if (widget.entry == null) unawaited(_readLastGroup());
  }

  Future<void> _readLastGroup() async {
    final held = await ref.read(databaseProvider).readMeta(budgetSplitGroupKey);
    if (mounted) setState(() => _lastGroup = int.tryParse(held ?? ''));
  }

  /// Whether the entry as it stands can be split: a single booked expense.
  static bool _splittable(BudgetDraft draft) =>
      !draft.income && !draft.transfer && !draft.repeat && !draft.pending;

  /// The group a new entry is shared in: the one chosen, else the one of
  /// the last time, else the first.
  SplitGroup? _groupOf(List<SplitGroup> groups) =>
      groups.where((g) => g.id == _splitGroup).firstOrNull ??
      groups.where((g) => g.id == _lastGroup).firstOrNull ??
      groups.firstOrNull;

  /// The currency an entry on the account of [draft] is booked in.
  String _currencyOf(BudgetDraft draft) =>
      ref.read(budgetHeldProvider).currencyOf(draft.accountId) ??
      ref.read(householdCurrencyProvider).value ??
      'EUR';

  /// How the group shares the entry, with what the entry costs now.
  SplitExpenseDraft? _splitOf(BudgetDraft draft) {
    final mills = draft.mills;
    return _split?.copyWith(
      // The entry names it; the split only has to hold something.
      title: '-',
      amount: mills == null ? '' : budgetMillsText(mills),
      currency: _currencyOf(draft),
    );
  }

  /// Fills the split once the members of [group] are read: paid by the
  /// person, shared by those responsible who are in the group, else as the
  /// group does.
  void _startSplit(SplitGroup group, List<SplitMember> members) {
    _split ??= SplitExpenseDraft.prefilled(
      group: group,
      members: members,
      me: ref.read(budgetMeProvider),
      prefill: SplitPrefill(
        title: '',
        cents: 0,
        currency: group.currency,
        date: _draft.date,
        people: _draft.responsible,
      ),
    );
  }

  BudgetDraft get _current => _draft.copyWith(
    amount: _amount.text,
    title: _title.text,
    count: _count.text,
    digits: budgetEntryDigits(_currencyOf(_draft)),
  );

  bool get _dirty {
    final now = _current;
    return now.amount != _initial.amount ||
        now.title != _initial.title ||
        now.income != _initial.income ||
        now.transfer != _initial.transfer ||
        now.toAccountId != _initial.toAccountId ||
        now.date != _initial.date ||
        now.category != _initial.category ||
        now.subcategory != _initial.subcategory ||
        now.accountId != _initial.accountId ||
        now.visibility != _initial.visibility ||
        now.rhythmDiffers(_initial) ||
        now.pending != _initial.pending ||
        now.count != _initial.count ||
        now.endDiffers(_initial) ||
        _splits ||
        !_sameSet(now.responsible, _initial.responsible);
  }

  static bool _sameSet(List<int> a, List<int> b) =>
      a.length == b.length && a.toSet().containsAll(b);

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    _count.dispose();
    super.dispose();
  }

  void _change(BudgetDraft Function(BudgetDraft draft) change) =>
      setState(() => _draft = change(_draft));

  /// The title a transfer gets where the person gives none, as in the web
  /// app: "Umbuchung Giro → Sparbuch".
  String _transferTitle(BudgetDraft draft) {
    final accounts = ref.read(budgetHeldProvider).accounts;
    final l = context.l10n;
    return l.budgetTransferTitle(
      accounts[draft.accountId] ?? '?',
      accounts[draft.toAccountId] ?? '?',
    );
  }

  /// What an entry is called where the person gives no title, as the web
  /// app fills it in: what it was called, else the name of its
  /// subcategory, else that of its category. `null` until one is chosen.
  String? _entryTitle(BudgetDraft draft) {
    final before = widget.entry == null ? '' : _initial.title.trim();
    if (before.isNotEmpty) return before;
    if (draft.category.isEmpty) return null;
    final categories = ref.read(budgetHeldProvider).categories;
    final sub = draft.subcategory ?? '';
    if (sub.isNotEmpty) {
      return categories[draft.category]?.subcategories[sub] ?? sub;
    }
    return budgetCategoryLabel(context.l10n, categories, draft.category);
  }

  /// What stands under the title: what the entry is called without one.
  /// For an entry only while the field is empty.
  String? _titleHint(BudgetDraft draft) {
    // The field holds the title while the form is open, not the draft.
    final title = draft.transfer
        ? _transferTitle(draft)
        : _title.text.trim().isEmpty
        ? _entryTitle(draft)
        : null;
    return title == null ? null : context.l10n.budgetTransferTitleEmpty(title);
  }

  Future<void> _save() async {
    var draft = _current;
    if (draft.fault != null) {
      setState(() => _showFault = true);
      return;
    }
    // Never an empty title: a server up to 2.99 refuses a new entry
    // without one and, changing one, wipes the title it had (measured).
    if (!draft.transfer && draft.title.trim().isEmpty) {
      draft = draft.copyWith(title: _entryTitle(draft));
    }
    SplitGroup? group;
    SplitExpenseDraft? split;
    if (_splits && _splittable(draft)) {
      group = _groupOf(ref.read(splitGroupsProvider(false)).value ?? const []);
      split = _splitOf(draft);
      // Members still on their way: nobody to share with yet.
      final fault = split == null ? SplitFault.participants : split.fault;
      if (group == null || fault != null) {
        setState(() => _splitFault = fault);
        return;
      }
    }
    final writer = ref.read(budgetWriterProvider);
    if (writer == null) {
      setState(() => _failure = BudgetWriteFailure.signedOut);
      return;
    }
    final personal = ref.read(budgetModeProvider).value == 'personal';
    final entry = widget.entry;
    // Asked before the sending starts: the question is the person's turn.
    var series = false;
    if (entry != null) {
      // A rhythm is the series': it changes from today on. That of a
      // transfer stands at each of its entries, that of another series
      // only at its first.
      final ofSeries = draft.transfer
          ? entry.series
          : entry.seriesStart && draft.repeat;
      if (ofSeries && draft.rhythmDiffers(_initial)) {
        series = true;
      } else if (ofSeries &&
          budgetSeriesBody(
                entry,
                _initial,
                draft,
                personal: personal,
              ).keys.join() ==
              'end_date') {
        // Nothing but the end, which only the series has.
        series = true;
      } else if (entry.occurrence || (entry.seriesStart && draft.repeat)) {
        final l = context.l10n;
        final scope = await askBudgetScope(
          context,
          title: l.budgetScopeSave,
          series: l.budgetScopeComing,
          note: l.budgetScopeSaveNote,
        );
        if (!mounted || scope == null) return;
        series = scope == BudgetScopeChoice.series;
      }
    }
    setState(() {
      _saving = true;
      _failure = null;
    });
    // Whether the server keeps waiting what it was asked to: one up to
    // 2.100.0 takes the wish for an entry alone and books it (measured).
    var asked = false;
    bool? kept;
    Map<String, Object?> wish(Map<String, Object?> body) {
      asked = asked || body['is_pending'] == true;
      return body;
    }

    void read(Object? answer) {
      final data = answer is Map<String, dynamic> ? answer['data'] : null;
      if (data is! Map<String, dynamic>) return;
      final flag = data['is_pending'];
      kept = flag == true || flag == 1;
    }

    final BudgetWriteFailure? failure;
    final fallback = _transferTitle(draft);
    if (draft.transfer && entry == null) {
      failure = await writer.createTransfer(
        wish(
          budgetTransferBody(
            draft,
            fallbackTitle: fallback,
            personal: personal,
          ),
        ),
        key: _key,
        answered: read,
      );
    } else if (draft.transfer && series) {
      final body = budgetTransferSeriesBody(
        entry!,
        _initial,
        draft,
        fallbackTitle: fallback,
        personal: personal,
      );
      failure = body.isEmpty
          ? null
          : await writer.updateTransfer(entry.id!, body, series: true);
    } else if (draft.transfer) {
      failure = await writer.updateTransfer(
        entry!.id!,
        wish(
          budgetTransferBody(
            draft,
            fallbackTitle: fallback,
            personal: personal,
            create: false,
            entry: entry,
            before: _initial,
          ),
        ),
        answered: read,
      );
    } else if (entry == null) {
      failure = await writer.create(
        wish({
          ...budgetCreateBody(draft, personal: personal),
          'split': ?split?.entrySplit(group!.id),
        }),
        key: _key,
        answered: read,
      );
    } else if (series) {
      final body = budgetSeriesBody(entry, _initial, draft, personal: personal);
      var failed = body.isEmpty
          ? null
          : await writer.update(entry.id!, body, series: true);
      // Whether this entry waits is its own: the series does not take it
      // and sets its coming entries as the series is.
      final wait = budgetWaitBody(entry, draft);
      if (failed == null && wait.isNotEmpty) {
        failed = await writer.update(entry.id!, wish(wait), answered: read);
      }
      failure = failed;
    } else {
      failure = await writer.update(
        entry.id!,
        wish(
          budgetEntryBody(entry, draft, personal: personal, before: _initial),
        ),
        answered: read,
      );
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _failure = failure;
      _closing = failure == null;
    });
    if (failure == null && split != null) {
      unawaited(
        ref
            .read(databaseProvider)
            .writeMeta(budgetSplitGroupKey, '${group!.id}'),
      );
    }
    if (failure != null || !context.canPop()) return;
    final messenger = ScaffoldMessenger.of(context);
    final added = context.l10n.budgetSplitAdded;
    final booked = context.l10n.budgetWaitsUnknown;
    context.pop(true);
    if (asked && kept == false) {
      messenger.showSnackBar(SnackBar(content: Text(booked)));
    }
    if (split != null) {
      messenger.showSnackBar(SnackBar(content: Text(added)));
    }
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

  Future<void> _pickDate() async {
    final now = ref.read(budgetTodayProvider);
    final day = DateTime.parse(_draft.date);
    final picked = await showDatePicker(
      context: context,
      initialDate: day,
      firstDate: DateTime(now.year - 30),
      lastDate: DateTime(now.year + 30),
    );
    if (picked == null || !mounted) return;
    _change((draft) => draft.copyWith(date: dayKey(picked)));
  }

  Future<void> _pickEnd() async {
    final from = DateTime.parse(_draft.beginsOn);
    final held = _draft.end;
    final day = held == null ? from : DateTime.parse(held);
    final picked = await showDatePicker(
      context: context,
      initialDate: day.isBefore(from) ? from : day,
      firstDate: from,
      lastDate: DateTime(from.year + 60),
    );
    if (picked == null || !mounted) return;
    _change((draft) => draft.copyWith(end: () => dayKey(picked)));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final entry = widget.entry;
    return FormGuard(
      canPop: _closing || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(entry == null ? l.budgetNew : l.budgetEdit),
          actions: [
            if (_saving)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              TextButton(onPressed: _save, child: Text(l.save)),
          ],
        ),
        body: AbsorbPointer(absorbing: _saving, child: _fields(context)),
      ),
    );
  }

  Widget _fields(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final entry = widget.entry;
    final draft = _draft;
    final fault = _showFault ? _current.fault : null;
    final failure = _failure;
    final held = ref.watch(budgetHeldProvider);
    final personal = ref.watch(budgetModeProvider).value == 'personal';
    final currency = budgetCurrencyOf(ref, draft.accountId);
    final symbol = NumberFormat.simpleCurrency(
      locale: l.localeName,
      name: currency,
    ).currencySymbol;

    // The categories of the kind chosen; one the device does not know
    // stays on offer for the entry that carries it.
    final categories = [
      for (final category in held.categories.values)
        if (category.income == draft.income) category,
    ];
    final known = categories.any((c) => c.key == draft.category);
    final category = held.categories[draft.category];
    final subs = category?.subcategories ?? const <String, String>{};
    final subKnown =
        draft.subcategory == null || subs.containsKey(draft.subcategory);
    // Only active accounts are offered; the one an entry is on stays.
    final accounts = {
      for (final account in held.accountList)
        if (!account.archived || account.id == draft.accountId)
          account.id: account.name,
    };
    final members = ref.watch(membersProvider).value ?? const <MemberRow>[];

    // A transfer moves between two active accounts; an entry stays what
    // it is, and so does a transfer.
    final active = [
      for (final account in held.accountList)
        if (!account.archived) account,
    ];
    final wasTransfer = entry?.transfer ?? false;
    // The payment of a loan keeps the direction of its loan.
    final ofLoan = entry?.loan ?? false;
    // The rhythm of a transfer in a series is known where it was read
    // with it, or at its first entry.
    final transferRhythm =
        wasTransfer &&
        entry!.series &&
        (widget.rhythm != null || entry.seriesStart);
    final offersTransfer = entry == null ? active.length >= 2 : wasTransfer;
    // "Book only after confirmation" stands before the rhythm, as in the
    // web app: it holds for an entry alone as well. With a transfer in a
    // series and the payment of a loan it is the series' and stays with
    // the rhythm; a payment alone never waits.
    final waitsAbove = !ofLoan && !(wasTransfer && entry!.series);
    final kind = draft.transfer
        ? _Kind.transfer
        : draft.income
        ? _Kind.income
        : _Kind.expense;
    // The accounts a transfer may name: the active ones, and those it
    // names already.
    final transferAccounts = {
      for (final account in held.accountList)
        if (!account.archived ||
            account.id == draft.accountId ||
            account.id == draft.toAccountId)
          account.id: account.name,
    };

    // The end of a series and the split of a new entry.
    final since = ref.watch(serverSinceProvider((2, 104))).value ?? false;
    final groups = since && entry == null
        ? ref.watch(splitGroupsProvider(false)).value ?? const <SplitGroup>[]
        : const <SplitGroup>[];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        ..._kindPicker(
          offersTransfer: offersTransfer,
          wasTransfer: wasTransfer,
          ofLoan: ofLoan,
          kind: kind,
          active: active,
          held: held,
        ),
        ..._amountTitleDate(symbol: symbol, draft: draft),
        ..._transferAccountFields(
          draft: draft,
          transferAccounts: transferAccounts,
        ),
        ..._categoryFields(
          draft: draft,
          categories: categories,
          known: known,
          held: held,
          subs: subs,
          subKnown: subKnown,
        ),
        ..._accountAndResponsible(
          draft: draft,
          accounts: accounts,
          members: members,
        ),
        ..._visibilityField(personal: personal, draft: draft),
        const SizedBox(height: 8),
        ..._rhythmFields(
          waitsAbove: waitsAbove,
          entry: entry,
          wasTransfer: wasTransfer,
          transferRhythm: transferRhythm,
          ofLoan: ofLoan,
          draft: draft,
          fault: fault,
          ends: since,
        ),
        if (groups.isNotEmpty && _splittable(draft))
          ..._splitFields(draft, groups),
        if (failure != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              budgetWriteFailureText(l, failure),
              style: TextStyle(color: scheme.error),
            ),
          ),
      ],
    );
  }

  /// Expense, income or transfer.
  List<Widget> _kindPicker({
    required bool offersTransfer,
    required bool wasTransfer,
    required bool ofLoan,
    required _Kind kind,
    required List<BudgetAccount> active,
    required BudgetHeld held,
  }) {
    final l = context.l10n;
    return [
      SegmentedButton<_Kind>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(
            value: _Kind.expense,
            label: Text(l.budgetExpense),
            // Three kinds fit a phone in words alone.
            icon: offersTransfer ? null : const Icon(Icons.trending_down),
            enabled: !wasTransfer && !ofLoan,
          ),
          ButtonSegment(
            value: _Kind.income,
            label: Text(l.budgetIncomeOne),
            icon: offersTransfer ? null : const Icon(Icons.trending_up),
            enabled: !wasTransfer && !ofLoan,
          ),
          if (offersTransfer)
            ButtonSegment(value: _Kind.transfer, label: Text(l.budgetTransfer)),
        ],
        selected: {kind},
        onSelectionChanged: (chosen) => _change((draft) {
          final to = chosen.first;
          if (to == kind) return draft;
          if (to == _Kind.transfer) {
            final from = draft.accountId ?? active.first.id;
            // As the web app proposes: what is moved is saved, and in a
            // budget of one's own a transfer is one's own at first.
            final expense = [
              for (final category in held.categories.values)
                if (!category.income) category,
            ];
            final saving =
                expense
                    .where((c) => c.key == budgetTransferCategory)
                    .firstOrNull ??
                expense.firstOrNull;
            final savingSubs =
                saving?.subcategories ?? const <String, String>{};
            return draft.copyWith(
              transfer: true,
              income: false,
              category: saving?.key ?? '',
              subcategory: () =>
                  savingSubs.containsKey(budgetTransferSubcategory)
                  ? budgetTransferSubcategory
                  : savingSubs.keys.firstOrNull,
              visibility: 'private',
              accountId: () => from,
              toAccountId: () => active
                  .firstWhere(
                    (account) => account.id != from,
                    orElse: () => active.first,
                  )
                  .id,
            );
          }
          return draft.copyWith(
            transfer: false,
            income: to == _Kind.income,
            category: '',
            subcategory: () => null,
            visibility: draft.transfer ? 'shared' : null,
            toAccountId: () => null,
          );
        }),
      ),
      if (ofLoan) _hint(l.budgetLoanPaymentTypeLocked),
    ];
  }

  /// Amount, title and day.
  List<Widget> _amountTitleDate({
    required String symbol,
    required BudgetDraft draft,
  }) {
    final l = context.l10n;
    return [
      const SizedBox(height: 16),
      TextField(
        controller: _amount,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
        decoration: InputDecoration(
          labelText: l.budgetAmount,
          suffixText: symbol,
          border: const OutlineInputBorder(),
          errorText: _faultText(
            BudgetDraftFault.amount,
            switch (budgetEntryDigits(_currencyOf(draft))) {
              2 => l.budgetFaultAmount,
              final digits => l.splitFaultAmount(digits),
            },
          ),
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _title,
        maxLength: budgetTitleMax,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: l.budgetTitle,
          border: const OutlineInputBorder(),
          helperText: _titleHint(draft),
          errorText: _faultText(BudgetDraftFault.title, l.budgetFaultTitle),
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 8),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.event_outlined),
        title: Text(l.budgetDetailDate),
        subtitle: Text(numericDate(DateTime.parse(draft.date))),
        trailing: const Icon(Icons.edit_calendar_outlined),
        onTap: _pickDate,
      ),
      const SizedBox(height: 8),
    ];
  }

  /// The two accounts of a transfer.
  List<Widget> _transferAccountFields({
    required BudgetDraft draft,
    required Map<int, String> transferAccounts,
  }) {
    final l = context.l10n;
    return [
      if (draft.transfer) ...[
        DropdownButtonFormField<int>(
          initialValue: draft.accountId,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: l.budgetTransferFrom,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final account in transferAccounts.entries)
              DropdownMenuItem(value: account.key, child: Text(account.value)),
          ],
          onChanged: (id) =>
              _change((draft) => draft.copyWith(accountId: () => id)),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          initialValue: draft.toAccountId,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: l.budgetTransferTo,
            border: const OutlineInputBorder(),
            errorText: _faultText(
              BudgetDraftFault.accounts,
              l.budgetTransferChooseAccounts,
            ),
            errorMaxLines: 2,
          ),
          items: [
            for (final account in transferAccounts.entries)
              DropdownMenuItem(value: account.key, child: Text(account.value)),
          ],
          onChanged: (id) =>
              _change((draft) => draft.copyWith(toAccountId: () => id)),
        ),
        const SizedBox(height: 16),
      ],
    ];
  }

  /// The category and, where it has some, its subcategory.
  List<Widget> _categoryFields({
    required BudgetDraft draft,
    required List<BudgetCategory> categories,
    required bool known,
    required BudgetHeld held,
    required Map<String, String> subs,
    required bool subKnown,
  }) {
    final l = context.l10n;
    return [
      // Of a transfer the category of the side that leaves.
      if (!draft.transfer || categories.isNotEmpty || !known)
        DropdownButtonFormField<String>(
          key: ValueKey('category-${draft.income}-${draft.transfer}'),
          initialValue: draft.category.isEmpty ? null : draft.category,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: l.budgetDetailCategory,
            border: const OutlineInputBorder(),
            errorText: _faultText(
              BudgetDraftFault.category,
              l.budgetFaultCategory,
            ),
          ),
          items: [
            for (final category in categories)
              DropdownMenuItem(
                value: category.key,
                child: Text(category.label),
              ),
            if (!known && draft.category.isNotEmpty)
              DropdownMenuItem(
                value: draft.category,
                child: Text(
                  budgetCategoryLabel(l, held.categories, draft.category),
                ),
              ),
          ],
          onChanged: (key) {
            if (key == null) return;
            final subs = held.categories[key]?.subcategories;
            _change(
              (draft) => draft.copyWith(
                category: key,
                // As the server does: the first, where none is named.
                subcategory: () =>
                    subs == null || subs.isEmpty ? null : subs.keys.first,
              ),
            );
          },
        ),
      if (subs.isNotEmpty || !subKnown) ...[
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          key: ValueKey('sub-${draft.category}'),
          initialValue: draft.subcategory,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: l.budgetSubcategory,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final sub in subs.entries)
              DropdownMenuItem(value: sub.key, child: Text(sub.value)),
            if (!subKnown)
              DropdownMenuItem(
                value: draft.subcategory,
                child: Text(draft.subcategory!),
              ),
          ],
          onChanged: (key) =>
              _change((draft) => draft.copyWith(subcategory: () => key)),
        ),
      ],
    ];
  }

  /// The account of an entry and who is responsible for it.
  List<Widget> _accountAndResponsible({
    required BudgetDraft draft,
    required Map<int, String> accounts,
    required List<MemberRow> members,
  }) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;
    return [
      if (!draft.transfer) ...[
        if (accounts.isNotEmpty || draft.accountId != null) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<int?>(
            initialValue: draft.accountId,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l.budgetDetailAccount,
              border: const OutlineInputBorder(),
            ),
            items: [
              DropdownMenuItem(value: null, child: Text(l.budgetNoAccount)),
              for (final account in accounts.entries)
                DropdownMenuItem(
                  value: account.key,
                  child: Text(account.value),
                ),
              if (draft.accountId case final id? when !accounts.containsKey(id))
                DropdownMenuItem(value: id, child: Text(l.budgetOtherAccount)),
            ],
            onChanged: (id) =>
                _change((draft) => draft.copyWith(accountId: () => id)),
          ),
        ],
        if (members.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            l.budgetDetailResponsible,
            style: theme.textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final member in members)
                FilterChip(
                  avatar: MemberAvatar(member: member, radius: 10),
                  showCheckmark: false,
                  label: Text(member.displayName),
                  selected: draft.responsible.contains(member.id),
                  onSelected: (selected) => _change(
                    (draft) => draft.copyWith(
                      responsible: selected
                          ? [...draft.responsible, member.id]
                          : [
                              for (final id in draft.responsible)
                                if (id != member.id) id,
                            ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    ];
  }

  /// Who sees the entry, in a budget of one's own.
  List<Widget> _visibilityField({
    required bool personal,
    required BudgetDraft draft,
  }) {
    final l = context.l10n;
    return [
      if (personal) ...[
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          key: ValueKey('visibility-${draft.transfer}'),
          initialValue: draft.visibility,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: l.budgetDetailVisibility,
            border: const OutlineInputBorder(),
          ),
          items: [
            DropdownMenuItem(
              value: 'shared',
              child: Text(l.budgetVisibilityShared),
            ),
            DropdownMenuItem(
              value: 'shared_amount',
              child: Text(l.budgetVisibilitySharedAmount),
            ),
            DropdownMenuItem(
              value: 'private',
              child: Text(l.budgetVisibilityPrivate),
            ),
          ],
          onChanged: (value) =>
              _change((draft) => draft.copyWith(visibility: value ?? 'shared')),
        ),
      ],
    ];
  }

  /// Whether the entry waits for a confirmation and whether it repeats.
  List<Widget> _rhythmFields({
    required bool waitsAbove,
    required BudgetEntry? entry,
    required bool wasTransfer,
    required bool transferRhythm,
    required bool ofLoan,
    required BudgetDraft draft,
    required BudgetDraftFault? fault,
    required bool ends,
  }) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return [
      if (waitsAbove) _waitsTile(),
      if (entry != null && entry.occurrence && !wasTransfer)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.repeat),
          title: Text(l.budgetSeries),
          subtitle: Text(l.budgetOccurrenceHint),
        )
      // A transfer of its own does not become a series afterwards, and
      // one in a series shows the rhythm read with it at each of its
      // entries. Nor does the payment of a loan become one: what a
      // series made of it would look like payments and pay nothing off
      // (measured). One the web app made a series keeps the switch, to
      // end it.
      else if (wasTransfer
          ? transferRhythm
          : (!ofLoan || entry!.seriesStart)) ...[
        // The series of a transfer does not end here: the server
        // refuses it, deleting the series does it.
        if (!wasTransfer)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.repeat),
            title: Text(l.budgetRepeat),
            value: draft.repeat,
            onChanged: (on) => _change((draft) => draft.copyWith(repeat: on)),
          )
        else
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.repeat),
            title: Text(l.budgetSeries),
          ),
        if (draft.repeat) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 96,
                child: TextField(
                  controller: _count,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: l.budgetEvery,
                    border: const OutlineInputBorder(),
                    errorText: _faultText(BudgetDraftFault.count, ''),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: draft.interval,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'weekly',
                      child: Text(l.budgetWeeks),
                    ),
                    DropdownMenuItem(
                      value: 'monthly',
                      child: Text(l.budgetMonths),
                    ),
                    DropdownMenuItem(
                      value: 'yearly',
                      child: Text(l.budgetYears),
                    ),
                  ],
                  onChanged: (value) => _change(
                    (draft) => draft.copyWith(interval: value ?? 'monthly'),
                  ),
                ),
              ),
            ],
          ),
          if (fault == BudgetDraftFault.count)
            _hint(l.budgetFaultCount, color: scheme.error),
          // Not for a transfer: it moves what was paid.
          if (!draft.transfer)
            SwitchListTile(
              key: const ValueKey('budget smoothed'),
              contentPadding: EdgeInsets.zero,
              title: Text(l.budgetSmoothed),
              subtitle: Text(l.budgetSmoothedHint),
              value: draft.smoothed,
              onChanged: (on) =>
                  _change((draft) => draft.copyWith(smoothed: on)),
            ),
          if (!waitsAbove) _waitsTile(),
          if (ends && !draft.transfer) ...[
            BudgetSeriesEndTile(
              end: draft.end,
              onPick: _pickEnd,
              onClear: () =>
                  _change((draft) => draft.copyWith(end: () => null)),
            ),
            if (fault == BudgetDraftFault.end)
              _hint(
                draft.seriesFrom == null
                    ? l.budgetSeriesEndEarly
                    : l.budgetSeriesEndEarlyDay(
                        numericDate(DateTime.parse(draft.beginsOn)),
                      ),
                color: scheme.error,
              )
            else if (draft.end != null)
              _hint(l.budgetSeriesEndOnHint),
          ],
        ],
        if (entry != null && (entry.seriesStart || wasTransfer))
          _hint(draft.repeat ? l.budgetRhythmHint : l.budgetSeriesEndHint),
      ],
    ];
  }

  /// Whether and how the new entry is shared in one of [groups].
  List<Widget> _splitFields(BudgetDraft draft, List<SplitGroup> groups) {
    final group = _groupOf(groups)!;
    if (_splits) {
      final members = ref.watch(splitMembersProvider(group.id)).value;
      if (members != null) _startSplit(group, members);
    }
    final split = _splitOf(_current);
    return [
      BudgetSplitFields(
        on: _splits,
        groups: groups,
        group: group,
        draft: split,
        fault: _splitFault,
        onSwitch: (on) => setState(() {
          _splits = on;
          // Those responsible at the moment of switching on share it.
          _split = null;
          _splitFault = null;
        }),
        onGroup: (chosen) => setState(() {
          _splitGroup = chosen.id;
          _split = null;
          _splitFault = null;
        }),
        onChange: (change) => setState(() {
          final held = _split;
          if (held != null) _split = change(held);
          _splitFault = null;
        }),
      ),
      if (_splitFault == SplitFault.amount && split != null)
        _hint(
          context.l10n.splitFaultAmount(split.digits),
          color: Theme.of(context).colorScheme.error,
        ),
    ];
  }

  Widget _hint(String text, {Color? color}) {
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: color ?? scheme.onSurfaceVariant,
        ),
      ),
    );
  }

  String? _faultText(BudgetDraftFault which, String text) {
    final fault = _showFault ? _current.fault : null;
    return fault == which ? text : null;
  }

  /// One switch for both: without a rhythm this entry waits, with one
  /// every entry the series makes. A new entry keeps what was chosen when
  /// the rhythm is switched; one that is changed shows what is stored for
  /// the other kind, so that ending a series which waits does not make
  /// its first, booked payment wait.
  Widget _waitsTile() {
    final l = context.l10n;
    final draft = _draft;
    final entry = widget.entry;
    return SwitchListTile(
      key: const ValueKey('budget waits'),
      contentPadding: EdgeInsets.zero,
      title: Text(l.budgetConfirmEach),
      subtitle: Text(
        draft.repeat ? l.budgetConfirmEachHint : l.budgetConfirmSingleHint,
      ),
      value: draft.waits,
      onChanged: (on) => _change(
        (draft) => entry == null
            ? draft.copyWith(confirm: on, pending: on)
            : draft.repeat
            ? draft.copyWith(confirm: on)
            : draft.copyWith(pending: on),
      ),
    );
  }
}

/// What an entry of the form is.
enum _Kind { expense, income, transfer }
