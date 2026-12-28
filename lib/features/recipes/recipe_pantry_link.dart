import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/look/clock.dart';
import '../../core/pantry/pantry.dart';
import '../../core/pantry/pantry_import.dart';
import '../../core/recipes/recipes.dart';
import '../../core/widgets/common.dart';
import '../pantry/pantry_providers.dart';
import 'recipes_providers.dart';

// What in the pantry an ingredient means: somebody says it, nothing is
// guessed, as in the web app. A server after v2.100.0 links the wording to
// a product, for every recipe of the household; an older one links the
// ingredient of one recipe to a batch.

/// A pantry row as the choice shows it: "Name · Ort · MHD".
String pantryChoiceLabel(
  BuildContext context,
  PantryItem item,
  PantryStock stock,
  HouseholdFormats? formats,
) {
  final place = item.locationId == null
      ? null
      : stock.location(item.locationId!);
  return [
    item.name,
    if (place != null) pantryLocationName(context.l10n, place.name),
    if (item.expiresOn case final date?)
      numericDate(DateTime.parse(date), formats),
  ].join(' · ');
}

/// A product as the choice shows it, as its row in the pantry says it:
/// "Milch · 2 l insgesamt · 2 Orte", with one place "Milch · 1 l ·
/// Kühlschrank", without a batch "Zahnpasta · 0 Stück".
String pantryProductChoiceLabel(BuildContext context, PantryProduct product) {
  final l = context.l10n;
  final locale = Localizations.localeOf(context).toString();
  final amount = pantryAmount(l, product.total, product.unit, locale);
  final places = {for (final batch in product.batches) batch.locationId};
  return [
    product.name,
    if (places.length > 1) ...[
      l.pantryProductTotal(amount),
      l.pantryProductPlaces(places.length),
    ] else ...[
      amount,
      if (product.batches.firstOrNull case final batch?)
        pantryLocationName(l, batch.locationName ?? l.pantryUnlocated),
    ],
  ].join(' · ');
}

/// Asks what in the pantry [ingredient] of [recipe] means, starting from
/// what it is linked to; "not linked" takes the link away.
Future<void> linkIngredient(
  BuildContext context,
  Recipe recipe,
  RecipeIngredient ingredient,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = context.l10n;
  final cleared = await showDialog<bool>(
    context: context,
    builder: (context) =>
        _LinkDialog(recipe: recipe, ingredients: [ingredient], single: true),
  );
  if (cleared == null) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(cleared ? l.recipeLinkCleared : l.recipeLinkSaved),
      ),
    );
}

/// Asks for each ingredient of [recipe] that is not linked yet which
/// pantry row it means.
Future<void> linkIngredients(BuildContext context, Recipe recipe) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = context.l10n;
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => _LinkDialog(
      recipe: recipe,
      ingredients: recipe.unlinked,
      single: false,
    ),
  );
  if (saved == null) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(l.recipeLinkSaved)));
}

/// One choice for each of [ingredients]. Closes with `true` where a single
/// link was taken away, `false` where links were saved, and `null` where
/// nothing changed.
class _LinkDialog extends ConsumerStatefulWidget {
  const _LinkDialog({
    required this.recipe,
    required this.ingredients,
    required this.single,
  });

  final Recipe recipe;
  final List<RecipeIngredient> ingredients;
  final bool single;

