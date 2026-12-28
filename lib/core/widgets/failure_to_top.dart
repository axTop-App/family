import 'package:flutter/widgets.dart';

/// A form whose refusal stands at its top: when one comes up, the form
/// rolls there, so that it is read and does not stay out of sight above
/// a long form or under the keyboard.
///
/// [child] is the list of the form. It takes the scroll position from
/// here, so it must not bring a controller of its own.
class FailureToTop extends StatefulWidget {
  const FailureToTop({super.key, required this.failure, required this.child});

  /// What the form was refused with; `null` while there is nothing to say.
  final Object? failure;
  final Widget child;

  @override
  State<FailureToTop> createState() => _FailureToTopState();
}

class _FailureToTopState extends State<FailureToTop> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(FailureToTop old) {
    super.didUpdateWidget(old);
    final failure = widget.failure;
    if (failure == null || failure == old.failure) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _scroll.offset <= 0) return;
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      PrimaryScrollController(controller: _scroll, child: widget.child);
}
