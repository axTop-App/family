import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/contacts/contact_photos.dart';
import '../../core/contacts/contacts.dart';
import '../../core/contacts/contacts_held.dart';
import '../../core/contacts/vcard.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/area_scaffold.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/member_circle.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart';
import 'contacts_providers.dart';
import '../../core/widgets/search_field.dart';

/// The name of a category: the household's own, or the app's for the
/// built-in ones, which the server leaves unnamed.
String contactCategoryLabel(AppLocalizations l, ContactCategory category) =>
    category.name ??
    switch (category.key) {
      'doctor' => l.contactsCategoryDoctor,
      'school' => l.contactsCategorySchool,
      'authority' => l.contactsCategoryAuthority,
      'insurance' => l.contactsCategoryInsurance,
      'craftsman' => l.contactsCategoryCraftsman,
      'emergency' => l.contactsCategoryEmergency,
      'misc' => l.contactsCategoryOther,
      final key => key,
    };

IconData contactCategoryIcon(String key) => switch (key) {
  'doctor' => Icons.medical_services_outlined,
  'school' => Icons.school_outlined,
  'authority' => Icons.account_balance_outlined,
  'insurance' => Icons.shield_outlined,
  'craftsman' => Icons.handyman_outlined,
  'emergency' => Icons.emergency_outlined,
  _ => Icons.label_outline,
};

/// The tone of a category in the colours of the app, or `null` for none.
/// The server names its tones by the variables of the web app's styles.
Color? contactCategoryTone(ColorScheme scheme, String? color) {
  final dark = scheme.brightness == Brightness.dark;
  return switch (color) {
    'var(--color-success)' => scheme.success,
    'var(--color-warning)' => scheme.warning,
    'var(--color-accent)' => scheme.primary,
    'var(--module-budget)' =>
      dark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E),
    'var(--module-meals)' =>
      dark ? const Color(0xFFFB923C) : const Color(0xFFC2410C),
    'var(--color-danger)' => scheme.error,
    'var(--color-text-secondary)' => scheme.onSurfaceVariant,
    _ => null,
  };
}

/// Lets the person choose a vCard file and opens the page that shows the
/// contacts in it. Says so where there is no file although one was chosen;
/// says nothing where the person gave up.
Future<void> pickContactCard(BuildContext context, WidgetRef ref) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  final got = await ref
      .read(documentSourceProvider)
      .pick(vcardMimeTypes, max: 1);
  if (got.failure case final failure?) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(content: Text(documentSourceFailureText(l, failure))),
      );
    return;
  }
  if (got.files.isEmpty) return;
  unawaited(router.push('/more/contacts/import', extra: got.files.first));
}

/// The contacts of the household.
class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  /// The contacts chosen to delete; `null` while nothing is being chosen.
  Set<int>? _selected;
  bool _deleting = false;

  void _toggle(Contact contact) => setState(() {
    final selected = _selected;
    if (selected == null || contact.isMember) return;
    if (!selected.remove(contact.id)) selected.add(contact.id);
  });

  /// Chooses all of [shown], or none where all are chosen already.
  void _toggleAll(List<Contact> shown) => setState(() {
    final selected = _selected;
    if (selected == null) return;
    final ids = [
      for (final c in shown)
        if (!c.isMember) c.id,
    ];
    if (ids.every(selected.contains)) {
      selected.removeAll(ids);
    } else {
      selected.addAll(ids);
    }
  });

  Future<void> _deleteSelected() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final ids = _selected ?? const <int>{};
    if (ids.isEmpty || _deleting) return;
    final sure = await confirmAction(
      context,
      title: l.contactsDeleteSelected(ids.length),
      confirm: l.delete,
      destructive: true,
    );
    final writer = ref.read(contactWriterProvider);
    if (!sure || !mounted) return;
    void say(String text) => messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
    if (writer == null) {
      say(l.noteFailOffline);
      return;
    }
    final held = ref.read(contactsHeldProvider) ?? ContactsHeld.empty;
    final chosen = [
      for (final contact in held.all)
        if (ids.contains(contact.id) && !contact.isMember) contact,
    ];
    setState(() => _deleting = true);
    final result = await writer.deleteAll(chosen);
    if (!mounted) return;
    setState(() {
      _deleting = false;
      // What is left stays chosen, to try again.
      if (result.failure == null) {
        _selected = null;
      } else {
        _selected = {for (final c in chosen.skip(result.deleted)) c.id};
      }
    });
    say(
      [
        if (result.deleted > 0) l.contactsDeletedCount(result.deleted),
        if (result.failure case final failure?) contactFailureText(l, failure),
      ].join(' '),
    );
  }

  AppBar _selectionBar(AppLocalizations l) {
    final count = _selected?.length ?? 0;
    return AppBar(
      leading: IconButton(
        key: const ValueKey('contacts select finish'),
        tooltip: l.contactsSelectFinish,
        icon: const Icon(Icons.close),
        onPressed: () => setState(() => _selected = null),
      ),
      title: Text(l.contactsSelected(count)),
      actions: [
        IconButton(
          key: const ValueKey('contacts select delete'),
          tooltip: count == 0 ? l.delete : l.contactsDeleteSelected(count),
          icon: const Icon(Icons.delete_outline),
          onPressed: count == 0 || _deleting ? null : _deleteSelected,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final canWrite =
        ref.watch(authProvider).value?.canWrite(contactsArea) ?? false;
    final selected = canWrite ? _selected : null;
    void create() => context.push('/more/contacts/new');
    return PopScope(
      canPop: selected == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _selected = null);
      },
      child: AreaScaffold(
        module: contactsArea,
        title: l.moduleContacts,
        appBar: selected == null ? null : _selectionBar(l),
        menu: [
          if (canWrite)
            (
              label: l.contactsSelect,
              onTap: () => setState(() => _selected = {}),
            ),
          if (canWrite)
            (
              label: l.contactsImport,
              onTap: () => pickContactCard(context, ref),
            ),
          if (canWrite)
            (
              label: l.contactsCategories,
              onTap: () => context.push('/more/contacts/categories'),
            ),
        ],
        floatingActionButton: canWrite && selected == null
            ? FloatingActionButton.extended(
                onPressed: create,
                icon: const Icon(Icons.add),
                label: Text(l.contactNew),
              )
            : null,
        builder: (context) => ContactsList(
          held: ref.watch(contactsHeldProvider) ?? ContactsHeld.empty,
          onOpen: (contact) => context.push('/more/contacts/${contact.id}'),
          onCreate: canWrite ? create : null,
          selected: selected,
          onSelect: _toggle,
          onSelectAll: _toggleAll,
        ),
      ),
    );
  }
}

