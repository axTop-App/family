import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';

/// The privacy policy of the app, on the website of its provider. The store
/// entry names the same address.
final privacyPolicy = Uri.parse('https://family.axtop.app/datenschutz/');

/// Opens a page in the browser and says whether one took it; tests put in
/// their own.
final privacyOpenerProvider = Provider<Future<bool> Function(Uri page)>(
  (ref) => (page) async {
    try {
      return await launchUrl(page, mode: LaunchMode.externalApplication);
    } on PlatformException {
      return false;
    }
  },
);

/// Opens the privacy policy, or names its address where nothing can.
Future<void> openPrivacyPolicy(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = AppLocalizations.of(context);
  if (await ref.read(privacyOpenerProvider)(privacyPolicy)) return;
  messenger.showSnackBar(
    SnackBar(content: Text(l.privacyNoBrowser('$privacyPolicy'))),
  );
}
