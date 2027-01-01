import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';

/// Never: no wait starts the photo screensaver, only a hand.
const displayIdleNever = 0;

/// How long a wall display waits untouched before the photo screensaver
/// starts, in seconds: the steps the server accepts. Never is one of them
/// since v2.104.0.
const displayIdleSteps = [60, 120, 300, 600, 900, displayIdleNever];

/// What a wall display does when nobody touches it, for that one display.
class DisplaySettings {
  const DisplaySettings({
    this.nightFrom = 22,
    this.nightUntil = 6,
    this.idleSeconds = 300,
    this.showClock = true,
    this.coverPhoto = false,
    this.nightOnly = false,
  });

  /// What the server keeps, or `null` where it is no valid set.
  static DisplaySettings? of(Object? row) {
    if (row is! Map) return null;
    final from = row['night_from'];
    final until = row['night_until'];
    final idle = row['idle_seconds'];
    final clock = row['show_clock'];
    final cover = row['cover_photo'];
    // Missing in what was stored before v2.104.0.
    final nightOnly = row['night_only'] ?? false;
    if (from is! int || until is! int || idle is! int) return null;
    if (clock is! bool || cover is! bool || nightOnly is! bool) return null;
    final settings = DisplaySettings(
      nightFrom: from,
      nightUntil: until,
      idleSeconds: idle,
      showClock: clock,
      coverPhoto: cover,
      nightOnly: nightOnly,
    );
    return settings.valid ? settings : null;
  }

  /// Dark from this hour of the household's clock …
  final int nightFrom;

  /// … until this one.
  final int nightUntil;
  final int idleSeconds;
  final bool showClock;

  /// Photos fill the screen instead of fitting into it.
  final bool coverPhoto;

  /// By itself the screensaver starts only in the night hours.
  final bool nightOnly;

  static bool _hour(int value) => value >= 0 && value <= 23;

  /// The rules of the server: two different hours, a known wait.
  bool get valid =>
      _hour(nightFrom) &&
      _hour(nightUntil) &&
      nightFrom != nightUntil &&
      displayIdleSteps.contains(idleSeconds);

  /// What is sent. A server before v2.104.0 refuses a name it does not know,
  /// and a missing one means no on every other.
  Map<String, Object> get json => {
    'night_from': nightFrom,
    'night_until': nightUntil,
    'idle_seconds': idleSeconds,
    'show_clock': showClock,
    'cover_photo': coverPhoto,
    if (nightOnly) 'night_only': nightOnly,
  };

  DisplaySettings copyWith({
    int? nightFrom,
    int? nightUntil,
    int? idleSeconds,
    bool? showClock,
    bool? coverPhoto,
    bool? nightOnly,
  }) => DisplaySettings(
    nightFrom: nightFrom ?? this.nightFrom,
    nightUntil: nightUntil ?? this.nightUntil,
    idleSeconds: idleSeconds ?? this.idleSeconds,
    showClock: showClock ?? this.showClock,
    coverPhoto: coverPhoto ?? this.coverPhoto,
    nightOnly: nightOnly ?? this.nightOnly,
  );

  @override
  bool operator ==(Object other) =>
      other is DisplaySettings &&
      other.nightFrom == nightFrom &&
      other.nightUntil == nightUntil &&
      other.idleSeconds == idleSeconds &&
      other.showClock == showClock &&
      other.coverPhoto == coverPhoto &&
      other.nightOnly == nightOnly;

  @override
  int get hashCode => Object.hash(
    nightFrom,
    nightUntil,
    idleSeconds,
    showClock,
    coverPhoto,
    nightOnly,
  );
}

/// A device that was paired to a wall display.
class DisplayDevice {
  const DisplayDevice({
    required this.id,
    this.label = '',
    this.lastSeenAt,
    this.revokedAt,
    this.revoked = false,
  });

  static DisplayDevice? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    if (id is! int) return null;
    final label = row['label'];
    return DisplayDevice(
      id: id,
      label: label is String ? label.trim() : '',
      lastSeenAt: _moment(row['last_seen_at']),
      revokedAt: _moment(row['revoked_at']),
      revoked: row['revoked_at'] != null,
    );
  }

  final int id;

  /// The name the tablet gave itself; may be empty.
  final String label;
  final DateTime? lastSeenAt;

  /// When its access ended; it shows nothing since.
  final DateTime? revokedAt;

  /// Its access ended: the server set a moment, readable or not.
  final bool revoked;
}

