import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/server_since.dart';
import '../../core/categories/category_admin.dart';
import '../../core/icons/category_icon.dart';
import '../../core/icons/lucide.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// What the page says, so that it serves categories and stores alike.
class ManagerTexts {
  const ManagerTexts({
    required this.title,
    required this.hint,
    required this.newLabel,
    required this.deleteConfirm,
    required this.deleteDetail,
    required this.renameNamed,
    required this.deleteNamed,
    required this.added,
    required this.renamed,
    required this.deleted,
    required this.exists,
    required this.gone,
    required this.loadError,
    required this.notAllowed,
  });

  /// The texts for categories; the question before deleting and the text
  /// for an account that may only read are the area's own.
  factory ManagerTexts.categories(
    AppLocalizations l, {
    required String deleteDetail,
    required String notAllowed,
  }) => ManagerTexts(
    title: l.categoryManagerTitle,
    hint: l.categoryManagerHint,
    newLabel: l.categoryManagerNew,
    deleteConfirm: l.categoryManagerDeleteConfirm,
    deleteDetail: deleteDetail,
    renameNamed: l.categoryManagerRenameNamed,
    deleteNamed: l.categoryManagerDeleteNamed,
    added: l.categoryManagerAdded,
    renamed: l.categoryManagerRenamed,
    deleted: l.categoryManagerDeleted,
    exists: l.categoryManagerExists,
    gone: l.categoryManagerGone,
    loadError: l.categoryManagerLoadError,
    notAllowed: notAllowed,
  );

  final String title;
  final String hint;
  final String newLabel;
  final String Function(String name) deleteConfirm;
  final String deleteDetail;
  final String Function(String name) renameNamed;
  final String Function(String name) deleteNamed;
  final String added;
  final String renamed;
  final String deleted;
  final String exists;
  final String gone;
  final String loadError;
  final String notAllowed;
}

/// What to say when a category or store could not be changed.
String categoryErrorText(
  AppLocalizations l,
  CategoryException e,
  ManagerTexts texts,
) => switch (e.failure) {
  CategoryFailure.offline => l.adminErrorOffline,
  CategoryFailure.notAllowed => texts.notAllowed,
  CategoryFailure.exists => texts.exists,
  CategoryFailure.inUse => l.categoryManagerInUse(e.count),
  CategoryFailure.last => l.categoryManagerLast,
  CategoryFailure.gone => texts.gone,
  CategoryFailure.ended => l.taskCommentSignedOut,
  CategoryFailure.refused => e.detail ?? l.errorGeneric,
};

/// A category as the page shows it: its key for the server, its label,
/// and the name of its icon where the area has one.
class ManagedCategory {
  const ManagedCategory({required this.key, required this.label, this.icon});

  final String key;
  final String label;
  final String? icon;
}

/// The household's categories of one area, or its stores: add, rename,
/// order by dragging where the server keeps an order, delete. The area
/// brings its [admin], the [categories] the device holds, and its [texts].
class CategoryManagerScreen extends ConsumerStatefulWidget {
  const CategoryManagerScreen({
    super.key,
    required this.admin,
    required this.categories,
    required this.texts,
    this.reorderable = true,
    this.iconFallback,
  });

  final CategoryAdmin Function(WidgetRef ref) admin;

  /// The categories as the device holds them, watched with [ref].
  final List<ManagedCategory> Function(WidgetRef ref, AppLocalizations l)
  categories;

  final ManagerTexts Function(AppLocalizations l) texts;

  /// Whether the order can be changed; stores are kept by name.
  final bool reorderable;

  /// The icon of an entry without one. Only an area that names it shows
  /// icons; its admin is a [CategoryIconAdmin].
  final String? iconFallback;

  @override
  ConsumerState<CategoryManagerScreen> createState() =>
      _CategoryManagerScreenState();
}

class _CategoryManagerScreenState extends ConsumerState<CategoryManagerScreen> {
  final _name = TextEditingController();
  var _loaded = false;
  CategoryException? _error;
  var _busy = false;

  /// The icon for the category about to be added.
  String? _icon;

