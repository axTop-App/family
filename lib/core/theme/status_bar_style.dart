import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Lets the page show through behind the clock, with icons that suit the
/// theme. An app bar does this for its own page; pages without one (the
/// sign-in, the lock, the wall) otherwise keep Android's grey strip.
class StatusBarStyle extends StatelessWidget {
  const StatusBarStyle({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final page = Theme.of(context).brightness;
    return AnnotatedRegion(
      value: SystemUiOverlayStyle(
        statusBarColor: const Color(0x00000000),
        statusBarBrightness: page,
        statusBarIconBrightness: switch (page) {
          Brightness.light => Brightness.dark,
          Brightness.dark => Brightness.light,
        },
      ),
      child: child,
    );
  }
}
