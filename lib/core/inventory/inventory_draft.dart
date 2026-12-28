// A thing of the inventory as a form holds it while it is filed or
// changed: what was typed, what is missing, and the body the server gets.

import 'dart:convert';

import '../areas/day_keys.dart';
import 'inventory.dart' show photoKeyOf;

/// The limits of the server.
const inventoryNameMax = 200;
const inventoryShortMax = 100;
const inventoryNotesMax = 5000;
const inventoryWarrantyMax = 600;
const trackedDateLabelMax = 100;
const trackedDateOffsetMax = 365;
const trackedDateMonthsMax = 600;
const trackedDatesMax = 10;

/// How many days before a date the household is reminded where nothing is
/// said.
const trackedDateOffsetDefault = 30;

const inventoryConditions = ['new', 'good', 'fair', 'poor'];
const inventoryStatuses = ['active', 'sold', 'disposed', 'lost'];
const inventoryOdometerUnits = ['km', 'mi'];

/// The category a thing has where none is chosen, or where the chosen one
/// is gone.
const inventoryCategoryOther = 'other';

/// What the server works out for a thing or keeps apart from its fields.
/// A change does not send it back.
const _notSent = {
  'id',
  'created_by',
  'created_at',
  'updated_at',
  'category_name',
  'category_icon',
  'category_label_key',
  'location_path',
  'attachments',
  'linked_entries',
  'linked_entries_total',
  'tracked_dates',
};

/// What goes back to the server for a thing whose fields stay as they
/// are: [read] as the server answered it, without what the server works
/// out itself and without the dates, which stay where none are sent.
Map<String, dynamic> inventoryGiveBack(Map<String, dynamic> read) => {
  for (final entry in read.entries)
    if (!_notSent.contains(entry.key)) entry.key: entry.value,
};

String? _orNull(String text) => text.trim().isEmpty ? null : text.trim();

String _text(Object? value) => value is String ? value : '';

String _number(Object? value) => switch (value) {
  final int whole => '$whole',
  final num other =>
    other == other.roundToDouble() ? '${other.round()}' : '$other',
  _ => '',
};

/// A price as a form shows it: whole, or with the two digits of money
/// where they say all of it.
String _amount(Object? value) {
  if (value is! num) return '';
  if (value == value.roundToDouble()) return '${value.round()}';
  final cents = value * 100;
  return (cents - cents.roundToDouble()).abs() < 1e-6
      ? value.toStringAsFixed(2)
      : '$value';
}

/// A whole number as a person types it; `null` for what is none.
int? _whole(String text) => int.tryParse(text.trim());

/// Why a date cannot be taken as it stands.
enum TrackedDateFault {
  labelMissing,
  labelTooLong,
  dayMissing,

  /// The days before are no whole number from 0 to 365.
  offset,

  /// The months are no whole number from 1 to 600.
  months,

  /// The distance is no whole number above 0.
  distance,
}

/// A date of a thing as its sheet holds it.
class TrackedDateDraft {
  const TrackedDateDraft({
    this.label = '',
    this.day,
    this.offset = '$trackedDateOffsetDefault',
    this.months = '',
    this.distance = '',
  });

  /// A date as the server names it; `null` for what is none.
  static TrackedDateDraft? of(Object? row) {
    if (row is! Map) return null;
    return TrackedDateDraft(
      label: _text(row['label']),
      day: parseDayKey(row['date']),
      offset: row['reminder_offset_days'] is int
          ? '${row['reminder_offset_days']}'
          : '$trackedDateOffsetDefault',
      months: _number(row['interval_months']),
      distance: _number(row['interval_distance']),
    );
  }

  /// What [toStash] kept.
  factory TrackedDateDraft.stashed(Map<String, dynamic> held) =>
      TrackedDateDraft(
        label: _text(held['label']),
        day: parseDayKey(held['day']),
        offset: _text(held['offset']),
        months: _text(held['months']),
        distance: _text(held['distance']),
      );

  Map<String, dynamic> toStash() => {
    'label': label,
    if (day case final day?) 'day': dayKey(day),
    'offset': offset,
    'months': months,
    'distance': distance,
  };

