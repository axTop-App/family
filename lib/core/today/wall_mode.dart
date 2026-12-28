import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_controller.dart';
import '../displays/wall_displays.dart';
import '../providers.dart';

// The wall mode of "Today", as `public/utils/wall-mode.js` of the web app:
// a state of this device, never of the account, and dark in the night
// hours of the device.

/// Where the sync keeps a wall display's own settings, as `/preferences`
/// names them under `display_device_settings`.
const displaySettingsKey = 'display_device_settings';

/// Whether "Today" shows as the wall on this device. Kept beside the look
/// of the app, so it outlasts signing out, as `localStorage` does there.
class WallMode extends AsyncNotifier<bool> {
  @override
  Future<bool> build() => ref.read(sessionStoreProvider).wallMode();

  Future<void> set(bool on) async {
    state = AsyncData(on);
    await ref.read(sessionStoreProvider).setWallMode(on);
  }
}

final wallModeProvider = AsyncNotifierProvider<WallMode, bool>(WallMode.new);

/// Dark from this hour until that one.
typedef NightHours = ({int from, int until});

/// As `night-hours.js` of the web app.
const defaultNightHours = (from: 22, until: 6);

/// `22-6` as [NightHours]; `null` where it is none.
NightHours? parseNightHours(String? text) {
  final parts = text?.split('-');
  if (parts == null || parts.length != 2) return null;
  final from = int.tryParse(parts[0]);
  final until = int.tryParse(parts[1]);
  if (from == null || until == null) return null;
  if (from < 0 || from > 23 || until < 0 || until > 23) return null;
  return (from: from, until: until);
}

String nightHoursText(NightHours hours) => '${hours.from}-${hours.until}';

/// Whether [now] lies in [hours]. A window over midnight holds from its
/// start or until its end, any other from its start and until its end;
/// one without length never.
bool isNightHour(DateTime now, NightHours hours) {
  final hour = now.hour;
  if (hours.from == hours.until) return false;
  return hours.from > hours.until
      ? hour >= hours.from || hour < hours.until
      : hour >= hours.from && hour < hours.until;
}

/// The night hours chosen on this device, for every account but a wall
/// display.
class OwnNightHours extends AsyncNotifier<NightHours> {
  @override
  Future<NightHours> build() async =>
      parseNightHours(await ref.read(sessionStoreProvider).nightHours()) ??
      defaultNightHours;

  Future<void> set(NightHours hours) async {
    state = AsyncData(hours);
    await ref
        .read(sessionStoreProvider)
        .setNightHours(
          hours == defaultNightHours ? null : nightHoursText(hours),
        );
  }
}

final ownNightHoursProvider = AsyncNotifierProvider<OwnNightHours, NightHours>(
  OwnNightHours.new,
);

/// A wall display's own settings as the server named them last; `null`
/// while an admin has set none.
final displaySettingsProvider = StreamProvider<DisplaySettings?>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(displaySettingsKey)))
      .watchSingleOrNull()
      .map((row) {
        final text = row?.value;
        if (text == null) return null;
        try {
          return DisplaySettings.of(jsonDecode(text));
        } on FormatException {
          return null;
        }
      });
});

/// The night hours that apply here: a display's from its settings, every
/// other account's from this device.
final nightHoursProvider = Provider<NightHours>((ref) {
  if (ref.watch(isDisplayProvider)) {
    final settings = ref.watch(displaySettingsProvider).value;
    return settings == null
        ? defaultNightHours
        : (from: settings.nightFrom, until: settings.nightUntil);
  }
  return ref.watch(ownNightHoursProvider).value ?? defaultNightHours;
});

/// Whether the wall is in front: the mode is on and "Today" shows. The
/// shell says so after each frame it built.
class WallShows extends Notifier<bool> {
  @override
  bool build() {
    // Signing in or out leaves no wall in front.
    ref.watch(authProvider.select((session) => session.value != null));
    return false;
  }

  void set(bool shows) {
    if (state != shows) state = shows;
  }
}

final wallShowsProvider = NotifierProvider<WallShows, bool>(WallShows.new);

/// Hides the bars of the system while the wall is in front.
typedef SystemBars = Future<void> Function(bool hidden);

Future<void> deviceSystemBars(bool hidden) =>
    SystemChrome.setEnabledSystemUIMode(
      hidden ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );

final systemBarsProvider = Provider<SystemBars>((ref) => deviceSystemBars);

/// Follows [wallShowsProvider] with the bars of the system; the app as it
/// starts is left alone.
final wallBarsProvider = Provider<void>((ref) {
  ref.listen(wallShowsProvider, (_, shows) {
    ref.read(systemBarsProvider)(shows).ignore();
  });
});
