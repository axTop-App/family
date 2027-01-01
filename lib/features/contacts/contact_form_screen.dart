import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/contacts/contacts_held.dart';
import '../../core/widgets/failure_to_top.dart';
import '../../core/contacts/contact_draft.dart';
import '../../core/contacts/contact_failure.dart';
import '../../core/contacts/contacts.dart';
import '../../core/contacts/phone_format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'contacts_providers.dart';
import 'contacts_screen.dart';

/// Files a new contact, or changes the one named [contactId].
class ContactFormScreen extends ConsumerStatefulWidget {
  const ContactFormScreen({super.key, this.contactId});

  final int? contactId;

  @override
  ConsumerState<ContactFormScreen> createState() => _ContactFormScreenState();
}

class _ContactFormScreenState extends ConsumerState<ContactFormScreen> {
  /// The contact and the draft as they were when the form opened; what is
  /// read later does not write over what the person is typing.
  Contact? _contact;
  ContactDraft? _initial;

  // Names one try to file a contact: the same draft sent again is filed
  // once.
  String _key = const Uuid().v4();
  String? _sent;

  Future<ContactFailure?> _save(ContactDraft draft) async {
    final writer = ref.read(contactWriterProvider);
    if (writer == null) {
      return const ContactFailure(ContactFailureKind.signedOut);
    }
    final contact = _contact;
    if (contact != null) return writer.update(contact, draft);
    if (_sent != null && _sent != draft.print) _key = const Uuid().v4();
    _sent = draft.print;
    return writer.create(draft, key: _key);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final id = widget.contactId;
    final title = id == null ? l.contactNew : l.contactEdit;
    final held = ref.watch(contactsHeldProvider);
    if (held == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final categories = held.categories;
    var initial = _initial;
    if (initial == null) {
      final contact = id == null ? null : held.contact(id);
      if (id != null && contact == null) {
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: EmptyState(icon: Icons.contacts_outlined, title: l.contactGone),
        );
      }
      _contact = contact;
      initial = _initial = contact == null
          ? ContactDraft(
              category:
                  categories.any((c) => c.key == otherCategory) ||
                      categories.isEmpty
                  ? otherCategory
                  : categories.first.key,
            )
          : ContactDraft.of(contact);
    }
    final contact = _contact;
    return ContactForm(
      title: title,
      initial: initial,
      categories: categories,
      lockedEmails: contact?.isMember ?? false,
      // As the contact stood when the form opened: its date is that of the
      // linked birthday and is changed there.
      linkedBirthday: contact != null && contact.birthdayFromLink
          ? (
              date: contact.linkedBirthday!,
              yearUnknown: contact.linkedBirthdayYearUnknown,
            )
          : null,
      fixedAddresses: contact != null && contact.structuredAddresses
          ? contact.addresses
          : const [],
      onSave: _save,
      onSaved: () {
        if (context.canPop()) context.pop();
      },
    );
  }
}

class _Entry {
  _Entry([ContactEntry? entry])
    : value = TextEditingController(text: entry?.value ?? ''),
      label = TextEditingController(text: entry?.label ?? '');

  final TextEditingController value;
  final TextEditingController label;

  ContactEntry get entry => ContactEntry(value.text, label: label.text);

  void dispose() {
    value.dispose();
    label.dispose();
  }
}

/// The form of a contact: name, category, numbers and e-mail addresses with
/// what they are for, address, birthday and notes.
class ContactForm extends ConsumerStatefulWidget {
  const ContactForm({
    super.key,
    required this.title,
    required this.initial,
    required this.categories,
    required this.onSave,
    required this.onSaved,
    this.lockedEmails = false,
    this.fixedAddresses = const [],
    this.linkedBirthday,
  });

  final String title;
  final ContactDraft initial;

  /// The categories to choose from, as the device holds them now.
  final List<ContactCategory> categories;

  /// The contact belongs to a member of the household: its e-mail addresses
  /// are shown and not changed.
  final bool lockedEmails;

  /// Addresses in parts, which the form shows instead of its one text and
  /// leaves alone.
  final List<ContactAddress> fixedAddresses;

  /// The date of the birthday linked to a contact without a date of its
  /// own. The form shows it and says where it is changed, instead of
  /// letting somebody set a second one here.
  final ({DateTime date, bool yearUnknown})? linkedBirthday;

  /// Sends the draft; `null` when it went through.
  final Future<ContactFailure?> Function(ContactDraft draft) onSave;
  final VoidCallback onSaved;

