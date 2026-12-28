/// The kinds of shift the web app offers ready-made: three templates
/// ("Arbeit", "Schule", "Universität") to file at one tap, and each of
/// their kinds to fill the form of a new one.
library;

import 'schedule_days.dart';

/// The key of `meta` for `schedule_hidden_templates`: the templates the
/// household does not offer, as a JSON list.
const scheduleHiddenTemplatesKey = 'schedule_hidden_templates';

/// One ready-made kind of shift. Its name and short code come in the
/// language of the app; [code] is the English one the web app filed
/// before it spoke the household's language.
class ShiftPreset {
  const ShiftPreset(
    this.key,
    this.code,
    this.start,
    this.end,
    this.color,
    this.icon,
  );

  final String key;
  final String code;

  /// `HH:MM`, both or none: an absence keeps no times.
  final String? start;
  final String? end;

  /// `#RRGGBB`.
  final String color;

  /// The name of a Lucide icon.
  final String icon;
}

/// Not being there belongs to every template.
const shiftSharedPresets = [
  ShiftPreset('vacation', 'V', null, null, '#78808C', 'tree-palm'),
  ShiftPreset('sick', 'S', null, null, '#EF4444', 'thermometer'),
];

/// The templates by the key the server keeps for hiding them, in the
/// order of the web app. The times are a start to change, no more.
const shiftPresetTemplates = <String, List<ShiftPreset>>{
  'work': [
    ShiftPreset('early', 'E', '06:00', '14:00', '#0891B2', 'sunrise'),
    ShiftPreset('late', 'L', '14:00', '22:00', '#D946EF', 'sunset'),
    ShiftPreset('night', 'N', '22:00', '06:00', '#3B82F6', 'moon'),
    ShiftPreset('day', 'D', '08:00', '16:00', '#16A34A', 'sun'),
    ShiftPreset('fullDay', '24', '10:00', '10:00', '#D97706', 'clock'),
    ...shiftSharedPresets,
  ],
  'school': [
    ShiftPreset('period1', 'P1', '08:00', '08:45', '#3B82F6', 'book-open'),
    ShiftPreset('period2', 'P2', '08:55', '09:40', '#059669', 'book-open'),
    ShiftPreset('period3', 'P3', '09:55', '10:40', '#EA580C', 'book-open'),
    ShiftPreset('period4', 'P4', '10:50', '11:35', '#EC4899', 'book-open'),
    ShiftPreset('exam', 'EX', '09:00', '11:00', '#D97706', 'file-text'),
    ...shiftSharedPresets,
  ],
  'university': [
    ShiftPreset('lecture', 'VL', '09:00', '10:30', '#3B82F6', 'presentation'),
    ShiftPreset('seminar', 'SE', '10:45', '12:15', '#059669', 'users'),
    ShiftPreset('lab', 'LAB', '13:00', '15:00', '#16A34A', 'flask-conical'),
    ShiftPreset('exam', 'EX', '09:00', '11:00', '#D97706', 'file-text'),
    ...shiftSharedPresets,
  ],
};

/// The kinds that stand in more than one template, offered as one group
/// of their own in the form.
const shiftSharedPresetKeys = {'vacation', 'sick', 'exam'};

/// The short codes that are figures in every language.
const shiftPresetFigures = {
  'period1': '1',
  'period2': '2',
  'period3': '3',
  'period4': '4',
  'fullDay': '24',
};

/// The templates the household offers, in their order.
List<String> shownShiftTemplates(Set<String> hidden) => [
  for (final key in shiftPresetTemplates.keys)
    if (!hidden.contains(key)) key,
];

/// What the form of a new kind offers: per template shown its kinds
/// without the shared ones, then the shared ones under `null`.
List<({String? template, List<ShiftPreset> presets})> shiftPresetGroups(
  Set<String> hidden,
) {
  final shared = <String, ShiftPreset>{};
  for (final presets in shiftPresetTemplates.values) {
    for (final preset in presets) {
      if (shiftSharedPresetKeys.contains(preset.key)) {
        shared.putIfAbsent(preset.key, () => preset);
      }
    }
  }
  return [
    for (final template in shownShiftTemplates(hidden))
      (
        template: template,
        presets: [
          for (final preset in shiftPresetTemplates[template]!)
            if (!shiftSharedPresetKeys.contains(preset.key)) preset,
        ],
      ),
    (template: null, presets: shared.values.toList()),
  ];
}

/// Whether the household has [preset] already, as the web app decides it:
/// by its short code of today ([code]), its English one of before, its
/// [name] in the language of the app, or its icon with its colour. Code
/// and name alone do not do, since a template files both in the language
/// of who tapped; icon and colour it writes the same in every language.
///
/// Other than in the web app, the English code does not count where it is
/// the code of today of another kind ([otherCodes]): in German "S" is the
/// late shift, and with one there the web app never files "Krank", whose
/// English code is "S" too.
bool shiftPresetThere(
  ShiftPreset preset,
  Iterable<ShiftType> types, {
  required String name,
  required String code,
  Set<String> otherCodes = const {},
}) {
  final wanted = name.trim().toLowerCase();
  final look = '${preset.icon}|${preset.color.toUpperCase()}';
  final before = otherCodes.contains(preset.code) ? null : preset.code;
  return types.any(
    (type) =>
        type.shortCode == code ||
        (before != null && type.shortCode == before) ||
        type.name.trim().toLowerCase() == wanted ||
        '${type.icon ?? ''}|${(type.color ?? '').toUpperCase()}' == look,
  );
}
