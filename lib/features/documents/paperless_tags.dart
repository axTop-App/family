import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/documents/paperless_admin.dart';
import '../../core/documents/paperless_folders.dart';
import '../../core/widgets/common.dart';
import '../admin/account_action.dart';
import 'paperless_folders_screen.dart';
import '../../core/widgets/search_field.dart';

/// The tags a document has in Paperless, read when the page opens. An
/// admin changes them from here, with the sign-in of the administration.
class PaperlessTagsTile extends ConsumerStatefulWidget {
  const PaperlessTagsTile({
    super.key,
    required this.target,
    required this.name,
    this.onChanged,
  });

  final PaperlessTagTarget target;

  /// The name of the document, for the title of the dialog.
  final String name;

  /// After a change: the document may have left its folder with it.
  final VoidCallback? onChanged;

  @override
  ConsumerState<PaperlessTagsTile> createState() => _PaperlessTagsTileState();
}

class _PaperlessTagsTileState extends ConsumerState<PaperlessTagsTile> {
  PaperlessDocumentTags? _tags;
  PaperlessFailureKind? _failure;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    final service = ref.read(paperlessFoldersServiceProvider);
    if (service == null) return;
    try {
      final tags = await service.tags(widget.target);
      if (mounted) {
        setState(() {
          _tags = tags;
          _failure = null;
        });
      }
    } on PaperlessFailure catch (failure) {
      if (mounted) setState(() => _failure = failure.kind);
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _change() async {
    if (_busy) return;
    final l = context.l10n;
    final admin = ref.read(paperlessAdminProvider);
    setState(() => _busy = true);
    try {
      // Asked again as the administration: only that answer says whether
      // this account may change them, and which.
      final now = await withAdministration(
        ref,
        l,
        () => admin.tags(widget.target),
      );
      if (!mounted) return;
      setState(() => _tags = now);
      if (!now.canEdit) {
        _say(l.paperlessTagsForbidden);
        return;
      }
      final catalogue = await withAdministration(
        ref,
        l,
        () => admin.catalogue(now),
      );
      if (!mounted) return;
      final wanted = await showDialog<List<int>>(
        context: context,
        builder: (context) => PaperlessTagsDialog(
          name: widget.name,
          assigned: now.tags,
          catalogue: catalogue,
        ),
      );
      if (wanted == null || !mounted) return;
      final before = [...now.ids]..sort();
      final after = [...wanted]..sort();
      if (before.join(',') == after.join(',')) return;
      final saved = await withAdministration(
        ref,
        l,
        () => admin.setTags(widget.target, tags: after, expected: before),
      );
      widget.onChanged?.call();
      if (!mounted) return;
      _say(l.paperlessTagsSaved);
      // From the answer, not read again: without the tag the document may
      // have left its folder, and the server no longer finds it there.
      setState(() => _tags = now.withIds(saved, catalogue));
    } on PaperlessFailure catch (failure) {
      if (!mounted) return;
      _say(paperlessFailureText(l, failure.kind));
      // Somebody changed them meanwhile: show what stands there now.
      if (failure.kind == PaperlessFailureKind.tagsChanged) await _read();
    } on AccountException catch (e) {
      if (!mounted) return;
      _say(
        adminErrorText(
          l,
          e,
          ref.read(adminUnlockProvider).stage,
          signedOut: l.paperlessNeedsAdmin,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final tags = _tags;
    final failure = _failure;
    final isAdmin =
        ref.watch(authProvider).value?.account.user.isAdmin ?? false;
    // A server without these routes (before v2.98.0), or a document that
    // is not in Paperless any more: nothing to say about tags.
    if (tags == null && failure == PaperlessFailureKind.gone) {
      return const SizedBox.shrink();
    }
    return ListTile(
      key: const ValueKey('paperless tags'),
      leading: const Icon(Icons.label_outline),
      title: Text(l.paperlessTags),
      subtitle: tags == null
          ? Text(
              failure == null
                  ? l.documentLoading
                  : failure == PaperlessFailureKind.offline
                  ? l.noteFailOffline
                  : l.paperlessTagsUnread,
            )
          : tags.tags.isEmpty
          ? Text(l.paperlessTagsEmpty)
          : Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final tag in tags.tags)
                    Chip(
                      label: Text(tag.name),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
      trailing: !isAdmin
          ? null
          : _busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : IconButton(
              key: const ValueKey('paperless tags change'),
              tooltip: l.paperlessTagsChange,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => unawaited(_change()),
            ),
    );
  }
}

/// Which of [catalogue] a document is to have. A tag it has that is not
/// in [catalogue] is not for this account to change: it stays as it is.
/// Pops with all the ids the document has afterwards.
class PaperlessTagsDialog extends StatefulWidget {
  const PaperlessTagsDialog({
    super.key,
    required this.name,
    required this.assigned,
    required this.catalogue,
  });

  final String name;
  final List<PaperlessTag> assigned;
  final List<PaperlessTag> catalogue;

  @override
  State<PaperlessTagsDialog> createState() => _PaperlessTagsDialogState();
}

class _PaperlessTagsDialogState extends State<PaperlessTagsDialog> {
  late final Set<int> _chosen = {for (final tag in widget.assigned) tag.id};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final open = {for (final tag in widget.catalogue) tag.id};
    final fixed = [
      for (final tag in widget.assigned)
        if (!open.contains(tag.id)) tag,
    ];
    final needle = _query.trim().toLowerCase();
    final shown = [
      for (final tag in widget.catalogue)
        if (needle.isEmpty || tag.name.toLowerCase().contains(needle)) tag,
    ];
    return AlertDialog(
      title: Text(l.paperlessTagsTitle(widget.name)),
      contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(l.paperlessTagsHint),
            ),
            if (widget.catalogue.length > 8)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: TextField(
                  key: const ValueKey('paperless tags search'),
                  onChanged: (text) => setState(() => _query = text),
                  decoration: searchDecoration(
                    context,
                    hint: l.paperlessTagsSearch,
                  ),
                ),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final tag in shown)
                    CheckboxListTile(
                      key: ValueKey('paperless tag ${tag.id}'),
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(tag.name),
                      value: _chosen.contains(tag.id),
                      onChanged: (on) => setState(
                        () => on ?? false
                            ? _chosen.add(tag.id)
                            : _chosen.remove(tag.id),
                      ),
                    ),
                  for (final tag in fixed)
                    CheckboxListTile(
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(tag.name),
                      subtitle: Text(l.paperlessTagsFixed),
                      value: true,
                      onChanged: null,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const ValueKey('paperless tags save'),
          onPressed: () => Navigator.of(context).pop(_chosen.toList()),
          child: Text(l.save),
        ),
      ],
    );
  }
}
