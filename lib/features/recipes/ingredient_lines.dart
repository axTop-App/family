import 'package:material_ui/material_ui.dart';

import '../../core/recipes/recipes.dart';
import '../../core/widgets/common.dart';

/// One line of ingredients in a form; [id] where it is saved already.
class IngredientEntry {
  IngredientEntry({
    this.id,
    String name = '',
    String? quantity,
    String? category,
  }) : name = TextEditingController(text: name),
       quantity = TextEditingController(text: quantity ?? ''),
       category = category ?? recipeDefaultCategory;

  final int? id;
  final TextEditingController name;
  final TextEditingController quantity;
  String category;

  /// Keeps the line's fields with it when one above is taken out.
  final key = UniqueKey();

  void dispose() {
    name.dispose();
    quantity.dispose();
  }
}

/// What [controller] holds, trimmed; `null` where it is empty.
String? filledText(TextEditingController controller) {
  final text = controller.text.trim();
  return text.isEmpty ? null : text;
}

/// An ingredient: its name, how much, and the shelf of the shopping list.
class IngredientLine extends StatelessWidget {
  const IngredientLine({
    required this.prefix,
    super.key,
    required this.index,
    required this.ingredient,
    required this.categories,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final IngredientEntry ingredient;

  /// Starts the keys of the fields: `recipe` or `meal`.
  final String prefix;
  final List<String> categories;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    // Six lines do not read as six times "Menge": each names its place.
    final place = '${l.recipeIngredientName} ${index + 1}';
    final choices = [
      ...categories,
      if (!categories.contains(ingredient.category)) ingredient.category,
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        key: ValueKey('$prefix ingredient name $index'),
                        controller: ingredient.name,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          label: Text(
                            l.recipeIngredientName,
                            semanticsLabel: place,
                          ),
                          isDense: true,
                        ),
                        onChanged: (_) => onChanged(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        key: ValueKey('$prefix ingredient quantity $index'),
                        controller: ingredient.quantity,
                        decoration: InputDecoration(
                          label: Text(
                            l.recipeIngredientQuantity,
                            semanticsLabel:
                                '${l.recipeIngredientQuantity}, $place',
                          ),
                          hintText: l.recipeIngredientQuantityExample,
                          isDense: true,
                        ),
                        onChanged: (_) => onChanged(),
                      ),
                    ),
                  ],
                ),
                DropdownButtonFormField<String>(
                  key: ValueKey('$prefix ingredient category $index'),
                  initialValue: ingredient.category,
                  isExpanded: true,
                  decoration: InputDecoration(
                    label: Text(
                      l.recipeIngredientCategory,
                      semanticsLabel: '${l.recipeIngredientCategory}, $place',
                    ),
                    isDense: true,
                  ),
                  items: [
                    for (final name in choices)
                      DropdownMenuItem(value: name, child: Text(name)),
                  ],
                  onChanged: (name) {
                    if (name == null) return;
                    ingredient.category = name;
                    onChanged();
                  },
                ),
              ],
            ),
          ),
          ValueListenableBuilder(
            valueListenable: ingredient.name,
            builder: (context, name, _) => IconButton(
              key: ValueKey('$prefix ingredient remove $index'),
              tooltip: switch (name.text.trim()) {
                '' => l.recipeRemoveIngredient,
                final name => l.recipeRemoveIngredientNamed(name),
              },
              onPressed: onRemove,
              icon: const Icon(Icons.close),
            ),
          ),
        ],
      ),
    );
  }
}
