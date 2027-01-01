import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/inventory/inventory_held.dart';
import '../../core/widgets/failure_to_top.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/budget/budget.dart';
import '../../core/inventory/inventory.dart';
import '../../core/inventory/inventory_draft.dart';
import '../../core/inventory/inventory_failure.dart';
import '../../core/inventory/inventory_photos.dart';
import '../../core/providers.dart';
import '../../core/time/clock.dart';
import '../../core/time/household_time.dart';
import '../../core/share/form_stash.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_guard.dart';
import '../../l10n/app_localizations.dart';
import '../documents/documents_providers.dart' show documentSourceProvider;
import '../../core/widgets/square_photo_flow.dart';
import '../budget/budget_providers.dart' show budgetHeldProvider;
import 'inventory_bookings.dart';
import 'inventory_providers.dart';

/// How the form of a thing ended, for the page it was opened from.
enum InventoryFormResult {
  /// The server took what was entered.
  saved,

  /// The thing is deleted.
  gone,
}

/// Files a new thing, or changes the one named [itemId].
class InventoryFormScreen extends ConsumerStatefulWidget {
  const InventoryFormScreen({super.key, this.itemId});

  final int? itemId;

  @override
  ConsumerState<InventoryFormScreen> createState() =>
      _InventoryFormScreenState();
}

class _InventoryFormScreenState extends ConsumerState<InventoryFormScreen> {
  /// The thing as the server held it when the form opened. The server
  /// replaces every field of a thing, and the rows of the device do not
  /// hold all of them: what is sent back comes from here.
  Map<String, dynamic>? _read;
  InventoryFailure? _failure;
  late bool _loading = widget.itemId != null;

  // Names one try to file a thing: the same entry sent again is filed
  // once.
  String _key = const Uuid().v4();
  String? _sent;

  String get _route => switch (widget.itemId) {
    final id? => '/more/inventory/$id/edit',
    null => '/more/inventory/new',
  };

  /// What this form held when Android closed it while the camera was open.
  RescuedForm? _rescued;

  @override
  void initState() {
    super.initState();
    final rescued = ref.read(rescuedFormProvider);
    if (rescued != null && rescued.stash.route == _route) {
      _rescued = rescued;
      Future.microtask(() => ref.read(rescuedFormProvider.notifier).set(null));
    }
    if (widget.itemId != null) unawaited(_load());
  }

  Future<void> _load() async {
    final id = widget.itemId;
    final writer = ref.read(inventoryWriterProvider);
    if (id == null) return;
    if (writer == null) {
      setState(() {
        _loading = false;
        _failure = InventoryFailure.signedOut;
      });
      return;
    }
    final answer = await writer.readItem(id);
    if (!mounted) return;
    if (answer.failure == InventoryFailure.itemGone) {
      _close(InventoryFormResult.gone);
      return;
    }
    setState(() {
      _loading = false;
      _read = answer.row;
      _failure = answer.failure;
    });
  }

  void _retry() {
    setState(() {
      _loading = true;
      _failure = null;
    });
    unawaited(_load());
  }

  Future<InventoryFailure?> _save(Map<String, dynamic> body) async {
    final writer = ref.read(inventoryWriterProvider);
    if (writer == null) return InventoryFailure.signedOut;
    final id = widget.itemId;
    if (id != null) return writer.updateItem(id, body);
    final print = jsonEncode(body);
    if (_sent != null && _sent != print) _key = const Uuid().v4();
    _sent = print;
    return (await writer.createItem(body, key: _key)).failure;
  }

