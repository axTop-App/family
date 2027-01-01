import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/birthdays/birthday_draft.dart';
import '../../core/birthdays/birthday_writer.dart';
import '../../core/birthdays/birthdays.dart';
import '../../core/birthdays/birthdays_held.dart';
import '../../core/db/database.dart' show MemberRow;
import '../../core/contacts/contacts.dart';
import '../../core/contacts/contacts_held.dart';
import '../../core/members/member_pictures.dart' show pictureBytes;
import '../../core/providers.dart';
import '../../core/widgets/form_guard.dart';
import '../../core/widgets/square_photo_flow.dart';
import '../documents/documents_providers.dart';
import '../../core/widgets/common.dart';
import 'birthdays_providers.dart';
import '../tasks/tasks_screen.dart' show MemberAvatar, membersProvider;
import 'birthdays_screen.dart' show yearlyDayIcon, yearlyDayName;

/// The longest name and notes the server takes.
const _nameMax = 200;
const _notesMax = 5000;

/// The form for a new birthday, or for one that exists.
class BirthdayFormScreen extends ConsumerStatefulWidget {
  const BirthdayFormScreen({super.key, this.birthdayId, this.pickPhoto});

  final int? birthdayId;

  /// See [BirthdayForm.pickPhoto].
  final Future<String?> Function(BuildContext context, PhotoFrom from)?
  pickPhoto;

  @override
  ConsumerState<BirthdayFormScreen> createState() => _BirthdayFormScreenState();
}

class _BirthdayFormScreenState extends ConsumerState<BirthdayFormScreen> {
  /// The draft as it was when the form opened; what is read later does not
  /// write over what the person is typing.
  BirthdayDraft? _initial;

  /// What the birthday was when the form opened: a member's has no contact,
  /// and a linked contact keeps its name where the device holds no row.
  bool _member = false;
  String? _linkedName;
  List<BirthdayPerson> _people = const [];

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final id = widget.birthdayId;
    final title = id == null ? l.birthdayNewTitle : l.birthdayEditTitle;
    final held = ref.watch(birthdaysHeldProvider);
    if (held == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    var initial = _initial;
    if (initial == null) {
      final birthday = id == null ? null : held.birthday(id);
      if (id != null && birthday == null) {
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: EmptyState(icon: Icons.cake_outlined, title: l.birthdayGone),
        );
      }
      initial = _initial = birthday == null
          ? const BirthdayDraft()
          : BirthdayDraft.of(birthday);
      _member = birthday?.memberId != null;
      _linkedName = birthday?.contactName;
      _people = birthday?.people ?? const [];
    }
    final session = ref.watch(authProvider).value;
    final contactsHeld = ref.watch(contactsHeldProvider);
    // Linking needs the contacts; a member's birthday follows the profile.
    final linkable =
        (session?.canRead(contactsArea) ?? false) &&
        contactsHeld != null &&
        !_member;
    List<Contact>? contacts({required bool shared}) =>
        linkable ? held.freeContacts(id, contactsHeld, shared: shared) : null;
    final named = ref.watch(yearlyDayKindsProvider).value ?? false;
    return BirthdayForm(
      birthdayId: id,
      initial: initial,
      contacts: contacts(shared: false),
      sharedContacts: contacts(shared: true),
      linkedName: _linkedName,
      // A member's birthday follows the profile and stays one.
      choosesKind: named && !_member,
      choosesPeople: named,
      people: _people,
      pickPhoto: widget.pickPhoto,
      onSaved: () {
        if (context.canPop()) context.pop();
      },
    );
  }
}

/// The fields of a birthday, and saving them.
class BirthdayForm extends ConsumerStatefulWidget {
  const BirthdayForm({
    super.key,
    required this.birthdayId,
    required this.initial,
    required this.onSaved,
    this.contacts,
    this.sharedContacts,
    this.linkedName,
    this.choosesKind = false,
    this.choosesPeople = false,
    this.people = const [],
    this.pickPhoto,
  });

  /// Gets a photo as a data URL; the device's camera and pictures where
  /// `null`. Tests hand in their own.
  final Future<String?> Function(BuildContext context, PhotoFrom from)?
  pickPhoto;

  /// The contacts the birthday may be linked to; `null` where linking is
  /// not offered.
  final List<Contact>? contacts;

