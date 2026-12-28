import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/health/cycle.dart' show cycleShownKey;
import '../../core/health/health.dart' show healthArea;
import '../../core/health/health_failure.dart';
import '../../core/health/health_privacy.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../health/health_person.dart';
import '../health/health_providers.dart';

/// The name of a part of health whose visibility is chosen.
String healthScopeLabel(AppLocalizations l, String scope) => switch (scope) {
  'meds' => l.healthTabMedications,
  'labs' => l.healthTabLabs,
  'activities' => l.healthTabActivity,
  'prevention' => l.healthTabPrevention,
  'nutrition' => l.healthTabNutrition,
  'fasting' => l.healthTabFasting,
  _ when scope.startsWith('vital:') => vitalTypeName(l, scope.substring(6)),
  _ => scope,
};

/// "Gesundheit" of the own settings, as the web app's sheet: whether the
/// cycle shows, whether caregivers are told about check-ups, and what new
/// entries of each part start as. Only with a connection.
class OwnHealthScreen extends ConsumerStatefulWidget {
  const OwnHealthScreen({super.key});

  @override
  ConsumerState<OwnHealthScreen> createState() => _OwnHealthState();
}

class _OwnHealthState extends ConsumerState<OwnHealthScreen> {
  HealthOwnSettings? _settings;
  HealthFailure? _failed;

  /// What is being saved: a preference's key or a part's scope.
  final _saving = <String>{};

