import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/account/household_region.dart';
import '../../core/account/own_account.dart';
import '../../core/api/server_since.dart';
import '../../core/budget/budget.dart';
import '../../core/budget/budget_writer.dart';
import '../../core/documents/document_source.dart';
import '../../core/look/clock.dart';
import '../../core/money/money.dart';
import '../../core/widgets/color_dots.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart'
    show documentSourceFailureText, documentSourceProvider;
import 'budget_providers.dart';
import 'budget_subscription_logo_page.dart';
import 'budget_subscriptions_screen.dart';
import 'split_expense_form_screen.dart' show askSplitMissed, splitDateText;

/// What the form says to a reason, the server's or its own checks', for
/// an amount in [currency].
String budgetSubscriptionRefusalText(
  AppLocalizations l,
  String? reason, {
  required String currency,
}) => switch (reason) {
  'subscription_name_invalid' => l.budgetSubscriptionFaultName,
  'subscription_description_invalid' || 'subscription_notes_invalid' =>
    l.budgetSubscriptionFaultTooLong(budgetSubscriptionTextMax),
  'subscription_username_invalid' => l.budgetSubscriptionFaultTooLong(
    budgetSubscriptionUsernameMax,
  ),
  'subscription_amount_invalid' => l.budgetSubscriptionFaultAmount(
    currencyDigits(currency),
  ),
  'subscription_interval_invalid' => l.budgetSubscriptionFaultRange(1, 365),
  'subscription_next_payment_invalid' => l.budgetSubscriptionFaultNextPayment,
  'subscription_reminder_days_invalid' => l.budgetSubscriptionFaultRange(
    0,
    365,
  ),
  'subscription_end_date_invalid' => l.budgetSubscriptionFaultEndDate,
  'subscriptions_end_before_next_payment' =>
    l.budgetSubscriptionEndBeforeNextPayment,
  'subscription_end_count_invalid' => l.budgetSubscriptionFaultRange(1, 1200),
  'subscriptions_occurrence_count_too_low' =>
    l.budgetSubscriptionOccurrenceCountTooLow,
  'subscriptions_selected_category_not_found' =>
    l.budgetSubscriptionCategoryGone,
  'subscriptions_selected_payment_method_not_found' =>
    l.budgetSubscriptionPaymentMethodGone,
  'subscriptions_account_not_found' => l.budgetSubscriptionAccountGone,
  'subscriptions_no_exchange_rate' => l.budgetSubscriptionNoExchangeRate,
  'subscriptions_logo_content_mismatch' => l.budgetSubscriptionLogoMismatch,
  'subscription_logo_too_large' => l.budgetSubscriptionLogoTooLarge,
  'subscription_logo_type' => l.budgetSubscriptionLogoType,
  _ => l.budgetSubscriptionSaveFailed,
};

/// Whether the person may change [subscription]: with the right to write,
/// and where the budget is personal only an own one, as the server lets.
bool budgetSubscriptionMayChange(
  WidgetRef ref,
  BudgetSubscription subscription,
) {
  if (!ref.watch(budgetMayWriteProvider)) return false;
  if (ref.watch(budgetModeProvider).value != 'personal') return true;
  final me = ref.watch(budgetMeProvider);
  return me != null &&
      (subscription.ownerId == me || subscription.createdBy == me);
}

/// The fields behind "Weitere Angaben".
const _moreFields = {
  BudgetSubscriptionField.category,
  BudgetSubscriptionField.paymentMethod,
  BudgetSubscriptionField.username,
  BudgetSubscriptionField.notes,
};

/// Adds a subscription or changes the one numbered [subscriptionId], with
/// the fields of the web app's subscription dialog. With a connection
/// only.
class BudgetSubscriptionFormScreen extends ConsumerStatefulWidget {
  const BudgetSubscriptionFormScreen({this.subscriptionId, super.key});

  final int? subscriptionId;

  @override
  ConsumerState<BudgetSubscriptionFormScreen> createState() =>
      _BudgetSubscriptionFormScreenState();
}

