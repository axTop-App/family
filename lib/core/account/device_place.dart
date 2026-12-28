import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where the device is, in degrees with four decimals: what the web app
/// keeps of a place for the weather.
typedef DevicePosition = ({double latitude, double longitude});

/// Why the device did not say where it is.
enum PlaceFailure {
  /// The app may not read the place of the device.
  denied,

  /// The location of the device is switched off.
  off,

  /// Nothing on the device finds places, or none did in time.
  failed,
}

class DevicePlaceException implements Exception {
  const DevicePlaceException(this.failure);

  final PlaceFailure failure;

  @override
  String toString() => 'DevicePlaceException(${failure.name})';
}

/// Asks the device where it is.
abstract interface class DevicePlace {
  /// The place of the device. With [ask] the person is asked for the
  /// permission where the app does not hold it; without, that fails with
  /// [PlaceFailure.denied].
  Future<DevicePosition> locate({required bool ask});
}

/// The approximate place, from the location service of the system (see
/// `PlaceFinder.kt` and `PlaceFinder.swift`).
class SystemDevicePlace implements DevicePlace {
  const SystemDevicePlace({this.channel = const MethodChannel('yuvomi/place')});

  final MethodChannel channel;

  @override
  Future<DevicePosition> locate({required bool ask}) async {
    final Map<Object?, Object?>? answer;
    try {
      answer = await channel.invokeMapMethod<Object?, Object?>('locate', {
        'ask': ask,
      });
    } on PlatformException catch (error) {
      throw DevicePlaceException(switch (error.code) {
        'denied' => PlaceFailure.denied,
        'off' => PlaceFailure.off,
        _ => PlaceFailure.failed,
      });
    } on MissingPluginException {
      throw const DevicePlaceException(PlaceFailure.failed);
    }
    final position = positionOf(answer?['lat'], answer?['lon']);
    if (position == null) {
      throw const DevicePlaceException(PlaceFailure.failed);
    }
    return position;
  }
}

/// [latitude] and [longitude] as a place on earth, rounded as the web app
/// rounds them (about eleven metres); `null` where they are none.
DevicePosition? positionOf(Object? latitude, Object? longitude) {
  if (latitude is! num || longitude is! num) return null;
  if (!latitude.isFinite || !longitude.isFinite) return null;
  if (latitude.abs() > 90 || longitude.abs() > 180) return null;
  return (
    latitude: double.parse(latitude.toStringAsFixed(4)),
    longitude: double.parse(longitude.toStringAsFixed(4)),
  );
}

/// How the app learns where the device is; a test puts its own in.
final devicePlaceProvider = Provider<DevicePlace>(
  (ref) => const SystemDevicePlace(),
);