  final String label;
  final DateTime? day;

  /// How many days before the household is reminded, as typed. Empty
  /// counts as the default.
  final String offset;

  /// After how many months it comes again, as typed. Empty: once.
  final String months;

  /// After what distance it comes again, as typed. Empty: not by distance.
  final String distance;

  int get offsetDays =>
      offset.trim().isEmpty ? trackedDateOffsetDefault : _whole(offset) ?? -1;

  int? get intervalMonths => months.trim().isEmpty ? null : _whole(months);

  TrackedDateFault? get fault {
    if (label.trim().isEmpty) return TrackedDateFault.labelMissing;
    if (label.trim().length > trackedDateLabelMax) {
      return TrackedDateFault.labelTooLong;
    }
    if (day == null) return TrackedDateFault.dayMissing;
    if (offsetDays < 0 || offsetDays > trackedDateOffsetMax) {
      return TrackedDateFault.offset;
    }
    if (months.trim().isNotEmpty) {
      final value = _whole(months);
      if (value == null || value < 1 || value > trackedDateMonthsMax) {
        return TrackedDateFault.months;
      }
    }
    if (distance.trim().isNotEmpty) {
      final value = _whole(distance);
      if (value == null || value < 1) return TrackedDateFault.distance;
    }
    return null;
  }

  Map<String, dynamic> toBody() => {
    'label': label.trim(),
    'date': day == null ? null : dayKey(day!),
    'reminder_offset_days': offsetDays,
    'interval_months': intervalMonths,
    'interval_distance': distance.trim().isEmpty ? null : _whole(distance),
  };
}

/// Why a thing cannot be sent as it stands.
enum InventoryDraftFault {
  nameMissing,
  nameTooLong,

  /// Brand, model, serial number, account or vendor is too long.
  textTooLong,
  notesTooLong,

  /// The price is no number from 0 on.
  price,

  /// The warranty is no whole number of months from 0 to 600.
  warranty,

  /// The reading is no whole number from 0 on.
  odometer,
  tooManyDates,
}

/// A thing as its form holds it.
class InventoryDraft {
  const InventoryDraft({
    this.name = '',
    this.category = inventoryCategoryOther,
    this.locationId,
    this.status = 'active',
    this.condition = 'good',
    this.brand = '',
    this.model = '',
    this.serial = '',
    this.account = '',
    this.vendor = '',
    this.purchaseDate,
    this.price = '',
    this.warranty = '',
    this.odometer = '',
    this.odometerUnit = 'km',
    this.odometerOn,
    this.notes = '',
    this.photo,
    this.dates = const [],
  });

  /// The thing as the server answers it.
  factory InventoryDraft.of(Map<String, dynamic> row) {
    final photo = row['photo_data'];
    final category = row['category'];
    final place = row['location_id'];
    final status = row['status'];
    final condition = row['condition'];
    final unit = row['odometer_unit'];
    final dates = row['tracked_dates'];
    return InventoryDraft(
      name: _text(row['name']),
      category: category is String && category.isNotEmpty
          ? category
          : inventoryCategoryOther,
      locationId: place is int ? place : null,
      // A value the app does not know stays: a newer server may have it.
      status: status is String && status.isNotEmpty ? status : 'active',
      condition: condition is String && condition.isNotEmpty
          ? condition
          : 'good',
      brand: _text(row['brand']),
      model: _text(row['model']),
      serial: _text(row['serial_number']),
      account: _text(row['account_username']),
      vendor: _text(row['vendor']),
      purchaseDate: parseDayKey(row['purchase_date']),
      price: _amount(row['purchase_price']),
      warranty: _number(row['warranty_months']),
      odometer: _number(row['odometer']),
      odometerUnit: unit is String && unit.isNotEmpty ? unit : 'km',
      odometerOn: parseDayKey(row['odometer_on']),
      notes: _text(row['notes']),
      photo: photo is String && photo.isNotEmpty ? photo : null,
      dates: [
        for (final entry in dates is List ? dates : const <Object?>[])
          ?TrackedDateDraft.of(entry),
      ],
    );
  }

