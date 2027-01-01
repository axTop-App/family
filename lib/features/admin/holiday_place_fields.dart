import 'package:material_ui/material_ui.dart';

import '../../core/account/holiday_setup.dart';
import '../../core/widgets/common.dart';

/// The fields a place with holidays is chosen with: the country, its region
/// and, where it has them, the group with school holidays of its own. The
/// page loads into [book] what a new choice needs.
class HolidayPlaceFields extends StatelessWidget {
  const HolidayPlaceFields({
    super.key,
    required this.book,
    required this.country,
    required this.subdivision,
    required this.group,
    required this.noCountry,
    required this.onChanged,
  });

  final HolidayPlaceBook book;
  final String? country;
  final String? subdivision;
  final String? group;

  /// What stands where no country is chosen.
  final String noCountry;

  /// A new place; a new country comes without region and group, a new region
  /// without group.
  final void Function(String? country, String? subdivision, String? group)
  onChanged;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final subdivisions = book.subdivisionsOf(country);
    final groups = book.groupsOf(country, subdivision);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PlaceMenu(
          key: ValueKey('country $country'),
          label: l.holidayCountry,
          none: noCountry,
          chosen: country,
          places: book.countries,
          onChosen: (code) => onChanged(code, null, null),
        ),
        if (country != null && subdivisions.isNotEmpty) ...[
          const SizedBox(height: 16),
          _PlaceMenu(
            key: ValueKey('region $country $subdivision'),
            label: l.holidaySubdivision,
            none: l.holidaySubdivisionNone,
            chosen: subdivision,
            places: subdivisions,
            onChosen: (code) => onChanged(country, code, null),
          ),
        ],
        if (country != null && groups.isNotEmpty) ...[
          const SizedBox(height: 16),
          _PlaceMenu(
            key: ValueKey('group $country $group'),
            label: l.holidayGroup,
            hint: l.holidayGroupHint,
            none: l.holidayGroupNone,
            chosen: group,
            places: groups,
            onChosen: (code) => onChanged(country, subdivision, code),
          ),
        ],
      ],
    );
  }
}

class _PlaceMenu extends StatelessWidget {
  const _PlaceMenu({
    super.key,
    required this.label,
    this.hint,
    required this.none,
    required this.chosen,
    required this.places,
    required this.onChosen,
  });

  final String label;
  final String? hint;
  final String none;
  final String? chosen;
  final List<HolidayPlace> places;
  final ValueChanged<String?> onChosen;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    initialValue: chosen ?? '',
    isExpanded: true,
    decoration: InputDecoration(
      labelText: label,
      helperText: hint,
      helperMaxLines: 3,
    ),
    items: [
      DropdownMenuItem(value: '', child: Text(none)),
      for (final place in places)
        DropdownMenuItem(value: place.code, child: Text(place.name)),
      // A place the server no longer lists stays as it is.
      if (chosen case final code? when !places.any((p) => p.code == code))
        DropdownMenuItem(value: code, child: Text(code)),
    ],
    onChanged: (code) {
      final next = code == null || code.isEmpty ? null : code;
      if (next != chosen) onChosen(next);
    },
  );
}
