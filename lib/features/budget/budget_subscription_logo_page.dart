import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/budget/budget.dart';
import '../../core/widgets/common.dart';
import 'budget_providers.dart';

/// Searches the website or the name of a service for logos, as the web
/// app's "Logo finden" does, and answers the one the person taps as a data
/// URL; `null` where they go back. Only the logos the app can draw show.
class BudgetSubscriptionLogoPage extends ConsumerStatefulWidget {
  const BudgetSubscriptionLogoPage({super.key, this.query = ''});

  /// What the search field holds at first: the subscription's website,
  /// else its name.
  final String query;

  @override
  ConsumerState<BudgetSubscriptionLogoPage> createState() =>
      _BudgetSubscriptionLogoPageState();
}

class _BudgetSubscriptionLogoPageState
    extends ConsumerState<BudgetSubscriptionLogoPage> {
  late final _query = TextEditingController(text: widget.query);

  /// What the last search found; `null` before the first.
  List<String>? _found;
  Object? _error;
  bool _searching = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _query.text.trim();
    if (query.isEmpty || _searching) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final reader = ref.read(budgetReaderProvider);
      if (reader == null) throw BudgetFailure.signedOut;
      final found = await reader.subscriptionLogos(query);
      if (!mounted) return;
      setState(() {
        _found = found;
        _searching = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _found = null;
        _searching = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final found = _found;
    final error = _error;
    return Scaffold(
      appBar: AppBar(title: Text(l.budgetSubscriptionLogoSearchTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          TextField(
            controller: _query,
            autofocus: widget.query.isEmpty,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              labelText: l.budgetSubscriptionLogoSearchLabel,
              hintText: l.budgetSubscriptionLogoSearchPlaceholder,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _searching ? null : _search,
              icon: const Icon(Icons.search),
              label: Text(l.budgetSubscriptionSearchLogo),
            ),
          ),
          const SizedBox(height: 24),
          if (_searching)
            Column(
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text(l.budgetSubscriptionLogoSearching, style: muted),
              ],
            )
          else if (error != null)
            Column(
              children: [
                Text(switch (error is BudgetFailure
                    ? error
                    : budgetFailureOf(error)) {
                  BudgetFailure.offline => l.budgetSubscriptionsOffline,
                  BudgetFailure.noAccess ||
                  BudgetFailure.signedOut => budgetFailureText(l, error),
                  _ => l.budgetSubscriptionLogoSearchError,
                }, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: _search, child: Text(l.retry)),
              ],
            )
          else if (found == null)
            Text(
              l.budgetSubscriptionFindLogoHint,
              style: muted,
              textAlign: TextAlign.center,
            )
          else if (found.isEmpty)
            Text(
              l.budgetSubscriptionLogoSearchEmpty,
              textAlign: TextAlign.center,
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                for (final data in found)
                  _Option(
                    data: data,
                    onTap: () => Navigator.of(context).pop(data),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// One logo found, to tap to take it.
class _Option extends StatelessWidget {
  const _Option({required this.data, required this.onTap});

  final String data;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final bytes = budgetSubscriptionLogoBytes(data)!;
    return Semantics(
      button: true,
      label: l.budgetSubscriptionUseLogo,
      excludeSemantics: true,
      child: Material(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            width: 104,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Image.memory(
                    bytes,
                    width: 64,
                    height: 64,
                    fit: BoxFit.contain,
                    cacheWidth: 192,
                    errorBuilder: (_, _, _) => const SizedBox(
                      width: 64,
                      height: 64,
                      child: Icon(Icons.broken_image_outlined),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l.budgetSubscriptionLogoSourceWebsite,
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
