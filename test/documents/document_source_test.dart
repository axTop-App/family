import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/documents/document_source.dart';
import 'package:yuvomi_mobile/core/documents/folder_upload.dart';

/// Asking the Android side for a file or a photo, and reading what it put
/// down.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('yuvomi/files');
  late Directory cache;
  late DeviceDocumentSource source;
  final calls = <MethodCall>[];

  void answer(Future<Object?> Function(MethodCall call) handler) =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) {
            calls.add(call);
            return handler(call);
          });

  /// Puts a file down as the Android side does.
  Future<void> putDown(String id, {bool tooLarge = false}) async {
    final directory = Directory('${cache.path}/share')..createSync();
    final file = File('${directory.path}/$id.bin')..writeAsBytesSync([1, 2, 3]);
    File('${directory.path}/$id.json').writeAsStringSync(
      jsonEncode({
        'text': '',
        'subject': '',
        if (tooLarge)
          'too_large': true
        else
          'file': {
            'path': file.path,
            'name': 'police.pdf',
            'mime': 'application/pdf',
          },
      }),
    );
  }

  /// Puts down what choosing several files leaves.
  Future<void> putDownAll(
    String id,
    List<String> names, {
    int tooLarge = 0,
    int unreadable = 0,
    int leftOut = 0,
    List<String> missing = const [],
  }) async {
    final directory = Directory('${cache.path}/share')..createSync();
    final files = <Map<String, String>>[];
    for (final (index, name) in [...names, ...missing].indexed) {
      final file = File('${directory.path}/$id-$index.bin');
      if (!missing.contains(name)) file.writeAsBytesSync([1, 2, 3]);
      files.add({'path': file.path, 'name': name, 'mime': 'application/pdf'});
    }
    File('${directory.path}/$id.json').writeAsStringSync(
      jsonEncode({
        'text': '',
        'subject': '',
        'files': files,
        'too_large': tooLarge,
        'unreadable': unreadable,
        'left_out': leftOut,
      }),
    );
  }

  setUp(() async {
    calls.clear();
    cache = await Directory.systemTemp.createTemp('yuvomi-source');
    source = DeviceDocumentSource(cache: () async => cache);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await cache.delete(recursive: true);
  });

  test('a chosen file comes back with its name, kind and size', () async {
    await putDownAll('id-1', ['police.pdf']);
    answer((_) async => 'id-1');

    final got = await source.pick(['application/pdf', 'image/png']);

    expect(got.failure, isNull);
    expect(got.files.single.name, 'police.pdf');
    expect(got.files.single.mime, 'application/pdf');
    expect(got.files.single.size, 3);
    expect(got.skipped, 0);
    expect(got.leftOut, 0);
    expect(calls.single.method, 'pick');
    expect(calls.single.arguments, {
      'types': ['application/pdf', 'image/png'],
      'max': 25,
    });
  });

  test('how many files may be chosen goes to the Android side', () async {
    await putDownAll('id-9', ['kontakte.vcf']);
    answer((_) async => 'id-9');

    final got = await source.pick(const ['text/x-vcard'], max: 1);

    expect(got.files.single.name, 'kontakte.vcf');
    expect(calls.single.arguments, {
      'types': ['text/x-vcard'],
      'max': 1,
    });
  });

  test('several chosen files come back in their order', () async {
    await putDownAll('id-4', ['a.pdf', 'b.pdf', 'c.pdf']);
    answer((_) async => 'id-4');

    final got = await source.pick(const []);

    expect(got.files.map((file) => file.name), ['a.pdf', 'b.pdf', 'c.pdf']);
    expect(got.failure, isNull);
  });

  test('what was too large, not readable or one too many is counted', () async {
    await putDownAll(
      'id-5',
      ['a.pdf'],
      tooLarge: 1,
      unreadable: 1,
      leftOut: 5,
      missing: ['weg.pdf'],
    );
    answer((_) async => 'id-5');

    final got = await source.pick(const []);

    expect(got.files.single.name, 'a.pdf');
    expect(got.skipped, 3);
    expect(got.leftOut, 5);
    expect(got.failure, isNull);
  });

  test('several files of which none is of use are a failure', () async {
    await putDownAll('id-6', const [], tooLarge: 2);
    answer((_) async => 'id-6');
    expect(
      (await source.pick(const [])).failure,
      DocumentSourceFailure.tooLarge,
    );

    await putDownAll('id-7', const [], unreadable: 2);
    answer((_) async => 'id-7');
    expect(
      (await source.pick(const [])).failure,
      DocumentSourceFailure.unreadable,
    );
  });

  test('a photo is asked for by its own name', () async {
    await putDown('id-2');
    answer((_) async => 'id-2');

    final got = await source.photo();

    expect(got.files.single.name, 'police.pdf');
    expect(calls.single.method, 'photo');
  });

  test('giving up is neither a file nor a failure', () async {
    answer((_) async => null);

    final got = await source.pick(const []);

    expect(got.files, isEmpty);
    expect(got.failure, isNull);
  });

  test('no app that does it is said', () async {
    answer((_) async => throw PlatformException(code: 'no_app'));

    expect((await source.photo()).failure, DocumentSourceFailure.noApp);
  });

  test('a photo without the right to the camera says so', () async {
    answer((_) async => throw PlatformException(code: 'denied'));

    expect((await source.photo()).failure, DocumentSourceFailure.denied);
  });

  test('a file that could not be read is said', () async {
    answer((_) async => throw PlatformException(code: 'unreadable'));
    expect(
      (await source.pick(const [])).failure,
      DocumentSourceFailure.unreadable,
    );

    answer((_) async => 'nothing-there');
    expect(
      (await source.pick(const [])).failure,
      DocumentSourceFailure.unreadable,
    );
  });

  test('a file larger than the app takes is said', () async {
    await putDown('id-3', tooLarge: true);
    answer((_) async => 'id-3');

    expect(
      (await source.pick(const [])).failure,
      DocumentSourceFailure.tooLarge,
    );
  });

  group('a folder', () {
    test(
      'is listed with the files in it and under it, nothing copied',
      () async {
        answer(
          (call) async => jsonEncode({
            'name': 'Steuer',
            'files': [
              {
                'path': 'Steuer/bescheid.pdf',
                'uri': 'content://tree/1',
                'mime': 'application/pdf',
                'size': 1200,
              },
              {
                'path': 'Steuer/2026/beleg.jpg',
                'uri': 'content://tree/2',
                'mime': '',
              },
              {'path': 'Steuer/ohne', 'uri': ''},
              'kein Eintrag',
            ],
            'more': false,
          }),
        );

        final got = await source.tree();

        expect(calls.single.method, 'tree');
        expect(calls.single.arguments, {'max': treeFileMax});
        expect(got!.failure, isNull);
        expect(got.name, 'Steuer');
        expect(got.more, isFalse);
        expect(
          [for (final file in got.files) file.path],
          ['Steuer/bescheid.pdf', 'Steuer/2026/beleg.jpg'],
        );
        expect(got.files.first.size, 1200);
        expect(got.files.first.mime, 'application/pdf');
        expect(got.files.last.size, isNull);
        expect(got.files.last.mime, isNull);
      },
    );

    test('with more files than the app takes says so', () async {
      answer(
        (call) async => jsonEncode({
          'name': 'Viel',
          'files': [
            {'path': 'Viel/a.pdf', 'uri': 'content://tree/1'},
          ],
          'more': true,
        }),
      );

      expect((await source.tree())!.more, isTrue);
    });

    test('the person did not choose is nothing at all', () async {
      answer((call) async => null);

      expect(await source.tree(), isNull);
    });

    test('nothing on the device lets one be chosen, or it cannot be '
        'read', () async {
      answer((call) async => throw PlatformException(code: 'no_app'));
      expect((await source.tree())!.failure, DocumentSourceFailure.noApp);

      answer((call) async => throw PlatformException(code: 'unreadable'));
      expect((await source.tree())!.failure, DocumentSourceFailure.unreadable);

      answer((call) async => 'kein JSON');
      expect((await source.tree())!.failure, DocumentSourceFailure.unreadable);

      answer((call) async => jsonEncode({'name': 'Steuer'}));
      expect((await source.tree())!.failure, DocumentSourceFailure.unreadable);
    });

    test('one of its files is fetched into the cache when it is asked '
        'for', () async {
      final copy = File('${cache.path}/kopie.bin')
        ..writeAsBytesSync([1, 2, 3, 4]);
      answer((call) async => copy.path);
      const wanted = TreeFile(
        path: 'Steuer/2026/beleg.pdf',
        uri: 'content://tree/2',
        mime: 'application/pdf',
      );

      final got = await source.fetch(wanted);

      expect(calls.single.method, 'fetch');
      expect(calls.single.arguments, {'uri': 'content://tree/2'});
      expect(got.failure, isNull);
      expect(got.file!.path, copy.path);
      expect(got.file!.name, 'beleg.pdf');
      expect(got.file!.size, 4);
      expect(got.file!.mime, 'application/pdf');
    });

    test('a file too large for the app, or one that cannot be read, is '
        'not there', () async {
      const wanted = TreeFile(path: 'Steuer/a.pdf', uri: 'content://tree/1');

      answer((call) async => throw PlatformException(code: 'too_large'));
      expect(
        (await source.fetch(wanted)).failure,
        DocumentSourceFailure.tooLarge,
      );

      answer((call) async => throw PlatformException(code: 'unreadable'));
      expect(
        (await source.fetch(wanted)).failure,
        DocumentSourceFailure.unreadable,
      );

      answer((call) async => '${cache.path}/gibt-es-nicht.bin');
      final got = await source.fetch(wanted);
      expect(got.file, isNull);
      expect(got.failure, DocumentSourceFailure.unreadable);
    });
  });
}
