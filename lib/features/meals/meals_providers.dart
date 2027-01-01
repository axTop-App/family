import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_exception.dart';
import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/meals/meal_reminder.dart';
import '../../core/meals/meal_writer.dart';
import '../../core/meals/meals.dart';
import '../../core/meals/meals_held.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/time/household_time.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import '../recipes/recipes_providers.dart'
    show
        nothingTransferredText,
        recipeListsProvider,
        recipeMealLabel,
        recipeUndoTime;

/// The meals the household shows, as the last sync read them.
final mealTypesShownProvider = StreamProvider<List<String>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(mealTypesShownKey)))
      .watchSingleOrNull()
      .map((row) => mealTypesShown(row?.value));
});

/// The household's own names of the meals.
final mealTypeNamesProvider = StreamProvider<Map<String, String>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where((m) => m.key.equals(mealTypeNamesKey)))
      .watchSingleOrNull()
      .map((row) => mealTypeNames(row?.value));
});

/// The name of a meal: the household's own, or the app's.
String mealTypeLabel(
  AppLocalizations l,
  Map<String, String> names,
  String type,
) => names[type] ?? recipeMealLabel(l, type);

/// The week the device holds; `null` before the first read.
final heldMealWeekProvider = Provider<MealWeek?>((ref) {
  final week = ref.watch(mealsHeldProvider)?.week;
  return week == null
      ? null
      : withoutHidden(week, ref.watch(mealsHiddenProvider));
});

/// [week] without the meals on their way out.
MealWeek withoutHidden(MealWeek week, Set<int> hidden) => hidden.isEmpty
    ? week
    : MealWeek(
        start: week.start,
        end: week.end,
        meals: [
          for (final meal in week.meals)
            if (!hidden.contains(meal.id)) meal,
        ],
      );

final mealWriterProvider = Provider<MealWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return MealWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
  );
});

/// Whether the server knows times of meals and reminds of them: a meal the
/// device holds tells, else the server's version.
final mealTimesProvider = FutureProvider.autoDispose<bool>((ref) async {
  final named = ref.watch(
    mealsHeldProvider.select(
      (held) => held?.week?.meals.any((meal) => meal.namesTimes) ?? false,
    ),
  );
  if (named) return true;
  return await ref.watch(mealWriterProvider)?.offersTimes() ?? false;
});

/// The signed-in person's reminder of a meal, asked for when the meal is
/// looked at.
final mealReminderProvider = FutureProvider.autoDispose
    .family<MealReminder?, int>(
      (ref, meal) async =>
          await ref.watch(mealWriterProvider)?.readReminder(meal),
      retry: (_, _) => null,
    );

String mealFailureText(AppLocalizations l, MealFailure failure) =>
    switch (failure) {
      MealFailure.offline => l.noteFailOffline,
      MealFailure.unanswered => l.noteFailUnanswered,
      MealFailure.temporary => l.noteFailTemporary,
      MealFailure.signedOut => l.noteFailSignedOut,
      MealFailure.readOnly => l.mealsFailReadOnly,
      MealFailure.noAccess => l.mealsFailNoAccess,
      MealFailure.noShopping => l.recipeFailNoShopping,
      MealFailure.gone => l.mealsFailGone,
      MealFailure.listGone => l.recipeFailListGone,
      MealFailure.recipeGone => l.recipeFailGone,
      MealFailure.dayTaken => l.mealsFailDayTaken,
      MealFailure.invalid => l.recipeFailInvalid,
      MealFailure.tooLarge => l.kitchenTransferTooLarge(
        '$kitchenHandoverLimit',
      ),
      MealFailure.refused => l.noteFailRefused,
    };

/// The meals on their way out: hidden for the seconds in which the
/// deletion can still be taken back.
class MealsHidden extends Notifier<Set<int>> {
  @override
  Set<int> build() => const {};

  void hide(int id) => state = {...state, id};

  void show(int id) => state = {...state}..remove(id);
}

final mealsHiddenProvider = NotifierProvider<MealsHidden, Set<int>>(
  MealsHidden.new,
);

