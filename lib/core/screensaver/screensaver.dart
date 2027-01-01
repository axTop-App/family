import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../db/database.dart';
import '../displays/wall_displays.dart';
import '../providers.dart';
import '../today/wall_mode.dart';

// The photo screensaver, as `public/components/photo-screensaver.js` of the
// web app: after a while untouched, photos from Immich over every page. The
// server says whether there are any for this account (`screensaver_enabled`);
// how long to wait and what to show is this device's choice, or a wall
// display's from its settings on the server.

/// Where the sync keeps `screensaver_enabled` of `/preferences`: `1` while
/// the server has photos for this account.
const screensaverEnabledKey = 'screensaver_enabled';

/// Whether the server has photos for this account: Immich is connected,
/// and for a wall display an admin switched them on for it.
final screensaverEnabledProvider = StreamProvider<bool>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(screensaverEnabledKey)))
      .watchSingleOrNull()
      .map((row) => row?.value == '1')
      .distinct();
});

/// The waits to choose, in seconds, never among them; five minutes unless
/// chosen.
const screensaverIdleSteps = displayIdleSteps;
const screensaverIdleDefault = 300;

/// How the screensaver behaves on this device. With [nightOnly] it starts
/// by itself only in the night hours.
typedef ScreensaverLook = ({
  int idleSeconds,
  bool clock,
  bool cover,
  bool nightOnly,
});

const defaultScreensaverLook = (
  idleSeconds: screensaverIdleDefault,
  clock: true,
  cover: false,
  nightOnly: false,
);

/// The choice of this device, kept beside the wall mode; for every account
/// but a wall display.
class OwnScreensaver extends AsyncNotifier<ScreensaverLook> {
  @override
  Future<ScreensaverLook> build() async {
    final store = ref.read(sessionStoreProvider);
    final idle = await store.screensaverIdle();
    return (
      idleSeconds: screensaverIdleSteps.contains(idle)
          ? idle!
          : screensaverIdleDefault,
      clock: await store.screensaverClock(),
      cover: await store.screensaverCover(),
      nightOnly: await store.screensaverNightOnly(),
    );
  }

  ScreensaverLook get _now => state.value ?? defaultScreensaverLook;

  Future<void> setIdle(int seconds) async {
    state = AsyncData((
      idleSeconds: seconds,
      clock: _now.clock,
      cover: _now.cover,
      nightOnly: _now.nightOnly,
    ));
    await ref
        .read(sessionStoreProvider)
        .setScreensaverIdle(seconds == screensaverIdleDefault ? null : seconds);
  }

  Future<void> setClock(bool on) async {
    state = AsyncData((
      idleSeconds: _now.idleSeconds,
      clock: on,
      cover: _now.cover,
      nightOnly: _now.nightOnly,
    ));
    await ref.read(sessionStoreProvider).setScreensaverClock(on);
  }

  Future<void> setCover(bool on) async {
    state = AsyncData((
      idleSeconds: _now.idleSeconds,
      clock: _now.clock,
      cover: on,
      nightOnly: _now.nightOnly,
    ));
    await ref.read(sessionStoreProvider).setScreensaverCover(on);
  }

  Future<void> setNightOnly(bool on) async {
    state = AsyncData((
      idleSeconds: _now.idleSeconds,
      clock: _now.clock,
      cover: _now.cover,
      nightOnly: on,
    ));
    await ref.read(sessionStoreProvider).setScreensaverNightOnly(on);
  }
}

final ownScreensaverProvider =
    AsyncNotifierProvider<OwnScreensaver, ScreensaverLook>(OwnScreensaver.new);

/// What applies here: a display's from its settings, every other account's
/// from this device.
final screensaverLookProvider = Provider<ScreensaverLook>((ref) {
  if (ref.watch(isDisplayProvider)) {
    final settings = ref.watch(displaySettingsProvider).value;
    return settings == null
        ? defaultScreensaverLook
        : (
            idleSeconds: settings.idleSeconds,
            clock: settings.showClock,
            cover: settings.coverPhoto,
            nightOnly: settings.nightOnly,
          );
  }
  return ref.watch(ownScreensaverProvider).value ?? defaultScreensaverLook;
});

