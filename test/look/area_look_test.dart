import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/area_order.dart';
import 'package:yuvomi_mobile/core/look/area_look.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_origins.dart';
import 'package:yuvomi_mobile/core/theme/app_theme.dart';
import 'package:yuvomi_mobile/core/widgets/icon_tile.dart';

/// How far apart two colours are for the eye, from 1 (the same) to 21.
double _contrast(Color a, Color b) {
  double light(Color c) {
    double channel(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(c.r) +
        0.7152 * channel(c.g) +
        0.0722 * channel(c.b);
  }

  final (high, low) = light(a) > light(b)
      ? (light(a), light(b))
      : (light(b), light(a));
  return (high + 0.05) / (low + 0.05);
}

/// One icon and one colour for an area, wherever the app names it.
void main() {
  test('every area has its kind; the four of the kitchen share one', () {
    for (final area in WebArea.values) {
      final kind = areaKind(areaName(area));
      if (area == WebArea.settings) {
        expect(kind, AreaKind.neutral);
      } else {
        expect(kind, isNot(AreaKind.neutral), reason: area.name);
      }
    }
    for (final area in [
      WebArea.meals,
      WebArea.recipes,
      WebArea.shopping,
      WebArea.pantry,
    ]) {
      expect(areaKind(areaName(area)), AreaKind.kitchen);
    }
    expect(areaKind(kitchen), AreaKind.kitchen);
    expect(areaKind('something new'), AreaKind.neutral);
  });

  test('the kinds are the web app\'s: tasks, housekeeping, waste and rewards '
      'are work, notes, documents and inventory are records', () {
    expect(areaKind('calendar'), AreaKind.time);
    expect(areaKind('schedule'), AreaKind.time);
    for (final name in ['tasks', 'housekeeping', 'waste', 'rewards']) {
      expect(areaKind(name), AreaKind.work, reason: name);
    }
    for (final name in ['notes', 'documents', 'inventory']) {
      expect(areaKind(name), AreaKind.records, reason: name);
    }
    expect(areaKind('contacts'), AreaKind.people);
    expect(areaKind('birthdays'), AreaKind.people);
    expect(areaKind('health'), AreaKind.health);
    expect(areaKind('budget'), AreaKind.money);
  });

  test('every area has an icon of its own', () {
    final icons = {for (final area in WebArea.values) areaIcon(area)};
    expect(icons, hasLength(WebArea.values.length));
    expect(icons, isNot(contains(kitchenIcon)));
  });

  for (final brightness in Brightness.values) {
    testWidgets('on its tile an icon stands out, ${brightness.name}', (
      tester,
    ) async {
      final theme = appTheme(brightness);
      for (final kind in AreaKind.values) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Card(
              child: IconTile(Icons.circle, color: kind.of(brightness)),
            ),
          ),
        );
        final tile = tester.widget<Container>(
          find.descendant(
            of: find.byType(IconTile),
            matching: find.byType(Container),
          ),
        );
        final wash = (tile.decoration! as BoxDecoration).color!;
        final ground = Color.alphaBlend(
          wash,
          theme.colorScheme.surfaceContainerLow,
        );
        final icon = tester.widget<Icon>(find.byType(Icon));
        expect(icon.color, kind.of(brightness));
        // What a sign needs against its ground to be told apart.
        expect(
          _contrast(icon.color!, ground),
          greaterThanOrEqualTo(3),
          reason: '${kind.name} ${brightness.name}',
        );
      }
    });
  }

  testWidgets('without a colour a tile takes the quiet tone of the page', (
    tester,
  ) async {
    final theme = appTheme(Brightness.light);
    await tester.pumpWidget(
      MaterialApp(theme: theme, home: const IconTile(Icons.tune)),
    );
    expect(
      tester.widget<Icon>(find.byType(Icon)).color,
      theme.colorScheme.onSurfaceVariant,
    );
  });
}
