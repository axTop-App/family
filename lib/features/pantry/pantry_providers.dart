import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/pantry/pantry.dart';
import '../../core/pantry/pantry_writer.dart';
import '../../core/providers.dart';
import '../../core/recipes/recipes.dart' show recipesModule;
import '../../core/sync/sync_controller.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../recipes/recipes_providers.dart'
    show recipeListsProvider, recipeUndoTime, recipeWriterProvider;
import '../../core/look/clock.dart' show numberLocale;

/// Whether the device has read the pantry at all.
final pantryReadProvider = Provider<bool>(
  (ref) => ref.watch(areaRowsProvider(pantryArea)).hasValue,
);

/// The pantry the device holds, without what is on its way out.
final pantryStockProvider = Provider<PantryStock>((ref) {
  final rows = ref.watch(areaRowsProvider(pantryArea)).value ?? const [];
  final hidden = ref.watch(pantryHiddenProvider);
  final stock = PantryStock.of(rows);
  if (hidden.isEmpty) return stock;
  return PantryStock(
    locations: stock.locations,
    categories: stock.categories,
    products: [
      for (final product in stock.products)
        if (!hidden.contains('product:${product.id}'))
          product.withBatches([
            for (final item in product.batches)
              if (!hidden.contains('item:${item.id}')) item,
          ]),
    ],
  );
});

/// The household's day, for what expires.
final pantryTodayProvider = Provider<DateTime>(
  (ref) => householdToday(ref.watch(householdZoneProvider).value),
);

