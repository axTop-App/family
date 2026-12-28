import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/areas/area_providers.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/documents/document_draft.dart' show documentNameMax;
import '../../core/documents/documents_held.dart';
import '../../core/inventory/inventory.dart';
import '../../core/inventory/inventory_failure.dart';
import '../../core/inventory/inventory_writer.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../l10n/app_localizations.dart';
import 'inventory_receipt_sheets.dart' show ReceiptChoice;
import '../../core/look/clock.dart' show numberLocale;

/// Writes the inventory on the server; `null` while nobody is signed in.
final inventoryWriterProvider = Provider<InventoryWriter?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return InventoryWriter(
    api: api,
    store: ref.watch(areaStoreProvider),
    refresh: () => ref.read(syncProvider.notifier).syncNow(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    photos: ref.watch(inventoryPhotosProvider),
  );
});

/// Reads the history of a thing while its page is open; answers why that
/// did not go through, `null` when it did. The history itself lies among
/// the rows of the inventory.
final inventoryHistoryLoadProvider = FutureProvider.autoDispose
    .family<InventoryFailure?, int>((ref, id) async {
      final writer = ref.watch(inventoryWriterProvider);
      if (writer == null) return InventoryFailure.signedOut;
      return writer.readHistory(id);
    });

/// The photo of a thing where the device holds it: asked for by the number
/// of the thing and by what names its photo.
final inventoryPhotoFileProvider = FutureProvider.autoDispose
    .family<File?, (int, String)>((ref, photo) async {
      final (id, key) = photo;
      try {
        return await ref.watch(inventoryPhotosProvider).file(id, key);
      } on Exception {
        return null;
      }
    });

/// What the app says when something in the inventory did not go through.
String inventoryFailureText(AppLocalizations l, InventoryFailure failure) =>
    switch (failure) {
      InventoryFailure.offline => l.noteFailOffline,
      InventoryFailure.unanswered => l.noteFailUnanswered,
      InventoryFailure.temporary => l.noteFailTemporary,
      InventoryFailure.signedOut => l.noteFailSignedOut,
      InventoryFailure.readOnly => l.inventoryFailReadOnly,
      InventoryFailure.noAccess => l.inventoryFailNoAccess,
      InventoryFailure.notOwner => l.inventoryFailNotOwner,
      InventoryFailure.itemGone => l.inventoryFailItemGone,
      InventoryFailure.dateGone => l.inventoryFailDateGone,
      InventoryFailure.odometerTooLow => l.inventoryFailOdometerTooLow,
      InventoryFailure.logGone => l.inventoryFailLogGone,
      InventoryFailure.locationGone => l.inventoryFailLocationGone,
      InventoryFailure.nameTaken => l.inventoryFailNameTaken,
      InventoryFailure.placeGone => l.inventoryFailPlaceGone,
      InventoryFailure.categoryGone => l.inventoryFailCategoryGone,
      InventoryFailure.noDocuments => l.inventoryFailNoDocuments,
      InventoryFailure.documentGone => l.inventoryFailDocumentGone,
      InventoryFailure.receiptsFull => l.inventoryFailReceiptsFull(
        inventoryReceiptsMax,
      ),
      InventoryFailure.bookingLinked => l.inventoryFailBookingLinked,
      InventoryFailure.bookingGone => l.budgetWriteGone,
      InventoryFailure.invalid => l.inventoryFailInvalid,
      InventoryFailure.refused => l.noteFailRefused,
    };

/// The name of a category: the app's own for the built-in ones, else the
/// one the household gave it.
String inventoryCategoryName(AppLocalizations l, InventoryCategory? category) {
  if (category == null) return l.inventoryCategoryUnknown;
  if (category.builtIn) {
    switch (category.key) {
      case 'electronics':
        return l.inventoryCategoryElectronics;
      case 'vehicles':
        return l.inventoryCategoryVehicles;
      case 'household':
        return l.inventoryCategoryHousehold;
      case 'sports':
        return l.inventoryCategorySports;
      case 'other':
        return l.inventoryCategoryOther;
    }
  }
  return category.name ?? category.key;
}

String inventoryStatusName(AppLocalizations l, String status) =>
    switch (status) {
      'active' => l.inventoryStatusActive,
      'sold' => l.inventoryStatusSold,
      'disposed' => l.inventoryStatusDisposed,
      'lost' => l.inventoryStatusLost,
      _ => status,
    };

String inventoryConditionName(AppLocalizations l, String condition) =>
    switch (condition) {
      'new' => l.inventoryConditionNew,
      'good' => l.inventoryConditionGood,
      'fair' => l.inventoryConditionFair,
      'poor' => l.inventoryConditionPoor,
      _ => condition,
    };

/// A day of the inventory in the app's language, always with its year.
String inventoryDay(AppLocalizations l, DateTime day) =>
    DateFormat.yMMMd(l.localeName).format(day);

/// How far off a day is: "überfällig", "heute", "morgen", "in 12 Tagen".
String inventoryDistance(AppLocalizations l, int days) => switch (days) {
  < 0 => l.inventoryDueOverdue,
  0 => l.today.toLowerCase(),
  1 => l.tomorrow.toLowerCase(),
  _ => l.wasteInDays(days),
};

/// The line of a thing in the list that says what is pressing.
String deadlineText(AppLocalizations l, Deadline deadline) {
  final label = deadline.label;
  if (label == null) {
    final day = inventoryDay(l, deadline.day);
    return deadline.days < 0
        ? l.inventoryWarrantyEnded(day)
        : l.inventoryWarrantyUntil(day);
  }
  return l.inventoryDueLine(label, inventoryDistance(l, deadline.days));
}

/// What a booking is to the thing it is linked to, in the app's language.
String inventoryRoleName(AppLocalizations l, String role) => switch (role) {
  'refund' => l.inventoryRoleRefund,
  'instalment' => l.inventoryRoleInstalment,
  'maintenance' => l.inventoryRoleMaintenance,
  'accessory' => l.inventoryRoleAccessory,
  _ => l.inventoryRolePurchase,
};

/// A price with its currency, written as the household's region does.
String inventoryPrice(AppLocalizations l, num price, String? currency) =>
    NumberFormat.simpleCurrency(
      locale: numberLocale(l.localeName),
      name: currency ?? 'EUR',
    ).format(price);

/// A reading with its unit, written as the household's region does:
/// "84.500 km".
String inventoryReading(AppLocalizations l, int value, String? unit) =>
    '${NumberFormat.decimalPattern(numberLocale(l.localeName)).format(value)} ${unit ?? 'km'}';

/// What a receipt of the thing called [item] is called unless the person
/// says otherwise, cut where it would be longer than a document may be
/// called.
String receiptName(AppLocalizations l, String item) {
  final room = documentNameMax - l.inventoryReceiptName('').length;
  final name = item.trim();
  return l.inventoryReceiptName(
    name.length > room ? name.substring(0, room).trimRight() : name,
  );
}

/// The documents the device holds that can be attached to a thing: those
/// that are not put aside and not among [attached], by name, each with the
/// folder it lies in and the day it was filed, which [day] puts in words.
List<ReceiptChoice> receiptChoices(
  DocumentsHeld held, {
  required Set<int> attached,
  required String Function(DateTime day) day,
}) {
  final paths = held.paths;
  final choices = [
    for (final document in held.current)
      if (!attached.contains(document.id))
        (
          id: document.id,
          name: document.name,
          detail: [
            ?paths[document.folderId],
            if (document.createdAt case final created?) day(created.toLocal()),
          ].join(' · '),
        ),
  ];
  return choices
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}
