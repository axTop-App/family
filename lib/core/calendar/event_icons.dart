// The icons an appointment can carry in the web app, and its colours.
//
// The groups and names are those of `EVENT_ICON_CATEGORIES` in the web
// app's `public/utils/event-icon.js`; the server keeps its own, longer list
// (`VALID_EVENT_ICONS`) and refuses any other name.

import '../icons/extra_icons.dart';

/// The web app's choice of icons for an appointment, by group.
const eventIconGroups = <({String key, List<String> icons})>[
  (
    key: 'general',
    icons: [
      'calendar',
      'alarm-clock',
      'clock',
      'bell',
      'map-pin',
      'star',
      'flag',
      'target',
      'flame',
    ],
  ),
  (
    key: 'health',
    icons: [
      'tooth',
      'hospital',
      'stethoscope',
      'syringe',
      'pill',
      'bandage',
      'heart-pulse',
      'activity',
      'scissors',
      'dumbbell',
      'trophy',
    ],
  ),
  (
    key: 'transport',
    icons: [
      'car',
      'bus',
      'train',
      'plane',
      'plane-takeoff',
      'fuel',
      'navigation',
      'bike',
    ],
  ),
  (
    key: 'work',
    icons: [
      'briefcase',
      'laptop',
      'presentation',
      'school',
      'graduation-cap',
      'book-open',
      'pencil',
      'calculator',
    ],
  ),
  (
    key: 'food',
    icons: [
      'utensils',
      'cooking-pot',
      'coffee',
      'cake',
      'pizza',
      'wine',
      'beer',
    ],
  ),
  (
    key: 'shopping',
    icons: [
      'shopping-bag',
      'shopping-cart',
      'gift',
      'credit-card',
      'wallet',
      'piggy-bank',
      'landmark',
    ],
  ),
  (
    key: 'leisure',
    icons: ['music', 'film', 'ticket', 'gamepad-2', 'camera', 'party-popper'],
  ),
  (key: 'family', icons: ['users', 'baby', 'dog', 'cat', 'paw-print']),
  (
    key: 'home',
    icons: [
      'home',
      'building',
      'wrench',
      'hammer',
      'paintbrush',
      'sofa',
      'washing-machine',
    ],
  ),
  (
    key: 'nature',
    icons: ['leaf', 'tree-pine', 'flower', 'sun', 'moon', 'cloud-sun'],
  ),
];

/// Every icon of the choice, in its order.
final eventIconChoice = [for (final group in eventIconGroups) ...group.icons];

/// The icon an appointment has where nobody chose one; it adds nothing.
const defaultEventIcon = 'calendar';

/// Old names the web app still reads.
const _aliases = {'drill': 'tooth'};

/// The icon the web app shows for [raw]: an old name as its new one, a
/// name of the choice or of [extraIconDrawings] as itself, anything else
/// (also a name the server takes but the web app does not offer) as
/// [defaultEventIcon].
String eventIconName(String? raw) {
  final name = raw?.trim() ?? '';
  final known = _aliases[name] ?? name;
  return extraIconDrawings.containsKey(known) || eventIconChoice.contains(known)
      ? known
      : defaultEventIcon;
}

/// The icon that stands before the title of an appointment, or `null`
/// where it has none of its own.
String? ownEventIcon(String? raw) {
  final name = eventIconName(raw);
  return name == defaultEventIcon ? null : name;
}

/// The colours the web app offers for an appointment (`EVENT_COLORS`).
const eventColors = [
  '#587DCE',
  '#3CA368',
  '#E0843E',
  '#CE5053',
  '#8156C0',
  '#DB684C',
  '#3E9DCA',
  '#D8B349',
  '#85868B',
  '#279EA4',
];
