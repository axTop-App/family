import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets/common.dart';
import 'budget_entry_sheet.dart';
import 'budget_providers.dart';

/// The longest text the server searches for.
const budgetSearchMax = 100;

/// Searches the titles of all months; only with a connection.
class BudgetSearchScreen extends ConsumerStatefulWidget {
  const BudgetSearchScreen({super.key});

  @override
  ConsumerState<BudgetSearchScreen> createState() => _BudgetSearchScreenState();
}

class _BudgetSearchScreenState extends ConsumerState<BudgetSearchScreen> {
  final _text = TextEditingController();
  String _term = '';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scope = ref.watch(budgetScopeProvider);
    final term = _term;
    final key = (term, scope);
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _text,
          autofocus: true,
          maxLength: budgetSearchMax,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: l.budgetSearchHint,
            border: InputBorder.none,
            counterText: '',
          ),
          onSubmitted: (text) => setState(() => _term = text.trim()),
        ),
        actions: [
          IconButton(
            tooltip: l.budgetSearch,
            onPressed: () => setState(() => _term = _text.text.trim()),
            icon: const Icon(Icons.search),
          ),
        ],
      ),
      body: term.isEmpty
          ? const SizedBox.shrink()
          : switch (ref.watch(budgetSearchProvider(key))) {
              AsyncData(:final value) when value.entries.isEmpty => Padding(
                padding: const EdgeInsets.all(32),
                child: Text(l.budgetSearchEmpty, textAlign: TextAlign.center),
              ),
              AsyncData(:final value) => ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  if (value.truncated)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Text(
                        l.budgetSearchTruncated(value.entries.length),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  for (final entry in value.entries)
                    BudgetEntryTile(entry: entry, withYear: true),
                ],
              ),
              AsyncError(:final error) => Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      budgetFailureText(l, error),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () =>
                          ref.invalidate(budgetSearchProvider(key)),
                      child: Text(l.retry),
                    ),
                  ],
                ),
              ),
              _ => const Center(child: CircularProgressIndicator()),
            },
    );
  }
}
