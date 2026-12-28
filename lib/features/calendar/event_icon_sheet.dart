import 'package:material_ui/material_ui.dart';

import '../../core/calendar/event_icons.dart';
import '../../core/icons/icon_picker_sheet.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';

/// What the web app calls icon [name] of its choice; the name itself
/// for any other.
String eventIconLabel(AppLocalizations l, String name) => switch (name) {
  'calendar' => l.eventIconCalendar,
  'alarm-clock' => l.eventIconAlarm,
  'clock' => l.eventIconClock,
  'bell' => l.eventIconBell,
  'map-pin' => l.eventIconLocation,
  'star' => l.eventIconStar,
  'flag' => l.eventIconFlag,
  'target' => l.eventIconTarget,
  'flame' => l.eventIconFlame,
  'tooth' => l.eventIconTooth,
  'hospital' => l.eventIconHospital,
  'stethoscope' => l.eventIconDoctor,
  'syringe' => l.eventIconVaccine,
  'pill' => l.eventIconMedicine,
  'bandage' => l.eventIconBandage,
  'heart-pulse' => l.eventIconHealth,
  'activity' => l.eventIconActivity,
  'scissors' => l.eventIconHaircut,
  'dumbbell' => l.eventIconSports,
  'trophy' => l.eventIconTrophy,
  'car' => l.eventIconCar,
  'bus' => l.eventIconBus,
  'train' => l.eventIconTrain,
  'plane' => l.eventIconPlane,
  'plane-takeoff' => l.eventIconFlight,
  'fuel' => l.eventIconFuel,
  'navigation' => l.eventIconNavigation,
  'bike' => l.eventIconBike,
  'briefcase' => l.eventIconWork,
  'laptop' => l.eventIconLaptop,
  'presentation' => l.eventIconPresentation,
  'school' => l.eventIconSchool,
  'graduation-cap' => l.eventIconEducation,
  'book-open' => l.eventIconReading,
  'pencil' => l.eventIconStudy,
  'calculator' => l.eventIconCalculator,
  'utensils' => l.eventIconMeal,
  'cooking-pot' => l.eventIconCooking,
  'coffee' => l.eventIconCoffee,
  'cake' => l.eventIconCake,
  'pizza' => l.eventIconPizza,
  'wine' => l.eventIconWine,
  'beer' => l.eventIconBeer,
  'shopping-bag' => l.eventIconShopping,
  'shopping-cart' => l.eventIconGroceries,
  'gift' => l.eventIconGift,
  'credit-card' => l.eventIconCard,
  'wallet' => l.eventIconWallet,
  'piggy-bank' => l.eventIconSavings,
  'landmark' => l.eventIconBank,
  'music' => l.eventIconMusic,
  'film' => l.eventIconMovie,
  'ticket' => l.eventIconTicket,
  'gamepad-2' => l.eventIconGame,
  'camera' => l.eventIconPhoto,
  'party-popper' => l.eventIconParty,
  'users' => l.eventIconFamily,
  'baby' => l.eventIconBaby,
  'dog' => l.eventIconDog,
  'cat' => l.eventIconCat,
  'paw-print' => l.eventIconPet,
  'home' => l.eventIconHome,
  'building' => l.eventIconBuilding,
  'wrench' => l.eventIconRepair,
  'hammer' => l.eventIconMaintenance,
  'paintbrush' => l.eventIconCleaning,
  'sofa' => l.eventIconFurniture,
  'washing-machine' => l.eventIconLaundry,
  'leaf' => l.eventIconLeaf,
  'tree-pine' => l.eventIconTree,
  'flower' => l.eventIconFlower,
  'sun' => l.eventIconSun,
  'moon' => l.eventIconMoon,
  'cloud-sun' => l.eventIconWeather,
  _ => name,
};

/// What the web app calls group [key] of its choice.
String eventIconGroupLabel(AppLocalizations l, String key) => switch (key) {
  'general' => l.eventIconGroupGeneral,
  'health' => l.eventIconGroupHealth,
  'transport' => l.eventIconGroupTransport,
  'work' => l.eventIconGroupWork,
  'food' => l.eventIconGroupFood,
  'shopping' => l.eventIconGroupShopping,
  'leisure' => l.eventIconGroupLeisure,
  'family' => l.eventIconGroupFamily,
  'home' => l.eventIconGroupHome,
  'nature' => l.eventIconGroupNature,
  _ => key,
};

/// The hits for [term] among the web app's icons for appointments: those
/// whose name in the app's language or whose own name holds it, in the
/// order of the choice.
List<String> searchEventIcons(AppLocalizations l, String term) {
  final needle = term.trim().toLowerCase();
  return [
    for (final name in eventIconChoice)
      if (eventIconLabel(l, name).toLowerCase().contains(needle) ||
          name.contains(needle))
        name,
  ];
}

/// Opens the web app's choice of icons for an appointment: its groups and
/// a search. The chosen name, or `null` where the person went back without
/// a choice. [current] is marked as chosen.
Future<String?> showEventIconSheet(
  BuildContext context, {
  required String current,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (context) => EventIconSheet(current: current),
);

class EventIconSheet extends StatefulWidget {
  const EventIconSheet({super.key, required this.current});

  final String current;

  @override
  State<EventIconSheet> createState() => _EventIconSheetState();
}

class _EventIconSheetState extends State<EventIconSheet> {
  final _search = TextEditingController();
  var _term = '';

  static const _grid = SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: 64,
    mainAxisSpacing: 4,
    crossAxisSpacing: 4,
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Widget _tile(AppLocalizations l, String name) => IconTile(
    name: name,
    tooltip: eventIconLabel(l, name),
    chosen: eventIconName(widget.current) == name,
    extra: true,
    onTap: () => Navigator.of(context).pop(name),
  );

  Widget _results(AppLocalizations l, ThemeData theme) {
    if (_term.trim().isEmpty) {
      return CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          for (final group in eventIconGroups) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                child: Text(
                  eventIconGroupLabel(l, group.key),
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ),
            SliverGrid.builder(
              gridDelegate: _grid,
              itemCount: group.icons.length,
              itemBuilder: (context, index) => _tile(l, group.icons[index]),
            ),
          ],
        ],
      );
    }
    final hits = searchEventIcons(l, _term);
    if (hits.isEmpty) return Center(child: Text(l.iconPickerNoResults));
    return GridView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      gridDelegate: _grid,
      itemCount: hits.length,
      itemBuilder: (context, index) => _tile(l, hits[index]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.iconPickerTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: l.iconPickerSearchLabel,
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
              ),
              onChanged: (term) => setState(() => _term = term),
            ),
            const SizedBox(height: 4),
            Expanded(child: _results(l, theme)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l.cancel),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
