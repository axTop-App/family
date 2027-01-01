import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/budget/budget_draft.dart' show budgetCentsOf;
import '../../core/housekeeping/housekeeper_draft.dart';
import '../../core/housekeeping/housekeeping.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/widgets/color_dots.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../core/widgets/person_picture_row.dart';
import '../../core/widgets/square_photo_flow.dart';
import '../admin/account_action.dart' show adminErrorText;
import '../admin/profile_screen.dart' show PickProfilePicture;
import '../documents/documents_providers.dart';
import 'housekeeping_screen.dart';

/// "Haushaltshilfe hinzufügen", or "Haushaltshilfe bearbeiten" for
/// [worker], as the form of the web app has it. Saved with the
/// administration; answers what to say afterwards.
class HousekeeperFormScreen extends ConsumerStatefulWidget {
  const HousekeeperFormScreen({super.key, this.worker, this.pickPicture});

  final Housekeeper? worker;

  /// Where a picture comes from; the camera or the chooser of the system,
  /// unless a test says otherwise.
  final PickProfilePicture? pickPicture;

  @override
  ConsumerState<HousekeeperFormScreen> createState() =>
      _HousekeeperFormScreenState();
}

class _HousekeeperFormScreenState extends ConsumerState<HousekeeperFormScreen> {
  late final HousekeeperDraft _start = switch (widget.worker) {
    final worker? => HousekeeperDraft.of(worker),
    null => const HousekeeperDraft(),
  };
  late HousekeeperDraft _draft = _start;
  late final _name = TextEditingController(text: _start.name);
  late final _username = TextEditingController(text: _start.username);
  late final _dailyRate = TextEditingController(text: _shown(_start.dailyRate));
  late final _hourlyRate = TextEditingController(
    text: _shown(_start.hourlyRate),
  );
  late final _phone = TextEditingController(text: _start.phone);
  late final _email = TextEditingController(text: _start.email);
  late final _notes = TextEditingController(text: _start.notes);

  String? _nameError;
  String? _usernameError;
  String? _rateError;
  bool _saving = false;
  bool _closing = false;
  bool _picking = false;

  bool get _new => widget.worker == null;

  /// What a rate field shows: the amount in the way of the language, with
  /// two places, without a currency.
  String _shown(num amount) => NumberFormat.decimalPatternDigits(
    locale: context.l10n.localeName,
    decimalDigits: 2,
  ).format(amount).replaceAll(RegExp(r'[^\d,.]'), '');

