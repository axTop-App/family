import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/account/two_factor_household.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/widgets/common.dart';
import 'account_action.dart';

/// Who in the household has a second factor, and the switch that makes it
/// required for everyone.
class TwoFactorHouseholdScreen extends ConsumerStatefulWidget {
  const TwoFactorHouseholdScreen({super.key});

  @override
  ConsumerState<TwoFactorHouseholdScreen> createState() =>
      _TwoFactorHouseholdScreenState();
}

class _TwoFactorHouseholdScreenState
    extends ConsumerState<TwoFactorHouseholdScreen> {
  TwoFactorHousehold? _overview;
  String? _failed;
  bool _saving = false;

  TwoFactorHouseholdService get _service =>
      ref.read(twoFactorHouseholdProvider);

  @override
  void initState() {
    super.initState();
    // The texts of the administration need the page in place first.
    unawaited(Future.microtask(_load));
  }

  String _errorText(AccountException e) => adminErrorText(
    context.l10n,
    e,
    ref.read(adminUnlockProvider).stage,
    signedOut: context.l10n.twoFactorHouseholdNeedsAdmin,
  );

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final overview = await withAdministration(
        ref,
        context.l10n,
        _service.read,
      );
      if (mounted) setState(() => _overview = overview);
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  Future<void> _require(bool on) async {
    final overview = _overview;
    if (overview == null || _saving) return;
    final l = context.l10n;
    setState(() => _saving = true);
    try {
      final now = await withAdministration(ref, l, () => _service.require(on));
      if (mounted) {
        setState(
          () => _overview = TwoFactorHousehold(
            members: overview.members,
            required: now,
          ),
        );
      }
    } on AccountException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(_errorText(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final overview = _overview;
    return Scaffold(
      appBar: AppBar(title: Text(l.twoFactorHouseholdTitle)),
      body: switch ((overview, _failed)) {
        (_, final String failed) => AdminLoadFailed(
          text: failed,
          onRetry: _load,
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final TwoFactorHousehold overview, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(
              l.twoFactorHouseholdHint,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              clipBehavior: Clip.antiAlias,
              child: SwitchListTile(
                title: Text(l.twoFactorHouseholdRequire),
                subtitle: Text(l.twoFactorHouseholdRequireHint),
                value: overview.required,
                onChanged: _saving ? null : _require,
              ),
            ),
            SectionHeader(l.membersTitle),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final member in overview.members)
                    ListTile(
                      leading: Icon(
                        member.enabled
                            ? Icons.verified_user_outlined
                            : Icons.gpp_maybe_outlined,
                        color: member.enabled ? scheme.primary : scheme.error,
                      ),
                      title: Text(member.name),
                      subtitle: Text(
                        member.enabled
                            ? l.twoFactorHouseholdMemberOn
                            : l.twoFactorHouseholdMemberOff,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      },
    );
  }
}