  /// What [toStash] kept, as it was typed.
  factory InventoryDraft.stashed(Map<String, dynamic> held) => InventoryDraft(
    name: _text(held['name']),
    category: held['category'] as String? ?? inventoryCategoryOther,
    locationId: held['locationId'] as int?,
    status: held['status'] as String? ?? 'active',
    condition: held['condition'] as String? ?? 'good',
    brand: _text(held['brand']),
    model: _text(held['model']),
    serial: _text(held['serial']),
    account: _text(held['account']),
    vendor: _text(held['vendor']),
    purchaseDate: parseDayKey(held['purchaseDate']),
    price: _text(held['price']),
    warranty: _text(held['warranty']),
    odometer: _text(held['odometer']),
    odometerUnit: held['odometerUnit'] as String? ?? 'km',
    odometerOn: parseDayKey(held['odometerOn']),
    notes: _text(held['notes']),
    photo: held['photo'] as String?,
    dates: [
      for (final date in held['dates'] as List? ?? const [])
        if (date is Map<String, dynamic>) TrackedDateDraft.stashed(date),
    ],
  );

  /// Everything the form holds, to open it with again.
  Map<String, dynamic> toStash() => {
    'name': name,
    'category': category,
    'locationId': locationId,
    'status': status,
    'condition': condition,
    'brand': brand,
    'model': model,
    'serial': serial,
    'account': account,
    'vendor': vendor,
    if (purchaseDate case final day?) 'purchaseDate': dayKey(day),
    'price': price,
    'warranty': warranty,
    'odometer': odometer,
    'odometerUnit': odometerUnit,
    if (odometerOn case final day?) 'odometerOn': dayKey(day),
    'notes': notes,
    'photo': photo,
    'dates': [for (final date in dates) date.toStash()],
  };

  final String name;
  final String category;
  final int? locationId;
  final String status;
  final String condition;
  final String brand;
  final String model;
  final String serial;
  final String account;
  final String vendor;
  final DateTime? purchaseDate;

  /// As typed, with a comma or a point.
  final String price;

  /// The months of the warranty, as typed.
  final String warranty;

  /// The reading, as typed.
  final String odometer;
  final String odometerUnit;
  final DateTime? odometerOn;
  final String notes;

  /// The photo as the server takes it, a data URL; `null` for none.
  final String? photo;
  final List<TrackedDateDraft> dates;

  num? get _price {
    final value = num.tryParse(price.trim().replaceAll(',', '.'));
    return value == null || value.isNaN || value.isInfinite ? null : value;
  }

  /// Nothing, or a number from 0 on.
  bool get priceFits => price.trim().isEmpty || (_price ?? -1) >= 0;

  /// Nothing, or whole months from 0 to 600.
  bool get warrantyFits {
    if (warranty.trim().isEmpty) return true;
    final value = _whole(warranty);
    return value != null && value >= 0 && value <= inventoryWarrantyMax;
  }

  /// Nothing, or a whole number from 0 on.
  bool get odometerFits =>
      odometer.trim().isEmpty || (_whole(odometer) ?? -1) >= 0;

  /// What is missing or does not fit. [prices] says whether the account
  /// sees prices, [tracksOdometer] whether the category has a reading:
  /// what the form does not show is not checked.
  InventoryDraftFault? fault({
    required bool prices,
    required bool tracksOdometer,
  }) {
    if (name.trim().isEmpty) return InventoryDraftFault.nameMissing;
    if (name.trim().length > inventoryNameMax) {
      return InventoryDraftFault.nameTooLong;
    }
    for (final text in [brand, model, serial, account, vendor]) {
      if (text.trim().length > inventoryShortMax) {
        return InventoryDraftFault.textTooLong;
      }
    }
    if (notes.trim().length > inventoryNotesMax) {
      return InventoryDraftFault.notesTooLong;
    }
    if (prices && !priceFits) return InventoryDraftFault.price;
    if (!warrantyFits) return InventoryDraftFault.warranty;
    if (tracksOdometer && !odometerFits) return InventoryDraftFault.odometer;
    if (dates.length > trackedDatesMax) return InventoryDraftFault.tooManyDates;
    return null;
  }