  /// The part just changed, whose entries there are may follow.
  ({String scope, String visibility})? _pending;
  var _applying = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    await ref.read(authProvider.future);
    if (!mounted) return;
    final client = ref.read(healthPrivacyClientProvider);
    if (client == null) {
      setState(() => _failed = HealthFailure.signedOut);
      return;
    }
    try {
      final settings = await client.settings();
      if (mounted) setState(() => _settings = settings);
    } on HealthPrivacyException catch (e) {
      if (mounted) setState(() => _failed = e.failure);
    }
  }

  void _reload() {
    setState(() {
      _settings = null;
      _failed = null;
    });
    unawaited(_load());
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _setPreference(String key, bool value, String saved) async {
    final client = ref.read(healthPrivacyClientProvider);
    final settings = _settings;
    if (client == null || settings == null) return;
    final l = context.l10n;
    setState(() => _saving.add(key));
    try {
      final now = await client.savePreference(settings, key, value);
      if (key == 'health_cycle_enabled_user') {
        // The chip "Zyklus" follows at once, not with the next sync.
        await ref
            .read(databaseProvider)
            .writeMeta(cycleShownKey, now.cycleShown ? '1' : '0');
      }
      if (!mounted) return;
      setState(() => _settings = now);
      _say(saved);
    } on HealthPrivacyException catch (e) {
      if (mounted) _say(healthFailureText(l, e.failure));
    } finally {
      if (mounted) setState(() => _saving.remove(key));
    }
  }

  Future<void> _setDefault(String scope, String visibility) async {
    final client = ref.read(healthPrivacyClientProvider);
    final settings = _settings;
    if (client == null || settings == null) return;
    final l = context.l10n;
    setState(() {
      _saving.add(scope);
      _pending = null;
    });
    try {
      final defaults = await client.setDefault(scope, visibility);
      if (!mounted) return;
      setState(() {
        _settings = settings.withDefaults(defaults);
        _pending = (scope: scope, visibility: visibility);
      });
    } on HealthPrivacyException catch (e) {
      // The choice falls back to what was saved.
      if (mounted) _say(healthFailureText(l, e.failure));
    } finally {
      if (mounted) setState(() => _saving.remove(scope));
    }
  }

  Future<void> _apply() async {
    final client = ref.read(healthPrivacyClientProvider);
    final pending = _pending;
    if (client == null || pending == null || _applying) return;
    final l = context.l10n;
    setState(() => _applying = true);
    try {
      final updated = await client.apply(pending.scope, pending.visibility);
      if (!mounted) return;
      setState(() => _pending = null);
      _say(l.ownHealthVisibilityApplied(updated));
    } on HealthPrivacyException catch (e) {
      if (mounted) _say(healthFailureText(l, e.failure));
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final settings = _settings;
    final failed = _failed;
    return Scaffold(
      appBar: AppBar(title: Text(l.ownHealthTitle)),
      body: failed != null
          ? ListView(
              children: [
                HealthLoadFailed(
                  failure: failed,
                  fallback: healthFailureText(l, failed),
                  onRetry: _reload,
                ),
              ],
            )
          : settings == null
          ? const Center(child: CircularProgressIndicator())
          : _content(context, settings),
    );
  }

  Widget _content(BuildContext context, HealthOwnSettings settings) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final session = ref.watch(authProvider).value;
    final mayWrite = session?.moduleAccess(healthArea) == 'write';
    final mayFast = session?.mayFast ?? false;
    final pending = _pending;
    Widget hint(String text, {Key? key}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Text(text, key: key, style: muted),
    );
    Widget scope(String scope) {
      final busy = _saving.contains(scope);
      final label = healthScopeLabel(l, scope);
      return ListTile(
        key: ValueKey('own health $scope'),
        title: Text(label),
        trailing: DropdownButton<String>(
          value: settings.visibilityOf(scope),
          underline: const SizedBox.shrink(),
          items: [
            DropdownMenuItem(
              value: 'private',
              child: Text(l.healthVisibilityPrivate),
            ),
            DropdownMenuItem(
              value: 'family',
              child: Text(l.healthVisibilityFamily),
            ),
          ],
          onChanged: !mayWrite || busy
              ? null
              : (chosen) {
                  if (chosen != null &&
                      chosen != settings.visibilityOf(scope)) {
                    _setDefault(scope, chosen);
                  }
                },
        ),
      );
    }

    // Right below the part just changed, where the eye is.
    Widget question(({String scope, String visibility}) pending) => Card(
      key: const ValueKey('own health apply'),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.ownHealthVisibilityApplyHint(
                healthScopeLabel(l, pending.scope),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.tonal(
              key: const ValueKey('own health apply button'),
              onPressed: _applying ? null : _apply,
              child: Text(l.ownHealthVisibilityApply),
            ),
          ],
        ),
      ),
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        SectionHeader(l.healthTabCycle),
        SwitchListTile(
          key: const ValueKey('own health cycle'),
          title: Text(l.ownHealthCycleLabel),
          value: settings.cycleOwn,
          onChanged:
              !settings.cycleHousehold ||
                  _saving.contains('health_cycle_enabled_user')
              ? null
              : (value) => _setPreference(
                  'health_cycle_enabled_user',
                  value,
                  l.ownHealthCycleSaved,
                ),
        ),
        hint(l.ownHealthCycleHint),
        if (!settings.cycleHousehold) hint(l.ownHealthCycleHouseholdOff),
        if (settings.cycleShown) hint(l.ownHealthCycleSettingsHint),
        SectionHeader(l.healthTabPrevention),
        SwitchListTile(
          key: const ValueKey('own health notify'),
          title: Text(l.ownHealthNotifyLabel),
          value: settings.notifyCaregivers,
          onChanged: _saving.contains('health_prevention_notify_caregivers')
              ? null
              : (value) => _setPreference(
                  'health_prevention_notify_caregivers',
                  value,
                  l.ownHealthNotifySaved,
                ),
        ),
        hint(l.ownHealthNotifyHint),
        SectionHeader(l.ownHealthVisibilityTitle),
        hint(l.ownHealthVisibilityHint),
        if (!mayWrite) hint(l.healthFailReadOnly),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(l.healthTabVitals, style: theme.textTheme.titleSmall),
        ),
        for (final type in healthVitalScopes) ...[
          scope(vitalScope(type)),
          if (pending?.scope == vitalScope(type)) question(pending!),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            l.ownHealthVisibilityOther,
            style: theme.textTheme.titleSmall,
          ),
        ),
        for (final area in healthAreaScopes)
          if (area != 'fasting' || mayFast) ...[
            scope(area),
            if (pending?.scope == area) question(pending!),
          ],
        hint(l.ownHealthVisibilityCaregivers),
      ],
    );
  }
}