/// Keeps what `/preferences` says of the screensaver and of a display's
/// settings, and only what changed, so nothing that watches them wakes for
/// nothing.
Future<void> keepScreensaverPreferences(
  AppDatabase db,
  Map<String, dynamic> data,
) async {
  Future<void> keep(String key, String? value) async {
    if (await db.readMeta(key) == value) return;
    if (value == null) {
      await (db.delete(db.meta)..where((m) => m.key.equals(key))).go();
    } else {
      await db.writeMeta(key, value);
    }
  }

  if (data.containsKey(displaySettingsKey)) {
    final settings = data[displaySettingsKey];
    await keep(
      displaySettingsKey,
      settings is Map ? jsonEncode(settings) : null,
    );
  }
  if (data.containsKey('screensaver_enabled')) {
    await keep(
      screensaverEnabledKey,
      data['screensaver_enabled'] == true ? '1' : null,
    );
  }
}

/// How often a wall display asks for its settings, as
/// `display-settings-sync.js` does.
const displayPreferencesEvery = Duration(seconds: 30);

final displayPreferencesEveryProvider = Provider<Duration>(
  (ref) => displayPreferencesEvery,
);

/// A wall display asks `/preferences` every 30 seconds while the app is in
/// front, so that what an admin changes for it arrives without a sync:
/// night hours, the wait, the clock, the crop and whether it shows photos
/// at all. Without a connection the last answer stays.
final displayPreferencesPollProvider = Provider<void>((ref) {
  if (!ref.watch(isDisplayProvider)) return;
  final api = ref.watch(apiClientProvider);
  if (api == null) return;
  final db = ref.watch(databaseProvider);
  var front = true;
  var asking = false;
  Future<void> ask() async {
    if (!front || asking) return;
    asking = true;
    try {
      final answer = await api.get('/preferences');
      final data = answer is Map<String, dynamic> ? answer['data'] : null;
      if (data is Map<String, dynamic>) {
        await keepScreensaverPreferences(db, data);
      }
    } on Object {
      // Offline or refused: what the display knew stays.
    } finally {
      asking = false;
    }
  }

  final timer = Timer.periodic(
    ref.watch(displayPreferencesEveryProvider),
    (_) => ask(),
  );
  final life = AppLifecycleListener(
    onResume: () {
      front = true;
      ask();
    },
    onHide: () => front = false,
  );
  ref.onDispose(() {
    timer.cancel();
    life.dispose();
  });
});

/// One photo of the screensaver, as `/screensaver/photos` names it.
class ScreensaverPhoto {
  const ScreensaverPhoto({
    required this.id,
    this.takenOn,
    this.takenAt,
    this.city,
    this.country,
  });

  final String id;

  /// The day it was where the photo was taken (`YYYY-MM-DD`); `null` where
  /// the server does not know it or does not say.
  final String? takenOn;

  /// The moment, in UTC.
  final DateTime? takenAt;
  final String? city;
  final String? country;

  static ScreensaverPhoto? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    if (id is! String || id.isEmpty) return null;
    final taken = row['takenAt'];
    final day = row['takenOn'];
    String? text(Object? value) =>
        value is String && value.trim().isNotEmpty ? value.trim() : null;
    return ScreensaverPhoto(
      id: id,
      takenOn: day is String && DateTime.tryParse(day) != null ? day : null,
      takenAt: taken is String ? DateTime.tryParse(taken)?.toUtc() : null,
      city: text(row['city']),
      country: text(row['country']),
    );
  }
}

/// The photos the server has for this account now; none where it has
/// none, `null` where it could not be asked.
Future<List<ScreensaverPhoto>?> readScreensaverPhotos(ApiClient api) async {
  try {
    final answer = await api.get('/screensaver/photos');
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! Map || data['enabled'] != true) return const [];
    final photos = data['photos'];
    return [
      if (photos is List)
        for (final row in photos) ?ScreensaverPhoto.of(row),
    ];
  } on Object {
    return null;
  }
}

/// Where the first photo of a showing starts, as the web app: anywhere.
typedef PickStart = int Function(int count);

int randomStart(int count) => count <= 1 ? 0 : Random().nextInt(count);

final pickStartProvider = Provider<PickStart>((ref) => randomStart);
