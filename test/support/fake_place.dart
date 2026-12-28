import 'package:yuvomi_mobile/core/account/device_place.dart';

/// A device that says where it is, or why not.
class FakePlace implements DevicePlace {
  FakePlace({this.granted = true, this.failure});

  /// Where the device is.
  DevicePosition position = (latitude: 50.9375, longitude: 6.9603);

  /// Whether the app holds the permission. Without it only a call that
  /// asks gets through: the person agrees.
  bool granted;

  /// Why the device does not say where it is.
  PlaceFailure? failure;

  /// Whether each call asked for the permission, one after the other.
  final asked = <bool>[];

  @override
  Future<DevicePosition> locate({required bool ask}) async {
    asked.add(ask);
    if (failure case final failure?) throw DevicePlaceException(failure);
    if (!granted && !ask) {
      throw const DevicePlaceException(PlaceFailure.denied);
    }
    granted = true;
    return position;
  }
}
