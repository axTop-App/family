import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/theme/app_theme.dart';
import 'package:yuvomi_mobile/core/theme/status_bar_style.dart';

void main() {
  Future<void> show(
    WidgetTester tester,
    Brightness brightness,
    Widget page,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(brightness),
        builder: (context, child) => StatusBarStyle(child: child!),
        home: page,
      ),
    );
    await tester.pumpAndSettle();
  }

  // The style belongs to Android; elsewhere Flutter asks only the top edge.
  final android = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('a page without an app bar shows through behind the clock', (
    tester,
  ) async {
    await show(tester, Brightness.light, const Scaffold(body: Text('Hallo')));
    expect(SystemChrome.latestStyle?.statusBarColor, const Color(0x00000000));
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
  }, variant: android);

  testWidgets('in the dark theme the icons are light', (tester) async {
    await show(tester, Brightness.dark, const Scaffold(body: Text('Hallo')));
    expect(SystemChrome.latestStyle?.statusBarColor, const Color(0x00000000));
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.light);
  }, variant: android);

  testWidgets('an app bar keeps its own style', (tester) async {
    await show(
      tester,
      Brightness.light,
      Scaffold(
        appBar: AppBar(
          systemOverlayStyle: const SystemUiOverlayStyle(
            statusBarColor: Color(0xff123456),
          ),
        ),
      ),
    );
    expect(SystemChrome.latestStyle?.statusBarColor, const Color(0xff123456));
  }, variant: android);
}
