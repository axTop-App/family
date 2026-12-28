import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/contacts/carddav_accounts.dart';

void main() {
  test('an address book reads 0 and 1 as off and on', () {
    final book = CarddavAddressbook.of({
      'id': 2,
      'url': 'http://host/anna/verein/',
      'name': 'Verein',
      'enabled': 0,
      'lastError': null,
    })!;
    expect((book.name, book.enabled), ('Verein', false));
    expect(CarddavAddressbook.of({'id': 3, 'enabled': 1})!.enabled, isTrue);
  });

  test('a change sends the password only where one is typed', () {
    const kept = CarddavDraft(
      name: ' Haus ',
      url: 'https://dav.example.org/',
      username: 'anna',
      password: '',
    );
    expect(kept.complete(), isFalse);
    expect(kept.complete(editing: true), isTrue);
    expect(kept.body, {
      'name': 'Haus',
      'cardavUrl': 'https://dav.example.org/',
      'username': 'anna',
    });
    const account = CarddavAccount(
      id: 1,
      name: 'Radicale',
      url: 'https://dav.example.org/',
      username: 'anna',
    );
    expect(kept.clashes([account]), isTrue);
    expect(kept.clashes([account], except: 1), isFalse);
  });

  test('the cases come from errorCode, the foreign server from reason', () {
    CarddavFailure? of(String? errorCode, {String? reason}) =>
        CarddavAccounts.failureOf(
          ApiException(
            ApiErrorKind.server,
            statusCode: 400,
            errorCode: errorCode,
            reason: reason,
          ),
        );
    expect(of('password_required'), CarddavFailure.passwordRequired);
    expect(of('account_duplicate'), CarddavFailure.duplicate);
    expect(of('addressbook_not_found'), CarddavFailure.gone);
    expect(of('internal'), CarddavFailure.internal);
    expect(
      of('connection_failed', reason: 'remote_auth_failed'),
      CarddavFailure.remote,
    );
    expect(of('validation'), isNull);
  });
}
