import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/inventory/inventory_photos.dart' show photoBytesOf;
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../core/widgets/square_photo_flow.dart';
import '../documents/documents_providers.dart';
import 'account_action.dart';

/// Gets a square picture for the account: the finished picture as the
/// server takes it, or `null` where there is none to take over. Says by
/// itself what went wrong.
typedef PickProfilePicture = Future<String?> Function(
  BuildContext context,
  PhotoFrom from,
);

/// The own profile: picture, name, colour, phone, e-mail and birthday,
/// read and changed with the sign-in of the administration.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key, this.pickPicture});

  /// Where the picture comes from; the camera or the chooser of the
  /// system, unless a test says otherwise.
  final PickProfilePicture? pickPicture;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();

  /// The profile as the server holds it; `null` until it is read.
  OwnProfile? _before;
  String _color = ownColors.first;

  /// The picture as a data URL; `null` for none.
  String? _picture;
  DateTime? _birthday;
  bool _yearUnknown = false;

  bool _loading = true;
  bool _saving = false;
  bool _picking = false;
  bool _fetching = false;
  bool _closing = false;
  bool _nameMissing = false;
  String? _error;

  /// What went wrong with fetching the picture: said beside the picture.
  String? _pictureError;

  /// Saving or fetching: the page waits for the server.
  bool get _busy => _saving || _fetching;

  @override
  void initState() {
    super.initState();
    scheduleMicrotask(_load);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  String _said(AccountException e) => accountErrorText(
    context.l10n,
    e,
    ref.read(adminUnlockProvider).stage,
    host: _before?.gravatar?.host,
  );

  Future<void> _load() async {
    if (!mounted) return;
    final l = context.l10n;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await withAdministration(
        ref,
        l,
        () => ref.read(ownAccountProvider).read(),
      );
      if (!mounted) return;
      setState(() {
        _before = profile;
        _name.text = profile.displayName;
        _phone.text = profile.phone ?? '';
        _email.text = profile.email ?? '';
        _color = profile.avatarColor;
        _picture = profile.avatarData;
        _birthday = profile.birthDate;
        _yearUnknown = profile.birthYearUnknown;
        _loading = false;
      });
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _said(e);
      });
    }
  }

  OwnProfileDraft get _draft => OwnProfileDraft(
    displayName: _name.text,
    avatarColor: _color,
    avatarData: _picture,
    phone: _phone.text,
    email: _email.text,
    birthDate: _birthday,
    birthYearUnknown: _birthday != null && _yearUnknown,
  );

  bool get _dirty {
    final before = _before;
    return before != null && _draft.changes(before).isNotEmpty;
  }

  Future<void> _save() async {
    final before = _before;
    if (before == null || _busy) return;
    if (_name.text.trim().isEmpty) {
      setState(() => _nameMissing = true);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final draft = _draft;
    setState(() {
      _saving = true;
      _error = null;
      _pictureError = null;
    });
    try {
      await withAdministration(
        ref,
        l,
        () => ref.read(ownAccountProvider).save(before, draft),
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _closing = true;
      });
      messenger.showSnackBar(SnackBar(content: Text(l.profileSaved)));
      if (navigator.canPop()) navigator.pop();
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _said(e);
      });
    }
  }

  Future<void> _pickPicture(PhotoFrom from) async {
    if (_picking || _busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _picking = true;
      _pictureError = null;
    });
    String? picture;
    try {
      picture = await (widget.pickPicture ?? _pickFromDevice)(context, from);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    // Given up or failed: the picture that was there stays.
    if (picture != null && mounted) setState(() => _picture = picture);
  }

  Future<String?> _pickFromDevice(BuildContext context, PhotoFrom from) =>
      pickSquarePhoto(
        context,
        source: ref.read(documentSourceProvider),
        encoder: ref.read(jpegEncoderProvider),
        from: from,
      );

  /// The server fetches the picture for the saved address and keeps it at
  /// once; what else was entered stays as it is.
  Future<void> _fetchGravatar() async {
    final before = _before;
    if (before == null || before.email == null || _busy || _picking) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _fetching = true;
      _pictureError = null;
    });
    try {
      final after = await withAdministration(
        ref,
        l,
        () => ref.read(ownAccountProvider).importGravatar(before),
      );
      if (!mounted) return;
      setState(() {
        _fetching = false;
        _before = after;
        _picture = after.avatarData;
      });
      messenger.showSnackBar(SnackBar(content: Text(l.profileGravatarDone)));
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(() {
        _fetching = false;
        _pictureError = _said(e);
      });
    }
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final navigator = Navigator.of(context);
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    if (navigator.canPop()) navigator.pop();
  }

  Future<void> _pickBirthday() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final now = DateTime.now();
    final held = _birthday;
    // Without its year the day lies in the year the server keeps for it.
    final shown = held == null
        ? DateTime(now.year - 30)
        : DateTime(held.year, held.month, held.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: shown.isAfter(now) ? now : shown,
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

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return FormGuard(
      // While saving the form stays: what the server answers belongs to it.
      canPop: !_busy && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l.adminMyProfile)),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _before == null
            ? _unread()
            : _form(_before!),
      ),
    );
  }

  /// The profile could not be read: why, and a way to try again.
  Widget _unread() {
    final l = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error ?? l.accountErrorRefused, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.tonal(onPressed: _load, child: Text(l.retry)),
          ],
        ),
      ),
    );
  }

  Widget _form(OwnProfile before) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final birthday = _birthday;
    final name = _name.text.trim();
    // A colour from elsewhere stays to choose beside those of the app.
    final tones = [
      ...ownColors,
      if (!ownColors.any(
        (c) => c.toLowerCase() == before.avatarColor.toLowerCase(),
      ))
        before.avatarColor,
    ];
    final pictureBytes = photoBytesOf(_picture);
    final gravatar = before.gravatar;
    final email = before.email;
    final busy = _busy || _picking;
    final initial = ExcludeSemantics(
      child: CircleAvatar(
        radius: 42,
        backgroundColor: parseHexColor(_color),
        foregroundColor: inkOn(parseHexColor(_color)),
        child: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: const TextStyle(fontSize: 32),
        ),
      ),
    );
    return AbsorbPointer(
      absorbing: _busy,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          ..._pictureFields(
            busy: busy,
            gravatar: gravatar,
            initial: initial,
            muted: muted,
            pictureBytes: pictureBytes,
            email: email,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            onChanged: (_) => setState(() => _nameMissing = false),
            textCapitalization: TextCapitalization.words,
            inputFormatters: [LengthLimitingTextInputFormatter(ownNameMax)],
            decoration: InputDecoration(
              labelText: l.profileName,
              errorText: _nameMissing ? l.profileNameMissing : null,
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.profileUsername),
            subtitle: Text('@${before.username}\n${l.profileUsernameHint}'),
            isThreeLine: true,
          ),
          Text(l.profileColor, style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final (index, tone) in tones.indexed)
                Semantics(
                  label: l.profileColorNumber(index + 1),
                  selected: tone.toLowerCase() == _color.toLowerCase(),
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
                          color: tone.toLowerCase() == _color.toLowerCase()
                              ? scheme.onSurface
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: parseHexColor(tone),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          ..._contactAndBirthday(birthday: birthday, muted: muted),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy || _picking || !_dirty ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l.save),
          ),
        ],
      ),
    );
  }

  /// The picture and where it may come from.
  List<Widget> _pictureFields({
    required bool busy,
    required GravatarOffer? gravatar,
    required ExcludeSemantics initial,
    required TextStyle? muted,
    required Uint8List? pictureBytes,
    required String? email,
  }) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return [
      Row(
        children: [
          SizedBox(
            key: const Key('profile-picture'),
            width: 84,
            height: 84,
            child: pictureBytes == null
                ? initial
                : ClipOval(
                    child: Image.memory(
                      pictureBytes,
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
                  onPressed: busy ? null : () => _pickPicture(PhotoFrom.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(l.documentTakePhoto),
                ),
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => _pickPicture(PhotoFrom.gallery),
                  icon: const Icon(Icons.image_outlined),
                  label: Text(l.inventoryPhotoPick),
                ),
                if (_picture != null)
                  TextButton.icon(
                    onPressed: busy
                        ? null
                        : () => setState(() {
                            _picture = null;
                            _pictureError = null;
                          }),
                    icon: const Icon(Icons.delete_outline),
                    label: Text(l.profilePictureRemove),
                  ),
                if (gravatar != null)
                  TextButton.icon(
                    onPressed: busy || email == null ? null : _fetchGravatar,
                    icon: _fetching
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.cloud_download_outlined),
                    label: Text(
                      _fetching
                          ? l.profileGravatarFetching
                          : l.profileGravatarUse,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      if (gravatar != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(switch ((gravatar.host, email)) {
            (_, null) => l.profileGravatarNeedsEmail,
            (final host?, final email?) => l.profileGravatarHint(host, email),
            (null, final email?) => l.profileGravatarHintUnnamed(email),
          }, style: muted),
        ),
      if (_pictureError case final error?)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Semantics(
            liveRegion: true,
            child: Text(error, style: TextStyle(color: scheme.error)),
          ),
        ),
    ];
  }

  /// Phone, e-mail and birthday.
  List<Widget> _contactAndBirthday({
    required DateTime? birthday,
    required TextStyle? muted,
  }) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return [
      const SizedBox(height: 16),
      TextField(
        controller: _phone,
        onChanged: (_) => setState(() {}),
        keyboardType: TextInputType.phone,
        inputFormatters: [LengthLimitingTextInputFormatter(ownPhoneMax)],
        decoration: InputDecoration(labelText: l.profilePhone),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _email,
        onChanged: (_) => setState(() {}),
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        inputFormatters: [LengthLimitingTextInputFormatter(ownEmailMax)],
        decoration: InputDecoration(labelText: l.profileEmail),
      ),
      const SizedBox(height: 8),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.cake_outlined),
        title: Text(l.contactBirthday),
        subtitle: Text(
          birthday == null
              ? l.contactBirthdayNone
              : (_yearUnknown
                        ? DateFormat.MMMMd(l.localeName)
                        : DateFormat.yMMMMd(l.localeName))
                    .format(birthday),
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
          onChanged: (value) => setState(() => _yearUnknown = value),
        ),
      const SizedBox(height: 8),
      Text(l.profileFollows, style: muted),
      if (_error case final error?) ...[
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Text(error, style: TextStyle(color: scheme.error)),
        ),
      ],
    ];
  }
}
