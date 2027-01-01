import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/icons/lucide.dart';
import '../../core/birthdays/birthdays_held.dart';
import '../../core/contacts/contacts_held.dart';
import '../../core/widgets/pull_to_sync.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/birthdays/birthdays.dart';
import '../../core/contacts/contact_card_out.dart';
import '../../core/contacts/contact_failure.dart';
import '../../core/contacts/contacts.dart';
import '../../core/contacts/phone_format.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../../core/sync/sync_controller.dart';
import '../birthdays/birthdays_providers.dart';
import '../../core/places/place.dart';
import '../places/copy_address.dart';
import '../more/more_screen.dart' show birthdaysInMore;
import 'contacts_providers.dart';
import 'contacts_screen.dart';

Future<bool> _openOutside(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// A number as the phone app takes it: with the dial code where
/// [country], the household's, makes it readable.
Uri phoneUri(String number, [String? country]) =>
    Uri(scheme: 'tel', path: phoneDialable(number, country));

/// What an entry is called: the words other apps and vCards use for a
/// kind of number or address in the app's language, anything else as it
/// was typed. `other` says nothing and is left out, as in the web app.
String? contactLabelText(AppLocalizations l, String? label) {
  final text = label?.trim() ?? '';
  return switch (text.toLowerCase()) {
    '' || 'other' => null,
    'cell' || 'mobile' => l.contactLabelCell,
    'work' => l.contactLabelWork,
    'home' => l.contactLabelHome,
    'fax' => l.contactLabelFax,
    'main' => l.contactLabelMain,
    'pager' => l.contactLabelPager,
    _ => text,
  };
}

/// A website as the browser takes it, whether or not it was written with
/// `https://`.
Uri? websiteUri(String website) {
  final written = website.trim();
  final uri = Uri.tryParse(
    written.contains('://') ? written : 'https://$written',
  );
  return uri != null && uri.host.isNotEmpty ? uri : null;
}

/// One contact of the household, and what the account may do with it.
class ContactScreen extends ConsumerStatefulWidget {
  const ContactScreen({super.key, required this.contactId});

  final int contactId;

  @override
  ConsumerState<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends ConsumerState<ContactScreen> {
  bool _busy = false;

  Future<void> _delete(Contact contact) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final sure = await confirmAction(
      context,
      title: l.contactDeleteTitle,
      detail: l.noteDeleteBody,
      confirm: l.delete,
      destructive: true,
    );
    final writer = ref.read(contactWriterProvider);
    if (!sure || writer == null || _busy) return;
    setState(() => _busy = true);
    final failure = await writer.delete(contact);
    if (mounted) setState(() => _busy = false);
    if (failure == null) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            failure.kind == ContactFailureKind.gone
                ? l.contactFailAlreadyDeleted
                : contactFailureText(l, failure),
          ),
        ),
      );
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// "Zu Geburtstagen hinzufügen": the birthday the import would make of
  /// [contact], linked to it.
  Future<void> _addBirthday(Contact contact) async {
    final l = context.l10n;
    final writer = ref.read(birthdayWriterProvider);
    if (writer == null || _busy) return;
    final sync = ref.read(syncProvider.notifier);
    setState(() => _busy = true);
    final result = await writer.importContacts([contact.id]);
    if (result.failure == null && result.imported == 0) {
      // Somebody was quicker: the contact has its birthday all the same,
      // and the sync brings the link.
      unawaited(sync.syncNow());
    }
    if (!mounted) return;
    setState(() => _busy = false);
    _say(
      result.failure == null
          ? l.contactAddedToBirthdays
          : birthdayFailureText(l, result.failure!),
    );
  }

  /// Links the birthday [birthday] the server suggests to [contact].
  Future<void> _linkBirthday(Contact contact, int birthday) async {
    final l = context.l10n;
    final writer = ref.read(birthdayWriterProvider);
    if (writer == null || _busy) return;
    setState(() => _busy = true);
    final failure = await writer.link(birthday, contact.id);
    if (!mounted) return;
    ref.invalidate(contactBirthdaySuggestionProvider(contact.id));
    setState(() => _busy = false);
    _say(
      failure == null
          ? l.contactLinkedToBirthday
          : birthdayFailureText(l, failure),
    );
  }

  /// What can be done about the birthday of [contact] from here: link the
  /// one the server suggests, or add the contact's own to the birthdays.
  Widget? _birthdayAction(Contact? contact, BirthdaysHeld? birthdays) {
    final l = context.l10n;
    final session = ref.watch(authProvider).value;
    // The birthdays belong to the calendar, and the household switches
    // them off by a name of their own.
    final may =
        session != null &&
        session.canWrite(birthdaysModule) &&
        !session.switchedOff(birthdaysSwitch) &&
        ref.watch(birthdayWriterProvider) != null;
    if (contact == null ||
        !may ||
        birthdays == null ||
        birthdays.ofContact(contact.id) != null) {
      return null;
    }
    // Asked first, so that "add" does not show where linking is the way;
    // where the server cannot be asked, neither shows.
    final suggestion = switch (ref.watch(
      contactBirthdaySuggestionProvider(contact.id),
    )) {
      AsyncData(:final value) => (value,),
      _ => null,
    };
    if (suggestion == null) return null;
    if (suggestion.$1 case final suggested?) {
      return ListTile(
        key: const ValueKey('contact birthday suggestion'),
        leading: Icon(
          Icons.cake_outlined,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        title: Text(
          suggested.name == null
              ? l.contactBirthdaySuggest
              : l.contactBirthdaySuggestDate(suggested.name!),
        ),
        trailing: TextButton(
          key: const ValueKey('contact birthday link'),
          onPressed: _busy ? null : () => _linkBirthday(contact, suggested.id),
          child: Text(l.birthdayLink),
        ),
      );
    }
    // A member's birthday comes from their profile.
    if (contact.birthday == null || contact.isMember) return null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(72, 0, 16, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          key: const ValueKey('contact birthday add'),
          onPressed: _busy ? null : () => _addBirthday(contact),
          icon: const Icon(Icons.event_available_outlined),
          label: Text(l.contactAddToBirthdays),
        ),
      ),
    );
  }

  /// Hands the vCard of [contact] to the share menu, or to the app of the
  /// device that keeps contacts.
  Future<void> _hand(Contact contact, {required bool share}) async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final out = ref.read(contactCardOutProvider);
    final outcome = share
        ? await out.share(contact)
        : await out.toPhone(contact);
    if (outcome == CardOutcome.done) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            outcome == CardOutcome.noApp ? l.contactNoApp : l.contactCardFailed,
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final contactId = widget.contactId;
    final held = ref.watch(contactsHeldProvider);
    final session = ref.watch(authProvider).value;
    final contact = held?.contact(contactId);
    final canWrite =
        (session?.canWrite(contactsArea) ?? false) &&
        ref.watch(contactWriterProvider) != null;

    // The contact is gone from the device: the page closes.
    ref.listen(contactsHeldProvider, (previous, now) {
      if (now == null || now.contact(contactId) != null) return;
      // Under the form the page waits: the form says it itself.
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      if (context.canPop()) context.pop();
    });

    ContactCategory? category;
    if (held != null && contact != null) {
      for (final group in held.groups) {
        if (group.contacts.any((c) => c.id == contact.id)) {
          category = group.category;
        }
      }
    }
    // The contact of a member of the household stays.
    final canDelete = canWrite && contact != null && !contact.isMember;
    // The birthday linked to the contact, where the device holds it.
    final birthdays = ref.watch(birthdaysHeldProvider);
    final birthday = session != null && birthdaysInMore(session)
        ? birthdays?.ofContact(contactId)
        : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.moduleContacts),
        actions: [
          if (canWrite && contact != null)
            IconButton(
              tooltip: l.contactEdit,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => context.push('/more/contacts/$contactId/edit'),
            ),
          if (contact != null || birthday != null)
            PopupMenuButton<String>(
              tooltip: l.more,
              onSelected: (choice) {
                switch (choice) {
                  case 'share' when contact != null:
                    _hand(contact, share: true);
                  case 'phone' when contact != null:
                    _hand(contact, share: false);
                  case 'birthday' when birthday != null:
                    context.push('/more/birthdays/${birthday.id}');
                  case 'delete' when contact != null:
                    _delete(contact);
                }
              },
              itemBuilder: (context) => [
                // What the device holds is enough for these two: they go
                // without a connection and for an account that only reads.
                if (contact != null) ...[
                  PopupMenuItem(value: 'share', child: Text(l.contactShare)),
                  PopupMenuItem(value: 'phone', child: Text(l.contactToPhone)),
                ],
                if (birthday != null)
                  PopupMenuItem(value: 'birthday', child: Text(l.birthdayOpen)),
                if (canDelete)
                  PopupMenuItem(value: 'delete', child: Text(l.delete)),
              ],
            ),
        ],
      ),
      body: held == null
          ? const Center(child: CircularProgressIndicator())
          : contact == null
          ? EmptyState(icon: Icons.contacts_outlined, title: l.contactGone)
          : PullToSync(
              child: ContactView(
                contact: contact,
                category: category,
                country: ref.watch(phoneCountryProvider).value,
                birthdayAction: _birthdayAction(contact, birthdays),
              ),
            ),
    );
  }
}

