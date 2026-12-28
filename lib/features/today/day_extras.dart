import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../../core/providers.dart' show isDisplayProvider;
import '../housekeeping/housekeeping_screen.dart'
    show presentHousekeepersProvider;
import '../pantry/pantry_providers.dart' show pantryTodayItemsProvider;
import 'today_screen.dart' show dayNotesProvider;

/// A household help who is in the house.
typedef HelpInHouse = ({String? name, DateTime? since});

/// What runs out today and who is in the house, for "Today" and the wall.
class DayExtras {
  const DayExtras({
    this.expiring = const [],
    this.expiringMore = 0,
    this.helpers = const [],
  });

  /// The names of the products running out today.
  final List<String> expiring;

  /// How many more run out today than [expiring] names.
  final int expiringMore;
  final List<HelpInHouse> helpers;
}

/// A member reads both out of the pantry and the household help the
/// device holds. A paired display may read neither module; it takes what
/// the overview of the server names for the wall (#1903), and only on the
/// day it was read for.
DayExtras dayExtrasOf(WidgetRef ref, String today) {
  if (ref.watch(isDisplayProvider)) {
    final wall = ref.watch(dayNotesProvider).value?.wall;
    if (wall == null || wall.day != today) return const DayExtras();
    return DayExtras(
      expiring: wall.expiring,
      expiringMore: wall.expiringCount - wall.expiring.length,
      helpers: [
        if (wall.helpPresent)
          (name: wall.helpName, since: DateTime.tryParse(wall.helpSince ?? '')),
      ],
    );
  }
  return DayExtras(
    expiring: [
      for (final item in ref.watch(pantryTodayItemsProvider)) item.name,
    ],
    helpers: [
      for (final worker in ref.watch(presentHousekeepersProvider))
        (name: worker.name, since: worker.current?.checkIn),
    ],
  );
}

/// The names, and "+2 more" where the server named fewer than there are.
String expiringTitle(AppLocalizations l, DayExtras extras) {
  final names = extras.expiring.join(', ');
  return extras.expiringMore > 0
      ? '$names ${l.pantryExpiringMore(extras.expiringMore)}'
      : names;
}
