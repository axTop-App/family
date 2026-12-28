import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/recipes/recipes.dart';
import 'recipes_providers.dart';

/// The image of a recipe, fetched when it is shown; the sign of the
/// kitchen where there is none, while it loads and without a connection.
class RecipeImage extends ConsumerWidget {
  const RecipeImage({
    super.key,
    required this.recipe,
    required this.size,
    this.width,
  });

  final Recipe recipe;
  final double size;

  /// Wider than high; square where not given.
  final double? width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = recipe.hasImage
        ? ref.watch(recipeImageProvider(recipeImageKey(recipe))).value
        : null;
    return RecipeImageBox(bytes: bytes, size: size, width: width);
  }
}

/// [bytes] as the image of a recipe, or the sign of the kitchen.
class RecipeImageBox extends StatelessWidget {
  const RecipeImageBox({
    super.key,
    required this.bytes,
    required this.size,
    this.width,
  });

  final Uint8List? bytes;
  final double size;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Icon(
      Icons.restaurant_outlined,
      key: const ValueKey('recipe image placeholder'),
      size: size / 2,
      color: scheme.onSurfaceVariant,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size > 100 ? 16 : 8),
      child: Container(
        width: width ?? size,
        height: size,
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: bytes == null
            ? placeholder
            : Image.memory(
                bytes!,
                key: const ValueKey('recipe image'),
                width: width ?? size,
                height: size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}
