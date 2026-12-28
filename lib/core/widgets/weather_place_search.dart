import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../account/own_account.dart';
import '../account/weather_location.dart';
import 'common.dart';

/// The search for a place by name, for the pages that set where the
/// weather is shown for: the field, what the search has to say and the
/// places it found.
mixin WeatherPlaceSearching<W extends ConsumerStatefulWidget>
    on ConsumerState<W> {
  final placeName = TextEditingController();
  List<WeatherPlace> found = const [];

  /// What the last search has to say instead of places.
  String? searchNote;
  bool searching = false;

  WeatherLocationService get placeService;

  /// Why the server did not answer the search, in the words of the page.
  String placeErrorText(AccountException e);

  @override
  void dispose() {
    placeName.dispose();
    super.dispose();
  }

  /// Drops what the last search found; for use inside `setState`.
  void forgetSearch() {
    found = const [];
    searchNote = null;
  }

  Future<void> searchPlaces() async {
    final l = context.l10n;
    FocusScope.of(context).unfocus();
    setState(() {
      searching = true;
      searchNote = null;
    });
    String? note;
    var places = const <WeatherPlace>[];
    try {
      places = await placeService.search(placeName.text, l.localeName);
      if (places.isEmpty) note = l.weatherPlaceNotFound;
    } on WeatherSearchException catch (e) {
      note = switch (e.failure) {
        WeatherSearchFailure.tooShort => l.weatherPlaceTooShort,
        WeatherSearchFailure.unavailable => l.weatherPlaceUnavailable,
      };
    } on AccountException catch (e) {
      if (mounted) note = placeErrorText(e);
    }
    if (!mounted) return;
    setState(() {
      searching = false;
      found = places;
      searchNote = note;
    });
  }

  /// The field with its search button, then what the search brought:
  /// [chosen] marks a place, [onTap] takes one.
  List<Widget> placeSearch(
    BuildContext context, {
    String? helperText,
    required bool Function(WeatherPlace place) chosen,
    required void Function(WeatherPlace place) onTap,
  }) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return [
      TextField(
        controller: placeName,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          labelText: l.weatherPlaceLabel,
          hintText: l.weatherPlacePlaceholder,
          helperText: helperText,
          helperMaxLines: 3,
          suffixIcon: IconButton(
            tooltip: l.weatherPlaceSearch,
            icon: const Icon(Icons.search),
            onPressed: searching ? null : searchPlaces,
          ),
        ),
        onSubmitted: (_) => searchPlaces(),
      ),
      if (searching)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      if (searchNote case final note?)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            note,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
      for (final place in found)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(place.name),
          subtitle: place.where.isEmpty ? null : Text(place.where),
          trailing: chosen(place) ? const Icon(Icons.check) : null,
          onTap: () => onTap(place),
        ),
    ];
  }
}
