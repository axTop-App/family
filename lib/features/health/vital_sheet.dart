import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/health/health.dart';
import '../../core/health/health_failure.dart';
import '../../core/widgets/common.dart';
import 'health_providers.dart';

/// Somebody a new measurement can be for.
typedef VitalPerson = ({int id, String name});

/// Asks for a measurement and files it: a new one, or what the person
/// changes of [editing]. Closes with `true` once the server took it.
class VitalSheet extends StatefulWidget {
  const VitalSheet({
    super.key,
    required this.now,
    required this.vitals,
    required this.userId,
    required this.save,
    this.persons = const [],
    this.editing,
  });

  /// What the clock of the household shows.
  final DateTime now;

  /// The measurements the device holds, the latest first: those of a
  /// person say which unit a new one of theirs takes.
  final List<Vital> vitals;

  /// Who is signed in.
  final int? userId;

  /// Whom the account cares for: a new measurement can be for one of
  /// them. Empty where it cares for nobody.
  final List<VitalPerson> persons;

  /// The measurement that is changed; `null` for a new one.
  final Vital? editing;

  /// Files the draft; `null` when it went through. For a measurement that
  /// is changed, `before` is what the sheet opened with. `key` names the
  /// try to file a new one, the same for as long as the draft is the same.
  final Future<HealthFailure?> Function(
    VitalDraft draft,
    VitalDraft? before,
    String key,
  )
  save;

  @override
  State<VitalSheet> createState() => _VitalSheetState();
}

class _VitalSheetState extends State<VitalSheet> {
  late final VitalDraft? _before = switch (widget.editing) {
    null => null,
    final vital => VitalDraft.of(vital),
  };
  late final _value = TextEditingController(text: _before?.value ?? '');
  late final _value2 = TextEditingController(text: _before?.value2 ?? '');
  late final _value3 = TextEditingController(text: _before?.value3 ?? '');
  late final _note = TextEditingController(text: _before?.note ?? '');
  final _scroll = ScrollController();
  late var _type = _before?.type ?? enteredVitalTypes.first;

  /// Whose a new measurement is; `null` for the person who is signed in.
  int? _person;
  late var _unit = _before?.unit ?? _usualUnit();
  late DateTime _at = _before?.measuredAt ?? widget.now;

  /// Who may see it; `null` for a new one that takes what its owner set.
  late String? _visibility = _before?.visibility;

  /// What is unusual about the values, once the person was told.
  VitalUnusual? _hint;
  var _busy = false;
  String? _error;

  // Names one try to file a new measurement: the same one sent again
  // after an answer got lost is filed once.
  String _key = const Uuid().v4();
  String? _sent;

  bool get _editing => _before != null;

