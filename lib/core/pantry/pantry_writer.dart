import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import 'pantry.dart';

/// Why a change of the pantry did not go through.
enum PantryFailure {
  /// The server does not know the route yet (an older version).
  unsupported,

  /// No connection; nothing was sent.
  offline,

  /// Sent, but no answer came; it may have gone through.
  unanswered,

  /// The server could not do it just now.
  temporary,

  /// The device is signed out.
  signedOut,

  /// The account may read the pantry but not change it.
  readOnly,

  /// The account may not read it at all, or not any more.
  noAccess,

  /// The shopping list: the account may not write it.
  noShopping,

  /// The batch or product is gone.
  gone,

  /// Somebody else changed the batch since the device read it; the amount
  /// was not set.
  changed,

  /// The shopping list is gone.
  listGone,

  /// The place is gone.
  locationGone,

  /// A place of that name is there already.
  locationExists,

  /// The last place cannot go.
  locationLast,

  /// The product is in stock again and was not deleted.
  hasStock,

  /// Its batches changed since the person was asked; nothing was deleted.
  batchesChanged,

  /// Another product has this name and unit already.
  productExists,

  /// The two products are in different units.
  productUnits,

  /// The row chosen for a shopping item is gone.
  targetGone,

  /// The row chosen for a shopping item is in another unit.
  targetUnit,

  /// The server does not know the unit: one that came after its version.
  unitUnknown,

  /// The server does not take what was entered.
  invalid,

  /// Refused for a reason the app does not know.
  refused,
}

PantryFailure pantryFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? PantryFailure.unanswered
          : PantryFailure.offline;
    case ApiErrorKind.protocol:
      return PantryFailure.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      return PantryFailure.temporary;
    case ApiErrorKind.unauthorized:
      return PantryFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => PantryFailure.readOnly,
        'module_access_denied' => PantryFailure.noAccess,
        'cross_module_access' => PantryFailure.noShopping,
        _ => PantryFailure.refused,
      };
    case ApiErrorKind.notFound:
      return switch (error.reason) {
        'shopping_list_not_found' => PantryFailure.listGone,
        'pantry_location_not_found' => PantryFailure.locationGone,
        _ => PantryFailure.gone,
      };
    case ApiErrorKind.rejected:
      return switch (error.reason) {
        'pantry_location_exists' => PantryFailure.locationExists,
        'pantry_location_last' => PantryFailure.locationLast,
        'pantry_product_has_batches' => PantryFailure.hasStock,
        'pantry_product_batches_changed' => PantryFailure.batchesChanged,
        'pantry_product_exists' => PantryFailure.productExists,
        'pantry_product_unit_mismatch' => PantryFailure.productUnits,
        'pantry_target_not_found' => PantryFailure.targetGone,
        'pantry_unit_mismatch' => PantryFailure.targetUnit,
        'pantry_item_changed' => PantryFailure.changed,
        // The server says so only in its message.
        _ when (error.message ?? '').startsWith('Location not found') =>
          PantryFailure.locationGone,
        _ when error.fieldPaths.any((path) => path.endsWith('/unit')) =>
          PantryFailure.unitUnknown,
        _ when error.statusCode == 400 => PantryFailure.invalid,
        _ => PantryFailure.refused,
      };
  }
}

/// One shopping item as it goes into the pantry, or a part of one. It
/// joins the row [target], opens a row of its own with [createNew], and
/// with neither goes where the server finds it fitting. Servers before
/// v2.104.0 know neither.
typedef PantryImportRow = ({
  int item,
  double quantity,
  String unit,
  int? locationId,
  String? expiresOn,
  int? target,
  bool createNew,
});

/// What taking the shopping items into the pantry did: how many rows were
/// added or merged, how many the server passed over, and what undoes it.
typedef PantryImport = ({
  PantryFailure? failure,
  int stored,
  int skipped,
  List<Map<String, dynamic>> changes,
});

/// What the form holds.
typedef PantryDraft = ({
  String name,
  double quantity,
  String unit,
  int? locationId,
  String category,
  String? expiresOn,
  String? purchasedOn,
  double? minQuantity,
  String? notes,
});

/// A product or a batch to put on a shopping list, with the amount as
/// the list shows it.
typedef PantryWanted = ({int? product, int? item, String? quantity});

/// What putting things on a shopping list did.
typedef PantryTransfer = ({
  PantryFailure? failure,
  List<int> added,
  int skipped,
});

/// What taking an amount out of a batch came to.
class PantryTake {
  const PantryTake({this.failure, this.taken = 0, this.left});

  final PantryFailure? failure;

  /// How much the server took: less than asked where less was there.
  final double taken;

  /// What the batch holds now; `null` where the server did not say.
  final double? left;
}

