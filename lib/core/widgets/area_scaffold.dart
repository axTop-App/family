import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../areas/area_providers.dart';
import '../areas/area_store.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import '../sync/sync_controller.dart';
import 'common.dart';
import 'no_access.dart';
import 'sync_status.dart';

/// Opens a page of the web app in the browser of the phone; tests put in
/// their own.
final webOpenerProvider = Provider<Future<void> Function(Uri page)>(
  (ref) =>
      (page) => launchUrl(page, mode: LaunchMode.externalApplication),
);

/// An entry of the menu of an area's page.
typedef AreaMenuEntry = ({String label, VoidCallback onTap});

/// The page of an area: its title, the state of the sync, its menu, pulling
/// down to read again, and what to say while nothing was read yet or the
/// account may not open the area.
class AreaScaffold extends ConsumerWidget {
  const AreaScaffold({
    super.key,
    required this.module,
    required this.title,
    required this.builder,
    this.floatingActionButton,
    this.bottom,
    this.appBar,
    this.menu = const [],
    this.scrollDepth = 0,
    String? rows,
  }) : rows = rows ?? module;

  /// The module's name on the server, whose right decides.
  final String module;

  /// The name of the rows on the device; the module's, unless the page
  /// shows a part of a module that is kept by itself.
  final String rows;
  final String title;

  /// The content once the area was read; it has to scroll, so that pulling
  /// down works.
  final WidgetBuilder builder;
  final Widget? floatingActionButton;
  final PreferredSizeWidget? bottom;

  /// Stands in the place of the head with title and menu, while the page
  /// is in a state of its own.
  final PreferredSizeWidget? appBar;

  /// What the page offers in its menu; without entries there is no menu.
  final List<AreaMenuEntry> menu;

  /// How deep the list sits that pulls down to sync: 1 where the page
  /// shows its lists in tabs.
  final int scrollDepth;

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    final db = ref.read(databaseProvider);
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final key = AreaStore.readAtKey(rows);
    final before = await db.readMeta(key);
    await ref.read(syncProvider.notifier).syncNow();
    if (!context.mounted) return;
    if (ref.read(syncProvider).phase != SyncPhase.idle) return;
    if (await db.readMeta(key) != before) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.areaReadFailed)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    final canRead = session?.canRead(module) ?? false;

    // The right was taken away while the page was open: it closes, but
    // only while it is on top. A page or menu opened over it stays, as
    // popping would close that one instead; this page then says
    // "Kein Zugriff" once it shows again.
    ref.listen(authProvider, (previous, next) {
      final could = previous?.value?.canRead(module) ?? false;
      final can = next.value?.canRead(module) ?? false;
      final onTop = ModalRoute.of(context)?.isCurrent ?? false;
      if (could && !can && next.value != null && onTop && context.canPop()) {
        context.pop();
      }
    });

    if (session == null || !canRead) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: NoAccessState(module: module),
      );
    }

    final loaded = ref.watch(areaLoadedProvider(this.rows)).value;
    final rows = ref.watch(areaRowsProvider(this.rows)).value;
    final Widget body;
    if (loaded == null || rows == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (!loaded) {
      // Nothing was ever read: say so rather than show an empty list.
      body = ScrollableFill(
        child: ref.watch(syncProvider).phase == SyncPhase.syncing
            ? const Center(child: CircularProgressIndicator())
            : EmptyState(
                icon: Icons.cloud_off_outlined,
                title: l.rewardsNotLoadedTitle,
                description: l.areaNotLoadedBody,
              ),
      );
    } else {
      body = builder(context);
    }

    return Scaffold(
      appBar:
          appBar ??
          AppBar(
            title: Text(title),
            actions: [
              const SyncStatusButton(),
              if (menu.isNotEmpty)
                PopupMenuButton<int>(
                  tooltip: l.more,
                  onSelected: (choice) => menu[choice].onTap(),
                  itemBuilder: (context) => [
                    for (final (index, entry) in menu.indexed)
                      PopupMenuItem(value: index, child: Text(entry.label)),
                  ],
                ),
            ],
            bottom: bottom,
          ),
      floatingActionButton: floatingActionButton,
      body: RefreshIndicator(
        onRefresh: () => _refresh(context, ref),
        notificationPredicate: (notification) =>
            notification.depth == scrollDepth,
        child: body,
      ),
    );
  }
}

/// An empty area that still pulls down.
class AreaEmpty extends StatelessWidget {
  const AreaEmpty({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => ScrollableFill(
    child: EmptyState(icon: icon, title: title, description: description),
  );
}