class _BudgetSubscriptionFormScreenState
    extends ConsumerState<BudgetSubscriptionFormScreen> {
  final _key = const Uuid().v4();
  final _fieldKeys = {
    for (final f in BudgetSubscriptionField.values) f: GlobalKey(),
  };
  bool _ready = false;
  BudgetSubscription? _subscription;
  late BudgetSubscriptionDraft _initial;
  late BudgetSubscriptionDraft _draft;
  bool _more = false;
  bool _saving = false;
  bool _closing = false;

  /// The server renews by itself and keeps "running" and "booked" apart
  /// (from 2.104.0).
  bool _since = false;

  /// Asks for the payments from before once it is saved.
  bool _addHistory = false;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Shows [text] over the fields, and the top of the form with it: it
  /// belongs to no field the person might be at.
  void _say(String text) {
    setState(() => _message = text);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      unawaited(
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  /// The reason that keeps it from going, shown at its field.
  String? _fault;

  /// A failure that belongs to no field.
  String? _message;

  bool get _adding => widget.subscriptionId == null;
  bool get _dirty => _draft != _initial || _addHistory;

  /// Takes the subscriptions and the choices as read, once.
  void _start(
    BudgetSubscriptions all,
    BudgetSubscriptionMeta meta, {
    required bool since,
  }) {
    if (_ready) return;
    _ready = true;
    _since = since;
    final id = widget.subscriptionId;
    final subscription = id == null
        ? null
        : all.subscriptions.where((s) => s.id == id).firstOrNull;
    _subscription = subscription;
    final today = ref.read(budgetTodayProvider);
    var draft = subscription == null
        ? BudgetSubscriptionDraft(
            currency: all.baseCurrency,
            nextPayment: DateFormat('yyyy-MM-dd').format(today),
          )
        : BudgetSubscriptionDraft.of(subscription);
    // A choice deleted since shows as none, and goes as none.
    if (!meta.categories.any((c) => c.id == draft.categoryId)) {
      draft = draft.copyWith(categoryId: () => null);
    }
    if (!meta.paymentMethods.any((p) => p.id == draft.paymentMethodId)) {
      draft = draft.copyWith(paymentMethodId: () => null);
    }
    if (!meta.accounts.any((a) => a.id == draft.accountId)) {
      draft = draft.copyWith(accountId: () => null);
    }
    _initial = _draft = draft;
    _more = draft.hasMore(
      personal: meta.mode == 'personal',
      withEnabled: !since,
    );
  }

  void _change(BudgetSubscriptionDraft Function(BudgetSubscriptionDraft) f) {
    setState(() {
      _draft = f(_draft);
      if (_fault != null && budgetSubscriptionRefusalField(_fault!) != null) {
        _fault = null;
      }
    });
  }

  void _show(String reason) {
    final field = budgetSubscriptionRefusalField(reason);
    setState(() {
      _fault = field == null ? null : reason;
      _message = field == null
          ? budgetSubscriptionRefusalText(
              context.l10n,
              reason,
              currency: _draft.currency,
            )
          : null;
      if (_moreFields.contains(field)) _more = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = field == null ? null : _fieldKeys[field]?.currentContext;
      if (target != null && target.mounted) {
        unawaited(
          Scrollable.ensureVisible(
            target,
            alignment: 0.2,
            duration: const Duration(milliseconds: 200),
          ),
        );
      } else if (_scroll.hasClients) {
        // No field, or one at the top not built while the person is far
        // below: the top of the form shows it.
        unawaited(
          _scroll.animateTo(
            0,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          ),
        );
      }
    });
  }

  /// The chosen category, way of paying or account is gone: the choices
  /// are read anew and the field stands on none, as the web app does.
  void _choiceGone(String reason) {
    ProviderScope.containerOf(
      context,
      listen: false,
    ).invalidate(budgetSubscriptionMetaProvider);
    _draft = switch (reason) {
      'subscriptions_selected_category_not_found' => _draft.copyWith(
        categoryId: () => null,
      ),
      'subscriptions_selected_payment_method_not_found' => _draft.copyWith(
        paymentMethodId: () => null,
      ),
      _ => _draft.copyWith(accountId: () => null),
    };
    _show(reason);
  }

  Future<void> _save(BudgetSubscriptionMeta meta) async {
    final l = context.l10n;
    final fault = _draft.fault();
    if (fault != null) {
      _show(fault);
      return;
    }
    final writer = ref.read(budgetWriterProvider);
    if (writer == null) {
      _say(budgetWriteFailureText(l, BudgetWriteFailure.signedOut));
      return;
    }
    setState(() {
      _saving = true;
      _fault = null;
      _message = null;
    });
    final (:asked, :missed) = _since
        ? await _askMissed()
        : (asked: true, missed: null);
    if (!mounted) return;
    setState(() => _saving = asked);
    if (!asked) return;
    final (:failure, :reason, :subscription) = await writer.saveSubscription(
      _subscription?.id,
      _draft.body(
        withAccount: meta.accounts.isNotEmpty,
        personal: meta.mode == 'personal',
        withRenewal: _since,
        missed: missed,
      ),
      key: _key,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure == BudgetWriteFailure.refused) {
      switch (reason) {
        case 'subscriptions_selected_category_not_found' ||
            'subscriptions_selected_payment_method_not_found' ||
            'subscriptions_account_not_found':
          _choiceGone(reason!);
        default:
          _show(reason ?? '');
      }
      return;
    }
    if (failure != null) {
      _say(
        failure == BudgetWriteFailure.gone
            ? l.budgetSubscriptionGone
            : budgetWriteFailureText(l, failure),
      );
      return;
    }
    _close(
      _adding ? l.budgetSubscriptionAddedToast : l.budgetSubscriptionSavedToast,
      history: _since && _addHistory && _draft.bookExpense
          ? subscription?.id
          : null,
    );
  }

  /// Asks what becomes of payments from before today where the server is to
  /// book by itself from now on; not [asked] where the person went back or
  /// what is paid by now could not be read.
  Future<({bool asked, String? missed})> _askMissed() async {
    final l = context.l10n;
    final today = DateFormat('yyyy-MM-dd')
        .format(ref.read(budgetTodayProvider));
    var open = _draft.missedPayments(_subscription, today);
    if (open == null) return (asked: true, missed: null);
    final subscription = _subscription;
    if (subscription != null) {
      // What is paid by now, not when the form was opened: somebody else or
      // the server may have booked since.
      try {
        final all = await ref.read(budgetReaderProvider)?.subscriptions();
        if (!mounted) return (asked: false, missed: null);
        final now = all?.subscriptions
            .where((s) => s.id == subscription.id)
            .firstOrNull;
        open = _draft.missedPayments(now ?? subscription, today);
      } on Object catch (error) {
        if (mounted) _say(budgetFailureText(l, error));
        return (asked: false, missed: null);
      }
    }
    if (open == null) return (asked: true, missed: null);
    final (:count, :next, :over) = open;
    // All of it is paid: nothing to ask. Keeping the day lets the server
    // move over it to the end.
    if (count == 0) return (asked: true, missed: over ? 'book' : null);
    final from = splitDateText(_draft.nextPayment);
    setState(() => _saving = false);
    final answer = await askSplitMissed(
      context,
      title: l.splitRecurringPastQuestion,
      detail: l.splitRecurringPastDetail(count, from),
      skip: over ? null : l.splitRecurringPastSkip(splitDateText(next)),
      book: l.splitRecurringMissedBook(from),
    );
    return (asked: answer != null, missed: answer);
  }

  /// Leaves with [toast], the list read anew; on to the earlier payments of
  /// the subscription numbered [history], if any.
  void _close(String toast, {int? history}) {
    ProviderScope.containerOf(
      context,
      listen: false,
    ).invalidate(budgetSubscriptionsProvider);
    setState(() => _closing = true);
    final messenger = ScaffoldMessenger.of(context);
    if (history != null) {
      context.pushReplacement('/more/budget/subscriptions/$history/history');
    } else if (context.canPop()) {
      context.pop(true);
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(toast)));
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final subscription = _subscription;
    if (subscription == null) return;
    final sure = await confirmAction(
      context,
      title: l.budgetSubscriptionDelete,
      detail: l.budgetSubscriptionDeleteConfirm(subscription.name),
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
        : await writer.deleteSubscription(subscription.id);
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure != null) {
      _say(budgetWriteFailureText(l, failure));
      return;
    }
    _close(l.budgetSubscriptionDeleted(subscription.name));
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

  /// Picks a day for [day], `YYYY-MM-DD`, starting at [shown].
  Future<void> _pickDay(
    String shown,
    String help,
    BudgetSubscriptionDraft Function(BudgetSubscriptionDraft, String) set,
  ) async {
    // Else the keyboard comes back for the last field once the dialog
    // closes.
    FocusManager.instance.primaryFocus?.unfocus();
    final today = ref.read(budgetTodayProvider);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(shown) ?? today,
      firstDate: DateTime(2000),
      lastDate: DateTime(today.year + 50, 12, 31),
      helpText: help,
    );
    if (picked == null || !mounted) return;
    _change((d) => set(d, DateFormat('yyyy-MM-dd').format(picked)));
  }

  /// Takes a picture the person chooses as the logo, unchanged: PNG,
  /// JPEG or WebP up to the size the web app takes.
  Future<void> _upload() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    void say(String text) => messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
    FocusManager.instance.primaryFocus?.unfocus();
    final got = await ref.read(documentSourceProvider).pick(const [
      'image/png',
      'image/jpeg',
      'image/webp',
    ], max: 1);
    if (!mounted) return;
    if (got.failure case final failure?) {
      say(documentSourceFailureText(l, failure));
      return;
    }
    final file = got.files.firstOrNull;
    if (file == null) return;
    if (file.size > budgetSubscriptionLogoMax) {
      _show('subscription_logo_too_large');
      return;
    }
    final List<int> bytes;
    try {
      bytes = await File(file.path).readAsBytes();
    } on FileSystemException {
      if (mounted) {
        say(documentSourceFailureText(l, DocumentSourceFailure.unreadable));
      }
      return;
    }
    if (!mounted) return;
    final logo = budgetSubscriptionLogoOf(bytes);
    if (logo.reason case final reason?) {
      _show(reason);
      return;
    }
    _change((d) => d.copyWith(logoData: () => logo.data));
  }

  /// Lets the person search the web for a logo, as "Logo finden" does.
  Future<void> _find() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    FocusManager.instance.primaryFocus?.unfocus();
    final website = _subscription?.websiteUrl?.trim() ?? '';
    final found = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (context) => BudgetSubscriptionLogoPage(
          query: website.isNotEmpty ? website : _draft.name.trim(),
        ),
      ),
    );
    if (found == null || !mounted) return;
    _change((d) => d.copyWith(logoData: () => found));
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.budgetSubscriptionLogoFound)));
  }

  Widget _logo(BuildContext context, BudgetSubscriptionDraft draft) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final error = _error(BudgetSubscriptionField.logo);
    return _keyed(
      BudgetSubscriptionField.logo,
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Semantics(
                  label: l.budgetSubscriptionLogo,
                  image: true,
                  child: BudgetSubscriptionLogo(
                    name: draft.name.trim().isEmpty ? '+' : draft.name.trim(),
                    color: parseHexColor(
                      draft.color,
                      fallback: const Color(0xFF0F766E),
                    ),
                    logoData: draft.logoData,
                    size: 64,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _upload,
                        icon: const Icon(Icons.upload_outlined),
                        label: Text(l.budgetSubscriptionLogoUpload),
                      ),
                      OutlinedButton.icon(
                        onPressed: _find,
                        icon: const Icon(Icons.image_search_outlined),
                        label: Text(l.budgetSubscriptionFindLogo),
                      ),
                      if (draft.logoData != null)
                        TextButton.icon(
                          onPressed: () =>
                              _change((d) => d.copyWith(logoData: () => null)),
                          icon: const Icon(Icons.delete_outline),
                          label: Text(l.budgetSubscriptionLogoRemove),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// The error at [field], if the fault is there.
  String? _error(BudgetSubscriptionField field) {
    final fault = _fault;
    if (fault == null || budgetSubscriptionRefusalField(fault) != field) {
      return null;
    }
    return budgetSubscriptionRefusalText(
      context.l10n,
      fault,
      currency: _draft.currency,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final listRead = ref.watch(budgetSubscriptionsProvider);
    final metaRead = ref.watch(budgetSubscriptionMetaProvider);
    final sinceRead = ref.watch(serverSinceProvider((2, 104)));
    final all = listRead.hasError ? null : listRead.value;
    final meta = metaRead.hasError ? null : metaRead.value;
    if (all != null && meta != null && !sinceRead.isLoading) {
      _start(all, meta, since: sinceRead.value ?? false);
    }
    final error = _ready ? null : (listRead.error ?? metaRead.error);
    final missing = !_adding && _ready && _subscription == null;
    return FormGuard(
      canPop: _closing || !_ready || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _adding
                ? l.budgetSubscriptionAddTitle
                : l.budgetSubscriptionEditTitle,
          ),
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
            else if (_ready && !missing) ...[
              if (!_adding)
                IconButton(
                  tooltip: l.budgetSubscriptionDelete,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _delete,
                ),
              TextButton(
                onPressed: meta == null ? null : () => _save(meta),
                child: Text(_adding ? l.add : l.save),
              ),
            ],
          ],
        ),
        body: error != null
            ? _failed(context, error)
            : !_ready || meta == null
            ? const Center(child: CircularProgressIndicator())
            : missing
            ? Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  l.budgetSubscriptionGone,
                  textAlign: TextAlign.center,
                ),
              )
            : AbsorbPointer(absorbing: _saving, child: _fields(context, meta)),
      ),
    );
  }

  Widget _failed(BuildContext context, Object error) {
    final l = context.l10n;
    // The full width, else the column hugs its text at the left edge.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(
            budgetFailureOf(error) == BudgetFailure.offline
                ? l.budgetSubscriptionsOffline
                : budgetFailureText(l, error),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => ProviderScope.containerOf(context, listen: false)
              ..invalidate(budgetSubscriptionsProvider)
              ..invalidate(budgetSubscriptionMetaProvider),
            child: Text(l.retry),
          ),
        ],
      ),
    );
  }

  Widget _keyed(BudgetSubscriptionField field, Widget child) =>
      KeyedSubtree(key: _fieldKeys[field], child: child);

  InputDecoration _decoration(
    String label, {
    BudgetSubscriptionField? field,
    String? helper,
  }) => InputDecoration(
    labelText: label,
    helperText: helper,
    helperMaxLines: 4,
    border: const OutlineInputBorder(),
    errorText: field == null ? null : _error(field),
    errorMaxLines: 3,
  );

  Widget _text(
    BudgetSubscriptionField field,
    String label,
    String value,
    BudgetSubscriptionDraft Function(BudgetSubscriptionDraft, String) change, {
    String? helper,
    int? maxLength,
    int maxLines = 1,
    TextInputType? keyboard,
    bool enabled = true,
  }) => _keyed(
    field,
    Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        initialValue: value,
        enabled: enabled,
        maxLength: maxLength,
        maxLines: maxLines,
        keyboardType: keyboard,
        textCapitalization: keyboard == null
            ? TextCapitalization.sentences
            : TextCapitalization.none,
        decoration: _decoration(label, field: field, helper: helper),
        onChanged: (text) => _change((d) => change(d, text)),
      ),
    ),
  );

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 12),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _day(
    BudgetSubscriptionField field,
    String label,
    String value,
    VoidCallback onTap, {
    String? helper,
  }) {
    final date = DateTime.tryParse(value);
    return _keyed(
      field,
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: InkWell(
          onTap: onTap,
          child: InputDecorator(
            decoration: _decoration(
              label,
              field: field,
              helper: helper,
            ).copyWith(suffixIcon: const Icon(Icons.calendar_month)),
            child: Text(date == null ? '' : numericDate(date)),
          ),
        ),
      ),
    );
  }

  static const _decimal = TextInputType.numberWithOptions(decimal: true);
  static const _whole = TextInputType.number;

  Widget _fields(BuildContext context, BudgetSubscriptionMeta meta) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final draft = _draft;
    final message = _message;
    final personal = meta.mode == 'personal';
    final accounts = [
      for (final account in meta.accounts)
        if (!account.archived || account.id == draft.accountId) account,
    ];
    final archivedChosen = meta.accounts.any(
      (a) => a.id == draft.accountId && a.archived,
    );
    final tones = [budgetSubscriptionColorDefault, ...ownColors];
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              message,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        _logo(context, draft),
        _text(
          BudgetSubscriptionField.name,
          l.budgetSubscriptionNameLabel,
          draft.name,
          (d, t) => d.copyWith(name: t),
          maxLength: budgetSubscriptionNameMax,
        ),
        _text(
          BudgetSubscriptionField.description,
          l.budgetSubscriptionDescription,
          draft.description,
          (d, t) => d.copyWith(description: t),
        ),
        ..._billingFields(
          draft: draft,
          meta: meta,
          archivedChosen: archivedChosen,
          accounts: accounts,
        ),
        ..._renewalFields(draft: draft),
        if (_more) ...[
          ..._organizationAndService(
            personal: personal,
            draft: draft,
            meta: meta,
            tones: tones,
          ),
        ],
      ],
    );
  }

  /// Amount, rhythm, day and account of the payments.
  List<Widget> _billingFields({
    required BudgetSubscriptionDraft draft,
    required BudgetSubscriptionMeta meta,
    required bool archivedChosen,
    required List<BudgetSubscriptionAccount> accounts,
  }) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return [
      _heading(context, l.budgetSubscriptionBillingDetails),
      _keyed(
        BudgetSubscriptionField.amount,
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  initialValue: draft.amount,
                  keyboardType: _decimal,
                  decoration: _decoration(
                    l.budgetSubscriptionAmount,
                    field: BudgetSubscriptionField.amount,
                  ),
                  onChanged: (t) => _change((d) => d.copyWith(amount: t)),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 112,
                child: DropdownButtonFormField<String>(
                  initialValue: draft.currency,
                  isExpanded: true,
                  decoration: _decoration(l.budgetSubscriptionCurrency),
                  items: [
                    for (final code in {...householdCurrencies, draft.currency})
                      DropdownMenuItem(value: code, child: Text(code)),
                  ],
                  onChanged: (code) {
                    if (code != null) {
                      _change((d) => d.copyWith(currency: code));
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      _keyed(
        BudgetSubscriptionField.interval,
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 96,
                child: TextFormField(
                  initialValue: draft.interval,
                  keyboardType: _whole,
                  decoration: _decoration(l.budgetEvery),
                  onChanged: (t) => _change((d) => d.copyWith(interval: t)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: meta.cycles.contains(draft.cycle)
                      ? draft.cycle
                      : null,
                  isExpanded: true,
                  decoration: _decoration(l.budgetSubscriptionBillingCycle),
                  items: [
                    for (final cycle in meta.cycles)
                      DropdownMenuItem(
                        value: cycle,
                        child: Text(switch (cycle) {
                          'daily' => l.budgetSubscriptionCycleDays,
                          'weekly' => l.budgetWeeks,
                          'yearly' => l.budgetYears,
                          _ => l.budgetMonths,
                        }),
                      ),
                  ],
                  onChanged: (cycle) {
                    if (cycle != null) {
                      _change((d) => d.copyWith(cycle: cycle));
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      if (_error(BudgetSubscriptionField.interval) case final text?)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
      _day(
        BudgetSubscriptionField.nextPayment,
        l.budgetSubscriptionNextPayment,
        draft.nextPayment,
        () => _pickDay(
          draft.nextPayment,
          l.budgetSubscriptionNextPayment,
          (d, day) => d.copyWith(nextPayment: day),
        ),
        helper: draft.completed
            ? l.budgetSubscriptionNextPaymentCompletedHint
            : null,
      ),
      if (_since) ...[
        _switch(
          l.budgetSubscriptionRunning,
          l.budgetSubscriptionRunningHint,
          draft.enabled,
          (on) => _change((d) => d.copyWith(enabled: on)),
        ),
        _switch(
          l.budgetSubscriptionBookExpense,
          l.budgetSubscriptionBookExpenseHint,
          draft.bookExpense,
          (on) => _change((d) => d.copyWith(bookExpense: on)),
        ),
        const SizedBox(height: 16),
      ],
      // Account and earlier payments belong to the booking.
      if (meta.accounts.isNotEmpty && draft.bookExpense)
        _keyed(
          BudgetSubscriptionField.account,
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: DropdownButtonFormField<int?>(
              initialValue: draft.accountId,
              isExpanded: true,
              decoration: _decoration(
                l.budgetDetailAccount,
                field: BudgetSubscriptionField.account,
                helper: archivedChosen
                    ? '${l.budgetSubscriptionAccountHint}\n'
                          '${l.budgetSubscriptionAccountArchivedHint}'
                    : l.budgetSubscriptionAccountHint,
              ),
              items: [
                DropdownMenuItem(child: Text(l.budgetNoAccount)),
                for (final account in accounts)
                  DropdownMenuItem(
                    value: account.id,
                    child: Text(
                      account.archived
                          ? l.budgetSubscriptionAccountArchivedOption(
                              account.name,
                            )
                          : account.name,
                    ),
                  ),
              ],
              onChanged: (id) =>
                  _change((d) => d.copyWith(accountId: () => id)),
            ),
          ),
        ),
      if (_since && draft.bookExpense)
        _switch(
          l.budgetSubscriptionHistorySwitch,
          l.budgetSubscriptionHistorySwitchHint,
          _addHistory,
          (on) => setState(() => _addHistory = on),
        ),
    ];
  }

  Widget _switch(
    String title,
    String hint,
    bool value,
    ValueChanged<bool> onChanged,
  ) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: Text(hint),
    value: value,
    onChanged: onChanged,
  );

  /// Whether and until when the subscription renews.
  List<Widget> _renewalFields({required BudgetSubscriptionDraft draft}) {
    final l = context.l10n;
    return [
      _heading(context, l.budgetSubscriptionRenewalDetails),
      if (_since)
        _switch(
          l.budgetSubscriptionAutoRenew,
          draft.bookExpense
              ? l.budgetSubscriptionAutoRenewHint
              : l.budgetSubscriptionAutoRenewHintUnbooked,
          draft.autoRenew,
          (on) => _change((d) => d.copyWith(autoRenew: on)),
        ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l.budgetSubscriptionReminder),
        value: draft.reminder,
        onChanged: (on) => _change((d) => d.copyWith(reminder: on)),
      ),
      _text(
        BudgetSubscriptionField.reminderDays,
        l.budgetSubscriptionReminderDaysLabel,
        draft.reminderDays,
        (d, t) => d.copyWith(reminderDays: t),
        keyboard: _whole,
        enabled: draft.reminder,
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DropdownButtonFormField<String>(
          initialValue: draft.endType,
          isExpanded: true,
          decoration: _decoration(l.budgetSubscriptionEnd),
          items: [
            DropdownMenuItem(
              value: 'never',
              child: Text(l.budgetSubscriptionEndNever),
            ),
            DropdownMenuItem(
              value: 'on_date',
              child: Text(l.budgetSubscriptionEndOnDate),
            ),
            DropdownMenuItem(
              value: 'after_count',
              child: Text(l.budgetSubscriptionEndAfterCount),
            ),
          ],
          onChanged: (type) {
            if (type != null) _change((d) => d.copyWith(endType: type));
          },
        ),
      ),
      if (draft.endType == 'on_date')
        _day(
          BudgetSubscriptionField.endDate,
          l.budgetSubscriptionEndDateLabel,
          draft.endDate,
          () => _pickDay(
            draft.endDate.isEmpty ? draft.nextPayment : draft.endDate,
            l.budgetSubscriptionEndDateLabel,
            (d, day) => d.copyWith(endDate: day),
          ),
        ),
      if (draft.endType == 'after_count')
        _text(
          BudgetSubscriptionField.endCount,
          l.budgetSubscriptionEndCountLabel,
          draft.endCount,
          (d, t) => d.copyWith(endCount: t),
          keyboard: _whole,
        ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l.budgetLoanMoreDetails),
        subtitle: Text(l.budgetSubscriptionMoreDetailsHint),
        trailing: Icon(_more ? Icons.expand_less : Icons.expand_more),
        onTap: () => setState(() => _more = !_more),
      ),
    ];
  }

  /// What sorts the subscription and where its service is found.
  List<Widget> _organizationAndService({
    required bool personal,
    required BudgetSubscriptionDraft draft,
    required BudgetSubscriptionMeta meta,
    required List<String> tones,
  }) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return [
      _heading(context, l.budgetSubscriptionOrganization),
      if (personal)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: DropdownButtonFormField<String>(
            initialValue: draft.visibility,
            isExpanded: true,
            decoration: _decoration(
              l.budgetDetailVisibility,
              helper: draft.visibility == 'private'
                  ? l.budgetSubscriptionVisibilityHintPrivate
                  : l.budgetSubscriptionVisibilityHintShared,
            ),
            items: [
              DropdownMenuItem(
                value: 'private',
                child: Text(l.budgetVisibilityPrivate),
              ),
              DropdownMenuItem(
                value: 'shared',
                child: Text(l.budgetVisibilityShared),
              ),
            ],
            onChanged: (level) {
              if (level != null) {
                _change((d) => d.copyWith(visibility: level));
              }
            },
          ),
        ),
      _keyed(
        BudgetSubscriptionField.category,
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: DropdownButtonFormField<int?>(
            initialValue: draft.categoryId,
            isExpanded: true,
            decoration: _decoration(
              l.budgetSubscriptionCategory,
              field: BudgetSubscriptionField.category,
            ),
            items: [
              DropdownMenuItem(child: Text(l.budgetSubscriptionUncategorized)),
              for (final category in meta.categories)
                DropdownMenuItem(
                  value: category.id,
                  child: Text(
                    budgetSubscriptionCategoryName(
                      l,
                      category.labelKey,
                      category.name,
                    ),
                  ),
                ),
            ],
            onChanged: (id) => _change((d) => d.copyWith(categoryId: () => id)),
          ),
        ),
      ),
      _keyed(
        BudgetSubscriptionField.paymentMethod,
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: DropdownButtonFormField<int?>(
            initialValue: draft.paymentMethodId,
            isExpanded: true,
            decoration: _decoration(
              l.budgetSubscriptionPaymentMethod,
              field: BudgetSubscriptionField.paymentMethod,
            ),
            items: [
              DropdownMenuItem(child: Text(l.budgetSubscriptionUnspecified)),
              for (final method in meta.paymentMethods)
                DropdownMenuItem(
                  value: method.id,
                  child: Text(
                    budgetSubscriptionPaymentName(
                      l,
                      method.labelKey,
                      method.name,
                    ),
                  ),
                ),
            ],
            onChanged: (id) =>
                _change((d) => d.copyWith(paymentMethodId: () => id)),
          ),
        ),
      ),
      Text(l.budgetSubscriptionBrandColor, style: theme.textTheme.bodyMedium),
      const SizedBox(height: 8),
      ColorDots(
        tones: tones,
        chosen: draft.color,
        label: l.budgetSubscriptionBrandColor,
        onChosen: (tone) => _change((d) => d.copyWith(color: tone)),
      ),
      const SizedBox(height: 16),
      _heading(context, l.budgetSubscriptionService),
      _text(
        BudgetSubscriptionField.username,
        l.budgetSubscriptionUsername,
        draft.username,
        (d, t) => d.copyWith(username: t),
        helper: l.budgetSubscriptionUsernameHint,
        maxLength: budgetSubscriptionUsernameMax,
        keyboard: TextInputType.emailAddress,
      ),
      _text(
        BudgetSubscriptionField.notes,
        l.budgetSubscriptionNotes,
        draft.notes,
        (d, t) => d.copyWith(notes: t),
        maxLines: 3,
      ),
      if (!_since)
        _switch(
          l.budgetSubscriptionEnabledLabel,
          l.budgetSubscriptionEnabledHint,
          draft.enabled,
          (on) => _change((d) => d.copyWith(enabled: on)),
        ),
    ];
  }
}
