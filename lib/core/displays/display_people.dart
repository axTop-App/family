import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../areas/area_providers.dart';
import '../members/member_pictures.dart';

/// For whom a wall display may act, as `/displays/people` last said: who
/// may have a task ticked off and who may redeem. Empty on any other
/// device.
class DisplayPeople {
  const DisplayPeople({this.tickOff = const {}, this.redeem = const {}});

  final Set<int> tickOff;
  final Set<int> redeem;
}

final displayPeopleProvider = Provider<DisplayPeople>((ref) {
  final rows = ref.watch(areaRowsProvider(membersArea)).value ?? const [];
  Set<int> whoMay(String flag) => {
    for (final row in rows)
      if (row['id'] case final int id)
        if (row[flag] == true) id,
  };
  return DisplayPeople(
    tickOff: whoMay('can_tick_off'),
    redeem: whoMay('can_redeem'),
  );
});