/// The content of the page: a search and the contacts by category.
class ContactsList extends StatefulWidget {
  const ContactsList({
    super.key,
    required this.held,
    required this.onOpen,
    this.onCreate,
    this.selected,
    this.onSelect,
    this.onSelectAll,
  });

  /// What the device holds of the contacts.
  final ContactsHeld held;
  final void Function(Contact contact) onOpen;

  /// The contacts chosen; `null` while nothing is being chosen.
  final Set<int>? selected;
  final void Function(Contact contact)? onSelect;

  /// Chooses the contacts shown, or none.
  final void Function(List<Contact> shown)? onSelectAll;

  /// Opens the form for a new contact; `null` for an account that may only
  /// read.
  final VoidCallback? onCreate;

  @override
  State<ContactsList> createState() => _ContactsListState();
}

class _ContactsListState extends State<ContactsList> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    if (widget.held.groups.isEmpty) {
      return ScrollableFill(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            EmptyState(
              icon: Icons.contacts_outlined,
              title: l.contactsEmptyTitle,
            ),
            if (widget.onCreate case final create?)
              FilledButton.icon(
                onPressed: create,
                icon: const Icon(Icons.add),
                label: Text(l.contactsEmptyCreate),
              ),
          ],
        ),
      );
    }
    final groups = widget.held.matching(_search.text);
    final selected = widget.selected;
    final shown = [for (final group in groups) ...group.contacts];
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for the button over the last contact.
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: searchDecoration(
              context,
              hint: l.contactsSearch,
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .deleteButtonTooltip,
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
        ),
        if (selected != null && groups.isNotEmpty)
          CheckboxListTile(
            key: const ValueKey('contacts select all'),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(l.contactsSelectAll),
            tristate: true,
            value: switch ([
              for (final c in shown)
                if (!c.isMember) selected.contains(c.id),
            ]) {
              final marks when marks.isNotEmpty && marks.every((m) => m) =>
                true,
              final marks when marks.any((m) => m) => null,
              _ => false,
            },
            onChanged: (_) => widget.onSelectAll?.call(shown),
          ),
        if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 32),
            child: EmptyState(
              icon: Icons.search_off,
              title: l.notesNothingFound,
            ),
          ),
        for (final group in groups) ...[
          SectionHeader(
            contactCategoryLabel(l, group.category),
            icon: contactCategoryIcon(group.category.key),
            color: contactCategoryTone(theme.colorScheme, group.category.color),
          ),
          for (final contact in group.contacts)
            ListTile(
              leading: ContactAvatar(contact: contact),
              title: Text(contact.fullName),
              subtitle: switch (contact.organization ??
                  (contact.phones.isEmpty
                      ? null
                      : contact.phones.first.value)) {
                final line? => Text(
                  line,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                null => null,
              },
              trailing: selected == null
                  ? Icon(
                      Icons.chevron_right,
                      color: theme.colorScheme.onSurfaceVariant,
                    )
                  // A member's contact stays: it is not deleted from here.
                  : Checkbox(
                      key: ValueKey('contact select ${contact.id}'),
                      value: selected.contains(contact.id),
                      onChanged: contact.isMember
                          ? null
                          : (_) => widget.onSelect?.call(contact),
                    ),
              onTap: selected == null
                  ? () => widget.onOpen(contact)
                  : contact.isMember
                  ? null
                  : () => widget.onSelect?.call(contact),
            ),
        ],
      ],
    );
  }
}

/// The photo of a contact from the address book, else its first letter in
/// a circle; a member of the household in its own colour.
class ContactAvatar extends ConsumerWidget {
  const ContactAvatar({super.key, required this.contact, this.radius = 20});

  final Contact contact;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final member = contact.isMember ? contact.memberColor : null;
    final sign = (contact.lastName ?? contact.name).characters.first
        .toUpperCase();
    final photo = ref.watch(
      contactPhotosProvider.select((all) => all[contact.id]),
    );
    if (photo != null) {
      // The letter stays below: a photo that cannot be drawn shows it.
      return CircleAvatar(
        key: ValueKey('contact photo ${contact.id}'),
        radius: radius,
        backgroundColor: scheme.secondaryContainer,
        foregroundColor: scheme.onSecondaryContainer,
        foregroundImage: MemoryImage(photo),
        onForegroundImageError: (_, _) {},
        child: Text(sign, style: TextStyle(fontSize: radius * 0.9)),
      );
    }
    return MemberCircle(
      id: contact.memberId,
      radius: radius,
      color: member == null ? scheme.secondaryContainer : parseHexColor(member),
      foregroundColor: member == null
          ? scheme.onSecondaryContainer
          : Colors.white,
      child: Text(sign, style: TextStyle(fontSize: radius * 0.9)),
    );
  }
}
