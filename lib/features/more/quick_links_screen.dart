import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/today/quick_links.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../today/today_links.dart';

final quickLinkWriterProvider = Provider<QuickLinkWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return QuickLinkWriter(
    api: api,
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// What a person reads when a change to the links did not go through.
String quickLinkFailureText(AppLocalizations l, QuickLinkException e) =>
    switch (e.failure) {
      QuickLinkFailure.offline => l.noteFailOffline,
      QuickLinkFailure.temporary => l.noteFailTemporary,
      QuickLinkFailure.signedOut => l.noteFailSignedOut,
      QuickLinkFailure.refused => l.noteFailRefused,
      QuickLinkFailure.gone => l.quickLinkErrorLinkGone,
      QuickLinkFailure.limit => l.quickLinkErrorLimitReached(e.limit ?? 24),
      QuickLinkFailure.invalid => e.message ?? l.quickLinkSaveError,
    };

/// The household's links: the own ones to change, all of them to order.
/// With a connection only.
class QuickLinksScreen extends ConsumerStatefulWidget {
  const QuickLinksScreen({super.key});

  @override
  ConsumerState<QuickLinksScreen> createState() => _QuickLinksScreenState();
}

class _QuickLinksScreenState extends ConsumerState<QuickLinksScreen> {
  List<QuickLink>? _links;

  /// Why the links could not be read; the page says it in [build].
  QuickLinkFailure? _failed;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    var writer = ref.read(quickLinkWriterProvider);
    if (writer == null) {
      // The session may still be on its way from the device's store.
      await ref.read(authProvider.future).catchError((_) => null);
      if (!mounted) return;
      writer = ref.read(quickLinkWriterProvider);
    }
    setState(
      () => _failed = writer == null ? QuickLinkFailure.signedOut : null,
    );
    if (writer == null) return;
    try {
      final links = await writer.read();
      if (mounted) setState(() => _links = links);
    } on QuickLinkException catch (e) {
      if (mounted) setState(() => _failed = e.failure);
    }
  }

  Future<void> _open({QuickLink? link}) async {
    final changed = await context.push<bool>(
      link == null ? '/more/quick-links/new' : '/more/quick-links/edit',
      extra: link,
    );
    if (changed == true && mounted) await _load();
  }

  Future<void> _move(int from, int to) async {
    final before = _links;
    if (before == null) return;
    final moved = [...before];
    final link = moved.removeAt(from);
    moved.insert(to, link);
    setState(() => _links = moved);
    final writer = ref.read(quickLinkWriterProvider);
    try {
      final links = await writer!.order([for (final l in moved) l.id]);
      if (mounted && links.isNotEmpty) setState(() => _links = links);
    } on QuickLinkException {
      if (!mounted) return;
      setState(() => _links = before);
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(content: Text(context.l10n.quickLinkOrderError)),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final links = _links;
    return Scaffold(
      appBar: AppBar(title: Text(l.quickLinkManageTitle)),
      floatingActionButton: links == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _open(),
              icon: const Icon(Icons.add),
              label: Text(l.quickLinkAdd),
            ),
      body: switch ((links, _failed)) {
        (_, final QuickLinkFailure failed) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(switch (failed) {
                  QuickLinkFailure.offline => l.noteFailOffline,
                  QuickLinkFailure.signedOut => l.noteFailSignedOut,
                  _ => l.quickLinkLoadError,
                }, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.tonal(onPressed: _load, child: Text(l.retry)),
              ],
            ),
          ),
        ),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final List<QuickLink> links, _) when links.isEmpty => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              l.quickLinkEmptyManage,
              textAlign: TextAlign.center,
              style: muted,
            ),
          ),
        ),
        (final List<QuickLink> links, _) => ReorderableListView.builder(
          padding: const EdgeInsets.only(bottom: 96),
          buildDefaultDragHandles: false,
          itemCount: links.length,
          onReorderItem: _move,
          itemBuilder: (context, index) {
            final link = links[index];
            return ListTile(
              key: ValueKey('manage link ${link.id}'),
              leading: QuickLinkFace(link: link, size: 40),
              title: Row(
                children: [
                  Flexible(
                    child: Text(link.name, overflow: TextOverflow.ellipsis),
                  ),
                  if (link.private) ...[
                    const SizedBox(width: 6),
                    Tooltip(
                      message: l.quickLinkPrivateBadge,
                      child: const Icon(Icons.lock_outline, size: 16),
                    ),
                  ],
                ],
              ),
              subtitle: Text(
                link.canEdit
                    ? link.host
                    : '${link.host} · ${l.quickLinkNotYours}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: link.canEdit ? () => _open(link: link) : null,
              trailing: links.length > 1
                  ? ReorderableDragStartListener(
                      index: index,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.drag_handle),
                      ),
                    )
                  : null,
            );
          },
        ),
      },
    );
  }
}
