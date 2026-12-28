import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/prevention_types_screen.dart';

import 'account_pages.dart';

/// An admin names the vaccinations and check-ups of the household.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester) =>
      app.show(tester, const PreventionTypesScreen());

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.tap(find.text(text).last);
    await app.settle(tester);
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    final field = find.widgetWithText(TextField, label);
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.pump();
  }

  void tetanus({int? months = 120}) => app.server.preventionTypes.add({
    'id': 7,
    'name': 'Tetanus',
    'kind': 'vaccination',
    'default_interval_months': months,
    'icon': 'syringe',
    'sort_order': 0,
  });

  testWidgets('an empty list says so; it is read with the device', (
    tester,
  ) async {
    await show(tester);

    expect(find.text('Vorsorge-Arten'), findsOneWidget);
    expect(find.text('Noch keine Vorsorge-Art angelegt.'), findsOneWidget);
    expect(app.server.requests, ['GET /health/prevention/types']);
  });

  testWidgets('a new kind is filed with its interval in years', (tester) async {
    await show(tester);

    await tapText(tester, 'Art hinzufügen');
    await type(tester, 'Name', 'Tetanus');
    await type(tester, 'Standard-Intervall', '10');
    await tapText(tester, 'Monate');
    await tapText(tester, 'Jahre');
    await tapText(tester, 'Speichern');

    expect(app.server.preventionChanges, [
      'POST {"name":"Tetanus","kind":"vaccination",'
          '"default_interval_months":120}',
    ]);
    expect(find.text('Vorsorge-Art gespeichert.'), findsOneWidget);
    expect(find.text('Impfung · Alle 10 Jahre'), findsOneWidget);
  });

  testWidgets('a one-off is filed without an interval', (tester) async {
    await show(tester);

    await tapText(tester, 'Art hinzufügen');
    await type(tester, 'Name', 'Masern');
    await tapText(tester, 'Speichern');

    expect(app.server.preventionChanges, [
      'POST {"name":"Masern","kind":"vaccination"}',
    ]);
    expect(find.text('Impfung · Einmalig'), findsOneWidget);
  });

  testWidgets('a change sends the fields, a cleared interval as null', (
    tester,
  ) async {
    tetanus();
    await show(tester);
    expect(find.text('Impfung · Alle 10 Jahre'), findsOneWidget);

    await tapText(tester, 'Tetanus');
    expect(find.text('Art bearbeiten'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
    expect(find.text('Jahre'), findsOneWidget);
    await tapText(tester, 'Impfung');
    await tapText(tester, 'Untersuchung');
    await type(tester, 'Standard-Intervall', '');
    await tapText(tester, 'Speichern');

    expect(app.server.preventionChanges, [
      'PATCH 7 {"name":"Tetanus","kind":"checkup",'
          '"default_interval_months":null}',
    ]);
    expect(find.text('Untersuchung · Einmalig'), findsOneWidget);
  });

  testWidgets('one month and one year read as such', (tester) async {
    tetanus(months: 1);
    app.server.preventionTypes.add({
      'id': 8,
      'name': 'Zahnarzt',
      'kind': 'checkup',
      'default_interval_months': 12,
    });
    app.server.preventionTypes.add({
      'id': 9,
      'name': 'Haut',
      'kind': 'checkup',
      'default_interval_months': 18,
    });
    await show(tester);

    expect(find.text('Impfung · Jeden Monat'), findsOneWidget);
    expect(find.text('Untersuchung · Jedes Jahr'), findsOneWidget);
    expect(find.text('Untersuchung · Alle 18 Monate'), findsOneWidget);
  });

  testWidgets('what does not fit is said at the field', (tester) async {
    await show(tester);

    await tapText(tester, 'Art hinzufügen');
    await type(tester, 'Standard-Intervall', '51');
    await tapText(tester, 'Monate');
    await tapText(tester, 'Jahre');
    await tapText(tester, 'Speichern');

    expect(find.text('Bitte einen Namen angeben.'), findsOneWidget);
    expect(
      find.text('Intervall muss zwischen 1 Monat und 50 Jahren liegen.'),
      findsOneWidget,
    );
    expect(app.server.preventionChanges, isEmpty);
  });

  testWidgets('delete asks first', (tester) async {
    tetanus();
    await show(tester);
    await tapText(tester, 'Tetanus');

    await tester.tap(find.byTooltip('Löschen'));
    await app.settle(tester);
    expect(find.text('Diese Vorsorge-Art wirklich löschen?'), findsOneWidget);
    await tapText(tester, 'Löschen');

    expect(app.server.preventionChanges, ['DELETE 7']);
    expect(find.text('Vorsorge-Art gelöscht.'), findsOneWidget);
    expect(find.text('Noch keine Vorsorge-Art angelegt.'), findsOneWidget);
  });

  testWidgets('a kind deleted meanwhile counts as deleted', (tester) async {
    tetanus();
    await show(tester);
    await tapText(tester, 'Tetanus');
    app.server.preventionTypes.clear();

    await tester.tap(find.byTooltip('Löschen'));
    await app.settle(tester);
    await tapText(tester, 'Löschen');

    expect(find.text('Vorsorge-Art gelöscht.'), findsOneWidget);
  });

  testWidgets('a kind deleted meanwhile cannot be changed', (tester) async {
    tetanus();
    await show(tester);
    await tapText(tester, 'Tetanus');
    app.server.preventionTypes.clear();

    await type(tester, 'Name', 'Tetanus/Diphtherie');
    await tapText(tester, 'Speichern');

    expect(find.text('Diese Vorsorge-Art gibt es nicht mehr.'), findsOneWidget);
    expect(find.text('Noch keine Vorsorge-Art angelegt.'), findsOneWidget);
  });

  testWidgets('without a connection the form stays', (tester) async {
    await show(tester);
    await tapText(tester, 'Art hinzufügen');
    await type(tester, 'Name', 'Tetanus');
    app.server.offline = true;

    await tapText(tester, 'Speichern');

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(find.text('Art hinzufügen'), findsOneWidget);
    expect(find.text('Tetanus'), findsOneWidget);
  });

  testWidgets('without a connection the page offers to try again', (
    tester,
  ) async {
    tetanus();
    await show(tester);
    app.server.offline = true;
    await tester.tap(find.byTooltip('Zurück'));
    await app.settle(tester);
    await tester.tap(find.text('open'));
    await app.settle(tester);

    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    app.server.offline = false;
    await tapText(tester, 'Erneut versuchen');
    expect(find.text('Tetanus'), findsOneWidget);
  });

  testWidgets('speaks English', (tester) async {
    tetanus();
    await app.show(tester, const PreventionTypesScreen(), locale: 'en');

    expect(find.text('Kinds of prevention'), findsOneWidget);
    expect(find.text('Vaccination · Every 10 years'), findsOneWidget);
  });
}
