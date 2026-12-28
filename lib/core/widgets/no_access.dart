import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import 'common.dart';

/// What an area shows instead of its content when the account may not open
/// it: because the household has switched the area off, or because the
/// account has no right to it.
class NoAccessState extends ConsumerWidget {
  const NoAccessState({super.key, required this.module});

  /// The module's name as the server uses it, such as `tasks`.
  final String module;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final off = ref.watch(authProvider).value?.switchedOff(module) ?? false;
    return EmptyState(
      icon: off ? Icons.toggle_off_outlined : Icons.lock_outline,
      title: off ? l.moduleOffTitle : l.noAccessTitle,
      description: off ? l.moduleOffBody : l.noAccessBody,
    );
  }
}
