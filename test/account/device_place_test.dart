import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/account/device_place.dart';

/// Where the device is, as the Android side says it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('yuvomi/place');
  const place = SystemDevicePlace();
  final calls = <MethodCall>[];

  void answer(Object? Function() device) {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return device();
        });
  }

  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );

  Future<PlaceFailure?> failure({bool ask = true}) async {
    try {
      await place.locate(ask: ask);
      return null;
    } on DevicePlaceException catch (e) {
      return e.failure;
    }
  }

  test('the place is rounded to four decimals, as the web app keeps it, '
      'and the question for the permission is passed on', () async {
    answer(() => {'lat': 50.93751, 'lon': 6.96032});

    expect(await place.locate(ask: true), (
      latitude: 50.9375,
      longitude: 6.9603,
    ));
    expect(calls.single.method, 'locate');
    expect(calls.single.arguments, {'ask': true});

    await place.locate(ask: false);
    expect(calls.last.arguments, {'ask': false});
  });

  test('says why the device did not answer', () async {
    answer(() => throw PlatformException(code: 'denied'));
    expect(await failure(), PlaceFailure.denied);

    answer(() => throw PlatformException(code: 'off'));
    expect(await failure(), PlaceFailure.off);

    answer(() => throw PlatformException(code: 'failed'));
    expect(await failure(), PlaceFailure.failed);

    // What the app does not know is no place either.
    answer(() => throw PlatformException(code: 'other'));
    expect(await failure(), PlaceFailure.failed);
  });

  test('a device without the channel finds no place', () async {
    expect(await failure(), PlaceFailure.failed);
  });

  test('what is no place on earth is none', () async {
    answer(() => null);
    expect(await failure(), PlaceFailure.failed);

    answer(() => {'lat': 95.0, 'lon': 6.96});
    expect(await failure(), PlaceFailure.failed);

    answer(() => {'lat': 50.9, 'lon': 181.0});
    expect(await failure(), PlaceFailure.failed);

    answer(() => {'lat': double.nan, 'lon': 6.96});
    expect(await failure(), PlaceFailure.failed);

    answer(() => {'lat': '50.9', 'lon': 6.96});
    expect(await failure(), PlaceFailure.failed);

    expect(positionOf(-90, 180), (latitude: -90.0, longitude: 180.0));
    expect(positionOf(-33.86882, 151.20929), (
      latitude: -33.8688,
      longitude: 151.2093,
    ));
  });
}
