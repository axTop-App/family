import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/widgets/square_crop_page.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

/// Choosing the square part of a picture.
void main() {
  /// What the page closed with; [_open] where it has not.
  Object? closed;

  setUp(() => closed = _open);

  /// Opens the page for a picture of [width] by [height] on a screen 400
  /// wide, on which the square is 400 wide as well.
  Future<void> show(
    WidgetTester tester, {
    int width = 400,
    int height = 200,
    String locale = 'de',
  }) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final image = (await tester.runAsync(
      () => createTestImage(width: width, height: height),
    ))!;
    addTearDown(image.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => closed = await Navigator.of(context)
                  .push<ui.Rect>(
                    MaterialPageRoute(
                      builder: (_) => SquareCropPage(image: image),
                    ),
                  ),
              child: const Text('öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('öffnen'));
    await tester.pumpAndSettle();
  }

  final area = find.byKey(const Key('crop-area'));

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.text('Zuschneiden'));
    await tester.pumpAndSettle();
  }

  Future<void> zoom(WidgetTester tester, double to) async {
    tester.widget<Slider>(find.byType(Slider)).onChanged!(to);
    await tester.pump();
  }

  testWidgets('the square is as wide as the screen, and the page says '
      'what to do', (tester) async {
    await show(tester);

    expect(tester.getSize(area), const Size(400, 400));
    expect(find.text('Bild zuschneiden'), findsOneWidget);
    expect(
      find.text(
        'Bild verschieben und vergrößern. Der Kreis zeigt, was vom Foto zu '
        'sehen ist.',
      ),
      findsOneWidget,
    );
    expect(find.text('Zoom'), findsOneWidget);
  });

  testWidgets('without a move the part is the middle of the '
      'picture', (tester) async {
    await show(tester);

    await confirm(tester);

    expect(closed, const ui.Rect.fromLTWH(100, 0, 200, 200));
  });

  testWidgets('a picture that stands upright is cut in the middle as '
      'well', (tester) async {
    await show(tester, width: 300, height: 600);

    await confirm(tester);

    expect(closed, const ui.Rect.fromLTWH(0, 150, 300, 300));
  });

  testWidgets('moving the picture moves the part against it', (tester) async {
    await show(tester);

    // 400 on the screen show 200 of the picture: 100 are 50.
    await tester.drag(area, const Offset(-100, 0));
    await tester.pump();
    await confirm(tester);

    expect(closed, const ui.Rect.fromLTWH(150, 0, 200, 200));
  });

  testWidgets('the picture cannot be moved out of the square', (tester) async {
    await show(tester);

    await tester.drag(area, const Offset(350, 300));
    await tester.pump();
    await confirm(tester);

    expect(closed, const ui.Rect.fromLTWH(0, 0, 200, 200));
  });

  testWidgets('the slider enlarges around the middle; the part can then be '
      'moved up and down as well', (tester) async {
    await show(tester);

    await zoom(tester, 2);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 2);
    // 400 on the screen now show 100 of the picture: 80 are 20.
    await tester.drag(area, const Offset(0, -80));
    await tester.pump();
    await confirm(tester);

    expect(closed, const ui.Rect.fromLTWH(150, 70, 100, 100));
  });

  testWidgets('two fingers enlarge the picture, at most four '
      'times', (tester) async {
    await show(tester);
    final middle = tester.getCenter(area);

    final one = await tester.startGesture(middle - const Offset(20, 0));
    final two = await tester.startGesture(middle + const Offset(20, 0));
    await tester.pump();
    await one.moveTo(middle - const Offset(40, 0));
    await two.moveTo(middle + const Offset(40, 0));
    await tester.pump();
    expect(tester.widget<Slider>(find.byType(Slider)).value, 2);

    // Five times as far apart as at first: four is the most.
    await one.moveTo(middle - const Offset(100, 0));
    await two.moveTo(middle + const Offset(100, 0));
    await tester.pump();
    await one.up();
    await two.up();
    expect(tester.widget<Slider>(find.byType(Slider)).value, 4);
    await confirm(tester);

    // Reckoned step by step, so up to a rounding.
    expect(
      closed,
      rectMoreOrLessEquals(
        const ui.Rect.fromLTWH(175, 75, 50, 50),
        epsilon: 1e-6,
      ),
    );
  });

  testWidgets('making it smaller again brings the part back inside the '
      'picture', (tester) async {
    await show(tester);
    await zoom(tester, 4);
    // 400 on the screen show 50 of the picture: its middle is now 50 to
    // the right of and 50 below the middle of the picture.
    await tester.drag(area, const Offset(-400, -400));
    await tester.pump();

    await zoom(tester, 1);
    await confirm(tester);

    // Still to the right, and no longer below: the part is as high as the
    // picture.
    expect(closed, const ui.Rect.fromLTWH(150, 0, 200, 200));
  });

  testWidgets('going back closes without a part', (tester) async {
    await show(tester);
    await tester.drag(area, const Offset(-100, 0));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(closed, isNull);
    expect(find.text('öffnen'), findsOneWidget);
  });

  testWidgets('the page speaks English as well', (tester) async {
    await show(tester, locale: 'en');

    expect(find.text('Crop picture'), findsOneWidget);
    expect(find.text('Crop'), findsOneWidget);
    expect(
      find.text(
        'Move and enlarge the picture. The circle shows what is seen of '
        'the photo.',
      ),
      findsOneWidget,
    );
  });
}

const _open = Object();
