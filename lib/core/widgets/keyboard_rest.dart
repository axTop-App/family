import 'package:flutter/widgets.dart';

/// Lets the keyboard rest once a sheet, a dialog, a picker or a menu opens
/// over a page: the text field that had the focus gives it up for good,
/// so that closing what opened does not bring the keyboard back.
///
/// Without it the page remembers its text field while the sheet is open
/// and hands the focus back when it closes: the keyboard jumps up over
/// what was just chosen. One per navigator; an observer belongs to one.
class KeyboardRestObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! PopupRoute) return;
    final focused = FocusManager.instance.primaryFocus;
    // Only a text field calls the keyboard; a button keeps its focus, for
    // a keyboard or a switch somebody steers the app with.
    if (focused == null || !_ofTextField(focused)) return;
    focused.unfocus();
    // What opened takes the focus when it is built, a frame from now:
    // the page has forgotten its text field by then.
  }

  /// Whether [node] is the focus of a text field: its node hangs at a
  /// `Focus` inside the field's `EditableText`.
  static bool _ofTextField(FocusNode node) {
    final context = node.context;
    if (context == null) return false;
    return context.widget is EditableText ||
        context.findAncestorWidgetOfExactType<EditableText>() != null;
  }
}
