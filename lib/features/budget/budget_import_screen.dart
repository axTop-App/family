import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/budget/bank_csv.dart';
import '../../core/budget/budget.dart';
import '../../core/providers.dart';
import '../../core/share/file_out.dart';
import '../../core/share/page_out.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart';
import 'budget_providers.dart';

/// What the device offers as a CSV file of a bank; spreadsheets, plain text
/// and downloads name it differently.
const bankCsvTypes = [
  'text/csv',
  'text/comma-separated-values',
  'text/tab-separated-values',
  'application/csv',
  'application/vnd.ms-excel',
  'text/plain',
  'application/octet-stream',
];

/// What the device offers as the file of a mapping.
const bankMappingTypes = [
  'application/json',
  'text/plain',
  'application/octet-stream',
];

/// The name of the file a mapping is shared as, as in the web app.
const bankMappingFileName = 'yuvomi-budget-mapping.json';

/// How many of the rows are shown before they are imported.
const _previewRows = 8;

/// A row that is not booked, and why.
typedef _Left = ({int line, String title, String reason});

String _problemText(AppLocalizations l, BankRowProblem problem) =>
    switch (problem) {
      BankRowProblem.above => l.budgetImportReasonAbove,
      BankRowProblem.columns => l.budgetImportReasonColumns,
      BankRowProblem.date => l.budgetImportReasonDate,
      BankRowProblem.amount => l.budgetImportReasonAmount,
      BankRowProblem.title => l.budgetImportReasonTitle,
      BankRowProblem.category => l.budgetImportReasonCategory,
      BankRowProblem.currency => l.budgetImportReasonCurrency,
    };

String _missingText(AppLocalizations l, List<BankMissing> missing) =>
    l.budgetImportMissing(
      [
        for (final field in missing)
          switch (field) {
            BankMissing.date => l.budgetDetailDate,
            // One column with a sign or a pair, so all three are named.
            BankMissing.amount => [
              l.budgetImportAmountSigned,
              l.budgetImportDebit,
              l.budgetImportCredit,
            ].join(' / '),
            BankMissing.title => l.budgetImportDescription,
            BankMissing.dateFormat => l.budgetImportDateFormat,
            BankMissing.decimal => l.budgetImportDecimal,
            BankMissing.debitSign => l.budgetImportSign(l.budgetImportDebit),
            BankMissing.creditSign => l.budgetImportSign(l.budgetImportCredit),
            BankMissing.identity => l.budgetImportIdentity,
          },
      ].join(', '),
    );

/// "CSV importieren": reads the file a bank exports, shows what it makes of
/// it and books it on an account. Nothing is written before.
class BudgetImportScreen extends ConsumerStatefulWidget {
  const BudgetImportScreen({super.key});

  @override
  ConsumerState<BudgetImportScreen> createState() => _BudgetImportScreenState();
}

class _BudgetImportScreenState extends ConsumerState<BudgetImportScreen> {
  String _name = '';
  String _text = '';
  List<BankSavedMapping> _saved = const [];
  BankFile? _file;

  /// Counts the files read, so that the fields of one file are not those of
  /// the next.
  int _reading = 0;
  int? _account;

  /// Whether the columns stand open at first.
  bool _open = false;
  bool _busy = false;
  bool _closing = false;
  String? _problem;
  BankImportResult? _result;

  /// The try of what is sent, and its name: the same again is the same try.
  String _sent = '';
  String _key = '';

  void _take(BankFile? file) {
    setState(() {
      _file = file;
      _problem = null;
    });
  }

  void _map(BankMapping mapping) {
    final file = _file!;
    _take((table: file.table, mapping: mapping, recognised: file.recognised));
  }

  /// Lets the person choose a file of the [types]. `null` where they gave
  /// up or it cannot be read, which is said.
  Future<({String name, List<int> bytes})?> _pick(List<String> types) async {
    final l = context.l10n;
    final got = await ref.read(documentSourceProvider).pick(types, max: 1);
    if (!mounted) return null;
    if (got.failure case final failure?) {
      setState(() => _problem = documentSourceFailureText(l, failure));
      return null;
    }
    if (got.files.isEmpty) return null;
    final file = File(got.files.first.path);
    try {
      if (await file.length() > bankCsvMaxBytes) {
        if (mounted) {
          setState(() => _problem = l.budgetImportTooLarge('$bankCsvMaxRows'));
        }
        return null;
      }
      return (name: got.files.first.name, bytes: await file.readAsBytes());
    } on FileSystemException {
      if (mounted) setState(() => _problem = l.importFileUnreadable);
      return null;
    }
  }

