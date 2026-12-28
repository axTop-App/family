import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';

/// What another app shared: found by the link that started the app, read
/// from where the Android side put it down, and formed for the areas.
void main() {
  group('the link', () {
    test('names what was put down', () {
      expect(shareIdOf(Uri.parse('yuvomi://share/3f2a-77b1')), '3f2a-77b1');
    });

    test('nothing else does', () {
      for (final link in [
        'yuvomi://share',
        'yuvomi://share/a/b',
        'yuvomi://share/..%2Fsecret',
        'yuvomi://share/a.json',
        'yuvomi://open/shopping',
        'https://share/abc',
      ]) {
        expect(shareIdOf(Uri.parse(link)), isNull, reason: link);
      }
    });
  });

  group('reading', () {
    late Directory cache;

    setUp(() async {
      cache = await Directory.systemTemp.createTemp('yuvomi-share');
      await Directory('${cache.path}/share').create();
    });

    tearDown(() => cache.delete(recursive: true));

    Future<void> put(String id, Object json) =>
        File('${cache.path}/share/$id.json').writeAsString(jsonEncode(json));

    test('a file that did its part goes, one put down beside it '
        'stays', () async {
      SharedFile drop(String name) {
        final file = File('${cache.path}/share/$name')..writeAsStringSync('x');
        return SharedFile(path: file.path, name: name, size: 1);
      }

      final first = drop('a1.bin');
      final second = drop('b2-0.bin');
      await put('a1', {'text': ''});
      await put('b2', {'text': ''});

      await SharedContent.forget([first]);

      expect(
        {
          for (final e in Directory('${cache.path}/share').listSync())
            e.uri.pathSegments.last,
        },
        {'b2-0.bin', 'b2.json'},
      );
      await SharedContent.forget([second]);
      expect(Directory('${cache.path}/share').listSync(), isEmpty);
    });

    test('text with its subject', () async {
      await put('a1', {'text': '  Dinkelmehl \n', 'subject': 'Rezept'});

      final content = (await SharedContent.read(cache, 'a1'))!;

      expect(content.text, 'Dinkelmehl');
      expect(content.subject, 'Rezept');
      expect(content.isFile, isFalse);
    });

    test('a file with its name, kind and size', () async {
      final copy = File('${cache.path}/share/a2.bin');
      await copy.writeAsBytes([1, 2, 3]);
      await put('a2', {
        'text': '',
        'file': {
          'path': copy.path,
          'name': 'Rechnung-11.pdf',
          'mime': 'application/pdf',
        },
      });

      final content = (await SharedContent.read(cache, 'a2'))!;

      expect(content.isFile, isTrue);
      expect(content.file!.name, 'Rechnung-11.pdf');
      expect(content.file!.mime, 'application/pdf');
      expect(content.file!.size, 3);
    });

    test('a file that was too large to take', () async {
      await put('a3', {'text': '', 'too_large': true});

      final content = (await SharedContent.read(cache, 'a3'))!;

      expect(content.isFile, isTrue);
      expect(content.file, isNull);
    });

    test('nothing where nothing can be read', () async {
      await put('empty', {'text': '  '});
      await File('${cache.path}/share/broken.json').writeAsString('{');
      await put('gone', {
        'text': '',
        'file': {'path': '${cache.path}/share/none.bin', 'name': 'x.pdf'},
      });

      expect(await SharedContent.read(cache, 'empty'), isNull);
      expect(await SharedContent.read(cache, 'broken'), isNull);
      expect(await SharedContent.read(cache, 'gone'), isNull);
      expect(await SharedContent.read(cache, 'missing'), isNull);
      expect(await SharedContent.read(cache, '../share/empty'), isNull);
    });

    test('discarding removes everything that was shared', () async {
      await put('a1', {'text': 'x'});

      await SharedContent.discard(cache);
      await SharedContent.discard(cache);

      expect(Directory('${cache.path}/share').existsSync(), isFalse);
    });
  });

  group('an item for the shopping list', () {
    test('a name with a link', () {
      final item = shoppingItemOf('Dinkelmehl https://laden.example/mehl');

      expect(item.name, 'Dinkelmehl');
      expect(item.url, 'https://laden.example/mehl');
      expect(item.notes, isNull);
      expect(item.cut, isFalse);
    });

    test('a link alone is named by where it leads', () {
      final item = shoppingItemOf('https://laden.example/mehl?x=1');

      expect(item.name, 'laden.example');
      expect(item.url, 'https://laden.example/mehl?x=1');
      expect(item.notes, isNull);
    });

    test('the end of a sentence is not part of the link', () {
      expect(
        firstLink('Schau mal (https://laden.example/mehl).'),
        'https://laden.example/mehl',
      );
      expect(firstLink('ftp://x.example und nichts'), isNull);
    });

    test('several lines: the first names it, all of it is kept', () {
      final item = shoppingItemOf('Mehl\n2 kg, Type 630');

      expect(item.name, 'Mehl');
      expect(item.notes, 'Mehl\n2 kg, Type 630');
    });

    test('a long line is cut to what the server takes', () {
      final item = shoppingItemOf('a' * 250);

      expect(item.name, hasLength(shareNameMax));
      expect(item.notes, 'a' * 250);
      expect(item.cut, isFalse);
    });

    test('text beyond the notes is cut, and says so', () {
      final item = shoppingItemOf('Mehl\n${'b' * 6000}');

      expect(item.notes, hasLength(shareTextMax));
      expect(item.cut, isTrue);
    });
  });

  group('a task', () {
    test('one line is the title alone', () {
      final task = taskOf(' Steuer abgeben ');

      expect(task.title, 'Steuer abgeben');
      expect(task.description, isNull);
    });

    test('several lines: the first is the title, all of it the '
        'description', () {
      final task = taskOf(
        'Steuer abgeben\nbis Freitag\nhttps://elster.example',
      );

      expect(task.title, 'Steuer abgeben');
      expect(
        task.description,
        'Steuer abgeben\nbis Freitag\nhttps://elster.example',
      );
      expect(task.cut, isFalse);
    });

    test('title and description are cut to what the server takes', () {
      final task = taskOf('t' * 300);
      expect(task.title, hasLength(shareNameMax));
      expect(task.description, 't' * 300);

      final long = taskOf('Titel\n${'d' * 6000}');
      expect(long.description, hasLength(shareTextMax));
      expect(long.cut, isTrue);
    });
  });

  group('a note', () {
    test('the text is the content, the subject the title', () {
      final note = noteOf('Zeile 1\nZeile 2', subject: 'Betreff');

      expect(note.title, 'Betreff');
      expect(note.content, 'Zeile 1\nZeile 2');
      expect(note.cut, isFalse);
    });

    test('content and title are cut to what the server takes', () {
      final note = noteOf('n' * 6000, subject: 's' * 300);

      expect(note.content, hasLength(shareTextMax));
      expect(note.title, hasLength(shareNameMax));
      expect(note.cut, isTrue);
    });
  });

  test('a document starts with the name of its file without the ending', () {
    expect(documentNameOf('Rechnung-11.pdf'), 'Rechnung-11');
    expect(documentNameOf('ohne'), 'ohne');
    expect(documentNameOf('.versteckt'), '.versteckt');
    expect(documentNameOf(''), '');
  });
}
