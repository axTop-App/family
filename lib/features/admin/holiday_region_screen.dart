import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/account/holiday_setup.dart';
import '../../core/account/own_account.dart';
import '../../core/admin/admin_unlock.dart';
import '../../core/widgets/color_dots.dart';
import '../../core/widgets/common.dart';
import 'account_action.dart';
import 'holiday_place_fields.dart';

/// Chooses a further region with holidays and its colour, or changes
/// [region]; answers it. Nothing is sent: the page behind saves.
class HolidayRegionScreen extends ConsumerStatefulWidget {
  const HolidayRegionScreen({
    super.key,
    required this.setup,
    required this.book,
    this.region,
  });

  /// The choice so far, with the places that are taken.
  final HolidaySetup setup;
  final HolidayPlaceBook book;
  final HolidayRegion? region;

  @override
  ConsumerState<HolidayRegionScreen> createState() =>
      _HolidayRegionScreenState();
}

class _HolidayRegionScreenState extends ConsumerState<HolidayRegionScreen> {
  late String? _country = widget.region?.country;
  late String? _subdivision = widget.region?.subdivision;
  late String? _group = widget.region?.group;
  late String _color = widget.region?.color ?? freeHolidayColor(widget.setup);
  String? _error;

  Future<void> _choose(
    String? country,
    String? subdivision,
    String? group,
  ) async {
    setState(() {
      _country = country;
      _subdivision = subdivision;
      _group = group;
      _error = null;
    });
    if (widget.book.knows(country, subdivision)) return;
    try {
      await widget.book.load(country, subdivision);
      if (mounted) setState(() {});
    } on AccountException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = accountErrorText(
          context.l10n,
          e,
          ref.read(adminUnlockProvider).stage,
        ),
      );
    }
  }

  void _done() {
    final l = context.l10n;
    final country = _country;
    if (country == null) {
      setState(() => _error = l.holidayCountryRequired);
      return;
    }
    if (widget.setup.holds(country, _subdivision, _group, but: widget.region)) {
      setState(() => _error = l.holidayExtraDuplicate);
      return;
    }
    Navigator.of(context).pop(
      HolidayRegion(
        country: country,
        subdivision: _subdivision,
        group: _group,
        color: _color,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.region == null
              ? l.holidayExtraAddTitle
              : l.holidayExtraEditTitle,
        ),
        actions: [TextButton(onPressed: _done, child: Text(l.taskRepeatApply))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          HolidayPlaceFields(
            book: widget.book,
            country: _country,
            subdivision: _subdivision,
            group: _group,
            noCountry: l.holidayExtraCountryNone,
            onChanged: (country, subdivision, group) =>
                unawaited(_choose(country, subdivision, group)),
          ),
          const SizedBox(height: 24),
          Text(l.holidayColor, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          ColorDots(
            tones: ownColors,
            chosen: _color,
            label: l.holidayColor,
            onChosen: (tone) => setState(() => _color = tone),
          ),
          if (_error case final error?) ...[
            const SizedBox(height: 16),
            Text(error, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ],
      ),
    );
  }
}

/// The first colour none of the places of [setup] has yet.
String freeHolidayColor(HolidaySetup setup) {
  final taken = {
    setup.publicColor.toLowerCase(),
    setup.schoolColor.toLowerCase(),
    for (final region in setup.extra ?? const <HolidayRegion>[])
      region.color.toLowerCase(),
  };
  return ownColors
          .where((tone) => !taken.contains(tone.toLowerCase()))
          .firstOrNull ??
      ownColors.first;
}