/// Changes the pantry and its places, and puts what runs short on a
/// shopping list. Only with a connection.
class PantryWriter {
  PantryWriter({
    required this.api,
    required this.store,
    required this.sessionEnded,
    required this.refreshRights,
  });

  final ApiClient api;
  final AreaStore store;
  final Future<void> Function() sessionEnded;
  final Future<void> Function() refreshRights;

  /// Adds a batch, or changes [item] as a whole. The minimum belongs to the
  /// product and goes along only where [minChanged]; the day it was bought
  /// only where [boughtChanged], as older servers do not know it.
  Future<PantryFailure?> save(
    PantryDraft draft, {
    int? item,
    bool minChanged = true,
    bool boughtChanged = false,
  }) {
    final body = {
      'name': draft.name,
      'quantity': draft.quantity,
      'unit': draft.unit,
      'location_id': draft.locationId,
      'category': draft.category,
      'expires_on': draft.expiresOn,
      'notes': draft.notes,
      if (boughtChanged) 'purchased_on': draft.purchasedOn,
      if (minChanged) 'min_quantity': draft.minQuantity,
    };
    return _write(
      () => item == null
          ? api.post('/pantry', body: body, idempotencyKey: const Uuid().v4())
          : api.put('/pantry/$item', body: body),
    );
  }

  /// Sets the amount of [item]. With [version], the one the amount was
  /// reckoned from, the server refuses where somebody else was faster
  /// ([PantryFailure.changed]). Answers the version the batch has now, where
  /// the server counts them.
  Future<({PantryFailure? failure, int? version})> setQuantity(
    int item,
    double quantity, {
    int? version,
  }) async {
    Object? answer;
    final failure = await _write(() async {
      answer = await api.patch(
        '/pantry/$item',
        body: {'quantity': quantity, 'expected_version': ?version},
      );
    });
    final data = answer is Map ? (answer as Map)['data'] : null;
    final now = data is Map ? data['version'] : null;
    return (failure: failure, version: now is int ? now : null);
  }

  /// Takes [amount] out of the batch [item]: the server subtracts, so two
  /// people taking from one batch both count, and more than is there leaves
  /// 0. Answers how much was really taken and how much is left. [key] names
  /// the try: sent again after an answer that got lost, it is booked once.
  Future<PantryTake> take(
    int item,
    double amount, {
    required String key,
  }) async {
    Object? answer;
    // A server before v2.99 has no such route: its 404 is a page of the
    // web server, without the sentence the API gives for an item that is gone.
    var missing = false;
    final failure = await _write(() async {
      try {
        answer = await api.post(
          '/pantry/$item/take',
          body: {'amount': amount},
          idempotencyKey: key,
        );
      } on ApiException catch (error) {
        missing =
            error.statusCode == 404 &&
            error.message == null &&
            error.reason == null;
        rethrow;
      }
    });
    if (missing) return const PantryTake(failure: PantryFailure.unsupported);
    if (failure != null) return PantryTake(failure: failure);
    final map = switch (answer) {
      final Map<String, dynamic> map => map,
      _ => const <String, dynamic>{},
    };
    final taken = map['taken'];
    final data = map['data'];
    final left = data is Map ? data['quantity'] : null;
    return PantryTake(
      taken: taken is num ? taken.toDouble() : 0,
      left: left is num ? left.toDouble() : null,
    );
  }

  /// Puts back what a take took; the server adds, so what somebody did
  /// meanwhile stays.
  Future<PantryFailure?> undoTake(int item, double amount) => _write(
    () => api.post('/pantry/$item/take/undo', body: {'amount': amount}),
  );

  Future<PantryFailure?> delete(int item) =>
      _write(() => api.delete('/pantry/$item'));

  /// Deletes a product that has no batches left, or with [batches] one that
  /// has exactly so many, together with them. Servers before v2.104.0 know
  /// only the first.
  Future<PantryFailure?> deleteProduct(int product, {int batches = 0}) =>
      _write(
        () => api.delete(
          '/pantry/products/$product',
          query: {if (batches > 0) 'batches': '$batches'},
        ),
      );

  /// Changes [product] for all its batches at once: only what is in
  /// [changes] (`name`, `unit`, `category`, `min_quantity`). Amounts stay as
  /// they are, also under a new unit.
  Future<PantryFailure?> editProduct(
    int product,
    Map<String, dynamic> changes,
  ) => _write(() => api.patch('/pantry/products/$product', body: changes));

  /// Moves the batches and recipe links of [product] to [into], which keeps
  /// its name; [product] is gone afterwards.
  Future<PantryFailure?> mergeProduct(int product, {required int into}) =>
      _write(
        () => api.post('/pantry/products/$product/merge', body: {'into': into}),
      );

  Future<PantryFailure?> addLocation(String name, {String? icon}) => _write(
    () => api.post('/pantry/locations', body: {'name': name, 'icon': ?icon}),
  );