DateTime? _moment(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

/// An account of its own for one tablet on the wall.
class WallDisplay {
  const WallDisplay({
    required this.id,
    required this.name,
    this.showScreensaver = false,
    this.settings,
    this.devices = const [],
  });

  static WallDisplay? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    if (id is! int) return null;
    final name = row['display_name'];
    final devices = row['devices'];
    return WallDisplay(
      id: id,
      name: name is String ? name : '',
      showScreensaver: row['show_screensaver'] == true,
      settings: DisplaySettings.of(row['device_settings']),
      devices: [
        if (devices is List)
          for (final device in devices) ?DisplayDevice.of(device),
      ],
    );
  }

  final int id;
  final String name;
  final bool showScreensaver;

  /// `null` until an admin saved some: the tablet keeps its own till then.
  final DisplaySettings? settings;
  final List<DisplayDevice> devices;

  /// A device still uses it.
  bool get paired => devices.any((device) => !device.revoked);
}

/// The displays and the areas every one of them shows.
typedef WallDisplayList = ({List<WallDisplay> displays, List<String> areas});

/// A code a tablet pairs with, once, before [expiresAt].
class PairingCode {
  const PairingCode(this.code, this.expiresAt);

  final String code;
  final DateTime? expiresAt;

  /// Five and five, as the web app shows it.
  String get grouped =>
      code.length <= 5 ? code : '${code.substring(0, 5)} ${code.substring(5)}';
}

enum WallDisplayFailure {
  /// The display or the device is gone meanwhile.
  gone,

  /// A device still paired cannot be removed; it is revoked first.
  stillPaired,

  /// The server refused what was sent.
  refused,
}

class WallDisplayException implements Exception {
  const WallDisplayException(this.failure);

  final WallDisplayFailure failure;

  @override
  String toString() => 'WallDisplayException($failure)';
}

/// The wall displays of the household, for an admin with the
/// administration signed in.
class WallDisplays {
  WallDisplays(this._ref);

  final Ref _ref;

  Future<T> _run<T>(Future<T> Function(ApiClient api) action) =>
      _ref.read(ownAccountProvider).administered((api) async {
        try {
          return await action(api);
        } on ApiException catch (e) {
          final failure = switch (e.statusCode) {
            404 => WallDisplayFailure.gone,
            409 when e.reason == 'display_device_active' =>
              WallDisplayFailure.stillPaired,
            400 => WallDisplayFailure.refused,
            _ => null,
          };
          if (failure != null) throw WallDisplayException(failure);
          rethrow;
        }
      });

  Future<WallDisplayList> list() => _run((api) async {
    final answer = await api.get('/displays');
    final rows = answer is Map ? answer['data'] : null;
    final areas = answer is Map ? answer['area_modules'] : null;
    return (
      displays: [
        if (rows is List)
          for (final row in rows) ?WallDisplay.of(row),
      ],
      areas: [
        if (areas is List)
          for (final area in areas)
            if (area is String) area,
      ],
    );
  });

  Future<void> create(String name) =>
      _run((api) => api.post('/displays', body: {'display_name': name.trim()}));

  Future<PairingCode> issueCode(WallDisplay display) => _run((api) async {
    final answer = await api.post(
      '/displays/${display.id}/pairing-code',
      body: const {},
    );
    final data = answer is Map ? answer['data'] : null;
    final code = data is Map ? data['code'] : null;
    if (code is! String || code.isEmpty) {
      throw const WallDisplayException(WallDisplayFailure.refused);
    }
    return PairingCode(code, _moment(data is Map ? data['expires_at'] : null));
  });

  Future<void> setScreensaver(WallDisplay display, {required bool on}) => _run(
    (api) =>
        api.patch('/displays/${display.id}', body: {'show_screensaver': on}),
  );

  Future<void> saveSettings(
    WallDisplay display,
    DisplaySettings settings,
  ) async {
    if (!settings.valid) {
      throw const WallDisplayException(WallDisplayFailure.refused);
    }
    await _run(
      (api) => api.patch(
        '/displays/${display.id}',
        body: {'device_settings': settings.json},
      ),
    );
  }

  Future<void> revoke(WallDisplay display, DisplayDevice device) => _run(
    (api) => api.post(
      '/displays/${display.id}/devices/${device.id}/revoke',
      body: const {},
    ),
  );

  Future<void> removeDevice(WallDisplay display, DisplayDevice device) => _run(
    (api) => api.post(
      '/displays/${display.id}/devices/${device.id}/remove',
      body: const {},
    ),
  );

  Future<void> delete(WallDisplay display) =>
      _run((api) => api.delete('/displays/${display.id}'));
}

final wallDisplaysProvider = Provider<WallDisplays>(WallDisplays.new);
