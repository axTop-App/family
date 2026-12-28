import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/share/page_out.dart';

/// Handing a text to the share menu and a page to the print dialog: what
/// goes to the Android side, and what its answers become.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('yuvomi/files');
  const out = DevicePageOut();
  final calls = <MethodCall>[];

  void answer(Future<Object?> Function(MethodCall call)? handler) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            handler == null
                ? null
                : (call) {
                    calls.add(call);
                    return handler(call);
                  },
          );

  setUp(() {
    calls.clear();
    answer((call) async => true);
  });

  tearDown(() => answer(null));

  test('a text goes with its subject', () async {
    expect(
      await out.shareText('Schichtanzahl: 9', subject: 'Auswertung'),
      OutOutcome.done,
    );

    expect(calls.single.method, 'text');
    expect(calls.single.arguments, {
      'text': 'Schichtanzahl: 9',
      'subject': 'Auswertung',
    });
  });

  test('a page goes with the name of its print job', () async {
    expect(
      await out.printHtml('<!DOCTYPE html><html></html>', name: 'Auswertung'),
      OutOutcome.done,
    );

    expect(calls.single.method, 'print');
    expect(calls.single.arguments, {
      'html': '<!DOCTYPE html><html></html>',
      'name': 'Auswertung',
    });
  });

  test('nothing on the device does it', () async {
    answer((call) async => throw PlatformException(code: 'no_app'));

    expect(await out.shareText('x'), OutOutcome.noApp);
    expect(await out.printHtml('x', name: 'y'), OutOutcome.noApp);
  });

  test('any other refusal is a failure', () async {
    answer((call) async => throw PlatformException(code: 'unreadable'));

    expect(await out.shareText('x'), OutOutcome.failed);
    expect(await out.printHtml('x', name: 'y'), OutOutcome.failed);
  });

  test('a device without the Android side does neither', () async {
    answer(null);

    expect(await out.shareText('x'), OutOutcome.noApp);
    expect(await out.printHtml('x', name: 'y'), OutOutcome.noApp);
  });
}
