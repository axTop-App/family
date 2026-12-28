import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/contacts/contact_card_out.dart';
import 'package:yuvomi_mobile/core/contacts/contacts.dart';
import 'package:yuvomi_mobile/core/contacts/vcard.dart';

/// Writing the vCard of a contact into the cache and handing it to the
/// share menu or to the app that opens it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('yuvomi/files');
  late Directory cache;
  late DeviceContactCardOut out;
  final calls = <MethodCall>[];
  final opened = <(String, String)>[];
  var opens = CardOutcome.done;

  void answer(Future<Object?> Function(MethodCall call) handler) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) {
            calls.add(call);
            return handler(call);
          });

  final petra = Contact.fromRow({
    'id': 5,
    'name': 'Petra Özdemir',
    'first_name': 'Petra',
    'last_name': 'Özdemir',
    'phone': '+49 221 1234567',
  })!;
  final school = Contact.fromRow({'id': 6, 'name': 'Grundschule'})!;

  setUp(() {
    calls.clear();
    opened.clear();
    opens = CardOutcome.done;
    cache = Directory.systemTemp.createTempSync('yuvomi-card');
    out = DeviceContactCardOut(
      cache: () async => cache,
      open: (path, mime) async {
        opened.add((path, mime));
        return opens;
      },
    );
    answer((call) async => true);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    cache.deleteSync(recursive: true);
  });

  List<String> lying() => [
    for (final file in Directory('${cache.path}/vcard').listSync())
      file.uri.pathSegments.last,
  ];

  test('sharing writes the card under the name of the contact and hands '
      'it to the share menu', () async {
    expect(await out.share(petra), CardOutcome.done);

    final call = calls.single;
    expect(call.method, 'send');
    final path = (call.arguments as Map)['path'] as String;
    expect(path, '${cache.path}/vcard/Petra Özdemir.vcf');
    expect((call.arguments as Map)['mime'], 'text/x-vcard');
    expect(File(path).readAsStringSync(), writeVCard(petra));
    expect(File(path).readAsStringSync(), contains('TEL:+49 221 1234567'));
    expect(opened, isEmpty);
  });

  test('one card lies there at a time', () async {
    await out.share(petra);
    await out.share(school);
    expect(lying(), ['Grundschule.vcf']);
  });

  test('no app, and what else goes wrong', () async {
    answer((call) async => throw PlatformException(code: 'no_app'));
    expect(await out.share(petra), CardOutcome.noApp);

    answer((call) async => throw PlatformException(code: 'unreadable'));
    expect(await out.share(petra), CardOutcome.failed);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    expect(await out.share(petra), CardOutcome.noApp);
  });

  test('a cache that cannot be written to', () async {
    final broken = DeviceContactCardOut(
      cache: () async {
        final file = File('${cache.path}/no-folder')..writeAsStringSync('x');
        return Directory(file.path);
      },
      open: (path, mime) async => CardOutcome.done,
    );
    expect(await broken.share(petra), CardOutcome.failed);
    expect(await broken.toPhone(petra), CardOutcome.failed);
    expect(calls, isEmpty);
  });

  test('to the contacts of the phone: the same card, opened as a '
      'vCard', () async {
    expect(await out.toPhone(petra), CardOutcome.done);
    expect(opened.single, ('${cache.path}/vcard/Petra Özdemir.vcf', vcardMime));
    expect(File(opened.single.$1).readAsStringSync(), writeVCard(petra));
    expect(calls, isEmpty);

    opens = CardOutcome.noApp;
    expect(await out.toPhone(petra), CardOutcome.noApp);
  });
}
