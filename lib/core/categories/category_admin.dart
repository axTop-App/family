import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';

/// Why a category could not be added, renamed, moved or deleted.
enum CategoryFailure {
  /// No connection to the server.
  offline,

  /// The account may only read the area.
  notAllowed,

  /// Another category has this name already (`category_exists`).
  exists,

  /// Entries still carry it (`category_in_use`); see the count.
  inUse,

  /// The household keeps at least one (`category_last`).
  last,

  /// It is gone already.
  gone,

  /// The server no longer knows this device.
  ended,

  /// Refused for another reason; the server's text is the detail.
  refused,
}

class CategoryException implements Exception {
  const CategoryException(this.failure, {this.detail, this.count = 0});

  final CategoryFailure failure;
  final String? detail;

  /// How many entries carry the category, for [CategoryFailure.inUse].
  final int count;

  @override
  String toString() => 'CategoryException(${failure.name}, $detail)';
}

/// Adds, renames, orders and deletes the categories of one area for the
/// whole household, at once and not through the waiting changes. A
/// category is named by its key as text, also where the server counts.
abstract interface class CategoryAdmin {
  /// Reads the categories from the server onto the device.
  Future<void> refresh();

  Future<void> add(String name);

  Future<void> rename(String key, String name);

  /// Puts the categories in the order of [keys].
  Future<void> reorder(List<String> keys);

  /// Deletes a category; one that is gone already counts as deleted.
  Future<void> remove(String key);
}

/// The admin of an area whose categories carry an icon of the household's
/// choice (Yuvomi 2.104.0).
abstract interface class CategoryIconAdmin implements CategoryAdmin {
  Future<void> addWithIcon(String name, String icon);

  /// Gives a category another icon; its name does not go along.
  Future<void> chooseIcon(String key, String icon);
}

/// Sends [send] for a category admin and turns what the server refuses
/// into a [CategoryException]; [goneReason] is the area's "not found",
/// [existsReason] its "name taken".
Future<dynamic> callCategoryApi(
  Ref ref,
  Future<dynamic> Function(ApiClient api) send, {
  required String goneReason,
  String existsReason = 'category_exists',
}) async {
  var api = ref.read(apiClientProvider);
  if (api == null) {
    // The sign-in may still be on its way when the page opens.
    await ref.read(authProvider.future);
    api = ref.read(apiClientProvider);
  }
  if (api == null) throw const CategoryException(CategoryFailure.ended);
  try {
    return await send(api);
  } on ApiException catch (e) {
    if (e.kind == ApiErrorKind.unauthorized) {
      await ref.read(authProvider.notifier).sessionEnded();
      throw const CategoryException(CategoryFailure.ended);
    }
    if (e.isTransient) throw const CategoryException(CategoryFailure.offline);
    if (e.reason == goneReason) {
      throw const CategoryException(CategoryFailure.gone);
    }
    if (e.reason == existsReason) {
      throw const CategoryException(CategoryFailure.exists);
    }
    throw switch (e.reason) {
      'category_in_use' => CategoryException(
        CategoryFailure.inUse,
        count: e.count ?? 0,
      ),
      'category_last' => const CategoryException(CategoryFailure.last),
      _ when e.kind == ApiErrorKind.forbidden => const CategoryException(
        CategoryFailure.notAllowed,
      ),
      _ => CategoryException(CategoryFailure.refused, detail: e.message),
    };
  }
}

/// Deletes through [remove]; a category that is gone already counts as
/// deleted, as in the web app.
Future<void> removeCategory(Future<void> Function() remove) async {
  try {
    await remove();
  } on CategoryException catch (e) {
    if (e.failure != CategoryFailure.gone) rethrow;
  }
}
