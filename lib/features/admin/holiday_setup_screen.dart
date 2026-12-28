import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/holiday_setup.dart';
import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/color_dots.dart';
import '../../core/widgets/common.dart';
import 'account_action.dart';

/// Which public and school holidays the household sees, and in which
/// colours; an admin saves it with the administration.
class HolidaySetupScreen extends ConsumerStatefulWidget {
  const HolidaySetupScreen({super.key});

  @override
  ConsumerState<HolidaySetupScreen> createState() => _HolidaySetupScreenState();
}

class _HolidaySetupScreenState extends ConsumerState<HolidaySetupScreen> {
  HolidaySetup? _saved;
  HolidaySetup? _draft;
  List<HolidayPlace> _countries = const [];
  List<HolidayPlace> _subdivisions = const [];
  List<HolidayPlace> _groups = const [];

  /// Why the page could not load; `null` while it loads or once it did.
  String? _failed;
  bool _saving = false;
  bool _closing = false;

  HolidaySetupService get _service => ref.read(holidaySetupProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  String _errorText(AccountException e) =>
      accountErrorText(context.l10n, e, ref.read(adminUnlockProvider).stage);

  Future<void> _load() async {
    setState(() => _failed = null);
    try {
      final setup = await _service.read();
      final countries = await _service.countries();
      final places = await _places(setup.country, setup.subdivision);
      if (!mounted) return;
      setState(() {
        _saved = _draft = setup;
        _countries = countries;
        _subdivisions = places.$1;
        _groups = places.$2;
      });
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  /// The regions of [country] and the groups of it or of [subdivision].
  Future<(List<HolidayPlace>, List<HolidayPlace>)> _places(
    String? country,
    String? subdivision,
  ) async {
    if (country == null) {
      return (const <HolidayPlace>[], const <HolidayPlace>[]);
    }
    return (
      await _service.subdivisions(country, context.l10n.localeName),
      await _service.groups(country, subdivision),
    );
  }

  bool _schoolKnown(String? country) =>
      _countries
          .where((place) => place.code == country)
          .firstOrNull
          ?.schoolHolidays ??
      true;

  Future<void> _choose(HolidaySetup next, {bool places = false}) async {
    setState(() => _draft = next);
    if (!places) return;
    try {
      final found = await _places(next.country, next.subdivision);
      if (!mounted || _draft != next) return;
      setState(() {
        if (next.subdivision == null) _subdivisions = found.$1;
        _groups = found.$2;
      });
    } on AccountException catch (e) {
      if (mounted) _say(_errorText(e));
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null || _saving) return;
    final l = context.l10n;
    setState(() => _saving = true);
    try {
      final kept = await withAdministration(ref, l, () => _service.save(draft));
      if (!mounted) return;
      setState(() => _saved = _draft = kept);
      _say(
        kept.country == null ? l.holidaySetupSavedNone : l.holidaySetupSaved,
      );
    } on AccountException catch (e) {
      if (mounted) {
        _say(
          adminErrorText(
            l,
            e,
            ref.read(adminUnlockProvider).stage,
            signedOut: l.holidaySetupNeedsAdmin,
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

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final draft = _draft;
    final dirty = draft != null && draft != _saved;
    return PopScope(
      canPop: !_saving && (_closing || !dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.holidaySetupTitle),
          actions: [
            TextButton(
              onPressed: draft == null || _saving ? null : _save,
              child: Text(l.save),
            ),
          ],
        ),
        body: switch ((draft, _failed)) {
          (_, final String failed) => AdminLoadFailed(
            text: failed,
            onRetry: _load,
          ),
          (null, _) => const Center(child: CircularProgressIndicator()),
          (final HolidaySetup draft, _) => AbsorbPointer(
            absorbing: _saving,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Text(l.holidaySetupHint, style: muted),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('country ${draft.country}'),
                  initialValue: draft.country ?? '',
                  isExpanded: true,
                  decoration: InputDecoration(labelText: l.holidayCountry),
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(l.holidayCountryNone),
                    ),
                    for (final country in _countries)
                      DropdownMenuItem(
                        value: country.code,
                        child: Text(country.name),
                      ),
                    // A country the server no longer lists stays as it is.
                    if (draft.country case final code?
                        when !_countries.any((c) => c.code == code))
                      DropdownMenuItem(value: code, child: Text(code)),
                  ],
                  onChanged: (code) {
                    final country = code == null || code.isEmpty ? null : code;
                    if (country == draft.country) return;
                    _subdivisions = const [];
                    _groups = const [];
                    unawaited(
                      _choose(
                        draft.copyWith(
                          country: () => country,
                          subdivision: () => null,
                          group: () => null,
                          showSchool: _schoolKnown(country)
                              ? draft.showSchool
                              : false,
                        ),
                        places: true,
                      ),
                    );
                  },
                ),
                if (draft.country != null && _subdivisions.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    key: ValueKey(
                      'region ${draft.country} ${draft.subdivision}',
                    ),
                    initialValue: draft.subdivision ?? '',
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: l.holidaySubdivision,
                    ),
                    items: [
                      DropdownMenuItem(
                        value: '',
                        child: Text(l.holidaySubdivisionNone),
                      ),
                      for (final region in _subdivisions)
                        DropdownMenuItem(
                          value: region.code,
                          child: Text(region.name),
                        ),
                      if (draft.subdivision case final code?
                          when !_subdivisions.any((s) => s.code == code))
                        DropdownMenuItem(value: code, child: Text(code)),
                    ],
                    onChanged: (code) {
                      final region = code == null || code.isEmpty ? null : code;
                      if (region == draft.subdivision) return;
                      unawaited(
                        _choose(
                          draft.copyWith(
                            subdivision: () => region,
                            group: () => null,
                          ),
                          places: true,
                        ),
                      );
                    },
                  ),
                ],
                if (draft.country != null && _groups.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    key: ValueKey('group ${draft.country} ${draft.group}'),
                    initialValue: draft.group ?? '',
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: l.holidayGroup,
                      helperText: l.holidayGroupHint,
                      helperMaxLines: 3,
                    ),
                    items: [
                      DropdownMenuItem(
                        value: '',
                        child: Text(l.holidayGroupNone),
                      ),
                      for (final group in _groups)
                        DropdownMenuItem(
                          value: group.code,
                          child: Text(group.name),
                        ),
                    ],
                    onChanged: (code) => _choose(
                      draft.copyWith(
                        group: () => code == null || code.isEmpty ? null : code,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: Text(l.holidayShowPublic),
                        value: draft.showPublic,
                        onChanged: (on) =>
                            _choose(draft.copyWith(showPublic: on)),
                      ),
                      if (draft.showPublic)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: ColorDots(
                            tones: ownColors,
                            chosen: draft.publicColor,
                            label: l.holidayColor,
                            onChosen: (tone) =>
                                _choose(draft.copyWith(publicColor: tone)),
                          ),
                        ),
                      SwitchListTile(
                        title: Text(l.holidayShowSchool),
                        subtitle: _schoolKnown(draft.country)
                            ? null
                            : Text(l.holidaySchoolUnavailable),
                        value: draft.showSchool,
                        onChanged: _schoolKnown(draft.country)
                            ? (on) => _choose(draft.copyWith(showSchool: on))
                            : null,
                      ),
                      if (draft.showSchool)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: ColorDots(
                            tones: ownColors,
                            chosen: draft.schoolColor,
                            label: l.holidayColor,
                            onChosen: (tone) =>
                                _choose(draft.copyWith(schoolColor: tone)),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(switch (draft.lastSync) {
                  final at? => l.holidayLastSync(
                    '${numericDate(at, FormatsScope.of(context))}, '
                    '${clockText(at, l.localeName, FormatsScope.of(context))}',
                  ),
                  null => l.holidayNeverSynced,
                }, style: muted),
              ],
            ),
          ),
        },
      ),
    );
  }
}
