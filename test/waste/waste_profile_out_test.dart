import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/waste/waste_profile_out.dart';

/// Writing a mapping profile into the cache and handing it to the share
/// menu.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('yuvomi/files');
  late Directory cache;
  late DeviceWasteProfileOut out;
  final calls = <MethodCall>[];

  void answer(Future<Object?> Function(MethodCall call) handler) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) {
            calls.add(call);
            return handler(call);
          });

  setUp(() {
    calls.clear();
    cache = Directory.systemTemp.createTempSync('yuvomi-profile');
    out = DeviceWasteProfileOut(cache: () async => cache);
    answer((call) async => true);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    if (cache.existsSync()) cache.deleteSync(recursive: true);
  });

  List<String> lying() => [
    for (final file in Directory('${cache.path}/export').listSync())
      file.uri.pathSegments.last,
  ];

  test('writes the file under its name and hands it to the share menu as '
      'JSON', () async {
    expect(
      await out.share('waste-mapping-profile-abfuhr-2027.json', '{"a": 1}'),
      ProfileOutcome.done,
    );

    final call = calls.single;
    expect(call.method, 'send');
    final path = (call.arguments as Map)['path'] as String;
    expect(path, '${cache.path}/export/waste-mapping-profile-abfuhr-2027.json');
    expect((call.arguments as Map)['mime'], 'application/json');
    expect(File(path).readAsStringSync(), '{"a": 1}');
  });

  test('keeps one file at a time', () async {
    await out.share('erstes.json', '{}');
    await out.share('zweites.json', '{}');

    expect(lying(), ['zweites.json']);
  });

  test('says when no app takes the file', () async {
    answer((call) async => throw PlatformException(code: 'no_app'));
    expect(await out.share('profil.json', '{}'), ProfileOutcome.noApp);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    expect(await out.share('profil.json', '{}'), ProfileOutcome.noApp);
  });

  test('says when handing over failed', () async {
    answer((call) async => throw PlatformException(code: 'unreadable'));
    expect(await out.share('profil.json', '{}'), ProfileOutcome.failed);
  });

  test('says when the file could not be written', () async {
    // A file where the folder of the cache should be.
    final blocked = File('${cache.path}/blocked')..writeAsStringSync('x');
    out = DeviceWasteProfileOut(cache: () async => Directory(blocked.path));

    expect(await out.share('profil.json', '{}'), ProfileOutcome.failed);
    expect(calls, isEmpty);
  });
}
