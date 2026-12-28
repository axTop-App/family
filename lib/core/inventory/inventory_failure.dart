import '../api/api_exception.dart';

/// Why something in the inventory did not go through.
enum InventoryFailure {
  /// No connection came about. Nothing was sent.
  offline,

  /// The request was sent and no answer came back.
  unanswered,

  /// The server cannot right now.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read the inventory, not write it.
  readOnly,

  /// The account may not read the inventory at all, or not any more.
  noAccess,

  /// Somebody else filed the thing and the account may only change its own.
  notOwner,

  /// The thing is deleted.
  itemGone,

  /// The date is done already, or deleted.
  dateGone,

  /// The reading is below the last one the server holds.
  odometerTooLow,

  /// The entry of the service log that was to be changed is deleted.
  logGone,

  /// The place chosen for the thing is deleted.
  locationGone,

  /// A place or a category of that name is there already.
  nameTaken,

  /// The place that was to be changed is deleted.
  placeGone,

  /// The category that was to be changed is deleted.
  categoryGone,

  /// The account may not read documents, so it attaches none.
  noDocuments,

  /// The document that was to be attached is deleted, or the account no
  /// longer sees it.
  documentGone,

  /// A thing takes no more receipts than it has.
  receiptsFull,

  /// The booking is linked with the thing in that role already.
  bookingLinked,

  /// The booking is deleted, or the account no longer sees it.
  bookingGone,

  /// The server does not take what was entered.
  invalid,

  /// Refused for a reason the app does not know.
  refused,
}

InventoryFailure inventoryFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? InventoryFailure.unanswered
          : InventoryFailure.offline;
    case ApiErrorKind.protocol:
      return InventoryFailure.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      return InventoryFailure.temporary;
    case ApiErrorKind.unauthorized:
      return InventoryFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => InventoryFailure.readOnly,
        'module_access_denied' => InventoryFailure.noAccess,
        'not_owner' => InventoryFailure.notOwner,
        // Attaching a document without the right to read documents.
        'cross_module_access' => InventoryFailure.noDocuments,
        _ => InventoryFailure.refused,
      };
    case ApiErrorKind.notFound:
      return error.reason == 'inventory_item_not_found'
          ? InventoryFailure.itemGone
          : InventoryFailure.dateGone;
    case ApiErrorKind.rejected:
      // An earlier try under the same key is still being carried out.
      if (error.reason == 'idempotency_in_progress') {
        return InventoryFailure.unanswered;
      }
      if (error.statusCode != 400) return InventoryFailure.refused;
      // The server names this case only in its wording.
      return (error.message ?? '').toLowerCase().contains('odometer')
          ? InventoryFailure.odometerTooLow
          : InventoryFailure.invalid;
  }
}

/// Why reading, filing, changing or deleting a thing did not go through.
InventoryFailure inventoryItemFailureOf(ApiException error) {
  if (error.kind == ApiErrorKind.rejected &&
      error.reason == 'inventory_selected_location_not_found') {
    return InventoryFailure.locationGone;
  }
  switch (error.reason) {
    case 'inventory_booking_already_linked':
      return InventoryFailure.bookingLinked;
    case 'inventory_booking_not_found':
      return InventoryFailure.bookingGone;
  }
  return switch (inventoryFailureOf(error)) {
    // These requests name no date and compare no reading.
    InventoryFailure.dateGone => InventoryFailure.refused,
    InventoryFailure.odometerTooLow => InventoryFailure.invalid,
    final failure => failure,
  };
}

/// Why filing, renaming, ordering or deleting a place or a category did
/// not go through.
InventoryFailure inventoryGroupFailureOf(ApiException error) {
  switch (error.reason) {
    case 'inventory_location_exists' || 'category_exists':
      return InventoryFailure.nameTaken;
    case 'inventory_location_not_found':
      return InventoryFailure.placeGone;
    case 'inventory_category_not_found':
      return InventoryFailure.categoryGone;
  }
  return switch (inventoryFailureOf(error)) {
    // These requests name no thing, no date and no reading.
    InventoryFailure.itemGone ||
    InventoryFailure.dateGone => InventoryFailure.refused,
    InventoryFailure.odometerTooLow => InventoryFailure.invalid,
    final failure => failure,
  };
}

/// Why reading the history of a thing or writing into its service log did
/// not go through.
InventoryFailure inventoryLogFailureOf(ApiException error) =>
    switch (inventoryFailureOf(error)) {
      // These requests name no date: what is not there is the entry.
      InventoryFailure.dateGone => InventoryFailure.logGone,
      final failure => failure,
    };
