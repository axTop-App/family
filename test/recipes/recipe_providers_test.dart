import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/recipes/recipe_providers.dart';

void main() {
  test('the status row reads the case and status of a failed run', () {
    final account = RecipeProvider.of({
      'id': 1,
      'provider': 'tandoor',
      'name': 'Küche',
      'baseUrl': 'http://host:8092',
      'externalUrl': null,
      'enabled': true,
      'lastSync': '2026-12-12T12:10:36.251Z',
      'lastError': 'Mealie request failed (500)',
      'lastErrorReason': 'recipe_providers_sync_http_status',
      'lastErrorParams': {'status': 500},
      'recipeCount': 2,
    })!;
    expect(account.service, RecipeService.tandoor);
    expect(account.failure, RecipeProviderFailure.syncStatus);
    expect(account.failureStatus, 500);
    expect(account.recipes, 2);
  });

  test('a run without error has no case, an unknown one the general', () {
    final good = RecipeProvider.of({
      'id': 1,
      'name': 'M',
      'lastError': null,
      'lastErrorReason': 'recipe_providers_sync_auth_failed',
    })!;
    expect(good.failure, isNull);
    final odd = RecipeProvider.of({
      'id': 2,
      'name': 'M',
      'lastError': 'x',
      'lastErrorReason': null,
    })!;
    expect(odd.failure, RecipeProviderFailure.syncUnknown);
  });

  test('the link goes only where one is typed', () {
    const draft = RecipeProviderDraft(
      service: RecipeService.mealie,
      name: ' Küche ',
      url: 'https://m.example ',
      token: 't',
    );
    expect(draft.complete, isTrue);
    expect(draft.body, {
      'provider': 'mealie',
      'name': 'Küche',
      'base_url': 'https://m.example',
      'api_token': 't',
    });
  });
}
