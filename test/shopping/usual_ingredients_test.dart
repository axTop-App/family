import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/meals/meal_writer.dart';
import 'package:yuvomi_mobile/features/meals/meals_providers.dart';
import 'package:yuvomi_mobile/features/recipes/recipes_providers.dart';
import 'package:yuvomi_mobile/features/shopping/usual_ingredients_screen.dart';
import 'package:yuvomi_mobile/l10n/app_localizations_de.dart';

import '../account/account_pages.dart';

/// What the household usually has at home, and what is said of it.
void main() {
  final l = AppLocalizationsDe();

  group('the page', () {
    late AccountPages pages;

    setUp(() => pages = AccountPages(modules: const {'shopping': 'write'}));

    Finder key(String key) => find.byKey(ValueKey(key));
    List<String> held() => [
      for (final u in pages.server.usualIngredients) u['name'] as String,
    ];

    testWidgets('adds by name, sorted, and removes', (tester) async {
      pages.server.addUsual('Salz');
      await pages.show(tester, const UsualIngredientsScreen());
      expect(find.text('Meist zu Hause'), findsOneWidget);
      expect(find.text('Salz'), findsOneWidget);

      await tester.enterText(key('usual name'), ' Öl ');
      await tester.tap(key('usual add'));
      await tester.pumpAndSettle();
      await tester.enterText(key('usual name'), 'pfeffer');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(held(), ['Salz', 'Öl', 'pfeffer']);
      expect(tester.widget<TextField>(key('usual name')).controller!.text, '');
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('pfeffer'), lessThan(top('Salz')));

      await tester.tap(find.byTooltip('Salz entfernen'));
      await tester.pumpAndSettle();
      expect(find.text('Salz'), findsNothing);
      expect(held(), ['Öl', 'pfeffer']);
    });

    testWidgets('one that is there already stays once', (tester) async {
      pages.server.addUsual('Salz');
      await pages.show(tester, const UsualIngredientsScreen());
      await tester.enterText(key('usual name'), 'SALZ');
      await tester.tap(key('usual add'));
      await tester.pumpAndSettle();
      expect(find.text('Salz'), findsOneWidget);
      expect(find.text('SALZ'), findsNothing);
      expect(key('usual error'), findsNothing);
    });

    testWidgets('an empty name sends nothing', (tester) async {
      await pages.show(tester, const UsualIngredientsScreen());
      expect(find.text('Noch keine Zutaten markiert.'), findsOneWidget);
      await tester.enterText(key('usual name'), '  ');
      await tester.tap(key('usual add'));
      await tester.pumpAndSettle();
      expect(
        pages.server.requests.where((r) => r.startsWith('POST /shopping')),
        isEmpty,
      );
    });

    testWidgets('one somebody else removed is simply gone', (tester) async {
      pages.server.addUsual('Salz');
      await pages.show(tester, const UsualIngredientsScreen());
      pages.server.usualIngredients.clear();
      await tester.tap(find.byTooltip('Salz entfernen'));
      await tester.pumpAndSettle();
      expect(find.text('Salz'), findsNothing);
      expect(key('usual error'), findsNothing);
    });

    testWidgets('without a connection nothing changes and it says so', (
      tester,
    ) async {
      pages.server.addUsual('Salz');
      await pages.show(tester, const UsualIngredientsScreen());
      pages.server.offline = true;
      await tester.enterText(key('usual name'), 'Öl');
      await tester.tap(key('usual add'));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(key('usual error')).data, l.adminErrorOffline);
      expect(
        tester.widget<TextField>(key('usual name')).controller!.text,
        'Öl',
      );
      await tester.tap(find.byTooltip('Salz entfernen'));
      await tester.pumpAndSettle();
      expect(find.text('Salz'), findsOneWidget);
    });

    testWidgets('not read, it can be tried again', (tester) async {
      pages.server
        ..addUsual('Salz')
        ..offline = true;
      await pages.show(tester, const UsualIngredientsScreen(), signedOut: true);
      expect(find.text(l.adminErrorOffline), findsOneWidget);
      pages.server.offline = false;
      int asked() => pages.server.requests
          .where((r) => r.startsWith('GET /shopping/usual'))
          .length;
      // At once, not when it would be tried again by itself.
      final before = asked();
      await tester.tap(find.text(l.retry));
      await tester.pump();
      expect(asked(), before + 1);
      await tester.pumpAndSettle();
      expect(find.text('Salz'), findsOneWidget);
    });
  });

  group('what is said', () {
    test('why nothing went onto a list', () {
      String text(int skipped, int usual) => nothingTransferredText(
        l,
        skipped: skipped,
        usual: usual,
        none: 'nichts da',
      );
      expect(text(0, 0), 'nichts da');
      expect(text(2, 0), 'Alle Zutaten stehen schon auf der Liste.');
      expect(
        text(0, 1),
        'Nichts zu übernehmen: Was noch offen ist, ist meist zu Hause.',
      );
      expect(
        text(1, 2),
        '1 stand schon darauf. 2 weggelassen (meist zu Hause).',
      );
    });

    test('how many were left out beside those that went on', () {
      const MealTransfer went = (
        failure: null,
        added: [4],
        raised: [],
        ingredients: [9],
        transferred: 1,
        skipped: 0,
        usual: 2,
      );
      expect(
        mealTransferText(l, went, 'Markt'),
        '1 Zutat auf Markt übernommen. 2 weggelassen (meist zu Hause).',
      );
    });
  });
}
