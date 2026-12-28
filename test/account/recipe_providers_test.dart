import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yuvomi_mobile/features/admin/recipe_providers_screen.dart';

import 'account_pages.dart';

/// An admin connects Mealie or Tandoor and syncs the recipes.
void main() {
  late AccountPages app;

  setUp(() => app = AccountPages());

  Future<void> show(WidgetTester tester, {String locale = 'de'}) =>
      app.show(tester, const RecipeProvidersScreen(), locale: locale);

  Future<void> tapText(WidgetTester tester, String text) async {
    final found = find.text(text).last;
    await tester.ensureVisible(found);
    await tester.tap(found);
    await app.settle(tester);
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.ensureVisible(field(label));
    await tester.enterText(field(label), text);
    await tester.pump();
  }

  Future<void> fillIn(
    WidgetTester tester, {
    String url = 'https://mealie.example.org',
  }) async {
    await tapText(tester, 'Rezeptdienst hinzufügen');
    await type(tester, 'Name', 'Küche');
    await type(tester, 'Server-URL', url);
    await type(tester, 'API-Token', 'geheim');
  }

  testWidgets('without an account the page says so', (tester) async {
    await show(tester);

    expect(find.text('Rezeptdienste'), findsOneWidget);
    expect(find.textContaining('Mealie- oder Tandoor-Instanz'), findsOne);
    expect(find.text('Noch kein Rezeptdienst verbunden.'), findsOneWidget);
    expect(app.server.requests, contains('GET /recipe-providers/status'));
  });

  testWidgets('an account shows its state; a failed run its reason', (
    tester,
  ) async {
    app.server
      ..connectRecipeProvider(lastSync: '2026-12-12T08:00:00Z')
      ..connectRecipeProvider(
        name: 'Tandoor',
        provider: 'tandoor',
        url: 'https://tandoor.example.org',
        lastSync: '2026-12-12T08:00:00Z',
        lastErrorReason: 'recipe_providers_sync_http_status',
        lastErrorStatus: 500,
      )
      ..connectRecipeProvider(
        name: 'Alt',
        url: 'https://alt.example.org',
        enabled: false,
      );
    await show(tester);

    expect(
      find.textContaining('Verbunden\nMealie\nLetzte Synchronisation'),
      findsOne,
    );
    expect(find.textContaining('Nicht verbunden\nTandoor'), findsOneWidget);
    expect(
      find.text(
        'Letzter Sync-Fehler: Der Rezeptdienst hat mit einem Fehler '
        'geantwortet (Status 500). Später erneut versuchen.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Deaktiviert\nMealie\nNoch nie'), findsOne);
    expect(find.text('Aktivieren'), findsOneWidget);
    expect(find.text('Deaktivieren'), findsNWidgets(2));
  });

  testWidgets('an unknown case of a run gets the general sentence', (
    tester,
  ) async {
    app.server.connectRecipeProvider(lastErrorReason: 'something_new');
    await show(tester);

    expect(
      find.text(
        'Letzter Sync-Fehler: Der Abgleich ist gescheitert. Die Ursache '
        'steht im Server-Log.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a sync says how it went', (tester) async {
    app.server.connectRecipeProvider();
    await show(tester);

    await tapText(tester, 'Jetzt synchronisieren');
    expect(app.server.recipeProviderChanges, ['sync Mealie']);
    expect(find.text('Rezepte synchronisiert.'), findsOneWidget);
    expect(find.textContaining('Verbunden\nMealie'), findsOneWidget);

    app.server.recipeProviderFailure = 'recipe_providers_sync_auth_failed';
    await tapText(tester, 'Jetzt synchronisieren');
    expect(find.text('Sync fehlgeschlagen.'), findsOneWidget);
    expect(find.textContaining('lehnt den API-Token ab'), findsOneWidget);
  });

  testWidgets('disabling and enabling', (tester) async {
    app.server.connectRecipeProvider();
    await show(tester);

    await tapText(tester, 'Deaktivieren');
    expect(app.server.recipeProviderChanges, ['Mealie false']);
    expect(find.text('Rezeptdienst-Konto aktualisiert.'), findsOneWidget);
    expect(find.textContaining('Deaktiviert'), findsOneWidget);
    await tapText(tester, 'Aktivieren');
    expect(app.server.recipeProviderChanges.last, 'Mealie true');
  });

  testWidgets('the link address is changed in a dialog', (tester) async {
    app.server.connectRecipeProvider(externalUrl: 'https://alt.example.org');
    await show(tester);

    await tapText(tester, 'Link-URL bearbeiten');
    expect(find.text('https://alt.example.org'), findsOneWidget);
    expect(find.textContaining('„In Mealie öffnen“'), findsOneWidget);
    app.server.wrongOnPurpose = true;
    await tester.enterText(find.byType(TextField), 'keine url');
    await tapText(tester, 'Speichern');
    expect(
      find.text(
        'Die öffentliche Link-URL muss mit http:// oder https:// beginnen.',
      ),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), '');
    await tapText(tester, 'Speichern');
    expect(app.server.recipeProviderChanges, ['link Mealie ']);
    expect(find.text('Rezeptdienst-Konto aktualisiert.'), findsOneWidget);
    expect(app.server.recipeProviders.single['externalUrl'], isNull);
  });

  testWidgets('deleting asks first and names the recipes', (tester) async {
    app.server.connectRecipeProvider(recipes: 7);
    await show(tester);

    await tapText(tester, 'Löschen');
    expect(find.text('„Mealie“ trennen?'), findsOneWidget);
    expect(find.textContaining('auch 7 gespiegelte Rezepte'), findsOneWidget);
    await tapText(tester, 'Abbrechen');
    expect(app.server.recipeProviderChanges, isEmpty);

    await tapText(tester, 'Löschen');
    await tapText(tester, 'Löschen');
    expect(app.server.recipeProviderChanges, ['remove Mealie']);
    expect(find.text('Rezeptdienst-Konto gelöscht.'), findsOneWidget);
    expect(find.text('Noch kein Rezeptdienst verbunden.'), findsOneWidget);
  });

  testWidgets('an account gone meanwhile is named', (tester) async {
    app.server.connectRecipeProvider();
    await show(tester);
    app.server.recipeProviders.clear();

    await tapText(tester, 'Jetzt synchronisieren');
    expect(
      find.text('Dieses Rezeptdienst-Konto gibt es nicht mehr.'),
      findsOne,
    );
    expect(find.text('Noch kein Rezeptdienst verbunden.'), findsOneWidget);
  });

  testWidgets('adding sends service, link and token', (tester) async {
    await show(tester);
    await fillIn(tester);
    expect(find.textContaining('Einstellungen → API-Tokens'), findsOneWidget);
    await tapText(tester, 'Mealie');
    await tapText(tester, 'Tandoor');
    expect(find.textContaining('Einstellungen → API → Generieren'), findsOne);
    expect(find.textContaining('„In Tandoor öffnen“'), findsOneWidget);
    await type(
      tester,
      'Öffentliche Link-URL (optional)',
      'https://rezepte.example.org',
    );
    await tapText(tester, 'Hinzufügen');

    expect(app.server.recipeProviderChanges, [
      'add tandoor Küche geheim https://rezepte.example.org',
    ]);
    expect(find.text('Rezeptdienst-Konto hinzugefügt.'), findsOneWidget);
    expect(find.text('Küche'), findsOneWidget);
  });

  testWidgets('refusals show under the form, which stays open', (tester) async {
    app.server.connectRecipeProvider();
    await show(tester);
    await tapText(tester, 'Rezeptdienst hinzufügen');
    await tapText(tester, 'Hinzufügen');
    expect(find.text('Bitte alle Pflichtfelder ausfüllen.'), findsOneWidget);

    await type(tester, 'Name', 'Küche');
    await type(tester, 'Server-URL', 'https://mealie.example.org');
    await type(tester, 'API-Token', 'geheim');
    await tapText(tester, 'Hinzufügen');
    expect(
      find.text('Für diese Server-URL gibt es schon ein Rezeptdienst-Konto.'),
      findsOneWidget,
    );

    await type(tester, 'Server-URL', 'https://neu.example.org');
    app.server.recipeProviderRefusal = 'recipe_providers_connection_failed';
    await tester.showKeyboard(field('API-Token'));
    await tapText(tester, 'Hinzufügen');
    // The keyboard closes, so it does not hide the sentence.
    expect(tester.testTextInput.isVisible, isFalse);
    expect(
      find.text(
        'Keine Verbindung zum Rezeptdienst. Server-URL und API-Token prüfen.',
      ),
      findsOneWidget,
    );

    app.server.recipeProviderRefusal = 'recipe_providers_private_network';
    await tapText(tester, 'Hinzufügen');
    expect(
      find.textContaining('RECIPE_PROVIDER_ALLOW_PRIVATE_NETWORK'),
      findsOne,
    );
    expect(field('Name'), findsOneWidget);
    expect(app.server.recipeProviders, hasLength(1));
  });

  testWidgets('without network nothing changes and the page says so', (
    tester,
  ) async {
    app.server.connectRecipeProvider();
    await show(tester);
    app.server.offline = true;

    await tapText(tester, 'Deaktivieren');
    expect(find.text('Das geht nur mit Verbindung zum Server.'), findsOne);
    expect(find.text('Deaktivieren'), findsOneWidget);

    await fillIn(tester, url: 'https://zwei.example.org');
    await tapText(tester, 'Hinzufügen');
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('Das geht nur mit Verbindung zum Server.'),
      ),
      findsOne,
    );
    expect(app.server.recipeProviderChanges, isEmpty);
  });

  testWidgets('in English', (tester) async {
    app.server.connectRecipeProvider(lastSync: '2026-12-12T08:00:00Z');
    await show(tester, locale: 'en');

    expect(find.text('Recipe Providers'), findsOneWidget);
    expect(find.text('Edit link URL'), findsOneWidget);
  });
}
