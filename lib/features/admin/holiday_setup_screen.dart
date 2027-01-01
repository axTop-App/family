import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/holiday_setup.dart';
import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/look/clock.dart';
import '../../core/widgets/color_dots.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import 'account_action.dart';
import 'holiday_place_fields.dart';
import 'holiday_region_screen.dart';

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
  HolidayPlaceBook? _book;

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
      if (!mounted) return;
      final book = HolidayPlaceBook(_service, context.l10n.localeName);
      await Future.wait([
        book.loadCountries(),
        book.load(setup.country, setup.subdivision),
      ]);
      // One after the other: regions of the same country ask only once.
      for (final region in setup.extra ?? const <HolidayRegion>[]) {
        await book.load(region.country, region.subdivision);
      }
      if (!mounted) return;
      setState(() {
        _saved = _draft = setup;
        _book = book;
      });
    } on AccountException catch (e) {
      if (mounted) setState(() => _failed = _errorText(e));
    }
  }

  /// Whether any of the places has school holidays; the switch counts for
  /// all of them.
  bool _schoolKnown(HolidaySetup setup) =>
      !setup.any || setup.countries.any(_book!.schoolHolidays);

  /// Takes [next]; school holidays go off where no place has any.
  Future<void> _choose(HolidaySetup next) async {
    if (next.showSchool && !_schoolKnown(next)) {
      next = next.copyWith(showSchool: false);
    }
    setState(() => _draft = next);
    final book = _book!;
    if (book.knows(next.country, next.subdivision)) return;
    try {
      await book.load(next.country, next.subdivision);
      if (mounted) setState(() {});
    } on AccountException catch (e) {
      if (mounted) _say(_errorText(e));
    }
  }

  /// Without a region a country shows only the school holidays that count
  /// in all of it; where it has groups only, the group is the region.
  bool _regionMissing(HolidaySetup draft) {
    final book = _book!;
    if (!draft.showSchool ||
        draft.country == null ||
        draft.subdivision != null) {
      return false;
    }
    return book.subdivisionsOf(draft.country).isNotEmpty ||
        (draft.group == null && book.groupsOf(draft.country, null).isNotEmpty);
  }

  Future<void> _region(HolidaySetup draft, [HolidayRegion? region]) async {
    final chosen = await Navigator.of(context).push<HolidayRegion>(
      MaterialPageRoute(
        builder: (_) =>
            HolidayRegionScreen(setup: draft, book: _book!, region: region),
      ),
    );
    if (chosen == null || !mounted) return;
    final extra = draft.extra ?? const <HolidayRegion>[];
    await _choose(
      draft.copyWith(
        extra: region == null
            ? [...extra, chosen]
            : [for (final r in extra) identical(r, region) ? chosen : r],
      ),
    );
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
        !kept.any
            ? l.holidaySetupSavedNone
            : kept.incomplete
            ? l.holidaySyncIncomplete
            : l.holidaySetupSaved,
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
    return FormGuard(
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
                HolidayPlaceFields(
                  book: _book!,
                  country: draft.country,
                  subdivision: draft.subdivision,
                  group: draft.group,
                  noCountry: l.holidayCountryNone,
                  onChanged: (country, subdivision, group) => unawaited(
                    _choose(
                      draft.copyWith(
                        country: () => country,
                        subdivision: () => subdivision,
                        group: () => group,
                      ),
                    ),
                  ),
                ),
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
                        subtitle: !_schoolKnown(draft)
                            ? Text(l.holidaySchoolUnavailable)
                            : _regionMissing(draft)
                            ? Text(l.holidaySchoolRegionHint)
                            : null,
                        value: draft.showSchool,
                        onChanged: _schoolKnown(draft)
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
                if (draft.extra case final extra?)
                  _ExtraRegions(
                    regions: extra,
                    primary: draft.country != null,
                    nameOf: _book!.nameOf,
                    onAdd: () => _region(draft),
                    onEdit: (region) => _region(draft, region),
                    onRemove: (region) => _choose(
                      draft.copyWith(
                        extra: [
                          for (final r in extra)
                            if (!identical(r, region)) r,
                        ],
                      ),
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

/// The further regions beside the first, each with its colour.
class _ExtraRegions extends StatelessWidget {
  const _ExtraRegions({
    required this.regions,
    required this.primary,
    required this.nameOf,
    required this.onAdd,
    required this.onEdit,
    required this.onRemove,
  });

  final List<HolidayRegion> regions;

  /// Whether a first place is chosen above; only then another can follow.
  final bool primary;
  final String Function(HolidayRegion region) nameOf;
  final VoidCallback onAdd;
  final ValueChanged<HolidayRegion> onEdit;
  final ValueChanged<HolidayRegion> onRemove;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final full = regions.length >= holidayExtraRegionsMost;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Text(l.holidayExtraTitle, style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(l.holidayExtraHint, style: muted),
        const SizedBox(height: 8),
        if (regions.isEmpty) Text(l.holidayExtraEmpty, style: muted),
        for (final region in regions)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.circle,
              size: 20,
              color: parseHexColor(
                region.color,
                fallback: theme.colorScheme.primary,
              ),
            ),
            title: Text(nameOf(region)),
            onTap: () => onEdit(region),
            trailing: IconButton(
              tooltip: l.holidayExtraRemove(nameOf(region)),
              icon: const Icon(Icons.close),
              onPressed: () => onRemove(region),
            ),
          ),
        TextButton.icon(
          onPressed: primary && !full ? onAdd : null,
          icon: const Icon(Icons.add),
          label: Text(l.holidayExtraAdd),
        ),
        if (!primary)
          Text(l.holidayExtraPrimaryRequired, style: muted)
        else if (full)
          Text(l.holidayExtraLimit(holidayExtraRegionsMost), style: muted),
      ],
    );
  }
}
