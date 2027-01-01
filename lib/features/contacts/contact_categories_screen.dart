import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/contacts/contact_draft.dart';
import '../../core/contacts/contact_failure.dart';
import '../../core/contacts/contacts.dart';
import '../../core/contacts/contacts_held.dart';
import '../../core/api/server_since.dart';
import '../../core/icons/category_icon.dart';
import '../../core/icons/lucide.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/reorderable_keyed_list.dart';
import 'contacts_providers.dart';
import 'contacts_screen.dart';

/// The categories of the contacts: their names, tones and order.
class ContactCategoriesScreen extends ConsumerWidget {
  const ContactCategoriesScreen({super.key});

  Future<void> _open(
    BuildContext context,
    WidgetRef ref, {
    required bool chooseIcon,
    ContactCategory? category,
  }) {
    final l = context.l10n;
    // Names one try to file a category: the same one sent again is filed
    // once.
    var key = const Uuid().v4();
    String? sent;
    const signedOut = ContactFailure(ContactFailureKind.signedOut);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ContactCategorySheet(
        category: category,
        label: category == null ? '' : contactCategoryLabel(l, category),
        chooseIcon: chooseIcon,
        onSave: (name, color, icon) async {
          final writer = ref.read(contactWriterProvider);
          if (writer == null) return signedOut;
          if (category != null) {
            return writer.changeCategory(
              category,
              name: name,
              color: color,
              icon: icon,
            );
          }
          final print = '$name\u0000$color\u0000$icon';
          if (sent != null && sent != print) key = const Uuid().v4();
          sent = print;
          return writer.createCategory(
            name ?? '',
            color: color,
            icon: icon,
            key: key,
          );
        },
        onDelete: category == null
            ? null
            : () async {
                final writer = ref.read(contactWriterProvider);
                return writer == null
                    ? signedOut
                    : writer.deleteCategory(category);
              },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final held = ref.watch(contactsHeldProvider);
    final writer = ref.watch(contactWriterProvider);
    // Older servers take no icon of a category.
    final chooseIcon = ref.watch(serverSinceProvider((2, 104))).value ?? false;
    final canWrite =
        (ref.watch(authProvider).value?.canWrite(contactsArea) ?? false) &&
        writer != null;
    return Scaffold(
      appBar: AppBar(title: Text(l.contactsCategories)),
      floatingActionButton: canWrite && held != null
          ? FloatingActionButton.extended(
              onPressed: () => _open(context, ref, chooseIcon: chooseIcon),
              icon: const Icon(Icons.add),
              label: Text(l.contactCategoryNew),
            )
          : null,
      body: held == null
          ? const Center(child: CircularProgressIndicator())
          : ContactCategoriesView(
              categories: held.categories,
              canWrite: canWrite,
              onOpen: (category) => _open(
                context,
                ref,
                chooseIcon: chooseIcon,
                category: category,
              ),
              onReorder: (order) async => writer?.reorderCategories(order),
            ),
    );
  }
}

/// The icon of a category in its tone.
class ContactCategoryMark extends StatelessWidget {
  const ContactCategoryMark({super.key, required this.category});

  final ContactCategory category;

  @override
  Widget build(BuildContext context) => LucideIcon(
    contactCategoryIcon(category),
    color: contactCategoryTone(Theme.of(context).colorScheme, category.color),
  );
}

/// A round mark in the tone of a category; a ring where it has none.
class ContactCategoryDot extends StatelessWidget {
  const ContactCategoryDot({super.key, required this.color, this.size = 24});

  final String? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tone = contactCategoryTone(scheme, color);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tone,
        shape: BoxShape.circle,
        border: tone == null ? Border.all(color: scheme.outline) : null,
      ),
    );
  }
}

/// The categories in the order of the household, each to tap and to drag
/// for an account that may write.
class ContactCategoriesView extends StatelessWidget {
  const ContactCategoriesView({
    super.key,
    required this.categories,
    required this.canWrite,
    required this.onOpen,
    required this.onReorder,
  });

  final List<ContactCategory> categories;
  final bool canWrite;
  final void Function(ContactCategory category) onOpen;