  @override
  void dispose() {
    for (final field in [
      _name,
      _username,
      _dailyRate,
      _hourlyRate,
      _phone,
      _email,
      _notes,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  /// The rate fields count as changed when what they hold is no longer
  /// what they showed.
  bool get _dirty =>
      _draft != _start ||
      _dailyRate.text != _shown(_start.dailyRate) ||
      _hourlyRate.text != _shown(_start.hourlyRate);

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _pickPicture(PhotoFrom from) async {
    if (_picking || _saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _picking = true);
    String? picture;
    try {
      picture = await (widget.pickPicture ?? _pickFromDevice)(context, from);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    // Given up or failed: the picture that was there stays.
    if (picture case final chosen? when mounted) {
      setState(() => _draft = _draft.copyWith(picture: () => chosen));
    }
  }

  Future<String?> _pickFromDevice(BuildContext context, PhotoFrom from) =>
      pickSquarePhoto(
        context,
        source: ref.read(documentSourceProvider),
        encoder: ref.read(jpegEncoderProvider),
        from: from,
      );

  /// What does not fit before anything is sent, per field. Only the rate
  /// of the chosen kind counts; the other goes as it was saved, as in the
  /// web app.
  HousekeeperDraft? _checked() {
    final l = context.l10n;
    final hourly = _draft.hourly;
    final cents = budgetCentsOf(hourly ? _hourlyRate.text : _dailyRate.text);
    setState(() {
      _nameError = _draft.nameMissing ? l.membersNameMissing : null;
      _usernameError = _draft.usernameInvalid ? l.membersUsernameInvalid : null;
      _rateError = cents == null ? l.housekeepingAmountInvalid : null;
    });
    if (_nameError != null || _usernameError != null || cents == null) {
      return null;
    }
    return hourly
        ? _draft.copyWith(hourlyRate: cents / 100, dailyRate: _start.dailyRate)
        : _draft.copyWith(
            dailyRate: cents / 100,
            hourlyRate: _start.hourlyRate,
          );
  }

  Future<void> _save() async {
    if (_saving) return;
    final draft = _checked();
    if (draft == null) return;
    final l = context.l10n;
    final writer = ref.read(housekeepingWriterProvider);
    if (writer == null) return;
    setState(() => _saving = true);
    try {
      final problem = await writer.saveWorker(draft, id: widget.worker?.id);
      if (!mounted) return;
      switch (problem) {
        case null:
          ref.read(accountSyncProvider)();
          setState(() => _closing = true);
          Navigator.of(context).pop(l.housekeepingWorkerSaved);
        case WorkerProblem.usernameInvalid:
          setState(() => _usernameError = l.membersUsernameInvalid);
        case WorkerProblem.usernameTaken:
          setState(() => _usernameError = l.membersUsernameTaken);
        case WorkerProblem.gone:
          setState(() => _closing = true);
          Navigator.of(context).pop(l.housekeepingFailGone);
        case WorkerProblem.invalid:
          _say(l.housekeepingFailInvalid);
      }
    } on AccountException catch (e) {
      if (mounted) {
        _say(
          adminErrorText(
            l,
            e,
            ref.read(adminUnlockProvider).stage,
            signedOut: l.housekeepingSettledNeedsAdmin,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
    Navigator.of(context).pop();
  }

  Future<void> _chooseBirthday() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final now = DateTime.now();
    final held = _draft.birthDate;
    final chosen = await showDatePicker(
      context: context,
      initialDate: held == null
          ? DateTime(now.year - 30)
          : DateTime(
              _draft.yearUnknown ? now.year : held.year,
              held.month,
              held.day,
            ),
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year, 12, 31),
      initialDatePickerMode: held == null
          ? DatePickerMode.year
          : DatePickerMode.day,
    );
    if (chosen == null || !mounted) return;
    setState(() => _draft = _draft.copyWith(birthDate: () => chosen));
  }

  Widget _pictureRow(BuildContext context) => PersonPictureRow(
    pictureKey: const Key('housekeeper picture'),
    picture: _draft.picture,
    name: _draft.name.trim(),
    color: _draft.avatarColor,
    busy: _picking || _saving,
    onPick: _pickPicture,
    onRemove: () =>
        setState(() => _draft = _draft.copyWith(picture: () => null)),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final birthday = _draft.birthDate;
    final hourly = _draft.hourly;
    return FormGuard(
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _new ? l.housekeepingAddWorker : l.housekeepingEditWorker,
          ),
          actions: [
            TextButton(
              key: const Key('housekeeper save'),
              onPressed: _saving ? null : _save,
              child: Text(_new ? l.add : l.save),
            ),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _pictureRow(context),
              const SizedBox(height: 16),
              TextField(
                key: const Key('housekeeper name'),
                controller: _name,
                maxLength: 128,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: l.housekeepingWorkerName,
                  errorText: _nameError,
                  counterText: '',
                ),
                onChanged: (text) => setState(() {
                  _draft = _draft.copyWith(name: text);
                  _nameError = null;
                }),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('housekeeper username'),
                controller: _username,
                maxLength: 64,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: l.housekeepingWorkerUsername,
                  helperText: l.housekeepingWorkerUsernameHint,
                  helperMaxLines: 3,
                  errorText: _usernameError,
                  errorMaxLines: 3,
                  counterText: '',
                ),
                onChanged: (text) => setState(() {
                  _draft = _draft.copyWith(username: text);
                  _usernameError = null;
                }),
              ),
              const SizedBox(height: 16),
              Text(
                l.housekeepingBilling,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                key: const Key('housekeeper rate type'),
                segments: [
                  ButtonSegment(
                    value: 'daily',
                    label: Text(l.housekeepingDailyRate),
                  ),
                  ButtonSegment(
                    value: 'hourly',
                    label: Text(l.housekeepingHourlyRate),
                  ),
                ],
                selected: {_draft.rateType},
                onSelectionChanged: (chosen) => setState(() {
                  _draft = _draft.copyWith(rateType: chosen.single);
                  _rateError = null;
                }),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('housekeeper rate'),
                controller: hourly ? _hourlyRate : _dailyRate,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: hourly
                      ? l.housekeepingHourlyRate
                      : l.housekeepingDailyRate,
                  errorText: _rateError,
                ),
                onChanged: (_) => setState(() => _rateError = null),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: const Key('housekeeper schedule'),
                initialValue: _draft.schedule,
                isExpanded: true,
                decoration: InputDecoration(labelText: l.housekeepingSchedule),
                items: [
                  DropdownMenuItem(
                    value: 'daily',
                    child: Text(l.housekeepingScheduleDaily),
                  ),
                  DropdownMenuItem(
                    value: 'twice_monthly',
                    child: Text(l.housekeepingScheduleTwiceMonthly),
                  ),
                  DropdownMenuItem(
                    value: 'monthly',
                    child: Text(l.housekeepingScheduleMonthly),
                  ),
                ],
                onChanged: (chosen) =>
                    setState(() => _draft = _draft.copyWith(schedule: chosen)),
              ),
              const SizedBox(height: 8),
              ExpansionTile(
                key: const Key('housekeeper more'),
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                initiallyExpanded: !_new && _start.hasMore,
                title: Text(l.housekeepingWorkerMore),
                subtitle: Text(l.housekeepingWorkerMoreHint),
                children: [
                  TextField(
                    key: const Key('housekeeper phone'),
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(labelText: l.housekeepingPhone),
                    onChanged: (text) =>
                        setState(() => _draft = _draft.copyWith(phone: text)),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('housekeeper email'),
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: InputDecoration(labelText: l.housekeepingEmail),
                    onChanged: (text) =>
                        setState(() => _draft = _draft.copyWith(email: text)),
                  ),
                  const SizedBox(height: 16),
                  InkWell(
                    key: const Key('housekeeper birthday'),
                    onTap: _chooseBirthday,
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: l.housekeepingWorkerBirthDate,
                        suffixIcon: birthday == null
                            ? const Icon(Icons.event_outlined)
                            : IconButton(
                                tooltip: l.membersBirthdayClear,
                                icon: const Icon(Icons.clear),
                                onPressed: () => setState(
                                  () => _draft = _draft.copyWith(
                                    birthDate: () => null,
                                    yearUnknown: false,
                                  ),
                                ),
                              ),
                      ),
                      child: Text(
                        birthday == null
                            ? l.membersBirthdayNone
                            : _draft.yearUnknown
                            ? DateFormat.MMMMd(l.localeName).format(birthday)
                            : numericDate(birthday, FormatsScope.of(context)),
                      ),
                    ),
                  ),
                  if (birthday != null)
                    SwitchListTile(
                      key: const Key('housekeeper year unknown'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(l.birthdayYearUnknown),
                      value: _draft.yearUnknown,
                      onChanged: (on) => setState(
                        () => _draft = _draft.copyWith(yearUnknown: on),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(l.housekeepingCalendarColor),
                  ),
                  const SizedBox(height: 8),
                  ColorDots(
                    key: const Key('housekeeper calendar color'),
                    tones: ownColors,
                    chosen: _draft.calendarColor,
                    label: l.housekeepingCalendarColor,
                    onChosen: (tone) => setState(
                      () => _draft = _draft.copyWith(calendarColor: tone),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(l.housekeepingProfileColor),
                  ),
                  const SizedBox(height: 8),
                  ColorDots(
                    key: const Key('housekeeper profile color'),
                    tones: ownColors,
                    chosen: _draft.avatarColor,
                    label: l.housekeepingProfileColor,
                    onChosen: (tone) => setState(
                      () => _draft = _draft.copyWith(avatarColor: tone),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('housekeeper notes'),
                    controller: _notes,
                    maxLength: 5000,
                    minLines: 2,
                    maxLines: 6,
                    decoration: InputDecoration(
                      labelText: l.housekeepingNotes,
                      counterText: '',
                    ),
                    onChanged: (text) =>
                        setState(() => _draft = _draft.copyWith(notes: text)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