  @override
  void dispose() {
    _value.dispose();
    _value2.dispose();
    _value3.dispose();
    _note.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The unit the person the measurement is for used last for this kind.
  String _usualUnit() => vitalUnitFor(_type, [
    for (final vital in widget.vitals)
      if (vital.userId == (_person ?? widget.userId)) vital,
  ]);

  Future<void> _pickWhen() async {
    final day = await showDatePicker(
      context: context,
      initialDate: DateTime(_at.year, _at.month, _at.day),
      firstDate: DateTime(widget.now.year - 1),
      lastDate: DateTime(widget.now.year, widget.now.month, widget.now.day),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _at.hour, minute: _at.minute),
    );
    if (time == null || !mounted) return;
    final picked = DateTime.utc(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
    // Nothing is measured in the time to come.
    setState(() => _at = picked.isAfter(widget.now) ? widget.now : picked);
  }

  /// What the sheet holds.
  VitalDraft get _draft => VitalDraft(
    type: _type,
    unit: _unit,
    measuredAt: _at,
    value: _value.text,
    value2: _value2.text,
    value3: _value3.text,
    note: _note.text,
    userId: _editing ? null : _person,
    visibility: _visibility,
  );

  /// A field of the values was left: says what is unusual about them.
  void _judge() {
    if (!mounted) return;
    final found = _draft.unusual;
    if (found != _hint) setState(() => _hint = found);
  }

  /// While the person types, a hint that stands only goes or follows; it
  /// does not come with every digit.
  void _settle() {
    if (_hint != null) _judge();
  }

  Future<void> _save() async {
    if (_busy) return;
    final l = context.l10n;
    final draft = _draft;
    final fault = draft.fault;
    if (fault != null) {
      setState(() => _error = vitalFaultText(l, fault));
      return;
    }
    // Unusual, and the person has not been told yet: the first tap says
    // so, the next one saves. A measurement that stays as it was is not
    // asked about again.
    final unusual = draft.unusual;
    final before = _before;
    if (unusual != null &&
        _hint == null &&
        (before == null || !draft.measuresLike(before))) {
      setState(() {
        _hint = unusual;
        _error = null;
      });
      // The hint makes the sheet longer: the button to save stays in
      // reach above the keyboard.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      });
      return;
    }
    final content = '${draft.toBody()}';
    if (_sent != null && _sent != content) _key = const Uuid().v4();
    _sent = content;
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await widget.save(draft, _before, _key);
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = healthFailureText(l, failure);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final error = _error;
    final hint = _hint;
    final units = vitalUnits(_type);
    const numbers = TextInputType.numberWithOptions(decimal: true);
    Widget number(TextEditingController controller, String label) => Padding(
      padding: const EdgeInsets.only(top: 12),
      // Judged once the field is left, not with every digit.
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (!focused) _judge();
        },
        child: TextField(
          controller: controller,
          enabled: !_busy,
          keyboardType: numbers,
          decoration: InputDecoration(labelText: label),
          onChanged: (_) => _settle(),
          onSubmitted: (_) => _judge(),
        ),
      ),
    );
    return SingleChildScrollView(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _editing ? l.healthVitalEdit : l.healthAddVital,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          // What was measured stays what it is; a wrong kind is deleted.
          if (_editing)
            Text(vitalTypeName(l, _type), style: theme.textTheme.titleMedium)
          else ...[
            if (widget.persons.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DropdownButtonFormField<int?>(
                  initialValue: _person,
                  decoration: InputDecoration(labelText: l.healthMedPerson),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(l.healthMedPersonMe),
                    ),
                    for (final person in widget.persons)
                      DropdownMenuItem(
                        value: person.id,
                        child: Text(person.name),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (person) {
                          setState(() {
                            _person = person;
                            _unit = _usualUnit();
                          });
                          _settle();
                        },
                ),
              ),
            Wrap(
              spacing: 8,
              children: [
                for (final type in enteredVitalTypes)
                  ChoiceChip(
                    label: Text(vitalTypeName(l, type)),
                    selected: type == _type,
                    onSelected: _busy
                        ? null
                        : (_) => setState(() {
                            if (type == _type) return;
                            _type = type;
                            _unit = _usualUnit();
                            // What was typed belongs to the other kind.
                            _value.clear();
                            _value2.clear();
                            _value3.clear();
                            _error = null;
                            _hint = null;
                          }),
                  ),
              ],
            ),
          ],
          if (_type == 'bp') ...[
            number(_value, l.healthVitalSystolic),
            number(_value2, l.healthVitalDiastolic),
            number(_value3, l.healthVitalPulse),
          ] else if (_type == 'sleep')
            Row(
              children: [
                Expanded(child: number(_value, l.healthVitalHours)),
                const SizedBox(width: 12),
                Expanded(child: number(_value2, l.healthVitalMinutes)),
              ],
            )
          else if (_type == 'mood')
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final level in moodLevels)
                    ChoiceChip(
                      label: Text(moodText(l, level)),
                      selected: _value.text == '$level',
                      onSelected: _busy
                          ? null
                          : (_) => setState(() => _value.text = '$level'),
                    ),
                ],
              ),
            )
          else
            number(
              _value,
              _unit.isEmpty ? l.healthVitalPlain : l.healthVitalValue(_unit),
            ),
          // A choice only where there is one, and only among what the app
          // offers: a unit from elsewhere stays as it is.
          if (units.length > 1 && units.contains(_unit))
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: SegmentedButton<String>(
                segments: [
                  for (final unit in units)
                    ButtonSegment(value: unit, label: Text(unit)),
                ],
                selected: {_unit},
                showSelectedIcon: false,
                onSelectionChanged: _busy
                    ? null
                    : (chosen) {
                        setState(() => _unit = chosen.first);
                        _settle();
                      },
              ),
            ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  key: const ValueKey('vital unusual'),
                  hint == VitalUnusual.high
                      ? l.healthVitalUnusualHigh
                      : l.healthVitalUnusualLow,
                  style: TextStyle(color: theme.colorScheme.tertiary),
                ),
              ),
            ),
          // Side by side: with a row of its own for who may see it, the
          // button to save went behind the keyboard.
          Row(
            children: [
              Expanded(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.schedule),
                  title: Text(l.healthVitalWhen),
                  subtitle: Text(vitalWhenText(l, _at, widget.now)),
                  onTap: _busy ? null : _pickWhen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String?>(
                  key: const ValueKey('vital visibility'),
                  initialValue: _visibility,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l.healthMedVisibility),
                  items: [
                    // A new one can take what its owner set for the kind.
                    if (!_editing)
                      DropdownMenuItem(child: Text(l.healthVisibilityAuto)),
                    DropdownMenuItem(
                      value: 'private',
                      child: Text(l.healthVisibilityPrivate),
                    ),
                    DropdownMenuItem(
                      value: 'family',
                      child: Text(l.healthVisibilityFamily),
                    ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _visibility = value),
                ),
              ),
            ],
          ),
          TextField(
            controller: _note,
            enabled: !_busy,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l.healthVitalNote),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: Text(l.cancel),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l.save),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
