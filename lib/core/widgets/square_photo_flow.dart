import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../features/documents/documents_providers.dart'
    show documentSourceFailureText;
import '../documents/document_source.dart';
import '../images/jpeg_encoder.dart';
import '../images/square_photo.dart';
import '../share/shared_content.dart';
import 'common.dart';
import 'square_crop_page.dart';

/// Where a square photo comes from.
enum PhotoFrom {
  /// The camera app takes one.
  camera,

  /// The person chooses a picture.
  gallery,
}

/// The kinds of picture the chooser offers: what the web app takes for a
/// thing and for an account.
const squarePhotoTypes = ['image/png', 'image/jpeg', 'image/webp'];

/// Gets a square photo, for a thing or an account: lets the person take
/// one or choose a picture, lets them choose its square part and answers
/// that part as the server takes it, a JPEG of [squarePhotoSide] pixels as
/// a data URL.
///
/// `null` where the person gave up, and where it failed: then a message at
/// the bottom says why.
Future<String?> pickSquarePhoto(
  BuildContext context, {
  required DocumentSource source,
  required JpegEncoder encoder,
  required PhotoFrom from,
}) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final got = from == PhotoFrom.camera
      ? await source.photo()
      : await source.pick(squarePhotoTypes, max: 1);
  if (got.failure case final failure?) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(documentSourceFailureText(l, failure))),
      );
    return null;
  }
  if (got.files.isEmpty || !context.mounted) return null;
  return squarePhotoOf(context, files: got.files, encoder: encoder);
}

/// The square part the person chooses of the first of [files], as
/// [pickSquarePhoto] answers it. Removes the files.
Future<String?> squarePhotoOf(
  BuildContext context, {
  required List<SharedFile> files,
  required JpegEncoder encoder,
}) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  void say(String text) => messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  final file = File(files.first.path);
  ui.Image? image;
  try {
    image = await decodeForCrop(await file.readAsBytes());
    if (image == null) {
      say(l.photoUnreadable);
      return null;
    }
    if (!navigator.mounted) return null;
    final picture = image;
    final part = await navigator.push<ui.Rect>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => SquareCropPage(image: picture),
      ),
    );
    if (part == null) return null;
    final pixels = await renderSquare(image, part);
    final jpeg = pixels == null
        ? null
        : await encoder.encode(pixels, squarePhotoSide, squarePhotoSide);
    if (jpeg == null) {
      say(l.photoUnreadable);
      return null;
    }
    return jpegDataUrl(jpeg);
  } on FileSystemException {
    say(l.photoUnreadable);
    return null;
  } finally {
    image?.dispose();
    // The copy in the cache has done its part.
    await SharedContent.forget(files);
  }
}
