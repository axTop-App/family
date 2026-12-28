import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/sync/workmanager_jobs.dart';
import 'package:yuvomi_mobile/core/widgets/common.dart';

/// What the app and its iOS project have to agree on. A name that differs
/// is no error for the compiler: the system then only does nothing.
void main() {
  final plist = File('ios/Runner/Info.plist').readAsStringSync();
  final delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();

  String after(String key) =>
      RegExp('<key>$key</key>\\s*<string>([^<]*)</string>')
          .firstMatch(plist)!
          .group(1)!;

  test('the name under the icon is the one of Android', () {
    expect(after('CFBundleDisplayName'), launcherName);
  });

  test('the system knows the sync in the background by its name', () {
    expect(plist, contains('<string>$iosRefreshName</string>'));
    expect(delegate, contains('withIdentifier: "$iosRefreshName"'));
  });

  test('links of the app open it', () {
    expect(
      plist,
      matches(RegExp(r'CFBundleURLSchemes</key>\s*<array>\s*<string>yuvomi<')),
    );
  });

  test('every permission says in both languages what it is for', () {
    final asked = RegExp(r'<key>(NS\w+UsageDescription)</key>')
        .allMatches(plist)
        .map((match) => match.group(1)!)
        .toSet();
    expect(asked, {
      'NSCameraUsageDescription',
      'NSFaceIDUsageDescription',
      'NSLocalNetworkUsageDescription',
      'NSLocationWhenInUseUsageDescription',
    });
    for (final language in ['de', 'en']) {
      final texts = File('ios/Runner/$language.lproj/InfoPlist.strings')
          .readAsStringSync();
      for (final key in asked) {
        expect(texts, matches(RegExp('"$key" = ".+";')), reason: language);
      }
    }
  });

  test('only Android starts the app for a sync when one is wanted', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(WorkmanagerJobs().prompt, isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(WorkmanagerJobs().prompt, isFalse);
  });
}
