import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/core/admin/admin_unlock.dart';
import 'package:yuvomi_mobile/core/areas/area_store.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/members/member_pictures.dart';
import 'package:yuvomi_mobile/features/admin/member_order_screen.dart';

import 'account_pages.dart';

/// An admin sets the one order of the household's members.
void main() {
  late AccountPages app;

  setUp(() {
    app = AccountPages();
    app.server.members.add({
      'id': 3,
      'display_name': 'Cleo',
      'avatar_color': '#30D158',
      'sort_order': null,
    });
  });

  Future<void> show(WidgetTester tester) async {
    // The members the tasks know, as the sync kept them.
    for (final (id, name) in [(1, 'Ada'), (2, 'Ben'), (3, 'Cleo')]) {
      await app.db
          .into(app.db.members)
          .insert(
            MembersCompanion.insert(
              id: Value(id),
              displayName: name,
              avatarColor: '#FF2D55',
            ),
          );
    }
    await app.show(tester, const MemberOrderScreen());
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  List<String> shown(WidgetTester tester) => [
    for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
      (tile.title! as Text).data!,
  ];

  /// Drags the member [name] up by [places].
  Future<void> raise(WidgetTester tester, String name, int places) async {
    final handle = find.descendant(
      of: find.widgetWithText(ListTile, name),
      matching: find.byIcon(Icons.drag_handle),
    );
    final height = tester.getSize(find.widgetWithText(ListTile, name)).height;
    await tester.timedDrag(
      handle,
      Offset(0, -height * places - height / 2),
      const Duration(milliseconds: 600),
    );
    await app.settle(tester);
  }

  testWidgets('the members in the household order, each with a handle', (
    tester,
  ) async {
    await show(tester);

    expect(find.text('Reihenfolge der Mitglieder'), findsOneWidget);
    expect(find.textContaining('gilt im ganzen Haushalt'), findsOneWidget);
    expect(shown(tester), ['Ada', 'Ben', 'Cleo']);
    expect(find.byIcon(Icons.drag_handle), findsNWidgets(3));

    await done(tester);
  });

  testWidgets('a drag sends the whole order with the administration and '
      'the device follows at once', (tester) async {
    await show(tester);

    await raise(tester, 'Cleo', 2);

    expect(app.server.memberOrders, 1);
    expect([for (final m in app.server.members) m['id']], [3, 1, 2]);
    expect(shown(tester), ['Cleo', 'Ada', 'Ben']);
    final kept = (await tester.runAsync(
      () => AreaStore(app.db).watch(membersArea).first,
    ))!;
    expect(
      {for (final row in kept) row['id']: row['sort_order']},
      {3: 1, 1: 2, 2: 3},
    );
    final rows = (await tester.runAsync(
      () => app.db.select(app.db.members).get(),
    ))!;
    expect({for (final row in rows) row.id: row.sortOrder}, {3: 1, 1: 2, 2: 3});

    await done(tester);
  });

  testWidgets('where someone joined meanwhile the list is read anew', (
    tester,
  ) async {
    await show(tester);
    app.server.members.add({
      'id': 4,
      'display_name': 'Dora',
      'avatar_color': '#0A84FF',
      'sort_order': null,
    });

    await raise(tester, 'Cleo', 2);

    expect(app.server.memberOrders, 0);
    expect(find.textContaining('inzwischen geändert'), findsOneWidget);
    expect(shown(tester), ['Ada', 'Ben', 'Cleo', 'Dora']);

    await done(tester);
  });

  testWidgets('without a connection the order stays as it was', (tester) async {
    await show(tester);
    app.server.offline = true;

    await raise(tester, 'Cleo', 2);

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(shown(tester), ['Ada', 'Ben', 'Cleo']);
    expect(app.server.memberOrders, 0);

    await done(tester);
  });

  testWidgets('without the administration it says where it opens', (
    tester,
  ) async {
    await show(tester);
    await app.unlock.forget();
    expect(app.admin.stage, AdminStage.none);

    await raise(tester, 'Cleo', 2);

    expect(
      find.text(
        'Die Reihenfolge der Mitglieder legt ein Admin mit angemeldeter '
        'Verwaltung fest (Mehr → Verwaltung).',
      ),
      findsOneWidget,
    );
    expect(shown(tester), ['Ada', 'Ben', 'Cleo']);
    expect(app.server.memberOrders, 0);

    await done(tester);
  });

  testWidgets('a single member has no order and no handle', (tester) async {
    app.server.members.removeRange(1, 3);
    await show(tester);

    expect(find.textContaining('keine Reihenfolge'), findsOneWidget);
    expect(find.byIcon(Icons.drag_handle), findsNothing);

    await done(tester);
  });
}
