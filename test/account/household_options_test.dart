import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/account/household_options.dart';
import 'package:yuvomi_mobile/core/account/own_defaults.dart'
    show eventLengthKey;
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/budget/budget.dart' show budgetModeKey;
import 'package:yuvomi_mobile/core/health/cycle.dart' show cycleShownKey;
import 'package:yuvomi_mobile/core/today/countdowns.dart'
    show countdownGraceKey;
import 'package:yuvomi_mobile/features/admin/household_options_screen.dart';

import 'account_pages.dart';

/// An admin sets what counts for the whole household in the parts of the
/// web app, as measured on 19.12.2026.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester) =>
      app.show(tester, const HouseholdOptionsScreen());

  Finder option(String name) => find.byKey(ValueKey('option $name'));

  bool on(WidgetTester tester, String name) =>
      tester.widget<SwitchListTile>(option(name)).value;

  Future<void> flip(WidgetTester tester, String name) async {
    await tester.scrollUntilVisible(
      option(name),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(option(name));
    await app.settle(tester);
  }

  Future<String?> meta(WidgetTester tester, String key) =>
      tester.runAsync<String?>(() => app.db.readMeta(key));

  test('the options are read with the defaults of the server', () {
    final none = HouseholdOptions.of(const {});
    expect(none.personalBudgets, isFalse);
    expect(none.cycle, isTrue);
    expect(none.paymentTasks, isFalse);
    expect(none.subtasksExpanded, isFalse);
    expect(none.hiddenTemplates, isEmpty);
    expect(none.eventLength, 60);

    final set = HouseholdOptions.of(const {
      'budget_mode': 'personal',
      'health_cycle_enabled': false,
      'housekeeping_payment_tasks': true,
      'tasks_subtasks_expanded': true,
      'schedule_hidden_templates': ['school'],
      'calendar_default_duration': 45,
    });
    expect(set.personalBudgets, isTrue);
    expect(set.cycle, isFalse);
    expect(set.paymentTasks, isTrue);
    expect(set.subtasksExpanded, isTrue);
    expect(set.hiddenTemplates, {'school'});
    expect(set.eventLength, 45);
    // One template is sent with the others, as the web app does.
    expect(set.showTemplate('work', false), {
      'schedule_hidden_templates': ['work', 'school'],
    });
    expect(set.showTemplate('school', true), {
      'schedule_hidden_templates': <String>[],
    });
  });

  testWidgets('shows what the household has set', (tester) async {
    app.server
      ..paymentTasks = true
      ..hiddenTemplates = ['university'];
    await show(tester);

    expect(find.text('Haushaltsoptionen'), findsOneWidget);
    expect(on(tester, 'budget'), isFalse);
    expect(on(tester, 'cycle'), isTrue);
    expect(on(tester, 'payment tasks'), isTrue);
    expect(on(tester, 'subtasks'), isFalse);
    await tester.scrollUntilVisible(
      option('template university'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(on(tester, 'template work'), isTrue);
    expect(on(tester, 'template university'), isFalse);
    expect(find.textContaining('Wirkt in der Web-App'), findsNothing);
  });

  testWidgets('personal budgets are saved at once with the administration '
      'and the device follows', (tester) async {
    await show(tester);

    await flip(tester, 'budget');

    expect(app.server.budgetMode, 'personal');
    expect(app.server.optionBodies.single, {'budget_mode': 'personal'});
    expect(find.text('Budget-Modus gespeichert'), findsOneWidget);
    expect(on(tester, 'budget'), isTrue);
    expect(await meta(tester, budgetModeKey), 'personal');
  });

  testWidgets('the cycle off for the household hides it on the device', (
    tester,
  ) async {
    await show(tester);

    await flip(tester, 'cycle');

    expect(app.server.cycleHousehold, isFalse);
    expect(find.text('Zyklus-Einstellung gespeichert.'), findsOneWidget);
    expect(await meta(tester, cycleShownKey), '0');
  });

  testWidgets('payment tasks and subtasks', (tester) async {
    await show(tester);

    await flip(tester, 'payment tasks');
    expect(app.server.paymentTasks, isTrue);
    await flip(tester, 'subtasks');
    expect(app.server.subtasksExpanded, isTrue);
    expect(app.server.optionBodies, [
      {'housekeeping_payment_tasks': true},
      {'tasks_subtasks_expanded': true},
    ]);
  });

  testWidgets('a template is hidden and shown again with the whole list', (
    tester,
  ) async {
    app.server.hiddenTemplates = ['university'];
    await show(tester);

    await flip(tester, 'template school');
    expect(app.server.hiddenTemplates, ['school', 'university']);
    expect(find.text('Schnellstart-Vorlagen gespeichert.'), findsOneWidget);
    await flip(tester, 'template university');
    expect(app.server.hiddenTemplates, ['school']);
    expect(on(tester, 'template university'), isTrue);
  });

  testWidgets('the length of a new event', (tester) async {
    await show(tester);
    await tester.scrollUntilVisible(
      find.text('60\u00a0Min.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );

    await tester.tap(find.text('60\u00a0Min.'));
    await app.settle(tester);
    await tester.tap(find.text('45\u00a0Min.').last);
    await app.settle(tester);

    expect(app.server.defaultDuration, 45);
    expect(find.text('Standard-Termindauer gespeichert.'), findsOneWidget);
    expect(await meta(tester, eventLengthKey), '45');
  });

  testWidgets('a length the web app does not offer stays in the list', (
    tester,
  ) async {
    app.server.defaultDuration = 20;
    await show(tester);
    await tester.scrollUntilVisible(
      find.text('20\u00a0Min.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('20\u00a0Min.'), findsOneWidget);
  });

  testWidgets('without a connection it says so and tries again', (
    tester,
  ) async {
    await show(tester);
    app.server.offline = true;
    await tester.tap(find.byType(BackButton));
    await app.settle(tester);
    await tester.tap(find.text('open'));
    await app.settle(tester);

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    app.server.offline = false;
    await tester.tap(find.text('Erneut versuchen'));
    await app.settle(tester);
    expect(option('budget'), findsOneWidget);
  });

  testWidgets('without the administration it says where it opens and '
      'shows what the server keeps', (tester) async {
    await show(tester);
    await app.unlock.forget();
    expect(app.admin.stage, AdminStage.none);

    await flip(tester, 'budget');

    expect(
      find.text(
        'Haushaltsoptionen stellt ein Admin mit angemeldeter Verwaltung ein '
        '(Mehr → Verwaltung).',
      ),
      findsOneWidget,
    );
    expect(on(tester, 'budget'), isFalse);
    expect(app.server.budgetMode, 'shared');
  });

  group('the grace period of the countdowns', () {
    test('is read as the web app reads it', () {
      expect(HouseholdOptions.of(const {}).graceDays, 7);
      expect(
        HouseholdOptions.of(const {'countdown_grace_days': 0}).graceDays,
        0,
      );
      expect(parseGraceDays(' 3 '), 3);
      expect(parseGraceDays('0'), 0);
      expect(parseGraceDays('90'), 90);
      expect(parseGraceDays(''), null);
      expect(parseGraceDays('91'), null);
      expect(parseGraceDays('-1'), null);
      expect(parseGraceDays('zwei'), null);
    });

    final field = find.byKey(const ValueKey('option grace days'));

    Future<void> type(WidgetTester tester, String text) async {
      await tester.scrollUntilVisible(
        field,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(field, text);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await app.settle(tester);
    }

    String shown(WidgetTester tester) =>
        tester.widget<TextField>(field).controller!.text;

    testWidgets('is saved when confirmed and used at once', (tester) async {
      await show(tester);
      await tester.scrollUntilVisible(
        field,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Stichtage'), findsOneWidget);
      expect(shown(tester), '7');

      await type(tester, '3');

      expect(app.server.countdownGrace, 3);
      expect(find.text('Nachfrist gespeichert.'), findsOneWidget);
      expect(await meta(tester, countdownGraceKey), '3');
      expect(app.server.optionBodies.last, {'countdown_grace_days': 3});
    });

    testWidgets('is saved when the field is left', (tester) async {
      await show(tester);
      await tester.scrollUntilVisible(
        field,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(field, '0');
      FocusManager.instance.primaryFocus?.unfocus();
      await app.settle(tester);

      expect(app.server.countdownGrace, 0);
    });

    testWidgets('an empty field or one beyond 90 is refused unsent', (
      tester,
    ) async {
      await show(tester);
      final before = app.server.optionBodies.length;

      await type(tester, '');
      expect(
        find.text('Bitte eine ganze Zahl zwischen 0 und 90 eingeben.'),
        findsOneWidget,
      );
      await type(tester, '91');
      expect(
        find.text('Bitte eine ganze Zahl zwischen 0 und 90 eingeben.'),
        findsOneWidget,
      );
      expect(app.server.optionBodies.length, before);
      expect(app.server.countdownGrace, 7);
    });

    testWidgets('the same value sends nothing', (tester) async {
      await show(tester);
      final before = app.server.optionBodies.length;
      await type(tester, '7');
      expect(app.server.optionBodies.length, before);
      expect(find.text('Nachfrist gespeichert.'), findsNothing);
    });

    testWidgets('without the administration it shows the server value '
        'again', (tester) async {
      await show(tester);
      await app.unlock.forget();

      await type(tester, '3');

      expect(
        find.text(
          'Haushaltsoptionen stellt ein Admin mit angemeldeter Verwaltung '
          'ein (Mehr → Verwaltung).',
        ),
        findsOneWidget,
      );
      expect(shown(tester), '7');
      expect(app.server.countdownGrace, 7);
    });
  });

  group('the name of the instance', () {
    final field = find.byKey(const ValueKey('option app name'));
    final save = find.byKey(const ValueKey('option app name save'));
    final reset = find.byKey(const ValueKey('option app name reset'));

    String shown(WidgetTester tester) =>
        tester.widget<TextField>(field).controller!.text;

    bool canSave(WidgetTester tester) =>
        tester.widget<FilledButton>(save).onPressed != null;

    test('is read as the server names it', () {
      expect(HouseholdOptions.of(const {}).appName, 'Yuvomi');
      expect(
        HouseholdOptions.of(const {'app_name': ' Familie Probe '}).appName,
        'Familie Probe',
      );
      expect(HouseholdOptions.of(const {'app_name': ''}).appName, 'Yuvomi');
      expect(HouseholdOptions.of(const {'app_name': 5}).appName, 'Yuvomi');
    });

    testWidgets('stands first, with the name the server keeps', (tester) async {
      app.server.appName = 'Familie Probe';
      await show(tester);

      expect(find.text('App-Name'), findsOneWidget);
      expect(find.text('Anwendungsname'), findsOneWidget);
      expect(shown(tester), 'Familie Probe');
      // Nothing to save while it is what the server keeps.
      expect(canSave(tester), isFalse);
    });

    testWidgets('"Speichern" sends it trimmed and says so', (tester) async {
      await show(tester);
      expect(shown(tester), 'Yuvomi');

      await tester.enterText(field, '  Familie Probe  ');
      await tester.pump();
      expect(canSave(tester), isTrue);
      await tester.tap(save);
      await app.settle(tester);

      expect(app.server.optionBodies.last, {'app_name': 'Familie Probe'});
      expect(app.server.appName, 'Familie Probe');
      expect(find.text('Anwendungsname gespeichert.'), findsOneWidget);
      expect(shown(tester), 'Familie Probe');
      expect(canSave(tester), isFalse);
    });

    testWidgets('confirming on the keyboard saves as well, the same name '
        'sends nothing', (tester) async {
      await show(tester);
      final before = app.server.optionBodies.length;

      await tester.enterText(field, 'Yuvomi ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await app.settle(tester);
      expect(app.server.optionBodies.length, before);
      expect(canSave(tester), isFalse);

      await tester.enterText(field, 'Zuhause');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await app.settle(tester);
      expect(app.server.optionBodies.last, {'app_name': 'Zuhause'});
      expect(app.server.appName, 'Zuhause');
    });

    testWidgets('an empty field gives the server its own name back', (
      tester,
    ) async {
      app.server.appName = 'Familie Probe';
      await show(tester);

      await tester.enterText(field, '   ');
      await tester.pump();
      await tester.tap(save);
      await app.settle(tester);

      expect(app.server.optionBodies.last, {'app_name': ''});
      expect(app.server.appName, 'Yuvomi');
      expect(shown(tester), 'Yuvomi');
    });

    testWidgets('"Auf Original zurücksetzen" does the same, whatever is '
        'typed', (tester) async {
      app.server.appName = 'Familie Probe';
      await show(tester);
      await tester.enterText(field, 'Halb getippt');
      await tester.pump();

      await tester.tap(reset);
      await app.settle(tester);

      expect(app.server.optionBodies.last, {'app_name': ''});
      expect(app.server.appName, 'Yuvomi');
      expect(shown(tester), 'Yuvomi');
      expect(find.text('Anwendungsname gespeichert.'), findsOneWidget);
    });

    testWidgets('takes no more than the 60 characters of the web app', (
      tester,
    ) async {
      await show(tester);

      await tester.enterText(field, 'x' * 80);
      await tester.pump();

      expect(shown(tester), 'x' * 60);
    });

    testWidgets('without the administration it says where it opens and '
        'keeps what was typed', (tester) async {
      await show(tester);
      await app.unlock.forget();

      await tester.enterText(field, 'Familie Probe');
      await tester.pump();
      await tester.tap(save);
      await app.settle(tester);

      expect(
        find.text(
          'Haushaltsoptionen stellt ein Admin mit angemeldeter Verwaltung '
          'ein (Mehr → Verwaltung).',
        ),
        findsOneWidget,
      );
      expect(app.server.appName, 'Yuvomi');
      expect(shown(tester), 'Familie Probe');
      expect(canSave(tester), isTrue);
    });

    testWidgets('a change elsewhere on the page leaves the name alone', (
      tester,
    ) async {
      await show(tester);
      await tester.enterText(field, 'Halb getippt');
      await tester.pump();

      await flip(tester, 'budget');

      expect(app.server.appName, 'Yuvomi');
      await tester.scrollUntilVisible(
        field,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(shown(tester), 'Halb getippt');
    });
  });
}
