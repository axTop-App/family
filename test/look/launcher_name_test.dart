import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/widgets/common.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

/// Under its icon the app is called "Family", as axTop Quota is called
/// "Quota" there. Inside the app and in the store it keeps "axTop Family".
void main() {
  test('the name under the icon is the short one, in the manifest and for '
      'the open app', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final application = RegExp(
      r'<application\b[^>]*>',
      dotAll: true,
    ).firstMatch(manifest)!.group(0)!;

    expect(application, contains('android:label="Family"'));
    expect(launcherName, 'Family');
  });

  test('inside the app it is still axTop Family', () {
    expect(AppLocalizationsDe().appTitle, 'axTop Family');
  });
}
