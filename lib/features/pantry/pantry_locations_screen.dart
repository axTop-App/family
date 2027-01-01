import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/server_since.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/icons/category_icon.dart';
import '../../core/icons/lucide.dart';
import '../../core/pantry/pantry.dart';
import '../../core/pantry/pantry_writer.dart';
import '../../core/widgets/common.dart';
import 'pantry_providers.dart';

/// The places of the pantry: add, rename, sort and delete them.
class PantryLocationsScreen extends ConsumerStatefulWidget {
  const PantryLocationsScreen({super.key});

  @override
  ConsumerState<PantryLocationsScreen> createState() =>
      _PantryLocationsScreenState();
}

class _PantryLocationsScreenState extends ConsumerState<PantryLocationsScreen> {
  final _name = TextEditingController();

  /// The order while the server has not answered yet.
  List<PantryLocation>? _moved;
  var _busy = false;

  /// The icon for the place about to be added.
  String? _icon;
  PantryFailure? _failure;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<PantryFailure?> _run(
    Future<PantryFailure?> Function(PantryWriter writer) send,
  ) async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    await ref.read(authProvider.future);
    final writer = ref.read(pantryWriterProvider);
    final failure = writer == null ? PantryFailure.offline : await send(writer);
    if (mounted) {
      setState(() {
        _busy = false;
        _failure = failure;
      });
    }
    return failure;
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final failure = await _run((w) => w.addLocation(name, icon: _icon));
    if (failure != null) return;
    _name.clear();
    if (mounted) setState(() => _icon = null);
  }

  Future<void> _chooseNewIcon() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final icon = await pickCategoryIcon(
      context,
      name: _icon,
      fallback: packageIcon,
    );
    if (icon != null && mounted) setState(() => _icon = icon);
  }

  Future<void> _chooseIcon(PantryLocation location) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    FocusManager.instance.primaryFocus?.unfocus();
    final icon = await pickCategoryIcon(
      context,
      name: location.icon,
      fallback: packageIcon,
    );
    if (icon == null || !mounted) return;
    final failure = await _run((w) => w.chooseLocationIcon(location, icon));
    if (failure == null) {
      messenger.showSnackBar(SnackBar(content: Text(l.categoryIconSaved)));
    }
  }

  Future<void> _rename(PantryLocation location) async {
    final l = context.l10n;
    final name = await showDialog<String>(
      context: context,
      builder: (context) =>
          _RenameDialog(name: pantryLocationName(l, location.name)),
    );
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty || trimmed == location.name) return;
    await _run((w) => w.renameLocation(location, trimmed));
  }

  Future<void> _delete(PantryLocation location) async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.pantryLocationDeleteTitle(pantryLocationName(l, location.name)),
      detail: l.pantryLocationDeleteDetail,
      confirm: l.delete,
      destructive: true,
    );
    if (!sure) return;
    await _run((w) => w.deleteLocation(location.id));
  }

  Future<void> _reorder(List<PantryLocation> shown, int from, int to) async {
    final moved = [...shown];
    final location = moved.removeAt(from);
    moved.insert(to, location);
    setState(() => _moved = moved);
    await _run((w) => w.reorderLocations([for (final p in moved) p.id]));
    if (mounted) setState(() => _moved = null);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final locations = _moved ?? ref.watch(pantryStockProvider).locations;
    final failure = _failure;
    // Older servers take the icon of a place only with its name.
    final chooseIcon = ref.watch(serverSinceProvider((2, 104))).value ?? false;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.pantryManageLocations),
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              l.pantryManageLocationsHint,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (failure != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                pantryFailureText(l, failure),
                key: const ValueKey('pantry locations failure'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                if (chooseIcon)
                  IconButton(
                    key: const ValueKey('pantry location new icon'),
                    tooltip: l.categoryIconNew,
                    onPressed: _busy ? null : _chooseNewIcon,
                    icon: LucideIcon(iconOr(_icon, packageIcon)),
                  ),
                Expanded(
                  child: TextField(
                    key: const ValueKey('pantry location new'),
                    controller: _name,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(hintText: l.pantryAddLocation),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                IconButton(
                  key: const ValueKey('pantry location add'),
                  tooltip: l.add,
                  onPressed: _busy ? null : _add,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorderItem: (from, to) => _reorder(locations, from, to),
            children: [
              for (final (index, location) in locations.indexed)
                ListTile(
                  key: ValueKey('pantry location ${location.id}'),
                  leading: chooseIcon
                      ? IconButton(
                          key: ValueKey('pantry location icon ${location.id}'),
                          tooltip: l.categoryIconNamed(
                            pantryLocationName(l, location.name),
                          ),
                          onPressed: _busy ? null : () => _chooseIcon(location),
                          icon: LucideIcon(iconOr(location.icon, packageIcon)),
                        )
                      : LucideIcon(iconOr(location.icon, packageIcon)),
                  title: Text(pantryLocationName(l, location.name)),
                  onTap: _busy ? null : () => _rename(location),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: ValueKey('pantry location delete ${location.id}'),
                        tooltip: l.delete,
                        onPressed: _busy ? null : () => _delete(location),
                        icon: const Icon(Icons.delete_outline),
                      ),
                      ReorderableDragStartListener(
                        index: index,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.drag_handle),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Asks for the new name of a place.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.name});

  final String name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.rename),
      content: TextField(
        key: const ValueKey('pantry location name'),
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(labelText: l.pantryLocationName),
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        TextButton(
          key: const ValueKey('pantry location rename save'),
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(l.save),
        ),
      ],
    );
  }
}