  @override
  ConsumerState<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends ConsumerState<_LinkDialog> {
  late final List<int?> _choice = [
    for (final ingredient in widget.ingredients) ingredient.linkedId,
  ];

  /// Whether the server links products; then the choice is of products.
  bool get _byProduct => widget.recipe.linksByProduct;
  bool _busy = false;
  String? _failure;

  Future<void> _save() async {
    final writer = ref.read(recipeWriterProvider);
    if (writer == null) return;
    final l = context.l10n;
    setState(() {
      _busy = true;
      _failure = null;
    });
    for (final (index, ingredient) in widget.ingredients.indexed) {
      final choice = _choice[index];
      // The single choice may take the link away; the list of the free
      // ones sends only what was chosen.
      if (choice == ingredient.linkedId) continue;
      if (!widget.single && choice == null) continue;
      final failure = await writer.link(
        widget.recipe.id,
        ingredient.name,
        choice,
        byProduct: _byProduct,
      );
      if (!mounted) return;
      if (failure != null) {
        if (failure == RecipeFailure.pantryRowGone) {
          await ref.read(pantryWriterProvider)?.reread();
          if (!mounted) return;
        }
        setState(() {
          _busy = false;
          _failure = failure == RecipeFailure.pantryRowGone && _byProduct
              ? l.recipeFailPantryProductGone
              : recipeFailureText(l, failure);
        });
        return;
      }
    }
    if (!mounted) return;
    final changed = [
      for (final (index, ingredient) in widget.ingredients.indexed)
        if (_choice[index] != ingredient.linkedId) index,
    ];
    if (changed.isEmpty) return Navigator.of(context).pop();
    Navigator.of(context).pop(widget.single && _choice.first == null);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final stock = ref.watch(pantryStockProvider);
    final formats = ref.watch(householdFormatsProvider).value;
    // What there is to choose: the products, or the batches on an older
    // server, each with the number the server knows it by.
    final rows = _byProduct
        ? [
            for (final product in stock.products)
              // A batch without a product stands in with a number of its
              // own, which the server does not know.
              if (product.id > 0)
                (
                  id: product.id,
                  label: pantryProductChoiceLabel(context, product),
                ),
          ]
        : [
            for (final row in pantryRowsInOrder(stock))
              (
                id: row.id,
                label: pantryChoiceLabel(context, row, stock, formats),
              ),
          ];
    final title = widget.single
        ? l.recipeLinkTitle(widget.ingredients.first.name)
        : l.recipeLinkBulkTitle;
    if (rows.isEmpty) {
      return AlertDialog(
        title: Text(title),
        content: Text(
          l.recipeLinkEmpty,
          key: const ValueKey('recipe link empty'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l.recipeLinkClose),
          ),
        ],
      );
    }
    return AlertDialog(
      title: Text(title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(switch ((widget.single, _byProduct)) {
            (true, true) => l.recipeLinkHintHousehold,
            (true, false) => l.recipeLinkHint,
            (false, true) => l.recipeLinkBulkHintHousehold,
            (false, false) => l.recipeLinkBulkHint,
          }),
          for (final (index, ingredient) in widget.ingredients.indexed) ...[
            const SizedBox(height: 16),
            _choiceField(index, ingredient, rows),
          ],
          if (_failure case final failure?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                failure,
                key: const ValueKey('recipe link failure'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(l.cancel),
        ),
        FilledButton(
          key: const ValueKey('recipe link save'),
          onPressed: _busy ? null : _save,
          child: Text(l.save),
        ),
      ],
    );
  }

  Widget _choiceField(
    int index,
    RecipeIngredient ingredient,
    List<({int id, String label})> rows,
  ) {
    final l = context.l10n;
    final choice = _choice[index];
    // A link to a row the device does not hold yet still shows.
    final unknown =
        choice != null &&
        !rows.any((row) => row.id == choice) &&
        choice == ingredient.linkedId;
    return DropdownButtonFormField<int?>(
      key: ValueKey('recipe link choice $index'),
      initialValue: unknown || rows.any((row) => row.id == choice)
          ? choice
          : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: widget.single
            ? l.recipeLinkLabel
            : [?ingredient.quantity, ingredient.name].join(' · '),
      ),
      items: [
        DropdownMenuItem(value: null, child: Text(l.recipeLinkNone)),
        if (unknown)
          DropdownMenuItem(
            value: choice,
            child: Text(ingredient.linkedName ?? ingredient.name),
          ),
        for (final row in rows)
          DropdownMenuItem(
            value: row.id,
            child: Text(row.label, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: _busy
          ? null
          : (value) => setState(() => _choice[index] = value),
    );
  }
}