  void _close(InventoryFormResult? result) {
    if (context.canPop()) context.pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final title = widget.itemId == null ? l.inventoryNew : l.inventoryEdit;
    final held = ref.watch(inventoryHeldProvider);
    final session = ref.watch(authProvider).value;
    final zone = ref.watch(householdZoneProvider).value;
    final failure = _failure;
    final read = _read;
    if (held == null || _loading || (widget.itemId != null && read == null)) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: failure == null
            ? const Center(child: CircularProgressIndicator())
            : Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(inventoryFailureText(l, failure)),
                    // Where trying again can help.
                    if (failure == InventoryFailure.offline ||
                        failure == InventoryFailure.unanswered ||
                        failure == InventoryFailure.temporary) ...[
                      const SizedBox(height: 12),
                      FilledButton.tonal(
                        onPressed: _retry,
                        child: Text(l.retry),
                      ),
                    ],
                  ],
                ),
              ),
      );
    }
    return InventoryForm(
      title: title,
      read: read,
      categories: held.categories,
      places: held.places,
      prices: session?.maySeeInventoryPrices ?? false,
      today: householdToday(zone),
      onSave: _save,
      onClose: _close,
      pickBooking:
          widget.itemId == null &&
              session != null &&
              session.canRead(budgetArea) &&
              !session.switchedOff(budgetArea)
          ? (context, from) => pickInventoryBooking(
              context,
              month: budgetMonthOf(
                from ?? ref.read(clockProvider),
                ref.read(budgetHeldProvider).startDay,
              ),
            )
          : null,
      restored: switch (_rescued) {
        final rescued? => InventoryDraft.stashed(rescued.stash.draft),
        null => null,
      },
      waitingPhoto: switch (_rescued) {
        final rescued? => (context) => squarePhotoOf(
          context,
          files: [rescued.file],
          encoder: ref.read(jpegEncoderProvider),
        ),
        null => null,
      },
      pickPhoto: (context, from, held) async {
        final db = ref.read(databaseProvider);
        await FormStash(
          route: _route,
          draft: held.toStash(),
        ).keep(db, DateTime.now());
        if (!context.mounted) return null;
        try {
          return await pickSquarePhoto(
            context,
            source: ref.read(documentSourceProvider),
            encoder: ref.read(jpegEncoderProvider),
            from: from,
          );
        } finally {
          await FormStash.clear(db);
        }
      },
    );
  }
}

/// Gets a photo for the thing in the form: the finished photo as the
/// server takes it, or `null` where there is none to take over. Says by
/// itself what went wrong.
/// It gets what the form holds, to keep it until the photo is there.
typedef PickInventoryPhoto = Future<String?> Function(
  BuildContext context,
  PhotoFrom from,
  InventoryDraft held,
);

/// The form of a thing: its photo, what it is, where it is, how it was
/// bought, its reading and the dates the household keeps an eye on.
class InventoryForm extends StatefulWidget {
  const InventoryForm({
    super.key,
    required this.title,
    required this.categories,
    required this.places,
    required this.prices,
    required this.today,
    required this.onSave,
    required this.onClose,
    this.read,
    this.pickPhoto,
    this.pickBooking,
    this.restored,
    this.waitingPhoto,
  });

  final String title;

  /// The thing as the server answered it when the form opened; `null` for
  /// a new one.
  final Map<String, dynamic>? read;

  /// The categories and places to choose from, as the device holds them
  /// now.
  final List<InventoryCategory> categories;
  final List<InventoryPlace> places;

  /// Whether the account sees what things cost.
  final bool prices;

  /// The day of the household: where the pickers open.
  final DateTime today;

  /// Sends what the server gets; `null` when it went through.
  final Future<InventoryFailure?> Function(Map<String, dynamic> body) onSave;

  /// Closes the form: with how it ended, or `null` where nothing was sent.
  final void Function(InventoryFormResult? result) onClose;

  /// `null` where no photo can be taken or chosen; one that is there can
  /// still be removed.
  final PickInventoryPhoto? pickPhoto;

  /// Lets a new thing come with its purchase from the budget; `null` for a
  /// thing that is there, or where the account cannot read the budget.
  /// [from] is the day of the purchase where the form has one.
  final Future<BudgetEntry?> Function(BuildContext context, DateTime? from)?
  pickBooking;

