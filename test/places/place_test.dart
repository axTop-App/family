import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/places/place.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('a place becomes one line', () {
    for (final (stored, shown) in [
      ('Schule, Raum 12', 'Schule, Raum 12'),
      ('Rathaus\n  Markt 1\n\n50667 Köln', 'Rathaus, Markt 1, 50667 Köln'),
      (
        r'Rathaus\nMarktplatz 1\, 12345 Ort',
        'Rathaus, Marktplatz 1, 12345 Ort',
      ),
      (r'Halle\; Tor 2;  Hof ,, links;', 'Halle, Tor 2, Hof, links'),
      (r'C:\\Keller', r'C:\Keller'),
      ('  ', ''),
      (null, ''),
    ]) {
      expect(placeText(stored), shown);
    }
  });

  test('Android looks it up in whatever app there is, Apple in its own', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(
      '${placeUri('Hof #2?, A & B')}',
      'geo:0,0?q=Hof%20%232%3F%2C%20A%20%26%20B',
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(
      '${placeUri('Hauptstr. 1')}',
      'https://maps.apple.com/?q=Hauptstr.%201',
    );
  });

  test('nothing and a link are no address', () {
    for (final text in [
      null,
      '',
      ' ; ',
      'https://zoom.us/j/1?pwd=secret',
      'Teams: https://teams.microsoft.com/l/x',
      'WWW.meet.example/abc',
      'zoommtg://zoom.us/join?confno=1',
      r'Raum 3\nwww.meet.example/x?t=1',
      'Raum 3,www.meet.example/x',
    ]) {
      expect(placeUri(text), isNull, reason: '$text');
    }
    expect(placeUri('Awww. Straße'), isNotNull);
  });

  test('copied as shown; a link keeps every sign', () {
    for (final (stored, copied) in [
      (
        'https://video.example/join?room=alpha;token=a,b',
        'https://video.example/join?room=alpha;token=a,b',
      ),
      (
        r'https://video.example/join?room=alpha\;token=a\,b',
        'https://video.example/join?room=alpha;token=a,b',
      ),
      (
        r'Raum 3\nhttps://video.example/j/1 ',
        'Raum 3\nhttps://video.example/j/1',
      ),
      (
        r'Rathaus\nMarktplatz 1\, 12345 Ort',
        'Rathaus, Marktplatz 1, 12345 Ort',
      ),
    ]) {
      expect(placeToCopy(stored), copied);
    }
  });

  test('says whether an app took it', () async {
    final uri = placeUri('Schule')!;
    final asked = <Uri>[];
    Future<bool> answer(Uri uri, bool taken) async {
      asked.add(uri);
      return taken;
    }

    expect(await openPlace(uri, open: (uri) => answer(uri, true)), isTrue);
    expect(asked, [uri]);
    expect(await openPlace(uri, open: (uri) => answer(uri, false)), isFalse);
    expect(
      await openPlace(
        uri,
        open: (_) async => throw StateError('no activity found'),
      ),
      isFalse,
    );
  });
}
