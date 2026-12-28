import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../sync/sync_controller.dart';

/// Pulling the page of one entry down asks the server what changed, as on
/// the lists. [child] holds the list that is pulled.
class PullToSync extends ConsumerWidget {
  const PullToSync({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RefreshIndicator(
    onRefresh: () => ref.read(syncProvider.notifier).syncNow(),
    child: child,
  );
}
