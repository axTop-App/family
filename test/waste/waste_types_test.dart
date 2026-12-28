import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/waste/waste_pickups.dart';
import 'package:yuvomi_mobile/core/waste/waste_types.dart';

/// The kinds of waste as the device reads them, and what a sheet may send.
void main() {
  Map<String, dynamic> row(
    int id,
    String name, {
    int order = 0,
    Object? archived = 0,
    Object? color = '#3B82F6',
  }) => {
    'id': id,
    'name': name,
    'icon': 'recycle',
    'color': color,
    'archived': archived,
    'sort_order': order,
  };

  test('reads a kind with its colour, icon and place', () {
    final type = WasteType.fromRow(row(4, 'Wertstoff', order: 3))!;

    expect(type.id, 4);
    expect(type.name, 'Wertstoff');
    expect(type.color, '#3B82F6');
    expect(type.icon, 'recycle');
    expect(type.sortOrder, 3);
    expect(type.archived, isFalse);
    expect(WasteType.fromRow(row(5, 'Glas', archived: 1))!.archived, isTrue);
    expect(wasteRowId(row(4, 'Wertstoff')), 'type:4');
  });

  test('lists the kinds in the order of the household, by id where two '
      'hold one place, and leaves out what is no kind', () {
    final kinds = wasteKindsOf([
      row(3, 'Glas', order: 2),
      row(2, 'Papier', order: 1),
      row(1, 'Restmüll', order: 1),
      // A collection and a reminder setting.
      {'key': '1:2026-12-14', 'date_key': '2026-12-14', 'type_id': 1},
      {'type_id': 1, 'type_name': 'Restmüll', 'enabled': false},
      // Unreadable.
      {'id': 9, 'name': 7, 'sort_order': 0},
      {'id': 10, 'name': 'Ohne Platz'},
    ]);

    expect(
      [for (final kind in kinds) kind.name],
      ['Restmüll', 'Papier', 'Glas'],
    );
  });

  test('a kind without a colour gets the one a new kind starts with', () {
    expect(
      WasteType.fromRow(row(1, 'Restmüll', color: null))!.color,
      wasteTypeColorDefault,
    );
  });

  test('a draft needs a name of at most a hundred signs', () {
    expect(
      const WasteTypeDraft(name: '  ', color: '#78808C').nameMissing,
      isTrue,
    );
    expect(
      WasteTypeDraft(name: 'n' * 100, color: '#78808C').nameTooLong,
      isFalse,
    );
    expect(
      WasteTypeDraft(name: 'n' * 101, color: '#78808C').nameTooLong,
      isTrue,
    );
    expect(
      const WasteTypeDraft(name: ' Glas ', color: '#059669').print,
      const WasteTypeDraft(name: 'Glas', color: '#059669').print,
    );
  });

  test('every preset has a colour of the palette', () {
    for (final preset in WasteTypePreset.values) {
      expect(wasteTypeColors, contains(preset.color));
    }
    expect(wasteTypeColors, contains(wasteTypeColorDefault));
  });
}
