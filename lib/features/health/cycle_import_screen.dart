import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/health/cycle.dart';
import '../../core/health/health_failure.dart';
import '../../core/share/shared_content.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart';
import 'cycle_parts.dart';
import 'health_providers.dart';

/// What the device offers as a CSV file; spreadsheets and plain text name
/// it differently.
const cycleCsvTypes = [
  'text/csv',
  'text/comma-separated-values',
  'application/csv',
  'application/vnd.ms-excel',
  'text/plain',
];

/// The text of a picked file: UTF-8, stray bytes replaced. The decoder
/// drops the byte order mark the web app's export starts with; the server
/// would not know the header else.
String cycleCsvText(List<int> bytes) =>
    utf8.decode(bytes, allowMalformed: true);

/// What a refused import says, apart from the rows.
final _rowStart = RegExp(r'^Row (\d+): start_date "(.*)" is not a valid ');
final _rowEnd = RegExp(r'^Row (\d+): end_date "(.*)" is not a valid ');
final _rowOrder = RegExp(r'^Row (\d+): end_date must not be before ');

/// What the server says about a row of the file, in the app's language.
/// The server writes these sentences in English and without a reason to
/// go by; one it words differently stays as it came.
String cycleImportRowText(AppLocalizations l, String row) {
  if (_rowStart.firstMatch(row) case final match?) {
    return l.cycleImportRowStart(int.parse(match[1]!), match[2]!);
  }
  if (_rowEnd.firstMatch(row) case final match?) {
    return l.cycleImportRowEnd(int.parse(match[1]!), match[2]!);
  }
  if (_rowOrder.firstMatch(row) case final match?) {
    return l.cycleImportRowOrder(int.parse(match[1]!));
  }
  return row;
}

String cycleImportFailureText(AppLocalizations l, CycleException error) {
  String param(String key, String fallback) =>
      '${error.params?[key] ?? fallback}';
  return switch (error.reason) {
    'health_cycle_import_too_large' => l.cycleImportTooLarge(
      param('limit_kb', '100'),
    ),
    'health_cycle_import_no_rows' => l.cycleImportNoRows,
    'health_cycle_import_too_many_rows' => l.cycleImportTooManyRows(
      param('limit', '500'),
    ),
    _ =>
      error.failure == HealthFailure.invalid
          ? l.cycleImportError
          : healthFailureText(l, error.failure),
  };
}

/// "Perioden-Historie importieren": a CSV file or pasted text, all or
/// nothing. Pops what was imported and skipped.
class CycleImportScreen extends ConsumerStatefulWidget {
  const CycleImportScreen({super.key});

  @override
  ConsumerState<CycleImportScreen> createState() => _CycleImportScreenState();
}

class _CycleImportScreenState extends ConsumerState<CycleImportScreen> {
  final _text = TextEditingController();
  var _busy = false;
  String? _empty;
  String? _error;
  List<String> _rows = const [];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final l = context.l10n;
    final got = await ref
        .read(documentSourceProvider)
        .pick(cycleCsvTypes, max: 1);
    if (!mounted) return;
    if (got.failure case final failure?) {
      setState(() => _error = documentSourceFailureText(l, failure));
      return;
    }
    if (got.files.isEmpty) return;
    final SharedFile file = got.files.first;
    try {
      final text = cycleCsvText(await File(file.path).readAsBytes());
      if (!mounted) return;
      setState(() {
        _text.text = text;
        _empty = null;
        _error = null;
        _rows = const [];
      });
    } on FileSystemException {
      if (!mounted) return;
      setState(() => _error = l.importFileUnreadable);
    }
  }

  Future<void> _run() async {
    final l = context.l10n;
    final csv = _text.text.trim();
    if (csv.isEmpty) {
      setState(() => _empty = l.cycleImportEmptyError);
      return;
    }
    final client = ref.read(cycleClientProvider);
    if (client == null || _busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _empty = null;
      _error = null;
      _rows = const [];
    });
    try {
      final done = await client.importPeriods(csv);
      if (mounted) context.pop(done);
    } on CycleException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        final rows = e.rowErrors;
        if (rows != null) {
          _rows = rows;
        } else {
          _error = cycleImportFailureText(l, e);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final error = TextStyle(color: theme.colorScheme.error);
    return Scaffold(
      appBar: AppBar(title: Text(l.cycleImportTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              l.cycleImportExplainer,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: const ValueKey('cycle import file'),
                onPressed: _busy ? null : _pick,
                icon: const Icon(Icons.upload_file),
                label: Text(l.cycleImportFileLabel),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('cycle import text'),
              controller: _text,
              minLines: 6,
              maxLines: 12,
              keyboardType: TextInputType.multiline,
              style: const TextStyle(fontFamily: 'monospace'),
              onChanged: (_) {
                if (_empty != null) setState(() => _empty = null);
              },
              decoration: InputDecoration(
                labelText: l.cycleImportPasteLabel,
                hintText: 'start_date,end_date',
                alignLabelWithHint: true,
                border: const OutlineInputBorder(),
                errorText: _empty,
              ),
            ),
            if (_rows.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Column(
                  key: const ValueKey('cycle import rows'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.cycleImportErrorsTitle, style: error),
                    const SizedBox(height: 4),
                    for (final row in _rows)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '• ${cycleImportRowText(l, row)}',
                          style: error,
                        ),
                      ),
                  ],
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  _error!,
                  key: const ValueKey('cycle import error'),
                  style: error,
                ),
              ),
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('cycle import run'),
              onPressed: _busy ? null : _run,
              child: Text(l.cycleImportButton),
            ),
          ],
        ),
      ),
    );
  }
}
