import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/displays/wall_displays.dart';
import 'package:yuvomi_mobile/features/admin/wall_displays_screen.dart';

/// What the app reads of a wall display and what it would send.
void main() {
  test('settings are checked as the server checks them', () {
    expect(const DisplaySettings().valid, isTrue);
    expect(const DisplaySettings(nightFrom: 6, nightUntil: 6).valid, isFalse);
    expect(const DisplaySettings(nightFrom: 24).valid, isFalse);
    expect(const DisplaySettings(idleSeconds: 30).valid, isFalse);
    expect(const DisplaySettings().json, {
      'night_from': 22,
      'night_until': 6,
      'idle_seconds': 300,
      'show_clock': true,
      'cover_photo': false,
    });
    // Never, and only at night, sent only where it is chosen.
    const never = DisplaySettings(idleSeconds: 0, nightOnly: true);
    expect(never.valid, isTrue);
    expect(never.json['idle_seconds'], 0);
    expect(never.json['night_only'], isTrue);
    expect(DisplaySettings.of(never.json), never);
    expect(DisplaySettings.of(const DisplaySettings().json)!.nightOnly, false);
    expect(DisplaySettings.of({...never.json, 'night_only': 'ja'}), isNull);
    expect(never, isNot(never.copyWith(nightOnly: false)));
    expect(DisplaySettings.of(null), isNull);
    expect(
      DisplaySettings.of({
        'night_from': 1,
        'night_until': 1,
        'idle_seconds': 300,
        'show_clock': true,
        'cover_photo': false,
      }),
      isNull,
    );
  });

  test('a display is paired while one device is not revoked', () {
    final display = WallDisplay.of({
      'id': 3,
      'display_name': 'Küche',
      'show_screensaver': true,
      'device_settings': null,
      'devices': [
        {'id': 1, 'label': ' ', 'last_seen_at': null, 'revoked_at': 'x'},
        {'id': 2, 'label': 'Flur', 'revoked_at': '2026-12-12T09:00:00Z'},
        'kaputt',
      ],
    })!;
    expect(display.settings, isNull);
    expect(display.devices.length, 2);
    expect(display.devices.first.label, '');
    expect(display.paired, isFalse);
    expect(
      WallDisplay.of({
        'id': 4,
        'devices': [
          {'id': 5, 'revoked_at': null},
        ],
      })!.paired,
      isTrue,
    );
  });

  test('a code is grouped five and five', () {
    expect(const PairingCode('GC3R4JCVE6', null).grouped, 'GC3R4 JCVE6');
    expect(const PairingCode('ABC', null).grouped, 'ABC');
  });

  test('the pair address keeps a sub path of the server', () {
    expect(
      pairAddress(Uri.parse('https://yuvomi.example.org')),
      'https://yuvomi.example.org/pair',
    );
    expect(
      pairAddress(Uri.parse('https://example.org/yuvomi/')),
      'https://example.org/yuvomi/pair',
    );
  });
}