  /// The same for an anniversary or a memorial day, which may share a
  /// contact with a birthday.
  final List<Contact>? sharedContacts;

  /// The name of the contact linked when the form opened.
  final String? linkedName;

  /// Whether the server keeps other days than birthdays, and whom a day
  /// concerns.
  final bool choosesKind;
  final bool choosesPeople;

  /// Whom the day concerned when the form opened: somebody who left the
  /// household keeps the name.
  final List<BirthdayPerson> people;

  /// `null` for a new birthday.
  final int? birthdayId;
  final BirthdayDraft initial;
  final VoidCallback onSaved;

  @override
  ConsumerState<BirthdayForm> createState() => _BirthdayFormState();
}

class _BirthdayFormState extends ConsumerState<BirthdayForm> {
  late final _name = TextEditingController(text: widget.initial.name);
  late final _notes = TextEditingController(text: widget.initial.notes);
  late final _amount = TextEditingController(
    text: widget.initial.reminderAmount,
  );
  late YearlyDayKind _kind = widget.initial.kind;
  late List<int> _personIds = widget.initial.personIds;
  late DateTime? _birthDate = widget.initial.birthDate;
  late bool _yearUnknown = widget.initial.yearUnknown;
  late int? _nameMonth = widget.initial.nameDay?.month;
  late int? _nameDay = widget.initial.nameDay?.day;
  late String _offset = widget.initial.reminderOffset;
  late String _unit = widget.initial.reminderUnit;
  late int? _contact = widget.initial.contactId;
  late String? _photo = widget.initial.photo;
  late Uint8List? _photoBytes = pictureBytes(_photo);
  bool _picking = false;

  /// The choices of the reminder, with a stored value no preset names.
  late final _choices = birthdayReminderChoices(widget.initial.reminderOffset);

  // Names one try to file a birthday: the same draft sent again is filed
  // once.
  String _key = const Uuid().v4();
  Map<String, Object?>? _sent;

  bool _saving = false;
  bool _closing = false;
  bool _showFault = false;
  BirthdayFailure? _failure;

  bool get _ofBirthday => _kind == YearlyDayKind.birthday;

  /// Only a birthday has a name day: the server refuses it for the others.
  bool get _nameDayIncomplete =>
      _ofBirthday && (_nameMonth == null) != (_nameDay == null);

  /// The contacts to link to, as the kind allows.
  List<Contact>? get _contacts =>
      _ofBirthday ? widget.contacts : widget.sharedContacts;

  void _setKind(YearlyDayKind? kind) => setState(() {
    _kind = kind ?? _kind;
    // A contact another birthday carries is none for a birthday.
    if (_contact != widget.initial.contactId &&
        !(_contacts?.any((c) => c.id == _contact) ?? false)) {
      _contact = null;
    }
  });

  BirthdayDraft get _draft => BirthdayDraft(
    name: _name.text,
    kind: _kind,
    birthDate: _birthDate,
    yearUnknown: _birthDate != null && _yearUnknown,
    nameDay: _ofBirthday && _nameMonth != null && _nameDay != null
        ? MonthDay(_nameMonth!, _nameDay!)
        : null,
    notes: _notes.text,
    reminderOffset: _offset,
    reminderAmount: _amount.text,
    reminderUnit: _unit,
    contactId: _contact,
    photo: _photo,
    personIds: _personIds,
  );

  bool get _dirty =>
      _nameDayIncomplete || birthdayBody(_draft, widget.initial).isNotEmpty;

  void _setPhoto(String? photo) => setState(() {
    _photo = photo;
    _photoBytes = pictureBytes(photo);
  });

