import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/look/area_look.dart';
import 'package:yuvomi_mobile/core/theme/app_theme.dart';
import 'package:yuvomi_mobile/core/widgets/icon_tile.dart';
import 'package:yuvomi_mobile/core/widgets/row_group.dart';
import 'package:yuvomi_mobile/core/widgets/search_field.dart';
import 'package:yuvomi_mobile/features/today/quick_create.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// What every page has in common: its main button, its search field, its
/// groups of rows.
void main() {
  for (final brightness in Brightness.values) {
    testWidgets('the main button of a page is a pill in the accent, '
        '${brightness.name}', (tester) async {
      final theme = appTheme(brightness);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () {},
              icon: const Icon(Icons.add),
              label: const Text('Neu'),
            ),
          ),
        ),
      );
      final button = tester.widget<RawMaterialButton>(
        find.byType(RawMaterialButton),
      );
      expect(button.fillColor, theme.colorScheme.primary);
      expect(button.shape, isA<StadiumBorder>());
      expect(
        tester.widget<Icon>(find.byIcon(Icons.add)).color ??
            IconTheme.of(tester.element(find.byIcon(Icons.add))).color,
        theme.colorScheme.onPrimary,
      );
    });
  }

  testWidgets('the title of a page stands at the left, also on an iPhone, '
      'however many buttons stand beside it', (tester) async {
    for (final buttons in const [0, 1, 3]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light)
              .copyWith(platform: TargetPlatform.iOS),
          home: Scaffold(
            appBar: AppBar(
              title: const Text('Mehr'),
              actions: [
                for (var i = 0; i < buttons; i++)
                  IconButton(onPressed: () {}, icon: const Icon(Icons.search)),
              ],
            ),
          ),
        ),
      );
      expect(
        tester.getTopLeft(find.text('Mehr')).dx,
        16,
        reason: '$buttons buttons',
      );
    }
  });

  testWidgets('a group has no edge and sets itself apart by its tone alone', (
    tester,
  ) async {
    final theme = appTheme(Brightness.light);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const Scaffold(
          body: RowGroup(
            children: [
              ListTile(title: Text('Eins')),
              ListTile(title: Text('Zwei')),
              ListTile(title: Text('Drei')),
            ],
          ),
        ),
      ),
    );
    final surface = tester.widget<Material>(
      find.descendant(of: find.byType(Card), matching: find.byType(Material)),
    );
    expect(surface.color, theme.colorScheme.surfaceContainerLow);
    expect(surface.elevation, 0);
    expect((surface.shape! as RoundedRectangleBorder).side, BorderSide.none);
    final lines = tester.widgetList<Divider>(find.byType(Divider));
    expect(lines, hasLength(2));
    // The line begins where the titles do.
    expect(lines.first.indent, 16);
    expect(
      tester.getTopLeft(find.text('Zwei')).dx,
      tester.getTopLeft(find.byType(ListTile).first).dx + 16,
    );
  });

  testWidgets('a field that searches a list is a filled pill; with the '
      'cursor in it the accent draws its edge', (tester) async {
    final theme = appTheme(Brightness.light);
    late InputDecoration decoration;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              decoration = searchDecoration(context, hint: 'Notizen');
              return TextField(decoration: decoration);
            },
          ),
        ),
      ),
    );
    expect(decoration.filled, isTrue);
    expect(decoration.fillColor, theme.colorScheme.surfaceContainerHigh);
    final resting = decoration.enabledBorder! as OutlineInputBorder;
    expect(resting.borderSide, BorderSide.none);
    expect(resting.borderRadius, BorderRadius.circular(28));
    final focused = decoration.focusedBorder! as OutlineInputBorder;
    expect(focused.borderSide.color, theme.colorScheme.primary);
    expect(find.text('Notizen'), findsOneWidget);
    expect(find.byIcon(Icons.search), findsOneWidget);
    // As tall as a finger needs.
    expect(tester.getSize(find.byType(TextField)).height, 48);
  });

  testWidgets('the sheet for something new shows each area on its tile', (
    tester,
  ) async {
    final session = Session(
      server: Uri.parse('https://yuvomi.test'),
      credential: 'device',
      account: const Account(
        user: SessionUser(
          id: 2,
          username: 'ben',
          displayName: 'Ben',
          avatarColor: '#0A84FF',
        ),
        modules: {
          'tasks': 'write',
          'calendar': 'write',
          'shopping': 'write',
          'notes': 'write',
        },
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              floatingActionButton: quickCreateButton(
                context,
                ref,
                session,
                '2027-01-14',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('quick create')));
    await tester.pumpAndSettle();

    Color? tile(String key) => tester
        .widget<IconTile>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(IconTile),
          ),
        )
        .color;
    expect(tile('quick task'), AreaKind.work.light);
    expect(tile('quick event'), AreaKind.time.light);
    expect(tile('quick shopping'), AreaKind.kitchen.light);
    expect(tile('quick note'), AreaKind.records.light);
  });
}
