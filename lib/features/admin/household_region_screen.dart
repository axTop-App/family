import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/household_region.dart';
import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/look/regions.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'account_action.dart';

/// The region of the household, which sets currency and formats at once,
/// the language the server stores its own entries in, the currency and the
/// time zone; an admin sets each at once with the administration.
class HouseholdRegionScreen extends ConsumerStatefulWidget {
  const HouseholdRegionScreen({super.key});

  @override
  ConsumerState<HouseholdRegionScreen> createState() =>
      _HouseholdRegionScreenState();
}

class _HouseholdRegionScreenState extends ConsumerState<HouseholdRegionScreen> {
  HouseholdRegion? _region;

  /// Why the page could not load; `null` while it loads or once it did.
  String? _failed;
  bool _saving = false;

  /// Counts the answers, so that a choice that did not happen is shown as
  /// the server keeps it.
  int _shown = 0;

  HouseholdRegionService get _service => ref.read(householdRegionProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final region = await _service.read();
      if (mounted) setState(() => _region = region);
    } on AccountException catch (e) {
      if (mounted) {
        setState(
          () => _failed = accountErrorText(
            context.l10n,
            e,
            ref.read(adminUnlockProvider).stage,
          ),
        );
      }
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _save(Map<String, Object?> change, {String? saved}) async {
    if (_saving) return;
    final l = context.l10n;
    setState(() => _saving = true);
    try {
      final kept = await withAdministration(
        ref,
        l,
        () => _service.save(change),
      );
      if (!mounted) return;
      setState(() => _region = kept);
      _say(saved ?? l.householdRegionSaved);
    } on AccountException catch (e) {
      if (mounted) {
        _say(
          adminErrorText(
            l,
            e,
            ref.read(adminUnlockProvider).stage,
            signedOut: l.householdRegionNeedsAdmin,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _shown++;
        });
      }
    }
  }

  Future<void> _chooseZone(HouseholdRegion region) async {
    final chosen = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => _ZonePicker(
          chosen: region.timezone,
          // While a zone is chosen, the one that counts is that zone; what
          // the server would take instead it does not say.
          automatic: region.timezone == null ? region.timezoneEffective : null,
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    final zone = chosen.isEmpty ? null : chosen;
    if (zone == region.timezone) return;
    await _save({'timezone': zone});
  }

  /// The regions of the web app under its names. "Benutzerdefiniert" is
  /// only there while it is the state: here the single values always
  /// stand below and in the own settings.
  Widget _regionChoice(AppLocalizations l, HouseholdRegion region) {
    final shown = region.shownRegion;
    return DropdownButtonFormField<String>(
      key: ValueKey('region $_shown $shown'),
      initialValue: shown,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: l.regionLabel,
        helperText: switch (regionFullName(shown, l.localeName)) {
          final name? => l.regionHintNamed(name, l.regionHint),
          null => l.regionHint,
        },
        helperMaxLines: 6,
      ),
      items: [
        for (final named in regionsNamed(l.localeName))
          DropdownMenuItem(value: named.code, child: Text(named.short)),
        if (shown == customRegion)
          DropdownMenuItem(value: customRegion, child: Text(l.regionCustom)),
      ],
      onChanged: (code) {
        if (code == null || code == shown) return;
        final change = HouseholdRegion.choosing(code);
        if (change != null) unawaited(_save(change, saved: l.regionSaved));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final region = _region;
    return Scaffold(
      appBar: AppBar(title: Text(l.householdRegionTitle)),
      body: switch ((region, _failed)) {
        (_, final String failed) => AdminLoadFailed(
          text: failed,
          onRetry: _load,
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final HouseholdRegion region, _) => AbsorbPointer(
          absorbing: _saving,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Text(l.householdRegionHint, style: muted),
              const SizedBox(height: 20),
              _regionChoice(l, region),
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                key: ValueKey('language $_shown ${region.language}'),
                initialValue: region.language ?? '',
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l.dataLanguageLabel,
                  helperText: l.dataLanguageHint,
                  helperMaxLines: 4,
                ),
                items: [
                  DropdownMenuItem(
                    value: '',
                    child: Text(switch (dataLanguages[region.languageAuto]) {
                      final name? => l.automaticWith(name),
                      null => l.automatic,
                    }),
                  ),
                  for (final MapEntry(:key, :value) in dataLanguages.entries)
                    DropdownMenuItem(value: key, child: Text(value)),
                ],
                onChanged: (code) {
                  final language = code == null || code.isEmpty ? null : code;
                  if (language != region.language) {
                    unawaited(_save({'language': language}));
                  }
                },
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                key: ValueKey('currency $_shown ${region.currency}'),
                initialValue: region.currency,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l.currencyLabel,
                  helperText: l.currencyHint,
                  helperMaxLines: 3,
                ),
                items: [
                  for (final code in {...householdCurrencies, region.currency})
                    DropdownMenuItem(
                      value: code,
                      child: Text(currencyLabel(code, l.localeName)),
                    ),
                ],
                onChanged: (code) {
                  if (code != null && code != region.currency) {
                    unawaited(_save({'currency': code}));
                  }
                },
              ),
              const SizedBox(height: 20),
              InkWell(
                onTap: () => _chooseZone(region),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: l.timezoneLabel,
                    helperText: l.timezoneHint,
                    helperMaxLines: 4,
                    suffixIcon: const Icon(Icons.chevron_right),
                  ),
                  child: Text(switch (region.timezone) {
                    final zone? => zoneLabel(zone),
                    null => l.automaticWith(
                      zoneLabel(region.timezoneEffective ?? 'UTC'),
                    ),
                  }),
                ),
              ),
              if (_saving) ...[
                const SizedBox(height: 16),
                const Center(child: CircularProgressIndicator()),
              ],
            ],
          ),
        ),
      },
    );
  }
}

/// A zone as people read it: `America/New York`.
String zoneLabel(String zone) => zone.replaceAll('_', ' ');

/// Finds a time zone by name; answers it, or `''` for automatic.
class _ZonePicker extends StatefulWidget {
  const _ZonePicker({required this.chosen, required this.automatic});

  final String? chosen;
  final String? automatic;

  @override
  State<_ZonePicker> createState() => _ZonePickerState();
}

class _ZonePickerState extends State<_ZonePicker> {
  final _zones = zoneNames();
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final words = _query.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    final found = [
      for (final zone in _zones)
        if (words.every(zoneLabel(zone).toLowerCase().contains)) zone,
    ];
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          autofocus: true,
          decoration: InputDecoration(
            hintText: l.timezoneSearch,
            border: InputBorder.none,
          ),
          onChanged: (text) => setState(() => _query = text),
        ),
      ),
      body: ListView.builder(
        itemCount: found.length + (_query.isEmpty ? 1 : 0),
        itemBuilder: (context, index) {
          if (_query.isEmpty && index == 0) {
            return ListTile(
              title: Text(switch (widget.automatic) {
                final zone? => l.automaticWith(zoneLabel(zone)),
                null => l.automatic,
              }),
              trailing: widget.chosen == null ? const Icon(Icons.check) : null,
              onTap: () => Navigator.of(context).pop(''),
            );
          }
          final zone = found[index - (_query.isEmpty ? 1 : 0)];
          return ListTile(
            title: Text(zoneLabel(zone)),
            trailing: zone == widget.chosen ? const Icon(Icons.check) : null,
            onTap: () => Navigator.of(context).pop(zone),
          );
        },
      ),
    );
  }
}