/// What expires today, for "Today".
final pantryTodayItemsProvider = Provider<List<PantryItem>>((ref) {
  final session = ref.watch(authProvider).value;
  if (!(session?.canRead(pantryModule) ?? false)) return const [];
  final today = ref.watch(pantryTodayProvider);
  return [
    for (final item in ref.watch(pantryStockProvider).items)
      if (pantryDaysLeft(item, today) == 0 && item.quantity > 0) item,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
});

/// How many products need somebody, for the tile under "More"; `null`
/// where the account may not read the pantry.
final pantryAttentionProvider = Provider<int?>((ref) {
  final session = ref.watch(authProvider).value;
  if (!(session?.canRead(pantryModule) ?? false)) return null;
  return ref
      .watch(pantryStockProvider)
      .attention(ref.watch(pantryTodayProvider));
});

final pantryWriterProvider = Provider<PantryWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return PantryWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

String pantryFailureText(AppLocalizations l, PantryFailure failure) =>
    switch (failure) {
      PantryFailure.unsupported => l.pantryFailTakeUnsupported,
      PantryFailure.offline => l.noteFailOffline,
      PantryFailure.unanswered => l.noteFailUnanswered,
      PantryFailure.temporary => l.noteFailTemporary,
      PantryFailure.signedOut => l.noteFailSignedOut,
      PantryFailure.readOnly => l.pantryFailReadOnly,
      PantryFailure.noAccess => l.pantryFailNoAccess,
      PantryFailure.noShopping => l.recipeFailNoShopping,
      PantryFailure.gone => l.pantryFailGone,
      PantryFailure.changed => l.pantryFailChanged,
      PantryFailure.listGone => l.recipeFailListGone,
      PantryFailure.locationGone => l.pantryErrorLocationGone,
      PantryFailure.locationExists => l.pantryErrorLocationExists,
      PantryFailure.locationLast => l.pantryErrorLocationLast,
      PantryFailure.hasStock => l.pantryErrorHasStock,
      PantryFailure.batchesChanged => l.pantryErrorBatchesChanged,
      PantryFailure.productExists => l.pantryErrorProductExists,
      PantryFailure.productUnits => l.pantryErrorProductUnits,
      PantryFailure.targetGone => l.pantryImportTargetGone,
      PantryFailure.targetUnit => l.pantryImportTargetOtherUnit,
      PantryFailure.unitUnknown => l.pantryFailUnitUnknown,
      PantryFailure.invalid => l.recipeFailInvalid,
      PantryFailure.refused => l.noteFailRefused,
    };

/// A number as the pantry shows it: up to two decimals, no grouping.
String pantryNumber(double value, String locale) =>
    (NumberFormat.decimalPattern(locale)
          ..maximumFractionDigits = 2
          ..minimumFractionDigits = 0
          ..turnOffGrouping())
        .format(value);

/// The name of [unit] for [quantity]: "Dose" or "Dosen".
String pantryUnitLabel(AppLocalizations l, String unit, double quantity) {
  final one = quantity == 1;
  return switch (unit) {
    'g' || 'kg' || 'ml' || 'l' => unit,
    'pkg' => one ? l.pantryUnitPkgOne : l.pantryUnitPkgOther,
    'can' => one ? l.pantryUnitCanOne : l.pantryUnitCanOther,
    'bottle' => one ? l.pantryUnitBottleOne : l.pantryUnitBottleOther,
    'jar' => one ? l.pantryUnitJarOne : l.pantryUnitJarOther,
    'bag' => one ? l.pantryUnitBagOne : l.pantryUnitBagOther,
    'tube' => one ? l.pantryUnitTubeOne : l.pantryUnitTubeOther,
    'roll' => one ? l.pantryUnitRollOne : l.pantryUnitRollOther,
    'box' => one ? l.pantryUnitBoxOne : l.pantryUnitBoxOther,
    'portion' => one ? l.pantryUnitPortionOne : l.pantryUnitPortionOther,
    'pcs' => l.pantryUnitPcs,
    // A unit of a newer server: its own word rather than a wrong one.
    _ => unit,
  };
}

/// "6 Dosen", "2,5 kg".
String pantryAmount(
  AppLocalizations l,
  double quantity,
  String unit,
  String locale,
) =>
    '${pantryNumber(quantity, numberLocale(locale))} ${pantryUnitLabel(l, unit, quantity)}';

/// The name of a place: the app's own for the five the server starts with,
/// as long as nobody renamed them.
String pantryLocationName(AppLocalizations l, String name) => switch (name) {
  'Vorratsschrank' => l.pantryLocPantry,
  'Kühlschrank' => l.pantryLocFridge,
  'Gefrierschrank' => l.pantryLocFreezer,
  'Keller' => l.pantryLocCellar,
  'Sonstiges' => l.pantryLocOther,
  _ => name,
};

/// What a batch says about its best-before date, with how pressing it is:
/// `true` for past.
(String, bool)? pantryExpiryBadge(
  AppLocalizations l,
  PantryItem item,
  DateTime today,
) {
  final days = pantryDaysLeft(item, today);
  if (days == null || days > pantrySoonDays) return null;
  return switch (days) {
    -1 => (l.pantryExpiredYesterday, true),
    < 0 => (l.pantryExpiredDays(-days), true),
    0 => (l.pantryExpiresToday, false),
    1 => (l.pantryExpiresTomorrow, false),
    _ => (l.pantryExpiresDays(days), false),
  };
}

/// When a batch was bought; `null` where nobody said.
String? pantryBoughtText(AppLocalizations l, PantryItem item, DateTime today) =>
    switch (pantryDaysSinceBought(item, today)) {
      null => null,
      <= 0 => l.pantryBoughtToday,
      1 => l.pantryBoughtYesterday,
      final days => l.pantryBoughtDays(days),
    };

/// The batches and products on their way out, as `item:<id>` and
/// `product:<id>`: hidden for the seconds in which the deletion can still
/// be taken back.
class PantryHidden extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void hide(String key) => state = {...state, key};

  void show(String key) => state = {...state}..remove(key);
}

final pantryHiddenProvider = NotifierProvider<PantryHidden, Set<String>>(
  PantryHidden.new,
);