  Future<void> _pickPhoto(PhotoFrom from) async {
    if (_picking || _saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _picking = true);
    String? photo;
    try {
      photo = await (widget.pickPhoto ?? _pickFromDevice)(context, from);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    // Given up or failed: the photo that was there stays.
    if (photo != null && mounted) _setPhoto(photo);
  }

  Future<String?> _pickFromDevice(BuildContext context, PhotoFrom from) =>
      pickSquarePhoto(
        context,
        source: ref.read(documentSourceProvider),
        encoder: ref.read(jpegEncoderProvider),
        from: from,
      );

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final draft = _draft;
    if (draft.nameMissing ||
        draft.dateMissing ||
        draft.amountInvalid ||
        _nameDayIncomplete) {
      setState(() => _showFault = true);
      return;
    }
    final writer = ref.read(birthdayWriterProvider);
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _failure = null;
    });
    final BirthdayFailure? failure;
    final id = widget.birthdayId;
    if (writer == null) {
      failure = BirthdayFailure.signedOut;
    } else if (id != null) {
      failure = await writer.update(id, draft, widget.initial);
    } else {
      final body = birthdayBody(draft, null);
      final sent = _sent;
      if (sent != null && jsonEncode(sent) != jsonEncode(body)) {
        _key = const Uuid().v4();
      }
      _sent = body;
      failure = await writer.create(draft, key: _key);
    }
    if (!mounted) return;
    // The birthday is gone: there is nothing left to change.
    final gone = failure == BirthdayFailure.gone;
    if (failure == null || gone) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              gone
                  ? birthdayFailureText(l, failure!)
                  : id == null
                  ? (_ofBirthday ? l.birthdayCreated : l.yearlyDayCreated)
                  : _ofBirthday
                  ? l.birthdayUpdated
                  : l.yearlyDayUpdated,
            ),
          ),
        );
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

  Future<void> _pickDate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final now = DateTime.now();
    final held = _birthDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: held == null
          // A person is mostly older than an anniversary.
          ? DateTime(_ofBirthday ? now.year - 30 : now.year)
          : DateTime(_yearUnknown ? now.year : held.year, held.month, held.day),
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year, 12, 31),
      initialDatePickerMode: held == null
          ? DatePickerMode.year
          : DatePickerMode.day,
    );
    if (picked == null || !mounted) return;
    setState(
      () => _birthDate = DateTime.utc(picked.year, picked.month, picked.day),
    );
  }

  /// The days of [month] in a leap year, so that the 29th of February is
  /// one.
  int _daysOf(int month) => DateTime.utc(birthdayNoYear, month + 1, 0).day;

  /// The photo with the ways to take, choose and remove one.
  Widget _photoRow(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final name = _name.text.trim();
    final initial = ExcludeSemantics(
      child: CircleAvatar(
        radius: 42,
        backgroundColor: scheme.secondaryContainer,
        foregroundColor: scheme.onSecondaryContainer,
        child: name.isEmpty
            ? Icon(yearlyDayIcon(_kind), size: 36)
            : Text(
                name.characters.first.toUpperCase(),
                style: const TextStyle(fontSize: 32),
              ),
      ),
    );
    final bytes = _photoBytes;
    final busy = _picking || _saving;
    return Row(
      children: [
        SizedBox(
          key: const Key('birthday photo'),
          width: 84,
          height: 84,
          child: bytes == null
              ? initial
              : ClipOval(
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.cover,
                    cacheWidth: 256,
                    gaplessPlayback: true,
                    semanticLabel: l.profilePicture,
                    errorBuilder: (_, _, _) => initial,
                  ),
                ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextButton.icon(
                onPressed: busy ? null : () => _pickPhoto(PhotoFrom.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(l.documentTakePhoto),
              ),
              TextButton.icon(
                onPressed: busy ? null : () => _pickPhoto(PhotoFrom.gallery),
                icon: const Icon(Icons.image_outlined),
                label: Text(l.inventoryPhotoPick),
              ),
              if (_photo != null)
                TextButton.icon(
                  onPressed: busy ? null : () => _setPhoto(null),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l.profilePictureRemove),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final draft = _draft;
    final birthDate = _birthDate;
    final failure = _failure;
    final months = DateFormat.MMMM(l.localeName);

    return FormGuard(
      // While saving the form stays: what the server answers belongs to it.
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.birthdayId == null
                ? (_ofBirthday ? l.birthdayNewTitle : l.yearlyDayNewTitle)
                : (_ofBirthday ? l.birthdayEditTitle : l.yearlyDayEditTitle),
          ),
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
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (failure != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    birthdayFailureText(l, failure),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
              ..._photoNameDate(draft: draft, birthDate: birthDate),
              if (_ofBirthday) ..._nameDayFields(months: months),
              if (widget.choosesPeople) ..._peopleFields(),
              ..._reminderContactNotes(draft: draft),
            ],
          ),
        ),
      ),
    );
  }

  /// Photo, name and day of birth.
  List<Widget> _photoNameDate({
    required BirthdayDraft draft,
    required DateTime? birthDate,
  }) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return [
      _photoRow(context),
      const SizedBox(height: 16),
      TextField(
        key: const Key('birthday name'),
        controller: _name,
        onChanged: (_) => setState(() {}),
        textCapitalization: TextCapitalization.words,
        inputFormatters: [LengthLimitingTextInputFormatter(_nameMax)],
        decoration: InputDecoration(
          labelText: l.birthdayName,
          errorText: _showFault && draft.nameMissing
              ? l.birthdayNameMissing
              : null,
        ),
      ),
      if (widget.choosesKind) ...[
        const SizedBox(height: 16),
        DropdownButtonFormField<YearlyDayKind>(
          key: const Key('birthday kind'),
          initialValue: _kind,
          isExpanded: true,
          decoration: InputDecoration(labelText: l.yearlyDayKind),
          items: [
            for (final kind in YearlyDayKind.values)
              DropdownMenuItem(
                value: kind,
                child: Text(yearlyDayName(l, kind) ?? l.yearlyDayBirthday),
              ),
          ],
          onChanged: _setKind,
        ),
      ],
      const SizedBox(height: 8),
      ListTile(
        key: const Key('birthday date'),
        contentPadding: EdgeInsets.zero,
        leading: Icon(yearlyDayIcon(_kind)),
        title: Text(_ofBirthday ? l.birthdayDate : l.yearlyDayDate),
        subtitle: Text(
          birthDate == null
              ? (_showFault ? l.birthdayDateMissing : l.birthdayDatePick)
              : (_yearUnknown
                        ? DateFormat.MMMMd(l.localeName)
                        : DateFormat.yMMMMd(l.localeName))
                    .format(birthDate),
          style: _showFault && birthDate == null
              ? TextStyle(color: scheme.error)
              : null,
        ),
        onTap: _pickDate,
      ),
      if (birthDate != null)
        SwitchListTile(
          key: const Key('birthday year unknown'),
          contentPadding: EdgeInsets.zero,
          title: Text(l.birthdayYearUnknown),
          value: _yearUnknown,
          onChanged: (value) => setState(() => _yearUnknown = value),
        ),
    ];
  }

  /// The name day.
  List<Widget> _nameDayFields({required DateFormat months}) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;
    return [
      const SizedBox(height: 8),
      Text(l.birthdayNameDay, style: theme.textTheme.titleSmall),
      const SizedBox(height: 4),
      Row(
        children: [
          Expanded(
            flex: 3,
            child: DropdownButtonFormField<int>(
              key: const Key('birthday name day month'),
              initialValue: _nameMonth,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.birthdayNameDayMonth),
              items: [
                for (var month = 1; month <= 12; month++)
                  DropdownMenuItem(
                    value: month,
                    child: Text(months.format(DateTime(birthdayNoYear, month))),
                  ),
              ],
              onChanged: (month) => setState(() {
                _nameMonth = month;
                final day = _nameDay;
                if (month != null && day != null && day > _daysOf(month)) {
                  _nameDay = _daysOf(month);
                }
              }),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: DropdownButtonFormField<int>(
              // A new list of days for every month.
              key: Key('birthday name day day $_nameMonth'),
              initialValue: _nameDay,
              isExpanded: true,
              decoration: InputDecoration(labelText: l.birthdayNameDayDay),
              items: [
                for (var day = 1; day <= _daysOf(_nameMonth ?? 1); day++)
                  DropdownMenuItem(value: day, child: Text('$day')),
              ],
              onChanged: (day) => setState(() => _nameDay = day),
            ),
          ),
          if (_nameMonth != null || _nameDay != null)
            IconButton(
              tooltip: l.birthdayNameDayClear,
              icon: const Icon(Icons.clear),
              onPressed: () => setState(() {
                _nameMonth = null;
                _nameDay = null;
              }),
            ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          _showFault && _nameDayIncomplete
              ? l.birthdayNameDayIncomplete
              : l.birthdayNameDayHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: _showFault && _nameDayIncomplete
                ? scheme.error
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
    ];
  }

  /// Whom the day concerns; nobody chosen means everybody.
  List<Widget> _peopleFields() {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final members = ref.watch(membersProvider).value ?? const <MemberRow>[];
    final people = [
      ...members,
      // Named before, and no longer among the members.
      for (final person in widget.people)
        if (!members.any((member) => member.id == person.id))
          MemberRow(
            id: person.id,
            displayName: person.name,
            avatarColor: person.color,
          ),
    ];
    if (people.isEmpty) return const [];
    return [
      const SizedBox(height: 16),
      Text(l.yearlyDayPeople, style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final member in people)
            FilterChip(
              avatar: MemberAvatar(member: member, radius: 10),
              showCheckmark: false,
              label: Text(member.displayName),
              selected: _personIds.contains(member.id),
              onSelected: (selected) => setState(
                () => _personIds = [
                  for (final id in _personIds)
                    if (id != member.id) id,
                  if (selected) member.id,
                ],
              ),
            ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          _ofBirthday ? l.birthdayPeopleHint : l.yearlyDayPeopleHint,
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
      ),
    ];
  }

  /// When the household is reminded, the contact the birthday belongs to, and the notes.
  List<Widget> _reminderContactNotes({required BirthdayDraft draft}) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;
    return [
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        key: const Key('birthday reminder'),
        initialValue: _offset,
        isExpanded: true,
        decoration: InputDecoration(labelText: l.birthdayReminder),
        items: [
          for (final choice in _choices)
            DropdownMenuItem(
              value: choice,
              child: Text(birthdayReminderLabel(l, choice)),
            ),
        ],
        onChanged: (offset) => setState(() => _offset = offset ?? _offset),
      ),
      if (_offset == 'custom') ...[
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const Key('birthday reminder amount'),
                controller: _amount,
                onChanged: (_) => setState(() {}),
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(3),
                ],
                decoration: InputDecoration(
                  labelText: l.birthdayReminderAmount,
                  errorText: _showFault && draft.amountInvalid
                      ? l.birthdayReminderAmountInvalid(
                          birthdayReminderAmountMax,
                        )
                      : null,
                  errorMaxLines: 3,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                key: const Key('birthday reminder unit'),
                initialValue: _unit,
                isExpanded: true,
                decoration: InputDecoration(labelText: l.birthdayReminderUnit),
                items: [
                  for (final (unit, label) in [
                    ('minutes', l.birthdayReminderMinutes),
                    ('hours', l.birthdayReminderHours),
                    ('days', l.birthdayReminderDays),
                    ('weeks', l.birthdayReminderWeeks),
                  ])
                    DropdownMenuItem(value: unit, child: Text(label)),
                ],
                onChanged: (unit) => setState(() => _unit = unit ?? _unit),
              ),
            ),
          ],
        ),
      ],
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          _ofBirthday ? l.birthdayReminderTime : l.yearlyDayReminderTime,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
      if (_contacts case final contacts?) ...[
        const SizedBox(height: 16),
        DropdownButtonFormField<int?>(
          // A new list of contacts for every kind.
          key: Key('birthday contact${_ofBirthday ? '' : ' shared'}'),
          initialValue: _contact,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: l.birthdayContactLink,
            helperText: _ofBirthday
                ? l.birthdayContactHint
                : l.yearlyDayContactHint,
            helperMaxLines: 3,
          ),
          items: [
            DropdownMenuItem(value: null, child: Text(l.birthdayContactNone)),
            for (final contact in contacts)
              DropdownMenuItem(
                value: contact.id,
                child: Text(contact.fullName, overflow: TextOverflow.ellipsis),
              ),
            // The linked contact, where the device holds no row of it.
            if (widget.initial.contactId case final linked?
                when !contacts.any((c) => c.id == linked))
              DropdownMenuItem(
                value: linked,
                child: Text(widget.linkedName ?? l.birthdayContact),
              ),
          ],
          onChanged: (contact) => setState(() => _contact = contact),
        ),
      ],
      const SizedBox(height: 16),
      TextField(
        key: const Key('birthday notes'),
        controller: _notes,
        onChanged: (_) => setState(() {}),
        textCapitalization: TextCapitalization.sentences,
        keyboardType: TextInputType.multiline,
        minLines: 3,
        maxLines: null,
        inputFormatters: [LengthLimitingTextInputFormatter(_notesMax)],
        decoration: InputDecoration(
          labelText: l.birthdayNotes,
          hintText: _ofBirthday ? l.birthdayNotesHint : null,
          alignLabelWithHint: true,
        ),
      ),
    ];
  }
}
