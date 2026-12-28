import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/permissions_screen.dart';

import 'account_pages.dart';

/// An admin sets what each family role and each member may see and change.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) async {
    await app.show(tester, const PermissionsScreen(), locale: locale);
    // Tall enough for every area the server names.
    tester.view.physicalSize = const Size(800, 4200);
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.tap(find.text(text).last);
    await app.settle(tester);
  }

  /// Chooses [level] in the row of [key].
  Future<void> choose(WidgetTester tester, String key, String level) async {
    final row = find.byKey(ValueKey(key));
    await tester.ensureVisible(row);
    await tester.tap(row);
    await app.settle(tester);
    await tester.tap(find.text(level).last);
    await app.settle(tester);
  }

  String shown(WidgetTester tester, String key) {
    final row = find.byKey(ValueKey(key));
    return tester
        .widgetList<Text>(find.descendant(of: row, matching: find.byType(Text)))
        .map((text) => text.data)
        .join();
  }

  testWidgets('shows the first role with full access', (tester) async {
    await show(tester);

    expect(find.text('Rollen und Rechte'), findsOneWidget);
    expect(find.text('Vater'), findsOneWidget);
    expect(
      find.text('Voller Zugriff auf alle Bereiche und Widgets.'),
      findsOneWidget,
    );
    expect(shown(tester, 'perm-module-budget'), 'Voll');
    expect(
      app.server.requests,
      containsAll(['GET /permissions/catalog', 'GET /permissions/role/dad']),
    );
  });

  testWidgets('a choice saves at once and can be undone', (tester) async {
    await show(tester);

    await choose(tester, 'perm-module-budget', 'Kein Zugriff');

    expect(app.server.permissionChanges, [
      'PUT /permissions/role/dad '
          '{"modules":{"budget":"none"},"widgets":{},"capabilities":{}}',
    ]);
    expect(app.server.roleRights['dad']?['modules'], {'budget': 'none'});
    expect(find.text('Abweichungen: Budget · Kein Zugriff'), findsOneWidget);
    expect(find.text('Rechte für Vater gespeichert.'), findsOneWidget);

    await tester.tap(find.text('Rückgängig'));
    await app.settle(tester);

    expect(
      app.server.permissionChanges.last,
      endsWith(
        '{"modules":{}'
        ',"widgets":{},"capabilities":{}}',
      ),
    );
    expect(app.server.roleRights['dad']?['modules'], isEmpty);
    expect(shown(tester, 'perm-module-budget'), 'Voll');
  });

  testWidgets('choosing another role takes the undo away', (tester) async {
    await show(tester);
    await choose(tester, 'perm-module-budget', 'Kein Zugriff');
    expect(find.text('Rückgängig'), findsOneWidget);

    await tapText(tester, 'Kind');

    expect(find.text('Rückgängig'), findsNothing);
    expect(app.server.roleRights['dad']?['modules'], {'budget': 'none'});
  });

  testWidgets('widgets and further rights open under their area', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('Zyklus'), findsNothing);

    await choose(tester, 'perm-module-health', 'Kein Zugriff');
    final health = find.ancestor(
      of: find.byKey(const ValueKey('perm-module-health')),
      matching: find.byType(Card),
    );
    await tester.tap(
      find.descendant(
        of: health,
        matching: find.text('Widgets und weitere Rechte'),
      ),
    );
    await app.settle(tester);

    // Each widget of the closed area says why it is closed.
    expect(find.text('Zyklus'), findsOneWidget);
    expect(find.text('Bereich gesperrt'), findsNWidgets(4));
    // An area of its own is closed until it is opened.
    expect(find.text('Termine anderer ändern'), findsNothing);
    // The widgets without an area stand at the end.
    expect(find.text('Wetter'), findsOneWidget);

    await choose(tester, 'perm-widget-weather', 'Gesperrt');
    expect(app.server.roleRights['dad']?['widgets'], {'weather': 'none'});
    expect(
      find.text('Abweichungen: Gesundheit · Kein Zugriff, Wetter · Gesperrt'),
      findsOneWidget,
    );
  });

  testWidgets('the role child names the starting rights of new children', (
    tester,
  ) async {
    await show(tester);

    await tapText(tester, 'Kind');

    expect(
      find.textContaining(
        'Kein Zugriff: Budget; Nur lesen: Haushaltshilfe, Entsorgung; '
        'Nicht erlaubt: Fasten verwenden, Löhne und Zahlungen sehen, '
        'Termine anderer ändern, Notizen anderer ändern, '
        'Gegenstände anderer ändern, Kaufpreise sehen, '
        'Reihenfolge der Familie ändern',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a member takes what the role gives unless set otherwise', (
    tester,
  ) async {
    app.server.accounts[1]['family_role'] = 'child';
    app.server.roleRights['child'] = {
      'modules': {'budget': 'read'},
      'widgets': <String, String>{},
      'capabilities': <String, String>{},
    };
    await show(tester);

    await tapText(tester, 'Nach Mitglied');
    // Ada is an admin: nothing to restrict.
    expect(
      find.text(
        'Admins haben immer vollen Zugriff und lassen sich nicht einschränken.',
      ),
      findsOneWidget,
    );

    await tapText(tester, 'Ben');
    expect(shown(tester, 'perm-module-budget'), 'Wie die Rolle (Nur lesen)');
    expect(shown(tester, 'perm-module-tasks'), 'Wie die Rolle (Voll)');
    expect(find.text('Abweichungen: Budget · Nur lesen'), findsOneWidget);

    await choose(tester, 'perm-module-budget', 'Kein Zugriff');
    expect(app.server.memberRights[2]?['modules'], {'budget': 'none'});
    expect(find.text('Rechte für Ben gespeichert.'), findsOneWidget);

    await choose(tester, 'perm-module-budget', 'Wie die Rolle (Nur lesen)');
    expect(app.server.memberRights[2]?['modules'], isEmpty);
  });

  testWidgets('reset asks first and clears the rights', (tester) async {
    app.server.roleRights['dad'] = {
      'modules': {'budget': 'none'},
      'widgets': {'weather': 'none'},
      'capabilities': <String, String>{},
    };
    await show(tester);

    await tapText(tester, 'Auf Standard zurücksetzen');
    expect(
      find.text('Alle Rechte für Vater auf Standard zurücksetzen?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Auf Standard zurücksetzen').last);
    await app.settle(tester);

    expect(app.server.roleRights['dad'], {
      'modules': <String, String>{},
      'widgets': <String, String>{},
      'capabilities': <String, String>{},
    });
    expect(
      find.text('Voller Zugriff auf alle Bereiche und Widgets.'),
      findsOneWidget,
    );
  });

  testWidgets('without a connection a choice goes back', (tester) async {
    await show(tester);
    app.server.offline = true;

    await choose(tester, 'perm-module-budget', 'Kein Zugriff');

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(shown(tester, 'perm-module-budget'), 'Voll');
    expect(app.server.roleRights, isEmpty);
  });

  testWidgets('without a connection the page offers to try again', (
    tester,
  ) async {
    await show(tester);
    app.server.offline = true;
    await tester.tap(find.byTooltip('Zurück'));
    await app.settle(tester);
    await tester.tap(find.text('open'));
    await app.settle(tester);

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    app.server.offline = false;
    await tester.tap(find.text('Erneut versuchen'));
    await app.settle(tester);
    expect(shown(tester, 'perm-module-budget'), 'Voll');
  });

  testWidgets('speaks English', (tester) async {
    await show(tester, locale: 'en');

    expect(find.text('Roles and rights'), findsOneWidget);
    expect(find.text('Full access to all areas and widgets.'), findsOneWidget);
    expect(shown(tester, 'perm-module-budget'), 'Full');
  });
}