  /// The order while it is on its way to the server.
  List<ManagedCategory>? _moving;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      await widget.admin(ref).refresh();
      if (mounted) setState(() => _loaded = true);
    } on CategoryException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Runs [change] and says [done] afterwards, or why it did not happen.
  Future<bool> _run(
    Future<void> Function(CategoryAdmin admin) change,
    String? done,
  ) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await change(widget.admin(ref));
      if (done != null) {
        messenger.showSnackBar(SnackBar(content: Text(done)));
      }
      return true;
    } on CategoryException catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(categoryErrorText(l, e, widget.texts(l)))),
      );
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty || _busy) return;
    final icon = _icon;
    final added = await _run(
      (admin) => admin is CategoryIconAdmin && icon != null
          ? admin.addWithIcon(name, icon)
          : admin.add(name),
      widget.texts(context.l10n).added,
    );
    if (!added) return;
    _name.clear();
    if (mounted) setState(() => _icon = null);
  }

  Future<void> _chooseNewIcon(String fallback) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final icon = await pickCategoryIcon(
      context,
      name: _icon,
      fallback: fallback,
    );
    if (icon != null && mounted) setState(() => _icon = icon);
  }

  Future<void> _chooseIcon(ManagedCategory category, String fallback) async {
    final l = context.l10n;
    FocusManager.instance.primaryFocus?.unfocus();
    final icon = await pickCategoryIcon(
      context,
      name: category.icon,
      fallback: fallback,
    );
    if (icon == null || !mounted) return;
    await _run((admin) async {
      if (admin is CategoryIconAdmin) {
        await admin.chooseIcon(category.key, icon);
      }
    }, l.categoryIconSaved);
  }

  Future<void> _rename(ManagedCategory category) async {
    final label = category.label;
    final l = context.l10n;
    // Otherwise the field for a new one takes the focus back after the
    // dialog and opens the keyboard.
    FocusManager.instance.primaryFocus?.unfocus();
    final to = await showDialog<String>(
      context: context,
      builder: (context) => _RenameDialog(label: label),
    );
    final name = to?.trim() ?? '';
    // Empty or the same: nothing to send, as in the web app.
    if (name.isEmpty || name == label || !mounted) return;
    await _run(
      (admin) => admin.rename(category.key, name),
      widget.texts(l).renamed,
    );
  }

  Future<void> _delete(ManagedCategory category) async {
    final label = category.label;
    final l = context.l10n;
    FocusManager.instance.primaryFocus?.unfocus();
    final texts = widget.texts(l);
    final agreed = await confirmAction(
      context,
      title: texts.deleteConfirm(label),
      detail: texts.deleteDetail,
      confirm: l.delete,
      destructive: true,
    );
    if (!agreed || !mounted) return;
    await _run((admin) => admin.remove(category.key), texts.deleted);
  }

  Future<void> _move(List<ManagedCategory> shown, int from, int to) async {
    if (_busy) return;
    final order = [...shown];
    order.insert(to, order.removeAt(from));
    setState(() => _moving = order);
    await _run((admin) => admin.reorder([for (final c in order) c.key]), null);
    if (mounted) setState(() => _moving = null);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final texts = widget.texts(l);
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final stored = widget.categories(ref, l);
    final shown = _moving ?? stored;
    final fallback = widget.iconFallback;
    // Older servers take no icon of a category.
    final chooseIcon =
        fallback != null &&
        (ref.watch(serverSinceProvider((2, 104))).value ?? false);

    final Widget body;
    if (_error != null && !_loaded) {
      body = ScrollableFill(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EmptyState(
              icon: Icons.cloud_off_outlined,
              title: texts.loadError,
              description: categoryErrorText(l, _error!, texts),
            ),
            OutlinedButton(onPressed: _load, child: Text(l.retry)),
          ],
        ),
      );
    } else if (!_loaded) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final header = Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              texts.hint,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (chooseIcon)
                  IconButton(
                    key: const ValueKey('category new icon'),
                    tooltip: l.categoryIconNew,
                    icon: LucideIcon(iconOr(_icon, fallback)),
                    onPressed: _busy ? null : () => _chooseNewIcon(fallback),
                  ),
                Expanded(
                  child: TextField(
                    controller: _name,
                    maxLength: 100,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: texts.newLabel,
                      border: const OutlineInputBorder(),
                      counterText: '',
                    ),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy ? null : _add,
                  child: Text(l.categoryManagerAdd),
                ),
              ],
            ),
          ],
        ),
      );
      final tiles = [
        for (final (index, category) in shown.indexed)
          _categoryTile(category, index, muted, texts, chooseIcon),
      ];
      body = widget.reorderable
          ? ReorderableListView(
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.only(bottom: 32),
              header: header,
              // The new index already counts without the moved category.
              onReorderItem: (from, to) {
                if (from != to) unawaited(_move(shown, from, to));
              },
              children: tiles,
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [header, ...tiles],
            );
    }

    return Scaffold(
      appBar: AppBar(title: Text(texts.title)),
      body: body,
    );
  }

  Widget _categoryTile(
    ManagedCategory category,
    int index,
    Color muted,
    ManagerTexts texts,
    bool chooseIcon,
  ) {
    final l = context.l10n;
    final label = category.label;
    final fallback = widget.iconFallback;
    return ListTile(
      key: ValueKey(category.key),
      leading: widget.reorderable
          ? ReorderableDragStartListener(
              index: index,
              enabled: !_busy,
              child: Icon(
                Icons.drag_handle,
                color: muted,
                semanticLabel: l.memberOrderHandle(label),
              ),
            )
          : null,
      title: fallback == null
          ? Text(label)
          : Row(
              children: [
                if (chooseIcon)
                  IconButton(
                    key: ValueKey('category icon ${category.key}'),
                    tooltip: l.categoryIconNamed(label),
                    icon: LucideIcon(
                      iconOr(category.icon, fallback),
                      size: 20,
                      color: muted,
                    ),
                    onPressed: _busy
                        ? null
                        : () => _chooseIcon(category, fallback),
                  )
                else ...[
                  LucideIcon(
                    iconOr(category.icon, fallback),
                    size: 20,
                    color: muted,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(child: Text(label)),
              ],
            ),
      onTap: _busy ? null : () => _rename(category),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: texts.renameNamed(label),
            icon: const Icon(Icons.edit_outlined),
            onPressed: _busy ? null : () => _rename(category),
          ),
          IconButton(
            tooltip: texts.deleteNamed(label),
            icon: const Icon(Icons.delete_outline),
            onPressed: _busy ? null : () => _delete(category),
          ),
        ],
      ),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.label});

  final String label;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.label)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.label.length,
    );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.categoryManagerRenameNamed(widget.label)),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 100,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(labelText: l.categoryManagerRenamePrompt),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_name.text),
          child: Text(l.save),
        ),
      ],
    );
  }
}