  /// Gives a place another icon; the name does not go along, so that it
  /// cannot undo a rename. Servers before v2.104.0 refuse it.
  Future<PantryFailure?> chooseLocationIcon(
    PantryLocation location,
    String icon,
  ) => _write(
    () => api.put('/pantry/locations/${location.id}', body: {'icon': icon}),
  );

  Future<PantryFailure?> renameLocation(PantryLocation location, String name) =>
      _write(
        () => api.put('/pantry/locations/${location.id}', body: {'name': name}),
      );

  Future<PantryFailure?> reorderLocations(List<int> order) => _write(
    () => api.patch('/pantry/locations/reorder', body: {'order': order}),
  );

  Future<PantryFailure?> deleteLocation(int location) =>
      _write(() => api.delete('/pantry/locations/$location'));

  /// Puts [wanted] on the list [list], what is open there already not
  /// twice.
  Future<PantryTransfer> toShoppingList(
    int list,
    List<PantryWanted> wanted,
  ) async {
    Object? answer;
    final failure = await _write(() async {
      answer = await api.post(
        '/shopping/$list/import-pantry',
        body: {
          'items': [
            for (final w in wanted)
              {
                if (w.product != null) 'pantry_product_id': w.product,
                if (w.product == null) 'pantry_item_id': w.item,
                if (w.quantity != null) 'quantity': w.quantity,
              },
          ],
        },
      );
    }, reread: false);
    final data = answer is Map ? (answer as Map)['data'] : null;
    final added = data is Map ? data['added_ids'] : null;
    return (
      failure: failure,
      added: [
        if (added is List)
          for (final id in added)
            if (id is int) id,
      ],
      skipped: data is Map && data['skipped'] is int
          ? data['skipped'] as int
          : 0,
    );
  }

  /// Takes the [items] a transfer put on the list off again.
  Future<PantryFailure?> undoTransfer(List<int> items) => _write(
    () => api.post('/shopping/items/undo-transfer', body: {'ids': items}),
    reread: false,
  );

  /// Takes the checked shopping items of [list] into the pantry, each with
  /// its amount, unit and place. The server takes only what is checked
  /// there. [changes] undo it again.
  Future<PantryImport> importShopping(
    int list,
    List<PantryImportRow> rows,
  ) async {
    Object? answer;
    var failure = await _write(() async {
      answer = await api.post(
        '/pantry/import-shopping',
        body: {
          'list_id': list,
          'items': [
            for (final row in rows)
              {
                'shopping_item_id': row.item,
                'quantity': row.quantity,
                'unit': row.unit,
                'location_id': row.locationId,
                'expires_on': ?row.expiresOn,
                'target_item_id': ?row.target,
                if (row.createNew) 'create_new': true,
              },
          ],
        },
      );
    });
    // The server names neither the list nor the place it did not find.
    if (failure == PantryFailure.gone) failure = PantryFailure.listGone;
    final data = answer is Map ? (answer as Map)['data'] : null;
    int count(String key) =>
        data is Map && data[key] is int ? data[key] as int : 0;
    return (
      failure: failure,
      stored: count('added') + count('merged'),
      skipped: count('skipped'),
      changes: [
        if (data is Map && data['changes'] is List)
          for (final change in data['changes'] as List)
            if (change is Map) Map<String, dynamic>.from(change),
      ],
    );
  }

  /// Takes back what [importShopping] did: new rows go, merged amounts are
  /// taken off again.
  Future<PantryFailure?> undoImport(List<Map<String, dynamic>> changes) =>
      _write(
        () => api.post(
          '/pantry/import-shopping/undo',
          body: {'changes': changes},
        ),
      );

  /// Reads the pantry again, so that what was done shows at once. A read
  /// that fails leaves what the device held; the next sync tells.
  Future<void> reread() async {
    try {
      await store.replace(
        pantryArea,
        await readPantryRows(api),
        idOf: pantryRowId,
      );
    } on ApiException {
      // Shown as it was until the next sync.
    }
  }

  Future<PantryFailure?> _write(
    Future<void> Function() send, {
    bool reread = true,
  }) async {
    try {
      await send();
    } on ApiException catch (error) {
      final failure = pantryFailureOf(error);
      switch (failure) {
        case PantryFailure.signedOut:
          await sessionEnded();
          return failure;
        case PantryFailure.readOnly ||
            PantryFailure.noAccess ||
            PantryFailure.noShopping:
          await refreshRights();
        default:
          break;
      }
      // Somebody else changed it, or it may have gone through: the device
      // shows how the pantry stands now.
      if (reread && failure != PantryFailure.offline) await this.reread();
      return failure;
    }
    if (reread) await this.reread();
    return null;
  }
}