  /// Sends the keys of all categories in their new order; `null` when it
  /// went through.
  final Future<ContactFailure?> Function(List<String> order) onReorder;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ReorderableKeyedList<ContactCategory, ContactFailure>(
      entries: categories,
      keyOf: (category) => category.key,
      canWrite: canWrite,
      hint: l.contactCategoriesHint,
      moveTooltip: l.contactCategoryMove,
      leading: (category) => ContactCategoryMark(category: category),
      title: (category) => contactCategoryLabel(l, category),
      onOpen: onOpen,
      onReorder: onReorder,
      failureText: contactFailureText,
    );
  }
}

/// Name, tone and icon of one category, to file it or to change it, and the way
/// to delete it.
class ContactCategorySheet extends StatefulWidget {
  const ContactCategorySheet({
    super.key,
    required this.category,
    required this.label,
    required this.onSave,
    this.onDelete,
    this.chooseIcon = false,
  });

  /// Whether the server takes an icon for a category.
  final bool chooseIcon;

  /// The category to change; `null` for a new one.
  final ContactCategory? category;

  /// Its name as the app shows it.
  final String label;

  /// Sends name, tone and icon; name and icon are `null` where they stay.
  /// Answers `null` when it went through.
  final Future<ContactFailure?> Function(
    String? name,
    String? color,
    String? icon,
  )
  onSave;
  final Future<ContactFailure?> Function()? onDelete;

  @override
  State<ContactCategorySheet> createState() => _ContactCategorySheetState();
}

class _ContactCategorySheetState extends State<ContactCategorySheet> {
  late final _name = TextEditingController(text: widget.label);
  late String? _color = widget.category?.color;

  /// The icon chosen here.
  String? _icon;
  bool _busy = false;
  bool _nameMissing = false;
  ContactFailure? _failure;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _run(Future<ContactFailure?> Function() change) async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    final failure = await change();
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _failure = failure;
    });
  }

  Future<void> _save() async {
    final l = context.l10n;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameMissing = true);
      return;
    }
    final category = widget.category;
    final renamed = category == null || name != widget.label;
    // A built-in category keeps the name it is given, in every language.
    if (category != null && category.translated && renamed) {
      final sure = await confirmAction(
        context,
        title: l.contactCategoryRenameTitle,
        detail: l.contactCategoryRenameBody,
        confirm: l.rename,
      );
      if (!sure || !mounted) return;
    }
    await _run(() => widget.onSave(renamed ? name : null, _color, _icon));
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.contactCategoryDeleteTitle(widget.label),
      confirm: l.delete,
      destructive: true,
    );
    final delete = widget.onDelete;
    if (!sure || !mounted || delete == null) return;
    await _run(delete);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final failure = _failure;
    final taken = failure?.kind == ContactFailureKind.nameTaken;
    final tones = [null, ...contactCategoryColors];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: AbsorbPointer(
        absorbing: _busy,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.category == null
                  ? l.contactCategoryNew
                  : l.contactCategoryEdit,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              autofocus: widget.category == null,
              onChanged: (_) => setState(() => _nameMissing = false),
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(contactCategoryNameMax),
              ],
              decoration: InputDecoration(
                labelText: l.contactCategoryName,
                errorText: _nameMissing
                    ? l.contactCategoryNameMissing
                    : taken
                    ? l.contactFailNameTaken
                    : null,
              ),
            ),
            const SizedBox(height: 16),
            Text(l.contactCategoryColor, style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final (index, tone) in tones.indexed)
                  Semantics(
                    label: tone == null
                        ? l.contactCategoryNoColor
                        : '${l.contactCategoryColor} $index',
                    selected: tone == _color,
                    button: true,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _color = tone),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: tone == _color
                                ? scheme.onSurface
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: tone == null
                            ? Icon(Icons.block, size: 28, color: scheme.outline)
                            : ContactCategoryDot(color: tone, size: 28),
                      ),
                    ),
                  ),
              ],
            ),
            if (widget.chooseIcon) ...[
              const SizedBox(height: 16),
              CategoryIconField(
                name: _icon ?? widget.category?.icon,
                fallback: tagIcon,
                onChosen: (icon) => setState(() => _icon = icon),
              ),
            ],
            if (failure != null && !taken) ...[
              const SizedBox(height: 12),
              Text(
                contactFailureText(l, failure),
                style: TextStyle(color: scheme.error),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                if (widget.onDelete != null)
                  TextButton(
                    onPressed: _delete,
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    child: Text(l.delete),
                  ),
                const Spacer(),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  FilledButton(onPressed: _save, child: Text(l.save)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