/// Hides [meal] at once and deletes it (only this date) after
/// [recipeUndoTime], unless "Undo" was tapped. Works on after the page that
/// asked is gone.
void deleteMealLater(
  ProviderContainer container,
  ScaffoldMessengerState messenger,
  AppLocalizations l,
  Meal meal,
) {
  final hidden = container.read(mealsHiddenProvider.notifier);
  hidden.hide(meal.id);
  var undone = false;
  final timer = Timer(recipeUndoTime, () async {
    if (undone) return;
    final writer = container.read(mealWriterProvider);
    final failure = writer == null
        ? MealFailure.offline
        : await writer.delete(meal, MealScope.single);
    container.invalidate(mealWeekProvider);
    hidden.show(meal.id);
    // Gone already counts as deleted.
    if (failure == null || failure == MealFailure.gone) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(mealFailureText(l, failure))));
  });
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(l.mealsDeleted),
        persist: false,
        duration: recipeUndoTime,
        action: SnackBarAction(
          label: l.undo,
          onPressed: () {
            undone = true;
            timer.cancel();
            hidden.show(meal.id);
          },
        ),
      ),
    );
}

/// Puts ingredients on a shopping list with [send]: asks which list where
/// there are several, says what came on and offers to take it back.
Future<void> mealsToShopping(
  BuildContext context,
  WidgetRef ref,
  Future<MealTransfer> Function(MealWriter writer, int list) send,
) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  final sync = ref.read(syncProvider.notifier);
  final container = ProviderScope.containerOf(context, listen: false);
  final writer = ref.read(mealWriterProvider);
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
                  key: ValueKey('meals list ${list.id}'),
                  onPressed: () => Navigator.pop(context, list),
                  child: Text(list.name),
                ),
            ],
          ),
        );
  if (list == null) return;
  await ref.read(authProvider.future);
  final result = await send(writer, list.id);
  container.invalidate(mealWeekProvider);
  if (result.failure case final failure?) {
    say(mealFailureText(l, failure));
    return;
  }
  if (result.added.isEmpty && result.raised.isEmpty) {
    say(
      nothingTransferredText(
        l,
        skipped: result.skipped,
        usual: result.usual,
        none: l.mealsNothingToTransfer,
      ),
    );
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
        content: Text(mealTransferText(l, result, list.name)),
        action: SnackBarAction(
          label: l.undo,
          onPressed: () async {
            final failure = await writer.undoTransfer(result);
            container.invalidate(mealWeekProvider);
            say(
              failure == null
                  ? mealTransferUndoneText(l, result)
                  : mealFailureText(l, failure),
            );
            if (failure == null) unawaited(sync.syncNow());
          },
        ),
      ),
    );
}

/// What [transfer] did to the list called [list]: how many came on, how
/// many were there and got more, and how many were left as they were.
String mealTransferText(
  AppLocalizations l,
  MealTransfer transfer,
  String list,
) => [
  if (transfer.added.isNotEmpty)
    l.recipeTransferred(transfer.added.length, list),
  if (transfer.raised.isNotEmpty) l.mealTransferRaised(transfer.raised.length),
  if (transfer.skipped > 0) l.recipeTransferSkipped(transfer.skipped),
  if (transfer.usual > 0) l.kitchenTransferUsualSkipped(transfer.usual),
].join(' ');

/// What taking [transfer] back did.
String mealTransferUndoneText(AppLocalizations l, MealTransfer transfer) =>
    transfer.added.isEmpty
    ? l.mealTransferAmountsUndone
    : l.recipeTransferUndone;

/// Another week, read when it is shown and not kept: the one with [day]
/// (`YYYY-MM-DD`) in it.
final mealWeekProvider = FutureProvider.autoDispose.family<MealWeek, String>((
  ref,
  day,
) async {
  final api = ref.watch(apiClientProvider);
  if (api == null) {
    throw ApiException(ApiErrorKind.network);
  }
  final week = mealWeekOf(await readMealRows(api, day));
  if (week == null) throw ApiException(ApiErrorKind.protocol);
  return week;
});

/// A day of the week the meal plan shows; `null` for the week the device
/// holds. Forgotten when the page closes.
class MealsShownDay extends Notifier<String?> {
  @override
  String? build() => null;

  void show(String? day) => state = day;
}

final mealsShownDayProvider =
    NotifierProvider.autoDispose<MealsShownDay, String?>(MealsShownDay.new);

/// The household's today, `YYYY-MM-DD`.
String mealsToday(WidgetRef ref) =>
    dayKey(householdToday(ref.read(householdZoneProvider).value));

/// The meals planned for the household's today, from the week the device
/// holds.
final todayMealsProvider = Provider<List<Meal>>((ref) {
  final week = ref.watch(heldMealWeekProvider);
  if (week == null) return const [];
  final today = dayKey(householdToday(ref.watch(householdZoneProvider).value));
  final shown = ref.watch(mealTypesShownProvider).value ?? mealTypes;
  return week.on(today, shown);
});

/// The recipes planned in the week the device holds.
final plannedRecipesProvider = Provider<Set<int>>(
  (ref) => ref.watch(heldMealWeekProvider)?.recipes ?? const {},
);
