import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import 'common.dart';

/// A [PopScope] around a form. Beside the way back it also stops what leads
/// out of the form from outside: a tap on a reminder, a shortcut, something
/// shared into the app. Those ask [FormGuard.mayLeave] first.
class FormGuard extends StatefulWidget {
  const FormGuard({
    super.key,
    required this.canPop,
    required this.onPopInvokedWithResult,
    required this.child,
  });

  /// Whether the form can go without a question: nothing typed is unsaved
  /// and nothing is on its way.
  final bool canPop;
  final PopInvokedWithResultCallback<Object?> onPopInvokedWithResult;
  final Widget child;

  static final _open = <_FormGuardState>{};

  /// Whether a form that is open holds something unsaved.
  static bool get unsaved => _open.any((form) => form._holds);

  /// Asks, where a form that is open holds something unsaved, whether it may
  /// go; answers whether the way is free.
  static Future<bool> mayLeave(BuildContext? context) async {
    if (!unsaved) return true;
    if (context == null || !context.mounted) return false;
    final l = context.l10n;
    return confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
  }

  @override
  State<FormGuard> createState() => _FormGuardState();
}

class _FormGuardState extends State<FormGuard> {
  ModalRoute<Object?>? _route;

  /// A page that was left counts no more, though it still moves away.
  bool get _holds => !widget.canPop && (_route?.isActive ?? true);

  @override
  void initState() {
    super.initState();
    FormGuard._open.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    FormGuard._open.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: widget.canPop,
    onPopInvokedWithResult: widget.onPopInvokedWithResult,
    child: widget.child,
  );
}

/// Asks before a form is left whose fields are no longer what they were
/// when it opened. While [busy] the form stays: what the server answers
/// belongs to it.
class UnsavedGuard extends StatefulWidget {
  const UnsavedGuard({
    super.key,
    required this.held,
    this.fields = const [],
    this.busy = false,
    required this.child,
  });

  /// What the form holds now.
  final List<Object?> Function() held;

  /// What changes without the form being built anew: its text fields.
  final List<Listenable> fields;
  final bool busy;
  final Widget child;

  @override
  State<UnsavedGuard> createState() => _UnsavedGuardState();
}

class _UnsavedGuardState extends State<UnsavedGuard> {
  late final _first = widget.held();

  @override
  void initState() {
    super.initState();
    _first;
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (sure && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(widget.fields),
    builder: (context, child) => FormGuard(
      canPop: !widget.busy && listEquals(_first, widget.held()),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !widget.busy) unawaited(_leave());
      },
      child: child!,
    ),
    child: widget.child,
  );
}
