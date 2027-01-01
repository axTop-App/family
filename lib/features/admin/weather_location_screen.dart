import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/device_place.dart';
import '../../core/account/own_account.dart';
import '../../core/account/weather_location.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../core/widgets/weather_place_search.dart';
import 'account_action.dart';

/// For which place the household's weather is shown; an admin saves it
/// with the administration.
class WeatherLocationScreen extends ConsumerStatefulWidget {
  const WeatherLocationScreen({super.key});

  @override
  ConsumerState<WeatherLocationScreen> createState() =>
      _WeatherLocationScreenState();
}

class _WeatherLocationScreenState extends ConsumerState<WeatherLocationScreen>
    with WeatherPlaceSearching<WeatherLocationScreen> {
  WeatherSetup? _saved;
  WeatherSetup? _draft;

  /// Why the page could not load; `null` while it loads or once it did.
  String? _failed;
  bool _saving = false;
  bool _closing = false;

  /// The device is being asked where it is.
  bool _locating = false;

  WeatherLocationService get _service => ref.read(weatherLocationProvider);

  @override
  WeatherLocationService get placeService => _service;

  @override
  String placeErrorText(AccountException e) => _errorText(e);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  String _errorText(AccountException e) =>
      accountErrorText(context.l10n, e, ref.read(adminUnlockProvider).stage);

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final setup = await _service.read();
      if (mounted) setState(() => _saved = _draft = setup);
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _store(
    Future<WeatherSetup> Function() action,
    String done,
  ) async {
    if (_saving) return;
    final l = context.l10n;
    setState(() => _saving = true);
    try {
      final kept = await withAdministration(ref, l, action);
      if (!mounted) return;
      setState(() {
        _saved = _draft = kept;
        forgetSearch();
      });
      _say(done);
    } on AccountException catch (e) {
      if (mounted) {
        _say(
          adminErrorText(
            l,
            e,
            ref.read(adminUnlockProvider).stage,
            signedOut: l.weatherLocationNeedsAdmin,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Takes where the device is into the draft, without a name; "Speichern"
  /// sends it like a place that was searched for.
  Future<void> _locate() async {
    if (_saving || _locating) return;
    final l = context.l10n;
    setState(() => _locating = true);
    try {
      final position = await ref.read(devicePlaceProvider).locate(ask: true);
      if (!mounted) return;
      setState(() {
        _draft = _draft?.copyWith(position: position);
        forgetSearch();
      });
      _say(l.weatherLocateSuccess);
    } on DevicePlaceException catch (e) {
      if (mounted) _say(placeFailureText(l, e.failure));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null) return;
    final l = context.l10n;
    if (!draft.hasPlace) {
      _say(l.weatherPlaceRequired);
      return;
    }
    await _store(() => _service.save(draft), l.weatherLocationSaved);
  }

  Future<void> _remove() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.weatherRemoveTitle,
      confirm: l.weatherRemove,
    );
    if (!sure || !mounted) return;
    await _store(_service.remove, l.weatherRemoved);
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
    Navigator.of(context).pop();
  }

  String _sourceText(WeatherSetup setup) {
    final l = context.l10n;
    final place = setup.sourcePlace;
    return switch (setup.source) {
      WeatherSource.none => l.weatherSourceNone,
      WeatherSource.saved =>
        place == null
            ? l.weatherSourceSaved
            : '${l.weatherSourceSaved}, $place',
      WeatherSource.server =>
        place == null
            ? l.weatherSourceServer
            : '${l.weatherSourceServer}, $place',
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final draft = _draft;
    final saved = _saved;
    final dirty = draft != null && draft != saved;
    return FormGuard(
      canPop: !_saving && (_closing || !dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.weatherLocationTitle),
          actions: [
            TextButton(
              onPressed: draft == null || _saving ? null : _save,
              child: Text(l.save),
            ),
          ],
        ),
        body: switch ((draft, _failed)) {
          (_, final String failed) => AdminLoadFailed(
            text: failed,
            onRetry: _load,
          ),
          (null, _) => const Center(child: CircularProgressIndicator()),
          (final WeatherSetup draft, _) => AbsorbPointer(
            absorbing: _saving || _locating,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Text(l.weatherLocationHint, style: muted),
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.wb_sunny_outlined),
                    title: Text(l.weatherSourceLabel),
                    subtitle: Text(_sourceText(saved ?? draft)),
                  ),
                ),
                const SizedBox(height: 16),
                ...placeSearch(
                  context,
                  helperText: l.weatherPlaceHint,
                  chosen: (place) =>
                      draft.latitude == place.latitude &&
                      draft.longitude == place.longitude,
                  onTap: (place) =>
                      setState(() => _draft = _draft!.copyWith(place: place)),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const Key('weather locate'),
                    onPressed: _locating ? null : _locate,
                    icon: _locating
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location),
                    label: Text(l.weatherLocateBtn),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  draft.hasPlace
                      ? l.weatherPlaceCurrent(
                          draft.city.isEmpty
                              ? '${draft.latitude}, ${draft.longitude}'
                              : draft.city,
                        )
                      : l.weatherPlaceNone,
                  style: muted,
                ),
                const SizedBox(height: 20),
                Text(l.weatherUnitsLabel, style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: false,
                      label: Text(l.weatherUnitsMetric),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text(l.weatherUnitsImperial),
                    ),
                  ],
                  selected: {draft.imperial},
                  onSelectionChanged: (chosen) => setState(
                    () => _draft = _draft!.copyWith(imperial: chosen.first),
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.weatherAutoLocateLabel),
                  subtitle: Text(l.weatherAutoLocateHint),
                  value: draft.autoLocate,
                  onChanged: (on) =>
                      setState(() => _draft = _draft!.copyWith(autoLocate: on)),
                ),
                if (saved?.source == WeatherSource.saved) ...[
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: _remove,
                      icon: const Icon(Icons.cloud_off_outlined),
                      label: Text(l.weatherRemove),
                    ),
                  ),
                ],
              ],
            ),
          ),
        },
      ),
    );
  }
}
