import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/router.dart';

/// When a change of the sign-in makes the router decide anew where the app
/// may be.
void main() {
  const loading = AsyncLoading<Object?>();
  const nobody = AsyncData<Object?>(null);
  const ada = AsyncData<Object?>('ada');
  const adaRenamed = AsyncData<Object?>('ada l.');

  test('the first answer of the device moves the pages', () {
    expect(signInMovesPages(null, loading), isFalse);
    expect(signInMovesPages(loading, nobody), isTrue);
    expect(signInMovesPages(loading, ada), isTrue);
  });

  test('signing in and out moves the pages', () {
    expect(signInMovesPages(nobody, ada), isTrue);
    expect(signInMovesPages(ada, nobody), isTrue);
  });

  test('a change of the same sign-in leaves the pages alone', () {
    // A new name, new rights, a new credential.
    expect(signInMovesPages(ada, adaRenamed), isFalse);
    expect(signInMovesPages(ada, ada), isFalse);
    expect(signInMovesPages(nobody, nobody), isFalse);
  });
}
