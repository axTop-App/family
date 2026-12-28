import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/device_place.dart';
import '../../core/account/own_account.dart';
import '../../core/account/weather_location.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/providers.dart';
import '../../core/today/weather_pull.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/weather_place_search.dart';
import '../admin/account_action.dart';

/// "Mein Standort": the place of the account's own weather, as the web
/// app's settings have it. Without one the household's counts.
class OwnWeatherScreen extends ConsumerStatefulWidget {
  const OwnWeatherScreen({super.key});

  @override
  ConsumerState<OwnWeatherScreen> createState() => _OwnWeatherScreenState();
}

class _OwnWeatherScreenState extends ConsumerState<OwnWeatherScreen>
    with WeatherPlaceSearching<OwnWeatherScreen> {
  OwnWeather? _own;
  String? _failed;
  bool _saving = false;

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
      accountErrorText(context.l10n, e, AdminStage.none);

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final own = await _service.readOwn();
      if (mounted) setState(() => _own = own);
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  /// Makes where the device is the own place; with [follow] it follows the
  /// device from now on. The person is asked for the permission where the
  /// app does not hold it.
  Future<void> _locate({bool follow = false}) async {
    if (_saving || _locating) return;
    final l = context.l10n;
    setState(() => _locating = true);
    final DevicePosition position;
    try {
      position = await ref.read(devicePlaceProvider).locate(ask: true);
    } on DevicePlaceException catch (e) {
      if (mounted) {
        setState(() => _locating = false);
        _say(placeFailureText(l, e.failure));
      }
      return;
    }
    if (!mounted) return;
    setState(() => _locating = false);
    await _store(
      () => _service.locateOwn(position, follow: follow),
      l.weatherLocateSuccess,
    );
  }

  /// Runs [action] and shows what counts afterwards; says [done] where
  /// the page does not show the change by itself.
  Future<void> _store(
    Future<OwnWeather> Function() action, [
    String? done,
  ]) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final own = await action();
      if (!mounted) return;
      setState(() {
        _own = own;
        forgetSearch();
      });
      if (done != null) _say(done);
      // "Today" shows the weather of the place at once.
      if (ref.read(apiClientProvider) case final api?) {
        unawaited(
          pullWeather(
            api,
            ref.read(databaseProvider),
            DateTime.now(),
          ).catchError((_) {}),
        );
      }
    } on AccountException catch (e) {
      if (mounted) _say(_errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final own = _own;
    return Scaffold(
      appBar: AppBar(title: Text(l.ownWeatherTitle)),
      body: switch ((own, _failed)) {
        (_, final String failed) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(failed, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.tonal(onPressed: _load, child: Text(l.retry)),
              ],
            ),
          ),
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final OwnWeather own, _) => AbsorbPointer(
          absorbing: _saving || _locating,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Text(l.ownWeatherDescription, style: muted),
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  key: const Key('own weather source'),
                  leading: Icon(
                    own.own ? Icons.person_pin_circle_outlined : Icons.home,
                  ),
                  title: Text(
                    own.own
                        ? l.ownWeatherSourceUser
                        : l.ownWeatherSourceHousehold,
                  ),
                  subtitle: switch (own.own
                      ? own.city ?? own.coordinates
                      : own.householdCity) {
                    final city? => Text(city),
                    null when !own.configured => Text(l.ownWeatherNone),
                    null => null,
                  },
                ),
              ),
              const SizedBox(height: 16),
              ...placeSearch(
                context,
                chosen: (place) =>
                    own.latitude == place.latitude &&
                    own.longitude == place.longitude,
                onTap: (place) =>
                    _store(() => _service.saveOwn(place), l.ownWeatherSaved),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('own weather locate'),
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
              const SizedBox(height: 20),
              Text(l.weatherUnitsLabel, style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              SegmentedButton<bool>(
                key: const Key('own weather units'),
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
                selected: {own.imperial},
                onSelectionChanged: (chosen) =>
                    _store(() => _service.saveOwnUnits(imperial: chosen.first)),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                key: const Key('own weather follow'),
                contentPadding: EdgeInsets.zero,
                title: Text(l.weatherAutoLocateLabel),
                subtitle: Text(
                  own.canFollow || own.follows
                      ? l.ownWeatherFollowHint
                      : l.ownWeatherFollowBlocked,
                ),
                value: own.follows,
                // Switching it on asks where the device is at once, as the
                // web app does; switching it off is always possible.
                onChanged: own.follows
                    ? (_) => _store(() => _service.saveOwnFollow(follow: false))
                    : own.canFollow
                    ? (_) => _locate(follow: true)
                    : null,
              ),
              if (own.own) ...[
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _store(_service.resetOwn, l.ownWeatherReset),
                    icon: const Icon(Icons.home_outlined),
                    label: Text(l.ownWeatherUseHousehold),
                  ),
                ),
              ],
            ],
          ),
        ),
      },
    );
  }
}
