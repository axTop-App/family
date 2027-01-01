import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/inventory/inventory_photos.dart' show photoBytesOf;
import '../../core/providers.dart';
import '../../core/recipes/recipes.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/square_photo_flow.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart' show documentSourceProvider;
import '../shopping/shopping_lists_screen.dart';

final recipeWriterProvider = Provider<RecipeWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return RecipeWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

String recipeFailureText(AppLocalizations l, RecipeFailure failure) =>
    switch (failure) {
      RecipeFailure.offline => l.noteFailOffline,
      RecipeFailure.unanswered => l.noteFailUnanswered,
      RecipeFailure.temporary => l.noteFailTemporary,
      RecipeFailure.signedOut => l.noteFailSignedOut,
      RecipeFailure.readOnly => l.recipeFailReadOnly,
      RecipeFailure.noAccess => l.recipeFailNoAccess,
      RecipeFailure.gone => l.recipeFailGone,
      RecipeFailure.mirrored => l.recipeFailMirrored,
      RecipeFailure.noShopping => l.recipeFailNoShopping,
      RecipeFailure.listGone => l.recipeFailListGone,
      RecipeFailure.changed => l.recipeFailChanged,
      RecipeFailure.noPantry => l.recipeFailNoPantry,
      RecipeFailure.ingredientGone => l.recipeFailIngredientGone,
      RecipeFailure.pantryRowGone => l.recipeFailPantryRowGone,
      RecipeFailure.invalid => l.recipeFailInvalid,
      RecipeFailure.refused => l.noteFailRefused,
    };

/// Why a web page gave no recipe, in words.
String recipeImportFailureText(
  AppLocalizations l,
  RecipeImportException error,
) => switch (error.failure) {
  RecipeImportFailure.offline => l.recipeImportOffline,
  RecipeImportFailure.unanswered => l.recipeImportUnanswered,
  RecipeImportFailure.temporary => l.noteFailTemporary,
  RecipeImportFailure.signedOut => l.noteFailSignedOut,
  RecipeImportFailure.readOnly => l.recipeFailReadOnly,
  RecipeImportFailure.noAccess => l.recipeFailNoAccess,
  RecipeImportFailure.invalidUrl => l.recipeImportInvalidUrl,
  RecipeImportFailure.blocked => l.recipeImportBlocked,
  RecipeImportFailure.noRecipe => l.recipeImportNoRecipe,
  RecipeImportFailure.notHtml => l.recipeImportNotHtml,
  RecipeImportFailure.tooLarge => l.recipeImportTooLarge,
  RecipeImportFailure.httpStatus => switch (error.status) {
    final int status => l.recipeImportHttpStatus('$status'),
    null => l.recipeImportUnreachable,
  },
  RecipeImportFailure.timeout => l.recipeImportTimeout,
  RecipeImportFailure.unreachable => l.recipeImportUnreachable,
  RecipeImportFailure.tooMany => l.recipeImportTooMany,
  RecipeImportFailure.refused => l.noteFailRefused,
};

String recipeMealLabel(AppLocalizations l, String type) => switch (type) {
  'breakfast' => l.recipeMealBreakfast,
  'lunch' => l.recipeMealLunch,
  'dinner' => l.recipeMealDinner,
  'snack' => l.recipeMealSnack,
  _ => type,
};

/// The name of a recipe service, as the web app writes it.
String recipeSourceLabel(AppLocalizations l, String source) => switch (source) {
  'native' => l.recipeSourceNative,
  'mealie' => 'Mealie',
  'tandoor' => 'Tandoor',
  _ => source.isEmpty ? source : source[0].toUpperCase() + source.substring(1),
};

/// Which image of a recipe, and which state of it: a changed recipe has
/// another [version], and its image is fetched anew.
typedef RecipeImageKey = ({int id, bool service, String? version});

RecipeImageKey recipeImageKey(Recipe recipe) =>
    (id: recipe.id, service: recipe.mirrored, version: recipe.updatedAt);

/// The image of a recipe, fetched when it is shown and not kept on the
/// device. `null` without a connection or where the server has none.
final recipeImageProvider = FutureProvider.autoDispose
    .family<Uint8List?, RecipeImageKey>((ref, key) async {
      final api = ref.watch(apiClientProvider);
      if (api == null) return null;
      try {
        final bytes = await api.getBytes(
          key.service
              ? '/recipes/${key.id}/provider-thumbnail'
              : '/recipes/${key.id}/image',
        );
        // Kept while the app runs, so that scrolling does not fetch again.
        ref.keepAlive();
        return bytes;
      } on ApiException {
        return null;
      }
    });

