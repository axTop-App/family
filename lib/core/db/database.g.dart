// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $ShoppingListsTable extends ShoppingLists
    with TableInfo<$ShoppingListsTable, ShoppingListRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ShoppingListsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _serverIdMeta = const VerificationMeta(
    'serverId',
  );
  @override
  late final GeneratedColumn<int> serverId = GeneratedColumn<int>(
    'server_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _acceptsNewItemsMeta = const VerificationMeta(
    'acceptsNewItems',
  );
  @override
  late final GeneratedColumn<bool> acceptsNewItems = GeneratedColumn<bool>(
    'accepts_new_items',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("accepts_new_items" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _heldVersionMeta = const VerificationMeta(
    'heldVersion',
  );
  @override
  late final GeneratedColumn<int> heldVersion = GeneratedColumn<int>(
    'held_version',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _pendingDeleteMeta = const VerificationMeta(
    'pendingDelete',
  );
  @override
  late final GeneratedColumn<bool> pendingDelete = GeneratedColumn<bool>(
    'pending_delete',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("pending_delete" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    serverId,
    name,
    acceptsNewItems,
    heldVersion,
    position,
    pendingDelete,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'shopping_lists';
  @override
  VerificationContext validateIntegrity(
    Insertable<ShoppingListRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('server_id')) {
      context.handle(
        _serverIdMeta,
        serverId.isAcceptableOrUnknown(data['server_id']!, _serverIdMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('accepts_new_items')) {
      context.handle(
        _acceptsNewItemsMeta,
        acceptsNewItems.isAcceptableOrUnknown(
          data['accepts_new_items']!,
          _acceptsNewItemsMeta,
        ),
      );
    }
    if (data.containsKey('held_version')) {
      context.handle(
        _heldVersionMeta,
        heldVersion.isAcceptableOrUnknown(
          data['held_version']!,
          _heldVersionMeta,
        ),
      );
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    }
    if (data.containsKey('pending_delete')) {
      context.handle(
        _pendingDeleteMeta,
        pendingDelete.isAcceptableOrUnknown(
          data['pending_delete']!,
          _pendingDeleteMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ShoppingListRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ShoppingListRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      serverId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_id'],
      ),
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      acceptsNewItems: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}accepts_new_items'],
      )!,
      heldVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}held_version'],
      ),
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      pendingDelete: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}pending_delete'],
      )!,
    );
  }

  @override
  $ShoppingListsTable createAlias(String alias) {
    return $ShoppingListsTable(attachedDatabase, alias);
  }
}

class ShoppingListRow extends DataClass implements Insertable<ShoppingListRow> {
  final int id;
  final int? serverId;
  final String name;
  final bool acceptsNewItems;

  /// The list's change counter that matches the items held locally. `null`
  /// forces the next sync to load the items again.
  final int? heldVersion;
  final int position;
  final bool pendingDelete;
  const ShoppingListRow({
    required this.id,
    this.serverId,
    required this.name,
    required this.acceptsNewItems,
    this.heldVersion,
    required this.position,
    required this.pendingDelete,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || serverId != null) {
      map['server_id'] = Variable<int>(serverId);
    }
    map['name'] = Variable<String>(name);
    map['accepts_new_items'] = Variable<bool>(acceptsNewItems);
    if (!nullToAbsent || heldVersion != null) {
      map['held_version'] = Variable<int>(heldVersion);
    }
    map['position'] = Variable<int>(position);
    map['pending_delete'] = Variable<bool>(pendingDelete);
    return map;
  }

  ShoppingListsCompanion toCompanion(bool nullToAbsent) {
    return ShoppingListsCompanion(
      id: Value(id),
      serverId: serverId == null && nullToAbsent
          ? const Value.absent()
          : Value(serverId),
      name: Value(name),
      acceptsNewItems: Value(acceptsNewItems),
      heldVersion: heldVersion == null && nullToAbsent
          ? const Value.absent()
          : Value(heldVersion),
      position: Value(position),
      pendingDelete: Value(pendingDelete),
    );
  }

  factory ShoppingListRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ShoppingListRow(
      id: serializer.fromJson<int>(json['id']),
      serverId: serializer.fromJson<int?>(json['serverId']),
      name: serializer.fromJson<String>(json['name']),
      acceptsNewItems: serializer.fromJson<bool>(json['acceptsNewItems']),
      heldVersion: serializer.fromJson<int?>(json['heldVersion']),
      position: serializer.fromJson<int>(json['position']),
      pendingDelete: serializer.fromJson<bool>(json['pendingDelete']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'serverId': serializer.toJson<int?>(serverId),
      'name': serializer.toJson<String>(name),
      'acceptsNewItems': serializer.toJson<bool>(acceptsNewItems),
      'heldVersion': serializer.toJson<int?>(heldVersion),
      'position': serializer.toJson<int>(position),
      'pendingDelete': serializer.toJson<bool>(pendingDelete),
    };
  }

  ShoppingListRow copyWith({
    int? id,
    Value<int?> serverId = const Value.absent(),
    String? name,
    bool? acceptsNewItems,
    Value<int?> heldVersion = const Value.absent(),
    int? position,
    bool? pendingDelete,
  }) => ShoppingListRow(
    id: id ?? this.id,
    serverId: serverId.present ? serverId.value : this.serverId,
    name: name ?? this.name,
    acceptsNewItems: acceptsNewItems ?? this.acceptsNewItems,
    heldVersion: heldVersion.present ? heldVersion.value : this.heldVersion,
    position: position ?? this.position,
    pendingDelete: pendingDelete ?? this.pendingDelete,
  );
  ShoppingListRow copyWithCompanion(ShoppingListsCompanion data) {
    return ShoppingListRow(
      id: data.id.present ? data.id.value : this.id,
      serverId: data.serverId.present ? data.serverId.value : this.serverId,
      name: data.name.present ? data.name.value : this.name,
      acceptsNewItems: data.acceptsNewItems.present
          ? data.acceptsNewItems.value
          : this.acceptsNewItems,
      heldVersion: data.heldVersion.present
          ? data.heldVersion.value
          : this.heldVersion,
      position: data.position.present ? data.position.value : this.position,
      pendingDelete: data.pendingDelete.present
          ? data.pendingDelete.value
          : this.pendingDelete,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ShoppingListRow(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('name: $name, ')
          ..write('acceptsNewItems: $acceptsNewItems, ')
          ..write('heldVersion: $heldVersion, ')
          ..write('position: $position, ')
          ..write('pendingDelete: $pendingDelete')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    serverId,
    name,
    acceptsNewItems,
    heldVersion,
    position,
    pendingDelete,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ShoppingListRow &&
          other.id == this.id &&
          other.serverId == this.serverId &&
          other.name == this.name &&
          other.acceptsNewItems == this.acceptsNewItems &&
          other.heldVersion == this.heldVersion &&
          other.position == this.position &&
          other.pendingDelete == this.pendingDelete);
}

class ShoppingListsCompanion extends UpdateCompanion<ShoppingListRow> {
  final Value<int> id;
  final Value<int?> serverId;
  final Value<String> name;
  final Value<bool> acceptsNewItems;
  final Value<int?> heldVersion;
  final Value<int> position;
  final Value<bool> pendingDelete;
  const ShoppingListsCompanion({
    this.id = const Value.absent(),
    this.serverId = const Value.absent(),
    this.name = const Value.absent(),
    this.acceptsNewItems = const Value.absent(),
    this.heldVersion = const Value.absent(),
    this.position = const Value.absent(),
    this.pendingDelete = const Value.absent(),
  });
  ShoppingListsCompanion.insert({
    this.id = const Value.absent(),
    this.serverId = const Value.absent(),
    required String name,
    this.acceptsNewItems = const Value.absent(),
    this.heldVersion = const Value.absent(),
    this.position = const Value.absent(),
    this.pendingDelete = const Value.absent(),
  }) : name = Value(name);
  static Insertable<ShoppingListRow> custom({
    Expression<int>? id,
    Expression<int>? serverId,
    Expression<String>? name,
    Expression<bool>? acceptsNewItems,
    Expression<int>? heldVersion,
    Expression<int>? position,
    Expression<bool>? pendingDelete,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (serverId != null) 'server_id': serverId,
      if (name != null) 'name': name,
      if (acceptsNewItems != null) 'accepts_new_items': acceptsNewItems,
      if (heldVersion != null) 'held_version': heldVersion,
      if (position != null) 'position': position,
      if (pendingDelete != null) 'pending_delete': pendingDelete,
    });
  }

  ShoppingListsCompanion copyWith({
    Value<int>? id,
    Value<int?>? serverId,
    Value<String>? name,
    Value<bool>? acceptsNewItems,
    Value<int?>? heldVersion,
    Value<int>? position,
    Value<bool>? pendingDelete,
  }) {
    return ShoppingListsCompanion(
      id: id ?? this.id,
      serverId: serverId ?? this.serverId,
      name: name ?? this.name,
      acceptsNewItems: acceptsNewItems ?? this.acceptsNewItems,
      heldVersion: heldVersion ?? this.heldVersion,
      position: position ?? this.position,
      pendingDelete: pendingDelete ?? this.pendingDelete,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (serverId.present) {
      map['server_id'] = Variable<int>(serverId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (acceptsNewItems.present) {
      map['accepts_new_items'] = Variable<bool>(acceptsNewItems.value);
    }
    if (heldVersion.present) {
      map['held_version'] = Variable<int>(heldVersion.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (pendingDelete.present) {
      map['pending_delete'] = Variable<bool>(pendingDelete.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ShoppingListsCompanion(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('name: $name, ')
          ..write('acceptsNewItems: $acceptsNewItems, ')
          ..write('heldVersion: $heldVersion, ')
          ..write('position: $position, ')
          ..write('pendingDelete: $pendingDelete')
          ..write(')'))
        .toString();
  }
}

class $ShoppingItemsTable extends ShoppingItems
    with TableInfo<$ShoppingItemsTable, ShoppingItemRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ShoppingItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _serverIdMeta = const VerificationMeta(
    'serverId',
  );
  @override
  late final GeneratedColumn<int> serverId = GeneratedColumn<int>(
    'server_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _listIdMeta = const VerificationMeta('listId');
  @override
  late final GeneratedColumn<int> listId = GeneratedColumn<int>(
    'list_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES shopping_lists (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _quantityMeta = const VerificationMeta(
    'quantity',
  );
  @override
  late final GeneratedColumn<String> quantity = GeneratedColumn<String>(
    'quantity',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isCheckedMeta = const VerificationMeta(
    'isChecked',
  );
  @override
  late final GeneratedColumn<bool> isChecked = GeneratedColumn<bool>(
    'is_checked',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_checked" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
    'url',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _priceCentsMeta = const VerificationMeta(
    'priceCents',
  );
  @override
  late final GeneratedColumn<int> priceCents = GeneratedColumn<int>(
    'price_cents',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _estimatedPriceCentsMeta =
      const VerificationMeta('estimatedPriceCents');
  @override
  late final GeneratedColumn<int> estimatedPriceCents = GeneratedColumn<int>(
    'estimated_price_cents',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _storeIdMeta = const VerificationMeta(
    'storeId',
  );
  @override
  late final GeneratedColumn<int> storeId = GeneratedColumn<int>(
    'store_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _plannedStoreIdMeta = const VerificationMeta(
    'plannedStoreId',
  );
  @override
  late final GeneratedColumn<int> plannedStoreId = GeneratedColumn<int>(
    'planned_store_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _pendingDeleteMeta = const VerificationMeta(
    'pendingDelete',
  );
  @override
  late final GeneratedColumn<bool> pendingDelete = GeneratedColumn<bool>(
    'pending_delete',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("pending_delete" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    serverId,
    listId,
    name,
    quantity,
    category,
    isChecked,
    notes,
    url,
    priceCents,
    estimatedPriceCents,
    storeId,
    plannedStoreId,
    sortOrder,
    pendingDelete,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'shopping_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<ShoppingItemRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('server_id')) {
      context.handle(
        _serverIdMeta,
        serverId.isAcceptableOrUnknown(data['server_id']!, _serverIdMeta),
      );
    }
    if (data.containsKey('list_id')) {
      context.handle(
        _listIdMeta,
        listId.isAcceptableOrUnknown(data['list_id']!, _listIdMeta),
      );
    } else if (isInserting) {
      context.missing(_listIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('quantity')) {
      context.handle(
        _quantityMeta,
        quantity.isAcceptableOrUnknown(data['quantity']!, _quantityMeta),
      );
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryMeta);
    }
    if (data.containsKey('is_checked')) {
      context.handle(
        _isCheckedMeta,
        isChecked.isAcceptableOrUnknown(data['is_checked']!, _isCheckedMeta),
      );
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('url')) {
      context.handle(
        _urlMeta,
        url.isAcceptableOrUnknown(data['url']!, _urlMeta),
      );
    }
    if (data.containsKey('price_cents')) {
      context.handle(
        _priceCentsMeta,
        priceCents.isAcceptableOrUnknown(data['price_cents']!, _priceCentsMeta),
      );
    }
    if (data.containsKey('estimated_price_cents')) {
      context.handle(
        _estimatedPriceCentsMeta,
        estimatedPriceCents.isAcceptableOrUnknown(
          data['estimated_price_cents']!,
          _estimatedPriceCentsMeta,
        ),
      );
    }
    if (data.containsKey('store_id')) {
      context.handle(
        _storeIdMeta,
        storeId.isAcceptableOrUnknown(data['store_id']!, _storeIdMeta),
      );
    }
    if (data.containsKey('planned_store_id')) {
      context.handle(
        _plannedStoreIdMeta,
        plannedStoreId.isAcceptableOrUnknown(
          data['planned_store_id']!,
          _plannedStoreIdMeta,
        ),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('pending_delete')) {
      context.handle(
        _pendingDeleteMeta,
        pendingDelete.isAcceptableOrUnknown(
          data['pending_delete']!,
          _pendingDeleteMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ShoppingItemRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ShoppingItemRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      serverId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_id'],
      ),
      listId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}list_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      quantity: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}quantity'],
      ),
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      )!,
      isChecked: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_checked'],
      )!,
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      ),
      url: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}url'],
      ),
      priceCents: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}price_cents'],
      ),
      estimatedPriceCents: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}estimated_price_cents'],
      ),
      storeId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}store_id'],
      ),
      plannedStoreId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}planned_store_id'],
      ),
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      pendingDelete: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}pending_delete'],
      )!,
    );
  }

  @override
  $ShoppingItemsTable createAlias(String alias) {
    return $ShoppingItemsTable(attachedDatabase, alias);
  }
}

class ShoppingItemRow extends DataClass implements Insertable<ShoppingItemRow> {
  final int id;
  final int? serverId;
  final int listId;
  final String name;
  final String? quantity;
  final String category;
  final bool isChecked;
  final String? notes;
  final String? url;
  final int? priceCents;

  /// What an item of this name cost when it was last bought, where the
  /// server says so (schema 18).
  final int? estimatedPriceCents;

  /// The server id of the store the item is bought at (schema 11).
  final int? storeId;

  /// The server id of the store the item is to be bought at, which says
  /// nothing about where it was (schema 23).
  final int? plannedStoreId;
  final int sortOrder;
  final bool pendingDelete;
  const ShoppingItemRow({
    required this.id,
    this.serverId,
    required this.listId,
    required this.name,
    this.quantity,
    required this.category,
    required this.isChecked,
    this.notes,
    this.url,
    this.priceCents,
    this.estimatedPriceCents,
    this.storeId,
    this.plannedStoreId,
    required this.sortOrder,
    required this.pendingDelete,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || serverId != null) {
      map['server_id'] = Variable<int>(serverId);
    }
    map['list_id'] = Variable<int>(listId);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || quantity != null) {
      map['quantity'] = Variable<String>(quantity);
    }
    map['category'] = Variable<String>(category);
    map['is_checked'] = Variable<bool>(isChecked);
    if (!nullToAbsent || notes != null) {
      map['notes'] = Variable<String>(notes);
    }
    if (!nullToAbsent || url != null) {
      map['url'] = Variable<String>(url);
    }
    if (!nullToAbsent || priceCents != null) {
      map['price_cents'] = Variable<int>(priceCents);
    }
    if (!nullToAbsent || estimatedPriceCents != null) {
      map['estimated_price_cents'] = Variable<int>(estimatedPriceCents);
    }
    if (!nullToAbsent || storeId != null) {
      map['store_id'] = Variable<int>(storeId);
    }
    if (!nullToAbsent || plannedStoreId != null) {
      map['planned_store_id'] = Variable<int>(plannedStoreId);
    }
    map['sort_order'] = Variable<int>(sortOrder);
    map['pending_delete'] = Variable<bool>(pendingDelete);
    return map;
  }

  ShoppingItemsCompanion toCompanion(bool nullToAbsent) {
    return ShoppingItemsCompanion(
      id: Value(id),
      serverId: serverId == null && nullToAbsent
          ? const Value.absent()
          : Value(serverId),
      listId: Value(listId),
      name: Value(name),
      quantity: quantity == null && nullToAbsent
          ? const Value.absent()
          : Value(quantity),
      category: Value(category),
      isChecked: Value(isChecked),
      notes: notes == null && nullToAbsent
          ? const Value.absent()
          : Value(notes),
      url: url == null && nullToAbsent ? const Value.absent() : Value(url),
      priceCents: priceCents == null && nullToAbsent
          ? const Value.absent()
          : Value(priceCents),
      estimatedPriceCents: estimatedPriceCents == null && nullToAbsent
          ? const Value.absent()
          : Value(estimatedPriceCents),
      storeId: storeId == null && nullToAbsent
          ? const Value.absent()
          : Value(storeId),
      plannedStoreId: plannedStoreId == null && nullToAbsent
          ? const Value.absent()
          : Value(plannedStoreId),
      sortOrder: Value(sortOrder),
      pendingDelete: Value(pendingDelete),
    );
  }

  factory ShoppingItemRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ShoppingItemRow(
      id: serializer.fromJson<int>(json['id']),
      serverId: serializer.fromJson<int?>(json['serverId']),
      listId: serializer.fromJson<int>(json['listId']),
      name: serializer.fromJson<String>(json['name']),
      quantity: serializer.fromJson<String?>(json['quantity']),
      category: serializer.fromJson<String>(json['category']),
      isChecked: serializer.fromJson<bool>(json['isChecked']),
      notes: serializer.fromJson<String?>(json['notes']),
      url: serializer.fromJson<String?>(json['url']),
      priceCents: serializer.fromJson<int?>(json['priceCents']),
      estimatedPriceCents: serializer.fromJson<int?>(
        json['estimatedPriceCents'],
      ),
      storeId: serializer.fromJson<int?>(json['storeId']),
      plannedStoreId: serializer.fromJson<int?>(json['plannedStoreId']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      pendingDelete: serializer.fromJson<bool>(json['pendingDelete']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'serverId': serializer.toJson<int?>(serverId),
      'listId': serializer.toJson<int>(listId),
      'name': serializer.toJson<String>(name),
      'quantity': serializer.toJson<String?>(quantity),
      'category': serializer.toJson<String>(category),
      'isChecked': serializer.toJson<bool>(isChecked),
      'notes': serializer.toJson<String?>(notes),
      'url': serializer.toJson<String?>(url),
      'priceCents': serializer.toJson<int?>(priceCents),
      'estimatedPriceCents': serializer.toJson<int?>(estimatedPriceCents),
      'storeId': serializer.toJson<int?>(storeId),
      'plannedStoreId': serializer.toJson<int?>(plannedStoreId),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'pendingDelete': serializer.toJson<bool>(pendingDelete),
    };
  }

  ShoppingItemRow copyWith({
    int? id,
    Value<int?> serverId = const Value.absent(),
    int? listId,
    String? name,
    Value<String?> quantity = const Value.absent(),
    String? category,
    bool? isChecked,
    Value<String?> notes = const Value.absent(),
    Value<String?> url = const Value.absent(),
    Value<int?> priceCents = const Value.absent(),
    Value<int?> estimatedPriceCents = const Value.absent(),
    Value<int?> storeId = const Value.absent(),
    Value<int?> plannedStoreId = const Value.absent(),
    int? sortOrder,
    bool? pendingDelete,
  }) => ShoppingItemRow(
    id: id ?? this.id,
    serverId: serverId.present ? serverId.value : this.serverId,
    listId: listId ?? this.listId,
    name: name ?? this.name,
    quantity: quantity.present ? quantity.value : this.quantity,
    category: category ?? this.category,
    isChecked: isChecked ?? this.isChecked,
    notes: notes.present ? notes.value : this.notes,
    url: url.present ? url.value : this.url,
    priceCents: priceCents.present ? priceCents.value : this.priceCents,
    estimatedPriceCents: estimatedPriceCents.present
        ? estimatedPriceCents.value
        : this.estimatedPriceCents,
    storeId: storeId.present ? storeId.value : this.storeId,
    plannedStoreId: plannedStoreId.present
        ? plannedStoreId.value
        : this.plannedStoreId,
    sortOrder: sortOrder ?? this.sortOrder,
    pendingDelete: pendingDelete ?? this.pendingDelete,
  );
  ShoppingItemRow copyWithCompanion(ShoppingItemsCompanion data) {
    return ShoppingItemRow(
      id: data.id.present ? data.id.value : this.id,
      serverId: data.serverId.present ? data.serverId.value : this.serverId,
      listId: data.listId.present ? data.listId.value : this.listId,
      name: data.name.present ? data.name.value : this.name,
      quantity: data.quantity.present ? data.quantity.value : this.quantity,
      category: data.category.present ? data.category.value : this.category,
      isChecked: data.isChecked.present ? data.isChecked.value : this.isChecked,
      notes: data.notes.present ? data.notes.value : this.notes,
      url: data.url.present ? data.url.value : this.url,
      priceCents: data.priceCents.present
          ? data.priceCents.value
          : this.priceCents,
      estimatedPriceCents: data.estimatedPriceCents.present
          ? data.estimatedPriceCents.value
          : this.estimatedPriceCents,
      storeId: data.storeId.present ? data.storeId.value : this.storeId,
      plannedStoreId: data.plannedStoreId.present
          ? data.plannedStoreId.value
          : this.plannedStoreId,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      pendingDelete: data.pendingDelete.present
          ? data.pendingDelete.value
          : this.pendingDelete,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ShoppingItemRow(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('listId: $listId, ')
          ..write('name: $name, ')
          ..write('quantity: $quantity, ')
          ..write('category: $category, ')
          ..write('isChecked: $isChecked, ')
          ..write('notes: $notes, ')
          ..write('url: $url, ')
          ..write('priceCents: $priceCents, ')
          ..write('estimatedPriceCents: $estimatedPriceCents, ')
          ..write('storeId: $storeId, ')
          ..write('plannedStoreId: $plannedStoreId, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('pendingDelete: $pendingDelete')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    serverId,
    listId,
    name,
    quantity,
    category,
    isChecked,
    notes,
    url,
    priceCents,
    estimatedPriceCents,
    storeId,
    plannedStoreId,
    sortOrder,
    pendingDelete,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ShoppingItemRow &&
          other.id == this.id &&
          other.serverId == this.serverId &&
          other.listId == this.listId &&
          other.name == this.name &&
          other.quantity == this.quantity &&
          other.category == this.category &&
          other.isChecked == this.isChecked &&
          other.notes == this.notes &&
          other.url == this.url &&
          other.priceCents == this.priceCents &&
          other.estimatedPriceCents == this.estimatedPriceCents &&
          other.storeId == this.storeId &&
          other.plannedStoreId == this.plannedStoreId &&
          other.sortOrder == this.sortOrder &&
          other.pendingDelete == this.pendingDelete);
}

class ShoppingItemsCompanion extends UpdateCompanion<ShoppingItemRow> {
  final Value<int> id;
  final Value<int?> serverId;
  final Value<int> listId;
  final Value<String> name;
  final Value<String?> quantity;
  final Value<String> category;
  final Value<bool> isChecked;
  final Value<String?> notes;
  final Value<String?> url;
  final Value<int?> priceCents;
  final Value<int?> estimatedPriceCents;
  final Value<int?> storeId;
  final Value<int?> plannedStoreId;
  final Value<int> sortOrder;
  final Value<bool> pendingDelete;
  const ShoppingItemsCompanion({
    this.id = const Value.absent(),
    this.serverId = const Value.absent(),
    this.listId = const Value.absent(),
    this.name = const Value.absent(),
    this.quantity = const Value.absent(),
    this.category = const Value.absent(),
    this.isChecked = const Value.absent(),
    this.notes = const Value.absent(),
    this.url = const Value.absent(),
    this.priceCents = const Value.absent(),
    this.estimatedPriceCents = const Value.absent(),
    this.storeId = const Value.absent(),
    this.plannedStoreId = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.pendingDelete = const Value.absent(),
  });
  ShoppingItemsCompanion.insert({
    this.id = const Value.absent(),
    this.serverId = const Value.absent(),
    required int listId,
    required String name,
    this.quantity = const Value.absent(),
    required String category,
    this.isChecked = const Value.absent(),
    this.notes = const Value.absent(),
    this.url = const Value.absent(),
    this.priceCents = const Value.absent(),
    this.estimatedPriceCents = const Value.absent(),
    this.storeId = const Value.absent(),
    this.plannedStoreId = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.pendingDelete = const Value.absent(),
  }) : listId = Value(listId),
       name = Value(name),
       category = Value(category);
  static Insertable<ShoppingItemRow> custom({
    Expression<int>? id,
    Expression<int>? serverId,
    Expression<int>? listId,
    Expression<String>? name,
    Expression<String>? quantity,
    Expression<String>? category,
    Expression<bool>? isChecked,
    Expression<String>? notes,
    Expression<String>? url,
    Expression<int>? priceCents,
    Expression<int>? estimatedPriceCents,
    Expression<int>? storeId,
    Expression<int>? plannedStoreId,
    Expression<int>? sortOrder,
    Expression<bool>? pendingDelete,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (serverId != null) 'server_id': serverId,
      if (listId != null) 'list_id': listId,
      if (name != null) 'name': name,
      if (quantity != null) 'quantity': quantity,
      if (category != null) 'category': category,
      if (isChecked != null) 'is_checked': isChecked,
      if (notes != null) 'notes': notes,
      if (url != null) 'url': url,
      if (priceCents != null) 'price_cents': priceCents,
      if (estimatedPriceCents != null)
        'estimated_price_cents': estimatedPriceCents,
      if (storeId != null) 'store_id': storeId,
      if (plannedStoreId != null) 'planned_store_id': plannedStoreId,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (pendingDelete != null) 'pending_delete': pendingDelete,
    });
  }

  ShoppingItemsCompanion copyWith({
    Value<int>? id,
    Value<int?>? serverId,
    Value<int>? listId,
    Value<String>? name,
    Value<String?>? quantity,
    Value<String>? category,
    Value<bool>? isChecked,
    Value<String?>? notes,
    Value<String?>? url,
    Value<int?>? priceCents,
    Value<int?>? estimatedPriceCents,
    Value<int?>? storeId,
    Value<int?>? plannedStoreId,
    Value<int>? sortOrder,
    Value<bool>? pendingDelete,
  }) {
    return ShoppingItemsCompanion(
      id: id ?? this.id,
      serverId: serverId ?? this.serverId,
      listId: listId ?? this.listId,
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      category: category ?? this.category,
      isChecked: isChecked ?? this.isChecked,
      notes: notes ?? this.notes,
      url: url ?? this.url,
      priceCents: priceCents ?? this.priceCents,
      estimatedPriceCents: estimatedPriceCents ?? this.estimatedPriceCents,
      storeId: storeId ?? this.storeId,
      plannedStoreId: plannedStoreId ?? this.plannedStoreId,
      sortOrder: sortOrder ?? this.sortOrder,
      pendingDelete: pendingDelete ?? this.pendingDelete,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (serverId.present) {
      map['server_id'] = Variable<int>(serverId.value);
    }
    if (listId.present) {
      map['list_id'] = Variable<int>(listId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (quantity.present) {
      map['quantity'] = Variable<String>(quantity.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (isChecked.present) {
      map['is_checked'] = Variable<bool>(isChecked.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (priceCents.present) {
      map['price_cents'] = Variable<int>(priceCents.value);
    }
    if (estimatedPriceCents.present) {
      map['estimated_price_cents'] = Variable<int>(estimatedPriceCents.value);
    }
    if (storeId.present) {
      map['store_id'] = Variable<int>(storeId.value);
    }
    if (plannedStoreId.present) {
      map['planned_store_id'] = Variable<int>(plannedStoreId.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (pendingDelete.present) {
      map['pending_delete'] = Variable<bool>(pendingDelete.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ShoppingItemsCompanion(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('listId: $listId, ')
          ..write('name: $name, ')
          ..write('quantity: $quantity, ')
          ..write('category: $category, ')
          ..write('isChecked: $isChecked, ')
          ..write('notes: $notes, ')
          ..write('url: $url, ')
          ..write('priceCents: $priceCents, ')
          ..write('estimatedPriceCents: $estimatedPriceCents, ')
          ..write('storeId: $storeId, ')
          ..write('plannedStoreId: $plannedStoreId, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('pendingDelete: $pendingDelete')
          ..write(')'))
        .toString();
  }
}

class $ShoppingCategoriesTable extends ShoppingCategories
    with TableInfo<$ShoppingCategoriesTable, ShoppingCategoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ShoppingCategoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconMeta = const VerificationMeta('icon');
  @override
  late final GeneratedColumn<String> icon = GeneratedColumn<String>(
    'icon',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, icon, sortOrder];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'shopping_categories';
  @override
  VerificationContext validateIntegrity(
    Insertable<ShoppingCategoryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('icon')) {
      context.handle(
        _iconMeta,
        icon.isAcceptableOrUnknown(data['icon']!, _iconMeta),
      );
    } else if (isInserting) {
      context.missing(_iconMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ShoppingCategoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ShoppingCategoryRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      icon: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
    );
  }

  @override
  $ShoppingCategoriesTable createAlias(String alias) {
    return $ShoppingCategoriesTable(attachedDatabase, alias);
  }
}

class ShoppingCategoryRow extends DataClass
    implements Insertable<ShoppingCategoryRow> {
  /// Server id.
  final int id;
  final String name;
  final String icon;
  final int sortOrder;
  const ShoppingCategoryRow({
    required this.id,
    required this.name,
    required this.icon,
    required this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['icon'] = Variable<String>(icon);
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  ShoppingCategoriesCompanion toCompanion(bool nullToAbsent) {
    return ShoppingCategoriesCompanion(
      id: Value(id),
      name: Value(name),
      icon: Value(icon),
      sortOrder: Value(sortOrder),
    );
  }

  factory ShoppingCategoryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ShoppingCategoryRow(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      icon: serializer.fromJson<String>(json['icon']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'icon': serializer.toJson<String>(icon),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  ShoppingCategoryRow copyWith({
    int? id,
    String? name,
    String? icon,
    int? sortOrder,
  }) => ShoppingCategoryRow(
    id: id ?? this.id,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  ShoppingCategoryRow copyWithCompanion(ShoppingCategoriesCompanion data) {
    return ShoppingCategoryRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      icon: data.icon.present ? data.icon.value : this.icon,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ShoppingCategoryRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('icon: $icon, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, icon, sortOrder);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ShoppingCategoryRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.icon == this.icon &&
          other.sortOrder == this.sortOrder);
}

class ShoppingCategoriesCompanion extends UpdateCompanion<ShoppingCategoryRow> {
  final Value<int> id;
  final Value<String> name;
  final Value<String> icon;
  final Value<int> sortOrder;
  const ShoppingCategoriesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.icon = const Value.absent(),
    this.sortOrder = const Value.absent(),
  });
  ShoppingCategoriesCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required String icon,
    required int sortOrder,
  }) : name = Value(name),
       icon = Value(icon),
       sortOrder = Value(sortOrder);
  static Insertable<ShoppingCategoryRow> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? icon,
    Expression<int>? sortOrder,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (icon != null) 'icon': icon,
      if (sortOrder != null) 'sort_order': sortOrder,
    });
  }

  ShoppingCategoriesCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<String>? icon,
    Value<int>? sortOrder,
  }) {
    return ShoppingCategoriesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (icon.present) {
      map['icon'] = Variable<String>(icon.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ShoppingCategoriesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('icon: $icon, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }
}

class $ShoppingStoresTable extends ShoppingStores
    with TableInfo<$ShoppingStoresTable, ShoppingStoreRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ShoppingStoresTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'shopping_stores';
  @override
  VerificationContext validateIntegrity(
    Insertable<ShoppingStoreRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ShoppingStoreRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ShoppingStoreRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
    );
  }

  @override
  $ShoppingStoresTable createAlias(String alias) {
    return $ShoppingStoresTable(attachedDatabase, alias);
  }
}

class ShoppingStoreRow extends DataClass
    implements Insertable<ShoppingStoreRow> {
  /// Server id.
  final int id;
  final String name;
  const ShoppingStoreRow({required this.id, required this.name});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    return map;
  }

  ShoppingStoresCompanion toCompanion(bool nullToAbsent) {
    return ShoppingStoresCompanion(id: Value(id), name: Value(name));
  }

  factory ShoppingStoreRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ShoppingStoreRow(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
    };
  }

  ShoppingStoreRow copyWith({int? id, String? name}) =>
      ShoppingStoreRow(id: id ?? this.id, name: name ?? this.name);
  ShoppingStoreRow copyWithCompanion(ShoppingStoresCompanion data) {
    return ShoppingStoreRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ShoppingStoreRow(')
          ..write('id: $id, ')
          ..write('name: $name')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ShoppingStoreRow &&
          other.id == this.id &&
          other.name == this.name);
}

class ShoppingStoresCompanion extends UpdateCompanion<ShoppingStoreRow> {
  final Value<int> id;
  final Value<String> name;
  const ShoppingStoresCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
  });
  ShoppingStoresCompanion.insert({
    this.id = const Value.absent(),
    required String name,
  }) : name = Value(name);
  static Insertable<ShoppingStoreRow> custom({
    Expression<int>? id,
    Expression<String>? name,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
    });
  }

  ShoppingStoresCompanion copyWith({Value<int>? id, Value<String>? name}) {
    return ShoppingStoresCompanion(id: id ?? this.id, name: name ?? this.name);
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ShoppingStoresCompanion(')
          ..write('id: $id, ')
          ..write('name: $name')
          ..write(')'))
        .toString();
  }
}

class $TasksTable extends Tasks with TableInfo<$TasksTable, TaskRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TasksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _serverIdMeta = const VerificationMeta(
    'serverId',
  );
  @override
  late final GeneratedColumn<int> serverId = GeneratedColumn<int>(
    'server_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _parentIdMeta = const VerificationMeta(
    'parentId',
  );
  @override
  late final GeneratedColumn<int> parentId = GeneratedColumn<int>(
    'parent_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES tasks (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('misc'),
  );
  static const VerificationMeta _priorityMeta = const VerificationMeta(
    'priority',
  );
  @override
  late final GeneratedColumn<String> priority = GeneratedColumn<String>(
    'priority',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('none'),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('open'),
  );
  static const VerificationMeta _startDateMeta = const VerificationMeta(
    'startDate',
  );
  @override
  late final GeneratedColumn<String> startDate = GeneratedColumn<String>(
    'start_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueDateMeta = const VerificationMeta(
    'dueDate',
  );
  @override
  late final GeneratedColumn<String> dueDate = GeneratedColumn<String>(
    'due_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueTimeMeta = const VerificationMeta(
    'dueTime',
  );
  @override
  late final GeneratedColumn<String> dueTime = GeneratedColumn<String>(
    'due_time',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _assigneeIdsMeta = const VerificationMeta(
    'assigneeIds',
  );
  @override
  late final GeneratedColumn<String> assigneeIds = GeneratedColumn<String>(
    'assignee_ids',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<int> createdBy = GeneratedColumn<int>(
    'created_by',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isRecurringMeta = const VerificationMeta(
    'isRecurring',
  );
  @override
  late final GeneratedColumn<bool> isRecurring = GeneratedColumn<bool>(
    'is_recurring',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_recurring" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _recurrenceRuleMeta = const VerificationMeta(
    'recurrenceRule',
  );
  @override
  late final GeneratedColumn<String> recurrenceRule = GeneratedColumn<String>(
    'recurrence_rule',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _recurrenceFromCompletionMeta =
      const VerificationMeta('recurrenceFromCompletion');
  @override
  late final GeneratedColumn<bool> recurrenceFromCompletion =
      GeneratedColumn<bool>(
        'recurrence_from_completion',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("recurrence_from_completion" IN (0, 1))',
        ),
        defaultValue: const Constant(false),
      );
  static const VerificationMeta _rotationModeMeta = const VerificationMeta(
    'rotationMode',
  );
  @override
  late final GeneratedColumn<String> rotationMode = GeneratedColumn<String>(
    'rotation_mode',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _rotationPoolMeta = const VerificationMeta(
    'rotationPool',
  );
  @override
  late final GeneratedColumn<String> rotationPool = GeneratedColumn<String>(
    'rotation_pool',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _rotationNextUserMeta = const VerificationMeta(
    'rotationNextUser',
  );
  @override
  late final GeneratedColumn<int> rotationNextUser = GeneratedColumn<int>(
    'rotation_next_user',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pointsMeta = const VerificationMeta('points');
  @override
  late final GeneratedColumn<int> points = GeneratedColumn<int>(
    'points',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _visibilityMeta = const VerificationMeta(
    'visibility',
  );
  @override
  late final GeneratedColumn<String> visibility = GeneratedColumn<String>(
    'visibility',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('all'),
  );
  static const VerificationMeta _lockedMeta = const VerificationMeta('locked');
  @override
  late final GeneratedColumn<bool> locked = GeneratedColumn<bool>(
    'locked',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("locked" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _countdownMeta = const VerificationMeta(
    'countdown',
  );
  @override
  late final GeneratedColumn<bool> countdown = GeneratedColumn<bool>(
    'countdown',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("countdown" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _hasReminderMeta = const VerificationMeta(
    'hasReminder',
  );
  @override
  late final GeneratedColumn<bool> hasReminder = GeneratedColumn<bool>(
    'has_reminder',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("has_reminder" IN (0, 1))',
    ),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _tagsMeta = const VerificationMeta('tags');
  @override
  late final GeneratedColumn<String> tags = GeneratedColumn<String>(
    'tags',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _syncTargetMeta = const VerificationMeta(
    'syncTarget',
  );
  @override
  late final GeneratedColumn<String> syncTarget = GeneratedColumn<String>(
    'sync_target',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncedListIdMeta = const VerificationMeta(
    'syncedListId',
  );
  @override
  late final GeneratedColumn<int> syncedListId = GeneratedColumn<int>(
    'synced_list_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncedListNameMeta = const VerificationMeta(
    'syncedListName',
  );
  @override
  late final GeneratedColumn<String> syncedListName = GeneratedColumn<String>(
    'synced_list_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncedListAccountMeta = const VerificationMeta(
    'syncedListAccount',
  );
  @override
  late final GeneratedColumn<String> syncedListAccount =
      GeneratedColumn<String>(
        'synced_list_account',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _isRoutineMeta = const VerificationMeta(
    'isRoutine',
  );
  @override
  late final GeneratedColumn<bool> isRoutine = GeneratedColumn<bool>(
    'is_routine',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_routine" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _lastDoneAtMeta = const VerificationMeta(
    'lastDoneAt',
  );
  @override
  late final GeneratedColumn<String> lastDoneAt = GeneratedColumn<String>(
    'last_done_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastDoneByMeta = const VerificationMeta(
    'lastDoneBy',
  );
  @override
  late final GeneratedColumn<String> lastDoneBy = GeneratedColumn<String>(
    'last_done_by',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _externalSourceMeta = const VerificationMeta(
    'externalSource',
  );
  @override
  late final GeneratedColumn<String> externalSource = GeneratedColumn<String>(
    'external_source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pendingDeleteMeta = const VerificationMeta(
    'pendingDelete',
  );
  @override
  late final GeneratedColumn<bool> pendingDelete = GeneratedColumn<bool>(
    'pending_delete',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("pending_delete" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    serverId,
    parentId,
    title,
    description,
    category,
    priority,
    status,
    startDate,
    dueDate,
    dueTime,
    assigneeIds,
    createdBy,
    isRecurring,
    recurrenceRule,
    recurrenceFromCompletion,
    rotationMode,
    rotationPool,
    rotationNextUser,
    points,
    visibility,
    locked,
    countdown,
    hasReminder,
    sortOrder,
    tags,
    syncTarget,
    syncedListId,
    syncedListName,
    syncedListAccount,
    isRoutine,
    lastDoneAt,
    lastDoneBy,
    externalSource,
    createdAt,
    pendingDelete,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tasks';
  @override
  VerificationContext validateIntegrity(
    Insertable<TaskRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('server_id')) {
      context.handle(
        _serverIdMeta,
        serverId.isAcceptableOrUnknown(data['server_id']!, _serverIdMeta),
      );
    }
    if (data.containsKey('parent_id')) {
      context.handle(
        _parentIdMeta,
        parentId.isAcceptableOrUnknown(data['parent_id']!, _parentIdMeta),
      );
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    }
    if (data.containsKey('priority')) {
      context.handle(
        _priorityMeta,
        priority.isAcceptableOrUnknown(data['priority']!, _priorityMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('start_date')) {
      context.handle(
        _startDateMeta,
        startDate.isAcceptableOrUnknown(data['start_date']!, _startDateMeta),
      );
    }
    if (data.containsKey('due_date')) {
      context.handle(
        _dueDateMeta,
        dueDate.isAcceptableOrUnknown(data['due_date']!, _dueDateMeta),
      );
    }
    if (data.containsKey('due_time')) {
      context.handle(
        _dueTimeMeta,
        dueTime.isAcceptableOrUnknown(data['due_time']!, _dueTimeMeta),
      );
    }
    if (data.containsKey('assignee_ids')) {
      context.handle(
        _assigneeIdsMeta,
        assigneeIds.isAcceptableOrUnknown(
          data['assignee_ids']!,
          _assigneeIdsMeta,
        ),
      );
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    }
    if (data.containsKey('is_recurring')) {
      context.handle(
        _isRecurringMeta,
        isRecurring.isAcceptableOrUnknown(
          data['is_recurring']!,
          _isRecurringMeta,
        ),
      );
    }
    if (data.containsKey('recurrence_rule')) {
      context.handle(
        _recurrenceRuleMeta,
        recurrenceRule.isAcceptableOrUnknown(
          data['recurrence_rule']!,
          _recurrenceRuleMeta,
        ),
      );
    }
    if (data.containsKey('recurrence_from_completion')) {
      context.handle(
        _recurrenceFromCompletionMeta,
        recurrenceFromCompletion.isAcceptableOrUnknown(
          data['recurrence_from_completion']!,
          _recurrenceFromCompletionMeta,
        ),
      );
    }
    if (data.containsKey('rotation_mode')) {
      context.handle(
        _rotationModeMeta,
        rotationMode.isAcceptableOrUnknown(
          data['rotation_mode']!,
          _rotationModeMeta,
        ),
      );
    }
    if (data.containsKey('rotation_pool')) {
      context.handle(
        _rotationPoolMeta,
        rotationPool.isAcceptableOrUnknown(
          data['rotation_pool']!,
          _rotationPoolMeta,
        ),
      );
    }
    if (data.containsKey('rotation_next_user')) {
      context.handle(
        _rotationNextUserMeta,
        rotationNextUser.isAcceptableOrUnknown(
          data['rotation_next_user']!,
          _rotationNextUserMeta,
        ),
      );
    }
    if (data.containsKey('points')) {
      context.handle(
        _pointsMeta,
        points.isAcceptableOrUnknown(data['points']!, _pointsMeta),
      );
    }
    if (data.containsKey('visibility')) {
      context.handle(
        _visibilityMeta,
        visibility.isAcceptableOrUnknown(data['visibility']!, _visibilityMeta),
      );
    }
    if (data.containsKey('locked')) {
      context.handle(
        _lockedMeta,
        locked.isAcceptableOrUnknown(data['locked']!, _lockedMeta),
      );
    }
    if (data.containsKey('countdown')) {
      context.handle(
        _countdownMeta,
        countdown.isAcceptableOrUnknown(data['countdown']!, _countdownMeta),
      );
    }
    if (data.containsKey('has_reminder')) {
      context.handle(
        _hasReminderMeta,
        hasReminder.isAcceptableOrUnknown(
          data['has_reminder']!,
          _hasReminderMeta,
        ),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('tags')) {
      context.handle(
        _tagsMeta,
        tags.isAcceptableOrUnknown(data['tags']!, _tagsMeta),
      );
    }
    if (data.containsKey('sync_target')) {
      context.handle(
        _syncTargetMeta,
        syncTarget.isAcceptableOrUnknown(data['sync_target']!, _syncTargetMeta),
      );
    }
    if (data.containsKey('synced_list_id')) {
      context.handle(
        _syncedListIdMeta,
        syncedListId.isAcceptableOrUnknown(
          data['synced_list_id']!,
          _syncedListIdMeta,
        ),
      );
    }
    if (data.containsKey('synced_list_name')) {
      context.handle(
        _syncedListNameMeta,
        syncedListName.isAcceptableOrUnknown(
          data['synced_list_name']!,
          _syncedListNameMeta,
        ),
      );
    }
    if (data.containsKey('synced_list_account')) {
      context.handle(
        _syncedListAccountMeta,
        syncedListAccount.isAcceptableOrUnknown(
          data['synced_list_account']!,
          _syncedListAccountMeta,
        ),
      );
    }
    if (data.containsKey('is_routine')) {
      context.handle(
        _isRoutineMeta,
        isRoutine.isAcceptableOrUnknown(data['is_routine']!, _isRoutineMeta),
      );
    }
    if (data.containsKey('last_done_at')) {
      context.handle(
        _lastDoneAtMeta,
        lastDoneAt.isAcceptableOrUnknown(
          data['last_done_at']!,
          _lastDoneAtMeta,
        ),
      );
    }
    if (data.containsKey('last_done_by')) {
      context.handle(
        _lastDoneByMeta,
        lastDoneBy.isAcceptableOrUnknown(
          data['last_done_by']!,
          _lastDoneByMeta,
        ),
      );
    }
    if (data.containsKey('external_source')) {
      context.handle(
        _externalSourceMeta,
        externalSource.isAcceptableOrUnknown(
          data['external_source']!,
          _externalSourceMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('pending_delete')) {
      context.handle(
        _pendingDeleteMeta,
        pendingDelete.isAcceptableOrUnknown(
          data['pending_delete']!,
          _pendingDeleteMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TaskRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TaskRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      serverId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}server_id'],
      ),
      parentId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}parent_id'],
      ),
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      )!,
      priority: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}priority'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      startDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}start_date'],
      ),
      dueDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}due_date'],
      ),
      dueTime: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}due_time'],
      ),
      assigneeIds: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}assignee_ids'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_by'],
      ),
      isRecurring: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_recurring'],
      )!,
      recurrenceRule: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recurrence_rule'],
      ),
      recurrenceFromCompletion: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}recurrence_from_completion'],
      )!,
      rotationMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rotation_mode'],
      ),
      rotationPool: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rotation_pool'],
      )!,
      rotationNextUser: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}rotation_next_user'],
      ),
      points: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}points'],
      )!,
      visibility: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}visibility'],
      )!,
      locked: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}locked'],
      )!,
      countdown: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}countdown'],
      )!,
      hasReminder: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}has_reminder'],
      ),
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      ),
      tags: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tags'],
      )!,
      syncTarget: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_target'],
      ),
      syncedListId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}synced_list_id'],
      ),
      syncedListName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}synced_list_name'],
      ),
      syncedListAccount: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}synced_list_account'],
      ),
      isRoutine: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_routine'],
      )!,
      lastDoneAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_done_at'],
      ),
      lastDoneBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_done_by'],
      ),
      externalSource: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}external_source'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      ),
      pendingDelete: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}pending_delete'],
      )!,
    );
  }

  @override
  $TasksTable createAlias(String alias) {
    return $TasksTable(attachedDatabase, alias);
  }
}

class TaskRow extends DataClass implements Insertable<TaskRow> {
  final int id;
  final int? serverId;

  /// Local id of the parent task; `null` for a top-level task.
  final int? parentId;
  final String title;
  final String? description;
  final String category;
  final String priority;
  final String status;

  /// Dates are kept as the server sends them: `YYYY-MM-DD` and `HH:MM`.
  final String? startDate;
  final String? dueDate;
  final String? dueTime;

  /// JSON array of member ids.
  final String assigneeIds;
  final int? createdBy;
  final bool isRecurring;
  final String? recurrenceRule;

  /// Whether the next one counts from the day it was ticked off rather than
  /// from its due date.
  final bool recurrenceFromCompletion;

  /// How the next one of a series is handed on (`round_robin`); `null` for
  /// not at all.
  final String? rotationMode;

  /// JSON array of the member ids it goes round, in their order.
  final String rotationPool;

  /// Who gets the next one, as the server reckons it.
  final int? rotationNextUser;
  final int points;
  final String visibility;
  final bool locked;

  /// Whether the overview counts down to it (`countdown`).
  final bool countdown;

  /// Whether a reminder of the signed-in person will go off for the task
  /// (`has_reminder` of the list, since v2.99.0). `null` where the server
  /// has not said: an older server, or a task it has not listed yet.
  final bool? hasReminder;
  final int? sortOrder;

  /// JSON array of strings.
  final String tags;

  /// The reminder list the server is still to write the task into, as the
  /// web app names it (`caldav:<account>|<url>`); `null` once mirrored or
  /// for none.
  final String? syncTarget;

  /// The reminder list the task is kept in, as the server names it
  /// (`synced_list`, since v2.104.0): its id, its name, and the account
  /// where another list has the same name (schema 21).
  final int? syncedListId;
  final String? syncedListName;
  final String? syncedListAccount;

  /// Whether it is a routine (`is_routine`, since v2.104.0): never overdue,
  /// with a view of its own (schema 22).
  final bool isRoutine;

  /// When and by whom the series of a routine was last done
  /// (`last_completion`); both `null` while nobody has.
  final String? lastDoneAt;
  final String? lastDoneBy;
  final String externalSource;
  final String? createdAt;
  final bool pendingDelete;
  const TaskRow({
    required this.id,
    this.serverId,
    this.parentId,
    required this.title,
    this.description,
    required this.category,
    required this.priority,
    required this.status,
    this.startDate,
    this.dueDate,
    this.dueTime,
    required this.assigneeIds,
    this.createdBy,
    required this.isRecurring,
    this.recurrenceRule,
    required this.recurrenceFromCompletion,
    this.rotationMode,
    required this.rotationPool,
    this.rotationNextUser,
    required this.points,
    required this.visibility,
    required this.locked,
    required this.countdown,
    this.hasReminder,
    this.sortOrder,
    required this.tags,
    this.syncTarget,
    this.syncedListId,
    this.syncedListName,
    this.syncedListAccount,
    required this.isRoutine,
    this.lastDoneAt,
    this.lastDoneBy,
    required this.externalSource,
    this.createdAt,
    required this.pendingDelete,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || serverId != null) {
      map['server_id'] = Variable<int>(serverId);
    }
    if (!nullToAbsent || parentId != null) {
      map['parent_id'] = Variable<int>(parentId);
    }
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    map['category'] = Variable<String>(category);
    map['priority'] = Variable<String>(priority);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || startDate != null) {
      map['start_date'] = Variable<String>(startDate);
    }
    if (!nullToAbsent || dueDate != null) {
      map['due_date'] = Variable<String>(dueDate);
    }
    if (!nullToAbsent || dueTime != null) {
      map['due_time'] = Variable<String>(dueTime);
    }
    map['assignee_ids'] = Variable<String>(assigneeIds);
    if (!nullToAbsent || createdBy != null) {
      map['created_by'] = Variable<int>(createdBy);
    }
    map['is_recurring'] = Variable<bool>(isRecurring);
    if (!nullToAbsent || recurrenceRule != null) {
      map['recurrence_rule'] = Variable<String>(recurrenceRule);
    }
    map['recurrence_from_completion'] = Variable<bool>(
      recurrenceFromCompletion,
    );
    if (!nullToAbsent || rotationMode != null) {
      map['rotation_mode'] = Variable<String>(rotationMode);
    }
    map['rotation_pool'] = Variable<String>(rotationPool);
    if (!nullToAbsent || rotationNextUser != null) {
      map['rotation_next_user'] = Variable<int>(rotationNextUser);
    }
    map['points'] = Variable<int>(points);
    map['visibility'] = Variable<String>(visibility);
    map['locked'] = Variable<bool>(locked);
    map['countdown'] = Variable<bool>(countdown);
    if (!nullToAbsent || hasReminder != null) {
      map['has_reminder'] = Variable<bool>(hasReminder);
    }
    if (!nullToAbsent || sortOrder != null) {
      map['sort_order'] = Variable<int>(sortOrder);
    }
    map['tags'] = Variable<String>(tags);
    if (!nullToAbsent || syncTarget != null) {
      map['sync_target'] = Variable<String>(syncTarget);
    }
    if (!nullToAbsent || syncedListId != null) {
      map['synced_list_id'] = Variable<int>(syncedListId);
    }
    if (!nullToAbsent || syncedListName != null) {
      map['synced_list_name'] = Variable<String>(syncedListName);
    }
    if (!nullToAbsent || syncedListAccount != null) {
      map['synced_list_account'] = Variable<String>(syncedListAccount);
    }
    map['is_routine'] = Variable<bool>(isRoutine);
    if (!nullToAbsent || lastDoneAt != null) {
      map['last_done_at'] = Variable<String>(lastDoneAt);
    }
    if (!nullToAbsent || lastDoneBy != null) {
      map['last_done_by'] = Variable<String>(lastDoneBy);
    }
    map['external_source'] = Variable<String>(externalSource);
    if (!nullToAbsent || createdAt != null) {
      map['created_at'] = Variable<String>(createdAt);
    }
    map['pending_delete'] = Variable<bool>(pendingDelete);
    return map;
  }

  TasksCompanion toCompanion(bool nullToAbsent) {
    return TasksCompanion(
      id: Value(id),
      serverId: serverId == null && nullToAbsent
          ? const Value.absent()
          : Value(serverId),
      parentId: parentId == null && nullToAbsent
          ? const Value.absent()
          : Value(parentId),
      title: Value(title),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      category: Value(category),
      priority: Value(priority),
      status: Value(status),
      startDate: startDate == null && nullToAbsent
          ? const Value.absent()
          : Value(startDate),
      dueDate: dueDate == null && nullToAbsent
          ? const Value.absent()
          : Value(dueDate),
      dueTime: dueTime == null && nullToAbsent
          ? const Value.absent()
          : Value(dueTime),
      assigneeIds: Value(assigneeIds),
      createdBy: createdBy == null && nullToAbsent
          ? const Value.absent()
          : Value(createdBy),
      isRecurring: Value(isRecurring),
      recurrenceRule: recurrenceRule == null && nullToAbsent
          ? const Value.absent()
          : Value(recurrenceRule),
      recurrenceFromCompletion: Value(recurrenceFromCompletion),
      rotationMode: rotationMode == null && nullToAbsent
          ? const Value.absent()
          : Value(rotationMode),
      rotationPool: Value(rotationPool),
      rotationNextUser: rotationNextUser == null && nullToAbsent
          ? const Value.absent()
          : Value(rotationNextUser),
      points: Value(points),
      visibility: Value(visibility),
      locked: Value(locked),
      countdown: Value(countdown),
      hasReminder: hasReminder == null && nullToAbsent
          ? const Value.absent()
          : Value(hasReminder),
      sortOrder: sortOrder == null && nullToAbsent
          ? const Value.absent()
          : Value(sortOrder),
      tags: Value(tags),
      syncTarget: syncTarget == null && nullToAbsent
          ? const Value.absent()
          : Value(syncTarget),
      syncedListId: syncedListId == null && nullToAbsent
          ? const Value.absent()
          : Value(syncedListId),
      syncedListName: syncedListName == null && nullToAbsent
          ? const Value.absent()
          : Value(syncedListName),
      syncedListAccount: syncedListAccount == null && nullToAbsent
          ? const Value.absent()
          : Value(syncedListAccount),
      isRoutine: Value(isRoutine),
      lastDoneAt: lastDoneAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastDoneAt),
      lastDoneBy: lastDoneBy == null && nullToAbsent
          ? const Value.absent()
          : Value(lastDoneBy),
      externalSource: Value(externalSource),
      createdAt: createdAt == null && nullToAbsent
          ? const Value.absent()
          : Value(createdAt),
      pendingDelete: Value(pendingDelete),
    );
  }

  factory TaskRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TaskRow(
      id: serializer.fromJson<int>(json['id']),
      serverId: serializer.fromJson<int?>(json['serverId']),
      parentId: serializer.fromJson<int?>(json['parentId']),
      title: serializer.fromJson<String>(json['title']),
      description: serializer.fromJson<String?>(json['description']),
      category: serializer.fromJson<String>(json['category']),
      priority: serializer.fromJson<String>(json['priority']),
      status: serializer.fromJson<String>(json['status']),
      startDate: serializer.fromJson<String?>(json['startDate']),
      dueDate: serializer.fromJson<String?>(json['dueDate']),
      dueTime: serializer.fromJson<String?>(json['dueTime']),
      assigneeIds: serializer.fromJson<String>(json['assigneeIds']),
      createdBy: serializer.fromJson<int?>(json['createdBy']),
      isRecurring: serializer.fromJson<bool>(json['isRecurring']),
      recurrenceRule: serializer.fromJson<String?>(json['recurrenceRule']),
      recurrenceFromCompletion: serializer.fromJson<bool>(
        json['recurrenceFromCompletion'],
      ),
      rotationMode: serializer.fromJson<String?>(json['rotationMode']),
      rotationPool: serializer.fromJson<String>(json['rotationPool']),
      rotationNextUser: serializer.fromJson<int?>(json['rotationNextUser']),
      points: serializer.fromJson<int>(json['points']),
      visibility: serializer.fromJson<String>(json['visibility']),
      locked: serializer.fromJson<bool>(json['locked']),
      countdown: serializer.fromJson<bool>(json['countdown']),
      hasReminder: serializer.fromJson<bool?>(json['hasReminder']),
      sortOrder: serializer.fromJson<int?>(json['sortOrder']),
      tags: serializer.fromJson<String>(json['tags']),
      syncTarget: serializer.fromJson<String?>(json['syncTarget']),
      syncedListId: serializer.fromJson<int?>(json['syncedListId']),
      syncedListName: serializer.fromJson<String?>(json['syncedListName']),
      syncedListAccount: serializer.fromJson<String?>(
        json['syncedListAccount'],
      ),
      isRoutine: serializer.fromJson<bool>(json['isRoutine']),
      lastDoneAt: serializer.fromJson<String?>(json['lastDoneAt']),
      lastDoneBy: serializer.fromJson<String?>(json['lastDoneBy']),
      externalSource: serializer.fromJson<String>(json['externalSource']),
      createdAt: serializer.fromJson<String?>(json['createdAt']),
      pendingDelete: serializer.fromJson<bool>(json['pendingDelete']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'serverId': serializer.toJson<int?>(serverId),
      'parentId': serializer.toJson<int?>(parentId),
      'title': serializer.toJson<String>(title),
      'description': serializer.toJson<String?>(description),
      'category': serializer.toJson<String>(category),
      'priority': serializer.toJson<String>(priority),
      'status': serializer.toJson<String>(status),
      'startDate': serializer.toJson<String?>(startDate),
      'dueDate': serializer.toJson<String?>(dueDate),
      'dueTime': serializer.toJson<String?>(dueTime),
      'assigneeIds': serializer.toJson<String>(assigneeIds),
      'createdBy': serializer.toJson<int?>(createdBy),
      'isRecurring': serializer.toJson<bool>(isRecurring),
      'recurrenceRule': serializer.toJson<String?>(recurrenceRule),
      'recurrenceFromCompletion': serializer.toJson<bool>(
        recurrenceFromCompletion,
      ),
      'rotationMode': serializer.toJson<String?>(rotationMode),
      'rotationPool': serializer.toJson<String>(rotationPool),
      'rotationNextUser': serializer.toJson<int?>(rotationNextUser),
      'points': serializer.toJson<int>(points),
      'visibility': serializer.toJson<String>(visibility),
      'locked': serializer.toJson<bool>(locked),
      'countdown': serializer.toJson<bool>(countdown),
      'hasReminder': serializer.toJson<bool?>(hasReminder),
      'sortOrder': serializer.toJson<int?>(sortOrder),
      'tags': serializer.toJson<String>(tags),
      'syncTarget': serializer.toJson<String?>(syncTarget),
      'syncedListId': serializer.toJson<int?>(syncedListId),
      'syncedListName': serializer.toJson<String?>(syncedListName),
      'syncedListAccount': serializer.toJson<String?>(syncedListAccount),
      'isRoutine': serializer.toJson<bool>(isRoutine),
      'lastDoneAt': serializer.toJson<String?>(lastDoneAt),
      'lastDoneBy': serializer.toJson<String?>(lastDoneBy),
      'externalSource': serializer.toJson<String>(externalSource),
      'createdAt': serializer.toJson<String?>(createdAt),
      'pendingDelete': serializer.toJson<bool>(pendingDelete),
    };
  }

  TaskRow copyWith({
    int? id,
    Value<int?> serverId = const Value.absent(),
    Value<int?> parentId = const Value.absent(),
    String? title,
    Value<String?> description = const Value.absent(),
    String? category,
    String? priority,
    String? status,
    Value<String?> startDate = const Value.absent(),
    Value<String?> dueDate = const Value.absent(),
    Value<String?> dueTime = const Value.absent(),
    String? assigneeIds,
    Value<int?> createdBy = const Value.absent(),
    bool? isRecurring,
    Value<String?> recurrenceRule = const Value.absent(),
    bool? recurrenceFromCompletion,
    Value<String?> rotationMode = const Value.absent(),
    String? rotationPool,
    Value<int?> rotationNextUser = const Value.absent(),
    int? points,
    String? visibility,
    bool? locked,
    bool? countdown,
    Value<bool?> hasReminder = const Value.absent(),
    Value<int?> sortOrder = const Value.absent(),
    String? tags,
    Value<String?> syncTarget = const Value.absent(),
    Value<int?> syncedListId = const Value.absent(),
    Value<String?> syncedListName = const Value.absent(),
    Value<String?> syncedListAccount = const Value.absent(),
    bool? isRoutine,
    Value<String?> lastDoneAt = const Value.absent(),
    Value<String?> lastDoneBy = const Value.absent(),
    String? externalSource,
    Value<String?> createdAt = const Value.absent(),
    bool? pendingDelete,
  }) => TaskRow(
    id: id ?? this.id,
    serverId: serverId.present ? serverId.value : this.serverId,
    parentId: parentId.present ? parentId.value : this.parentId,
    title: title ?? this.title,
    description: description.present ? description.value : this.description,
    category: category ?? this.category,
    priority: priority ?? this.priority,
    status: status ?? this.status,
    startDate: startDate.present ? startDate.value : this.startDate,
    dueDate: dueDate.present ? dueDate.value : this.dueDate,
    dueTime: dueTime.present ? dueTime.value : this.dueTime,
    assigneeIds: assigneeIds ?? this.assigneeIds,
    createdBy: createdBy.present ? createdBy.value : this.createdBy,
    isRecurring: isRecurring ?? this.isRecurring,
    recurrenceRule: recurrenceRule.present
        ? recurrenceRule.value
        : this.recurrenceRule,
    recurrenceFromCompletion:
        recurrenceFromCompletion ?? this.recurrenceFromCompletion,
    rotationMode: rotationMode.present ? rotationMode.value : this.rotationMode,
    rotationPool: rotationPool ?? this.rotationPool,
    rotationNextUser: rotationNextUser.present
        ? rotationNextUser.value
        : this.rotationNextUser,
    points: points ?? this.points,
    visibility: visibility ?? this.visibility,
    locked: locked ?? this.locked,
    countdown: countdown ?? this.countdown,
    hasReminder: hasReminder.present ? hasReminder.value : this.hasReminder,
    sortOrder: sortOrder.present ? sortOrder.value : this.sortOrder,
    tags: tags ?? this.tags,
    syncTarget: syncTarget.present ? syncTarget.value : this.syncTarget,
    syncedListId: syncedListId.present ? syncedListId.value : this.syncedListId,
    syncedListName: syncedListName.present
        ? syncedListName.value
        : this.syncedListName,
    syncedListAccount: syncedListAccount.present
        ? syncedListAccount.value
        : this.syncedListAccount,
    isRoutine: isRoutine ?? this.isRoutine,
    lastDoneAt: lastDoneAt.present ? lastDoneAt.value : this.lastDoneAt,
    lastDoneBy: lastDoneBy.present ? lastDoneBy.value : this.lastDoneBy,
    externalSource: externalSource ?? this.externalSource,
    createdAt: createdAt.present ? createdAt.value : this.createdAt,
    pendingDelete: pendingDelete ?? this.pendingDelete,
  );
  TaskRow copyWithCompanion(TasksCompanion data) {
    return TaskRow(
      id: data.id.present ? data.id.value : this.id,
      serverId: data.serverId.present ? data.serverId.value : this.serverId,
      parentId: data.parentId.present ? data.parentId.value : this.parentId,
      title: data.title.present ? data.title.value : this.title,
      description: data.description.present
          ? data.description.value
          : this.description,
      category: data.category.present ? data.category.value : this.category,
      priority: data.priority.present ? data.priority.value : this.priority,
      status: data.status.present ? data.status.value : this.status,
      startDate: data.startDate.present ? data.startDate.value : this.startDate,
      dueDate: data.dueDate.present ? data.dueDate.value : this.dueDate,
      dueTime: data.dueTime.present ? data.dueTime.value : this.dueTime,
      assigneeIds: data.assigneeIds.present
          ? data.assigneeIds.value
          : this.assigneeIds,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      isRecurring: data.isRecurring.present
          ? data.isRecurring.value
          : this.isRecurring,
      recurrenceRule: data.recurrenceRule.present
          ? data.recurrenceRule.value
          : this.recurrenceRule,
      recurrenceFromCompletion: data.recurrenceFromCompletion.present
          ? data.recurrenceFromCompletion.value
          : this.recurrenceFromCompletion,
      rotationMode: data.rotationMode.present
          ? data.rotationMode.value
          : this.rotationMode,
      rotationPool: data.rotationPool.present
          ? data.rotationPool.value
          : this.rotationPool,
      rotationNextUser: data.rotationNextUser.present
          ? data.rotationNextUser.value
          : this.rotationNextUser,
      points: data.points.present ? data.points.value : this.points,
      visibility: data.visibility.present
          ? data.visibility.value
          : this.visibility,
      locked: data.locked.present ? data.locked.value : this.locked,
      countdown: data.countdown.present ? data.countdown.value : this.countdown,
      hasReminder: data.hasReminder.present
          ? data.hasReminder.value
          : this.hasReminder,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      tags: data.tags.present ? data.tags.value : this.tags,
      syncTarget: data.syncTarget.present
          ? data.syncTarget.value
          : this.syncTarget,
      syncedListId: data.syncedListId.present
          ? data.syncedListId.value
          : this.syncedListId,
      syncedListName: data.syncedListName.present
          ? data.syncedListName.value
          : this.syncedListName,
      syncedListAccount: data.syncedListAccount.present
          ? data.syncedListAccount.value
          : this.syncedListAccount,
      isRoutine: data.isRoutine.present ? data.isRoutine.value : this.isRoutine,
      lastDoneAt: data.lastDoneAt.present
          ? data.lastDoneAt.value
          : this.lastDoneAt,
      lastDoneBy: data.lastDoneBy.present
          ? data.lastDoneBy.value
          : this.lastDoneBy,
      externalSource: data.externalSource.present
          ? data.externalSource.value
          : this.externalSource,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      pendingDelete: data.pendingDelete.present
          ? data.pendingDelete.value
          : this.pendingDelete,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TaskRow(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('parentId: $parentId, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('category: $category, ')
          ..write('priority: $priority, ')
          ..write('status: $status, ')
          ..write('startDate: $startDate, ')
          ..write('dueDate: $dueDate, ')
          ..write('dueTime: $dueTime, ')
          ..write('assigneeIds: $assigneeIds, ')
          ..write('createdBy: $createdBy, ')
          ..write('isRecurring: $isRecurring, ')
          ..write('recurrenceRule: $recurrenceRule, ')
          ..write('recurrenceFromCompletion: $recurrenceFromCompletion, ')
          ..write('rotationMode: $rotationMode, ')
          ..write('rotationPool: $rotationPool, ')
          ..write('rotationNextUser: $rotationNextUser, ')
          ..write('points: $points, ')
          ..write('visibility: $visibility, ')
          ..write('locked: $locked, ')
          ..write('countdown: $countdown, ')
          ..write('hasReminder: $hasReminder, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('tags: $tags, ')
          ..write('syncTarget: $syncTarget, ')
          ..write('syncedListId: $syncedListId, ')
          ..write('syncedListName: $syncedListName, ')
          ..write('syncedListAccount: $syncedListAccount, ')
          ..write('isRoutine: $isRoutine, ')
          ..write('lastDoneAt: $lastDoneAt, ')
          ..write('lastDoneBy: $lastDoneBy, ')
          ..write('externalSource: $externalSource, ')
          ..write('createdAt: $createdAt, ')
          ..write('pendingDelete: $pendingDelete')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    serverId,
    parentId,
    title,
    description,
    category,
    priority,
    status,
    startDate,
    dueDate,
    dueTime,
    assigneeIds,
    createdBy,
    isRecurring,
    recurrenceRule,
    recurrenceFromCompletion,
    rotationMode,
    rotationPool,
    rotationNextUser,
    points,
    visibility,
    locked,
    countdown,
    hasReminder,
    sortOrder,
    tags,
    syncTarget,
    syncedListId,
    syncedListName,
    syncedListAccount,
    isRoutine,
    lastDoneAt,
    lastDoneBy,
    externalSource,
    createdAt,
    pendingDelete,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TaskRow &&
          other.id == this.id &&
          other.serverId == this.serverId &&
          other.parentId == this.parentId &&
          other.title == this.title &&
          other.description == this.description &&
          other.category == this.category &&
          other.priority == this.priority &&
          other.status == this.status &&
          other.startDate == this.startDate &&
          other.dueDate == this.dueDate &&
          other.dueTime == this.dueTime &&
          other.assigneeIds == this.assigneeIds &&
          other.createdBy == this.createdBy &&
          other.isRecurring == this.isRecurring &&
          other.recurrenceRule == this.recurrenceRule &&
          other.recurrenceFromCompletion == this.recurrenceFromCompletion &&
          other.rotationMode == this.rotationMode &&
          other.rotationPool == this.rotationPool &&
          other.rotationNextUser == this.rotationNextUser &&
          other.points == this.points &&
          other.visibility == this.visibility &&
          other.locked == this.locked &&
          other.countdown == this.countdown &&
          other.hasReminder == this.hasReminder &&
          other.sortOrder == this.sortOrder &&
          other.tags == this.tags &&
          other.syncTarget == this.syncTarget &&
          other.syncedListId == this.syncedListId &&
          other.syncedListName == this.syncedListName &&
          other.syncedListAccount == this.syncedListAccount &&
          other.isRoutine == this.isRoutine &&
          other.lastDoneAt == this.lastDoneAt &&
          other.lastDoneBy == this.lastDoneBy &&
          other.externalSource == this.externalSource &&
          other.createdAt == this.createdAt &&
          other.pendingDelete == this.pendingDelete);
}

class TasksCompanion extends UpdateCompanion<TaskRow> {
  final Value<int> id;
  final Value<int?> serverId;
  final Value<int?> parentId;
  final Value<String> title;
  final Value<String?> description;
  final Value<String> category;
  final Value<String> priority;
  final Value<String> status;
  final Value<String?> startDate;
  final Value<String?> dueDate;
  final Value<String?> dueTime;
  final Value<String> assigneeIds;
  final Value<int?> createdBy;
  final Value<bool> isRecurring;
  final Value<String?> recurrenceRule;
  final Value<bool> recurrenceFromCompletion;
  final Value<String?> rotationMode;
  final Value<String> rotationPool;
  final Value<int?> rotationNextUser;
  final Value<int> points;
  final Value<String> visibility;
  final Value<bool> locked;
  final Value<bool> countdown;
  final Value<bool?> hasReminder;
  final Value<int?> sortOrder;
  final Value<String> tags;
  final Value<String?> syncTarget;
  final Value<int?> syncedListId;
  final Value<String?> syncedListName;
  final Value<String?> syncedListAccount;
  final Value<bool> isRoutine;
  final Value<String?> lastDoneAt;
  final Value<String?> lastDoneBy;
  final Value<String> externalSource;
  final Value<String?> createdAt;
  final Value<bool> pendingDelete;
  const TasksCompanion({
    this.id = const Value.absent(),
    this.serverId = const Value.absent(),
    this.parentId = const Value.absent(),
    this.title = const Value.absent(),
    this.description = const Value.absent(),
    this.category = const Value.absent(),
    this.priority = const Value.absent(),
    this.status = const Value.absent(),
    this.startDate = const Value.absent(),
    this.dueDate = const Value.absent(),
    this.dueTime = const Value.absent(),
    this.assigneeIds = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.isRecurring = const Value.absent(),
    this.recurrenceRule = const Value.absent(),
    this.recurrenceFromCompletion = const Value.absent(),
    this.rotationMode = const Value.absent(),
    this.rotationPool = const Value.absent(),
    this.rotationNextUser = const Value.absent(),
    this.points = const Value.absent(),
    this.visibility = const Value.absent(),
    this.locked = const Value.absent(),
    this.countdown = const Value.absent(),
    this.hasReminder = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.tags = const Value.absent(),
    this.syncTarget = const Value.absent(),
    this.syncedListId = const Value.absent(),
    this.syncedListName = const Value.absent(),
    this.syncedListAccount = const Value.absent(),
    this.isRoutine = const Value.absent(),
    this.lastDoneAt = const Value.absent(),
    this.lastDoneBy = const Value.absent(),
    this.externalSource = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.pendingDelete = const Value.absent(),
  });
  TasksCompanion.insert({
    this.id = const Value.absent(),
    this.serverId = const Value.absent(),
    this.parentId = const Value.absent(),
    required String title,
    this.description = const Value.absent(),
    this.category = const Value.absent(),
    this.priority = const Value.absent(),
    this.status = const Value.absent(),
    this.startDate = const Value.absent(),
    this.dueDate = const Value.absent(),
    this.dueTime = const Value.absent(),
    this.assigneeIds = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.isRecurring = const Value.absent(),
    this.recurrenceRule = const Value.absent(),
    this.recurrenceFromCompletion = const Value.absent(),
    this.rotationMode = const Value.absent(),
    this.rotationPool = const Value.absent(),
    this.rotationNextUser = const Value.absent(),
    this.points = const Value.absent(),
    this.visibility = const Value.absent(),
    this.locked = const Value.absent(),
    this.countdown = const Value.absent(),
    this.hasReminder = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.tags = const Value.absent(),
    this.syncTarget = const Value.absent(),
    this.syncedListId = const Value.absent(),
    this.syncedListName = const Value.absent(),
    this.syncedListAccount = const Value.absent(),
    this.isRoutine = const Value.absent(),
    this.lastDoneAt = const Value.absent(),
    this.lastDoneBy = const Value.absent(),
    this.externalSource = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.pendingDelete = const Value.absent(),
  }) : title = Value(title);
  static Insertable<TaskRow> custom({
    Expression<int>? id,
    Expression<int>? serverId,
    Expression<int>? parentId,
    Expression<String>? title,
    Expression<String>? description,
    Expression<String>? category,
    Expression<String>? priority,
    Expression<String>? status,
    Expression<String>? startDate,
    Expression<String>? dueDate,
    Expression<String>? dueTime,
    Expression<String>? assigneeIds,
    Expression<int>? createdBy,
    Expression<bool>? isRecurring,
    Expression<String>? recurrenceRule,
    Expression<bool>? recurrenceFromCompletion,
    Expression<String>? rotationMode,
    Expression<String>? rotationPool,
    Expression<int>? rotationNextUser,
    Expression<int>? points,
    Expression<String>? visibility,
    Expression<bool>? locked,
    Expression<bool>? countdown,
    Expression<bool>? hasReminder,
    Expression<int>? sortOrder,
    Expression<String>? tags,
    Expression<String>? syncTarget,
    Expression<int>? syncedListId,
    Expression<String>? syncedListName,
    Expression<String>? syncedListAccount,
    Expression<bool>? isRoutine,
    Expression<String>? lastDoneAt,
    Expression<String>? lastDoneBy,
    Expression<String>? externalSource,
    Expression<String>? createdAt,
    Expression<bool>? pendingDelete,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (serverId != null) 'server_id': serverId,
      if (parentId != null) 'parent_id': parentId,
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (category != null) 'category': category,
      if (priority != null) 'priority': priority,
      if (status != null) 'status': status,
      if (startDate != null) 'start_date': startDate,
      if (dueDate != null) 'due_date': dueDate,
      if (dueTime != null) 'due_time': dueTime,
      if (assigneeIds != null) 'assignee_ids': assigneeIds,
      if (createdBy != null) 'created_by': createdBy,
      if (isRecurring != null) 'is_recurring': isRecurring,
      if (recurrenceRule != null) 'recurrence_rule': recurrenceRule,
      if (recurrenceFromCompletion != null)
        'recurrence_from_completion': recurrenceFromCompletion,
      if (rotationMode != null) 'rotation_mode': rotationMode,
      if (rotationPool != null) 'rotation_pool': rotationPool,
      if (rotationNextUser != null) 'rotation_next_user': rotationNextUser,
      if (points != null) 'points': points,
      if (visibility != null) 'visibility': visibility,
      if (locked != null) 'locked': locked,
      if (countdown != null) 'countdown': countdown,
      if (hasReminder != null) 'has_reminder': hasReminder,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (tags != null) 'tags': tags,
      if (syncTarget != null) 'sync_target': syncTarget,
      if (syncedListId != null) 'synced_list_id': syncedListId,
      if (syncedListName != null) 'synced_list_name': syncedListName,
      if (syncedListAccount != null) 'synced_list_account': syncedListAccount,
      if (isRoutine != null) 'is_routine': isRoutine,
      if (lastDoneAt != null) 'last_done_at': lastDoneAt,
      if (lastDoneBy != null) 'last_done_by': lastDoneBy,
      if (externalSource != null) 'external_source': externalSource,
      if (createdAt != null) 'created_at': createdAt,
      if (pendingDelete != null) 'pending_delete': pendingDelete,
    });
  }

  TasksCompanion copyWith({
    Value<int>? id,
    Value<int?>? serverId,
    Value<int?>? parentId,
    Value<String>? title,
    Value<String?>? description,
    Value<String>? category,
    Value<String>? priority,
    Value<String>? status,
    Value<String?>? startDate,
    Value<String?>? dueDate,
    Value<String?>? dueTime,
    Value<String>? assigneeIds,
    Value<int?>? createdBy,
    Value<bool>? isRecurring,
    Value<String?>? recurrenceRule,
    Value<bool>? recurrenceFromCompletion,
    Value<String?>? rotationMode,
    Value<String>? rotationPool,
    Value<int?>? rotationNextUser,
    Value<int>? points,
    Value<String>? visibility,
    Value<bool>? locked,
    Value<bool>? countdown,
    Value<bool?>? hasReminder,
    Value<int?>? sortOrder,
    Value<String>? tags,
    Value<String?>? syncTarget,
    Value<int?>? syncedListId,
    Value<String?>? syncedListName,
    Value<String?>? syncedListAccount,
    Value<bool>? isRoutine,
    Value<String?>? lastDoneAt,
    Value<String?>? lastDoneBy,
    Value<String>? externalSource,
    Value<String?>? createdAt,
    Value<bool>? pendingDelete,
  }) {
    return TasksCompanion(
      id: id ?? this.id,
      serverId: serverId ?? this.serverId,
      parentId: parentId ?? this.parentId,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      startDate: startDate ?? this.startDate,
      dueDate: dueDate ?? this.dueDate,
      dueTime: dueTime ?? this.dueTime,
      assigneeIds: assigneeIds ?? this.assigneeIds,
      createdBy: createdBy ?? this.createdBy,
      isRecurring: isRecurring ?? this.isRecurring,
      recurrenceRule: recurrenceRule ?? this.recurrenceRule,
      recurrenceFromCompletion:
          recurrenceFromCompletion ?? this.recurrenceFromCompletion,
      rotationMode: rotationMode ?? this.rotationMode,
      rotationPool: rotationPool ?? this.rotationPool,
      rotationNextUser: rotationNextUser ?? this.rotationNextUser,
      points: points ?? this.points,
      visibility: visibility ?? this.visibility,
      locked: locked ?? this.locked,
      countdown: countdown ?? this.countdown,
      hasReminder: hasReminder ?? this.hasReminder,
      sortOrder: sortOrder ?? this.sortOrder,
      tags: tags ?? this.tags,
      syncTarget: syncTarget ?? this.syncTarget,
      syncedListId: syncedListId ?? this.syncedListId,
      syncedListName: syncedListName ?? this.syncedListName,
      syncedListAccount: syncedListAccount ?? this.syncedListAccount,
      isRoutine: isRoutine ?? this.isRoutine,
      lastDoneAt: lastDoneAt ?? this.lastDoneAt,
      lastDoneBy: lastDoneBy ?? this.lastDoneBy,
      externalSource: externalSource ?? this.externalSource,
      createdAt: createdAt ?? this.createdAt,
      pendingDelete: pendingDelete ?? this.pendingDelete,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (serverId.present) {
      map['server_id'] = Variable<int>(serverId.value);
    }
    if (parentId.present) {
      map['parent_id'] = Variable<int>(parentId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (priority.present) {
      map['priority'] = Variable<String>(priority.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (startDate.present) {
      map['start_date'] = Variable<String>(startDate.value);
    }
    if (dueDate.present) {
      map['due_date'] = Variable<String>(dueDate.value);
    }
    if (dueTime.present) {
      map['due_time'] = Variable<String>(dueTime.value);
    }
    if (assigneeIds.present) {
      map['assignee_ids'] = Variable<String>(assigneeIds.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<int>(createdBy.value);
    }
    if (isRecurring.present) {
      map['is_recurring'] = Variable<bool>(isRecurring.value);
    }
    if (recurrenceRule.present) {
      map['recurrence_rule'] = Variable<String>(recurrenceRule.value);
    }
    if (recurrenceFromCompletion.present) {
      map['recurrence_from_completion'] = Variable<bool>(
        recurrenceFromCompletion.value,
      );
    }
    if (rotationMode.present) {
      map['rotation_mode'] = Variable<String>(rotationMode.value);
    }
    if (rotationPool.present) {
      map['rotation_pool'] = Variable<String>(rotationPool.value);
    }
    if (rotationNextUser.present) {
      map['rotation_next_user'] = Variable<int>(rotationNextUser.value);
    }
    if (points.present) {
      map['points'] = Variable<int>(points.value);
    }
    if (visibility.present) {
      map['visibility'] = Variable<String>(visibility.value);
    }
    if (locked.present) {
      map['locked'] = Variable<bool>(locked.value);
    }
    if (countdown.present) {
      map['countdown'] = Variable<bool>(countdown.value);
    }
    if (hasReminder.present) {
      map['has_reminder'] = Variable<bool>(hasReminder.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (tags.present) {
      map['tags'] = Variable<String>(tags.value);
    }
    if (syncTarget.present) {
      map['sync_target'] = Variable<String>(syncTarget.value);
    }
    if (syncedListId.present) {
      map['synced_list_id'] = Variable<int>(syncedListId.value);
    }
    if (syncedListName.present) {
      map['synced_list_name'] = Variable<String>(syncedListName.value);
    }
    if (syncedListAccount.present) {
      map['synced_list_account'] = Variable<String>(syncedListAccount.value);
    }
    if (isRoutine.present) {
      map['is_routine'] = Variable<bool>(isRoutine.value);
    }
    if (lastDoneAt.present) {
      map['last_done_at'] = Variable<String>(lastDoneAt.value);
    }
    if (lastDoneBy.present) {
      map['last_done_by'] = Variable<String>(lastDoneBy.value);
    }
    if (externalSource.present) {
      map['external_source'] = Variable<String>(externalSource.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (pendingDelete.present) {
      map['pending_delete'] = Variable<bool>(pendingDelete.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TasksCompanion(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('parentId: $parentId, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('category: $category, ')
          ..write('priority: $priority, ')
          ..write('status: $status, ')
          ..write('startDate: $startDate, ')
          ..write('dueDate: $dueDate, ')
          ..write('dueTime: $dueTime, ')
          ..write('assigneeIds: $assigneeIds, ')
          ..write('createdBy: $createdBy, ')
          ..write('isRecurring: $isRecurring, ')
          ..write('recurrenceRule: $recurrenceRule, ')
          ..write('recurrenceFromCompletion: $recurrenceFromCompletion, ')
          ..write('rotationMode: $rotationMode, ')
          ..write('rotationPool: $rotationPool, ')
          ..write('rotationNextUser: $rotationNextUser, ')
          ..write('points: $points, ')
          ..write('visibility: $visibility, ')
          ..write('locked: $locked, ')
          ..write('countdown: $countdown, ')
          ..write('hasReminder: $hasReminder, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('tags: $tags, ')
          ..write('syncTarget: $syncTarget, ')
          ..write('syncedListId: $syncedListId, ')
          ..write('syncedListName: $syncedListName, ')
          ..write('syncedListAccount: $syncedListAccount, ')
          ..write('isRoutine: $isRoutine, ')
          ..write('lastDoneAt: $lastDoneAt, ')
          ..write('lastDoneBy: $lastDoneBy, ')
          ..write('externalSource: $externalSource, ')
          ..write('createdAt: $createdAt, ')
          ..write('pendingDelete: $pendingDelete')
          ..write(')'))
        .toString();
  }
}

class $TaskCategoriesTable extends TaskCategories
    with TableInfo<$TaskCategoriesTable, TaskCategoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TaskCategoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _labelKeyMeta = const VerificationMeta(
    'labelKey',
  );
  @override
  late final GeneratedColumn<String> labelKey = GeneratedColumn<String>(
    'label_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, name, labelKey, sortOrder];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'task_categories';
  @override
  VerificationContext validateIntegrity(
    Insertable<TaskCategoryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    }
    if (data.containsKey('label_key')) {
      context.handle(
        _labelKeyMeta,
        labelKey.isAcceptableOrUnknown(data['label_key']!, _labelKeyMeta),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  TaskCategoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TaskCategoryRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      ),
      labelKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}label_key'],
      ),
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
    );
  }

  @override
  $TaskCategoriesTable createAlias(String alias) {
    return $TaskCategoriesTable(attachedDatabase, alias);
  }
}

class TaskCategoryRow extends DataClass implements Insertable<TaskCategoryRow> {
  final String key;

  /// Custom name; `null` for a built-in category that is translated by key.
  final String? name;
  final String? labelKey;
  final int sortOrder;
  const TaskCategoryRow({
    required this.key,
    this.name,
    this.labelKey,
    required this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    if (!nullToAbsent || name != null) {
      map['name'] = Variable<String>(name);
    }
    if (!nullToAbsent || labelKey != null) {
      map['label_key'] = Variable<String>(labelKey);
    }
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  TaskCategoriesCompanion toCompanion(bool nullToAbsent) {
    return TaskCategoriesCompanion(
      key: Value(key),
      name: name == null && nullToAbsent ? const Value.absent() : Value(name),
      labelKey: labelKey == null && nullToAbsent
          ? const Value.absent()
          : Value(labelKey),
      sortOrder: Value(sortOrder),
    );
  }

  factory TaskCategoryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TaskCategoryRow(
      key: serializer.fromJson<String>(json['key']),
      name: serializer.fromJson<String?>(json['name']),
      labelKey: serializer.fromJson<String?>(json['labelKey']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'name': serializer.toJson<String?>(name),
      'labelKey': serializer.toJson<String?>(labelKey),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  TaskCategoryRow copyWith({
    String? key,
    Value<String?> name = const Value.absent(),
    Value<String?> labelKey = const Value.absent(),
    int? sortOrder,
  }) => TaskCategoryRow(
    key: key ?? this.key,
    name: name.present ? name.value : this.name,
    labelKey: labelKey.present ? labelKey.value : this.labelKey,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  TaskCategoryRow copyWithCompanion(TaskCategoriesCompanion data) {
    return TaskCategoryRow(
      key: data.key.present ? data.key.value : this.key,
      name: data.name.present ? data.name.value : this.name,
      labelKey: data.labelKey.present ? data.labelKey.value : this.labelKey,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TaskCategoryRow(')
          ..write('key: $key, ')
          ..write('name: $name, ')
          ..write('labelKey: $labelKey, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, name, labelKey, sortOrder);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TaskCategoryRow &&
          other.key == this.key &&
          other.name == this.name &&
          other.labelKey == this.labelKey &&
          other.sortOrder == this.sortOrder);
}

class TaskCategoriesCompanion extends UpdateCompanion<TaskCategoryRow> {
  final Value<String> key;
  final Value<String?> name;
  final Value<String?> labelKey;
  final Value<int> sortOrder;
  final Value<int> rowid;
  const TaskCategoriesCompanion({
    this.key = const Value.absent(),
    this.name = const Value.absent(),
    this.labelKey = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TaskCategoriesCompanion.insert({
    required String key,
    this.name = const Value.absent(),
    this.labelKey = const Value.absent(),
    required int sortOrder,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       sortOrder = Value(sortOrder);
  static Insertable<TaskCategoryRow> custom({
    Expression<String>? key,
    Expression<String>? name,
    Expression<String>? labelKey,
    Expression<int>? sortOrder,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (name != null) 'name': name,
      if (labelKey != null) 'label_key': labelKey,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TaskCategoriesCompanion copyWith({
    Value<String>? key,
    Value<String?>? name,
    Value<String?>? labelKey,
    Value<int>? sortOrder,
    Value<int>? rowid,
  }) {
    return TaskCategoriesCompanion(
      key: key ?? this.key,
      name: name ?? this.name,
      labelKey: labelKey ?? this.labelKey,
      sortOrder: sortOrder ?? this.sortOrder,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (labelKey.present) {
      map['label_key'] = Variable<String>(labelKey.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TaskCategoriesCompanion(')
          ..write('key: $key, ')
          ..write('name: $name, ')
          ..write('labelKey: $labelKey, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MembersTable extends Members with TableInfo<$MembersTable, MemberRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MembersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _displayNameMeta = const VerificationMeta(
    'displayName',
  );
  @override
  late final GeneratedColumn<String> displayName = GeneratedColumn<String>(
    'display_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _avatarColorMeta = const VerificationMeta(
    'avatarColor',
  );
  @override
  late final GeneratedColumn<String> avatarColor = GeneratedColumn<String>(
    'avatar_color',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    displayName,
    avatarColor,
    sortOrder,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'members';
  @override
  VerificationContext validateIntegrity(
    Insertable<MemberRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('display_name')) {
      context.handle(
        _displayNameMeta,
        displayName.isAcceptableOrUnknown(
          data['display_name']!,
          _displayNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_displayNameMeta);
    }
    if (data.containsKey('avatar_color')) {
      context.handle(
        _avatarColorMeta,
        avatarColor.isAcceptableOrUnknown(
          data['avatar_color']!,
          _avatarColorMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_avatarColorMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MemberRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MemberRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      displayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}display_name'],
      )!,
      avatarColor: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}avatar_color'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      ),
    );
  }

  @override
  $MembersTable createAlias(String alias) {
    return $MembersTable(attachedDatabase, alias);
  }
}

class MemberRow extends DataClass implements Insertable<MemberRow> {
  final int id;
  final String displayName;
  final String avatarColor;
  final int? sortOrder;
  const MemberRow({
    required this.id,
    required this.displayName,
    required this.avatarColor,
    this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['display_name'] = Variable<String>(displayName);
    map['avatar_color'] = Variable<String>(avatarColor);
    if (!nullToAbsent || sortOrder != null) {
      map['sort_order'] = Variable<int>(sortOrder);
    }
    return map;
  }

  MembersCompanion toCompanion(bool nullToAbsent) {
    return MembersCompanion(
      id: Value(id),
      displayName: Value(displayName),
      avatarColor: Value(avatarColor),
      sortOrder: sortOrder == null && nullToAbsent
          ? const Value.absent()
          : Value(sortOrder),
    );
  }

  factory MemberRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MemberRow(
      id: serializer.fromJson<int>(json['id']),
      displayName: serializer.fromJson<String>(json['displayName']),
      avatarColor: serializer.fromJson<String>(json['avatarColor']),
      sortOrder: serializer.fromJson<int?>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'displayName': serializer.toJson<String>(displayName),
      'avatarColor': serializer.toJson<String>(avatarColor),
      'sortOrder': serializer.toJson<int?>(sortOrder),
    };
  }

  MemberRow copyWith({
    int? id,
    String? displayName,
    String? avatarColor,
    Value<int?> sortOrder = const Value.absent(),
  }) => MemberRow(
    id: id ?? this.id,
    displayName: displayName ?? this.displayName,
    avatarColor: avatarColor ?? this.avatarColor,
    sortOrder: sortOrder.present ? sortOrder.value : this.sortOrder,
  );
  MemberRow copyWithCompanion(MembersCompanion data) {
    return MemberRow(
      id: data.id.present ? data.id.value : this.id,
      displayName: data.displayName.present
          ? data.displayName.value
          : this.displayName,
      avatarColor: data.avatarColor.present
          ? data.avatarColor.value
          : this.avatarColor,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MemberRow(')
          ..write('id: $id, ')
          ..write('displayName: $displayName, ')
          ..write('avatarColor: $avatarColor, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, displayName, avatarColor, sortOrder);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MemberRow &&
          other.id == this.id &&
          other.displayName == this.displayName &&
          other.avatarColor == this.avatarColor &&
          other.sortOrder == this.sortOrder);
}

class MembersCompanion extends UpdateCompanion<MemberRow> {
  final Value<int> id;
  final Value<String> displayName;
  final Value<String> avatarColor;
  final Value<int?> sortOrder;
  const MembersCompanion({
    this.id = const Value.absent(),
    this.displayName = const Value.absent(),
    this.avatarColor = const Value.absent(),
    this.sortOrder = const Value.absent(),
  });
  MembersCompanion.insert({
    this.id = const Value.absent(),
    required String displayName,
    required String avatarColor,
    this.sortOrder = const Value.absent(),
  }) : displayName = Value(displayName),
       avatarColor = Value(avatarColor);
  static Insertable<MemberRow> custom({
    Expression<int>? id,
    Expression<String>? displayName,
    Expression<String>? avatarColor,
    Expression<int>? sortOrder,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (displayName != null) 'display_name': displayName,
      if (avatarColor != null) 'avatar_color': avatarColor,
      if (sortOrder != null) 'sort_order': sortOrder,
    });
  }

  MembersCompanion copyWith({
    Value<int>? id,
    Value<String>? displayName,
    Value<String>? avatarColor,
    Value<int?>? sortOrder,
  }) {
    return MembersCompanion(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      avatarColor: avatarColor ?? this.avatarColor,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (displayName.present) {
      map['display_name'] = Variable<String>(displayName.value);
    }
    if (avatarColor.present) {
      map['avatar_color'] = Variable<String>(avatarColor.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MembersCompanion(')
          ..write('id: $id, ')
          ..write('displayName: $displayName, ')
          ..write('avatarColor: $avatarColor, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }
}

class $OutboxTable extends Outbox with TableInfo<$OutboxTable, OutboxRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _entityMeta = const VerificationMeta('entity');
  @override
  late final GeneratedColumn<String> entity = GeneratedColumn<String>(
    'entity',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _localIdMeta = const VerificationMeta(
    'localId',
  );
  @override
  late final GeneratedColumn<int> localId = GeneratedColumn<int>(
    'local_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _opMeta = const VerificationMeta('op');
  @override
  late final GeneratedColumn<String> op = GeneratedColumn<String>(
    'op',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadMeta = const VerificationMeta(
    'payload',
  );
  @override
  late final GeneratedColumn<String> payload = GeneratedColumn<String>(
    'payload',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _attemptsMeta = const VerificationMeta(
    'attempts',
  );
  @override
  late final GeneratedColumn<int> attempts = GeneratedColumn<int>(
    'attempts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _sendingSinceMeta = const VerificationMeta(
    'sendingSince',
  );
  @override
  late final GeneratedColumn<DateTime> sendingSince = GeneratedColumn<DateTime>(
    'sending_since',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    entity,
    localId,
    op,
    payload,
    attempts,
    createdAt,
    sendingSince,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<OutboxRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('entity')) {
      context.handle(
        _entityMeta,
        entity.isAcceptableOrUnknown(data['entity']!, _entityMeta),
      );
    } else if (isInserting) {
      context.missing(_entityMeta);
    }
    if (data.containsKey('local_id')) {
      context.handle(
        _localIdMeta,
        localId.isAcceptableOrUnknown(data['local_id']!, _localIdMeta),
      );
    } else if (isInserting) {
      context.missing(_localIdMeta);
    }
    if (data.containsKey('op')) {
      context.handle(_opMeta, op.isAcceptableOrUnknown(data['op']!, _opMeta));
    } else if (isInserting) {
      context.missing(_opMeta);
    }
    if (data.containsKey('payload')) {
      context.handle(
        _payloadMeta,
        payload.isAcceptableOrUnknown(data['payload']!, _payloadMeta),
      );
    }
    if (data.containsKey('attempts')) {
      context.handle(
        _attemptsMeta,
        attempts.isAcceptableOrUnknown(data['attempts']!, _attemptsMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('sending_since')) {
      context.handle(
        _sendingSinceMeta,
        sendingSince.isAcceptableOrUnknown(
          data['sending_since']!,
          _sendingSinceMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  OutboxRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OutboxRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      entity: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity'],
      )!,
      localId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}local_id'],
      )!,
      op: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}op'],
      )!,
      payload: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload'],
      )!,
      attempts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempts'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      sendingSince: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}sending_since'],
      ),
    );
  }

  @override
  $OutboxTable createAlias(String alias) {
    return $OutboxTable(attachedDatabase, alias);
  }
}

class OutboxRow extends DataClass implements Insertable<OutboxRow> {
  final int id;

  /// One of the `OutboxEntity` names.
  final String entity;
  final int localId;

  /// One of the `OutboxOp` names.
  final String op;
  final String payload;
  final int attempts;
  final DateTime createdAt;

  /// Set while a sync is sending this change, so nothing merges into a
  /// request that is already on its way. It lives in the database because
  /// the app and a background run are two isolates with one queue.
  final DateTime? sendingSince;
  const OutboxRow({
    required this.id,
    required this.entity,
    required this.localId,
    required this.op,
    required this.payload,
    required this.attempts,
    required this.createdAt,
    this.sendingSince,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['entity'] = Variable<String>(entity);
    map['local_id'] = Variable<int>(localId);
    map['op'] = Variable<String>(op);
    map['payload'] = Variable<String>(payload);
    map['attempts'] = Variable<int>(attempts);
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || sendingSince != null) {
      map['sending_since'] = Variable<DateTime>(sendingSince);
    }
    return map;
  }

  OutboxCompanion toCompanion(bool nullToAbsent) {
    return OutboxCompanion(
      id: Value(id),
      entity: Value(entity),
      localId: Value(localId),
      op: Value(op),
      payload: Value(payload),
      attempts: Value(attempts),
      createdAt: Value(createdAt),
      sendingSince: sendingSince == null && nullToAbsent
          ? const Value.absent()
          : Value(sendingSince),
    );
  }

  factory OutboxRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OutboxRow(
      id: serializer.fromJson<int>(json['id']),
      entity: serializer.fromJson<String>(json['entity']),
      localId: serializer.fromJson<int>(json['localId']),
      op: serializer.fromJson<String>(json['op']),
      payload: serializer.fromJson<String>(json['payload']),
      attempts: serializer.fromJson<int>(json['attempts']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      sendingSince: serializer.fromJson<DateTime?>(json['sendingSince']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'entity': serializer.toJson<String>(entity),
      'localId': serializer.toJson<int>(localId),
      'op': serializer.toJson<String>(op),
      'payload': serializer.toJson<String>(payload),
      'attempts': serializer.toJson<int>(attempts),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'sendingSince': serializer.toJson<DateTime?>(sendingSince),
    };
  }

  OutboxRow copyWith({
    int? id,
    String? entity,
    int? localId,
    String? op,
    String? payload,
    int? attempts,
    DateTime? createdAt,
    Value<DateTime?> sendingSince = const Value.absent(),
  }) => OutboxRow(
    id: id ?? this.id,
    entity: entity ?? this.entity,
    localId: localId ?? this.localId,
    op: op ?? this.op,
    payload: payload ?? this.payload,
    attempts: attempts ?? this.attempts,
    createdAt: createdAt ?? this.createdAt,
    sendingSince: sendingSince.present ? sendingSince.value : this.sendingSince,
  );
  OutboxRow copyWithCompanion(OutboxCompanion data) {
    return OutboxRow(
      id: data.id.present ? data.id.value : this.id,
      entity: data.entity.present ? data.entity.value : this.entity,
      localId: data.localId.present ? data.localId.value : this.localId,
      op: data.op.present ? data.op.value : this.op,
      payload: data.payload.present ? data.payload.value : this.payload,
      attempts: data.attempts.present ? data.attempts.value : this.attempts,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      sendingSince: data.sendingSince.present
          ? data.sendingSince.value
          : this.sendingSince,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OutboxRow(')
          ..write('id: $id, ')
          ..write('entity: $entity, ')
          ..write('localId: $localId, ')
          ..write('op: $op, ')
          ..write('payload: $payload, ')
          ..write('attempts: $attempts, ')
          ..write('createdAt: $createdAt, ')
          ..write('sendingSince: $sendingSince')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    entity,
    localId,
    op,
    payload,
    attempts,
    createdAt,
    sendingSince,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OutboxRow &&
          other.id == this.id &&
          other.entity == this.entity &&
          other.localId == this.localId &&
          other.op == this.op &&
          other.payload == this.payload &&
          other.attempts == this.attempts &&
          other.createdAt == this.createdAt &&
          other.sendingSince == this.sendingSince);
}

class OutboxCompanion extends UpdateCompanion<OutboxRow> {
  final Value<int> id;
  final Value<String> entity;
  final Value<int> localId;
  final Value<String> op;
  final Value<String> payload;
  final Value<int> attempts;
  final Value<DateTime> createdAt;
  final Value<DateTime?> sendingSince;
  const OutboxCompanion({
    this.id = const Value.absent(),
    this.entity = const Value.absent(),
    this.localId = const Value.absent(),
    this.op = const Value.absent(),
    this.payload = const Value.absent(),
    this.attempts = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.sendingSince = const Value.absent(),
  });
  OutboxCompanion.insert({
    this.id = const Value.absent(),
    required String entity,
    required int localId,
    required String op,
    this.payload = const Value.absent(),
    this.attempts = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.sendingSince = const Value.absent(),
  }) : entity = Value(entity),
       localId = Value(localId),
       op = Value(op);
  static Insertable<OutboxRow> custom({
    Expression<int>? id,
    Expression<String>? entity,
    Expression<int>? localId,
    Expression<String>? op,
    Expression<String>? payload,
    Expression<int>? attempts,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? sendingSince,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (entity != null) 'entity': entity,
      if (localId != null) 'local_id': localId,
      if (op != null) 'op': op,
      if (payload != null) 'payload': payload,
      if (attempts != null) 'attempts': attempts,
      if (createdAt != null) 'created_at': createdAt,
      if (sendingSince != null) 'sending_since': sendingSince,
    });
  }

  OutboxCompanion copyWith({
    Value<int>? id,
    Value<String>? entity,
    Value<int>? localId,
    Value<String>? op,
    Value<String>? payload,
    Value<int>? attempts,
    Value<DateTime>? createdAt,
    Value<DateTime?>? sendingSince,
  }) {
    return OutboxCompanion(
      id: id ?? this.id,
      entity: entity ?? this.entity,
      localId: localId ?? this.localId,
      op: op ?? this.op,
      payload: payload ?? this.payload,
      attempts: attempts ?? this.attempts,
      createdAt: createdAt ?? this.createdAt,
      sendingSince: sendingSince ?? this.sendingSince,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (entity.present) {
      map['entity'] = Variable<String>(entity.value);
    }
    if (localId.present) {
      map['local_id'] = Variable<int>(localId.value);
    }
    if (op.present) {
      map['op'] = Variable<String>(op.value);
    }
    if (payload.present) {
      map['payload'] = Variable<String>(payload.value);
    }
    if (attempts.present) {
      map['attempts'] = Variable<int>(attempts.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (sendingSince.present) {
      map['sending_since'] = Variable<DateTime>(sendingSince.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OutboxCompanion(')
          ..write('id: $id, ')
          ..write('entity: $entity, ')
          ..write('localId: $localId, ')
          ..write('op: $op, ')
          ..write('payload: $payload, ')
          ..write('attempts: $attempts, ')
          ..write('createdAt: $createdAt, ')
          ..write('sendingSince: $sendingSince')
          ..write(')'))
        .toString();
  }
}

class $SyncIssuesTable extends SyncIssues
    with TableInfo<$SyncIssuesTable, SyncIssueRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncIssuesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _entityMeta = const VerificationMeta('entity');
  @override
  late final GeneratedColumn<String> entity = GeneratedColumn<String>(
    'entity',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _opMeta = const VerificationMeta('op');
  @override
  late final GeneratedColumn<String> op = GeneratedColumn<String>(
    'op',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _subjectMeta = const VerificationMeta(
    'subject',
  );
  @override
  late final GeneratedColumn<String> subject = GeneratedColumn<String>(
    'subject',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reasonMeta = const VerificationMeta('reason');
  @override
  late final GeneratedColumn<String> reason = GeneratedColumn<String>(
    'reason',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    entity,
    op,
    subject,
    reason,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_issues';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncIssueRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('entity')) {
      context.handle(
        _entityMeta,
        entity.isAcceptableOrUnknown(data['entity']!, _entityMeta),
      );
    } else if (isInserting) {
      context.missing(_entityMeta);
    }
    if (data.containsKey('op')) {
      context.handle(_opMeta, op.isAcceptableOrUnknown(data['op']!, _opMeta));
    } else if (isInserting) {
      context.missing(_opMeta);
    }
    if (data.containsKey('subject')) {
      context.handle(
        _subjectMeta,
        subject.isAcceptableOrUnknown(data['subject']!, _subjectMeta),
      );
    } else if (isInserting) {
      context.missing(_subjectMeta);
    }
    if (data.containsKey('reason')) {
      context.handle(
        _reasonMeta,
        reason.isAcceptableOrUnknown(data['reason']!, _reasonMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SyncIssueRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncIssueRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      entity: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity'],
      )!,
      op: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}op'],
      )!,
      subject: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}subject'],
      )!,
      reason: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reason'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $SyncIssuesTable createAlias(String alias) {
    return $SyncIssuesTable(attachedDatabase, alias);
  }
}

class SyncIssueRow extends DataClass implements Insertable<SyncIssueRow> {
  final int id;
  final String entity;
  final String op;

  /// What the change was about, for example the item name.
  final String subject;
  final String? reason;
  final DateTime createdAt;
  const SyncIssueRow({
    required this.id,
    required this.entity,
    required this.op,
    required this.subject,
    this.reason,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['entity'] = Variable<String>(entity);
    map['op'] = Variable<String>(op);
    map['subject'] = Variable<String>(subject);
    if (!nullToAbsent || reason != null) {
      map['reason'] = Variable<String>(reason);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  SyncIssuesCompanion toCompanion(bool nullToAbsent) {
    return SyncIssuesCompanion(
      id: Value(id),
      entity: Value(entity),
      op: Value(op),
      subject: Value(subject),
      reason: reason == null && nullToAbsent
          ? const Value.absent()
          : Value(reason),
      createdAt: Value(createdAt),
    );
  }

  factory SyncIssueRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncIssueRow(
      id: serializer.fromJson<int>(json['id']),
      entity: serializer.fromJson<String>(json['entity']),
      op: serializer.fromJson<String>(json['op']),
      subject: serializer.fromJson<String>(json['subject']),
      reason: serializer.fromJson<String?>(json['reason']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'entity': serializer.toJson<String>(entity),
      'op': serializer.toJson<String>(op),
      'subject': serializer.toJson<String>(subject),
      'reason': serializer.toJson<String?>(reason),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  SyncIssueRow copyWith({
    int? id,
    String? entity,
    String? op,
    String? subject,
    Value<String?> reason = const Value.absent(),
    DateTime? createdAt,
  }) => SyncIssueRow(
    id: id ?? this.id,
    entity: entity ?? this.entity,
    op: op ?? this.op,
    subject: subject ?? this.subject,
    reason: reason.present ? reason.value : this.reason,
    createdAt: createdAt ?? this.createdAt,
  );
  SyncIssueRow copyWithCompanion(SyncIssuesCompanion data) {
    return SyncIssueRow(
      id: data.id.present ? data.id.value : this.id,
      entity: data.entity.present ? data.entity.value : this.entity,
      op: data.op.present ? data.op.value : this.op,
      subject: data.subject.present ? data.subject.value : this.subject,
      reason: data.reason.present ? data.reason.value : this.reason,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncIssueRow(')
          ..write('id: $id, ')
          ..write('entity: $entity, ')
          ..write('op: $op, ')
          ..write('subject: $subject, ')
          ..write('reason: $reason, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, entity, op, subject, reason, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncIssueRow &&
          other.id == this.id &&
          other.entity == this.entity &&
          other.op == this.op &&
          other.subject == this.subject &&
          other.reason == this.reason &&
          other.createdAt == this.createdAt);
}

class SyncIssuesCompanion extends UpdateCompanion<SyncIssueRow> {
  final Value<int> id;
  final Value<String> entity;
  final Value<String> op;
  final Value<String> subject;
  final Value<String?> reason;
  final Value<DateTime> createdAt;
  const SyncIssuesCompanion({
    this.id = const Value.absent(),
    this.entity = const Value.absent(),
    this.op = const Value.absent(),
    this.subject = const Value.absent(),
    this.reason = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  SyncIssuesCompanion.insert({
    this.id = const Value.absent(),
    required String entity,
    required String op,
    required String subject,
    this.reason = const Value.absent(),
    this.createdAt = const Value.absent(),
  }) : entity = Value(entity),
       op = Value(op),
       subject = Value(subject);
  static Insertable<SyncIssueRow> custom({
    Expression<int>? id,
    Expression<String>? entity,
    Expression<String>? op,
    Expression<String>? subject,
    Expression<String>? reason,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (entity != null) 'entity': entity,
      if (op != null) 'op': op,
      if (subject != null) 'subject': subject,
      if (reason != null) 'reason': reason,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  SyncIssuesCompanion copyWith({
    Value<int>? id,
    Value<String>? entity,
    Value<String>? op,
    Value<String>? subject,
    Value<String?>? reason,
    Value<DateTime>? createdAt,
  }) {
    return SyncIssuesCompanion(
      id: id ?? this.id,
      entity: entity ?? this.entity,
      op: op ?? this.op,
      subject: subject ?? this.subject,
      reason: reason ?? this.reason,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (entity.present) {
      map['entity'] = Variable<String>(entity.value);
    }
    if (op.present) {
      map['op'] = Variable<String>(op.value);
    }
    if (subject.present) {
      map['subject'] = Variable<String>(subject.value);
    }
    if (reason.present) {
      map['reason'] = Variable<String>(reason.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncIssuesCompanion(')
          ..write('id: $id, ')
          ..write('entity: $entity, ')
          ..write('op: $op, ')
          ..write('subject: $subject, ')
          ..write('reason: $reason, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $MetaTable extends Meta with TableInfo<$MetaTable, MetaData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MetaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'meta';
  @override
  VerificationContext validateIntegrity(
    Insertable<MetaData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  MetaData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MetaData(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $MetaTable createAlias(String alias) {
    return $MetaTable(attachedDatabase, alias);
  }
}

class MetaData extends DataClass implements Insertable<MetaData> {
  final String key;
  final String value;
  const MetaData({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  MetaCompanion toCompanion(bool nullToAbsent) {
    return MetaCompanion(key: Value(key), value: Value(value));
  }

  factory MetaData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MetaData(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  MetaData copyWith({String? key, String? value}) =>
      MetaData(key: key ?? this.key, value: value ?? this.value);
  MetaData copyWithCompanion(MetaCompanion data) {
    return MetaData(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MetaData(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MetaData && other.key == this.key && other.value == this.value);
}

class MetaCompanion extends UpdateCompanion<MetaData> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const MetaCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MetaCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<MetaData> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MetaCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return MetaCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MetaCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReminderPlanTable extends ReminderPlan
    with TableInfo<$ReminderPlanTable, PlannedReminderRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReminderPlanTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _entityTypeMeta = const VerificationMeta(
    'entityType',
  );
  @override
  late final GeneratedColumn<String> entityType = GeneratedColumn<String>(
    'entity_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entityIdMeta = const VerificationMeta(
    'entityId',
  );
  @override
  late final GeneratedColumn<int> entityId = GeneratedColumn<int>(
    'entity_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entityTitleMeta = const VerificationMeta(
    'entityTitle',
  );
  @override
  late final GeneratedColumn<String> entityTitle = GeneratedColumn<String>(
    'entity_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _firesAtMeta = const VerificationMeta(
    'firesAt',
  );
  @override
  late final GeneratedColumn<DateTime> firesAt = GeneratedColumn<DateTime>(
    'fires_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _localeMeta = const VerificationMeta('locale');
  @override
  late final GeneratedColumn<String> locale = GeneratedColumn<String>(
    'locale',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _channelMeta = const VerificationMeta(
    'channel',
  );
  @override
  late final GeneratedColumn<String> channel = GeneratedColumn<String>(
    'channel',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _targetMeta = const VerificationMeta('target');
  @override
  late final GeneratedColumn<String> target = GeneratedColumn<String>(
    'target',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stateMeta = const VerificationMeta('state');
  @override
  late final GeneratedColumn<String> state = GeneratedColumn<String>(
    'state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _snoozedUntilMeta = const VerificationMeta(
    'snoozedUntil',
  );
  @override
  late final GeneratedColumn<DateTime> snoozedUntil = GeneratedColumn<DateTime>(
    'snoozed_until',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    entityType,
    entityId,
    entityTitle,
    firesAt,
    title,
    body,
    locale,
    channel,
    target,
    state,
    snoozedUntil,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reminder_plan';
  @override
  VerificationContext validateIntegrity(
    Insertable<PlannedReminderRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('entity_type')) {
      context.handle(
        _entityTypeMeta,
        entityType.isAcceptableOrUnknown(data['entity_type']!, _entityTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_entityTypeMeta);
    }
    if (data.containsKey('entity_id')) {
      context.handle(
        _entityIdMeta,
        entityId.isAcceptableOrUnknown(data['entity_id']!, _entityIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entityIdMeta);
    }
    if (data.containsKey('entity_title')) {
      context.handle(
        _entityTitleMeta,
        entityTitle.isAcceptableOrUnknown(
          data['entity_title']!,
          _entityTitleMeta,
        ),
      );
    }
    if (data.containsKey('fires_at')) {
      context.handle(
        _firesAtMeta,
        firesAt.isAcceptableOrUnknown(data['fires_at']!, _firesAtMeta),
      );
    } else if (isInserting) {
      context.missing(_firesAtMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('locale')) {
      context.handle(
        _localeMeta,
        locale.isAcceptableOrUnknown(data['locale']!, _localeMeta),
      );
    } else if (isInserting) {
      context.missing(_localeMeta);
    }
    if (data.containsKey('channel')) {
      context.handle(
        _channelMeta,
        channel.isAcceptableOrUnknown(data['channel']!, _channelMeta),
      );
    } else if (isInserting) {
      context.missing(_channelMeta);
    }
    if (data.containsKey('target')) {
      context.handle(
        _targetMeta,
        target.isAcceptableOrUnknown(data['target']!, _targetMeta),
      );
    } else if (isInserting) {
      context.missing(_targetMeta);
    }
    if (data.containsKey('state')) {
      context.handle(
        _stateMeta,
        state.isAcceptableOrUnknown(data['state']!, _stateMeta),
      );
    } else if (isInserting) {
      context.missing(_stateMeta);
    }
    if (data.containsKey('snoozed_until')) {
      context.handle(
        _snoozedUntilMeta,
        snoozedUntil.isAcceptableOrUnknown(
          data['snoozed_until']!,
          _snoozedUntilMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PlannedReminderRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlannedReminderRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      entityType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_type'],
      )!,
      entityId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}entity_id'],
      )!,
      entityTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_title'],
      )!,
      firesAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}fires_at'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      locale: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}locale'],
      )!,
      channel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}channel'],
      )!,
      target: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target'],
      )!,
      state: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}state'],
      )!,
      snoozedUntil: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}snoozed_until'],
      ),
    );
  }

  @override
  $ReminderPlanTable createAlias(String alias) {
    return $ReminderPlanTable(attachedDatabase, alias);
  }
}

class PlannedReminderRow extends DataClass
    implements Insertable<PlannedReminderRow> {
  /// The reminder's id on the server. It is also the number of the
  /// notification, so planning the same reminder twice replaces it.
  final int id;

  /// `entity_type` as the server names it, for example `task`.
  final String entityType;
  final int entityId;
  final String entityTitle;

  /// When the server says the reminder is due.
  final DateTime firesAt;

  /// The notification as it was handed to the system. No code of the app
  /// runs when it fires, so the wording is fixed when it is planned.
  final String title;
  final String body;

  /// Language of [title] and [body]; a different app language plans anew.
  final String locale;

  /// One of the `ReminderChannel` names.
  final String channel;

  /// Page of the app a tap opens (older rows: of the web app; a tap goes by
  /// the kind either way).
  final String target;

  /// One of the `ReminderState` names.
  final String state;

  /// Only for the state `snoozed`: when it shows again.
  final DateTime? snoozedUntil;
  const PlannedReminderRow({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.entityTitle,
    required this.firesAt,
    required this.title,
    required this.body,
    required this.locale,
    required this.channel,
    required this.target,
    required this.state,
    this.snoozedUntil,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['entity_type'] = Variable<String>(entityType);
    map['entity_id'] = Variable<int>(entityId);
    map['entity_title'] = Variable<String>(entityTitle);
    map['fires_at'] = Variable<DateTime>(firesAt);
    map['title'] = Variable<String>(title);
    map['body'] = Variable<String>(body);
    map['locale'] = Variable<String>(locale);
    map['channel'] = Variable<String>(channel);
    map['target'] = Variable<String>(target);
    map['state'] = Variable<String>(state);
    if (!nullToAbsent || snoozedUntil != null) {
      map['snoozed_until'] = Variable<DateTime>(snoozedUntil);
    }
    return map;
  }

  ReminderPlanCompanion toCompanion(bool nullToAbsent) {
    return ReminderPlanCompanion(
      id: Value(id),
      entityType: Value(entityType),
      entityId: Value(entityId),
      entityTitle: Value(entityTitle),
      firesAt: Value(firesAt),
      title: Value(title),
      body: Value(body),
      locale: Value(locale),
      channel: Value(channel),
      target: Value(target),
      state: Value(state),
      snoozedUntil: snoozedUntil == null && nullToAbsent
          ? const Value.absent()
          : Value(snoozedUntil),
    );
  }

  factory PlannedReminderRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlannedReminderRow(
      id: serializer.fromJson<int>(json['id']),
      entityType: serializer.fromJson<String>(json['entityType']),
      entityId: serializer.fromJson<int>(json['entityId']),
      entityTitle: serializer.fromJson<String>(json['entityTitle']),
      firesAt: serializer.fromJson<DateTime>(json['firesAt']),
      title: serializer.fromJson<String>(json['title']),
      body: serializer.fromJson<String>(json['body']),
      locale: serializer.fromJson<String>(json['locale']),
      channel: serializer.fromJson<String>(json['channel']),
      target: serializer.fromJson<String>(json['target']),
      state: serializer.fromJson<String>(json['state']),
      snoozedUntil: serializer.fromJson<DateTime?>(json['snoozedUntil']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'entityType': serializer.toJson<String>(entityType),
      'entityId': serializer.toJson<int>(entityId),
      'entityTitle': serializer.toJson<String>(entityTitle),
      'firesAt': serializer.toJson<DateTime>(firesAt),
      'title': serializer.toJson<String>(title),
      'body': serializer.toJson<String>(body),
      'locale': serializer.toJson<String>(locale),
      'channel': serializer.toJson<String>(channel),
      'target': serializer.toJson<String>(target),
      'state': serializer.toJson<String>(state),
      'snoozedUntil': serializer.toJson<DateTime?>(snoozedUntil),
    };
  }

  PlannedReminderRow copyWith({
    int? id,
    String? entityType,
    int? entityId,
    String? entityTitle,
    DateTime? firesAt,
    String? title,
    String? body,
    String? locale,
    String? channel,
    String? target,
    String? state,
    Value<DateTime?> snoozedUntil = const Value.absent(),
  }) => PlannedReminderRow(
    id: id ?? this.id,
    entityType: entityType ?? this.entityType,
    entityId: entityId ?? this.entityId,
    entityTitle: entityTitle ?? this.entityTitle,
    firesAt: firesAt ?? this.firesAt,
    title: title ?? this.title,
    body: body ?? this.body,
    locale: locale ?? this.locale,
    channel: channel ?? this.channel,
    target: target ?? this.target,
    state: state ?? this.state,
    snoozedUntil: snoozedUntil.present ? snoozedUntil.value : this.snoozedUntil,
  );
  PlannedReminderRow copyWithCompanion(ReminderPlanCompanion data) {
    return PlannedReminderRow(
      id: data.id.present ? data.id.value : this.id,
      entityType: data.entityType.present
          ? data.entityType.value
          : this.entityType,
      entityId: data.entityId.present ? data.entityId.value : this.entityId,
      entityTitle: data.entityTitle.present
          ? data.entityTitle.value
          : this.entityTitle,
      firesAt: data.firesAt.present ? data.firesAt.value : this.firesAt,
      title: data.title.present ? data.title.value : this.title,
      body: data.body.present ? data.body.value : this.body,
      locale: data.locale.present ? data.locale.value : this.locale,
      channel: data.channel.present ? data.channel.value : this.channel,
      target: data.target.present ? data.target.value : this.target,
      state: data.state.present ? data.state.value : this.state,
      snoozedUntil: data.snoozedUntil.present
          ? data.snoozedUntil.value
          : this.snoozedUntil,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlannedReminderRow(')
          ..write('id: $id, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('entityTitle: $entityTitle, ')
          ..write('firesAt: $firesAt, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('locale: $locale, ')
          ..write('channel: $channel, ')
          ..write('target: $target, ')
          ..write('state: $state, ')
          ..write('snoozedUntil: $snoozedUntil')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    entityType,
    entityId,
    entityTitle,
    firesAt,
    title,
    body,
    locale,
    channel,
    target,
    state,
    snoozedUntil,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlannedReminderRow &&
          other.id == this.id &&
          other.entityType == this.entityType &&
          other.entityId == this.entityId &&
          other.entityTitle == this.entityTitle &&
          other.firesAt == this.firesAt &&
          other.title == this.title &&
          other.body == this.body &&
          other.locale == this.locale &&
          other.channel == this.channel &&
          other.target == this.target &&
          other.state == this.state &&
          other.snoozedUntil == this.snoozedUntil);
}

class ReminderPlanCompanion extends UpdateCompanion<PlannedReminderRow> {
  final Value<int> id;
  final Value<String> entityType;
  final Value<int> entityId;
  final Value<String> entityTitle;
  final Value<DateTime> firesAt;
  final Value<String> title;
  final Value<String> body;
  final Value<String> locale;
  final Value<String> channel;
  final Value<String> target;
  final Value<String> state;
  final Value<DateTime?> snoozedUntil;
  const ReminderPlanCompanion({
    this.id = const Value.absent(),
    this.entityType = const Value.absent(),
    this.entityId = const Value.absent(),
    this.entityTitle = const Value.absent(),
    this.firesAt = const Value.absent(),
    this.title = const Value.absent(),
    this.body = const Value.absent(),
    this.locale = const Value.absent(),
    this.channel = const Value.absent(),
    this.target = const Value.absent(),
    this.state = const Value.absent(),
    this.snoozedUntil = const Value.absent(),
  });
  ReminderPlanCompanion.insert({
    this.id = const Value.absent(),
    required String entityType,
    required int entityId,
    this.entityTitle = const Value.absent(),
    required DateTime firesAt,
    required String title,
    required String body,
    required String locale,
    required String channel,
    required String target,
    required String state,
    this.snoozedUntil = const Value.absent(),
  }) : entityType = Value(entityType),
       entityId = Value(entityId),
       firesAt = Value(firesAt),
       title = Value(title),
       body = Value(body),
       locale = Value(locale),
       channel = Value(channel),
       target = Value(target),
       state = Value(state);
  static Insertable<PlannedReminderRow> custom({
    Expression<int>? id,
    Expression<String>? entityType,
    Expression<int>? entityId,
    Expression<String>? entityTitle,
    Expression<DateTime>? firesAt,
    Expression<String>? title,
    Expression<String>? body,
    Expression<String>? locale,
    Expression<String>? channel,
    Expression<String>? target,
    Expression<String>? state,
    Expression<DateTime>? snoozedUntil,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (entityType != null) 'entity_type': entityType,
      if (entityId != null) 'entity_id': entityId,
      if (entityTitle != null) 'entity_title': entityTitle,
      if (firesAt != null) 'fires_at': firesAt,
      if (title != null) 'title': title,
      if (body != null) 'body': body,
      if (locale != null) 'locale': locale,
      if (channel != null) 'channel': channel,
      if (target != null) 'target': target,
      if (state != null) 'state': state,
      if (snoozedUntil != null) 'snoozed_until': snoozedUntil,
    });
  }

  ReminderPlanCompanion copyWith({
    Value<int>? id,
    Value<String>? entityType,
    Value<int>? entityId,
    Value<String>? entityTitle,
    Value<DateTime>? firesAt,
    Value<String>? title,
    Value<String>? body,
    Value<String>? locale,
    Value<String>? channel,
    Value<String>? target,
    Value<String>? state,
    Value<DateTime?>? snoozedUntil,
  }) {
    return ReminderPlanCompanion(
      id: id ?? this.id,
      entityType: entityType ?? this.entityType,
      entityId: entityId ?? this.entityId,
      entityTitle: entityTitle ?? this.entityTitle,
      firesAt: firesAt ?? this.firesAt,
      title: title ?? this.title,
      body: body ?? this.body,
      locale: locale ?? this.locale,
      channel: channel ?? this.channel,
      target: target ?? this.target,
      state: state ?? this.state,
      snoozedUntil: snoozedUntil ?? this.snoozedUntil,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (entityType.present) {
      map['entity_type'] = Variable<String>(entityType.value);
    }
    if (entityId.present) {
      map['entity_id'] = Variable<int>(entityId.value);
    }
    if (entityTitle.present) {
      map['entity_title'] = Variable<String>(entityTitle.value);
    }
    if (firesAt.present) {
      map['fires_at'] = Variable<DateTime>(firesAt.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (locale.present) {
      map['locale'] = Variable<String>(locale.value);
    }
    if (channel.present) {
      map['channel'] = Variable<String>(channel.value);
    }
    if (target.present) {
      map['target'] = Variable<String>(target.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(state.value);
    }
    if (snoozedUntil.present) {
      map['snoozed_until'] = Variable<DateTime>(snoozedUntil.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReminderPlanCompanion(')
          ..write('id: $id, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('entityTitle: $entityTitle, ')
          ..write('firesAt: $firesAt, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('locale: $locale, ')
          ..write('channel: $channel, ')
          ..write('target: $target, ')
          ..write('state: $state, ')
          ..write('snoozedUntil: $snoozedUntil')
          ..write(')'))
        .toString();
  }
}

class $TaskRemindersTable extends TaskReminders
    with TableInfo<$TaskRemindersTable, TaskReminderRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TaskRemindersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _taskIdMeta = const VerificationMeta('taskId');
  @override
  late final GeneratedColumn<int> taskId = GeneratedColumn<int>(
    'task_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES tasks (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _remindAtMeta = const VerificationMeta(
    'remindAt',
  );
  @override
  late final GeneratedColumn<DateTime> remindAt = GeneratedColumn<DateTime>(
    'remind_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [taskId, remindAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'task_reminders';
  @override
  VerificationContext validateIntegrity(
    Insertable<TaskReminderRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('task_id')) {
      context.handle(
        _taskIdMeta,
        taskId.isAcceptableOrUnknown(data['task_id']!, _taskIdMeta),
      );
    }
    if (data.containsKey('remind_at')) {
      context.handle(
        _remindAtMeta,
        remindAt.isAcceptableOrUnknown(data['remind_at']!, _remindAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {taskId};
  @override
  TaskReminderRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TaskReminderRow(
      taskId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}task_id'],
      )!,
      remindAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}remind_at'],
      ),
    );
  }

  @override
  $TaskRemindersTable createAlias(String alias) {
    return $TaskRemindersTable(attachedDatabase, alias);
  }
}

class TaskReminderRow extends DataClass implements Insertable<TaskReminderRow> {
  /// Local id of the task.
  final int taskId;

  /// When to remind; `null` when the person has no reminder at this task.
  final DateTime? remindAt;
  const TaskReminderRow({required this.taskId, this.remindAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['task_id'] = Variable<int>(taskId);
    if (!nullToAbsent || remindAt != null) {
      map['remind_at'] = Variable<DateTime>(remindAt);
    }
    return map;
  }

  TaskRemindersCompanion toCompanion(bool nullToAbsent) {
    return TaskRemindersCompanion(
      taskId: Value(taskId),
      remindAt: remindAt == null && nullToAbsent
          ? const Value.absent()
          : Value(remindAt),
    );
  }

  factory TaskReminderRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TaskReminderRow(
      taskId: serializer.fromJson<int>(json['taskId']),
      remindAt: serializer.fromJson<DateTime?>(json['remindAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'taskId': serializer.toJson<int>(taskId),
      'remindAt': serializer.toJson<DateTime?>(remindAt),
    };
  }

  TaskReminderRow copyWith({
    int? taskId,
    Value<DateTime?> remindAt = const Value.absent(),
  }) => TaskReminderRow(
    taskId: taskId ?? this.taskId,
    remindAt: remindAt.present ? remindAt.value : this.remindAt,
  );
  TaskReminderRow copyWithCompanion(TaskRemindersCompanion data) {
    return TaskReminderRow(
      taskId: data.taskId.present ? data.taskId.value : this.taskId,
      remindAt: data.remindAt.present ? data.remindAt.value : this.remindAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TaskReminderRow(')
          ..write('taskId: $taskId, ')
          ..write('remindAt: $remindAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(taskId, remindAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TaskReminderRow &&
          other.taskId == this.taskId &&
          other.remindAt == this.remindAt);
}

class TaskRemindersCompanion extends UpdateCompanion<TaskReminderRow> {
  final Value<int> taskId;
  final Value<DateTime?> remindAt;
  const TaskRemindersCompanion({
    this.taskId = const Value.absent(),
    this.remindAt = const Value.absent(),
  });
  TaskRemindersCompanion.insert({
    this.taskId = const Value.absent(),
    this.remindAt = const Value.absent(),
  });
  static Insertable<TaskReminderRow> custom({
    Expression<int>? taskId,
    Expression<DateTime>? remindAt,
  }) {
    return RawValuesInsertable({
      if (taskId != null) 'task_id': taskId,
      if (remindAt != null) 'remind_at': remindAt,
    });
  }

  TaskRemindersCompanion copyWith({
    Value<int>? taskId,
    Value<DateTime?>? remindAt,
  }) {
    return TaskRemindersCompanion(
      taskId: taskId ?? this.taskId,
      remindAt: remindAt ?? this.remindAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (taskId.present) {
      map['task_id'] = Variable<int>(taskId.value);
    }
    if (remindAt.present) {
      map['remind_at'] = Variable<DateTime>(remindAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TaskRemindersCompanion(')
          ..write('taskId: $taskId, ')
          ..write('remindAt: $remindAt')
          ..write(')'))
        .toString();
  }
}

class $CalendarEventsTable extends CalendarEvents
    with TableInfo<$CalendarEventsTable, CalendarEventRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CalendarEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _eventIdMeta = const VerificationMeta(
    'eventId',
  );
  @override
  late final GeneratedColumn<int> eventId = GeneratedColumn<int>(
    'event_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _occurrenceMeta = const VerificationMeta(
    'occurrence',
  );
  @override
  late final GeneratedColumn<String> occurrence = GeneratedColumn<String>(
    'occurrence',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _seriesIdMeta = const VerificationMeta(
    'seriesId',
  );
  @override
  late final GeneratedColumn<int> seriesId = GeneratedColumn<int>(
    'series_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _locationMeta = const VerificationMeta(
    'location',
  );
  @override
  late final GeneratedColumn<String> location = GeneratedColumn<String>(
    'location',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _startsAtMeta = const VerificationMeta(
    'startsAt',
  );
  @override
  late final GeneratedColumn<String> startsAt = GeneratedColumn<String>(
    'starts_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endsAtMeta = const VerificationMeta('endsAt');
  @override
  late final GeneratedColumn<String> endsAt = GeneratedColumn<String>(
    'ends_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _allDayMeta = const VerificationMeta('allDay');
  @override
  late final GeneratedColumn<bool> allDay = GeneratedColumn<bool>(
    'all_day',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("all_day" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _colorMeta = const VerificationMeta('color');
  @override
  late final GeneratedColumn<String> color = GeneratedColumn<String>(
    'color',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sourceColorMeta = const VerificationMeta(
    'sourceColor',
  );
  @override
  late final GeneratedColumn<String> sourceColor = GeneratedColumn<String>(
    'source_color',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sourceNameMeta = const VerificationMeta(
    'sourceName',
  );
  @override
  late final GeneratedColumn<String> sourceName = GeneratedColumn<String>(
    'source_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _localCalendarColorMeta =
      const VerificationMeta('localCalendarColor');
  @override
  late final GeneratedColumn<String> localCalendarColor =
      GeneratedColumn<String>(
        'local_calendar_color',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _localCalendarNameMeta = const VerificationMeta(
    'localCalendarName',
  );
  @override
  late final GeneratedColumn<String> localCalendarName =
      GeneratedColumn<String>(
        'local_calendar_name',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _iconMeta = const VerificationMeta('icon');
  @override
  late final GeneratedColumn<String> icon = GeneratedColumn<String>(
    'icon',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _countdownMeta = const VerificationMeta(
    'countdown',
  );
  @override
  late final GeneratedColumn<bool> countdown = GeneratedColumn<bool>(
    'countdown',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("countdown" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _visibilityMeta = const VerificationMeta(
    'visibility',
  );
  @override
  late final GeneratedColumn<String> visibility = GeneratedColumn<String>(
    'visibility',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('all'),
  );
  static const VerificationMeta _recurrenceRuleMeta = const VerificationMeta(
    'recurrenceRule',
  );
  @override
  late final GeneratedColumn<String> recurrenceRule = GeneratedColumn<String>(
    'recurrence_rule',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<int> createdBy = GeneratedColumn<int>(
    'created_by',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _externalSourceMeta = const VerificationMeta(
    'externalSource',
  );
  @override
  late final GeneratedColumn<String> externalSource = GeneratedColumn<String>(
    'external_source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _providerStatusMeta = const VerificationMeta(
    'providerStatus',
  );
  @override
  late final GeneratedColumn<String> providerStatus = GeneratedColumn<String>(
    'provider_status',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _birthdayNameMeta = const VerificationMeta(
    'birthdayName',
  );
  @override
  late final GeneratedColumn<String> birthdayName = GeneratedColumn<String>(
    'birthday_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _birthdayDateMeta = const VerificationMeta(
    'birthdayDate',
  );
  @override
  late final GeneratedColumn<String> birthdayDate = GeneratedColumn<String>(
    'birthday_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _birthdayKindMeta = const VerificationMeta(
    'birthdayKind',
  );
  @override
  late final GeneratedColumn<String> birthdayKind = GeneratedColumn<String>(
    'birthday_kind',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nameDayMeta = const VerificationMeta(
    'nameDay',
  );
  @override
  late final GeneratedColumn<String> nameDay = GeneratedColumn<String>(
    'name_day',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _attachmentNameMeta = const VerificationMeta(
    'attachmentName',
  );
  @override
  late final GeneratedColumn<String> attachmentName = GeneratedColumn<String>(
    'attachment_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _attachmentDocumentIdMeta =
      const VerificationMeta('attachmentDocumentId');
  @override
  late final GeneratedColumn<int> attachmentDocumentId = GeneratedColumn<int>(
    'attachment_document_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _assigneesMeta = const VerificationMeta(
    'assignees',
  );
  @override
  late final GeneratedColumn<String> assignees = GeneratedColumn<String>(
    'assignees',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _canOverrideOccurrenceMeta =
      const VerificationMeta('canOverrideOccurrence');
  @override
  late final GeneratedColumn<bool> canOverrideOccurrence =
      GeneratedColumn<bool>(
        'can_override_occurrence',
        aliasedName,
        true,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("can_override_occurrence" IN (0, 1))',
        ),
      );
  static const VerificationMeta _syncTargetMeta = const VerificationMeta(
    'syncTarget',
  );
  @override
  late final GeneratedColumn<bool> syncTarget = GeneratedColumn<bool>(
    'sync_target',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("sync_target" IN (0, 1))',
    ),
  );
  static const VerificationMeta _userModifiedMeta = const VerificationMeta(
    'userModified',
  );
  @override
  late final GeneratedColumn<bool> userModified = GeneratedColumn<bool>(
    'user_modified',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("user_modified" IN (0, 1))',
    ),
  );
  static const VerificationMeta _hasReminderMeta = const VerificationMeta(
    'hasReminder',
  );
  @override
  late final GeneratedColumn<bool> hasReminder = GeneratedColumn<bool>(
    'has_reminder',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("has_reminder" IN (0, 1))',
    ),
  );
  static const VerificationMeta _sourceKeyMeta = const VerificationMeta(
    'sourceKey',
  );
  @override
  late final GeneratedColumn<String> sourceKey = GeneratedColumn<String>(
    'source_key',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isMarkerMeta = const VerificationMeta(
    'isMarker',
  );
  @override
  late final GeneratedColumn<bool> isMarker = GeneratedColumn<bool>(
    'is_marker',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_marker" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _birthdayPeopleMeta = const VerificationMeta(
    'birthdayPeople',
  );
  @override
  late final GeneratedColumn<String> birthdayPeople = GeneratedColumn<String>(
    'birthday_people',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    eventId,
    occurrence,
    seriesId,
    title,
    description,
    location,
    startsAt,
    endsAt,
    allDay,
    color,
    sourceColor,
    sourceName,
    localCalendarColor,
    localCalendarName,
    icon,
    countdown,
    visibility,
    recurrenceRule,
    createdBy,
    externalSource,
    providerStatus,
    birthdayName,
    birthdayDate,
    birthdayKind,
    nameDay,
    attachmentName,
    attachmentDocumentId,
    assignees,
    canOverrideOccurrence,
    syncTarget,
    userModified,
    hasReminder,
    sourceKey,
    isMarker,
    birthdayPeople,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'calendar_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<CalendarEventRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('event_id')) {
      context.handle(
        _eventIdMeta,
        eventId.isAcceptableOrUnknown(data['event_id']!, _eventIdMeta),
      );
    } else if (isInserting) {
      context.missing(_eventIdMeta);
    }
    if (data.containsKey('occurrence')) {
      context.handle(
        _occurrenceMeta,
        occurrence.isAcceptableOrUnknown(data['occurrence']!, _occurrenceMeta),
      );
    }
    if (data.containsKey('series_id')) {
      context.handle(
        _seriesIdMeta,
        seriesId.isAcceptableOrUnknown(data['series_id']!, _seriesIdMeta),
      );
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('location')) {
      context.handle(
        _locationMeta,
        location.isAcceptableOrUnknown(data['location']!, _locationMeta),
      );
    }
    if (data.containsKey('starts_at')) {
      context.handle(
        _startsAtMeta,
        startsAt.isAcceptableOrUnknown(data['starts_at']!, _startsAtMeta),
      );
    } else if (isInserting) {
      context.missing(_startsAtMeta);
    }
    if (data.containsKey('ends_at')) {
      context.handle(
        _endsAtMeta,
        endsAt.isAcceptableOrUnknown(data['ends_at']!, _endsAtMeta),
      );
    }
    if (data.containsKey('all_day')) {
      context.handle(
        _allDayMeta,
        allDay.isAcceptableOrUnknown(data['all_day']!, _allDayMeta),
      );
    }
    if (data.containsKey('color')) {
      context.handle(
        _colorMeta,
        color.isAcceptableOrUnknown(data['color']!, _colorMeta),
      );
    }
    if (data.containsKey('source_color')) {
      context.handle(
        _sourceColorMeta,
        sourceColor.isAcceptableOrUnknown(
          data['source_color']!,
          _sourceColorMeta,
        ),
      );
    }
    if (data.containsKey('source_name')) {
      context.handle(
        _sourceNameMeta,
        sourceName.isAcceptableOrUnknown(data['source_name']!, _sourceNameMeta),
      );
    }
    if (data.containsKey('local_calendar_color')) {
      context.handle(
        _localCalendarColorMeta,
        localCalendarColor.isAcceptableOrUnknown(
          data['local_calendar_color']!,
          _localCalendarColorMeta,
        ),
      );
    }
    if (data.containsKey('local_calendar_name')) {
      context.handle(
        _localCalendarNameMeta,
        localCalendarName.isAcceptableOrUnknown(
          data['local_calendar_name']!,
          _localCalendarNameMeta,
        ),
      );
    }
    if (data.containsKey('icon')) {
      context.handle(
        _iconMeta,
        icon.isAcceptableOrUnknown(data['icon']!, _iconMeta),
      );
    }
    if (data.containsKey('countdown')) {
      context.handle(
        _countdownMeta,
        countdown.isAcceptableOrUnknown(data['countdown']!, _countdownMeta),
      );
    }
    if (data.containsKey('visibility')) {
      context.handle(
        _visibilityMeta,
        visibility.isAcceptableOrUnknown(data['visibility']!, _visibilityMeta),
      );
    }
    if (data.containsKey('recurrence_rule')) {
      context.handle(
        _recurrenceRuleMeta,
        recurrenceRule.isAcceptableOrUnknown(
          data['recurrence_rule']!,
          _recurrenceRuleMeta,
        ),
      );
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    }
    if (data.containsKey('external_source')) {
      context.handle(
        _externalSourceMeta,
        externalSource.isAcceptableOrUnknown(
          data['external_source']!,
          _externalSourceMeta,
        ),
      );
    }
    if (data.containsKey('provider_status')) {
      context.handle(
        _providerStatusMeta,
        providerStatus.isAcceptableOrUnknown(
          data['provider_status']!,
          _providerStatusMeta,
        ),
      );
    }
    if (data.containsKey('birthday_name')) {
      context.handle(
        _birthdayNameMeta,
        birthdayName.isAcceptableOrUnknown(
          data['birthday_name']!,
          _birthdayNameMeta,
        ),
      );
    }
    if (data.containsKey('birthday_date')) {
      context.handle(
        _birthdayDateMeta,
        birthdayDate.isAcceptableOrUnknown(
          data['birthday_date']!,
          _birthdayDateMeta,
        ),
      );
    }
    if (data.containsKey('birthday_kind')) {
      context.handle(
        _birthdayKindMeta,
        birthdayKind.isAcceptableOrUnknown(
          data['birthday_kind']!,
          _birthdayKindMeta,
        ),
      );
    }
    if (data.containsKey('name_day')) {
      context.handle(
        _nameDayMeta,
        nameDay.isAcceptableOrUnknown(data['name_day']!, _nameDayMeta),
      );
    }
    if (data.containsKey('attachment_name')) {
      context.handle(
        _attachmentNameMeta,
        attachmentName.isAcceptableOrUnknown(
          data['attachment_name']!,
          _attachmentNameMeta,
        ),
      );
    }
    if (data.containsKey('attachment_document_id')) {
      context.handle(
        _attachmentDocumentIdMeta,
        attachmentDocumentId.isAcceptableOrUnknown(
          data['attachment_document_id']!,
          _attachmentDocumentIdMeta,
        ),
      );
    }
    if (data.containsKey('assignees')) {
      context.handle(
        _assigneesMeta,
        assignees.isAcceptableOrUnknown(data['assignees']!, _assigneesMeta),
      );
    }
    if (data.containsKey('can_override_occurrence')) {
      context.handle(
        _canOverrideOccurrenceMeta,
        canOverrideOccurrence.isAcceptableOrUnknown(
          data['can_override_occurrence']!,
          _canOverrideOccurrenceMeta,
        ),
      );
    }
    if (data.containsKey('sync_target')) {
      context.handle(
        _syncTargetMeta,
        syncTarget.isAcceptableOrUnknown(data['sync_target']!, _syncTargetMeta),
      );
    }
    if (data.containsKey('user_modified')) {
      context.handle(
        _userModifiedMeta,
        userModified.isAcceptableOrUnknown(
          data['user_modified']!,
          _userModifiedMeta,
        ),
      );
    }
    if (data.containsKey('has_reminder')) {
      context.handle(
        _hasReminderMeta,
        hasReminder.isAcceptableOrUnknown(
          data['has_reminder']!,
          _hasReminderMeta,
        ),
      );
    }
    if (data.containsKey('source_key')) {
      context.handle(
        _sourceKeyMeta,
        sourceKey.isAcceptableOrUnknown(data['source_key']!, _sourceKeyMeta),
      );
    }
    if (data.containsKey('is_marker')) {
      context.handle(
        _isMarkerMeta,
        isMarker.isAcceptableOrUnknown(data['is_marker']!, _isMarkerMeta),
      );
    }
    if (data.containsKey('birthday_people')) {
      context.handle(
        _birthdayPeopleMeta,
        birthdayPeople.isAcceptableOrUnknown(
          data['birthday_people']!,
          _birthdayPeopleMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {eventId, occurrence};
  @override
  CalendarEventRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CalendarEventRow(
      eventId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}event_id'],
      )!,
      occurrence: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}occurrence'],
      )!,
      seriesId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}series_id'],
      ),
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      location: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}location'],
      ),
      startsAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}starts_at'],
      )!,
      endsAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ends_at'],
      ),
      allDay: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}all_day'],
      )!,
      color: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color'],
      ),
      sourceColor: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_color'],
      ),
      sourceName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_name'],
      ),
      localCalendarColor: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_calendar_color'],
      ),
      localCalendarName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_calendar_name'],
      ),
      icon: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon'],
      ),
      countdown: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}countdown'],
      )!,
      visibility: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}visibility'],
      )!,
      recurrenceRule: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recurrence_rule'],
      ),
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_by'],
      ),
      externalSource: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}external_source'],
      )!,
      providerStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_status'],
      ),
      birthdayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}birthday_name'],
      ),
      birthdayDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}birthday_date'],
      ),
      birthdayKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}birthday_kind'],
      ),
      nameDay: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name_day'],
      ),
      attachmentName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}attachment_name'],
      ),
      attachmentDocumentId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attachment_document_id'],
      ),
      assignees: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}assignees'],
      )!,
      canOverrideOccurrence: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}can_override_occurrence'],
      ),
      syncTarget: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}sync_target'],
      ),
      userModified: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}user_modified'],
      ),
      hasReminder: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}has_reminder'],
      ),
      sourceKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_key'],
      ),
      isMarker: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_marker'],
      )!,
      birthdayPeople: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}birthday_people'],
      ),
    );
  }

  @override
  $CalendarEventsTable createAlias(String alias) {
    return $CalendarEventsTable(attachedDatabase, alias);
  }
}

class CalendarEventRow extends DataClass
    implements Insertable<CalendarEventRow> {
  /// The `id` of the row on the server. Every occurrence of a series has
  /// the id of the series, an occurrence somebody moved one of its own.
  final int eventId;

  /// `recurrence_id` of an occurrence; empty for an event that does not
  /// repeat. Together with [eventId] it names a row for good.
  final String occurrence;
  final int? seriesId;
  final String title;
  final String? description;
  final String? location;

  /// Start and end as the server writes them: a day (`YYYY-MM-DD`),
  /// wall-clock time of the household without a zone, or an instant with
  /// `Z` or an offset. What day and time that is on this device is worked
  /// out when it is shown, because it changes with the device's zone.
  final String startsAt;
  final String? endsAt;
  final bool allDay;

  /// The event's own colour, the colour and name of the synced calendar or
  /// subscription it came from, and those of its local calendar.
  final String? color;
  final String? sourceColor;
  final String? sourceName;
  final String? localCalendarColor;
  final String? localCalendarName;
  final String? icon;

  /// Whether the overview counts down to it (`countdown`).
  final bool countdown;
  final String visibility;
  final String? recurrenceRule;
  final int? createdBy;
  final String externalSource;

  /// `CANCELLED` for an event its source called off.
  final String? providerStatus;

  /// Only on an event made from the household's birthdays.
  final String? birthdayName;
  final String? birthdayDate;
  final String? birthdayKind;
  final String? nameDay;
  final String? attachmentName;

  /// The document the attachment is filed as, where the server names one:
  /// it does only where the account may see it.
  final int? attachmentDocumentId;

  /// JSON array of the assigned people, each with `id`, `name` and `color`.
  /// They are kept here because the member list comes with the tasks, which
  /// not every account may read.
  final String assignees;

  /// Whether the server lets this account change a single occurrence of
  /// the series (`can_override_occurrence`). `null` where the server does
  /// not say: for an event that does not repeat, and for a row read before
  /// the app asked.
  final bool? canOverrideOccurrence;

  /// Whether the event is written into a connected calendar (Google,
  /// CalDAV, Outlook). Such an event is changed in the web app. `null` for a
  /// row read before the app asked.
  final bool? syncTarget;

  /// Whether an event of a connected calendar or a subscription was changed
  /// in Yuvomi (`user_modified`); one of a subscription can then be set
  /// back to what its feed says. `null` for a row read before the app
  /// asked.
  final bool? userModified;

  /// Whether a reminder of the signed-in person will go off for this
  /// appointment (`has_reminder`, since v2.99.0); of a series only the
  /// occurrence the reminder belongs to has it. `null` where the server
  /// does not say.
  final bool? hasReminder;

  /// Where the event comes from, as the web app's `eventSourceKey`:
  /// `local:<id>` for one of the household's own calendars, `cal:<id>` for
  /// a connected calendar, `sub:<id>` for a subscription. `null` for an
  /// event without a source and for a row read before the app asked.
  final String? sourceKey;

  /// Whether the calendar draws it as a thin band instead of an entry
  /// (`is_marker`, since v2.104.0).
  final bool isMarker;

  /// JSON array of the people a birthday names, only on a changed
  /// occurrence of a birthday that came in from a connected calendar
  /// (`birthday_person_ids`): for the filter by people, they are not
  /// assigned to it. `null` for everything else.
  final String? birthdayPeople;
  const CalendarEventRow({
    required this.eventId,
    required this.occurrence,
    this.seriesId,
    required this.title,
    this.description,
    this.location,
    required this.startsAt,
    this.endsAt,
    required this.allDay,
    this.color,
    this.sourceColor,
    this.sourceName,
    this.localCalendarColor,
    this.localCalendarName,
    this.icon,
    required this.countdown,
    required this.visibility,
    this.recurrenceRule,
    this.createdBy,
    required this.externalSource,
    this.providerStatus,
    this.birthdayName,
    this.birthdayDate,
    this.birthdayKind,
    this.nameDay,
    this.attachmentName,
    this.attachmentDocumentId,
    required this.assignees,
    this.canOverrideOccurrence,
    this.syncTarget,
    this.userModified,
    this.hasReminder,
    this.sourceKey,
    required this.isMarker,
    this.birthdayPeople,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['event_id'] = Variable<int>(eventId);
    map['occurrence'] = Variable<String>(occurrence);
    if (!nullToAbsent || seriesId != null) {
      map['series_id'] = Variable<int>(seriesId);
    }
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    if (!nullToAbsent || location != null) {
      map['location'] = Variable<String>(location);
    }
    map['starts_at'] = Variable<String>(startsAt);
    if (!nullToAbsent || endsAt != null) {
      map['ends_at'] = Variable<String>(endsAt);
    }
    map['all_day'] = Variable<bool>(allDay);
    if (!nullToAbsent || color != null) {
      map['color'] = Variable<String>(color);
    }
    if (!nullToAbsent || sourceColor != null) {
      map['source_color'] = Variable<String>(sourceColor);
    }
    if (!nullToAbsent || sourceName != null) {
      map['source_name'] = Variable<String>(sourceName);
    }
    if (!nullToAbsent || localCalendarColor != null) {
      map['local_calendar_color'] = Variable<String>(localCalendarColor);
    }
    if (!nullToAbsent || localCalendarName != null) {
      map['local_calendar_name'] = Variable<String>(localCalendarName);
    }
    if (!nullToAbsent || icon != null) {
      map['icon'] = Variable<String>(icon);
    }
    map['countdown'] = Variable<bool>(countdown);
    map['visibility'] = Variable<String>(visibility);
    if (!nullToAbsent || recurrenceRule != null) {
      map['recurrence_rule'] = Variable<String>(recurrenceRule);
    }
    if (!nullToAbsent || createdBy != null) {
      map['created_by'] = Variable<int>(createdBy);
    }
    map['external_source'] = Variable<String>(externalSource);
    if (!nullToAbsent || providerStatus != null) {
      map['provider_status'] = Variable<String>(providerStatus);
    }
    if (!nullToAbsent || birthdayName != null) {
      map['birthday_name'] = Variable<String>(birthdayName);
    }
    if (!nullToAbsent || birthdayDate != null) {
      map['birthday_date'] = Variable<String>(birthdayDate);
    }
    if (!nullToAbsent || birthdayKind != null) {
      map['birthday_kind'] = Variable<String>(birthdayKind);
    }
    if (!nullToAbsent || nameDay != null) {
      map['name_day'] = Variable<String>(nameDay);
    }
    if (!nullToAbsent || attachmentName != null) {
      map['attachment_name'] = Variable<String>(attachmentName);
    }
    if (!nullToAbsent || attachmentDocumentId != null) {
      map['attachment_document_id'] = Variable<int>(attachmentDocumentId);
    }
    map['assignees'] = Variable<String>(assignees);
    if (!nullToAbsent || canOverrideOccurrence != null) {
      map['can_override_occurrence'] = Variable<bool>(canOverrideOccurrence);
    }
    if (!nullToAbsent || syncTarget != null) {
      map['sync_target'] = Variable<bool>(syncTarget);
    }
    if (!nullToAbsent || userModified != null) {
      map['user_modified'] = Variable<bool>(userModified);
    }
    if (!nullToAbsent || hasReminder != null) {
      map['has_reminder'] = Variable<bool>(hasReminder);
    }
    if (!nullToAbsent || sourceKey != null) {
      map['source_key'] = Variable<String>(sourceKey);
    }
    map['is_marker'] = Variable<bool>(isMarker);
    if (!nullToAbsent || birthdayPeople != null) {
      map['birthday_people'] = Variable<String>(birthdayPeople);
    }
    return map;
  }

  CalendarEventsCompanion toCompanion(bool nullToAbsent) {
    return CalendarEventsCompanion(
      eventId: Value(eventId),
      occurrence: Value(occurrence),
      seriesId: seriesId == null && nullToAbsent
          ? const Value.absent()
          : Value(seriesId),
      title: Value(title),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      location: location == null && nullToAbsent
          ? const Value.absent()
          : Value(location),
      startsAt: Value(startsAt),
      endsAt: endsAt == null && nullToAbsent
          ? const Value.absent()
          : Value(endsAt),
      allDay: Value(allDay),
      color: color == null && nullToAbsent
          ? const Value.absent()
          : Value(color),
      sourceColor: sourceColor == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceColor),
      sourceName: sourceName == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceName),
      localCalendarColor: localCalendarColor == null && nullToAbsent
          ? const Value.absent()
          : Value(localCalendarColor),
      localCalendarName: localCalendarName == null && nullToAbsent
          ? const Value.absent()
          : Value(localCalendarName),
      icon: icon == null && nullToAbsent ? const Value.absent() : Value(icon),
      countdown: Value(countdown),
      visibility: Value(visibility),
      recurrenceRule: recurrenceRule == null && nullToAbsent
          ? const Value.absent()
          : Value(recurrenceRule),
      createdBy: createdBy == null && nullToAbsent
          ? const Value.absent()
          : Value(createdBy),
      externalSource: Value(externalSource),
      providerStatus: providerStatus == null && nullToAbsent
          ? const Value.absent()
          : Value(providerStatus),
      birthdayName: birthdayName == null && nullToAbsent
          ? const Value.absent()
          : Value(birthdayName),
      birthdayDate: birthdayDate == null && nullToAbsent
          ? const Value.absent()
          : Value(birthdayDate),
      birthdayKind: birthdayKind == null && nullToAbsent
          ? const Value.absent()
          : Value(birthdayKind),
      nameDay: nameDay == null && nullToAbsent
          ? const Value.absent()
          : Value(nameDay),
      attachmentName: attachmentName == null && nullToAbsent
          ? const Value.absent()
          : Value(attachmentName),
      attachmentDocumentId: attachmentDocumentId == null && nullToAbsent
          ? const Value.absent()
          : Value(attachmentDocumentId),
      assignees: Value(assignees),
      canOverrideOccurrence: canOverrideOccurrence == null && nullToAbsent
          ? const Value.absent()
          : Value(canOverrideOccurrence),
      syncTarget: syncTarget == null && nullToAbsent
          ? const Value.absent()
          : Value(syncTarget),
      userModified: userModified == null && nullToAbsent
          ? const Value.absent()
          : Value(userModified),
      hasReminder: hasReminder == null && nullToAbsent
          ? const Value.absent()
          : Value(hasReminder),
      sourceKey: sourceKey == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceKey),
      isMarker: Value(isMarker),
      birthdayPeople: birthdayPeople == null && nullToAbsent
          ? const Value.absent()
          : Value(birthdayPeople),
    );
  }

  factory CalendarEventRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CalendarEventRow(
      eventId: serializer.fromJson<int>(json['eventId']),
      occurrence: serializer.fromJson<String>(json['occurrence']),
      seriesId: serializer.fromJson<int?>(json['seriesId']),
      title: serializer.fromJson<String>(json['title']),
      description: serializer.fromJson<String?>(json['description']),
      location: serializer.fromJson<String?>(json['location']),
      startsAt: serializer.fromJson<String>(json['startsAt']),
      endsAt: serializer.fromJson<String?>(json['endsAt']),
      allDay: serializer.fromJson<bool>(json['allDay']),
      color: serializer.fromJson<String?>(json['color']),
      sourceColor: serializer.fromJson<String?>(json['sourceColor']),
      sourceName: serializer.fromJson<String?>(json['sourceName']),
      localCalendarColor: serializer.fromJson<String?>(
        json['localCalendarColor'],
      ),
      localCalendarName: serializer.fromJson<String?>(
        json['localCalendarName'],
      ),
      icon: serializer.fromJson<String?>(json['icon']),
      countdown: serializer.fromJson<bool>(json['countdown']),
      visibility: serializer.fromJson<String>(json['visibility']),
      recurrenceRule: serializer.fromJson<String?>(json['recurrenceRule']),
      createdBy: serializer.fromJson<int?>(json['createdBy']),
      externalSource: serializer.fromJson<String>(json['externalSource']),
      providerStatus: serializer.fromJson<String?>(json['providerStatus']),
      birthdayName: serializer.fromJson<String?>(json['birthdayName']),
      birthdayDate: serializer.fromJson<String?>(json['birthdayDate']),
      birthdayKind: serializer.fromJson<String?>(json['birthdayKind']),
      nameDay: serializer.fromJson<String?>(json['nameDay']),
      attachmentName: serializer.fromJson<String?>(json['attachmentName']),
      attachmentDocumentId: serializer.fromJson<int?>(
        json['attachmentDocumentId'],
      ),
      assignees: serializer.fromJson<String>(json['assignees']),
      canOverrideOccurrence: serializer.fromJson<bool?>(
        json['canOverrideOccurrence'],
      ),
      syncTarget: serializer.fromJson<bool?>(json['syncTarget']),
      userModified: serializer.fromJson<bool?>(json['userModified']),
      hasReminder: serializer.fromJson<bool?>(json['hasReminder']),
      sourceKey: serializer.fromJson<String?>(json['sourceKey']),
      isMarker: serializer.fromJson<bool>(json['isMarker']),
      birthdayPeople: serializer.fromJson<String?>(json['birthdayPeople']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'eventId': serializer.toJson<int>(eventId),
      'occurrence': serializer.toJson<String>(occurrence),
      'seriesId': serializer.toJson<int?>(seriesId),
      'title': serializer.toJson<String>(title),
      'description': serializer.toJson<String?>(description),
      'location': serializer.toJson<String?>(location),
      'startsAt': serializer.toJson<String>(startsAt),
      'endsAt': serializer.toJson<String?>(endsAt),
      'allDay': serializer.toJson<bool>(allDay),
      'color': serializer.toJson<String?>(color),
      'sourceColor': serializer.toJson<String?>(sourceColor),
      'sourceName': serializer.toJson<String?>(sourceName),
      'localCalendarColor': serializer.toJson<String?>(localCalendarColor),
      'localCalendarName': serializer.toJson<String?>(localCalendarName),
      'icon': serializer.toJson<String?>(icon),
      'countdown': serializer.toJson<bool>(countdown),
      'visibility': serializer.toJson<String>(visibility),
      'recurrenceRule': serializer.toJson<String?>(recurrenceRule),
      'createdBy': serializer.toJson<int?>(createdBy),
      'externalSource': serializer.toJson<String>(externalSource),
      'providerStatus': serializer.toJson<String?>(providerStatus),
      'birthdayName': serializer.toJson<String?>(birthdayName),
      'birthdayDate': serializer.toJson<String?>(birthdayDate),
      'birthdayKind': serializer.toJson<String?>(birthdayKind),
      'nameDay': serializer.toJson<String?>(nameDay),
      'attachmentName': serializer.toJson<String?>(attachmentName),
      'attachmentDocumentId': serializer.toJson<int?>(attachmentDocumentId),
      'assignees': serializer.toJson<String>(assignees),
      'canOverrideOccurrence': serializer.toJson<bool?>(canOverrideOccurrence),
      'syncTarget': serializer.toJson<bool?>(syncTarget),
      'userModified': serializer.toJson<bool?>(userModified),
      'hasReminder': serializer.toJson<bool?>(hasReminder),
      'sourceKey': serializer.toJson<String?>(sourceKey),
      'isMarker': serializer.toJson<bool>(isMarker),
      'birthdayPeople': serializer.toJson<String?>(birthdayPeople),
    };
  }

  CalendarEventRow copyWith({
    int? eventId,
    String? occurrence,
    Value<int?> seriesId = const Value.absent(),
    String? title,
    Value<String?> description = const Value.absent(),
    Value<String?> location = const Value.absent(),
    String? startsAt,
    Value<String?> endsAt = const Value.absent(),
    bool? allDay,
    Value<String?> color = const Value.absent(),
    Value<String?> sourceColor = const Value.absent(),
    Value<String?> sourceName = const Value.absent(),
    Value<String?> localCalendarColor = const Value.absent(),
    Value<String?> localCalendarName = const Value.absent(),
    Value<String?> icon = const Value.absent(),
    bool? countdown,
    String? visibility,
    Value<String?> recurrenceRule = const Value.absent(),
    Value<int?> createdBy = const Value.absent(),
    String? externalSource,
    Value<String?> providerStatus = const Value.absent(),
    Value<String?> birthdayName = const Value.absent(),
    Value<String?> birthdayDate = const Value.absent(),
    Value<String?> birthdayKind = const Value.absent(),
    Value<String?> nameDay = const Value.absent(),
    Value<String?> attachmentName = const Value.absent(),
    Value<int?> attachmentDocumentId = const Value.absent(),
    String? assignees,
    Value<bool?> canOverrideOccurrence = const Value.absent(),
    Value<bool?> syncTarget = const Value.absent(),
    Value<bool?> userModified = const Value.absent(),
    Value<bool?> hasReminder = const Value.absent(),
    Value<String?> sourceKey = const Value.absent(),
    bool? isMarker,
    Value<String?> birthdayPeople = const Value.absent(),
  }) => CalendarEventRow(
    eventId: eventId ?? this.eventId,
    occurrence: occurrence ?? this.occurrence,
    seriesId: seriesId.present ? seriesId.value : this.seriesId,
    title: title ?? this.title,
    description: description.present ? description.value : this.description,
    location: location.present ? location.value : this.location,
    startsAt: startsAt ?? this.startsAt,
    endsAt: endsAt.present ? endsAt.value : this.endsAt,
    allDay: allDay ?? this.allDay,
    color: color.present ? color.value : this.color,
    sourceColor: sourceColor.present ? sourceColor.value : this.sourceColor,
    sourceName: sourceName.present ? sourceName.value : this.sourceName,
    localCalendarColor: localCalendarColor.present
        ? localCalendarColor.value
        : this.localCalendarColor,
    localCalendarName: localCalendarName.present
        ? localCalendarName.value
        : this.localCalendarName,
    icon: icon.present ? icon.value : this.icon,
    countdown: countdown ?? this.countdown,
    visibility: visibility ?? this.visibility,
    recurrenceRule: recurrenceRule.present
        ? recurrenceRule.value
        : this.recurrenceRule,
    createdBy: createdBy.present ? createdBy.value : this.createdBy,
    externalSource: externalSource ?? this.externalSource,
    providerStatus: providerStatus.present
        ? providerStatus.value
        : this.providerStatus,
    birthdayName: birthdayName.present ? birthdayName.value : this.birthdayName,
    birthdayDate: birthdayDate.present ? birthdayDate.value : this.birthdayDate,
    birthdayKind: birthdayKind.present ? birthdayKind.value : this.birthdayKind,
    nameDay: nameDay.present ? nameDay.value : this.nameDay,
    attachmentName: attachmentName.present
        ? attachmentName.value
        : this.attachmentName,
    attachmentDocumentId: attachmentDocumentId.present
        ? attachmentDocumentId.value
        : this.attachmentDocumentId,
    assignees: assignees ?? this.assignees,
    canOverrideOccurrence: canOverrideOccurrence.present
        ? canOverrideOccurrence.value
        : this.canOverrideOccurrence,
    syncTarget: syncTarget.present ? syncTarget.value : this.syncTarget,
    userModified: userModified.present ? userModified.value : this.userModified,
    hasReminder: hasReminder.present ? hasReminder.value : this.hasReminder,
    sourceKey: sourceKey.present ? sourceKey.value : this.sourceKey,
    isMarker: isMarker ?? this.isMarker,
    birthdayPeople: birthdayPeople.present
        ? birthdayPeople.value
        : this.birthdayPeople,
  );
  CalendarEventRow copyWithCompanion(CalendarEventsCompanion data) {
    return CalendarEventRow(
      eventId: data.eventId.present ? data.eventId.value : this.eventId,
      occurrence: data.occurrence.present
          ? data.occurrence.value
          : this.occurrence,
      seriesId: data.seriesId.present ? data.seriesId.value : this.seriesId,
      title: data.title.present ? data.title.value : this.title,
      description: data.description.present
          ? data.description.value
          : this.description,
      location: data.location.present ? data.location.value : this.location,
      startsAt: data.startsAt.present ? data.startsAt.value : this.startsAt,
      endsAt: data.endsAt.present ? data.endsAt.value : this.endsAt,
      allDay: data.allDay.present ? data.allDay.value : this.allDay,
      color: data.color.present ? data.color.value : this.color,
      sourceColor: data.sourceColor.present
          ? data.sourceColor.value
          : this.sourceColor,
      sourceName: data.sourceName.present
          ? data.sourceName.value
          : this.sourceName,
      localCalendarColor: data.localCalendarColor.present
          ? data.localCalendarColor.value
          : this.localCalendarColor,
      localCalendarName: data.localCalendarName.present
          ? data.localCalendarName.value
          : this.localCalendarName,
      icon: data.icon.present ? data.icon.value : this.icon,
      countdown: data.countdown.present ? data.countdown.value : this.countdown,
      visibility: data.visibility.present
          ? data.visibility.value
          : this.visibility,
      recurrenceRule: data.recurrenceRule.present
          ? data.recurrenceRule.value
          : this.recurrenceRule,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      externalSource: data.externalSource.present
          ? data.externalSource.value
          : this.externalSource,
      providerStatus: data.providerStatus.present
          ? data.providerStatus.value
          : this.providerStatus,
      birthdayName: data.birthdayName.present
          ? data.birthdayName.value
          : this.birthdayName,
      birthdayDate: data.birthdayDate.present
          ? data.birthdayDate.value
          : this.birthdayDate,
      birthdayKind: data.birthdayKind.present
          ? data.birthdayKind.value
          : this.birthdayKind,
      nameDay: data.nameDay.present ? data.nameDay.value : this.nameDay,
      attachmentName: data.attachmentName.present
          ? data.attachmentName.value
          : this.attachmentName,
      attachmentDocumentId: data.attachmentDocumentId.present
          ? data.attachmentDocumentId.value
          : this.attachmentDocumentId,
      assignees: data.assignees.present ? data.assignees.value : this.assignees,
      canOverrideOccurrence: data.canOverrideOccurrence.present
          ? data.canOverrideOccurrence.value
          : this.canOverrideOccurrence,
      syncTarget: data.syncTarget.present
          ? data.syncTarget.value
          : this.syncTarget,
      userModified: data.userModified.present
          ? data.userModified.value
          : this.userModified,
      hasReminder: data.hasReminder.present
          ? data.hasReminder.value
          : this.hasReminder,
      sourceKey: data.sourceKey.present ? data.sourceKey.value : this.sourceKey,
      isMarker: data.isMarker.present ? data.isMarker.value : this.isMarker,
      birthdayPeople: data.birthdayPeople.present
          ? data.birthdayPeople.value
          : this.birthdayPeople,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CalendarEventRow(')
          ..write('eventId: $eventId, ')
          ..write('occurrence: $occurrence, ')
          ..write('seriesId: $seriesId, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('location: $location, ')
          ..write('startsAt: $startsAt, ')
          ..write('endsAt: $endsAt, ')
          ..write('allDay: $allDay, ')
          ..write('color: $color, ')
          ..write('sourceColor: $sourceColor, ')
          ..write('sourceName: $sourceName, ')
          ..write('localCalendarColor: $localCalendarColor, ')
          ..write('localCalendarName: $localCalendarName, ')
          ..write('icon: $icon, ')
          ..write('countdown: $countdown, ')
          ..write('visibility: $visibility, ')
          ..write('recurrenceRule: $recurrenceRule, ')
          ..write('createdBy: $createdBy, ')
          ..write('externalSource: $externalSource, ')
          ..write('providerStatus: $providerStatus, ')
          ..write('birthdayName: $birthdayName, ')
          ..write('birthdayDate: $birthdayDate, ')
          ..write('birthdayKind: $birthdayKind, ')
          ..write('nameDay: $nameDay, ')
          ..write('attachmentName: $attachmentName, ')
          ..write('attachmentDocumentId: $attachmentDocumentId, ')
          ..write('assignees: $assignees, ')
          ..write('canOverrideOccurrence: $canOverrideOccurrence, ')
          ..write('syncTarget: $syncTarget, ')
          ..write('userModified: $userModified, ')
          ..write('hasReminder: $hasReminder, ')
          ..write('sourceKey: $sourceKey, ')
          ..write('isMarker: $isMarker, ')
          ..write('birthdayPeople: $birthdayPeople')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    eventId,
    occurrence,
    seriesId,
    title,
    description,
    location,
    startsAt,
    endsAt,
    allDay,
    color,
    sourceColor,
    sourceName,
    localCalendarColor,
    localCalendarName,
    icon,
    countdown,
    visibility,
    recurrenceRule,
    createdBy,
    externalSource,
    providerStatus,
    birthdayName,
    birthdayDate,
    birthdayKind,
    nameDay,
    attachmentName,
    attachmentDocumentId,
    assignees,
    canOverrideOccurrence,
    syncTarget,
    userModified,
    hasReminder,
    sourceKey,
    isMarker,
    birthdayPeople,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CalendarEventRow &&
          other.eventId == this.eventId &&
          other.occurrence == this.occurrence &&
          other.seriesId == this.seriesId &&
          other.title == this.title &&
          other.description == this.description &&
          other.location == this.location &&
          other.startsAt == this.startsAt &&
          other.endsAt == this.endsAt &&
          other.allDay == this.allDay &&
          other.color == this.color &&
          other.sourceColor == this.sourceColor &&
          other.sourceName == this.sourceName &&
          other.localCalendarColor == this.localCalendarColor &&
          other.localCalendarName == this.localCalendarName &&
          other.icon == this.icon &&
          other.countdown == this.countdown &&
          other.visibility == this.visibility &&
          other.recurrenceRule == this.recurrenceRule &&
          other.createdBy == this.createdBy &&
          other.externalSource == this.externalSource &&
          other.providerStatus == this.providerStatus &&
          other.birthdayName == this.birthdayName &&
          other.birthdayDate == this.birthdayDate &&
          other.birthdayKind == this.birthdayKind &&
          other.nameDay == this.nameDay &&
          other.attachmentName == this.attachmentName &&
          other.attachmentDocumentId == this.attachmentDocumentId &&
          other.assignees == this.assignees &&
          other.canOverrideOccurrence == this.canOverrideOccurrence &&
          other.syncTarget == this.syncTarget &&
          other.userModified == this.userModified &&
          other.hasReminder == this.hasReminder &&
          other.sourceKey == this.sourceKey &&
          other.isMarker == this.isMarker &&
          other.birthdayPeople == this.birthdayPeople);
}

class CalendarEventsCompanion extends UpdateCompanion<CalendarEventRow> {
  final Value<int> eventId;
  final Value<String> occurrence;
  final Value<int?> seriesId;
  final Value<String> title;
  final Value<String?> description;
  final Value<String?> location;
  final Value<String> startsAt;
  final Value<String?> endsAt;
  final Value<bool> allDay;
  final Value<String?> color;
  final Value<String?> sourceColor;
  final Value<String?> sourceName;
  final Value<String?> localCalendarColor;
  final Value<String?> localCalendarName;
  final Value<String?> icon;
  final Value<bool> countdown;
  final Value<String> visibility;
  final Value<String?> recurrenceRule;
  final Value<int?> createdBy;
  final Value<String> externalSource;
  final Value<String?> providerStatus;
  final Value<String?> birthdayName;
  final Value<String?> birthdayDate;
  final Value<String?> birthdayKind;
  final Value<String?> nameDay;
  final Value<String?> attachmentName;
  final Value<int?> attachmentDocumentId;
  final Value<String> assignees;
  final Value<bool?> canOverrideOccurrence;
  final Value<bool?> syncTarget;
  final Value<bool?> userModified;
  final Value<bool?> hasReminder;
  final Value<String?> sourceKey;
  final Value<bool> isMarker;
  final Value<String?> birthdayPeople;
  final Value<int> rowid;
  const CalendarEventsCompanion({
    this.eventId = const Value.absent(),
    this.occurrence = const Value.absent(),
    this.seriesId = const Value.absent(),
    this.title = const Value.absent(),
    this.description = const Value.absent(),
    this.location = const Value.absent(),
    this.startsAt = const Value.absent(),
    this.endsAt = const Value.absent(),
    this.allDay = const Value.absent(),
    this.color = const Value.absent(),
    this.sourceColor = const Value.absent(),
    this.sourceName = const Value.absent(),
    this.localCalendarColor = const Value.absent(),
    this.localCalendarName = const Value.absent(),
    this.icon = const Value.absent(),
    this.countdown = const Value.absent(),
    this.visibility = const Value.absent(),
    this.recurrenceRule = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.externalSource = const Value.absent(),
    this.providerStatus = const Value.absent(),
    this.birthdayName = const Value.absent(),
    this.birthdayDate = const Value.absent(),
    this.birthdayKind = const Value.absent(),
    this.nameDay = const Value.absent(),
    this.attachmentName = const Value.absent(),
    this.attachmentDocumentId = const Value.absent(),
    this.assignees = const Value.absent(),
    this.canOverrideOccurrence = const Value.absent(),
    this.syncTarget = const Value.absent(),
    this.userModified = const Value.absent(),
    this.hasReminder = const Value.absent(),
    this.sourceKey = const Value.absent(),
    this.isMarker = const Value.absent(),
    this.birthdayPeople = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CalendarEventsCompanion.insert({
    required int eventId,
    this.occurrence = const Value.absent(),
    this.seriesId = const Value.absent(),
    required String title,
    this.description = const Value.absent(),
    this.location = const Value.absent(),
    required String startsAt,
    this.endsAt = const Value.absent(),
    this.allDay = const Value.absent(),
    this.color = const Value.absent(),
    this.sourceColor = const Value.absent(),
    this.sourceName = const Value.absent(),
    this.localCalendarColor = const Value.absent(),
    this.localCalendarName = const Value.absent(),
    this.icon = const Value.absent(),
    this.countdown = const Value.absent(),
    this.visibility = const Value.absent(),
    this.recurrenceRule = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.externalSource = const Value.absent(),
    this.providerStatus = const Value.absent(),
    this.birthdayName = const Value.absent(),
    this.birthdayDate = const Value.absent(),
    this.birthdayKind = const Value.absent(),
    this.nameDay = const Value.absent(),
    this.attachmentName = const Value.absent(),
    this.attachmentDocumentId = const Value.absent(),
    this.assignees = const Value.absent(),
    this.canOverrideOccurrence = const Value.absent(),
    this.syncTarget = const Value.absent(),
    this.userModified = const Value.absent(),
    this.hasReminder = const Value.absent(),
    this.sourceKey = const Value.absent(),
    this.isMarker = const Value.absent(),
    this.birthdayPeople = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : eventId = Value(eventId),
       title = Value(title),
       startsAt = Value(startsAt);
  static Insertable<CalendarEventRow> custom({
    Expression<int>? eventId,
    Expression<String>? occurrence,
    Expression<int>? seriesId,
    Expression<String>? title,
    Expression<String>? description,
    Expression<String>? location,
    Expression<String>? startsAt,
    Expression<String>? endsAt,
    Expression<bool>? allDay,
    Expression<String>? color,
    Expression<String>? sourceColor,
    Expression<String>? sourceName,
    Expression<String>? localCalendarColor,
    Expression<String>? localCalendarName,
    Expression<String>? icon,
    Expression<bool>? countdown,
    Expression<String>? visibility,
    Expression<String>? recurrenceRule,
    Expression<int>? createdBy,
    Expression<String>? externalSource,
    Expression<String>? providerStatus,
    Expression<String>? birthdayName,
    Expression<String>? birthdayDate,
    Expression<String>? birthdayKind,
    Expression<String>? nameDay,
    Expression<String>? attachmentName,
    Expression<int>? attachmentDocumentId,
    Expression<String>? assignees,
    Expression<bool>? canOverrideOccurrence,
    Expression<bool>? syncTarget,
    Expression<bool>? userModified,
    Expression<bool>? hasReminder,
    Expression<String>? sourceKey,
    Expression<bool>? isMarker,
    Expression<String>? birthdayPeople,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (eventId != null) 'event_id': eventId,
      if (occurrence != null) 'occurrence': occurrence,
      if (seriesId != null) 'series_id': seriesId,
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (location != null) 'location': location,
      if (startsAt != null) 'starts_at': startsAt,
      if (endsAt != null) 'ends_at': endsAt,
      if (allDay != null) 'all_day': allDay,
      if (color != null) 'color': color,
      if (sourceColor != null) 'source_color': sourceColor,
      if (sourceName != null) 'source_name': sourceName,
      if (localCalendarColor != null)
        'local_calendar_color': localCalendarColor,
      if (localCalendarName != null) 'local_calendar_name': localCalendarName,
      if (icon != null) 'icon': icon,
      if (countdown != null) 'countdown': countdown,
      if (visibility != null) 'visibility': visibility,
      if (recurrenceRule != null) 'recurrence_rule': recurrenceRule,
      if (createdBy != null) 'created_by': createdBy,
      if (externalSource != null) 'external_source': externalSource,
      if (providerStatus != null) 'provider_status': providerStatus,
      if (birthdayName != null) 'birthday_name': birthdayName,
      if (birthdayDate != null) 'birthday_date': birthdayDate,
      if (birthdayKind != null) 'birthday_kind': birthdayKind,
      if (nameDay != null) 'name_day': nameDay,
      if (attachmentName != null) 'attachment_name': attachmentName,
      if (attachmentDocumentId != null)
        'attachment_document_id': attachmentDocumentId,
      if (assignees != null) 'assignees': assignees,
      if (canOverrideOccurrence != null)
        'can_override_occurrence': canOverrideOccurrence,
      if (syncTarget != null) 'sync_target': syncTarget,
      if (userModified != null) 'user_modified': userModified,
      if (hasReminder != null) 'has_reminder': hasReminder,
      if (sourceKey != null) 'source_key': sourceKey,
      if (isMarker != null) 'is_marker': isMarker,
      if (birthdayPeople != null) 'birthday_people': birthdayPeople,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CalendarEventsCompanion copyWith({
    Value<int>? eventId,
    Value<String>? occurrence,
    Value<int?>? seriesId,
    Value<String>? title,
    Value<String?>? description,
    Value<String?>? location,
    Value<String>? startsAt,
    Value<String?>? endsAt,
    Value<bool>? allDay,
    Value<String?>? color,
    Value<String?>? sourceColor,
    Value<String?>? sourceName,
    Value<String?>? localCalendarColor,
    Value<String?>? localCalendarName,
    Value<String?>? icon,
    Value<bool>? countdown,
    Value<String>? visibility,
    Value<String?>? recurrenceRule,
    Value<int?>? createdBy,
    Value<String>? externalSource,
    Value<String?>? providerStatus,
    Value<String?>? birthdayName,
    Value<String?>? birthdayDate,
    Value<String?>? birthdayKind,
    Value<String?>? nameDay,
    Value<String?>? attachmentName,
    Value<int?>? attachmentDocumentId,
    Value<String>? assignees,
    Value<bool?>? canOverrideOccurrence,
    Value<bool?>? syncTarget,
    Value<bool?>? userModified,
    Value<bool?>? hasReminder,
    Value<String?>? sourceKey,
    Value<bool>? isMarker,
    Value<String?>? birthdayPeople,
    Value<int>? rowid,
  }) {
    return CalendarEventsCompanion(
      eventId: eventId ?? this.eventId,
      occurrence: occurrence ?? this.occurrence,
      seriesId: seriesId ?? this.seriesId,
      title: title ?? this.title,
      description: description ?? this.description,
      location: location ?? this.location,
      startsAt: startsAt ?? this.startsAt,
      endsAt: endsAt ?? this.endsAt,
      allDay: allDay ?? this.allDay,
      color: color ?? this.color,
      sourceColor: sourceColor ?? this.sourceColor,
      sourceName: sourceName ?? this.sourceName,
      localCalendarColor: localCalendarColor ?? this.localCalendarColor,
      localCalendarName: localCalendarName ?? this.localCalendarName,
      icon: icon ?? this.icon,
      countdown: countdown ?? this.countdown,
      visibility: visibility ?? this.visibility,
      recurrenceRule: recurrenceRule ?? this.recurrenceRule,
      createdBy: createdBy ?? this.createdBy,
      externalSource: externalSource ?? this.externalSource,
      providerStatus: providerStatus ?? this.providerStatus,
      birthdayName: birthdayName ?? this.birthdayName,
      birthdayDate: birthdayDate ?? this.birthdayDate,
      birthdayKind: birthdayKind ?? this.birthdayKind,
      nameDay: nameDay ?? this.nameDay,
      attachmentName: attachmentName ?? this.attachmentName,
      attachmentDocumentId: attachmentDocumentId ?? this.attachmentDocumentId,
      assignees: assignees ?? this.assignees,
      canOverrideOccurrence:
          canOverrideOccurrence ?? this.canOverrideOccurrence,
      syncTarget: syncTarget ?? this.syncTarget,
      userModified: userModified ?? this.userModified,
      hasReminder: hasReminder ?? this.hasReminder,
      sourceKey: sourceKey ?? this.sourceKey,
      isMarker: isMarker ?? this.isMarker,
      birthdayPeople: birthdayPeople ?? this.birthdayPeople,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (eventId.present) {
      map['event_id'] = Variable<int>(eventId.value);
    }
    if (occurrence.present) {
      map['occurrence'] = Variable<String>(occurrence.value);
    }
    if (seriesId.present) {
      map['series_id'] = Variable<int>(seriesId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (location.present) {
      map['location'] = Variable<String>(location.value);
    }
    if (startsAt.present) {
      map['starts_at'] = Variable<String>(startsAt.value);
    }
    if (endsAt.present) {
      map['ends_at'] = Variable<String>(endsAt.value);
    }
    if (allDay.present) {
      map['all_day'] = Variable<bool>(allDay.value);
    }
    if (color.present) {
      map['color'] = Variable<String>(color.value);
    }
    if (sourceColor.present) {
      map['source_color'] = Variable<String>(sourceColor.value);
    }
    if (sourceName.present) {
      map['source_name'] = Variable<String>(sourceName.value);
    }
    if (localCalendarColor.present) {
      map['local_calendar_color'] = Variable<String>(localCalendarColor.value);
    }
    if (localCalendarName.present) {
      map['local_calendar_name'] = Variable<String>(localCalendarName.value);
    }
    if (icon.present) {
      map['icon'] = Variable<String>(icon.value);
    }
    if (countdown.present) {
      map['countdown'] = Variable<bool>(countdown.value);
    }
    if (visibility.present) {
      map['visibility'] = Variable<String>(visibility.value);
    }
    if (recurrenceRule.present) {
      map['recurrence_rule'] = Variable<String>(recurrenceRule.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<int>(createdBy.value);
    }
    if (externalSource.present) {
      map['external_source'] = Variable<String>(externalSource.value);
    }
    if (providerStatus.present) {
      map['provider_status'] = Variable<String>(providerStatus.value);
    }
    if (birthdayName.present) {
      map['birthday_name'] = Variable<String>(birthdayName.value);
    }
    if (birthdayDate.present) {
      map['birthday_date'] = Variable<String>(birthdayDate.value);
    }
    if (birthdayKind.present) {
      map['birthday_kind'] = Variable<String>(birthdayKind.value);
    }
    if (nameDay.present) {
      map['name_day'] = Variable<String>(nameDay.value);
    }
    if (attachmentName.present) {
      map['attachment_name'] = Variable<String>(attachmentName.value);
    }
    if (attachmentDocumentId.present) {
      map['attachment_document_id'] = Variable<int>(attachmentDocumentId.value);
    }
    if (assignees.present) {
      map['assignees'] = Variable<String>(assignees.value);
    }
    if (canOverrideOccurrence.present) {
      map['can_override_occurrence'] = Variable<bool>(
        canOverrideOccurrence.value,
      );
    }
    if (syncTarget.present) {
      map['sync_target'] = Variable<bool>(syncTarget.value);
    }
    if (userModified.present) {
      map['user_modified'] = Variable<bool>(userModified.value);
    }
    if (hasReminder.present) {
      map['has_reminder'] = Variable<bool>(hasReminder.value);
    }
    if (sourceKey.present) {
      map['source_key'] = Variable<String>(sourceKey.value);
    }
    if (isMarker.present) {
      map['is_marker'] = Variable<bool>(isMarker.value);
    }
    if (birthdayPeople.present) {
      map['birthday_people'] = Variable<String>(birthdayPeople.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CalendarEventsCompanion(')
          ..write('eventId: $eventId, ')
          ..write('occurrence: $occurrence, ')
          ..write('seriesId: $seriesId, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('location: $location, ')
          ..write('startsAt: $startsAt, ')
          ..write('endsAt: $endsAt, ')
          ..write('allDay: $allDay, ')
          ..write('color: $color, ')
          ..write('sourceColor: $sourceColor, ')
          ..write('sourceName: $sourceName, ')
          ..write('localCalendarColor: $localCalendarColor, ')
          ..write('localCalendarName: $localCalendarName, ')
          ..write('icon: $icon, ')
          ..write('countdown: $countdown, ')
          ..write('visibility: $visibility, ')
          ..write('recurrenceRule: $recurrenceRule, ')
          ..write('createdBy: $createdBy, ')
          ..write('externalSource: $externalSource, ')
          ..write('providerStatus: $providerStatus, ')
          ..write('birthdayName: $birthdayName, ')
          ..write('birthdayDate: $birthdayDate, ')
          ..write('birthdayKind: $birthdayKind, ')
          ..write('nameDay: $nameDay, ')
          ..write('attachmentName: $attachmentName, ')
          ..write('attachmentDocumentId: $attachmentDocumentId, ')
          ..write('assignees: $assignees, ')
          ..write('canOverrideOccurrence: $canOverrideOccurrence, ')
          ..write('syncTarget: $syncTarget, ')
          ..write('userModified: $userModified, ')
          ..write('hasReminder: $hasReminder, ')
          ..write('sourceKey: $sourceKey, ')
          ..write('isMarker: $isMarker, ')
          ..write('birthdayPeople: $birthdayPeople, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RewardStandingsTable extends RewardStandings
    with TableInfo<$RewardStandingsTable, RewardStandingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RewardStandingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<int> userId = GeneratedColumn<int>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _colorMeta = const VerificationMeta('color');
  @override
  late final GeneratedColumn<String> color = GeneratedColumn<String>(
    'color',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _balanceMeta = const VerificationMeta(
    'balance',
  );
  @override
  late final GeneratedColumn<int> balance = GeneratedColumn<int>(
    'balance',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    userId,
    name,
    color,
    balance,
    position,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reward_standings';
  @override
  VerificationContext validateIntegrity(
    Insertable<RewardStandingRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('color')) {
      context.handle(
        _colorMeta,
        color.isAcceptableOrUnknown(data['color']!, _colorMeta),
      );
    } else if (isInserting) {
      context.missing(_colorMeta);
    }
    if (data.containsKey('balance')) {
      context.handle(
        _balanceMeta,
        balance.isAcceptableOrUnknown(data['balance']!, _balanceMeta),
      );
    } else if (isInserting) {
      context.missing(_balanceMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {userId};
  @override
  RewardStandingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RewardStandingRow(
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}user_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      color: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color'],
      )!,
      balance: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}balance'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
    );
  }

  @override
  $RewardStandingsTable createAlias(String alias) {
    return $RewardStandingsTable(attachedDatabase, alias);
  }
}

class RewardStandingRow extends DataClass
    implements Insertable<RewardStandingRow> {
  /// The person's id on the server.
  final int userId;
  final String name;
  final String color;
  final int balance;

  /// Where the server lists the person: the most points first.
  final int position;
  const RewardStandingRow({
    required this.userId,
    required this.name,
    required this.color,
    required this.balance,
    required this.position,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['user_id'] = Variable<int>(userId);
    map['name'] = Variable<String>(name);
    map['color'] = Variable<String>(color);
    map['balance'] = Variable<int>(balance);
    map['position'] = Variable<int>(position);
    return map;
  }

  RewardStandingsCompanion toCompanion(bool nullToAbsent) {
    return RewardStandingsCompanion(
      userId: Value(userId),
      name: Value(name),
      color: Value(color),
      balance: Value(balance),
      position: Value(position),
    );
  }

  factory RewardStandingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RewardStandingRow(
      userId: serializer.fromJson<int>(json['userId']),
      name: serializer.fromJson<String>(json['name']),
      color: serializer.fromJson<String>(json['color']),
      balance: serializer.fromJson<int>(json['balance']),
      position: serializer.fromJson<int>(json['position']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'userId': serializer.toJson<int>(userId),
      'name': serializer.toJson<String>(name),
      'color': serializer.toJson<String>(color),
      'balance': serializer.toJson<int>(balance),
      'position': serializer.toJson<int>(position),
    };
  }

  RewardStandingRow copyWith({
    int? userId,
    String? name,
    String? color,
    int? balance,
    int? position,
  }) => RewardStandingRow(
    userId: userId ?? this.userId,
    name: name ?? this.name,
    color: color ?? this.color,
    balance: balance ?? this.balance,
    position: position ?? this.position,
  );
  RewardStandingRow copyWithCompanion(RewardStandingsCompanion data) {
    return RewardStandingRow(
      userId: data.userId.present ? data.userId.value : this.userId,
      name: data.name.present ? data.name.value : this.name,
      color: data.color.present ? data.color.value : this.color,
      balance: data.balance.present ? data.balance.value : this.balance,
      position: data.position.present ? data.position.value : this.position,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RewardStandingRow(')
          ..write('userId: $userId, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('balance: $balance, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(userId, name, color, balance, position);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RewardStandingRow &&
          other.userId == this.userId &&
          other.name == this.name &&
          other.color == this.color &&
          other.balance == this.balance &&
          other.position == this.position);
}

class RewardStandingsCompanion extends UpdateCompanion<RewardStandingRow> {
  final Value<int> userId;
  final Value<String> name;
  final Value<String> color;
  final Value<int> balance;
  final Value<int> position;
  const RewardStandingsCompanion({
    this.userId = const Value.absent(),
    this.name = const Value.absent(),
    this.color = const Value.absent(),
    this.balance = const Value.absent(),
    this.position = const Value.absent(),
  });
  RewardStandingsCompanion.insert({
    this.userId = const Value.absent(),
    required String name,
    required String color,
    required int balance,
    required int position,
  }) : name = Value(name),
       color = Value(color),
       balance = Value(balance),
       position = Value(position);
  static Insertable<RewardStandingRow> custom({
    Expression<int>? userId,
    Expression<String>? name,
    Expression<String>? color,
    Expression<int>? balance,
    Expression<int>? position,
  }) {
    return RawValuesInsertable({
      if (userId != null) 'user_id': userId,
      if (name != null) 'name': name,
      if (color != null) 'color': color,
      if (balance != null) 'balance': balance,
      if (position != null) 'position': position,
    });
  }

  RewardStandingsCompanion copyWith({
    Value<int>? userId,
    Value<String>? name,
    Value<String>? color,
    Value<int>? balance,
    Value<int>? position,
  }) {
    return RewardStandingsCompanion(
      userId: userId ?? this.userId,
      name: name ?? this.name,
      color: color ?? this.color,
      balance: balance ?? this.balance,
      position: position ?? this.position,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (userId.present) {
      map['user_id'] = Variable<int>(userId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (color.present) {
      map['color'] = Variable<String>(color.value);
    }
    if (balance.present) {
      map['balance'] = Variable<int>(balance.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RewardStandingsCompanion(')
          ..write('userId: $userId, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('balance: $balance, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }
}

class $RewardItemsTable extends RewardItems
    with TableInfo<$RewardItemsTable, RewardItemRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RewardItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _costMeta = const VerificationMeta('cost');
  @override
  late final GeneratedColumn<int> cost = GeneratedColumn<int>(
    'cost',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconMeta = const VerificationMeta('icon');
  @override
  late final GeneratedColumn<String> icon = GeneratedColumn<String>(
    'icon',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _remainingMeta = const VerificationMeta(
    'remaining',
  );
  @override
  late final GeneratedColumn<int> remaining = GeneratedColumn<int>(
    'remaining',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    cost,
    icon,
    description,
    remaining,
    position,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reward_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<RewardItemRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('cost')) {
      context.handle(
        _costMeta,
        cost.isAcceptableOrUnknown(data['cost']!, _costMeta),
      );
    } else if (isInserting) {
      context.missing(_costMeta);
    }
    if (data.containsKey('icon')) {
      context.handle(
        _iconMeta,
        icon.isAcceptableOrUnknown(data['icon']!, _iconMeta),
      );
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('remaining')) {
      context.handle(
        _remainingMeta,
        remaining.isAcceptableOrUnknown(data['remaining']!, _remainingMeta),
      );
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  RewardItemRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RewardItemRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      cost: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cost'],
      )!,
      icon: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon'],
      ),
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      remaining: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}remaining'],
      ),
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
    );
  }

  @override
  $RewardItemsTable createAlias(String alias) {
    return $RewardItemsTable(attachedDatabase, alias);
  }
}

class RewardItemRow extends DataClass implements Insertable<RewardItemRow> {
  final int id;
  final String name;

  /// The price in points.
  final int cost;
  final String? icon;
  final String? description;

  /// How many units are left; `null` without a limit, 0 when sold out.
  final int? remaining;

  /// Where the server lists the reward.
  final int position;
  const RewardItemRow({
    required this.id,
    required this.name,
    required this.cost,
    this.icon,
    this.description,
    this.remaining,
    required this.position,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['cost'] = Variable<int>(cost);
    if (!nullToAbsent || icon != null) {
      map['icon'] = Variable<String>(icon);
    }
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    if (!nullToAbsent || remaining != null) {
      map['remaining'] = Variable<int>(remaining);
    }
    map['position'] = Variable<int>(position);
    return map;
  }

  RewardItemsCompanion toCompanion(bool nullToAbsent) {
    return RewardItemsCompanion(
      id: Value(id),
      name: Value(name),
      cost: Value(cost),
      icon: icon == null && nullToAbsent ? const Value.absent() : Value(icon),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      remaining: remaining == null && nullToAbsent
          ? const Value.absent()
          : Value(remaining),
      position: Value(position),
    );
  }

  factory RewardItemRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RewardItemRow(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      cost: serializer.fromJson<int>(json['cost']),
      icon: serializer.fromJson<String?>(json['icon']),
      description: serializer.fromJson<String?>(json['description']),
      remaining: serializer.fromJson<int?>(json['remaining']),
      position: serializer.fromJson<int>(json['position']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'cost': serializer.toJson<int>(cost),
      'icon': serializer.toJson<String?>(icon),
      'description': serializer.toJson<String?>(description),
      'remaining': serializer.toJson<int?>(remaining),
      'position': serializer.toJson<int>(position),
    };
  }

  RewardItemRow copyWith({
    int? id,
    String? name,
    int? cost,
    Value<String?> icon = const Value.absent(),
    Value<String?> description = const Value.absent(),
    Value<int?> remaining = const Value.absent(),
    int? position,
  }) => RewardItemRow(
    id: id ?? this.id,
    name: name ?? this.name,
    cost: cost ?? this.cost,
    icon: icon.present ? icon.value : this.icon,
    description: description.present ? description.value : this.description,
    remaining: remaining.present ? remaining.value : this.remaining,
    position: position ?? this.position,
  );
  RewardItemRow copyWithCompanion(RewardItemsCompanion data) {
    return RewardItemRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      cost: data.cost.present ? data.cost.value : this.cost,
      icon: data.icon.present ? data.icon.value : this.icon,
      description: data.description.present
          ? data.description.value
          : this.description,
      remaining: data.remaining.present ? data.remaining.value : this.remaining,
      position: data.position.present ? data.position.value : this.position,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RewardItemRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('cost: $cost, ')
          ..write('icon: $icon, ')
          ..write('description: $description, ')
          ..write('remaining: $remaining, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, cost, icon, description, remaining, position);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RewardItemRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.cost == this.cost &&
          other.icon == this.icon &&
          other.description == this.description &&
          other.remaining == this.remaining &&
          other.position == this.position);
}

class RewardItemsCompanion extends UpdateCompanion<RewardItemRow> {
  final Value<int> id;
  final Value<String> name;
  final Value<int> cost;
  final Value<String?> icon;
  final Value<String?> description;
  final Value<int?> remaining;
  final Value<int> position;
  const RewardItemsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.cost = const Value.absent(),
    this.icon = const Value.absent(),
    this.description = const Value.absent(),
    this.remaining = const Value.absent(),
    this.position = const Value.absent(),
  });
  RewardItemsCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required int cost,
    this.icon = const Value.absent(),
    this.description = const Value.absent(),
    this.remaining = const Value.absent(),
    required int position,
  }) : name = Value(name),
       cost = Value(cost),
       position = Value(position);
  static Insertable<RewardItemRow> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<int>? cost,
    Expression<String>? icon,
    Expression<String>? description,
    Expression<int>? remaining,
    Expression<int>? position,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (cost != null) 'cost': cost,
      if (icon != null) 'icon': icon,
      if (description != null) 'description': description,
      if (remaining != null) 'remaining': remaining,
      if (position != null) 'position': position,
    });
  }

  RewardItemsCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<int>? cost,
    Value<String?>? icon,
    Value<String?>? description,
    Value<int?>? remaining,
    Value<int>? position,
  }) {
    return RewardItemsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      cost: cost ?? this.cost,
      icon: icon ?? this.icon,
      description: description ?? this.description,
      remaining: remaining ?? this.remaining,
      position: position ?? this.position,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (cost.present) {
      map['cost'] = Variable<int>(cost.value);
    }
    if (icon.present) {
      map['icon'] = Variable<String>(icon.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (remaining.present) {
      map['remaining'] = Variable<int>(remaining.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RewardItemsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('cost: $cost, ')
          ..write('icon: $icon, ')
          ..write('description: $description, ')
          ..write('remaining: $remaining, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }
}

class $RewardRequestsTable extends RewardRequests
    with TableInfo<$RewardRequestsTable, RewardRequestRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RewardRequestsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _itemIdMeta = const VerificationMeta('itemId');
  @override
  late final GeneratedColumn<int> itemId = GeneratedColumn<int>(
    'item_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconMeta = const VerificationMeta('icon');
  @override
  late final GeneratedColumn<String> icon = GeneratedColumn<String>(
    'icon',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _costMeta = const VerificationMeta('cost');
  @override
  late final GeneratedColumn<int> cost = GeneratedColumn<int>(
    'cost',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _decisionReasonMeta = const VerificationMeta(
    'decisionReason',
  );
  @override
  late final GeneratedColumn<String> decisionReason = GeneratedColumn<String>(
    'decision_reason',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _decidedAtMeta = const VerificationMeta(
    'decidedAt',
  );
  @override
  late final GeneratedColumn<String> decidedAt = GeneratedColumn<String>(
    'decided_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _decidedByNameMeta = const VerificationMeta(
    'decidedByName',
  );
  @override
  late final GeneratedColumn<String> decidedByName = GeneratedColumn<String>(
    'decided_by_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    itemId,
    name,
    icon,
    cost,
    status,
    note,
    decisionReason,
    decidedAt,
    decidedByName,
    createdAt,
    position,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reward_requests';
  @override
  VerificationContext validateIntegrity(
    Insertable<RewardRequestRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('item_id')) {
      context.handle(
        _itemIdMeta,
        itemId.isAcceptableOrUnknown(data['item_id']!, _itemIdMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('icon')) {
      context.handle(
        _iconMeta,
        icon.isAcceptableOrUnknown(data['icon']!, _iconMeta),
      );
    }
    if (data.containsKey('cost')) {
      context.handle(
        _costMeta,
        cost.isAcceptableOrUnknown(data['cost']!, _costMeta),
      );
    } else if (isInserting) {
      context.missing(_costMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('decision_reason')) {
      context.handle(
        _decisionReasonMeta,
        decisionReason.isAcceptableOrUnknown(
          data['decision_reason']!,
          _decisionReasonMeta,
        ),
      );
    }
    if (data.containsKey('decided_at')) {
      context.handle(
        _decidedAtMeta,
        decidedAt.isAcceptableOrUnknown(data['decided_at']!, _decidedAtMeta),
      );
    }
    if (data.containsKey('decided_by_name')) {
      context.handle(
        _decidedByNameMeta,
        decidedByName.isAcceptableOrUnknown(
          data['decided_by_name']!,
          _decidedByNameMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  RewardRequestRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RewardRequestRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      itemId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}item_id'],
      ),
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      icon: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon'],
      ),
      cost: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cost'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      decisionReason: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}decision_reason'],
      ),
      decidedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}decided_at'],
      ),
      decidedByName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}decided_by_name'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
    );
  }

  @override
  $RewardRequestsTable createAlias(String alias) {
    return $RewardRequestsTable(attachedDatabase, alias);
  }
}

class RewardRequestRow extends DataClass
    implements Insertable<RewardRequestRow> {
  final int id;

  /// The reward it was made for; `null` once that reward is deleted. Name,
  /// icon and price are those of the moment it was made.
  final int? itemId;
  final String name;
  final String? icon;
  final int cost;

  /// `pending`, `fulfilled`, `rejected` or `cancelled`.
  final String status;
  final String? note;

  /// Why the server itself decided, such as `out_of_stock`.
  final String? decisionReason;

  /// Moments stay the text of the server (UTC with `Z`) and become the
  /// device's time when they are shown.
  final String? decidedAt;
  final String? decidedByName;
  final String createdAt;

  /// Where the server lists the request: open ones first, then the newest.
  final int position;
  const RewardRequestRow({
    required this.id,
    this.itemId,
    required this.name,
    this.icon,
    required this.cost,
    required this.status,
    this.note,
    this.decisionReason,
    this.decidedAt,
    this.decidedByName,
    required this.createdAt,
    required this.position,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    if (!nullToAbsent || itemId != null) {
      map['item_id'] = Variable<int>(itemId);
    }
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || icon != null) {
      map['icon'] = Variable<String>(icon);
    }
    map['cost'] = Variable<int>(cost);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    if (!nullToAbsent || decisionReason != null) {
      map['decision_reason'] = Variable<String>(decisionReason);
    }
    if (!nullToAbsent || decidedAt != null) {
      map['decided_at'] = Variable<String>(decidedAt);
    }
    if (!nullToAbsent || decidedByName != null) {
      map['decided_by_name'] = Variable<String>(decidedByName);
    }
    map['created_at'] = Variable<String>(createdAt);
    map['position'] = Variable<int>(position);
    return map;
  }

  RewardRequestsCompanion toCompanion(bool nullToAbsent) {
    return RewardRequestsCompanion(
      id: Value(id),
      itemId: itemId == null && nullToAbsent
          ? const Value.absent()
          : Value(itemId),
      name: Value(name),
      icon: icon == null && nullToAbsent ? const Value.absent() : Value(icon),
      cost: Value(cost),
      status: Value(status),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      decisionReason: decisionReason == null && nullToAbsent
          ? const Value.absent()
          : Value(decisionReason),
      decidedAt: decidedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(decidedAt),
      decidedByName: decidedByName == null && nullToAbsent
          ? const Value.absent()
          : Value(decidedByName),
      createdAt: Value(createdAt),
      position: Value(position),
    );
  }

  factory RewardRequestRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RewardRequestRow(
      id: serializer.fromJson<int>(json['id']),
      itemId: serializer.fromJson<int?>(json['itemId']),
      name: serializer.fromJson<String>(json['name']),
      icon: serializer.fromJson<String?>(json['icon']),
      cost: serializer.fromJson<int>(json['cost']),
      status: serializer.fromJson<String>(json['status']),
      note: serializer.fromJson<String?>(json['note']),
      decisionReason: serializer.fromJson<String?>(json['decisionReason']),
      decidedAt: serializer.fromJson<String?>(json['decidedAt']),
      decidedByName: serializer.fromJson<String?>(json['decidedByName']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      position: serializer.fromJson<int>(json['position']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'itemId': serializer.toJson<int?>(itemId),
      'name': serializer.toJson<String>(name),
      'icon': serializer.toJson<String?>(icon),
      'cost': serializer.toJson<int>(cost),
      'status': serializer.toJson<String>(status),
      'note': serializer.toJson<String?>(note),
      'decisionReason': serializer.toJson<String?>(decisionReason),
      'decidedAt': serializer.toJson<String?>(decidedAt),
      'decidedByName': serializer.toJson<String?>(decidedByName),
      'createdAt': serializer.toJson<String>(createdAt),
      'position': serializer.toJson<int>(position),
    };
  }

  RewardRequestRow copyWith({
    int? id,
    Value<int?> itemId = const Value.absent(),
    String? name,
    Value<String?> icon = const Value.absent(),
    int? cost,
    String? status,
    Value<String?> note = const Value.absent(),
    Value<String?> decisionReason = const Value.absent(),
    Value<String?> decidedAt = const Value.absent(),
    Value<String?> decidedByName = const Value.absent(),
    String? createdAt,
    int? position,
  }) => RewardRequestRow(
    id: id ?? this.id,
    itemId: itemId.present ? itemId.value : this.itemId,
    name: name ?? this.name,
    icon: icon.present ? icon.value : this.icon,
    cost: cost ?? this.cost,
    status: status ?? this.status,
    note: note.present ? note.value : this.note,
    decisionReason: decisionReason.present
        ? decisionReason.value
        : this.decisionReason,
    decidedAt: decidedAt.present ? decidedAt.value : this.decidedAt,
    decidedByName: decidedByName.present
        ? decidedByName.value
        : this.decidedByName,
    createdAt: createdAt ?? this.createdAt,
    position: position ?? this.position,
  );
  RewardRequestRow copyWithCompanion(RewardRequestsCompanion data) {
    return RewardRequestRow(
      id: data.id.present ? data.id.value : this.id,
      itemId: data.itemId.present ? data.itemId.value : this.itemId,
      name: data.name.present ? data.name.value : this.name,
      icon: data.icon.present ? data.icon.value : this.icon,
      cost: data.cost.present ? data.cost.value : this.cost,
      status: data.status.present ? data.status.value : this.status,
      note: data.note.present ? data.note.value : this.note,
      decisionReason: data.decisionReason.present
          ? data.decisionReason.value
          : this.decisionReason,
      decidedAt: data.decidedAt.present ? data.decidedAt.value : this.decidedAt,
      decidedByName: data.decidedByName.present
          ? data.decidedByName.value
          : this.decidedByName,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      position: data.position.present ? data.position.value : this.position,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RewardRequestRow(')
          ..write('id: $id, ')
          ..write('itemId: $itemId, ')
          ..write('name: $name, ')
          ..write('icon: $icon, ')
          ..write('cost: $cost, ')
          ..write('status: $status, ')
          ..write('note: $note, ')
          ..write('decisionReason: $decisionReason, ')
          ..write('decidedAt: $decidedAt, ')
          ..write('decidedByName: $decidedByName, ')
          ..write('createdAt: $createdAt, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    itemId,
    name,
    icon,
    cost,
    status,
    note,
    decisionReason,
    decidedAt,
    decidedByName,
    createdAt,
    position,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RewardRequestRow &&
          other.id == this.id &&
          other.itemId == this.itemId &&
          other.name == this.name &&
          other.icon == this.icon &&
          other.cost == this.cost &&
          other.status == this.status &&
          other.note == this.note &&
          other.decisionReason == this.decisionReason &&
          other.decidedAt == this.decidedAt &&
          other.decidedByName == this.decidedByName &&
          other.createdAt == this.createdAt &&
          other.position == this.position);
}

class RewardRequestsCompanion extends UpdateCompanion<RewardRequestRow> {
  final Value<int> id;
  final Value<int?> itemId;
  final Value<String> name;
  final Value<String?> icon;
  final Value<int> cost;
  final Value<String> status;
  final Value<String?> note;
  final Value<String?> decisionReason;
  final Value<String?> decidedAt;
  final Value<String?> decidedByName;
  final Value<String> createdAt;
  final Value<int> position;
  const RewardRequestsCompanion({
    this.id = const Value.absent(),
    this.itemId = const Value.absent(),
    this.name = const Value.absent(),
    this.icon = const Value.absent(),
    this.cost = const Value.absent(),
    this.status = const Value.absent(),
    this.note = const Value.absent(),
    this.decisionReason = const Value.absent(),
    this.decidedAt = const Value.absent(),
    this.decidedByName = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.position = const Value.absent(),
  });
  RewardRequestsCompanion.insert({
    this.id = const Value.absent(),
    this.itemId = const Value.absent(),
    required String name,
    this.icon = const Value.absent(),
    required int cost,
    required String status,
    this.note = const Value.absent(),
    this.decisionReason = const Value.absent(),
    this.decidedAt = const Value.absent(),
    this.decidedByName = const Value.absent(),
    required String createdAt,
    required int position,
  }) : name = Value(name),
       cost = Value(cost),
       status = Value(status),
       createdAt = Value(createdAt),
       position = Value(position);
  static Insertable<RewardRequestRow> custom({
    Expression<int>? id,
    Expression<int>? itemId,
    Expression<String>? name,
    Expression<String>? icon,
    Expression<int>? cost,
    Expression<String>? status,
    Expression<String>? note,
    Expression<String>? decisionReason,
    Expression<String>? decidedAt,
    Expression<String>? decidedByName,
    Expression<String>? createdAt,
    Expression<int>? position,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (itemId != null) 'item_id': itemId,
      if (name != null) 'name': name,
      if (icon != null) 'icon': icon,
      if (cost != null) 'cost': cost,
      if (status != null) 'status': status,
      if (note != null) 'note': note,
      if (decisionReason != null) 'decision_reason': decisionReason,
      if (decidedAt != null) 'decided_at': decidedAt,
      if (decidedByName != null) 'decided_by_name': decidedByName,
      if (createdAt != null) 'created_at': createdAt,
      if (position != null) 'position': position,
    });
  }

  RewardRequestsCompanion copyWith({
    Value<int>? id,
    Value<int?>? itemId,
    Value<String>? name,
    Value<String?>? icon,
    Value<int>? cost,
    Value<String>? status,
    Value<String?>? note,
    Value<String?>? decisionReason,
    Value<String?>? decidedAt,
    Value<String?>? decidedByName,
    Value<String>? createdAt,
    Value<int>? position,
  }) {
    return RewardRequestsCompanion(
      id: id ?? this.id,
      itemId: itemId ?? this.itemId,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      cost: cost ?? this.cost,
      status: status ?? this.status,
      note: note ?? this.note,
      decisionReason: decisionReason ?? this.decisionReason,
      decidedAt: decidedAt ?? this.decidedAt,
      decidedByName: decidedByName ?? this.decidedByName,
      createdAt: createdAt ?? this.createdAt,
      position: position ?? this.position,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (itemId.present) {
      map['item_id'] = Variable<int>(itemId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (icon.present) {
      map['icon'] = Variable<String>(icon.value);
    }
    if (cost.present) {
      map['cost'] = Variable<int>(cost.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (decisionReason.present) {
      map['decision_reason'] = Variable<String>(decisionReason.value);
    }
    if (decidedAt.present) {
      map['decided_at'] = Variable<String>(decidedAt.value);
    }
    if (decidedByName.present) {
      map['decided_by_name'] = Variable<String>(decidedByName.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RewardRequestsCompanion(')
          ..write('id: $id, ')
          ..write('itemId: $itemId, ')
          ..write('name: $name, ')
          ..write('icon: $icon, ')
          ..write('cost: $cost, ')
          ..write('status: $status, ')
          ..write('note: $note, ')
          ..write('decisionReason: $decisionReason, ')
          ..write('decidedAt: $decidedAt, ')
          ..write('decidedByName: $decidedByName, ')
          ..write('createdAt: $createdAt, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }
}

class $RewardEntriesTable extends RewardEntries
    with TableInfo<$RewardEntriesTable, RewardEntryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RewardEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<int> userId = GeneratedColumn<int>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userNameMeta = const VerificationMeta(
    'userName',
  );
  @override
  late final GeneratedColumn<String> userName = GeneratedColumn<String>(
    'user_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deltaMeta = const VerificationMeta('delta');
  @override
  late final GeneratedColumn<int> delta = GeneratedColumn<int>(
    'delta',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reasonMeta = const VerificationMeta('reason');
  @override
  late final GeneratedColumn<String> reason = GeneratedColumn<String>(
    'reason',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _taskIdMeta = const VerificationMeta('taskId');
  @override
  late final GeneratedColumn<int> taskId = GeneratedColumn<int>(
    'task_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _requestIdMeta = const VerificationMeta(
    'requestId',
  );
  @override
  late final GeneratedColumn<int> requestId = GeneratedColumn<int>(
    'request_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _decayDaysMeta = const VerificationMeta(
    'decayDays',
  );
  @override
  late final GeneratedColumn<int> decayDays = GeneratedColumn<int>(
    'decay_days',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _basePointsMeta = const VerificationMeta(
    'basePoints',
  );
  @override
  late final GeneratedColumn<int> basePoints = GeneratedColumn<int>(
    'base_points',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userId,
    userName,
    delta,
    type,
    reason,
    taskId,
    requestId,
    decayDays,
    basePoints,
    note,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reward_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<RewardEntryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('user_name')) {
      context.handle(
        _userNameMeta,
        userName.isAcceptableOrUnknown(data['user_name']!, _userNameMeta),
      );
    } else if (isInserting) {
      context.missing(_userNameMeta);
    }
    if (data.containsKey('delta')) {
      context.handle(
        _deltaMeta,
        delta.isAcceptableOrUnknown(data['delta']!, _deltaMeta),
      );
    } else if (isInserting) {
      context.missing(_deltaMeta);
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('reason')) {
      context.handle(
        _reasonMeta,
        reason.isAcceptableOrUnknown(data['reason']!, _reasonMeta),
      );
    }
    if (data.containsKey('task_id')) {
      context.handle(
        _taskIdMeta,
        taskId.isAcceptableOrUnknown(data['task_id']!, _taskIdMeta),
      );
    }
    if (data.containsKey('request_id')) {
      context.handle(
        _requestIdMeta,
        requestId.isAcceptableOrUnknown(data['request_id']!, _requestIdMeta),
      );
    }
    if (data.containsKey('decay_days')) {
      context.handle(
        _decayDaysMeta,
        decayDays.isAcceptableOrUnknown(data['decay_days']!, _decayDaysMeta),
      );
    }
    if (data.containsKey('base_points')) {
      context.handle(
        _basePointsMeta,
        basePoints.isAcceptableOrUnknown(data['base_points']!, _basePointsMeta),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  RewardEntryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RewardEntryRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}user_id'],
      )!,
      userName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_name'],
      )!,
      delta: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}delta'],
      )!,
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      reason: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reason'],
      ),
      taskId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}task_id'],
      ),
      requestId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}request_id'],
      ),
      decayDays: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}decay_days'],
      ),
      basePoints: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}base_points'],
      ),
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $RewardEntriesTable createAlias(String alias) {
    return $RewardEntriesTable(attachedDatabase, alias);
  }
}

class RewardEntryRow extends DataClass implements Insertable<RewardEntryRow> {
  final int id;
  final int userId;
  final String userName;

  /// The points, with their sign.
  final int delta;

  /// `earn`, `reversal`, `bonus`, `adjust` or `redeem`.
  final String type;

  /// The title of the task, the name of the reward or the text of a bonus;
  /// `null` where the server names none or the account may not know it.
  final String? reason;
  final int? taskId;

  /// The request an entry belongs to (`redemption_id`).
  final int? requestId;

  /// Only on a task finished late: how many days, and its full value.
  final int? decayDays;
  final int? basePoints;

  /// The text of the request behind an entry, where the server says it and
  /// the account may read it (schema 19).
  final String? note;
  final String createdAt;
  const RewardEntryRow({
    required this.id,
    required this.userId,
    required this.userName,
    required this.delta,
    required this.type,
    this.reason,
    this.taskId,
    this.requestId,
    this.decayDays,
    this.basePoints,
    this.note,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['user_id'] = Variable<int>(userId);
    map['user_name'] = Variable<String>(userName);
    map['delta'] = Variable<int>(delta);
    map['type'] = Variable<String>(type);
    if (!nullToAbsent || reason != null) {
      map['reason'] = Variable<String>(reason);
    }
    if (!nullToAbsent || taskId != null) {
      map['task_id'] = Variable<int>(taskId);
    }
    if (!nullToAbsent || requestId != null) {
      map['request_id'] = Variable<int>(requestId);
    }
    if (!nullToAbsent || decayDays != null) {
      map['decay_days'] = Variable<int>(decayDays);
    }
    if (!nullToAbsent || basePoints != null) {
      map['base_points'] = Variable<int>(basePoints);
    }
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    map['created_at'] = Variable<String>(createdAt);
    return map;
  }

  RewardEntriesCompanion toCompanion(bool nullToAbsent) {
    return RewardEntriesCompanion(
      id: Value(id),
      userId: Value(userId),
      userName: Value(userName),
      delta: Value(delta),
      type: Value(type),
      reason: reason == null && nullToAbsent
          ? const Value.absent()
          : Value(reason),
      taskId: taskId == null && nullToAbsent
          ? const Value.absent()
          : Value(taskId),
      requestId: requestId == null && nullToAbsent
          ? const Value.absent()
          : Value(requestId),
      decayDays: decayDays == null && nullToAbsent
          ? const Value.absent()
          : Value(decayDays),
      basePoints: basePoints == null && nullToAbsent
          ? const Value.absent()
          : Value(basePoints),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      createdAt: Value(createdAt),
    );
  }

  factory RewardEntryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RewardEntryRow(
      id: serializer.fromJson<int>(json['id']),
      userId: serializer.fromJson<int>(json['userId']),
      userName: serializer.fromJson<String>(json['userName']),
      delta: serializer.fromJson<int>(json['delta']),
      type: serializer.fromJson<String>(json['type']),
      reason: serializer.fromJson<String?>(json['reason']),
      taskId: serializer.fromJson<int?>(json['taskId']),
      requestId: serializer.fromJson<int?>(json['requestId']),
      decayDays: serializer.fromJson<int?>(json['decayDays']),
      basePoints: serializer.fromJson<int?>(json['basePoints']),
      note: serializer.fromJson<String?>(json['note']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'userId': serializer.toJson<int>(userId),
      'userName': serializer.toJson<String>(userName),
      'delta': serializer.toJson<int>(delta),
      'type': serializer.toJson<String>(type),
      'reason': serializer.toJson<String?>(reason),
      'taskId': serializer.toJson<int?>(taskId),
      'requestId': serializer.toJson<int?>(requestId),
      'decayDays': serializer.toJson<int?>(decayDays),
      'basePoints': serializer.toJson<int?>(basePoints),
      'note': serializer.toJson<String?>(note),
      'createdAt': serializer.toJson<String>(createdAt),
    };
  }

  RewardEntryRow copyWith({
    int? id,
    int? userId,
    String? userName,
    int? delta,
    String? type,
    Value<String?> reason = const Value.absent(),
    Value<int?> taskId = const Value.absent(),
    Value<int?> requestId = const Value.absent(),
    Value<int?> decayDays = const Value.absent(),
    Value<int?> basePoints = const Value.absent(),
    Value<String?> note = const Value.absent(),
    String? createdAt,
  }) => RewardEntryRow(
    id: id ?? this.id,
    userId: userId ?? this.userId,
    userName: userName ?? this.userName,
    delta: delta ?? this.delta,
    type: type ?? this.type,
    reason: reason.present ? reason.value : this.reason,
    taskId: taskId.present ? taskId.value : this.taskId,
    requestId: requestId.present ? requestId.value : this.requestId,
    decayDays: decayDays.present ? decayDays.value : this.decayDays,
    basePoints: basePoints.present ? basePoints.value : this.basePoints,
    note: note.present ? note.value : this.note,
    createdAt: createdAt ?? this.createdAt,
  );
  RewardEntryRow copyWithCompanion(RewardEntriesCompanion data) {
    return RewardEntryRow(
      id: data.id.present ? data.id.value : this.id,
      userId: data.userId.present ? data.userId.value : this.userId,
      userName: data.userName.present ? data.userName.value : this.userName,
      delta: data.delta.present ? data.delta.value : this.delta,
      type: data.type.present ? data.type.value : this.type,
      reason: data.reason.present ? data.reason.value : this.reason,
      taskId: data.taskId.present ? data.taskId.value : this.taskId,
      requestId: data.requestId.present ? data.requestId.value : this.requestId,
      decayDays: data.decayDays.present ? data.decayDays.value : this.decayDays,
      basePoints: data.basePoints.present
          ? data.basePoints.value
          : this.basePoints,
      note: data.note.present ? data.note.value : this.note,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RewardEntryRow(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('userName: $userName, ')
          ..write('delta: $delta, ')
          ..write('type: $type, ')
          ..write('reason: $reason, ')
          ..write('taskId: $taskId, ')
          ..write('requestId: $requestId, ')
          ..write('decayDays: $decayDays, ')
          ..write('basePoints: $basePoints, ')
          ..write('note: $note, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    userName,
    delta,
    type,
    reason,
    taskId,
    requestId,
    decayDays,
    basePoints,
    note,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RewardEntryRow &&
          other.id == this.id &&
          other.userId == this.userId &&
          other.userName == this.userName &&
          other.delta == this.delta &&
          other.type == this.type &&
          other.reason == this.reason &&
          other.taskId == this.taskId &&
          other.requestId == this.requestId &&
          other.decayDays == this.decayDays &&
          other.basePoints == this.basePoints &&
          other.note == this.note &&
          other.createdAt == this.createdAt);
}

class RewardEntriesCompanion extends UpdateCompanion<RewardEntryRow> {
  final Value<int> id;
  final Value<int> userId;
  final Value<String> userName;
  final Value<int> delta;
  final Value<String> type;
  final Value<String?> reason;
  final Value<int?> taskId;
  final Value<int?> requestId;
  final Value<int?> decayDays;
  final Value<int?> basePoints;
  final Value<String?> note;
  final Value<String> createdAt;
  const RewardEntriesCompanion({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.userName = const Value.absent(),
    this.delta = const Value.absent(),
    this.type = const Value.absent(),
    this.reason = const Value.absent(),
    this.taskId = const Value.absent(),
    this.requestId = const Value.absent(),
    this.decayDays = const Value.absent(),
    this.basePoints = const Value.absent(),
    this.note = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  RewardEntriesCompanion.insert({
    this.id = const Value.absent(),
    required int userId,
    required String userName,
    required int delta,
    required String type,
    this.reason = const Value.absent(),
    this.taskId = const Value.absent(),
    this.requestId = const Value.absent(),
    this.decayDays = const Value.absent(),
    this.basePoints = const Value.absent(),
    this.note = const Value.absent(),
    required String createdAt,
  }) : userId = Value(userId),
       userName = Value(userName),
       delta = Value(delta),
       type = Value(type),
       createdAt = Value(createdAt);
  static Insertable<RewardEntryRow> custom({
    Expression<int>? id,
    Expression<int>? userId,
    Expression<String>? userName,
    Expression<int>? delta,
    Expression<String>? type,
    Expression<String>? reason,
    Expression<int>? taskId,
    Expression<int>? requestId,
    Expression<int>? decayDays,
    Expression<int>? basePoints,
    Expression<String>? note,
    Expression<String>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (userName != null) 'user_name': userName,
      if (delta != null) 'delta': delta,
      if (type != null) 'type': type,
      if (reason != null) 'reason': reason,
      if (taskId != null) 'task_id': taskId,
      if (requestId != null) 'request_id': requestId,
      if (decayDays != null) 'decay_days': decayDays,
      if (basePoints != null) 'base_points': basePoints,
      if (note != null) 'note': note,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  RewardEntriesCompanion copyWith({
    Value<int>? id,
    Value<int>? userId,
    Value<String>? userName,
    Value<int>? delta,
    Value<String>? type,
    Value<String?>? reason,
    Value<int?>? taskId,
    Value<int?>? requestId,
    Value<int?>? decayDays,
    Value<int?>? basePoints,
    Value<String?>? note,
    Value<String>? createdAt,
  }) {
    return RewardEntriesCompanion(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      delta: delta ?? this.delta,
      type: type ?? this.type,
      reason: reason ?? this.reason,
      taskId: taskId ?? this.taskId,
      requestId: requestId ?? this.requestId,
      decayDays: decayDays ?? this.decayDays,
      basePoints: basePoints ?? this.basePoints,
      note: note ?? this.note,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<int>(userId.value);
    }
    if (userName.present) {
      map['user_name'] = Variable<String>(userName.value);
    }
    if (delta.present) {
      map['delta'] = Variable<int>(delta.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (reason.present) {
      map['reason'] = Variable<String>(reason.value);
    }
    if (taskId.present) {
      map['task_id'] = Variable<int>(taskId.value);
    }
    if (requestId.present) {
      map['request_id'] = Variable<int>(requestId.value);
    }
    if (decayDays.present) {
      map['decay_days'] = Variable<int>(decayDays.value);
    }
    if (basePoints.present) {
      map['base_points'] = Variable<int>(basePoints.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RewardEntriesCompanion(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('userName: $userName, ')
          ..write('delta: $delta, ')
          ..write('type: $type, ')
          ..write('reason: $reason, ')
          ..write('taskId: $taskId, ')
          ..write('requestId: $requestId, ')
          ..write('decayDays: $decayDays, ')
          ..write('basePoints: $basePoints, ')
          ..write('note: $note, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $AreaRowsTable extends AreaRows with TableInfo<$AreaRowsTable, AreaRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AreaRowsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _areaMeta = const VerificationMeta('area');
  @override
  late final GeneratedColumn<String> area = GeneratedColumn<String>(
    'area',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _jsonMeta = const VerificationMeta('json');
  @override
  late final GeneratedColumn<String> json = GeneratedColumn<String>(
    'json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [area, id, position, json];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'area_rows';
  @override
  VerificationContext validateIntegrity(
    Insertable<AreaRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('area')) {
      context.handle(
        _areaMeta,
        area.isAcceptableOrUnknown(data['area']!, _areaMeta),
      );
    } else if (isInserting) {
      context.missing(_areaMeta);
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    if (data.containsKey('json')) {
      context.handle(
        _jsonMeta,
        json.isAcceptableOrUnknown(data['json']!, _jsonMeta),
      );
    } else if (isInserting) {
      context.missing(_jsonMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {area, id};
  @override
  AreaRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AreaRow(
      area: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}area'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      json: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}json'],
      )!,
    );
  }

  @override
  $AreaRowsTable createAlias(String alias) {
    return $AreaRowsTable(attachedDatabase, alias);
  }
}

class AreaRow extends DataClass implements Insertable<AreaRow> {
  /// The area's name, such as `waste`.
  final String area;

  /// What tells the row apart on the server.
  final String id;

  /// Where the server lists the row.
  final int position;

  /// The row as the server sent it.
  final String json;
  const AreaRow({
    required this.area,
    required this.id,
    required this.position,
    required this.json,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['area'] = Variable<String>(area);
    map['id'] = Variable<String>(id);
    map['position'] = Variable<int>(position);
    map['json'] = Variable<String>(json);
    return map;
  }

  AreaRowsCompanion toCompanion(bool nullToAbsent) {
    return AreaRowsCompanion(
      area: Value(area),
      id: Value(id),
      position: Value(position),
      json: Value(json),
    );
  }

  factory AreaRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AreaRow(
      area: serializer.fromJson<String>(json['area']),
      id: serializer.fromJson<String>(json['id']),
      position: serializer.fromJson<int>(json['position']),
      json: serializer.fromJson<String>(json['json']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'area': serializer.toJson<String>(area),
      'id': serializer.toJson<String>(id),
      'position': serializer.toJson<int>(position),
      'json': serializer.toJson<String>(json),
    };
  }

  AreaRow copyWith({String? area, String? id, int? position, String? json}) =>
      AreaRow(
        area: area ?? this.area,
        id: id ?? this.id,
        position: position ?? this.position,
        json: json ?? this.json,
      );
  AreaRow copyWithCompanion(AreaRowsCompanion data) {
    return AreaRow(
      area: data.area.present ? data.area.value : this.area,
      id: data.id.present ? data.id.value : this.id,
      position: data.position.present ? data.position.value : this.position,
      json: data.json.present ? data.json.value : this.json,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AreaRow(')
          ..write('area: $area, ')
          ..write('id: $id, ')
          ..write('position: $position, ')
          ..write('json: $json')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(area, id, position, json);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AreaRow &&
          other.area == this.area &&
          other.id == this.id &&
          other.position == this.position &&
          other.json == this.json);
}

class AreaRowsCompanion extends UpdateCompanion<AreaRow> {
  final Value<String> area;
  final Value<String> id;
  final Value<int> position;
  final Value<String> json;
  final Value<int> rowid;
  const AreaRowsCompanion({
    this.area = const Value.absent(),
    this.id = const Value.absent(),
    this.position = const Value.absent(),
    this.json = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AreaRowsCompanion.insert({
    required String area,
    required String id,
    required int position,
    required String json,
    this.rowid = const Value.absent(),
  }) : area = Value(area),
       id = Value(id),
       position = Value(position),
       json = Value(json);
  static Insertable<AreaRow> custom({
    Expression<String>? area,
    Expression<String>? id,
    Expression<int>? position,
    Expression<String>? json,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (area != null) 'area': area,
      if (id != null) 'id': id,
      if (position != null) 'position': position,
      if (json != null) 'json': json,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AreaRowsCompanion copyWith({
    Value<String>? area,
    Value<String>? id,
    Value<int>? position,
    Value<String>? json,
    Value<int>? rowid,
  }) {
    return AreaRowsCompanion(
      area: area ?? this.area,
      id: id ?? this.id,
      position: position ?? this.position,
      json: json ?? this.json,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (area.present) {
      map['area'] = Variable<String>(area.value);
    }
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (json.present) {
      map['json'] = Variable<String>(json.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AreaRowsCompanion(')
          ..write('area: $area, ')
          ..write('id: $id, ')
          ..write('position: $position, ')
          ..write('json: $json, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ShoppingListsTable shoppingLists = $ShoppingListsTable(this);
  late final $ShoppingItemsTable shoppingItems = $ShoppingItemsTable(this);
  late final $ShoppingCategoriesTable shoppingCategories =
      $ShoppingCategoriesTable(this);
  late final $ShoppingStoresTable shoppingStores = $ShoppingStoresTable(this);
  late final $TasksTable tasks = $TasksTable(this);
  late final $TaskCategoriesTable taskCategories = $TaskCategoriesTable(this);
  late final $MembersTable members = $MembersTable(this);
  late final $OutboxTable outbox = $OutboxTable(this);
  late final $SyncIssuesTable syncIssues = $SyncIssuesTable(this);
  late final $MetaTable meta = $MetaTable(this);
  late final $ReminderPlanTable reminderPlan = $ReminderPlanTable(this);
  late final $TaskRemindersTable taskReminders = $TaskRemindersTable(this);
  late final $CalendarEventsTable calendarEvents = $CalendarEventsTable(this);
  late final $RewardStandingsTable rewardStandings = $RewardStandingsTable(
    this,
  );
  late final $RewardItemsTable rewardItems = $RewardItemsTable(this);
  late final $RewardRequestsTable rewardRequests = $RewardRequestsTable(this);
  late final $RewardEntriesTable rewardEntries = $RewardEntriesTable(this);
  late final $AreaRowsTable areaRows = $AreaRowsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    shoppingLists,
    shoppingItems,
    shoppingCategories,
    shoppingStores,
    tasks,
    taskCategories,
    members,
    outbox,
    syncIssues,
    meta,
    reminderPlan,
    taskReminders,
    calendarEvents,
    rewardStandings,
    rewardItems,
    rewardRequests,
    rewardEntries,
    areaRows,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'shopping_lists',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('shopping_items', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'tasks',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('tasks', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'tasks',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('task_reminders', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$ShoppingListsTableCreateCompanionBuilder =
    ShoppingListsCompanion Function({
      Value<int> id,
      Value<int?> serverId,
      required String name,
      Value<bool> acceptsNewItems,
      Value<int?> heldVersion,
      Value<int> position,
      Value<bool> pendingDelete,
    });
typedef $$ShoppingListsTableUpdateCompanionBuilder =
    ShoppingListsCompanion Function({
      Value<int> id,
      Value<int?> serverId,
      Value<String> name,
      Value<bool> acceptsNewItems,
      Value<int?> heldVersion,
      Value<int> position,
      Value<bool> pendingDelete,
    });

final class $$ShoppingListsTableReferences
    extends
        BaseReferences<_$AppDatabase, $ShoppingListsTable, ShoppingListRow> {
  $$ShoppingListsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<$ShoppingItemsTable, List<ShoppingItemRow>>
  _shoppingItemsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.shoppingItems,
    aliasName: 'shopping_lists__id__shopping_items__list_id',
  );

  $$ShoppingItemsTableProcessedTableManager get shoppingItemsRefs {
    final manager = $$ShoppingItemsTableTableManager(
      $_db,
      $_db.shoppingItems,
    ).filter((f) => f.listId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_shoppingItemsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ShoppingListsTableFilterComposer
    extends Composer<_$AppDatabase, $ShoppingListsTable> {
  $$ShoppingListsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get acceptsNewItems => $composableBuilder(
    column: $table.acceptsNewItems,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get heldVersion => $composableBuilder(
    column: $table.heldVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get pendingDelete => $composableBuilder(
    column: $table.pendingDelete,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> shoppingItemsRefs(
    Expression<bool> Function($$ShoppingItemsTableFilterComposer f) f,
  ) {
    final $$ShoppingItemsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.shoppingItems,
      getReferencedColumn: (t) => t.listId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ShoppingItemsTableFilterComposer(
            $db: $db,
            $table: $db.shoppingItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ShoppingListsTableOrderingComposer
    extends Composer<_$AppDatabase, $ShoppingListsTable> {
  $$ShoppingListsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get acceptsNewItems => $composableBuilder(
    column: $table.acceptsNewItems,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get heldVersion => $composableBuilder(
    column: $table.heldVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get pendingDelete => $composableBuilder(
    column: $table.pendingDelete,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ShoppingListsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ShoppingListsTable> {
  $$ShoppingListsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get serverId =>
      $composableBuilder(column: $table.serverId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<bool> get acceptsNewItems => $composableBuilder(
    column: $table.acceptsNewItems,
    builder: (column) => column,
  );

  GeneratedColumn<int> get heldVersion => $composableBuilder(
    column: $table.heldVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<bool> get pendingDelete => $composableBuilder(
    column: $table.pendingDelete,
    builder: (column) => column,
  );

  Expression<T> shoppingItemsRefs<T extends Object>(
    Expression<T> Function($$ShoppingItemsTableAnnotationComposer a) f,
  ) {
    final $$ShoppingItemsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.shoppingItems,
      getReferencedColumn: (t) => t.listId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ShoppingItemsTableAnnotationComposer(
            $db: $db,
            $table: $db.shoppingItems,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ShoppingListsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ShoppingListsTable,
          ShoppingListRow,
          $$ShoppingListsTableFilterComposer,
          $$ShoppingListsTableOrderingComposer,
          $$ShoppingListsTableAnnotationComposer,
          $$ShoppingListsTableCreateCompanionBuilder,
          $$ShoppingListsTableUpdateCompanionBuilder,
          (ShoppingListRow, $$ShoppingListsTableReferences),
          ShoppingListRow,
          PrefetchHooks Function({bool shoppingItemsRefs})
        > {
  $$ShoppingListsTableTableManager(_$AppDatabase db, $ShoppingListsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ShoppingListsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ShoppingListsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ShoppingListsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> serverId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<bool> acceptsNewItems = const Value.absent(),
                Value<int?> heldVersion = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<bool> pendingDelete = const Value.absent(),
              }) => ShoppingListsCompanion(
                id: id,
                serverId: serverId,
                name: name,
                acceptsNewItems: acceptsNewItems,
                heldVersion: heldVersion,
                position: position,
                pendingDelete: pendingDelete,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> serverId = const Value.absent(),
                required String name,
                Value<bool> acceptsNewItems = const Value.absent(),
                Value<int?> heldVersion = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<bool> pendingDelete = const Value.absent(),
              }) => ShoppingListsCompanion.insert(
                id: id,
                serverId: serverId,
                name: name,
                acceptsNewItems: acceptsNewItems,
                heldVersion: heldVersion,
                position: position,
                pendingDelete: pendingDelete,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ShoppingListsTable, ShoppingListRow>(table),
                  $$ShoppingListsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({shoppingItemsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (shoppingItemsRefs) db.shoppingItems,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (shoppingItemsRefs)
                    await $_getPrefetchedDataByColumns<
                      ShoppingListRow,
                      $ShoppingListsTable,
                      ShoppingItemRow,
                      $ShoppingItemsTable
                    >(
                      currentTable: table,
                      referencedTable: $$ShoppingListsTableReferences
                          ._shoppingItemsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$ShoppingListsTableReferences(
                            db,
                            table,
                            p0,
                          ).shoppingItemsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'list_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$ShoppingListsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ShoppingListsTable,
      ShoppingListRow,
      $$ShoppingListsTableFilterComposer,
      $$ShoppingListsTableOrderingComposer,
      $$ShoppingListsTableAnnotationComposer,
      $$ShoppingListsTableCreateCompanionBuilder,
      $$ShoppingListsTableUpdateCompanionBuilder,
      (ShoppingListRow, $$ShoppingListsTableReferences),
      ShoppingListRow,
      PrefetchHooks Function({bool shoppingItemsRefs})
    >;
typedef $$ShoppingItemsTableCreateCompanionBuilder =
    ShoppingItemsCompanion Function({
      Value<int> id,
      Value<int?> serverId,
      required int listId,
      required String name,
      Value<String?> quantity,
      required String category,
      Value<bool> isChecked,
      Value<String?> notes,
      Value<String?> url,
      Value<int?> priceCents,
      Value<int?> estimatedPriceCents,
      Value<int?> storeId,
      Value<int?> plannedStoreId,
      Value<int> sortOrder,
      Value<bool> pendingDelete,
    });
typedef $$ShoppingItemsTableUpdateCompanionBuilder =
    ShoppingItemsCompanion Function({
      Value<int> id,
      Value<int?> serverId,
      Value<int> listId,
      Value<String> name,
      Value<String?> quantity,
      Value<String> category,
      Value<bool> isChecked,
      Value<String?> notes,
      Value<String?> url,
      Value<int?> priceCents,
      Value<int?> estimatedPriceCents,
      Value<int?> storeId,
      Value<int?> plannedStoreId,
      Value<int> sortOrder,
      Value<bool> pendingDelete,
    });

final class $$ShoppingItemsTableReferences
    extends
        BaseReferences<_$AppDatabase, $ShoppingItemsTable, ShoppingItemRow> {
  $$ShoppingItemsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ShoppingListsTable _listIdTable(_$AppDatabase db) => db.shoppingLists
      .createAlias('shopping_items__list_id__shopping_lists__id');

  $$ShoppingListsTableProcessedTableManager get listId {
    final $_column = $_itemColumn<int>('list_id')!;

    final manager = $$ShoppingListsTableTableManager(
      $_db,
      $_db.shoppingLists,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_listIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ShoppingItemsTableFilterComposer
    extends Composer<_$AppDatabase, $ShoppingItemsTable> {
  $$ShoppingItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get quantity => $composableBuilder(
    column: $table.quantity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isChecked => $composableBuilder(
    column: $table.isChecked,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get priceCents => $composableBuilder(
    column: $table.priceCents,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get estimatedPriceCents => $composableBuilder(
    column: $table.estimatedPriceCents,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get plannedStoreId => $composableBuilder(
    column: $table.plannedStoreId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get pendingDelete => $composableBuilder(
    column: $table.pendingDelete,
    builder: (column) => ColumnFilters(column),
  );

  $$ShoppingListsTableFilterComposer get listId {
    final $$ShoppingListsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.listId,
      referencedTable: $db.shoppingLists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ShoppingListsTableFilterComposer(
            $db: $db,
            $table: $db.shoppingLists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ShoppingItemsTableOrderingComposer
    extends Composer<_$AppDatabase, $ShoppingItemsTable> {
  $$ShoppingItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get quantity => $composableBuilder(
    column: $table.quantity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isChecked => $composableBuilder(
    column: $table.isChecked,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get url => $composableBuilder(
    column: $table.url,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get priceCents => $composableBuilder(
    column: $table.priceCents,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get estimatedPriceCents => $composableBuilder(
    column: $table.estimatedPriceCents,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get storeId => $composableBuilder(
    column: $table.storeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get plannedStoreId => $composableBuilder(
    column: $table.plannedStoreId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get pendingDelete => $composableBuilder(
    column: $table.pendingDelete,
    builder: (column) => ColumnOrderings(column),
  );

  $$ShoppingListsTableOrderingComposer get listId {
    final $$ShoppingListsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.listId,
      referencedTable: $db.shoppingLists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ShoppingListsTableOrderingComposer(
            $db: $db,
            $table: $db.shoppingLists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ShoppingItemsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ShoppingItemsTable> {
  $$ShoppingItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get serverId =>
      $composableBuilder(column: $table.serverId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get quantity =>
      $composableBuilder(column: $table.quantity, builder: (column) => column);

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<bool> get isChecked =>
      $composableBuilder(column: $table.isChecked, builder: (column) => column);

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<int> get priceCents => $composableBuilder(
    column: $table.priceCents,
    builder: (column) => column,
  );

  GeneratedColumn<int> get estimatedPriceCents => $composableBuilder(
    column: $table.estimatedPriceCents,
    builder: (column) => column,
  );

  GeneratedColumn<int> get storeId =>
      $composableBuilder(column: $table.storeId, builder: (column) => column);

  GeneratedColumn<int> get plannedStoreId => $composableBuilder(
    column: $table.plannedStoreId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<bool> get pendingDelete => $composableBuilder(
    column: $table.pendingDelete,
    builder: (column) => column,
  );

  $$ShoppingListsTableAnnotationComposer get listId {
    final $$ShoppingListsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.listId,
      referencedTable: $db.shoppingLists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ShoppingListsTableAnnotationComposer(
            $db: $db,
            $table: $db.shoppingLists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ShoppingItemsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ShoppingItemsTable,
          ShoppingItemRow,
          $$ShoppingItemsTableFilterComposer,
          $$ShoppingItemsTableOrderingComposer,
          $$ShoppingItemsTableAnnotationComposer,
          $$ShoppingItemsTableCreateCompanionBuilder,
          $$ShoppingItemsTableUpdateCompanionBuilder,
          (ShoppingItemRow, $$ShoppingItemsTableReferences),
          ShoppingItemRow,
          PrefetchHooks Function({bool listId})
        > {
  $$ShoppingItemsTableTableManager(_$AppDatabase db, $ShoppingItemsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ShoppingItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ShoppingItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ShoppingItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> serverId = const Value.absent(),
                Value<int> listId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> quantity = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<bool> isChecked = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                Value<String?> url = const Value.absent(),
                Value<int?> priceCents = const Value.absent(),
                Value<int?> estimatedPriceCents = const Value.absent(),
                Value<int?> storeId = const Value.absent(),
                Value<int?> plannedStoreId = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<bool> pendingDelete = const Value.absent(),
              }) => ShoppingItemsCompanion(
                id: id,
                serverId: serverId,
                listId: listId,
                name: name,
                quantity: quantity,
                category: category,
                isChecked: isChecked,
                notes: notes,
                url: url,
                priceCents: priceCents,
                estimatedPriceCents: estimatedPriceCents,
                storeId: storeId,
                plannedStoreId: plannedStoreId,
                sortOrder: sortOrder,
                pendingDelete: pendingDelete,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> serverId = const Value.absent(),
                required int listId,
                required String name,
                Value<String?> quantity = const Value.absent(),
                required String category,
                Value<bool> isChecked = const Value.absent(),
                Value<String?> notes = const Value.absent(),
                Value<String?> url = const Value.absent(),
                Value<int?> priceCents = const Value.absent(),
                Value<int?> estimatedPriceCents = const Value.absent(),
                Value<int?> storeId = const Value.absent(),
                Value<int?> plannedStoreId = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<bool> pendingDelete = const Value.absent(),
              }) => ShoppingItemsCompanion.insert(
                id: id,
                serverId: serverId,
                listId: listId,
                name: name,
                quantity: quantity,
                category: category,
                isChecked: isChecked,
                notes: notes,
                url: url,
                priceCents: priceCents,
                estimatedPriceCents: estimatedPriceCents,
                storeId: storeId,
                plannedStoreId: plannedStoreId,
                sortOrder: sortOrder,
                pendingDelete: pendingDelete,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ShoppingItemsTable, ShoppingItemRow>(table),
                  $$ShoppingItemsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({listId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (listId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.listId,
                        referencedTable: $$ShoppingItemsTableReferences
                            ._listIdTable(db),
                        referencedColumn: $$ShoppingItemsTableReferences
                            ._listIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ShoppingItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ShoppingItemsTable,
      ShoppingItemRow,
      $$ShoppingItemsTableFilterComposer,
      $$ShoppingItemsTableOrderingComposer,
      $$ShoppingItemsTableAnnotationComposer,
      $$ShoppingItemsTableCreateCompanionBuilder,
      $$ShoppingItemsTableUpdateCompanionBuilder,
      (ShoppingItemRow, $$ShoppingItemsTableReferences),
      ShoppingItemRow,
      PrefetchHooks Function({bool listId})
    >;
typedef $$ShoppingCategoriesTableCreateCompanionBuilder =
    ShoppingCategoriesCompanion Function({
      Value<int> id,
      required String name,
      required String icon,
      required int sortOrder,
    });
typedef $$ShoppingCategoriesTableUpdateCompanionBuilder =
    ShoppingCategoriesCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<String> icon,
      Value<int> sortOrder,
    });

class $$ShoppingCategoriesTableFilterComposer
    extends Composer<_$AppDatabase, $ShoppingCategoriesTable> {
  $$ShoppingCategoriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ShoppingCategoriesTableOrderingComposer
    extends Composer<_$AppDatabase, $ShoppingCategoriesTable> {
  $$ShoppingCategoriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ShoppingCategoriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ShoppingCategoriesTable> {
  $$ShoppingCategoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get icon =>
      $composableBuilder(column: $table.icon, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);
}

class $$ShoppingCategoriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ShoppingCategoriesTable,
          ShoppingCategoryRow,
          $$ShoppingCategoriesTableFilterComposer,
          $$ShoppingCategoriesTableOrderingComposer,
          $$ShoppingCategoriesTableAnnotationComposer,
          $$ShoppingCategoriesTableCreateCompanionBuilder,
          $$ShoppingCategoriesTableUpdateCompanionBuilder,
          (
            ShoppingCategoryRow,
            BaseReferences<
              _$AppDatabase,
              $ShoppingCategoriesTable,
              ShoppingCategoryRow
            >,
          ),
          ShoppingCategoryRow,
          PrefetchHooks Function()
        > {
  $$ShoppingCategoriesTableTableManager(
    _$AppDatabase db,
    $ShoppingCategoriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ShoppingCategoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ShoppingCategoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ShoppingCategoriesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> icon = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
              }) => ShoppingCategoriesCompanion(
                id: id,
                name: name,
                icon: icon,
                sortOrder: sortOrder,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                required String icon,
                required int sortOrder,
              }) => ShoppingCategoriesCompanion.insert(
                id: id,
                name: name,
                icon: icon,
                sortOrder: sortOrder,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ShoppingCategoriesTable, ShoppingCategoryRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $ShoppingCategoriesTable,
                    ShoppingCategoryRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ShoppingCategoriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ShoppingCategoriesTable,
      ShoppingCategoryRow,
      $$ShoppingCategoriesTableFilterComposer,
      $$ShoppingCategoriesTableOrderingComposer,
      $$ShoppingCategoriesTableAnnotationComposer,
      $$ShoppingCategoriesTableCreateCompanionBuilder,
      $$ShoppingCategoriesTableUpdateCompanionBuilder,
      (
        ShoppingCategoryRow,
        BaseReferences<
          _$AppDatabase,
          $ShoppingCategoriesTable,
          ShoppingCategoryRow
        >,
      ),
      ShoppingCategoryRow,
      PrefetchHooks Function()
    >;
typedef $$ShoppingStoresTableCreateCompanionBuilder =
    ShoppingStoresCompanion Function({Value<int> id, required String name});
typedef $$ShoppingStoresTableUpdateCompanionBuilder =
    ShoppingStoresCompanion Function({Value<int> id, Value<String> name});

class $$ShoppingStoresTableFilterComposer
    extends Composer<_$AppDatabase, $ShoppingStoresTable> {
  $$ShoppingStoresTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ShoppingStoresTableOrderingComposer
    extends Composer<_$AppDatabase, $ShoppingStoresTable> {
  $$ShoppingStoresTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ShoppingStoresTableAnnotationComposer
    extends Composer<_$AppDatabase, $ShoppingStoresTable> {
  $$ShoppingStoresTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);
}

class $$ShoppingStoresTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ShoppingStoresTable,
          ShoppingStoreRow,
          $$ShoppingStoresTableFilterComposer,
          $$ShoppingStoresTableOrderingComposer,
          $$ShoppingStoresTableAnnotationComposer,
          $$ShoppingStoresTableCreateCompanionBuilder,
          $$ShoppingStoresTableUpdateCompanionBuilder,
          (
            ShoppingStoreRow,
            BaseReferences<
              _$AppDatabase,
              $ShoppingStoresTable,
              ShoppingStoreRow
            >,
          ),
          ShoppingStoreRow,
          PrefetchHooks Function()
        > {
  $$ShoppingStoresTableTableManager(
    _$AppDatabase db,
    $ShoppingStoresTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ShoppingStoresTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ShoppingStoresTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ShoppingStoresTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> name = const Value.absent(),
          }) => ShoppingStoresCompanion(id: id, name: name),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String name,
          }) => ShoppingStoresCompanion.insert(id: id, name: name),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ShoppingStoresTable, ShoppingStoreRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ShoppingStoresTable,
                    ShoppingStoreRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ShoppingStoresTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ShoppingStoresTable,
      ShoppingStoreRow,
      $$ShoppingStoresTableFilterComposer,
      $$ShoppingStoresTableOrderingComposer,
      $$ShoppingStoresTableAnnotationComposer,
      $$ShoppingStoresTableCreateCompanionBuilder,
      $$ShoppingStoresTableUpdateCompanionBuilder,
      (
        ShoppingStoreRow,
        BaseReferences<_$AppDatabase, $ShoppingStoresTable, ShoppingStoreRow>,
      ),
      ShoppingStoreRow,
      PrefetchHooks Function()
    >;
typedef $$TasksTableCreateCompanionBuilder = TasksCompanion Function({
  Value<int> id,
  Value<int?> serverId,
  Value<int?> parentId,
  required String title,
  Value<String?> description,
  Value<String> category,
  Value<String> priority,
  Value<String> status,
  Value<String?> startDate,
  Value<String?> dueDate,
  Value<String?> dueTime,
  Value<String> assigneeIds,
  Value<int?> createdBy,
  Value<bool> isRecurring,
  Value<String?> recurrenceRule,
  Value<bool> recurrenceFromCompletion,
  Value<String?> rotationMode,
  Value<String> rotationPool,
  Value<int?> rotationNextUser,
  Value<int> points,
  Value<String> visibility,
  Value<bool> locked,
  Value<bool> countdown,
  Value<bool?> hasReminder,
  Value<int?> sortOrder,
  Value<String> tags,
  Value<String?> syncTarget,
  Value<int?> syncedListId,
  Value<String?> syncedListName,
  Value<String?> syncedListAccount,
  Value<bool> isRoutine,
  Value<String?> lastDoneAt,
  Value<String?> lastDoneBy,
  Value<String> externalSource,
  Value<String?> createdAt,
  Value<bool> pendingDelete,
});
typedef $$TasksTableUpdateCompanionBuilder = TasksCompanion Function({
  Value<int> id,
  Value<int?> serverId,
  Value<int?> parentId,
  Value<String> title,
  Value<String?> description,
  Value<String> category,
  Value<String> priority,
  Value<String> status,
  Value<String?> startDate,
  Value<String?> dueDate,
  Value<String?> dueTime,
  Value<String> assigneeIds,
  Value<int?> createdBy,
  Value<bool> isRecurring,
  Value<String?> recurrenceRule,
  Value<bool> recurrenceFromCompletion,
  Value<String?> rotationMode,
  Value<String> rotationPool,
  Value<int?> rotationNextUser,
  Value<int> points,
  Value<String> visibility,
  Value<bool> locked,
  Value<bool> countdown,
  Value<bool?> hasReminder,
  Value<int?> sortOrder,
  Value<String> tags,
  Value<String?> syncTarget,
  Value<int?> syncedListId,
  Value<String?> syncedListName,
  Value<String?> syncedListAccount,
  Value<bool> isRoutine,
  Value<String?> lastDoneAt,
  Value<String?> lastDoneBy,
  Value<String> externalSource,
  Value<String?> createdAt,
  Value<bool> pendingDelete,
});

final class $$TasksTableReferences
    extends BaseReferences<_$AppDatabase, $TasksTable, TaskRow> {
  $$TasksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $TasksTable _parentIdTable(_$AppDatabase db) =>
      db.tasks.createAlias('tasks__parent_id__tasks__id');

  $$TasksTableProcessedTableManager? get parentId {
    final $_column = $_itemColumn<int>('parent_id');
    if ($_column == null) return null;
    final manager = $$TasksTableTableManager(
      $_db,
      $_db.tasks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_parentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$TaskRemindersTable, List<TaskReminderRow>>
  _taskRemindersRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.taskReminders,
    aliasName: 'tasks__id__task_reminders__task_id',
  );

  $$TaskRemindersTableProcessedTableManager get taskRemindersRefs {
    final manager = $$TaskRemindersTableTableManager(
      $_db,
      $_db.taskReminders,
    ).filter((f) => f.taskId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_taskRemindersRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$TasksTableFilterComposer extends Composer<_$AppDatabase, $TasksTable> {
  $$TasksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get priority => $composableBuilder(
    column: $table.priority,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get startDate => $composableBuilder(
    column: $table.startDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dueDate => $composableBuilder(
    column: $table.dueDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dueTime => $composableBuilder(
    column: $table.dueTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get assigneeIds => $composableBuilder(
    column: $table.assigneeIds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isRecurring => $composableBuilder(
    column: $table.isRecurring,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recurrenceRule => $composableBuilder(
    column: $table.recurrenceRule,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get recurrenceFromCompletion => $composableBuilder(
    column: $table.recurrenceFromCompletion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rotationMode => $composableBuilder(
    column: $table.rotationMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rotationPool => $composableBuilder(
    column: $table.rotationPool,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get rotationNextUser => $composableBuilder(
    column: $table.rotationNextUser,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get points => $composableBuilder(
    column: $table.points,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get visibility => $composableBuilder(
    column: $table.visibility,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get locked => $composableBuilder(
    column: $table.locked,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get countdown => $composableBuilder(
    column: $table.countdown,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hasReminder => $composableBuilder(
    column: $table.hasReminder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncTarget => $composableBuilder(
    column: $table.syncTarget,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get syncedListId => $composableBuilder(
    column: $table.syncedListId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncedListName => $composableBuilder(
    column: $table.syncedListName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncedListAccount => $composableBuilder(
    column: $table.syncedListAccount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isRoutine => $composableBuilder(
    column: $table.isRoutine,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastDoneAt => $composableBuilder(
    column: $table.lastDoneAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastDoneBy => $composableBuilder(
    column: $table.lastDoneBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get externalSource => $composableBuilder(
    column: $table.externalSource,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get pendingDelete => $composableBuilder(
    column: $table.pendingDelete,
    builder: (column) => ColumnFilters(column),
  );

  $$TasksTableFilterComposer get parentId {
    final $$TasksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableFilterComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> taskRemindersRefs(
    Expression<bool> Function($$TaskRemindersTableFilterComposer f) f,
  ) {
    final $$TaskRemindersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.taskReminders,
      getReferencedColumn: (t) => t.taskId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TaskRemindersTableFilterComposer(
            $db: $db,
            $table: $db.taskReminders,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TasksTableOrderingComposer
    extends Composer<_$AppDatabase, $TasksTable> {
  $$TasksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get serverId => $composableBuilder(
    column: $table.serverId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get priority => $composableBuilder(
    column: $table.priority,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get startDate => $composableBuilder(
    column: $table.startDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dueDate => $composableBuilder(
    column: $table.dueDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dueTime => $composableBuilder(
    column: $table.dueTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get assigneeIds => $composableBuilder(
    column: $table.assigneeIds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isRecurring => $composableBuilder(
    column: $table.isRecurring,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recurrenceRule => $composableBuilder(
    column: $table.recurrenceRule,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get recurrenceFromCompletion => $composableBuilder(
    column: $table.recurrenceFromCompletion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rotationMode => $composableBuilder(
    column: $table.rotationMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rotationPool => $composableBuilder(
    column: $table.rotationPool,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get rotationNextUser => $composableBuilder(
    column: $table.rotationNextUser,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get points => $composableBuilder(
    column: $table.points,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get visibility => $composableBuilder(
    column: $table.visibility,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get locked => $composableBuilder(
    column: $table.locked,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get countdown => $composableBuilder(
    column: $table.countdown,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hasReminder => $composableBuilder(
    column: $table.hasReminder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncTarget => $composableBuilder(
    column: $table.syncTarget,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get syncedListId => $composableBuilder(
    column: $table.syncedListId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncedListName => $composableBuilder(
    column: $table.syncedListName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncedListAccount => $composableBuilder(
    column: $table.syncedListAccount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isRoutine => $composableBuilder(
    column: $table.isRoutine,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastDoneAt => $composableBuilder(
    column: $table.lastDoneAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastDoneBy => $composableBuilder(
    column: $table.lastDoneBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get externalSource => $composableBuilder(
    column: $table.externalSource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get pendingDelete => $composableBuilder(
    column: $table.pendingDelete,
    builder: (column) => ColumnOrderings(column),
  );

  $$TasksTableOrderingComposer get parentId {
    final $$TasksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableOrderingComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TasksTableAnnotationComposer
    extends Composer<_$AppDatabase, $TasksTable> {
  $$TasksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get serverId =>
      $composableBuilder(column: $table.serverId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<String> get priority =>
      $composableBuilder(column: $table.priority, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get startDate =>
      $composableBuilder(column: $table.startDate, builder: (column) => column);

  GeneratedColumn<String> get dueDate =>
      $composableBuilder(column: $table.dueDate, builder: (column) => column);

  GeneratedColumn<String> get dueTime =>
      $composableBuilder(column: $table.dueTime, builder: (column) => column);

  GeneratedColumn<String> get assigneeIds => $composableBuilder(
    column: $table.assigneeIds,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<bool> get isRecurring => $composableBuilder(
    column: $table.isRecurring,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recurrenceRule => $composableBuilder(
    column: $table.recurrenceRule,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get recurrenceFromCompletion => $composableBuilder(
    column: $table.recurrenceFromCompletion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get rotationMode => $composableBuilder(
    column: $table.rotationMode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get rotationPool => $composableBuilder(
    column: $table.rotationPool,
    builder: (column) => column,
  );

  GeneratedColumn<int> get rotationNextUser => $composableBuilder(
    column: $table.rotationNextUser,
    builder: (column) => column,
  );

  GeneratedColumn<int> get points =>
      $composableBuilder(column: $table.points, builder: (column) => column);

  GeneratedColumn<String> get visibility => $composableBuilder(
    column: $table.visibility,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get locked =>
      $composableBuilder(column: $table.locked, builder: (column) => column);

  GeneratedColumn<bool> get countdown =>
      $composableBuilder(column: $table.countdown, builder: (column) => column);

  GeneratedColumn<bool> get hasReminder => $composableBuilder(
    column: $table.hasReminder,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumn<String> get syncTarget => $composableBuilder(
    column: $table.syncTarget,
    builder: (column) => column,
  );

  GeneratedColumn<int> get syncedListId => $composableBuilder(
    column: $table.syncedListId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get syncedListName => $composableBuilder(
    column: $table.syncedListName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get syncedListAccount => $composableBuilder(
    column: $table.syncedListAccount,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isRoutine =>
      $composableBuilder(column: $table.isRoutine, builder: (column) => column);

  GeneratedColumn<String> get lastDoneAt => $composableBuilder(
    column: $table.lastDoneAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastDoneBy => $composableBuilder(
    column: $table.lastDoneBy,
    builder: (column) => column,
  );

  GeneratedColumn<String> get externalSource => $composableBuilder(
    column: $table.externalSource,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<bool> get pendingDelete => $composableBuilder(
    column: $table.pendingDelete,
    builder: (column) => column,
  );

  $$TasksTableAnnotationComposer get parentId {
    final $$TasksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.parentId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableAnnotationComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> taskRemindersRefs<T extends Object>(
    Expression<T> Function($$TaskRemindersTableAnnotationComposer a) f,
  ) {
    final $$TaskRemindersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.taskReminders,
      getReferencedColumn: (t) => t.taskId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TaskRemindersTableAnnotationComposer(
            $db: $db,
            $table: $db.taskReminders,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$TasksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TasksTable,
          TaskRow,
          $$TasksTableFilterComposer,
          $$TasksTableOrderingComposer,
          $$TasksTableAnnotationComposer,
          $$TasksTableCreateCompanionBuilder,
          $$TasksTableUpdateCompanionBuilder,
          (TaskRow, $$TasksTableReferences),
          TaskRow,
          PrefetchHooks Function({bool parentId, bool taskRemindersRefs})
        > {
  $$TasksTableTableManager(_$AppDatabase db, $TasksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TasksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TasksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TasksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> serverId = const Value.absent(),
                Value<int?> parentId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<String> priority = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> startDate = const Value.absent(),
                Value<String?> dueDate = const Value.absent(),
                Value<String?> dueTime = const Value.absent(),
                Value<String> assigneeIds = const Value.absent(),
                Value<int?> createdBy = const Value.absent(),
                Value<bool> isRecurring = const Value.absent(),
                Value<String?> recurrenceRule = const Value.absent(),
                Value<bool> recurrenceFromCompletion = const Value.absent(),
                Value<String?> rotationMode = const Value.absent(),
                Value<String> rotationPool = const Value.absent(),
                Value<int?> rotationNextUser = const Value.absent(),
                Value<int> points = const Value.absent(),
                Value<String> visibility = const Value.absent(),
                Value<bool> locked = const Value.absent(),
                Value<bool> countdown = const Value.absent(),
                Value<bool?> hasReminder = const Value.absent(),
                Value<int?> sortOrder = const Value.absent(),
                Value<String> tags = const Value.absent(),
                Value<String?> syncTarget = const Value.absent(),
                Value<int?> syncedListId = const Value.absent(),
                Value<String?> syncedListName = const Value.absent(),
                Value<String?> syncedListAccount = const Value.absent(),
                Value<bool> isRoutine = const Value.absent(),
                Value<String?> lastDoneAt = const Value.absent(),
                Value<String?> lastDoneBy = const Value.absent(),
                Value<String> externalSource = const Value.absent(),
                Value<String?> createdAt = const Value.absent(),
                Value<bool> pendingDelete = const Value.absent(),
              }) => TasksCompanion(
                id: id,
                serverId: serverId,
                parentId: parentId,
                title: title,
                description: description,
                category: category,
                priority: priority,
                status: status,
                startDate: startDate,
                dueDate: dueDate,
                dueTime: dueTime,
                assigneeIds: assigneeIds,
                createdBy: createdBy,
                isRecurring: isRecurring,
                recurrenceRule: recurrenceRule,
                recurrenceFromCompletion: recurrenceFromCompletion,
                rotationMode: rotationMode,
                rotationPool: rotationPool,
                rotationNextUser: rotationNextUser,
                points: points,
                visibility: visibility,
                locked: locked,
                countdown: countdown,
                hasReminder: hasReminder,
                sortOrder: sortOrder,
                tags: tags,
                syncTarget: syncTarget,
                syncedListId: syncedListId,
                syncedListName: syncedListName,
                syncedListAccount: syncedListAccount,
                isRoutine: isRoutine,
                lastDoneAt: lastDoneAt,
                lastDoneBy: lastDoneBy,
                externalSource: externalSource,
                createdAt: createdAt,
                pendingDelete: pendingDelete,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> serverId = const Value.absent(),
                Value<int?> parentId = const Value.absent(),
                required String title,
                Value<String?> description = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<String> priority = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> startDate = const Value.absent(),
                Value<String?> dueDate = const Value.absent(),
                Value<String?> dueTime = const Value.absent(),
                Value<String> assigneeIds = const Value.absent(),
                Value<int?> createdBy = const Value.absent(),
                Value<bool> isRecurring = const Value.absent(),
                Value<String?> recurrenceRule = const Value.absent(),
                Value<bool> recurrenceFromCompletion = const Value.absent(),
                Value<String?> rotationMode = const Value.absent(),
                Value<String> rotationPool = const Value.absent(),
                Value<int?> rotationNextUser = const Value.absent(),
                Value<int> points = const Value.absent(),
                Value<String> visibility = const Value.absent(),
                Value<bool> locked = const Value.absent(),
                Value<bool> countdown = const Value.absent(),
                Value<bool?> hasReminder = const Value.absent(),
                Value<int?> sortOrder = const Value.absent(),
                Value<String> tags = const Value.absent(),
                Value<String?> syncTarget = const Value.absent(),
                Value<int?> syncedListId = const Value.absent(),
                Value<String?> syncedListName = const Value.absent(),
                Value<String?> syncedListAccount = const Value.absent(),
                Value<bool> isRoutine = const Value.absent(),
                Value<String?> lastDoneAt = const Value.absent(),
                Value<String?> lastDoneBy = const Value.absent(),
                Value<String> externalSource = const Value.absent(),
                Value<String?> createdAt = const Value.absent(),
                Value<bool> pendingDelete = const Value.absent(),
              }) => TasksCompanion.insert(
                id: id,
                serverId: serverId,
                parentId: parentId,
                title: title,
                description: description,
                category: category,
                priority: priority,
                status: status,
                startDate: startDate,
                dueDate: dueDate,
                dueTime: dueTime,
                assigneeIds: assigneeIds,
                createdBy: createdBy,
                isRecurring: isRecurring,
                recurrenceRule: recurrenceRule,
                recurrenceFromCompletion: recurrenceFromCompletion,
                rotationMode: rotationMode,
                rotationPool: rotationPool,
                rotationNextUser: rotationNextUser,
                points: points,
                visibility: visibility,
                locked: locked,
                countdown: countdown,
                hasReminder: hasReminder,
                sortOrder: sortOrder,
                tags: tags,
                syncTarget: syncTarget,
                syncedListId: syncedListId,
                syncedListName: syncedListName,
                syncedListAccount: syncedListAccount,
                isRoutine: isRoutine,
                lastDoneAt: lastDoneAt,
                lastDoneBy: lastDoneBy,
                externalSource: externalSource,
                createdAt: createdAt,
                pendingDelete: pendingDelete,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TasksTable, TaskRow>(table),
                  $$TasksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({parentId = false, taskRemindersRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (taskRemindersRefs) db.taskReminders,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (parentId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.parentId,
                            referencedTable: $$TasksTableReferences
                                ._parentIdTable(db),
                            referencedColumn: $$TasksTableReferences
                                ._parentIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (taskRemindersRefs)
                        await $_getPrefetchedDataByColumns<
                          TaskRow,
                          $TasksTable,
                          TaskReminderRow,
                          $TaskRemindersTable
                        >(
                          currentTable: table,
                          referencedTable: $$TasksTableReferences
                              ._taskRemindersRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$TasksTableReferences(
                                db,
                                table,
                                p0,
                              ).taskRemindersRefs,
                          currentColumn: 'id',
                          referencedColumn: 'task_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$TasksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TasksTable,
      TaskRow,
      $$TasksTableFilterComposer,
      $$TasksTableOrderingComposer,
      $$TasksTableAnnotationComposer,
      $$TasksTableCreateCompanionBuilder,
      $$TasksTableUpdateCompanionBuilder,
      (TaskRow, $$TasksTableReferences),
      TaskRow,
      PrefetchHooks Function({bool parentId, bool taskRemindersRefs})
    >;
typedef $$TaskCategoriesTableCreateCompanionBuilder =
    TaskCategoriesCompanion Function({
      required String key,
      Value<String?> name,
      Value<String?> labelKey,
      required int sortOrder,
      Value<int> rowid,
    });
typedef $$TaskCategoriesTableUpdateCompanionBuilder =
    TaskCategoriesCompanion Function({
      Value<String> key,
      Value<String?> name,
      Value<String?> labelKey,
      Value<int> sortOrder,
      Value<int> rowid,
    });

class $$TaskCategoriesTableFilterComposer
    extends Composer<_$AppDatabase, $TaskCategoriesTable> {
  $$TaskCategoriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get labelKey => $composableBuilder(
    column: $table.labelKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TaskCategoriesTableOrderingComposer
    extends Composer<_$AppDatabase, $TaskCategoriesTable> {
  $$TaskCategoriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get labelKey => $composableBuilder(
    column: $table.labelKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TaskCategoriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $TaskCategoriesTable> {
  $$TaskCategoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get labelKey =>
      $composableBuilder(column: $table.labelKey, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);
}

class $$TaskCategoriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TaskCategoriesTable,
          TaskCategoryRow,
          $$TaskCategoriesTableFilterComposer,
          $$TaskCategoriesTableOrderingComposer,
          $$TaskCategoriesTableAnnotationComposer,
          $$TaskCategoriesTableCreateCompanionBuilder,
          $$TaskCategoriesTableUpdateCompanionBuilder,
          (
            TaskCategoryRow,
            BaseReferences<
              _$AppDatabase,
              $TaskCategoriesTable,
              TaskCategoryRow
            >,
          ),
          TaskCategoryRow,
          PrefetchHooks Function()
        > {
  $$TaskCategoriesTableTableManager(
    _$AppDatabase db,
    $TaskCategoriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TaskCategoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TaskCategoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TaskCategoriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String?> name = const Value.absent(),
                Value<String?> labelKey = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TaskCategoriesCompanion(
                key: key,
                name: name,
                labelKey: labelKey,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                Value<String?> name = const Value.absent(),
                Value<String?> labelKey = const Value.absent(),
                required int sortOrder,
                Value<int> rowid = const Value.absent(),
              }) => TaskCategoriesCompanion.insert(
                key: key,
                name: name,
                labelKey: labelKey,
                sortOrder: sortOrder,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TaskCategoriesTable, TaskCategoryRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $TaskCategoriesTable,
                    TaskCategoryRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$TaskCategoriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TaskCategoriesTable,
      TaskCategoryRow,
      $$TaskCategoriesTableFilterComposer,
      $$TaskCategoriesTableOrderingComposer,
      $$TaskCategoriesTableAnnotationComposer,
      $$TaskCategoriesTableCreateCompanionBuilder,
      $$TaskCategoriesTableUpdateCompanionBuilder,
      (
        TaskCategoryRow,
        BaseReferences<_$AppDatabase, $TaskCategoriesTable, TaskCategoryRow>,
      ),
      TaskCategoryRow,
      PrefetchHooks Function()
    >;
typedef $$MembersTableCreateCompanionBuilder = MembersCompanion Function({
  Value<int> id,
  required String displayName,
  required String avatarColor,
  Value<int?> sortOrder,
});
typedef $$MembersTableUpdateCompanionBuilder = MembersCompanion Function({
  Value<int> id,
  Value<String> displayName,
  Value<String> avatarColor,
  Value<int?> sortOrder,
});

class $$MembersTableFilterComposer
    extends Composer<_$AppDatabase, $MembersTable> {
  $$MembersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get avatarColor => $composableBuilder(
    column: $table.avatarColor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MembersTableOrderingComposer
    extends Composer<_$AppDatabase, $MembersTable> {
  $$MembersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get avatarColor => $composableBuilder(
    column: $table.avatarColor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MembersTableAnnotationComposer
    extends Composer<_$AppDatabase, $MembersTable> {
  $$MembersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get avatarColor => $composableBuilder(
    column: $table.avatarColor,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);
}

class $$MembersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MembersTable,
          MemberRow,
          $$MembersTableFilterComposer,
          $$MembersTableOrderingComposer,
          $$MembersTableAnnotationComposer,
          $$MembersTableCreateCompanionBuilder,
          $$MembersTableUpdateCompanionBuilder,
          (MemberRow, BaseReferences<_$AppDatabase, $MembersTable, MemberRow>),
          MemberRow,
          PrefetchHooks Function()
        > {
  $$MembersTableTableManager(_$AppDatabase db, $MembersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MembersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MembersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MembersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> displayName = const Value.absent(),
                Value<String> avatarColor = const Value.absent(),
                Value<int?> sortOrder = const Value.absent(),
              }) => MembersCompanion(
                id: id,
                displayName: displayName,
                avatarColor: avatarColor,
                sortOrder: sortOrder,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String displayName,
                required String avatarColor,
                Value<int?> sortOrder = const Value.absent(),
              }) => MembersCompanion.insert(
                id: id,
                displayName: displayName,
                avatarColor: avatarColor,
                sortOrder: sortOrder,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MembersTable, MemberRow>(table),
                  BaseReferences<_$AppDatabase, $MembersTable, MemberRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MembersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MembersTable,
      MemberRow,
      $$MembersTableFilterComposer,
      $$MembersTableOrderingComposer,
      $$MembersTableAnnotationComposer,
      $$MembersTableCreateCompanionBuilder,
      $$MembersTableUpdateCompanionBuilder,
      (MemberRow, BaseReferences<_$AppDatabase, $MembersTable, MemberRow>),
      MemberRow,
      PrefetchHooks Function()
    >;
typedef $$OutboxTableCreateCompanionBuilder = OutboxCompanion Function({
  Value<int> id,
  required String entity,
  required int localId,
  required String op,
  Value<String> payload,
  Value<int> attempts,
  Value<DateTime> createdAt,
  Value<DateTime?> sendingSince,
});
typedef $$OutboxTableUpdateCompanionBuilder = OutboxCompanion Function({
  Value<int> id,
  Value<String> entity,
  Value<int> localId,
  Value<String> op,
  Value<String> payload,
  Value<int> attempts,
  Value<DateTime> createdAt,
  Value<DateTime?> sendingSince,
});

class $$OutboxTableFilterComposer
    extends Composer<_$AppDatabase, $OutboxTable> {
  $$OutboxTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entity => $composableBuilder(
    column: $table.entity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get localId => $composableBuilder(
    column: $table.localId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get op => $composableBuilder(
    column: $table.op,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get sendingSince => $composableBuilder(
    column: $table.sendingSince,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OutboxTableOrderingComposer
    extends Composer<_$AppDatabase, $OutboxTable> {
  $$OutboxTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entity => $composableBuilder(
    column: $table.entity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get localId => $composableBuilder(
    column: $table.localId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get op => $composableBuilder(
    column: $table.op,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payload => $composableBuilder(
    column: $table.payload,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get sendingSince => $composableBuilder(
    column: $table.sendingSince,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OutboxTableAnnotationComposer
    extends Composer<_$AppDatabase, $OutboxTable> {
  $$OutboxTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get entity =>
      $composableBuilder(column: $table.entity, builder: (column) => column);

  GeneratedColumn<int> get localId =>
      $composableBuilder(column: $table.localId, builder: (column) => column);

  GeneratedColumn<String> get op =>
      $composableBuilder(column: $table.op, builder: (column) => column);

  GeneratedColumn<String> get payload =>
      $composableBuilder(column: $table.payload, builder: (column) => column);

  GeneratedColumn<int> get attempts =>
      $composableBuilder(column: $table.attempts, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get sendingSince => $composableBuilder(
    column: $table.sendingSince,
    builder: (column) => column,
  );
}

class $$OutboxTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $OutboxTable,
          OutboxRow,
          $$OutboxTableFilterComposer,
          $$OutboxTableOrderingComposer,
          $$OutboxTableAnnotationComposer,
          $$OutboxTableCreateCompanionBuilder,
          $$OutboxTableUpdateCompanionBuilder,
          (OutboxRow, BaseReferences<_$AppDatabase, $OutboxTable, OutboxRow>),
          OutboxRow,
          PrefetchHooks Function()
        > {
  $$OutboxTableTableManager(_$AppDatabase db, $OutboxTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OutboxTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$OutboxTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$OutboxTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> entity = const Value.absent(),
                Value<int> localId = const Value.absent(),
                Value<String> op = const Value.absent(),
                Value<String> payload = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime?> sendingSince = const Value.absent(),
              }) => OutboxCompanion(
                id: id,
                entity: entity,
                localId: localId,
                op: op,
                payload: payload,
                attempts: attempts,
                createdAt: createdAt,
                sendingSince: sendingSince,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String entity,
                required int localId,
                required String op,
                Value<String> payload = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime?> sendingSince = const Value.absent(),
              }) => OutboxCompanion.insert(
                id: id,
                entity: entity,
                localId: localId,
                op: op,
                payload: payload,
                attempts: attempts,
                createdAt: createdAt,
                sendingSince: sendingSince,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$OutboxTable, OutboxRow>(table),
                  BaseReferences<_$AppDatabase, $OutboxTable, OutboxRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OutboxTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $OutboxTable,
      OutboxRow,
      $$OutboxTableFilterComposer,
      $$OutboxTableOrderingComposer,
      $$OutboxTableAnnotationComposer,
      $$OutboxTableCreateCompanionBuilder,
      $$OutboxTableUpdateCompanionBuilder,
      (OutboxRow, BaseReferences<_$AppDatabase, $OutboxTable, OutboxRow>),
      OutboxRow,
      PrefetchHooks Function()
    >;
typedef $$SyncIssuesTableCreateCompanionBuilder = SyncIssuesCompanion Function({
  Value<int> id,
  required String entity,
  required String op,
  required String subject,
  Value<String?> reason,
  Value<DateTime> createdAt,
});
typedef $$SyncIssuesTableUpdateCompanionBuilder = SyncIssuesCompanion Function({
  Value<int> id,
  Value<String> entity,
  Value<String> op,
  Value<String> subject,
  Value<String?> reason,
  Value<DateTime> createdAt,
});

class $$SyncIssuesTableFilterComposer
    extends Composer<_$AppDatabase, $SyncIssuesTable> {
  $$SyncIssuesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entity => $composableBuilder(
    column: $table.entity,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get op => $composableBuilder(
    column: $table.op,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subject => $composableBuilder(
    column: $table.subject,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncIssuesTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncIssuesTable> {
  $$SyncIssuesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entity => $composableBuilder(
    column: $table.entity,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get op => $composableBuilder(
    column: $table.op,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subject => $composableBuilder(
    column: $table.subject,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncIssuesTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncIssuesTable> {
  $$SyncIssuesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get entity =>
      $composableBuilder(column: $table.entity, builder: (column) => column);

  GeneratedColumn<String> get op =>
      $composableBuilder(column: $table.op, builder: (column) => column);

  GeneratedColumn<String> get subject =>
      $composableBuilder(column: $table.subject, builder: (column) => column);

  GeneratedColumn<String> get reason =>
      $composableBuilder(column: $table.reason, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$SyncIssuesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncIssuesTable,
          SyncIssueRow,
          $$SyncIssuesTableFilterComposer,
          $$SyncIssuesTableOrderingComposer,
          $$SyncIssuesTableAnnotationComposer,
          $$SyncIssuesTableCreateCompanionBuilder,
          $$SyncIssuesTableUpdateCompanionBuilder,
          (
            SyncIssueRow,
            BaseReferences<_$AppDatabase, $SyncIssuesTable, SyncIssueRow>,
          ),
          SyncIssueRow,
          PrefetchHooks Function()
        > {
  $$SyncIssuesTableTableManager(_$AppDatabase db, $SyncIssuesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncIssuesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncIssuesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncIssuesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> entity = const Value.absent(),
                Value<String> op = const Value.absent(),
                Value<String> subject = const Value.absent(),
                Value<String?> reason = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
              }) => SyncIssuesCompanion(
                id: id,
                entity: entity,
                op: op,
                subject: subject,
                reason: reason,
                createdAt: createdAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String entity,
                required String op,
                required String subject,
                Value<String?> reason = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
              }) => SyncIssuesCompanion.insert(
                id: id,
                entity: entity,
                op: op,
                subject: subject,
                reason: reason,
                createdAt: createdAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncIssuesTable, SyncIssueRow>(table),
                  BaseReferences<_$AppDatabase, $SyncIssuesTable, SyncIssueRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncIssuesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncIssuesTable,
      SyncIssueRow,
      $$SyncIssuesTableFilterComposer,
      $$SyncIssuesTableOrderingComposer,
      $$SyncIssuesTableAnnotationComposer,
      $$SyncIssuesTableCreateCompanionBuilder,
      $$SyncIssuesTableUpdateCompanionBuilder,
      (
        SyncIssueRow,
        BaseReferences<_$AppDatabase, $SyncIssuesTable, SyncIssueRow>,
      ),
      SyncIssueRow,
      PrefetchHooks Function()
    >;
typedef $$MetaTableCreateCompanionBuilder = MetaCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$MetaTableUpdateCompanionBuilder = MetaCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$MetaTableFilterComposer extends Composer<_$AppDatabase, $MetaTable> {
  $$MetaTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MetaTableOrderingComposer extends Composer<_$AppDatabase, $MetaTable> {
  $$MetaTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MetaTableAnnotationComposer
    extends Composer<_$AppDatabase, $MetaTable> {
  $$MetaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$MetaTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MetaTable,
          MetaData,
          $$MetaTableFilterComposer,
          $$MetaTableOrderingComposer,
          $$MetaTableAnnotationComposer,
          $$MetaTableCreateCompanionBuilder,
          $$MetaTableUpdateCompanionBuilder,
          (MetaData, BaseReferences<_$AppDatabase, $MetaTable, MetaData>),
          MetaData,
          PrefetchHooks Function()
        > {
  $$MetaTableTableManager(_$AppDatabase db, $MetaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MetaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MetaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MetaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => MetaCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => MetaCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MetaTable, MetaData>(table),
                  BaseReferences<_$AppDatabase, $MetaTable, MetaData>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MetaTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MetaTable,
      MetaData,
      $$MetaTableFilterComposer,
      $$MetaTableOrderingComposer,
      $$MetaTableAnnotationComposer,
      $$MetaTableCreateCompanionBuilder,
      $$MetaTableUpdateCompanionBuilder,
      (MetaData, BaseReferences<_$AppDatabase, $MetaTable, MetaData>),
      MetaData,
      PrefetchHooks Function()
    >;
typedef $$ReminderPlanTableCreateCompanionBuilder =
    ReminderPlanCompanion Function({
      Value<int> id,
      required String entityType,
      required int entityId,
      Value<String> entityTitle,
      required DateTime firesAt,
      required String title,
      required String body,
      required String locale,
      required String channel,
      required String target,
      required String state,
      Value<DateTime?> snoozedUntil,
    });
typedef $$ReminderPlanTableUpdateCompanionBuilder =
    ReminderPlanCompanion Function({
      Value<int> id,
      Value<String> entityType,
      Value<int> entityId,
      Value<String> entityTitle,
      Value<DateTime> firesAt,
      Value<String> title,
      Value<String> body,
      Value<String> locale,
      Value<String> channel,
      Value<String> target,
      Value<String> state,
      Value<DateTime?> snoozedUntil,
    });

class $$ReminderPlanTableFilterComposer
    extends Composer<_$AppDatabase, $ReminderPlanTable> {
  $$ReminderPlanTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityTitle => $composableBuilder(
    column: $table.entityTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get firesAt => $composableBuilder(
    column: $table.firesAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get locale => $composableBuilder(
    column: $table.locale,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get channel => $composableBuilder(
    column: $table.channel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get target => $composableBuilder(
    column: $table.target,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get snoozedUntil => $composableBuilder(
    column: $table.snoozedUntil,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReminderPlanTableOrderingComposer
    extends Composer<_$AppDatabase, $ReminderPlanTable> {
  $$ReminderPlanTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityTitle => $composableBuilder(
    column: $table.entityTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get firesAt => $composableBuilder(
    column: $table.firesAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get locale => $composableBuilder(
    column: $table.locale,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get channel => $composableBuilder(
    column: $table.channel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get target => $composableBuilder(
    column: $table.target,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get snoozedUntil => $composableBuilder(
    column: $table.snoozedUntil,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReminderPlanTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReminderPlanTable> {
  $$ReminderPlanTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => column,
  );

  GeneratedColumn<int> get entityId =>
      $composableBuilder(column: $table.entityId, builder: (column) => column);

  GeneratedColumn<String> get entityTitle => $composableBuilder(
    column: $table.entityTitle,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get firesAt =>
      $composableBuilder(column: $table.firesAt, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get locale =>
      $composableBuilder(column: $table.locale, builder: (column) => column);

  GeneratedColumn<String> get channel =>
      $composableBuilder(column: $table.channel, builder: (column) => column);

  GeneratedColumn<String> get target =>
      $composableBuilder(column: $table.target, builder: (column) => column);

  GeneratedColumn<String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => column);

  GeneratedColumn<DateTime> get snoozedUntil => $composableBuilder(
    column: $table.snoozedUntil,
    builder: (column) => column,
  );
}

class $$ReminderPlanTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReminderPlanTable,
          PlannedReminderRow,
          $$ReminderPlanTableFilterComposer,
          $$ReminderPlanTableOrderingComposer,
          $$ReminderPlanTableAnnotationComposer,
          $$ReminderPlanTableCreateCompanionBuilder,
          $$ReminderPlanTableUpdateCompanionBuilder,
          (
            PlannedReminderRow,
            BaseReferences<
              _$AppDatabase,
              $ReminderPlanTable,
              PlannedReminderRow
            >,
          ),
          PlannedReminderRow,
          PrefetchHooks Function()
        > {
  $$ReminderPlanTableTableManager(_$AppDatabase db, $ReminderPlanTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReminderPlanTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReminderPlanTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReminderPlanTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> entityType = const Value.absent(),
                Value<int> entityId = const Value.absent(),
                Value<String> entityTitle = const Value.absent(),
                Value<DateTime> firesAt = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String> locale = const Value.absent(),
                Value<String> channel = const Value.absent(),
                Value<String> target = const Value.absent(),
                Value<String> state = const Value.absent(),
                Value<DateTime?> snoozedUntil = const Value.absent(),
              }) => ReminderPlanCompanion(
                id: id,
                entityType: entityType,
                entityId: entityId,
                entityTitle: entityTitle,
                firesAt: firesAt,
                title: title,
                body: body,
                locale: locale,
                channel: channel,
                target: target,
                state: state,
                snoozedUntil: snoozedUntil,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String entityType,
                required int entityId,
                Value<String> entityTitle = const Value.absent(),
                required DateTime firesAt,
                required String title,
                required String body,
                required String locale,
                required String channel,
                required String target,
                required String state,
                Value<DateTime?> snoozedUntil = const Value.absent(),
              }) => ReminderPlanCompanion.insert(
                id: id,
                entityType: entityType,
                entityId: entityId,
                entityTitle: entityTitle,
                firesAt: firesAt,
                title: title,
                body: body,
                locale: locale,
                channel: channel,
                target: target,
                state: state,
                snoozedUntil: snoozedUntil,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReminderPlanTable, PlannedReminderRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ReminderPlanTable,
                    PlannedReminderRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReminderPlanTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReminderPlanTable,
      PlannedReminderRow,
      $$ReminderPlanTableFilterComposer,
      $$ReminderPlanTableOrderingComposer,
      $$ReminderPlanTableAnnotationComposer,
      $$ReminderPlanTableCreateCompanionBuilder,
      $$ReminderPlanTableUpdateCompanionBuilder,
      (
        PlannedReminderRow,
        BaseReferences<_$AppDatabase, $ReminderPlanTable, PlannedReminderRow>,
      ),
      PlannedReminderRow,
      PrefetchHooks Function()
    >;
typedef $$TaskRemindersTableCreateCompanionBuilder =
    TaskRemindersCompanion Function({
      Value<int> taskId,
      Value<DateTime?> remindAt,
    });
typedef $$TaskRemindersTableUpdateCompanionBuilder =
    TaskRemindersCompanion Function({
      Value<int> taskId,
      Value<DateTime?> remindAt,
    });

final class $$TaskRemindersTableReferences
    extends
        BaseReferences<_$AppDatabase, $TaskRemindersTable, TaskReminderRow> {
  $$TaskRemindersTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $TasksTable _taskIdTable(_$AppDatabase db) =>
      db.tasks.createAlias('task_reminders__task_id__tasks__id');

  $$TasksTableProcessedTableManager get taskId {
    final $_column = $_itemColumn<int>('task_id')!;

    final manager = $$TasksTableTableManager(
      $_db,
      $_db.tasks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_taskIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$TaskRemindersTableFilterComposer
    extends Composer<_$AppDatabase, $TaskRemindersTable> {
  $$TaskRemindersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<DateTime> get remindAt => $composableBuilder(
    column: $table.remindAt,
    builder: (column) => ColumnFilters(column),
  );

  $$TasksTableFilterComposer get taskId {
    final $$TasksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.taskId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableFilterComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TaskRemindersTableOrderingComposer
    extends Composer<_$AppDatabase, $TaskRemindersTable> {
  $$TaskRemindersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<DateTime> get remindAt => $composableBuilder(
    column: $table.remindAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$TasksTableOrderingComposer get taskId {
    final $$TasksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.taskId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableOrderingComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TaskRemindersTableAnnotationComposer
    extends Composer<_$AppDatabase, $TaskRemindersTable> {
  $$TaskRemindersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<DateTime> get remindAt =>
      $composableBuilder(column: $table.remindAt, builder: (column) => column);

  $$TasksTableAnnotationComposer get taskId {
    final $$TasksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.taskId,
      referencedTable: $db.tasks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TasksTableAnnotationComposer(
            $db: $db,
            $table: $db.tasks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TaskRemindersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TaskRemindersTable,
          TaskReminderRow,
          $$TaskRemindersTableFilterComposer,
          $$TaskRemindersTableOrderingComposer,
          $$TaskRemindersTableAnnotationComposer,
          $$TaskRemindersTableCreateCompanionBuilder,
          $$TaskRemindersTableUpdateCompanionBuilder,
          (TaskReminderRow, $$TaskRemindersTableReferences),
          TaskReminderRow,
          PrefetchHooks Function({bool taskId})
        > {
  $$TaskRemindersTableTableManager(_$AppDatabase db, $TaskRemindersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TaskRemindersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TaskRemindersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TaskRemindersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> taskId = const Value.absent(),
            Value<DateTime?> remindAt = const Value.absent(),
          }) => TaskRemindersCompanion(taskId: taskId, remindAt: remindAt),
          createCompanionCallback:
              ({
                Value<int> taskId = const Value.absent(),
                Value<DateTime?> remindAt = const Value.absent(),
              }) => TaskRemindersCompanion.insert(
                taskId: taskId,
                remindAt: remindAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TaskRemindersTable, TaskReminderRow>(table),
                  $$TaskRemindersTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({taskId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (taskId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.taskId,
                        referencedTable: $$TaskRemindersTableReferences
                            ._taskIdTable(db),
                        referencedColumn: $$TaskRemindersTableReferences
                            ._taskIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$TaskRemindersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TaskRemindersTable,
      TaskReminderRow,
      $$TaskRemindersTableFilterComposer,
      $$TaskRemindersTableOrderingComposer,
      $$TaskRemindersTableAnnotationComposer,
      $$TaskRemindersTableCreateCompanionBuilder,
      $$TaskRemindersTableUpdateCompanionBuilder,
      (TaskReminderRow, $$TaskRemindersTableReferences),
      TaskReminderRow,
      PrefetchHooks Function({bool taskId})
    >;
typedef $$CalendarEventsTableCreateCompanionBuilder =
    CalendarEventsCompanion Function({
      required int eventId,
      Value<String> occurrence,
      Value<int?> seriesId,
      required String title,
      Value<String?> description,
      Value<String?> location,
      required String startsAt,
      Value<String?> endsAt,
      Value<bool> allDay,
      Value<String?> color,
      Value<String?> sourceColor,
      Value<String?> sourceName,
      Value<String?> localCalendarColor,
      Value<String?> localCalendarName,
      Value<String?> icon,
      Value<bool> countdown,
      Value<String> visibility,
      Value<String?> recurrenceRule,
      Value<int?> createdBy,
      Value<String> externalSource,
      Value<String?> providerStatus,
      Value<String?> birthdayName,
      Value<String?> birthdayDate,
      Value<String?> birthdayKind,
      Value<String?> nameDay,
      Value<String?> attachmentName,
      Value<int?> attachmentDocumentId,
      Value<String> assignees,
      Value<bool?> canOverrideOccurrence,
      Value<bool?> syncTarget,
      Value<bool?> userModified,
      Value<bool?> hasReminder,
      Value<String?> sourceKey,
      Value<bool> isMarker,
      Value<String?> birthdayPeople,
      Value<int> rowid,
    });
typedef $$CalendarEventsTableUpdateCompanionBuilder =
    CalendarEventsCompanion Function({
      Value<int> eventId,
      Value<String> occurrence,
      Value<int?> seriesId,
      Value<String> title,
      Value<String?> description,
      Value<String?> location,
      Value<String> startsAt,
      Value<String?> endsAt,
      Value<bool> allDay,
      Value<String?> color,
      Value<String?> sourceColor,
      Value<String?> sourceName,
      Value<String?> localCalendarColor,
      Value<String?> localCalendarName,
      Value<String?> icon,
      Value<bool> countdown,
      Value<String> visibility,
      Value<String?> recurrenceRule,
      Value<int?> createdBy,
      Value<String> externalSource,
      Value<String?> providerStatus,
      Value<String?> birthdayName,
      Value<String?> birthdayDate,
      Value<String?> birthdayKind,
      Value<String?> nameDay,
      Value<String?> attachmentName,
      Value<int?> attachmentDocumentId,
      Value<String> assignees,
      Value<bool?> canOverrideOccurrence,
      Value<bool?> syncTarget,
      Value<bool?> userModified,
      Value<bool?> hasReminder,
      Value<String?> sourceKey,
      Value<bool> isMarker,
      Value<String?> birthdayPeople,
      Value<int> rowid,
    });

class $$CalendarEventsTableFilterComposer
    extends Composer<_$AppDatabase, $CalendarEventsTable> {
  $$CalendarEventsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get eventId => $composableBuilder(
    column: $table.eventId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get occurrence => $composableBuilder(
    column: $table.occurrence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get seriesId => $composableBuilder(
    column: $table.seriesId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get startsAt => $composableBuilder(
    column: $table.startsAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get endsAt => $composableBuilder(
    column: $table.endsAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get allDay => $composableBuilder(
    column: $table.allDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceColor => $composableBuilder(
    column: $table.sourceColor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceName => $composableBuilder(
    column: $table.sourceName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localCalendarColor => $composableBuilder(
    column: $table.localCalendarColor,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localCalendarName => $composableBuilder(
    column: $table.localCalendarName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get countdown => $composableBuilder(
    column: $table.countdown,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get visibility => $composableBuilder(
    column: $table.visibility,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recurrenceRule => $composableBuilder(
    column: $table.recurrenceRule,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get externalSource => $composableBuilder(
    column: $table.externalSource,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get providerStatus => $composableBuilder(
    column: $table.providerStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get birthdayName => $composableBuilder(
    column: $table.birthdayName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get birthdayDate => $composableBuilder(
    column: $table.birthdayDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get birthdayKind => $composableBuilder(
    column: $table.birthdayKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nameDay => $composableBuilder(
    column: $table.nameDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get attachmentName => $composableBuilder(
    column: $table.attachmentName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get attachmentDocumentId => $composableBuilder(
    column: $table.attachmentDocumentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get assignees => $composableBuilder(
    column: $table.assignees,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get canOverrideOccurrence => $composableBuilder(
    column: $table.canOverrideOccurrence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get syncTarget => $composableBuilder(
    column: $table.syncTarget,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get userModified => $composableBuilder(
    column: $table.userModified,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hasReminder => $composableBuilder(
    column: $table.hasReminder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceKey => $composableBuilder(
    column: $table.sourceKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isMarker => $composableBuilder(
    column: $table.isMarker,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get birthdayPeople => $composableBuilder(
    column: $table.birthdayPeople,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CalendarEventsTableOrderingComposer
    extends Composer<_$AppDatabase, $CalendarEventsTable> {
  $$CalendarEventsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get eventId => $composableBuilder(
    column: $table.eventId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get occurrence => $composableBuilder(
    column: $table.occurrence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get seriesId => $composableBuilder(
    column: $table.seriesId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get startsAt => $composableBuilder(
    column: $table.startsAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get endsAt => $composableBuilder(
    column: $table.endsAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get allDay => $composableBuilder(
    column: $table.allDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceColor => $composableBuilder(
    column: $table.sourceColor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceName => $composableBuilder(
    column: $table.sourceName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localCalendarColor => $composableBuilder(
    column: $table.localCalendarColor,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localCalendarName => $composableBuilder(
    column: $table.localCalendarName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get countdown => $composableBuilder(
    column: $table.countdown,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get visibility => $composableBuilder(
    column: $table.visibility,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recurrenceRule => $composableBuilder(
    column: $table.recurrenceRule,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get externalSource => $composableBuilder(
    column: $table.externalSource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get providerStatus => $composableBuilder(
    column: $table.providerStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get birthdayName => $composableBuilder(
    column: $table.birthdayName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get birthdayDate => $composableBuilder(
    column: $table.birthdayDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get birthdayKind => $composableBuilder(
    column: $table.birthdayKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nameDay => $composableBuilder(
    column: $table.nameDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get attachmentName => $composableBuilder(
    column: $table.attachmentName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attachmentDocumentId => $composableBuilder(
    column: $table.attachmentDocumentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get assignees => $composableBuilder(
    column: $table.assignees,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get canOverrideOccurrence => $composableBuilder(
    column: $table.canOverrideOccurrence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get syncTarget => $composableBuilder(
    column: $table.syncTarget,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get userModified => $composableBuilder(
    column: $table.userModified,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hasReminder => $composableBuilder(
    column: $table.hasReminder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceKey => $composableBuilder(
    column: $table.sourceKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isMarker => $composableBuilder(
    column: $table.isMarker,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get birthdayPeople => $composableBuilder(
    column: $table.birthdayPeople,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CalendarEventsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CalendarEventsTable> {
  $$CalendarEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get eventId =>
      $composableBuilder(column: $table.eventId, builder: (column) => column);

  GeneratedColumn<String> get occurrence => $composableBuilder(
    column: $table.occurrence,
    builder: (column) => column,
  );

  GeneratedColumn<int> get seriesId =>
      $composableBuilder(column: $table.seriesId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<String> get location =>
      $composableBuilder(column: $table.location, builder: (column) => column);

  GeneratedColumn<String> get startsAt =>
      $composableBuilder(column: $table.startsAt, builder: (column) => column);

  GeneratedColumn<String> get endsAt =>
      $composableBuilder(column: $table.endsAt, builder: (column) => column);

  GeneratedColumn<bool> get allDay =>
      $composableBuilder(column: $table.allDay, builder: (column) => column);

  GeneratedColumn<String> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  GeneratedColumn<String> get sourceColor => $composableBuilder(
    column: $table.sourceColor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceName => $composableBuilder(
    column: $table.sourceName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get localCalendarColor => $composableBuilder(
    column: $table.localCalendarColor,
    builder: (column) => column,
  );

  GeneratedColumn<String> get localCalendarName => $composableBuilder(
    column: $table.localCalendarName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get icon =>
      $composableBuilder(column: $table.icon, builder: (column) => column);

  GeneratedColumn<bool> get countdown =>
      $composableBuilder(column: $table.countdown, builder: (column) => column);

  GeneratedColumn<String> get visibility => $composableBuilder(
    column: $table.visibility,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recurrenceRule => $composableBuilder(
    column: $table.recurrenceRule,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<String> get externalSource => $composableBuilder(
    column: $table.externalSource,
    builder: (column) => column,
  );

  GeneratedColumn<String> get providerStatus => $composableBuilder(
    column: $table.providerStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get birthdayName => $composableBuilder(
    column: $table.birthdayName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get birthdayDate => $composableBuilder(
    column: $table.birthdayDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get birthdayKind => $composableBuilder(
    column: $table.birthdayKind,
    builder: (column) => column,
  );

  GeneratedColumn<String> get nameDay =>
      $composableBuilder(column: $table.nameDay, builder: (column) => column);

  GeneratedColumn<String> get attachmentName => $composableBuilder(
    column: $table.attachmentName,
    builder: (column) => column,
  );

  GeneratedColumn<int> get attachmentDocumentId => $composableBuilder(
    column: $table.attachmentDocumentId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get assignees =>
      $composableBuilder(column: $table.assignees, builder: (column) => column);

  GeneratedColumn<bool> get canOverrideOccurrence => $composableBuilder(
    column: $table.canOverrideOccurrence,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get syncTarget => $composableBuilder(
    column: $table.syncTarget,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get userModified => $composableBuilder(
    column: $table.userModified,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get hasReminder => $composableBuilder(
    column: $table.hasReminder,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceKey =>
      $composableBuilder(column: $table.sourceKey, builder: (column) => column);

  GeneratedColumn<bool> get isMarker =>
      $composableBuilder(column: $table.isMarker, builder: (column) => column);

  GeneratedColumn<String> get birthdayPeople => $composableBuilder(
    column: $table.birthdayPeople,
    builder: (column) => column,
  );
}

class $$CalendarEventsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CalendarEventsTable,
          CalendarEventRow,
          $$CalendarEventsTableFilterComposer,
          $$CalendarEventsTableOrderingComposer,
          $$CalendarEventsTableAnnotationComposer,
          $$CalendarEventsTableCreateCompanionBuilder,
          $$CalendarEventsTableUpdateCompanionBuilder,
          (
            CalendarEventRow,
            BaseReferences<
              _$AppDatabase,
              $CalendarEventsTable,
              CalendarEventRow
            >,
          ),
          CalendarEventRow,
          PrefetchHooks Function()
        > {
  $$CalendarEventsTableTableManager(
    _$AppDatabase db,
    $CalendarEventsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CalendarEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CalendarEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CalendarEventsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> eventId = const Value.absent(),
                Value<String> occurrence = const Value.absent(),
                Value<int?> seriesId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<String?> location = const Value.absent(),
                Value<String> startsAt = const Value.absent(),
                Value<String?> endsAt = const Value.absent(),
                Value<bool> allDay = const Value.absent(),
                Value<String?> color = const Value.absent(),
                Value<String?> sourceColor = const Value.absent(),
                Value<String?> sourceName = const Value.absent(),
                Value<String?> localCalendarColor = const Value.absent(),
                Value<String?> localCalendarName = const Value.absent(),
                Value<String?> icon = const Value.absent(),
                Value<bool> countdown = const Value.absent(),
                Value<String> visibility = const Value.absent(),
                Value<String?> recurrenceRule = const Value.absent(),
                Value<int?> createdBy = const Value.absent(),
                Value<String> externalSource = const Value.absent(),
                Value<String?> providerStatus = const Value.absent(),
                Value<String?> birthdayName = const Value.absent(),
                Value<String?> birthdayDate = const Value.absent(),
                Value<String?> birthdayKind = const Value.absent(),
                Value<String?> nameDay = const Value.absent(),
                Value<String?> attachmentName = const Value.absent(),
                Value<int?> attachmentDocumentId = const Value.absent(),
                Value<String> assignees = const Value.absent(),
                Value<bool?> canOverrideOccurrence = const Value.absent(),
                Value<bool?> syncTarget = const Value.absent(),
                Value<bool?> userModified = const Value.absent(),
                Value<bool?> hasReminder = const Value.absent(),
                Value<String?> sourceKey = const Value.absent(),
                Value<bool> isMarker = const Value.absent(),
                Value<String?> birthdayPeople = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CalendarEventsCompanion(
                eventId: eventId,
                occurrence: occurrence,
                seriesId: seriesId,
                title: title,
                description: description,
                location: location,
                startsAt: startsAt,
                endsAt: endsAt,
                allDay: allDay,
                color: color,
                sourceColor: sourceColor,
                sourceName: sourceName,
                localCalendarColor: localCalendarColor,
                localCalendarName: localCalendarName,
                icon: icon,
                countdown: countdown,
                visibility: visibility,
                recurrenceRule: recurrenceRule,
                createdBy: createdBy,
                externalSource: externalSource,
                providerStatus: providerStatus,
                birthdayName: birthdayName,
                birthdayDate: birthdayDate,
                birthdayKind: birthdayKind,
                nameDay: nameDay,
                attachmentName: attachmentName,
                attachmentDocumentId: attachmentDocumentId,
                assignees: assignees,
                canOverrideOccurrence: canOverrideOccurrence,
                syncTarget: syncTarget,
                userModified: userModified,
                hasReminder: hasReminder,
                sourceKey: sourceKey,
                isMarker: isMarker,
                birthdayPeople: birthdayPeople,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int eventId,
                Value<String> occurrence = const Value.absent(),
                Value<int?> seriesId = const Value.absent(),
                required String title,
                Value<String?> description = const Value.absent(),
                Value<String?> location = const Value.absent(),
                required String startsAt,
                Value<String?> endsAt = const Value.absent(),
                Value<bool> allDay = const Value.absent(),
                Value<String?> color = const Value.absent(),
                Value<String?> sourceColor = const Value.absent(),
                Value<String?> sourceName = const Value.absent(),
                Value<String?> localCalendarColor = const Value.absent(),
                Value<String?> localCalendarName = const Value.absent(),
                Value<String?> icon = const Value.absent(),
                Value<bool> countdown = const Value.absent(),
                Value<String> visibility = const Value.absent(),
                Value<String?> recurrenceRule = const Value.absent(),
                Value<int?> createdBy = const Value.absent(),
                Value<String> externalSource = const Value.absent(),
                Value<String?> providerStatus = const Value.absent(),
                Value<String?> birthdayName = const Value.absent(),
                Value<String?> birthdayDate = const Value.absent(),
                Value<String?> birthdayKind = const Value.absent(),
                Value<String?> nameDay = const Value.absent(),
                Value<String?> attachmentName = const Value.absent(),
                Value<int?> attachmentDocumentId = const Value.absent(),
                Value<String> assignees = const Value.absent(),
                Value<bool?> canOverrideOccurrence = const Value.absent(),
                Value<bool?> syncTarget = const Value.absent(),
                Value<bool?> userModified = const Value.absent(),
                Value<bool?> hasReminder = const Value.absent(),
                Value<String?> sourceKey = const Value.absent(),
                Value<bool> isMarker = const Value.absent(),
                Value<String?> birthdayPeople = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CalendarEventsCompanion.insert(
                eventId: eventId,
                occurrence: occurrence,
                seriesId: seriesId,
                title: title,
                description: description,
                location: location,
                startsAt: startsAt,
                endsAt: endsAt,
                allDay: allDay,
                color: color,
                sourceColor: sourceColor,
                sourceName: sourceName,
                localCalendarColor: localCalendarColor,
                localCalendarName: localCalendarName,
                icon: icon,
                countdown: countdown,
                visibility: visibility,
                recurrenceRule: recurrenceRule,
                createdBy: createdBy,
                externalSource: externalSource,
                providerStatus: providerStatus,
                birthdayName: birthdayName,
                birthdayDate: birthdayDate,
                birthdayKind: birthdayKind,
                nameDay: nameDay,
                attachmentName: attachmentName,
                attachmentDocumentId: attachmentDocumentId,
                assignees: assignees,
                canOverrideOccurrence: canOverrideOccurrence,
                syncTarget: syncTarget,
                userModified: userModified,
                hasReminder: hasReminder,
                sourceKey: sourceKey,
                isMarker: isMarker,
                birthdayPeople: birthdayPeople,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CalendarEventsTable, CalendarEventRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $CalendarEventsTable,
                    CalendarEventRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CalendarEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CalendarEventsTable,
      CalendarEventRow,
      $$CalendarEventsTableFilterComposer,
      $$CalendarEventsTableOrderingComposer,
      $$CalendarEventsTableAnnotationComposer,
      $$CalendarEventsTableCreateCompanionBuilder,
      $$CalendarEventsTableUpdateCompanionBuilder,
      (
        CalendarEventRow,
        BaseReferences<_$AppDatabase, $CalendarEventsTable, CalendarEventRow>,
      ),
      CalendarEventRow,
      PrefetchHooks Function()
    >;
typedef $$RewardStandingsTableCreateCompanionBuilder =
    RewardStandingsCompanion Function({
      Value<int> userId,
      required String name,
      required String color,
      required int balance,
      required int position,
    });
typedef $$RewardStandingsTableUpdateCompanionBuilder =
    RewardStandingsCompanion Function({
      Value<int> userId,
      Value<String> name,
      Value<String> color,
      Value<int> balance,
      Value<int> position,
    });

class $$RewardStandingsTableFilterComposer
    extends Composer<_$AppDatabase, $RewardStandingsTable> {
  $$RewardStandingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get balance => $composableBuilder(
    column: $table.balance,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RewardStandingsTableOrderingComposer
    extends Composer<_$AppDatabase, $RewardStandingsTable> {
  $$RewardStandingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get balance => $composableBuilder(
    column: $table.balance,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RewardStandingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $RewardStandingsTable> {
  $$RewardStandingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  GeneratedColumn<int> get balance =>
      $composableBuilder(column: $table.balance, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);
}

class $$RewardStandingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RewardStandingsTable,
          RewardStandingRow,
          $$RewardStandingsTableFilterComposer,
          $$RewardStandingsTableOrderingComposer,
          $$RewardStandingsTableAnnotationComposer,
          $$RewardStandingsTableCreateCompanionBuilder,
          $$RewardStandingsTableUpdateCompanionBuilder,
          (
            RewardStandingRow,
            BaseReferences<
              _$AppDatabase,
              $RewardStandingsTable,
              RewardStandingRow
            >,
          ),
          RewardStandingRow,
          PrefetchHooks Function()
        > {
  $$RewardStandingsTableTableManager(
    _$AppDatabase db,
    $RewardStandingsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RewardStandingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RewardStandingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RewardStandingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> userId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> color = const Value.absent(),
                Value<int> balance = const Value.absent(),
                Value<int> position = const Value.absent(),
              }) => RewardStandingsCompanion(
                userId: userId,
                name: name,
                color: color,
                balance: balance,
                position: position,
              ),
          createCompanionCallback:
              ({
                Value<int> userId = const Value.absent(),
                required String name,
                required String color,
                required int balance,
                required int position,
              }) => RewardStandingsCompanion.insert(
                userId: userId,
                name: name,
                color: color,
                balance: balance,
                position: position,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RewardStandingsTable, RewardStandingRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $RewardStandingsTable,
                    RewardStandingRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RewardStandingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RewardStandingsTable,
      RewardStandingRow,
      $$RewardStandingsTableFilterComposer,
      $$RewardStandingsTableOrderingComposer,
      $$RewardStandingsTableAnnotationComposer,
      $$RewardStandingsTableCreateCompanionBuilder,
      $$RewardStandingsTableUpdateCompanionBuilder,
      (
        RewardStandingRow,
        BaseReferences<_$AppDatabase, $RewardStandingsTable, RewardStandingRow>,
      ),
      RewardStandingRow,
      PrefetchHooks Function()
    >;
typedef $$RewardItemsTableCreateCompanionBuilder =
    RewardItemsCompanion Function({
      Value<int> id,
      required String name,
      required int cost,
      Value<String?> icon,
      Value<String?> description,
      Value<int?> remaining,
      required int position,
    });
typedef $$RewardItemsTableUpdateCompanionBuilder =
    RewardItemsCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<int> cost,
      Value<String?> icon,
      Value<String?> description,
      Value<int?> remaining,
      Value<int> position,
    });

class $$RewardItemsTableFilterComposer
    extends Composer<_$AppDatabase, $RewardItemsTable> {
  $$RewardItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cost => $composableBuilder(
    column: $table.cost,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get remaining => $composableBuilder(
    column: $table.remaining,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RewardItemsTableOrderingComposer
    extends Composer<_$AppDatabase, $RewardItemsTable> {
  $$RewardItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cost => $composableBuilder(
    column: $table.cost,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get remaining => $composableBuilder(
    column: $table.remaining,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RewardItemsTableAnnotationComposer
    extends Composer<_$AppDatabase, $RewardItemsTable> {
  $$RewardItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get cost =>
      $composableBuilder(column: $table.cost, builder: (column) => column);

  GeneratedColumn<String> get icon =>
      $composableBuilder(column: $table.icon, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<int> get remaining =>
      $composableBuilder(column: $table.remaining, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);
}

class $$RewardItemsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RewardItemsTable,
          RewardItemRow,
          $$RewardItemsTableFilterComposer,
          $$RewardItemsTableOrderingComposer,
          $$RewardItemsTableAnnotationComposer,
          $$RewardItemsTableCreateCompanionBuilder,
          $$RewardItemsTableUpdateCompanionBuilder,
          (
            RewardItemRow,
            BaseReferences<_$AppDatabase, $RewardItemsTable, RewardItemRow>,
          ),
          RewardItemRow,
          PrefetchHooks Function()
        > {
  $$RewardItemsTableTableManager(_$AppDatabase db, $RewardItemsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RewardItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RewardItemsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RewardItemsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> cost = const Value.absent(),
                Value<String?> icon = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<int?> remaining = const Value.absent(),
                Value<int> position = const Value.absent(),
              }) => RewardItemsCompanion(
                id: id,
                name: name,
                cost: cost,
                icon: icon,
                description: description,
                remaining: remaining,
                position: position,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                required int cost,
                Value<String?> icon = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<int?> remaining = const Value.absent(),
                required int position,
              }) => RewardItemsCompanion.insert(
                id: id,
                name: name,
                cost: cost,
                icon: icon,
                description: description,
                remaining: remaining,
                position: position,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RewardItemsTable, RewardItemRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $RewardItemsTable,
                    RewardItemRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RewardItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RewardItemsTable,
      RewardItemRow,
      $$RewardItemsTableFilterComposer,
      $$RewardItemsTableOrderingComposer,
      $$RewardItemsTableAnnotationComposer,
      $$RewardItemsTableCreateCompanionBuilder,
      $$RewardItemsTableUpdateCompanionBuilder,
      (
        RewardItemRow,
        BaseReferences<_$AppDatabase, $RewardItemsTable, RewardItemRow>,
      ),
      RewardItemRow,
      PrefetchHooks Function()
    >;
typedef $$RewardRequestsTableCreateCompanionBuilder =
    RewardRequestsCompanion Function({
      Value<int> id,
      Value<int?> itemId,
      required String name,
      Value<String?> icon,
      required int cost,
      required String status,
      Value<String?> note,
      Value<String?> decisionReason,
      Value<String?> decidedAt,
      Value<String?> decidedByName,
      required String createdAt,
      required int position,
    });
typedef $$RewardRequestsTableUpdateCompanionBuilder =
    RewardRequestsCompanion Function({
      Value<int> id,
      Value<int?> itemId,
      Value<String> name,
      Value<String?> icon,
      Value<int> cost,
      Value<String> status,
      Value<String?> note,
      Value<String?> decisionReason,
      Value<String?> decidedAt,
      Value<String?> decidedByName,
      Value<String> createdAt,
      Value<int> position,
    });

class $$RewardRequestsTableFilterComposer
    extends Composer<_$AppDatabase, $RewardRequestsTable> {
  $$RewardRequestsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get itemId => $composableBuilder(
    column: $table.itemId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cost => $composableBuilder(
    column: $table.cost,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get decisionReason => $composableBuilder(
    column: $table.decisionReason,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get decidedAt => $composableBuilder(
    column: $table.decidedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get decidedByName => $composableBuilder(
    column: $table.decidedByName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RewardRequestsTableOrderingComposer
    extends Composer<_$AppDatabase, $RewardRequestsTable> {
  $$RewardRequestsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get itemId => $composableBuilder(
    column: $table.itemId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cost => $composableBuilder(
    column: $table.cost,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get decisionReason => $composableBuilder(
    column: $table.decisionReason,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get decidedAt => $composableBuilder(
    column: $table.decidedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get decidedByName => $composableBuilder(
    column: $table.decidedByName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RewardRequestsTableAnnotationComposer
    extends Composer<_$AppDatabase, $RewardRequestsTable> {
  $$RewardRequestsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get itemId =>
      $composableBuilder(column: $table.itemId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get icon =>
      $composableBuilder(column: $table.icon, builder: (column) => column);

  GeneratedColumn<int> get cost =>
      $composableBuilder(column: $table.cost, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get decisionReason => $composableBuilder(
    column: $table.decisionReason,
    builder: (column) => column,
  );

  GeneratedColumn<String> get decidedAt =>
      $composableBuilder(column: $table.decidedAt, builder: (column) => column);

  GeneratedColumn<String> get decidedByName => $composableBuilder(
    column: $table.decidedByName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);
}

class $$RewardRequestsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RewardRequestsTable,
          RewardRequestRow,
          $$RewardRequestsTableFilterComposer,
          $$RewardRequestsTableOrderingComposer,
          $$RewardRequestsTableAnnotationComposer,
          $$RewardRequestsTableCreateCompanionBuilder,
          $$RewardRequestsTableUpdateCompanionBuilder,
          (
            RewardRequestRow,
            BaseReferences<
              _$AppDatabase,
              $RewardRequestsTable,
              RewardRequestRow
            >,
          ),
          RewardRequestRow,
          PrefetchHooks Function()
        > {
  $$RewardRequestsTableTableManager(
    _$AppDatabase db,
    $RewardRequestsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RewardRequestsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RewardRequestsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RewardRequestsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> itemId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> icon = const Value.absent(),
                Value<int> cost = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String?> decisionReason = const Value.absent(),
                Value<String?> decidedAt = const Value.absent(),
                Value<String?> decidedByName = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<int> position = const Value.absent(),
              }) => RewardRequestsCompanion(
                id: id,
                itemId: itemId,
                name: name,
                icon: icon,
                cost: cost,
                status: status,
                note: note,
                decisionReason: decisionReason,
                decidedAt: decidedAt,
                decidedByName: decidedByName,
                createdAt: createdAt,
                position: position,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int?> itemId = const Value.absent(),
                required String name,
                Value<String?> icon = const Value.absent(),
                required int cost,
                required String status,
                Value<String?> note = const Value.absent(),
                Value<String?> decisionReason = const Value.absent(),
                Value<String?> decidedAt = const Value.absent(),
                Value<String?> decidedByName = const Value.absent(),
                required String createdAt,
                required int position,
              }) => RewardRequestsCompanion.insert(
                id: id,
                itemId: itemId,
                name: name,
                icon: icon,
                cost: cost,
                status: status,
                note: note,
                decisionReason: decisionReason,
                decidedAt: decidedAt,
                decidedByName: decidedByName,
                createdAt: createdAt,
                position: position,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RewardRequestsTable, RewardRequestRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $RewardRequestsTable,
                    RewardRequestRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RewardRequestsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RewardRequestsTable,
      RewardRequestRow,
      $$RewardRequestsTableFilterComposer,
      $$RewardRequestsTableOrderingComposer,
      $$RewardRequestsTableAnnotationComposer,
      $$RewardRequestsTableCreateCompanionBuilder,
      $$RewardRequestsTableUpdateCompanionBuilder,
      (
        RewardRequestRow,
        BaseReferences<_$AppDatabase, $RewardRequestsTable, RewardRequestRow>,
      ),
      RewardRequestRow,
      PrefetchHooks Function()
    >;
typedef $$RewardEntriesTableCreateCompanionBuilder =
    RewardEntriesCompanion Function({
      Value<int> id,
      required int userId,
      required String userName,
      required int delta,
      required String type,
      Value<String?> reason,
      Value<int?> taskId,
      Value<int?> requestId,
      Value<int?> decayDays,
      Value<int?> basePoints,
      Value<String?> note,
      required String createdAt,
    });
typedef $$RewardEntriesTableUpdateCompanionBuilder =
    RewardEntriesCompanion Function({
      Value<int> id,
      Value<int> userId,
      Value<String> userName,
      Value<int> delta,
      Value<String> type,
      Value<String?> reason,
      Value<int?> taskId,
      Value<int?> requestId,
      Value<int?> decayDays,
      Value<int?> basePoints,
      Value<String?> note,
      Value<String> createdAt,
    });

class $$RewardEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $RewardEntriesTable> {
  $$RewardEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userName => $composableBuilder(
    column: $table.userName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get delta => $composableBuilder(
    column: $table.delta,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get taskId => $composableBuilder(
    column: $table.taskId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get requestId => $composableBuilder(
    column: $table.requestId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get decayDays => $composableBuilder(
    column: $table.decayDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get basePoints => $composableBuilder(
    column: $table.basePoints,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RewardEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $RewardEntriesTable> {
  $$RewardEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userName => $composableBuilder(
    column: $table.userName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get delta => $composableBuilder(
    column: $table.delta,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get taskId => $composableBuilder(
    column: $table.taskId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get requestId => $composableBuilder(
    column: $table.requestId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get decayDays => $composableBuilder(
    column: $table.decayDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get basePoints => $composableBuilder(
    column: $table.basePoints,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RewardEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $RewardEntriesTable> {
  $$RewardEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get userName =>
      $composableBuilder(column: $table.userName, builder: (column) => column);

  GeneratedColumn<int> get delta =>
      $composableBuilder(column: $table.delta, builder: (column) => column);

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<String> get reason =>
      $composableBuilder(column: $table.reason, builder: (column) => column);

  GeneratedColumn<int> get taskId =>
      $composableBuilder(column: $table.taskId, builder: (column) => column);

  GeneratedColumn<int> get requestId =>
      $composableBuilder(column: $table.requestId, builder: (column) => column);

  GeneratedColumn<int> get decayDays =>
      $composableBuilder(column: $table.decayDays, builder: (column) => column);

  GeneratedColumn<int> get basePoints => $composableBuilder(
    column: $table.basePoints,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$RewardEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RewardEntriesTable,
          RewardEntryRow,
          $$RewardEntriesTableFilterComposer,
          $$RewardEntriesTableOrderingComposer,
          $$RewardEntriesTableAnnotationComposer,
          $$RewardEntriesTableCreateCompanionBuilder,
          $$RewardEntriesTableUpdateCompanionBuilder,
          (
            RewardEntryRow,
            BaseReferences<_$AppDatabase, $RewardEntriesTable, RewardEntryRow>,
          ),
          RewardEntryRow,
          PrefetchHooks Function()
        > {
  $$RewardEntriesTableTableManager(_$AppDatabase db, $RewardEntriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RewardEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RewardEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RewardEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> userId = const Value.absent(),
                Value<String> userName = const Value.absent(),
                Value<int> delta = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String?> reason = const Value.absent(),
                Value<int?> taskId = const Value.absent(),
                Value<int?> requestId = const Value.absent(),
                Value<int?> decayDays = const Value.absent(),
                Value<int?> basePoints = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
              }) => RewardEntriesCompanion(
                id: id,
                userId: userId,
                userName: userName,
                delta: delta,
                type: type,
                reason: reason,
                taskId: taskId,
                requestId: requestId,
                decayDays: decayDays,
                basePoints: basePoints,
                note: note,
                createdAt: createdAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int userId,
                required String userName,
                required int delta,
                required String type,
                Value<String?> reason = const Value.absent(),
                Value<int?> taskId = const Value.absent(),
                Value<int?> requestId = const Value.absent(),
                Value<int?> decayDays = const Value.absent(),
                Value<int?> basePoints = const Value.absent(),
                Value<String?> note = const Value.absent(),
                required String createdAt,
              }) => RewardEntriesCompanion.insert(
                id: id,
                userId: userId,
                userName: userName,
                delta: delta,
                type: type,
                reason: reason,
                taskId: taskId,
                requestId: requestId,
                decayDays: decayDays,
                basePoints: basePoints,
                note: note,
                createdAt: createdAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RewardEntriesTable, RewardEntryRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $RewardEntriesTable,
                    RewardEntryRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RewardEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RewardEntriesTable,
      RewardEntryRow,
      $$RewardEntriesTableFilterComposer,
      $$RewardEntriesTableOrderingComposer,
      $$RewardEntriesTableAnnotationComposer,
      $$RewardEntriesTableCreateCompanionBuilder,
      $$RewardEntriesTableUpdateCompanionBuilder,
      (
        RewardEntryRow,
        BaseReferences<_$AppDatabase, $RewardEntriesTable, RewardEntryRow>,
      ),
      RewardEntryRow,
      PrefetchHooks Function()
    >;
typedef $$AreaRowsTableCreateCompanionBuilder = AreaRowsCompanion Function({
  required String area,
  required String id,
  required int position,
  required String json,
  Value<int> rowid,
});
typedef $$AreaRowsTableUpdateCompanionBuilder = AreaRowsCompanion Function({
  Value<String> area,
  Value<String> id,
  Value<int> position,
  Value<String> json,
  Value<int> rowid,
});

class $$AreaRowsTableFilterComposer
    extends Composer<_$AppDatabase, $AreaRowsTable> {
  $$AreaRowsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get area => $composableBuilder(
    column: $table.area,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get json => $composableBuilder(
    column: $table.json,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AreaRowsTableOrderingComposer
    extends Composer<_$AppDatabase, $AreaRowsTable> {
  $$AreaRowsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get area => $composableBuilder(
    column: $table.area,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get json => $composableBuilder(
    column: $table.json,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AreaRowsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AreaRowsTable> {
  $$AreaRowsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get area =>
      $composableBuilder(column: $table.area, builder: (column) => column);

  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<String> get json =>
      $composableBuilder(column: $table.json, builder: (column) => column);
}

class $$AreaRowsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AreaRowsTable,
          AreaRow,
          $$AreaRowsTableFilterComposer,
          $$AreaRowsTableOrderingComposer,
          $$AreaRowsTableAnnotationComposer,
          $$AreaRowsTableCreateCompanionBuilder,
          $$AreaRowsTableUpdateCompanionBuilder,
          (AreaRow, BaseReferences<_$AppDatabase, $AreaRowsTable, AreaRow>),
          AreaRow,
          PrefetchHooks Function()
        > {
  $$AreaRowsTableTableManager(_$AppDatabase db, $AreaRowsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AreaRowsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AreaRowsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AreaRowsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> area = const Value.absent(),
                Value<String> id = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<String> json = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AreaRowsCompanion(
                area: area,
                id: id,
                position: position,
                json: json,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String area,
                required String id,
                required int position,
                required String json,
                Value<int> rowid = const Value.absent(),
              }) => AreaRowsCompanion.insert(
                area: area,
                id: id,
                position: position,
                json: json,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AreaRowsTable, AreaRow>(table),
                  BaseReferences<_$AppDatabase, $AreaRowsTable, AreaRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AreaRowsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AreaRowsTable,
      AreaRow,
      $$AreaRowsTableFilterComposer,
      $$AreaRowsTableOrderingComposer,
      $$AreaRowsTableAnnotationComposer,
      $$AreaRowsTableCreateCompanionBuilder,
      $$AreaRowsTableUpdateCompanionBuilder,
      (AreaRow, BaseReferences<_$AppDatabase, $AreaRowsTable, AreaRow>),
      AreaRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ShoppingListsTableTableManager get shoppingLists =>
      $$ShoppingListsTableTableManager(_db, _db.shoppingLists);
  $$ShoppingItemsTableTableManager get shoppingItems =>
      $$ShoppingItemsTableTableManager(_db, _db.shoppingItems);
  $$ShoppingCategoriesTableTableManager get shoppingCategories =>
      $$ShoppingCategoriesTableTableManager(_db, _db.shoppingCategories);
  $$ShoppingStoresTableTableManager get shoppingStores =>
      $$ShoppingStoresTableTableManager(_db, _db.shoppingStores);
  $$TasksTableTableManager get tasks =>
      $$TasksTableTableManager(_db, _db.tasks);
  $$TaskCategoriesTableTableManager get taskCategories =>
      $$TaskCategoriesTableTableManager(_db, _db.taskCategories);
  $$MembersTableTableManager get members =>
      $$MembersTableTableManager(_db, _db.members);
  $$OutboxTableTableManager get outbox =>
      $$OutboxTableTableManager(_db, _db.outbox);
  $$SyncIssuesTableTableManager get syncIssues =>
      $$SyncIssuesTableTableManager(_db, _db.syncIssues);
  $$MetaTableTableManager get meta => $$MetaTableTableManager(_db, _db.meta);
  $$ReminderPlanTableTableManager get reminderPlan =>
      $$ReminderPlanTableTableManager(_db, _db.reminderPlan);
  $$TaskRemindersTableTableManager get taskReminders =>
      $$TaskRemindersTableTableManager(_db, _db.taskReminders);
  $$CalendarEventsTableTableManager get calendarEvents =>
      $$CalendarEventsTableTableManager(_db, _db.calendarEvents);
  $$RewardStandingsTableTableManager get rewardStandings =>
      $$RewardStandingsTableTableManager(_db, _db.rewardStandings);
  $$RewardItemsTableTableManager get rewardItems =>
      $$RewardItemsTableTableManager(_db, _db.rewardItems);
  $$RewardRequestsTableTableManager get rewardRequests =>
      $$RewardRequestsTableTableManager(_db, _db.rewardRequests);
  $$RewardEntriesTableTableManager get rewardEntries =>
      $$RewardEntriesTableTableManager(_db, _db.rewardEntries);
  $$AreaRowsTableTableManager get areaRows =>
      $$AreaRowsTableTableManager(_db, _db.areaRows);
}
