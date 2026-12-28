import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:yuvomi_mobile/core/providers.dart';
import 'package:yuvomi_mobile/router.dart';

import 'support/memory_session_store.dart';

/// Every page has an address of its own: two routes with the same path
/// would open the first one for both.
void main() {
  test('no two routes share a full path', () {
    final container = ProviderContainer(
      overrides: [sessionStoreProvider.overrideWithValue(MemorySessionStore())],
    );
    addTearDown(container.dispose);
    final router = container.read(routerProvider);

    final seen = <String>[];
    void walk(List<RouteBase> routes, String parent) {
      for (final route in routes) {
        var here = parent;
        if (route is GoRoute) {
          here = route.path.startsWith('/')
              ? route.path
              : '${parent == '/' ? '' : parent}/${route.path}';
          seen.add(here);
        }
        walk(route.routes, here);
      }
    }

    walk(router.configuration.routes, '');
    final twice = {
      for (final path in seen)
        if (seen.where((p) => p == path).length > 1) path,
    };
    expect(seen, contains('/more/admin/household-two-factor'));
    expect(seen, contains('/more/documents/dms'));
    expect(seen, contains('/more/admin/notification-channels'));
    expect(seen, contains('/more/admin/email'));
    expect(seen, contains('/more/admin/displays'));
    expect(seen, contains('/more/admin/immich'));
    expect(twice, isEmpty);
  });
}