/// Gets an image for a recipe, square as the web app makes it.
typedef PickRecipeImage = Future<String?> Function(
  BuildContext context,
  PhotoFrom from,
);

final recipeImagePickerProvider = Provider<PickRecipeImage>(
  (ref) =>
      (context, from) => pickSquarePhoto(
        context,
        source: ref.read(documentSourceProvider),
        encoder: ref.read(jpegEncoderProvider),
        from: from,
      ),
);

/// The bytes of a data URL the form holds.
Uint8List? recipeImageBytes(String? dataUrl) =>
    dataUrl == null ? null : photoBytesOf(dataUrl);

/// The shelves of the shopping list the web app offers for ingredients:
/// those of the household without "Haushalt" and "Drogerie"; the server's
/// standard ones where the device has not read any.
const recipeStandardCategories = [
  'Obst & Gemüse',
  'Backwaren',
  'Milchprodukte',
  'Fleisch & Fisch',
  'Tiefkühl',
  'Getränke',
  recipeDefaultCategory,
];

final recipeCategoriesProvider = Provider<List<String>>((ref) {
  final rows = ref.watch(shoppingCategoriesProvider).value ?? const [];
  final names = [
    for (final row in rows)
      if (row.name != 'Haushalt' && row.name != 'Drogerie') row.name,
  ];
  if (names.isEmpty) return recipeStandardCategories;
  return [
    ...names,
    if (!names.contains(recipeDefaultCategory)) recipeDefaultCategory,
  ];
});

/// The shopping lists ingredients can go on: those the server knows.
final recipeListsProvider = Provider<List<({int id, String name})>>((ref) {
  final lists = ref.watch(shoppingListsProvider).value ?? const [];
  return [
    for (final overview in lists)
      if (overview.list.serverId case final int id
          when !overview.list.pendingDelete && overview.list.acceptsNewItems)
        (id: id, name: overview.list.name),
  ];
});

/// The recipes on their way out: hidden for the seconds in which the
/// deletion can still be taken back.
class RecipesHidden extends Notifier<Set<int>> {
  @override
  Set<int> build() => const {};

  void hide(int id) => state = {...state, id};

  void show(int id) => state = {...state}..remove(id);
}

final recipesHiddenProvider = NotifierProvider<RecipesHidden, Set<int>>(
  RecipesHidden.new,
);

/// How long a deleted recipe can still be brought back.
const recipeUndoTime = Duration(seconds: 5);

/// Hides [recipe] at once and deletes it after [recipeUndoTime], unless
/// "Undo" was tapped. Works on after the page that asked is gone.
void deleteRecipeLater(
  ProviderContainer container,
  ScaffoldMessengerState messenger,
  AppLocalizations l,
  Recipe recipe,
) {
  final hidden = container.read(recipesHiddenProvider.notifier);
  hidden.hide(recipe.id);
  var undone = false;
  final timer = Timer(recipeUndoTime, () async {
    if (undone) return;
    final writer = container.read(recipeWriterProvider);
    final failure = writer == null
        ? RecipeFailure.offline
        : await writer.delete(recipe.id);
    hidden.show(recipe.id);
    // Gone already counts as deleted.
    if (failure == null || failure == RecipeFailure.gone) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(recipeFailureText(l, failure))));
  });
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(l.recipeDeleted),
        persist: false,
        duration: recipeUndoTime,
        action: SnackBarAction(
          label: l.undo,
          onPressed: () {
            undone = true;
            timer.cancel();
            hidden.show(recipe.id);
          },
        ),
      ),
    );
}

/// Why nothing went onto a list: it is there already, it is usually at
/// home, or there was [none] at all.
String nothingTransferredText(
  AppLocalizations l, {
  required int skipped,
  required int usual,
  required String none,
}) => switch ((skipped > 0, usual > 0)) {
  (false, false) => none,
  (true, false) => l.recipeTransferAllPresent,
  (false, true) => l.kitchenTransferAllUsual,
  (true, true) =>
    '${l.recipeTransferSkipped(skipped)} '
        '${l.kitchenTransferUsualSkipped(usual)}',
};