  Future<void> _choose() async {
    final l = context.l10n;
    setState(() => _busy = true);
    try {
      final picked = await _pick(bankCsvTypes);
      if (picked == null || !mounted) return;
      final saved =
          await ref.read(budgetReaderProvider)?.importMappings() ?? const [];
      if (!mounted) return;
      final text = decodeBankBytes(picked.bytes);
      final file = readBankFile(text, saved);
      final count = file.table.records.length;
      setState(() {
        _reading++;
        _name = picked.name;
        _text = text;
        _saved = saved;
        _problem = count == 0
            ? l.budgetImportNoRows
            : count > bankCsvMaxRows
            ? l.budgetImportTooLarge('$bankCsvMaxRows')
            : null;
        _file = _problem == null ? file : null;
        _open = !file.recognised || bankMissing(file.mapping).isNotEmpty;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadMapping() async {
    final l = context.l10n;
    final picked = await _pick(bankMappingTypes);
    final file = _file;
    if (picked == null || file == null || !mounted) return;
    final loaded = loadBankMapping(
      utf8.decode(picked.bytes, allowMalformed: true),
      _text,
      file.table,
    );
    if (loaded.file case final read?) {
      _take(read);
      return;
    }
    setState(
      () => _problem = loaded.problem == BankMappingProblem.otherFormat
          ? l.budgetImportMappingOtherFormat
          : l.budgetImportMappingInvalid,
    );
  }

  Future<void> _shareMapping(BankFile file) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await ref
        .read(fileOutProvider)
        .shareFile(
          bankMappingFileName,
          utf8.encode(bankMappingFile(file.table.header, file.mapping)),
          'application/json',
        );
    if (outcome == OutOutcome.done) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            outcome == OutOutcome.noApp
                ? l.fastingExportNoApp
                : l.fastingExportFailed,
          ),
        ),
      );
  }

  ({List<BankRow> rows, List<BankFailedRow> failed}) _rows(
    BankFile file,
    String currency,
    Iterable<BudgetCategory> categories,
  ) => mapBankRows(
    file.table,
    file.mapping,
    (value, cents) => budgetCategoryNamed(categories, value, cents)?.key,
    currency,
  );

  Future<void> _import(
    String currency,
    Iterable<BudgetCategory> categories,
  ) async {
    final l = context.l10n;
    final writer = ref.read(budgetWriterProvider);
    if (writer == null || _busy) return;
    final file = _file;
    if (file == null) {
      setState(() => _problem ??= l.budgetImportChooseFile);
      return;
    }
    final missing = bankMissing(file.mapping);
    if (missing.isNotEmpty) {
      setState(() => _problem = _missingText(l, missing));
      return;
    }
    final read = _rows(file, currency, categories);
    if (read.rows.isEmpty) {
      setState(() => _problem = l.budgetImportNothing);
      return;
    }
    final body = jsonEncode(
      bankImportBody(_account, file.table.header, file.mapping, read.rows),
    );
    if (utf8.encode(body).length > bankCsvMaxRequest) {
      setState(() => _problem = l.budgetImportRequestTooLarge);
      return;
    }
    if (body != _sent) {
      _sent = body;
      _key = const Uuid().v4();
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    final (:failure, :result) = await writer.importRows(
      account: _account,
      header: file.table.header,
      mapping: file.mapping,
      rows: read.rows,
      key: _key,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = failure == null ? null : budgetWriteFailureText(l, failure);
      _result = result?.withUnread(read.failed);
    });
  }