  /// What the form held when Android closed it, and the way to take over
  /// the photo that was taken for it.
  final InventoryDraft? restored;
  final Future<String?> Function(BuildContext context)? waitingPhoto;

  @override
  State<InventoryForm> createState() => _InventoryFormState();
}

class _InventoryFormState extends State<InventoryForm> {
  late final InventoryDraft _initial = switch (widget.read) {
    final read? => InventoryDraft.of(read),
    null => const InventoryDraft(),
  };

  /// What the form opens with: what it held before, where Android closed
  /// it meanwhile.
  late final InventoryDraft _start = widget.restored ?? _initial;
  late final _name = TextEditingController(text: _start.name);
  late final _brand = TextEditingController(text: _start.brand);
  late final _model = TextEditingController(text: _start.model);
  late final _serial = TextEditingController(text: _start.serial);
  late final _account = TextEditingController(text: _start.account);
  late final _vendor = TextEditingController(text: _start.vendor);
  late final _price = TextEditingController(text: _start.price);
  late final _warranty = TextEditingController(text: _start.warranty);
  late final _odometer = TextEditingController(text: _start.odometer);
  late final _notes = TextEditingController(text: _start.notes);
  late String _category = _start.category;

  /// The purchase the new thing comes with.
  BudgetEntry? _booking;
  late int? _place = _start.locationId;
  late String _status = _start.status;
  late String _condition = _start.condition;
  late DateTime? _purchased = _start.purchaseDate;
  late String _unit = _start.odometerUnit;
  late DateTime? _readOn = _start.odometerOn;
  late List<TrackedDateDraft> _dates = _start.dates;
  late String? _photo = _start.photo;

  /// The photo as a picture to show; read once, not with every letter
  /// typed.
  late Uint8List? _photoBytes = photoBytesOf(_photo);