/// What the app knows of a contact, each entry to tap and to copy.
class ContactView extends StatelessWidget {
  const ContactView({
    super.key,
    required this.contact,
    this.category,
    this.birthdayAction,
    this.open = _openOutside,
    this.country,
  });

  /// The household's country, by whose way the numbers are written.
  final String? country;

  final Contact contact;
  final ContactCategory? category;

  /// Under the birthday: adding it to the birthdays, or linking one.
  final Widget? birthdayAction;

  /// Hands an address to another app; `false` where none takes it.
  final UrlOpener open;

  Future<void> _open(BuildContext context, Uri? uri) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    var opened = false;
    if (uri != null) {
      try {
        opened = await open(uri);
      } catch (_) {
        // The system answers a missing app with "no" or with an error.
      }
    }
    if (opened) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.contactNoApp)));
  }

  Future<void> _copy(BuildContext context, String text) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    await Clipboard.setData(ClipboardData(text: text));
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(l.contactCopied)));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final category = this.category;
    // The contact's own, else the one of the linked entry of the birthdays.
    final birthday = contact.shownBirthday;
    final website = contact.website;
    final notes = contact.notes;
    final under = [
      ?contact.jobTitle,
      ?contact.organization,
      if (contact.isMember) l.contactMember,
    ].join(' · ');

    Widget entry({
      required IconData icon,
      required String kind,
      required String text,
      String? label,
      Uri? uri,
      bool opens = true,
      Widget? trailing,
    }) => ListTile(
      leading: Icon(icon, color: opens ? theme.colorScheme.primary : muted),
      title: Text(text),
      subtitle: Text(switch (contactLabelText(l, label)) {
        null => kind,
        final named => '$kind · $named',
      }),
      trailing: trailing,
      onTap: opens ? () => _open(context, uri) : null,
      onLongPress: () => _copy(context, text),
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              ContactAvatar(contact: contact, radius: 28),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(contact.fullName, style: theme.textTheme.titleLarge),
                    if (under.isNotEmpty)
                      Text(
                        under,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: muted,
                        ),
                      ),
                    if (category != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            LucideIcon(
                              contactCategoryIcon(category),
                              size: 16,
                              color: muted,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              contactCategoryLabel(l, category),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        for (final phone in contact.phones)
          entry(
            icon: Icons.call_outlined,
            kind: l.contactPhone,
            text: phoneDisplay(phone.value, country),
            label: phone.label,
            uri: phoneUri(phone.value, country),
          ),
        for (final email in contact.emails)
          entry(
            icon: Icons.mail_outlined,
            kind: l.contactEmail,
            text: email.value,
            label: email.label,
            uri: Uri(scheme: 'mailto', path: email.value),
          ),
        for (final address in contact.addresses)
          if (address.lines.join('\n') case final text)
            entry(
              icon: Icons.place_outlined,
              kind: l.contactAddress,
              text: text,
              label: address.label,
              uri: placeUri(text),
              opens: placeUri(text) != null,
              trailing: IconButton(
                icon: const Icon(Icons.copy_outlined, size: 20),
                tooltip: l.copyAddressNamed(placeText(text)),
                onPressed: () => copyAddress(context, text),
              ),
            ),
        if (website != null)
          entry(
            icon: Icons.public,
            kind: l.contactWebsite,
            text: website,
            uri: websiteUri(website),
          ),
        if (birthday != null)
          entry(
            icon: Icons.cake_outlined,
            kind: l.contactBirthday,
            text:
                (contact.shownBirthdayYearUnknown
                        ? DateFormat.MMMMd(l.localeName)
                        : DateFormat.yMMMMd(l.localeName))
                    .format(birthday),
            opens: false,
          ),
        ?birthdayAction,
        if (contact.nickname case final nickname?)
          entry(
            icon: Icons.format_quote,
            kind: l.contactNickname,
            text: nickname,
            opens: false,
          ),
        if (notes != null)
          entry(
            icon: Icons.notes,
            kind: l.contactNotes,
            text: notes,
            opens: false,
          ),
      ],
    );
  }
}
