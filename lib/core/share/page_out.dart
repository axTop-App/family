import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What became of handing something out of the app.
enum OutOutcome {
  /// The system has it now: its share menu or its print dialog is open.
  done,

  /// Nothing on the device does this.
  noApp,

  /// It could not be handed over.
  failed,
}

/// Gives what a page shows out of the app: as text to another app, or as
/// a sheet to the print dialog of the system.
abstract interface class PageOut {
  /// Hands [text] to the share menu of the system. [subject] is for apps
  /// that have a subject line.
  Future<OutOutcome> shareText(String text, {String subject = ''});

  /// Opens the print dialog of the system with the page [html]. [name]
  /// names the print job, and the PDF where the person saves one.
  Future<OutOutcome> printHtml(String html, {required String name});
}

/// Hands both to the Android side, which starts the share menu and lays
/// the page out for the print dialog.
class DevicePageOut implements PageOut {
  const DevicePageOut({this.channel = const MethodChannel('yuvomi/files')});

  final MethodChannel channel;

  @override
  Future<OutOutcome> shareText(String text, {String subject = ''}) =>
      _hand('text', {'text': text, 'subject': subject});

  @override
  Future<OutOutcome> printHtml(String html, {required String name}) =>
      _hand('print', {'html': html, 'name': name});

  Future<OutOutcome> _hand(String method, Map<String, Object?> what) async {
    try {
      await channel.invokeMethod<bool>(method, what);
      return OutOutcome.done;
    } on PlatformException catch (error) {
      return error.code == 'no_app' ? OutOutcome.noApp : OutOutcome.failed;
    } on MissingPluginException {
      return OutOutcome.noApp;
    }
  }
}

/// How the app hands things out; a test puts its own in.
final pageOutProvider = Provider<PageOut>((ref) => const DevicePageOut());
