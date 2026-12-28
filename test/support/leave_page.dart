import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_server.dart';

/// Lets [server] take two seconds over the next requests that start with
/// [method], runs [act], which sends one, and leaves the page while it is
/// on its way: by [leave], or else by putting another one in its place.
/// Afterwards the answer has arrived.
Future<void> leaveDuring(
  WidgetTester tester,
  FakeServer server,
  String method,
  Future<void> Function() act, {
  void Function()? leave,
}) async {
  var waiting = 0;
  server.onRequest = (request) async {
    if (!request.startsWith(method)) return;
    waiting++;
    await Future<void>.delayed(const Duration(seconds: 2));
    waiting--;
  };
  await act();
  Future<void> frames(int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  await frames(20);
  expect(waiting, 1, reason: 'the request is on its way');
  if (leave != null) {
    leave();
  } else {
    tester
        .state<NavigatorState>(find.byType(Navigator).last)
        .pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('anderswo')),
          ),
        )
        .ignore();
  }
  // A page is only gone once it has faded out.
  await frames(50);
  expect(waiting, 1, reason: 'the page was left before the answer');
  server.onRequest = null;
  await tester.pump(const Duration(seconds: 3));
  // What goes on without the page, such as a sync, takes its time.
  await frames(50);
  await tester.pumpAndSettle();
  expect(waiting, 0);
}
