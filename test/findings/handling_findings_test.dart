import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/widgets/failure_to_top.dart';
import 'package:yuvomi_mobile/core/widgets/keyboard_rest.dart';

void main() {
  group('keyboard after a dialog', () {
    Future<FocusNode> pumpField(
      WidgetTester tester, {
      required bool rest,
    }) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [if (rest) KeyboardRestObserver()],
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  TextField(focusNode: node),
                  TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('ok'),
                          ),
                        ],
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(node.hasFocus, isTrue);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ok'));
      await tester.pumpAndSettle();
      return node;
    }

    testWidgets('the text field does not take the focus back', (tester) async {
      final node = await pumpField(tester, rest: true);
      expect(node.hasFocus, isFalse);
    });

    testWidgets('without the observer it does, which is what it is for', (
      tester,
    ) async {
      final node = await pumpField(tester, rest: false);
      expect(node.hasFocus, isTrue);
    });
  });

  testWidgets('a form rolls to its top when it is refused', (tester) async {
    Object? failure;
    late StateSetter set;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              set = setState;
              return FailureToTop(
                failure: failure,
                child: ListView(
                  children: [
                    if (failure != null) const Text('refused'),
                    for (var i = 0; i < 60; i++)
                      SizedBox(height: 60, child: Text('field $i')),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.drag(find.byType(ListView), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(find.text('field 0'), findsNothing);

    set(() => failure = 'offline');
    await tester.pumpAndSettle();
    expect(find.text('refused'), findsOneWidget);
    expect(find.text('field 0'), findsOneWidget);
  });
}