  /// The fields of the form as the server takes them. What the form does
  /// not show is left out: the price without the right to see it, the
  /// reading in a category that has none.
  Map<String, dynamic> _fields({
    required bool prices,
    required bool tracksOdometer,
  }) {
    final reading = _whole(odometer);
    return {
      'name': name.trim(),
      'category': category,
      'location_id': locationId,
      'status': status,
      'condition': condition,
      'brand': _orNull(brand),
      'model': _orNull(model),
      'serial_number': _orNull(serial),
      'account_username': _orNull(account),
      'vendor': _orNull(vendor),
      'purchase_date': purchaseDate == null ? null : dayKey(purchaseDate!),
      if (prices) 'purchase_price': price.trim().isEmpty ? null : _price,
      'warranty_months': warranty.trim().isEmpty ? null : _whole(warranty),
      if (tracksOdometer) ...{
        'odometer': reading,
        // Unit and day go with a reading only.
        'odometer_unit': reading == null ? null : odometerUnit,
        'odometer_on': reading == null || odometerOn == null
            ? null
            : dayKey(odometerOn!),
      },
      'notes': _orNull(notes),
    };
  }

  List<Map<String, dynamic>> get _dates => [
    for (final date in dates) date.toBody(),
  ];

  /// What the server gets. For a thing that exists, [read] is what the
  /// server answered when the form opened: the server replaces every field,
  /// so what the form does not offer (the currency, a field the app does
  /// not know, the reading where the device knows of none for the
  /// category) goes back as it came. The photo always goes along, because
  /// left out the server removes it; a new thing names one only where it
  /// has one. The dates go along only where they differ from [read]: sent,
  /// the server files all of them anew.
  Map<String, dynamic> body({
    Map<String, dynamic>? read,
    required bool prices,
    required bool tracksOdometer,
  }) {
    final fields = _fields(prices: prices, tracksOdometer: tracksOdometer);
    final sent = _dates;
    if (read == null) {
      return {...fields, 'photo_data': ?photo, 'tracked_dates': sent};
    }
    final before = InventoryDraft.of(read)._dates;
    return {
      ...inventoryGiveBack(read),
      ...fields,
      'photo_data': photo,
      if (jsonEncode(sent) != jsonEncode(before)) 'tracked_dates': sent,
    };
  }

  /// What tells this draft from another one: whether something changed
  /// since the form opened, and whether a second try sends the same.
  String print({required bool prices, required bool tracksOdometer}) =>
      jsonEncode([
        _fields(prices: prices, tracksOdometer: tracksOdometer),
        _dates,
        // Not the photo itself: what tells it from another one.
        photoKeyOf(photo),
        // Typed and not sendable is a change as well.
        if (prices && !priceFits) price.trim(),
        if (!warrantyFits) warranty.trim(),
        if (tracksOdometer && !odometerFits) odometer.trim(),
      ]);

  InventoryDraft copyWith({
    String? name,
    String? category,
    int? Function()? locationId,
    String? status,
    String? condition,
    String? brand,
    String? model,
    String? serial,
    String? account,
    String? vendor,
    DateTime? Function()? purchaseDate,
    String? price,
    String? warranty,
    String? odometer,
    String? odometerUnit,
    DateTime? Function()? odometerOn,
    String? notes,
    String? Function()? photo,
    List<TrackedDateDraft>? dates,
  }) => InventoryDraft(
    name: name ?? this.name,
    category: category ?? this.category,
    locationId: locationId == null ? this.locationId : locationId(),
    status: status ?? this.status,
    condition: condition ?? this.condition,
    brand: brand ?? this.brand,
    model: model ?? this.model,
    serial: serial ?? this.serial,
    account: account ?? this.account,
    vendor: vendor ?? this.vendor,
    purchaseDate: purchaseDate == null ? this.purchaseDate : purchaseDate(),
    price: price ?? this.price,
    warranty: warranty ?? this.warranty,
    odometer: odometer ?? this.odometer,
    odometerUnit: odometerUnit ?? this.odometerUnit,
    odometerOn: odometerOn == null ? this.odometerOn : odometerOn(),
    notes: notes ?? this.notes,
    photo: photo == null ? this.photo : photo(),
    dates: dates ?? this.dates,
  );
}