  Future<void> _leave() async {
    if (_busy) return;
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

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final held = ref.watch(budgetHeldProvider);
    final accounts = [
      for (final account in held.accountList)
        if (!account.archived) account,
    ];
    final home = ref.watch(householdCurrencyProvider).value ?? 'EUR';
    final currency =
        accounts.where((a) => a.id == _account).firstOrNull?.currency ?? home;
    final result = _result;
    final file = _file;
    final missing = file == null
        ? const <BankMissing>[]
        : bankMissing(file.mapping);
    final read = file == null || missing.isNotEmpty || result != null
        ? null
        : _rows(file, currency, held.categories.values);
    final left = result != null
        ? <_Left>[
            for (final row in result.skipped)
              (
                line: row.line,
                title: row.title,
                reason: l.budgetImportReasonDuplicate,
              ),
            for (final row in result.failed)
              (
                line: row.line,
                title: row.title,
                reason: _problemText(l, row.problem),
              ),
          ]
        : <_Left>[
            for (final row in read?.failed ?? const <BankFailedRow>[])
              (
                line: row.line,
                title: row.title,
                reason: _problemText(l, row.problem),
              ),
          ];
    if (result != null) left.sort((a, b) => a.line.compareTo(b.line));
    return FormGuard(
      canPop: _closing || result != null || (file == null && !_busy),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l.budgetImportTitle)),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.all(16),
                      sliver: SliverList.list(
                        children: result != null
                            ? [
                                Text(
                                  l.budgetImportResult(
                                    result.total,
                                    '${result.imported}',
                                    '${result.skipped.length}',
                                    '${result.failed.length}',
                                  ),
                                  style: theme.textTheme.titleMedium,
                                ),
                              ]
                            : [
                                ..._start(l, theme, accounts),
                                if (file != null) ..._mapped(l, theme, file),
                                if (missing.isNotEmpty)
                                  Text(_missingText(l, missing)),
                                if (read != null)
                                  ..._preview(
                                    l,
                                    theme,
                                    read.rows,
                                    read.failed.length,
                                    currency,
                                    held.categories,
                                  ),
                              ],
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      sliver: SliverList.builder(
                        itemCount: left.length,
                        itemBuilder: (context, index) {
                          final row = left[index];
                          final line = l.budgetImportLogLine(
                            '${row.line}',
                            row.reason,
                          );
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              row.title.isEmpty ? line : '$line – ${row.title}',
                              style: theme.textTheme.bodySmall,
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_problem case final problem?)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            problem,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ),
                      ),
                    FilledButton(
                      key: const ValueKey('budget import run'),
                      onPressed: _busy
                          ? null
                          : result != null
                          ? () => context.pop()
                          : () => _import(currency, held.categories.values),
                      child: Text(
                        result != null
                            ? l.recipeLinkClose
                            : l.budgetImportSubmit,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _start(
    AppLocalizations l,
    ThemeData theme,
    List<BudgetAccount> accounts,
  ) => [
    Text(
      l.budgetImportIntro,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    ),
    const SizedBox(height: 16),
    OutlinedButton.icon(
      key: const ValueKey('budget import file'),
      onPressed: _busy ? null : _choose,
      icon: const Icon(Icons.upload_file),
      label: Text(
        _name.isEmpty ? l.budgetImportFile : _name,
        overflow: TextOverflow.ellipsis,
      ),
    ),
    if (accounts.isNotEmpty) ...[
      const SizedBox(height: 16),
      _Choice<int?>(
        label: l.budgetDetailAccount,
        value: accounts.any((a) => a.id == _account) ? _account : null,
        options: {
          null: l.budgetNoAccount,
          for (final account in accounts) account.id: account.name,
        },
        onChanged: _busy
            ? null
            : (id) => setState(() {
                _account = id;
                _problem = null;
              }),
      ),
    ],
    const SizedBox(height: 16),
  ];

  List<Widget> _mapped(AppLocalizations l, ThemeData theme, BankFile file) {
    final (:table, :mapping, :recognised) = file;
    String column(int index) =>
        table.header[index].isEmpty ? '${index + 1}' : table.header[index];
    Widget columnChoice(BankColumn role, String label) => _Choice<int?>(
      key: ValueKey('budget import ${role.name}'),
      label: label,
      value: mapping[role],
      options: {
        null: '–',
        for (var i = 0; i < table.header.length; i++) i: column(i),
      },
      onChanged: _busy
          ? null
          : (index) => _map(assignBankColumn(table, mapping, role, index)),
    );
    Widget sign(String column, int? value, {required bool debit}) =>
        _Choice<int>(
          key: ValueKey('budget import ${debit ? 'debit' : 'credit'} sign'),
          label: l.budgetImportSign(column),
          helper: l.budgetImportSignHint,
          hint: l.budgetImportChoose,
          value: value,
          options: const {1: '100', -1: '-100'},
          onChanged: _busy
              ? null
              : (sign) =>
                    _map(chooseBankSign(table, mapping, sign, debit: debit)),
        );
    final fields = [
      columnChoice(BankColumn.date, l.budgetDetailDate),
      _Choice<String>(
        key: const ValueKey('budget import date format'),
        label: l.budgetImportDateFormat,
        hint: l.budgetImportChoose,
        value: mapping.dateFormat.isEmpty ? null : mapping.dateFormat,
        options: {
          'iso': l.budgetImportDateIso,
          'dmy': l.budgetImportDateDmy,
          'mdy': l.budgetImportDateMdy,
        },
        onChanged: _busy
            ? null
            : (format) => _map(chooseBankDateFormat(table, mapping, format!)),
      ),
      columnChoice(BankColumn.title, l.budgetImportDescription),
      columnChoice(BankColumn.amount, l.budgetImportAmountSigned),
      columnChoice(BankColumn.debit, l.budgetImportDebit),
      if (mapping.debit != null)
        sign(l.budgetImportDebit, mapping.debitSign, debit: true),
      columnChoice(BankColumn.credit, l.budgetImportCredit),
      if (mapping.credit != null)
        sign(l.budgetImportCredit, mapping.creditSign, debit: false),
      _Choice<String>(
        key: const ValueKey('budget import decimal'),
        label: l.budgetImportDecimal,
        hint: l.budgetImportChoose,
        value: mapping.decimal.isEmpty ? null : mapping.decimal,
        options: const {',': '1.234,56', '.': '1,234.56'},
        onChanged: _busy
            ? null
            : (decimal) => _map(chooseBankDecimal(table, mapping, decimal!)),
      ),
      columnChoice(BankColumn.currency, l.budgetLoanCurrencyLabel),
      columnChoice(BankColumn.category, l.budgetDetailCategory),
      _Choice<String>(
        key: const ValueKey('budget import separator'),
        label: l.budgetImportSeparator,
        value: mapping.delimiter,
        options: {';': ';', ',': ',', '\t': l.budgetImportTab},
        onChanged: _busy
            ? null
            : (delimiter) => _take(readBankFile(_text, _saved, delimiter)),
      ),
    ];
    return [
      if (recognised) _note(theme, l.budgetImportRecognised),
      if (isBudgetExport(table.header)) _note(theme, l.budgetImportOwnExport),
      ExpansionTile(
        key: ValueKey('budget import columns $_reading'),
        initiallyExpanded: _open,
        maintainState: true,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: 8, bottom: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        title: Text(l.budgetImportColumns),
        children: [
          for (final field in fields)
            Padding(padding: const EdgeInsets.only(bottom: 16), child: field),
          Text(l.budgetImportIdentity, style: theme.textTheme.labelLarge),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < table.header.length; i++)
                FilterChip(
                  key: ValueKey('budget import identity $i'),
                  label: Text(column(i)),
                  selected: mapping.identity.contains(i),
                  onSelected: _busy
                      ? null
                      : (on) => _map(
                          mapping.copyWith(
                            identity: [
                              for (final index in mapping.identity)
                                if (index != i) index,
                              if (on) i,
                            ]..sort(),
                          ),
                        ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: _busy ? null : () => _shareMapping(file),
            icon: const Icon(Icons.save_alt),
            label: Text(l.budgetImportMappingSave),
          ),
          TextButton.icon(
            onPressed: _busy ? null : _loadMapping,
            icon: const Icon(Icons.file_open_outlined),
            label: Text(l.budgetImportMappingLoad),
          ),
        ],
      ),
      const SizedBox(height: 8),
    ];
  }

  Widget _note(ThemeData theme, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    ),
  );

  List<Widget> _preview(
    AppLocalizations l,
    ThemeData theme,
    List<BankRow> rows,
    int failed,
    String currency,
    Map<String, BudgetCategory> categories,
  ) => [
    Text(l.budgetImportPreview, style: theme.textTheme.titleMedium),
    Text(l.budgetImportPreviewCount('${rows.length}', '$failed')),
    for (final row in rows.take(_previewRows))
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(row.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [
            DateFormat.yMMMd(l.localeName).format(DateTime.parse(row.date)),
            if (categories[row.category] case final category?) category.label,
          ].join(' · '),
        ),
        trailing: Text(
          budgetAmountText(row.amount, currency, l.localeName, sign: true),
          style: theme.textTheme.bodyLarge,
        ),
      ),
    const SizedBox(height: 8),
  ];
}

/// A field to choose one of [options] in.
class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.helper,
    this.hint,
    super.key,
  });

  final String label;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T?>? onChanged;
  final String? helper;
  final String? hint;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
    // Another choice may change this one.
    key: ValueKey((value, options.length)),
    initialValue: value,
    isExpanded: true,
    hint: hint == null ? null : Text(hint!),
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 4,
      border: const OutlineInputBorder(),
    ),
    items: [
      for (final MapEntry(:key, :value) in options.entries)
        DropdownMenuItem(
          value: key,
          child: Text(value, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: onChanged,
  );
}