/// Hides a batch ([item]) or a product ([product]) with its [batches], and
/// deletes it after the time to take it back.
void deletePantryLater(
  ProviderContainer container,
  ScaffoldMessengerState messenger,
  AppLocalizations l, {
  int? item,
  int? product,
  int batches = 0,
  String? message,
}) {
  final key = item != null ? 'item:$item' : 'product:$product';
  final hidden = container.read(pantryHiddenProvider.notifier);
  hidden.hide(key);
  var undone = false;
  final timer = Timer(recipeUndoTime, () async {
    if (undone) return;
    final writer = container.read(pantryWriterProvider);
    final failure = writer == null
        ? PantryFailure.offline
        : item != null
        ? await writer.delete(item)
        : await writer.deleteProduct(product!, batches: batches);
    hidden.show(key);
    // The links of the product in the recipes went with it.
    if (item == null && failure == null) await rereadPantryLinks(container);
    // Gone already counts as deleted.
    if (failure == null || failure == PantryFailure.gone) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(pantryFailureText(l, failure))));
  });
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(message ?? l.pantryDeleted),
        persist: false,
        duration: recipeUndoTime,
        action: SnackBarAction(
          label: l.undo,
          onPressed: () {
            undone = true;
            timer.cancel();
            hidden.show(key);
          },
        ),
      ),
    );
}

/// Reads the recipes again after their links to a product changed.
Future<void> rereadPantryLinks(ProviderContainer container) async {
  final session = container.read(authProvider).value;
  if (!(session?.canRead(recipesModule) ?? false)) return;
  await container.read(recipeWriterProvider)?.reread();
}

/// What [products] need on the shopping list: what is missing to their
/// minimum, as the list shows it. A product with one batch goes as that
/// batch, as the web app sends it.
List<PantryWanted> pantryWanted(
  AppLocalizations l,
  List<PantryProduct> products,
  String locale,
) => [
  for (final product in products)
    (
      product: product.batches.length == 1 ? null : product.id,
      item: product.batches.length == 1 ? product.batches.single.id : null,
      quantity: switch (product.missing) {
        final gap? => pantryAmount(l, gap, product.unit, locale),
        null => null,
      },
    ),
];

/// Puts [products] on a shopping list: asks which where there are
/// several, says what came on and offers to take it back.
Future<void> pantryToShopping(
  BuildContext context,
  WidgetRef ref,
  List<PantryProduct> products,
) async {
  final l = context.l10n;
  final locale = Localizations.localeOf(context).toString();
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  final sync = ref.read(syncProvider.notifier);
  final writer = ref.read(pantryWriterProvider);
  void say(String text) => messenger
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
  if (writer == null) {
    say(l.noteFailOffline);
    return;
  }
  final lists = ref.read(recipeListsProvider);
  if (lists.isEmpty) {
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(l.recipeNoLists),
          action: SnackBarAction(
            label: l.recipeCreateList,
            onPressed: () => router.go('/shopping'),
          ),
        ),
      );
    return;
  }
  final list = lists.length == 1
      ? lists.single
      : await showDialog<({int id, String name})>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text(l.recipeWhichList),
            children: [
              for (final list in lists)
                SimpleDialogOption(
                  key: ValueKey('pantry list ${list.id}'),
                  onPressed: () => Navigator.pop(context, list),
                  child: Text(list.name),
                ),
            ],
          ),
        );
  if (list == null) return;
  await ref.read(authProvider.future);
  final result = await writer.toShoppingList(
    list.id,
    pantryWanted(l, products, locale),
  );
  if (result.failure case final failure?) {
    say(pantryFailureText(l, failure));
    return;
  }
  if (result.added.isEmpty) {
    say(l.pantryToShoppingNone);
    return;
  }
  // The list shows what came on.
  unawaited(sync.syncNow());
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        persist: false,
        duration: recipeUndoTime,
        content: Text(
          [
            l.pantryToShoppingDone(result.added.length, list.name),
            if (result.skipped > 0) l.recipeTransferSkipped(result.skipped),
          ].join(' '),
        ),
        action: SnackBarAction(
          label: l.undo,
          onPressed: () async {
            final failure = await writer.undoTransfer(result.added);
            say(
              failure == null
                  ? l.recipeTransferUndone
                  : pantryFailureText(l, failure),
            );
            if (failure == null) unawaited(sync.syncNow());
          },
        ),
      ),
    );
}