  @override
  ConsumerState<ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends ConsumerState<ContactForm> {
  late final _first = TextEditingController(text: widget.initial.firstName);
  late final _last = TextEditingController(text: widget.initial.lastName);
  late final _address = TextEditingController(text: widget.initial.address);
  late final _notes = TextEditingController(text: widget.initial.notes);
  late final _phones = _entries(widget.initial.phones);
  late final _emails = _entries(widget.initial.emails);
  late String _category = widget.initial.category;
  late DateTime? _birthday = widget.initial.birthday;
  late bool _yearUnknown = widget.initial.birthdayYearUnknown;
  bool _saving = false;
  bool _closing = false;
  bool _showFault = false;
  ContactFailure? _failure;

  // A group always has a row to type into.
  static List<_Entry> _entries(List<ContactEntry> entries) => [
    for (final entry in entries) _Entry(entry),
    if (entries.isEmpty) _Entry(),
  ];

  ContactDraft get _draft => ContactDraft(
    firstName: _first.text,
    lastName: _last.text,
    category: _category,
    phones: [for (final row in _phones) row.entry],
    emails: [for (final row in _emails) row.entry],
    address: _address.text,
    birthday: _birthday,
    birthdayYearUnknown: _birthday != null && _yearUnknown,
    notes: _notes.text,
  );

  bool get _dirty => _draft.print != widget.initial.print;

  @override
  void dispose() {
    for (final field in [_first, _last, _address, _notes]) {
      field.dispose();
    }
    for (final row in [..._phones, ..._emails]) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final draft = _draft;
    if (draft.fault != null) {
      setState(() => _showFault = true);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    setState(() {
      _saving = true;
      _failure = null;
    });
    final failure = await widget.onSave(draft);
    if (!mounted) return;
    // The contact is gone: there is nothing left to change.
    final gone = failure?.kind == ContactFailureKind.gone;
    if (failure != null && gone) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(contactFailureText(l, failure))));
    }
    setState(() {
      _saving = false;
      _failure = gone ? null : failure;
      _closing = failure == null || gone;
    });
    if (failure == null || gone) widget.onSaved();
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    widget.onSaved();
  }

  Future<void> _pickBirthday() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final now = DateTime.now();
    final held = _birthday;
    final picked = await showDatePicker(
      context: context,
      initialDate: held == null
          ? DateTime(now.year - 30)
          : DateTime(held.year, held.month, held.day),
      firstDate: DateTime(1900),
      lastDate: now,
      initialDatePickerMode: held == null
          ? DatePickerMode.year
          : DatePickerMode.day,
    );
    if (picked == null || !mounted) return;
    setState(
      () => _birthday = DateTime.utc(picked.year, picked.month, picked.day),
    );
  }

  /// The rows of numbers or of e-mail addresses, each with what it is for
  /// and a way to take it away, and a way to add one.
  List<Widget> _group(
    List<_Entry> rows, {
    required String valueLabel,
    required String addLabel,
    required TextInputType keyboard,
    required int max,
    bool email = false,
    bool phone = false,
  }) {
    final l = context.l10n;
    final country = phone ? ref.watch(phoneCountryProvider).value : null;
    // Under a number: how it will be shown, or that it looks incomplete.
    // Neither holds the saving back.
    String? phoneHelp(String text) {
      if (!phone || text.trim().isEmpty) return null;
      if (!phonePlausible(text, country)) return l.contactPhoneImplausible;
      final shown = phoneDisplay(text, country);
      return shown == text.trim() ? null : l.contactPhonePreview(shown);
    }

    return [
      for (final row in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: row.value,
                  onChanged: (_) => setState(() {}),
                  keyboardType: keyboard,
                  autocorrect: false,
                  inputFormatters: [LengthLimitingTextInputFormatter(max)],
                  decoration: InputDecoration(
                    labelText: valueLabel,
                    errorText:
                        email &&
                            _showFault &&
                            row.value.text.trim().isNotEmpty &&
                            !contactEmailValid(row.value.text)
                        ? l.contactEmailInvalid
                        : null,
                    errorMaxLines: 2,
                    helperText: phoneHelp(row.value.text),
                    helperMaxLines: 3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: row.label,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(contactLabelMax),
                  ],
                  decoration: InputDecoration(labelText: l.contactEntryLabel),
                ),
              ),
              // On the line of the text, not of the label above it.
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: IconButton(
                  tooltip: l.contactEntryRemove,
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => setState(() {
                    rows.remove(row);
                    // Disposed once the frame without it is drawn.
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => row.dispose(),
                    );
                    if (rows.isEmpty) rows.add(_Entry());
                  }),
                ),
              ),
            ],
          ),
        ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: rows.length >= contactEntriesMax
              ? null
              : () => setState(() => rows.add(_Entry())),
          icon: const Icon(Icons.add),
          label: Text(addLabel),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final fault = _showFault ? _draft.fault : null;
    final failure = _failure;
    final birthday = _birthday;
    String dayText(DateTime day, bool yearUnknown) =>
        (yearUnknown
                ? DateFormat.MMMMd(l.localeName)
                : DateFormat.yMMMMd(l.localeName))
            .format(day);
    // A category nobody knows any more stays on offer under its key, so
    // that the form can show what the contact holds.
    final categories = [
      ...widget.categories,
      if (!widget.categories.any((c) => c.key == _category))
        ContactCategory(key: _category, name: _category),
    ];

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(text, style: theme.textTheme.labelLarge),
    );
    Widget hint(String text) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(color: muted),
      ),
    );

    return FormGuard(
      // While saving the form stays: what the server answers belongs to it.
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          actions: [
            if (_saving)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              TextButton(onPressed: _save, child: Text(l.save)),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: FailureToTop(
            failure: failure,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                // A category that is gone is said at the category.
                if (failure != null &&
                    failure.kind != ContactFailureKind.categoryMissing)
                  Card(
                    color: scheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        contactFailureText(l, failure),
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ),
                TextField(
                  controller: _first,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(contactNameMax),
                  ],
                  decoration: InputDecoration(
                    labelText: l.contactFirstName,
                    errorText: switch (fault) {
                      ContactDraftFault.nameMissing => l.contactNameMissing,
                      ContactDraftFault.nameTooLong => l.contactNameTooLong,
                      null => null,
                      // The fields keep the other limits themselves.
                      _ => l.contactFailInvalid,
                    },
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _last,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.words,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(contactNameMax),
                  ],
                  decoration: InputDecoration(labelText: l.contactLastName),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('category $_category ${categories.length}'),
                  initialValue: _category,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: l.contactCategory,
                    errorText:
                        failure?.kind == ContactFailureKind.categoryMissing
                        ? l.contactCategoryMissing
                        : null,
                    errorMaxLines: 2,
                  ),
                  items: [
                    for (final category in categories)
                      DropdownMenuItem(
                        value: category.key,
                        child: Text(contactCategoryLabel(l, category)),
                      ),
                  ],
                  onChanged: (key) {
                    if (key != null) setState(() => _category = key);
                  },
                ),
                heading(l.contactPhones),
                ..._group(
                  _phones,
                  valueLabel: l.contactPhoneNumber,
                  addLabel: l.contactPhoneAdd,
                  keyboard: TextInputType.phone,
                  max: contactPhoneMax,
                  phone: true,
                ),
                heading(l.contactEmails),
                if (widget.lockedEmails) ...[
                  for (final email in widget.initial.emails)
                    Text(email.value, style: theme.textTheme.bodyLarge),
                  hint(l.contactEmailsLocked),
                ] else
                  ..._group(
                    _emails,
                    valueLabel: l.contactEmailAddress,
                    addLabel: l.contactEmailAdd,
                    keyboard: TextInputType.emailAddress,
                    max: contactEmailMax,
                    email: true,
                  ),
                if (widget.fixedAddresses.isNotEmpty) ...[
                  heading(l.contactAddress),
                  for (final address in widget.fixedAddresses)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        address.lines.join('\n'),
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                  hint(l.contactAddressesFixed),
                ] else ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _address,
                    onChanged: (_) => setState(() {}),
                    textCapitalization: TextCapitalization.words,
                    keyboardType: TextInputType.multiline,
                    minLines: 2,
                    maxLines: null,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(contactTextMax),
                    ],
                    decoration: InputDecoration(
                      labelText: l.contactAddress,
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                if (widget.linkedBirthday case final linked?)
                  ListTile(
                    key: const ValueKey('contact birthday linked'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.cake_outlined),
                    title: Text(l.contactBirthday),
                    isThreeLine: true,
                    subtitle: Text(
                      '${dayText(linked.date, linked.yearUnknown)}\n'
                      '${l.contactBirthdayLinkedHint}',
                    ),
                  )
                else ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.cake_outlined),
                    title: Text(l.contactBirthday),
                    subtitle: Text(
                      birthday == null
                          ? l.contactBirthdayNone
                          : dayText(birthday, _yearUnknown),
                    ),
                    trailing: birthday == null
                        ? null
                        : IconButton(
                            tooltip: l.contactBirthdayClear,
                            icon: const Icon(Icons.clear),
                            onPressed: () => setState(() {
                              _birthday = null;
                              _yearUnknown = false;
                            }),
                          ),
                    onTap: _pickBirthday,
                  ),
                  if (birthday != null)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l.contactBirthdayYearUnknown),
                      value: _yearUnknown,
                      onChanged: (value) =>
                          setState(() => _yearUnknown = value),
                    ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: _notes,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.sentences,
                  keyboardType: TextInputType.multiline,
                  minLines: 3,
                  maxLines: null,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(contactTextMax),
                  ],
                  decoration: InputDecoration(
                    labelText: l.contactNotes,
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
