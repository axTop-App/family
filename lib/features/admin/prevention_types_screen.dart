import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/health/prevention_types.dart';
import '../../core/icons/lucide.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';
import 'prevention_type_form_screen.dart';

/// The name of a kind of prevention.
String preventionKindLabel(AppLocalizations l, String kind) =>
    kind == 'checkup' ? l.preventionKindCheckup : l.preventionKindVaccination;

/// How often a type comes round.
String preventionIntervalLabel(AppLocalizations l, int? months) =>
    switch (intervalInput(months)) {
      null => l.preventionOneOff,
      (value: final years, years: true) => l.preventionEveryYears(years),
      (value: final count, years: false) => l.preventionEveryMonths(count),
    };

/// The vaccinations and check-ups the household names; an admin files,
/// changes and deletes them with the administration.
class PreventionTypesScreen extends ConsumerStatefulWidget {
  const PreventionTypesScreen({super.key});

  @override
  ConsumerState<PreventionTypesScreen> createState() =>
      _PreventionTypesScreenState();
}

class _PreventionTypesScreenState extends ConsumerState<PreventionTypesScreen> {
  List<PreventionType>? _types;
  String? _failed;

  @override
  void initState() {
    super.initState();
    // The texts of the page need it in place first.
    unawaited(Future.microtask(_load));
  }

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final types = await ref.read(preventionTypesProvider).read();
      if (mounted) setState(() => _types = types);
    } on AccountException catch (e) {
      if (mounted) {
        setState(
          () => _failed = adminErrorText(
            context.l10n,
            e,
            ref.read(adminUnlockProvider).stage,
            signedOut: context.l10n.preventionNeedsAdmin,
          ),
        );
      }
    }
  }

  Future<void> _open([PreventionType? type]) async {
    final said = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => PreventionTypeFormScreen(type: type)),
    );
    if (!mounted || said == null) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(said)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final types = _types;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(title: Text(l.preventionTitle)),
      floatingActionButton: types == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _open,
              icon: const Icon(Icons.add),
              label: Text(l.preventionAdd),
            ),
      body: switch ((types, _failed)) {
        (_, final String failed) => AdminLoadFailed(
          text: failed,
          onRetry: _load,
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<PreventionType> types, _) => RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Text(l.preventionHint, style: muted),
              ),
              if (types.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l.preventionEmpty, style: muted),
                ),
              for (final type in types)
                ListTile(
                  // Its own icon where one was chosen and the app knows it.
                  leading: type.icon != null && lucideKnows(type.icon)
                      ? LucideIcon(type.icon!, size: 24)
                      : Icon(
                          type.kind == 'checkup'
                              ? Icons.medical_services_outlined
                              : Icons.vaccines_outlined,
                        ),
                  title: Text(type.name),
                  subtitle: Text(
                    '${preventionKindLabel(l, type.kind)} · '
                    '${preventionIntervalLabel(l, type.intervalMonths)}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(type),
                ),
            ],
          ),
        ),
      },
    );
  }
}
