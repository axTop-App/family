import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/birthdays/birthday_import.dart';
import '../../core/birthdays/birthday_writer.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'birthdays_providers.dart';

/// The day of a contact's birthday, without the year where it is unknown.
String _dayOf(AppLocalizations l, BirthdayImportCandidate candidate) {
  final day = candidate.birthday;
  if (day == null) return '';
  return (candidate.yearUnknown
          ? DateFormat.MMMMd(l.localeName)
          : DateFormat.yMMMMd(l.localeName))
      .format(day);
}

/// Takes over birthdays from the contacts of the household, as the web
/// app's dialog does: nothing chosen at first, linking instead of a second
/// birthday where one of the same name exists.
class BirthdayImportScreen extends ConsumerStatefulWidget {
  const BirthdayImportScreen({super.key});

  @override
  ConsumerState<BirthdayImportScreen> createState() =>
      _BirthdayImportScreenState();
}

class _BirthdayImportScreenState extends ConsumerState<BirthdayImportScreen> {
  BirthdayImportCandidates? _candidates;
  BirthdayFailure? _loadFailure;
  bool _loading = true;
  bool _busy = false;
  bool _nothingChosen = false;
  final _chosen = <int>{};

  /// Contacts linked here: they count as taken over.
  final _linked = <int>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final writer = ref.read(birthdayWriterProvider);
    setState(() {
      _loading = true;
      _loadFailure = null;
    });
    final got = writer == null
        ? (candidates: null, failure: BirthdayFailure.signedOut)
        : await writer.candidates();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _candidates = got.candidates;
      _loadFailure = got.failure;
    });
  }

  List<BirthdayImportCandidate> get _rows => [
    for (final candidate in _candidates?.withBirthday ?? const [])
      _linked.contains(candidate.id) ? candidate.imported : candidate,
  ];

  /// The rows that may be ticked.
  List<int> get _selectable => [
    for (final candidate in _rows)
      if (!candidate.alreadyImported && candidate.suggestedBirthdayId == null)
        candidate.id,
  ];

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _link(BirthdayImportCandidate candidate) async {
    final writer = ref.read(birthdayWriterProvider);
    final birthday = candidate.suggestedBirthdayId;
    if (writer == null || birthday == null || _busy) return;
    final l = context.l10n;
    setState(() => _busy = true);
    final failure = await writer.link(birthday, candidate.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (failure == null) _linked.add(candidate.id);
    });
    _say(failure == null ? l.birthdayLinked : birthdayFailureText(l, failure));
  }

  Future<void> _submit() async {
    final writer = ref.read(birthdayWriterProvider);
    if (writer == null || _busy) return;
    final l = context.l10n;
    final ids = [
      for (final id in _selectable)
        if (_chosen.contains(id)) id,
    ];
    if (ids.isEmpty) {
      setState(() => _nothingChosen = true);
      return;
    }
    setState(() {
      _busy = true;
      _nothingChosen = false;
    });
    final outcome = await writer.importContacts(ids);
    if (!mounted) return;
    setState(() => _busy = false);
    final failure = outcome.failure;
    if (failure == null) {
      _say(l.birthdaysImportSuccess(outcome.imported));
      if (context.canPop()) context.pop();
      return;
    }
    _say(
      outcome.imported > 0
          ? '${l.birthdaysImportSuccess(outcome.imported)} '
                '${birthdayFailureText(l, failure)}'
          : birthdayFailureText(l, failure),
    );
    if (outcome.imported > 0) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final candidates = _candidates;
    final selectable = _selectable;
    final chosen = selectable.where(_chosen.contains).length;
    final all = selectable.isNotEmpty && chosen == selectable.length;

    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (candidates == null) {
      final failure = _loadFailure ?? BirthdayFailure.refused;
      body = ScrollableFill(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EmptyState(
              icon: failure == BirthdayFailure.offline
                  ? Icons.cloud_off_outlined
                  : Icons.error_outline,
              title: failure == BirthdayFailure.offline
                  ? l.birthdaysImportOffline
                  : birthdayFailureText(l, failure),
            ),
            OutlinedButton(onPressed: _load, child: Text(l.retry)),
          ],
        ),
      );
    } else if (candidates.withBirthday.isEmpty) {
      body = EmptyState(
        icon: Icons.contacts_outlined,
        title: l.birthdaysImportEmpty,
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              l.birthdaysImportIntro,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          ),
          if (selectable.isNotEmpty)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        if (all) {
                          _chosen.clear();
                        } else {
                          _chosen.addAll(selectable);
                        }
                      }),
                child: Text(
                  all
                      ? l.birthdaysImportDeselectAll
                      : l.birthdaysImportSelectAll,
                ),
              ),
            ),
          if (_nothingChosen)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                l.birthdaysImportNothingSelected,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          for (final candidate in _rows)
            if (candidate.alreadyImported)
              ListTile(
                leading: Icon(Icons.check, color: muted),
                title: Text(candidate.name),
                subtitle: Text(
                  '${_dayOf(l, candidate)} · ${l.birthdaysImportAlreadyAdded}',
                ),
                enabled: false,
              )
            else if (candidate.suggestedBirthdayId != null)
              ListTile(
                leading: const Icon(Icons.link),
                title: Text(candidate.name),
                subtitle: Text(
                  '${_dayOf(l, candidate)}\n'
                  '${l.birthdaysImportLinkSuggest(candidate.suggestedBirthdayName ?? candidate.name)}',
                ),
                isThreeLine: true,
                trailing: OutlinedButton(
                  onPressed: _busy ? null : () => _link(candidate),
                  child: Text(l.birthdayLink),
                ),
              )
            else
              CheckboxListTile(
                value: _chosen.contains(candidate.id),
                onChanged: _busy
                    ? null
                    : (on) => setState(() {
                        _nothingChosen = false;
                        if (on ?? false) {
                          _chosen.add(candidate.id);
                        } else {
                          _chosen.remove(candidate.id);
                        }
                      }),
                title: Text(candidate.name),
                subtitle: Text(_dayOf(l, candidate)),
                controlAffinity: ListTileControlAffinity.leading,
              ),
          if (candidates.withoutBirthday.isNotEmpty) ...[
            SectionHeader(
              '${l.birthdaysImportNoBirthday} '
              '(${candidates.withoutBirthday.length})',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                l.birthdaysImportNoBirthdayHint,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(candidates.withoutBirthday.join(', ')),
            ),
          ],
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l.birthdaysImportTitle)),
      body: body,
      floatingActionButton: candidates == null || selectable.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _submit,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_done),
              label: Text(l.birthdaysImportSubmit(chosen)),
            ),
    );
  }
}
