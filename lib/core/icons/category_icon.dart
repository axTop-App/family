import 'package:material_ui/material_ui.dart';

import '../widgets/common.dart';
import 'icon_picker_sheet.dart';
import 'lucide.dart';

/// What the web app draws for a category of contacts or of shopping that
/// has no icon, or one Lucide does not know.
const tagIcon = 'tag';

/// The same for a category of the inventory and a place of the pantry.
const packageIcon = 'package';

/// The stored [name] where it can be drawn, else [fallback].
String iconOr(String? name, String fallback) =>
    lucideKnows(name) ? name! : fallback;

/// Opens the picker for a category that shows [name] now and gives the
/// icon to keep: [fallback] for "Kein Symbol", `null` where nothing was
/// chosen or nothing changes.
Future<String?> pickCategoryIcon(
  BuildContext context, {
  required String? name,
  required String fallback,
}) async {
  final choice = await showIconPicker(context, current: iconOr(name, fallback));
  if (choice == null) return null;
  final icon = choice.name ?? fallback;
  return icon == (name ?? fallback) ? null : icon;
}

/// The icon of a category in the sheet that changes it, with the button to
/// choose another.
class CategoryIconField extends StatelessWidget {
  const CategoryIconField({
    super.key,
    required this.name,
    required this.fallback,
    required this.onChosen,
  });

  final String? name;
  final String fallback;
  final ValueChanged<String> onChosen;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: const ValueKey('category icon'),
    icon: LucideIcon(iconOr(name, fallback), size: 20),
    label: Text(context.l10n.iconPickerTitle),
    onPressed: () async {
      final icon = await pickCategoryIcon(
        context,
        name: name,
        fallback: fallback,
      );
      if (icon != null) onChosen(icon);
    },
  );
}