  /// Places the server said are deleted; the device may still hold them.
  final _gone = <int>{};
  bool _saving = false;
  bool _picking = false;
  bool _closing = false;
  bool _showFault = false;
  bool _priceShown = false;
  InventoryFailure? _failure;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_priceShown) return;
    _priceShown = true;
    if (widget.restored != null) return;
    // A price reads as people here write it: with a comma where the
    // language has one.
    final separator = NumberFormat.decimalPattern(context.l10n.localeName)
        .symbols
        .DECIMAL_SEP;
    if (separator != '.') {
      _price.text = _price.text.replaceAll('.', separator);
    }
  }

  @override
  void initState() {
    super.initState();
    final take = widget.waitingPhoto;
    if (take == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final photo = await take(context);
      if (photo != null && mounted) _setPhoto(photo);
    });
  }

  List<TextEditingController> get _fields => [
    _name,
    _brand,
    _model,
    _serial,
    _account,
    _vendor,
    _price,
    _warranty,
    _odometer,
    _notes,
  ];

  InventoryDraft get _draft => InventoryDraft(
    name: _name.text,
    category: _category,
    locationId: _place,
    status: _status,
    condition: _condition,
    brand: _brand.text,
    model: _model.text,
    serial: _serial.text,
    account: _account.text,
    vendor: _vendor.text,
    purchaseDate: _purchased,
    price: _price.text,
    warranty: _warranty.text,
    odometer: _odometer.text,
    odometerUnit: _unit,
    odometerOn: _readOn,
    notes: _notes.text,
    photo: _photo,
    dates: _dates,
  );

  /// Whether things of the chosen category have a reading, as far as the
  /// device knows.
  bool get _tracks =>
      widget.categories.any((c) => c.key == _category && c.tracksOdometer);

  bool get _dirty =>
      _booking != null ||
      _draft.print(prices: widget.prices, tracksOdometer: _tracks) !=
          _initial.print(prices: widget.prices, tracksOdometer: _tracks);

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final draft = _draft;
    final tracks = _tracks;
    // Nothing changed: there is nothing to send.
    if (widget.read != null && !_dirty) {
      setState(() => _closing = true);
      widget.onClose(null);
      return;
    }
    if (draft.fault(prices: widget.prices, tracksOdometer: tracks) != null) {
      setState(() => _showFault = true);
      return;
    }
    setState(() {
      _saving = true;
      _failure = null;
    });
    final failure = await widget.onSave({
      ...draft.body(
        read: widget.read,
        prices: widget.prices,
        tracksOdometer: tracks,
      ),
      // Without a price the server takes the amount of the booking.
      'entry_id': ?_booking?.id,
    });
    if (!mounted) return;
    // The thing is gone: there is nothing left to change.
    final gone = failure == InventoryFailure.itemGone;
    setState(() {
      _saving = false;
      _failure = gone ? null : failure;
      _closing = failure == null || gone;
      final place = _place;
      if (failure == InventoryFailure.locationGone && place != null) {
        _gone.add(place);
        _place = null;
      }
    });
    if (failure == null) widget.onClose(InventoryFormResult.saved);
    if (gone) widget.onClose(InventoryFormResult.gone);
  }

  Future<void> _leave() async {
    final l = context.l10n;
    final sure = await confirmAction(
      context,
      title: l.eventDiscardTitle,
      confirm: l.eventDiscardConfirm,
    );
    if (!sure || !mounted) return;
    setState(() => _closing = true);
    widget.onClose(null);
  }

  void _setPhoto(String? photo) => setState(() {
    _photo = photo;
    _photoBytes = photoBytesOf(photo);
  });

  Future<void> _pickPhoto(PhotoFrom from) async {
    final pick = widget.pickPhoto;
    if (pick == null || _picking) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _picking = true);
    String? photo;
    try {
      photo = await pick(context, from, _draft);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    // Given up or failed: the photo that was there stays.
    if (photo != null && mounted) _setPhoto(photo);
  }

  Future<DateTime?> _pickDay(DateTime? held) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final start = held ?? widget.today;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(start.year, start.month, start.day),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
    );
    return picked == null
        ? null
        : DateTime.utc(picked.year, picked.month, picked.day);
  }

  Future<void> _editDate([int? index]) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final changed = await showModalBottomSheet<TrackedDateDraft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => TrackedDateSheet(
        initial: index == null ? null : _dates[index],
        today: widget.today,
        distanceUnit: _tracks ? _unit : null,
      ),
    );
    if (changed == null || !mounted) return;
    setState(() {
      final dates = [..._dates];
      if (index == null) {
        dates.add(changed);
      } else {
        dates[index] = changed;
      }
      // As the server lists them: by day, and as they stood within a day.
      _dates = [
        for (final (_, date)
            in dates.indexed.toList()..sort((a, b) {
              final byDay = a.$2.day!.compareTo(b.$2.day!);
              return byDay != 0 ? byDay : a.$1.compareTo(b.$1);
            }))
          date,
      ];
    });
  }

  String _dateLine(AppLocalizations l, TrackedDateDraft date) {
    final day = date.day;
    final months = date.intervalMonths;
    return [
      if (day != null) inventoryDay(l, day),
      l.inventoryDateOffsetLine(date.offsetDays),
      if (months != null) l.inventoryEveryMonths(months),
      if (date.distance.trim().isNotEmpty)
        l.inventoryDateDistanceLine(date.distance.trim(), _unit),
    ].join(' · ');
  }

  /// The purchase from the budget a new thing comes with: chosen, or a
  /// button to choose one.
  Widget _purchase(
    BuildContext context,
    Future<BudgetEntry?> Function(BuildContext context, DateTime? from) pick,
  ) {
    final l = context.l10n;
    final booking = _booking;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (booking == null)
            TextButton.icon(
              onPressed: () async {
                final chosen = await pick(context, _purchased);
                if (chosen == null || !mounted) return;
                setState(() => _booking = chosen);
              },
              icon: const Icon(Icons.add_link),
              label: Text(l.inventoryBookingLink),
            )
          else
            InputChip(
              avatar: const Icon(Icons.receipt_long_outlined),
              label: Text(
                l.inventoryBookingChosen(
                  booking.title.isEmpty ? l.budgetPrivate : booking.title,
                ),
              ),
              deleteButtonTooltipMessage: l.inventoryBookingUnlink,
              onDeleted: () => setState(() => _booking = null),
            ),
          if (booking != null && widget.prices)
            Text(
              l.inventoryBookingPriceHint,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final draft = _draft;
    final failure = _failure;
    final tracks = _tracks;
    final read = widget.read;
    final currency = read?['currency'];
    final photoBytes = _photoBytes;
    final pickPhoto = widget.pickPhoto == null || _picking;
    // What the thing holds stays on offer where the device does not know
    // it (yet), so that the form shows it and sends it back unchanged.
    final categories = [
      ...widget.categories,
      if (!widget.categories.any((c) => c.key == _category))
        InventoryCategory(
          key: _category,
          name: switch (read?['category_name']) {
            final String name
                when name.trim().isNotEmpty && _category == _initial.category =>
              name,
            _ => _category,
          },
          builtIn: _category == inventoryCategoryOther,
        ),
    ];
    final places = [
      for (final place in widget.places)
        if (!_gone.contains(place.id)) place,
    ];
    final place = _place;
    if (place != null && !places.any((p) => p.id == place)) {
      places.add((
        id: place,
        path: switch (read?['location_path']) {
          final String path
              when path.trim().isNotEmpty && place == _initial.locationId =>
            path,
          _ => '#$place',
        },
      ));
    }

    return FormGuard(
      // While saving the form stays: what the server answers belongs to it.
      canPop: !_saving && (_closing || !_dirty),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          actions: [
            if (_saving)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              TextButton(onPressed: _save, child: Text(l.save)),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: FailureToTop(
            failure: failure,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              children: [
                // A place that is gone is said at the place.
                if (failure != null && failure != InventoryFailure.locationGone)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Card(
                      color: scheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          inventoryFailureText(l, failure),
                          style: TextStyle(color: scheme.onErrorContainer),
                        ),
                      ),
                    ),
                  ),
                ..._photoField(
                  photoBytes: photoBytes,
                  muted: muted,
                  pickPhoto: pickPhoto,
                ),
                ..._identityFields(
                  draft: draft,
                  categories: categories,
                  place: place,
                  places: places,
                  failure: failure,
                ),
                ..._purchaseFields(currency: currency, draft: draft),
                ..._trackingFields(tracks: tracks, draft: draft),
                ..._dateFields(muted: muted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The photo of the thing.
  List<Widget> _photoField({
    required Uint8List? photoBytes,
    required Color muted,
    required bool pickPhoto,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final l = context.l10n;
    return [
      Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Row(
          children: [
            ClipOval(
              child: Container(
                key: const Key('inventory-photo'),
                width: 84,
                height: 84,
                color: scheme.surfaceContainerHighest,
                child: photoBytes == null
                    ? Icon(Icons.image_outlined, size: 32, color: muted)
                    : Image.memory(
                        photoBytes,
                        fit: BoxFit.cover,
                        cacheWidth: 256,
                        gaplessPlayback: true,
                        semanticLabel: l.inventoryPhoto,
                        errorBuilder: (_, _, _) => Icon(
                          Icons.broken_image_outlined,
                          size: 32,
                          color: muted,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.pickPhoto != null) ...[
                    TextButton.icon(
                      onPressed: pickPhoto
                          ? null
                          : () => _pickPhoto(PhotoFrom.camera),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: Text(l.documentTakePhoto),
                    ),
                    TextButton.icon(
                      onPressed: pickPhoto
                          ? null
                          : () => _pickPhoto(PhotoFrom.gallery),
                      icon: const Icon(Icons.image_outlined),
                      label: Text(l.inventoryPhotoPick),
                    ),
                  ],
                  if (_photo != null)
                    TextButton.icon(
                      onPressed: _picking ? null : () => _setPhoto(null),
                      icon: const Icon(Icons.delete_outline),
                      label: Text(l.inventoryPhotoRemove),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ];
  }

  /// Name, category, place and what tells the thing apart.
  List<Widget> _identityFields({
    required InventoryDraft draft,
    required List<InventoryCategory> categories,
    required int? place,
    required List<InventoryPlace> places,
    required InventoryFailure? failure,
  }) {
    final l = context.l10n;
    return [
      _text(
        _name,
        l.inventoryName,
        max: inventoryNameMax,
        capitalization: TextCapitalization.sentences,
        error: draft.name.trim().isEmpty ? l.inventoryFaultName : null,
      ),
      const SizedBox(height: 12),
      _choice(l.inventoryCategory, _category, [
        for (final category in categories)
          (category.key, inventoryCategoryName(l, category)),
      ], onChanged: (key) => _category = key),
      const SizedBox(height: 12),
      // 0 stands for no place: the numbers of the server start at 1.
      _choice(
        l.inventoryLocation,
        place ?? 0,
        [
          (0, l.inventoryNoLocation),
          for (final known in places) (known.id, known.path),
        ],
        error: failure == InventoryFailure.locationGone
            ? l.inventoryFailLocationGone
            : null,
        onChanged: (id) {
          _place = id == 0 ? null : id;
          if (failure == InventoryFailure.locationGone) {
            _failure = null;
          }
        },
      ),
      const SizedBox(height: 12),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _choice(l.inventoryStatus, _status, [
              for (final status in _also(inventoryStatuses, _status))
                (status, inventoryStatusName(l, status)),
            ], onChanged: (status) => _status = status),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _choice(l.inventoryCondition, _condition, [
              for (final condition in _also(inventoryConditions, _condition))
                (condition, inventoryConditionName(l, condition)),
            ], onChanged: (condition) => _condition = condition),
          ),
        ],
      ),
      _text(_brand, l.inventoryBrand, capitalization: TextCapitalization.words),
      _text(_model, l.inventoryModel),
      _text(_serial, l.inventorySerial, autocorrect: false),
      _text(
        _account,
        l.inventoryAccount,
        autocorrect: false,
        keyboard: TextInputType.emailAddress,
      ),
    ];
  }

  /// When, for how much and where the thing was bought.
  List<Widget> _purchaseFields({
    required dynamic currency,
    required InventoryDraft draft,
  }) {
    final l = context.l10n;
    return [
      _heading(l.inventoryPurchaseTitle),
      _day(
        l.inventoryPurchaseDateField,
        _purchased,
        onChanged: (day) => _purchased = day,
      ),
      if (widget.prices)
        _text(
          _price,
          currency is String && currency.isNotEmpty
              ? l.inventoryPriceIn(currency)
              : l.inventoryPriceField,
          max: 16,
          keyboard: const TextInputType.numberWithOptions(decimal: true),
          formatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
          error: draft.priceFits ? null : l.inventoryFaultPrice,
        ),
      if (widget.pickBooking case final pick?) _purchase(context, pick),
      _text(
        _vendor,
        l.inventoryVendor,
        capitalization: TextCapitalization.words,
      ),
      _text(
        _warranty,
        l.inventoryWarrantyMonths,
        max: 4,
        keyboard: TextInputType.number,
        formatters: [FilteringTextInputFormatter.digitsOnly],
        error: draft.warrantyFits ? null : l.inventoryFaultWarranty,
      ),
    ];
  }

  /// What is tracked of the thing, and its notes.
  List<Widget> _trackingFields({
    required bool tracks,
    required InventoryDraft draft,
  }) {
    final l = context.l10n;
    return [
      if (tracks) ...[
        _heading(l.inventoryOdometer),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              flex: 3,
              child: _text(
                _odometer,
                l.inventoryOdometer,
                max: 9,
                keyboard: TextInputType.number,
                formatters: [FilteringTextInputFormatter.digitsOnly],
                error: draft.odometerFits ? null : l.inventoryFaultReading,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: _choice(l.inventoryOdometerUnit, _unit, [
                for (final unit in _also(inventoryOdometerUnits, _unit))
                  (unit, unit),
              ], onChanged: (unit) => _unit = unit),
            ),
          ],
        ),
        _day(
          l.inventoryOdometerReadOn,
          _readOn,
          onChanged: (day) => _readOn = day,
        ),
      ],
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextField(
          controller: _notes,
          onChanged: (_) => setState(() {}),
          textCapitalization: TextCapitalization.sentences,
          keyboardType: TextInputType.multiline,
          minLines: 2,
          maxLines: null,
          inputFormatters: [
            LengthLimitingTextInputFormatter(inventoryNotesMax),
          ],
          decoration: InputDecoration(
            labelText: l.inventoryNotesTitle,
            alignLabelWithHint: true,
          ),
        ),
      ),
    ];
  }

  /// The dates the household keeps for the thing.
  List<Widget> _dateFields({required Color muted}) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return [
      _heading(l.inventoryDatesTitle),
      for (final (index, date) in _dates.indexed)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(date.label.trim()),
          subtitle: Text(_dateLine(l, date)),
          trailing: IconButton(
            tooltip: l.inventoryDateRemove,
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: () =>
                setState(() => _dates = [..._dates]..removeAt(index)),
          ),
          onTap: () => _editDate(index),
        ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: _dates.length >= trackedDatesMax ? null : _editDate,
          icon: const Icon(Icons.add),
          label: Text(l.inventoryDateAdd),
        ),
      ),
      if (_dates.length >= trackedDatesMax)
        Text(
          l.inventoryDatesFull,
          style: theme.textTheme.bodySmall?.copyWith(color: muted),
        ),
    ];
  }

  /// A value the app does not know stays on offer as the thing holds it.
  List<String> _also(List<String> known, String held) => [
    ...known,
    if (!known.contains(held)) held,
  ];

  Widget _heading(String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(text, style: theme.textTheme.labelLarge),
    );
  }

  Widget _text(
    TextEditingController controller,
    String label, {
    int max = inventoryShortMax,
    String? error,
    TextInputType? keyboard,
    List<TextInputFormatter> formatters = const [],
    TextCapitalization capitalization = TextCapitalization.none,
    bool autocorrect = true,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextField(
      controller: controller,
      onChanged: (_) => setState(() {}),
      keyboardType: keyboard,
      autocorrect: autocorrect,
      textCapitalization: capitalization,
      inputFormatters: [...formatters, LengthLimitingTextInputFormatter(max)],
      decoration: InputDecoration(
        labelText: label,
        errorText: _showFault ? error : null,
        errorMaxLines: 2,
      ),
    ),
  );

  Widget _day(
    String label,
    DateTime? held, {
    required void Function(DateTime? day) onChanged,
  }) {
    final l = context.l10n;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.event_outlined),
      title: Text(label),
      subtitle: Text(held == null ? l.taskNoDate : inventoryDay(l, held)),
      trailing: held == null
          ? null
          : IconButton(
              tooltip: l.inventoryDayClear,
              icon: const Icon(Icons.clear),
              onPressed: () => setState(() => onChanged(null)),
            ),
      onTap: () async {
        final picked = await _pickDay(held);
        if (picked != null && mounted) setState(() => onChanged(picked));
      },
    );
  }

  Widget _choice<T>(
    String label,
    T value,
    List<(T, String)> options, {
    required void Function(T value) onChanged,
    String? error,
  }) => DropdownButtonFormField<T>(
    key: ValueKey('$label $value ${options.length}'),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(
      labelText: label,
      errorText: error,
      errorMaxLines: 2,
    ),
    items: [
      for (final (key, name) in options)
        DropdownMenuItem(
          value: key,
          child: Text(name, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (picked) {
      if (picked != null) setState(() => onChanged(picked));
    },
  );
}

/// Asks for one date of a thing. Closes with the date once it can stand.
class TrackedDateSheet extends StatefulWidget {
  const TrackedDateSheet({
    super.key,
    required this.today,
    this.initial,
    this.distanceUnit,
  });

  /// The date to change; `null` for a new one.
  final TrackedDateDraft? initial;

  /// The day of the household: where the picker opens.
  final DateTime today;

  /// `km` or `mi` where things of the category have a reading, else `null`:
  /// then the sheet does not ask after what distance the date comes again.
  final String? distanceUnit;

  @override
  State<TrackedDateSheet> createState() => _TrackedDateSheetState();
}

class _TrackedDateSheetState extends State<TrackedDateSheet> {
  late final TrackedDateDraft _initial =
      widget.initial ?? const TrackedDateDraft();
  late final _label = TextEditingController(text: _initial.label);
  late final _offset = TextEditingController(text: _initial.offset);
  late final _months = TextEditingController(text: _initial.months);
  late final _distance = TextEditingController(text: _initial.distance);
  late DateTime? _day = _initial.day;
  bool _showFault = false;

  TrackedDateDraft get _draft => TrackedDateDraft(
    label: _label.text,
    day: _day,
    offset: _offset.text,
    months: _months.text,
    distance: _distance.text,
  );

  @override
  void dispose() {
    for (final field in [_label, _offset, _months, _distance]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDay() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final start = _day ?? widget.today;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(start.year, start.month, start.day),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() => _day = DateTime.utc(picked.year, picked.month, picked.day));
  }

  void _apply() {
    final draft = _draft;
    if (draft.fault != null) {
      setState(() => _showFault = true);
      return;
    }
    Navigator.of(context).pop(draft);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final draft = _draft;
    final day = _day;
    final unit = widget.distanceUnit;
    // Every field says for itself what does not fit.
    bool fits(TrackedDateDraft only) => only.fault == null;
    final offsetFits = fits(
      TrackedDateDraft(label: 'x', day: widget.today, offset: draft.offset),
    );
    final monthsFit = fits(
      TrackedDateDraft(label: 'x', day: widget.today, months: draft.months),
    );
    final distanceFits = fits(
      TrackedDateDraft(label: 'x', day: widget.today, distance: draft.distance),
    );

    Widget number(
      TextEditingController controller,
      String label, {
      required int max,
      String? error,
    }) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextField(
        controller: controller,
        onChanged: (_) => setState(() {}),
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(max),
        ],
        decoration: InputDecoration(
          labelText: label,
          errorText: _showFault ? error : null,
        ),
      ),
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.initial == null ? l.inventoryDateNew : l.inventoryDateEdit,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _label,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [
              LengthLimitingTextInputFormatter(trackedDateLabelMax),
            ],
            decoration: InputDecoration(
              labelText: l.inventoryDateLabel,
              errorText: _showFault && draft.label.trim().isEmpty
                  ? l.inventoryFaultDateLabel
                  : null,
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text(l.inventoryDateDay),
            subtitle: Text(
              day == null
                  ? (_showFault ? l.inventoryFaultDateDay : l.taskNoDate)
                  : inventoryDay(l, day),
              style: day == null && _showFault
                  ? TextStyle(color: theme.colorScheme.error)
                  : null,
            ),
            onTap: _pickDay,
          ),
          number(
            _offset,
            l.inventoryDateOffset,
            max: 4,
            error: offsetFits ? null : l.inventoryFaultDateOffset,
          ),
          number(
            _months,
            l.inventoryDateMonths,
            max: 4,
            error: monthsFit ? null : l.inventoryFaultDateMonths,
          ),
          // A distance the date already has stays to be seen and changed.
          if (unit != null || draft.distance.trim().isNotEmpty)
            number(
              _distance,
              l.inventoryDateDistance(unit ?? 'km'),
              max: 9,
              error: distanceFits ? null : l.inventoryFaultDateDistance,
            ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l.cancel),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _apply,
                child: Text(l.inventoryDateApply),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
