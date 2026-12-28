import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:yuvomi_mobile/core/documents/document_source.dart';
import 'package:yuvomi_mobile/core/documents/folder_upload.dart';
import 'package:yuvomi_mobile/core/images/jpeg_encoder.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/core/widgets/square_crop_page.dart';
import 'package:yuvomi_mobile/core/widgets/square_photo_flow.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// From "take a photo" or "choose a picture" to the photo the server gets.
void main() {
  late Directory cache;
  late _Source source;
  late _Encoder encoder;
  late _Pushes pushes;

  setUp(() {
    cache = Directory.systemTemp.createTempSync('photo-flow');
    source = _Source();
    encoder = _Encoder();
    pushes = _Pushes();
  });

  tearDown(() => cache.deleteSync(recursive: true));

  Future<BuildContext> show(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        navigatorObservers: [pushes],
        home: const Scaffold(body: Text('Formular')),
      ),
    );
    return tester.element(find.text('Formular'));
  }

  Future<String?> pick(BuildContext context, PhotoFrom from) =>
      pickSquarePhoto(context, source: source, encoder: encoder, from: from);

  /// Puts a file into the cache as the Android side does, and lets the
  /// source answer it.
  Future<File> dropped(
    WidgetTester tester,
    String name,
    Future<List<int>> Function() bytes,
  ) async {
    final file = File(p.join(cache.path, name));
    await tester.runAsync(() async => file.writeAsBytesSync(await bytes()));
    source.answer = SourcedDocuments(
      files: [SharedFile(path: file.path, name: name, size: file.lengthSync())],
    );
    return file;
  }

  /// A picture of 40 by 20 pixels as a PNG.
  Future<List<int>> picture() async {
    final image = await createTestImage(width: 40, height: 20);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  /// Starts the flow and waits until the page to crop the picture is
  /// there.
  Future<Future<String?>> untilCrop(
    WidgetTester tester,
    BuildContext context,
  ) async {
    late Future<String?> result;
    await tester.runAsync(() async {
      result = pick(context, PhotoFrom.gallery);
      await pushes.next.future;
    });
    await tester.pumpAndSettle();
    expect(find.byType(SquareCropPage), findsOneWidget);
    return result;
  }

  testWidgets('the camera app is asked for a photo, the chooser for one '
      'picture of the kinds the web app takes', (tester) async {
    final context = await show(tester);

    expect(await pick(context, PhotoFrom.camera), isNull);
    expect(await pick(context, PhotoFrom.gallery), isNull);
    await tester.pump();

    expect(source.asked, ['photo', 'pick image/png,image/jpeg,image/webp 1']);
    // Given up: nothing is said.
    expect(find.byType(SnackBar), findsNothing);
    expect(encoder.calls, isEmpty);
  });

  for (final (failure, text) in [
    (DocumentSourceFailure.noApp, 'Auf diesem Gerät gibt es dafür keine App.'),
    (DocumentSourceFailure.tooLarge, 'Die Datei ist zu groß für die App.'),
    (DocumentSourceFailure.unreadable, 'Die Datei ließ sich nicht lesen.'),
  ]) {
    testWidgets('where no file comes, the app says why: '
        '${failure.name}', (tester) async {
      final context = await show(tester);
      source.answer = SourcedDocuments(failure: failure);

      expect(await pick(context, PhotoFrom.camera), isNull);
      await tester.pump();

      expect(find.text(text), findsOneWidget);
    });
  }

  testWidgets('a file that is no picture is said to be none, and its copy '
      'is removed', (tester) async {
    final context = await show(tester);
    final file = await dropped(
      tester,
      'brief.png',
      () async => '%PDF-1.7 kein Bild'.codeUnits,
    );

    final photo = await tester.runAsync(() => pick(context, PhotoFrom.gallery));
    await tester.pump();

    expect(photo, isNull);
    expect(find.text('Das Bild ließ sich nicht lesen.'), findsOneWidget);
    expect(find.byType(SquareCropPage), findsNothing);
    expect(file.existsSync(), isFalse);
    expect(encoder.calls, isEmpty);
  });

  testWidgets('a file that is gone is said not to be readable', (tester) async {
    final context = await show(tester);
    source.answer = SourcedDocuments(
      files: [
        SharedFile(
          path: p.join(cache.path, 'weg.jpg'),
          name: 'weg.jpg',
          size: 9,
        ),
      ],
    );

    final photo = await tester.runAsync(() => pick(context, PhotoFrom.camera));
    await tester.pump();

    expect(photo, isNull);
    expect(find.text('Das Bild ließ sich nicht lesen.'), findsOneWidget);
  });

  testWidgets('a picture is cropped and comes back as a JPEG of 256 '
      'pixels, as the server takes it', (tester) async {
    final context = await show(tester);
    final file = await dropped(tester, 'lampe.png', picture);

    final result = await untilCrop(tester, context);
    await tester.tap(find.text('Zuschneiden'));
    await tester.pumpAndSettle();
    final photo = await tester.runAsync(() => result);

    expect(photo, 'data:image/jpeg;base64,/9j/4A==');
    expect(encoder.calls, [(256 * 256 * 4, 256, 256, 88)]);
    expect(find.byType(SquareCropPage), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(file.existsSync(), isFalse);
  });

  testWidgets('leaving the page to crop gives no photo and says '
      'nothing', (tester) async {
    final context = await show(tester);
    final file = await dropped(tester, 'lampe.png', picture);

    final result = await untilCrop(tester, context);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final photo = await tester.runAsync(() => result);
    await tester.pump();

    expect(photo, isNull);
    expect(encoder.calls, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Formular'), findsOneWidget);
    expect(file.existsSync(), isFalse);
  });

  testWidgets('where the JPEG cannot be written, the app says so', (
    tester,
  ) async {
    final context = await show(tester);
    await dropped(tester, 'lampe.png', picture);
    encoder.answer = null;

    final result = await untilCrop(tester, context);
    await tester.tap(find.text('Zuschneiden'));
    await tester.pumpAndSettle();
    final photo = await tester.runAsync(() => result);
    await tester.pump();

    expect(photo, isNull);
    expect(find.text('Das Bild ließ sich nicht lesen.'), findsOneWidget);
  });
}

class _Source implements DocumentSource {
  SourcedDocuments answer = const SourcedDocuments();
  final asked = <String>[];

  @override
  Future<SourcedDocuments> pick(
    List<String> types, {
    int max = documentPickMax,
  }) async {
    asked.add('pick ${types.join(',')} $max');
    return answer;
  }

  @override
  Future<SourcedDocuments> photo() async {
    asked.add('photo');
    return answer;
  }

  @override
  Future<SourcedTree?> tree() => throw UnimplementedError();

  @override
  Future<FetchedFile> fetch(TreeFile file) => throw UnimplementedError();
}

class _Encoder implements JpegEncoder {
  Uint8List? answer = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0]);

  /// How many bytes came, for which measures and at which quality.
  final calls = <(int, int, int, int)>[];

  @override
  Future<Uint8List?> encode(
    Uint8List rgba,
    int width,
    int height, {
    int quality = jpegPhotoQuality,
  }) async {
    calls.add((rgba.length, width, height, quality));
    return answer;
  }
}

/// Tells when a page is put on top of the first one.
class _Pushes extends NavigatorObserver {
  final next = Completer<void>();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null && !next.isCompleted) next.complete();
  }
}
