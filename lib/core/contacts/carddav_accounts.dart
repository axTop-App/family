import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';

/// A CardDAV account of the household, as `GET /contacts/cardav/accounts`
/// lists it. The password never comes back.
class CarddavAccount {
  const CarddavAccount({
    required this.id,
    required this.name,
    required this.url,
    required this.username,
    this.lastSync,
    this.lastError,
  });

  static CarddavAccount? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final name = row['name'];
    if (id is! int || name is! String) return null;
    final url = row['cardavUrl'];
    final username = row['username'];
    final last = row['lastSync'];
    final error = row['lastError'];
    return CarddavAccount(
      id: id,
      name: name,
      url: url is String ? url : '',
      username: username is String ? username : '',
      lastSync: last is String ? DateTime.tryParse(last) : null,
      lastError: error is String && error.trim().isNotEmpty
          ? error.trim()
          : null,
    );
  }

  final int id;
  final String name;
  final String url;
  final String username;

  /// When the server last synced the account; `null` for never.
  final DateTime? lastSync;

  /// Why the last run failed, in the server's words; a run that works
  /// clears it.
  final String? lastError;
}

/// An address book of a [CarddavAccount] and whether its contacts come in.
class CarddavAddressbook {
  const CarddavAddressbook({
    required this.id,
    required this.name,
    required this.url,
    required this.enabled,
    this.lastError,
  });

  static CarddavAddressbook? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    if (id is! int) return null;
    final name = row['name'];
    final url = row['url'];
    final enabled = row['enabled'];
    final error = row['lastError'];
    return CarddavAddressbook(
      id: id,
      name: name is String && name.isNotEmpty ? name : '$url',
      url: url is String ? url : '',
      // The list says 0 or 1.
      enabled: enabled == true || enabled == 1,
      lastError: error is String && error.trim().isNotEmpty
          ? error.trim()
          : null,
    );
  }

  final int id;
  final String name;
  final String url;
  final bool enabled;
  final String? lastError;

  CarddavAddressbook copyWith({required bool enabled}) => CarddavAddressbook(
    id: id,
    name: name,
    url: url,
    enabled: enabled,
    lastError: lastError,
  );
}

/// What the form holds, for a new account or a change to one.
class CarddavDraft {
  const CarddavDraft({
    required this.name,
    required this.url,
    required this.username,
    required this.password,
  });

  final String name;
  final String url;
  final String username;

  /// Sent as typed: a password may begin or end with a space. Empty when
  /// editing keeps the stored one.
  final String password;

  /// Whether every field is filled; [editing] needs no password.
  bool complete({bool editing = false}) =>
      name.trim().isNotEmpty &&
      url.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      (editing || password.isNotEmpty);

  /// Whether [accounts] has one with this address and user already, other
  /// than [except]. The server answers that with 500 when adding.
  bool clashes(Iterable<CarddavAccount> accounts, {int? except}) =>
      accounts.any(
        (a) =>
            a.id != except &&
            a.url == url.trim() &&
            a.username == username.trim(),
      );

  Map<String, Object?> get body => {
    'name': name.trim(),
    'cardavUrl': url.trim(),
    'username': username.trim(),
    if (password.isNotEmpty) 'password': password,
  };
}

enum CarddavFailure {
  /// An account with this address and username is connected already.
  duplicate,

  /// Another server or user needs the password again.
  passwordRequired,

  /// The account or address book is gone meanwhile.
  gone,

  /// The server failed itself (500 `internal`); measured where a run or a
  /// new reading meets a refused password, and for a second account with
  /// the same address and user.
  internal,

  /// The foreign server refused or could not be reached;
  /// [CarddavException.detail] names its class where the server gives one.
  remote,
}

class CarddavException implements Exception {
  const CarddavException(this.failure, [this.detail]);

  final CarddavFailure failure;

  /// For [CarddavFailure.remote]: `HTTP 401`, `ECONNREFUSED` …
  final String? detail;

  @override
  String toString() => 'CarddavException(${failure.name}, $detail)';
}

/// The CardDAV accounts of the household, read and changed with the
/// administration (measured: a device gets 403 `device_credential`, a
/// member 403 `admin_required`). This router names its cases in
/// `errorCode`; only a refusal of the foreign server has a `reason`.
class CarddavAccounts {
  CarddavAccounts(this._ref);

  final Ref _ref;

  Future<T> _run<T>(Future<T> Function(ApiClient api) action) =>
      _ref.read(ownAccountProvider).administered((api) async {
        try {
          return await action(api);
        } on ApiException catch (e) {
          final failure = failureOf(e);
          if (failure != null) throw CarddavException(failure, e.detail);
          rethrow;
        }
      });

  static CarddavFailure? failureOf(ApiException e) {
    if (e.reason?.startsWith('remote_') ?? false) return CarddavFailure.remote;
    return switch (e.errorCode) {
      'account_duplicate' => CarddavFailure.duplicate,
      'password_required' => CarddavFailure.passwordRequired,
      'account_not_found' || 'addressbook_not_found' => CarddavFailure.gone,
      'connection_failed' => CarddavFailure.remote,
      'internal' => CarddavFailure.internal,
      _ => null,
    };
  }

  Future<List<CarddavAccount>> accounts() => _run((api) async {
    final answer = await api.get('/contacts/cardav/accounts');
    final rows = answer is Map ? answer['data'] : null;
    return [
      if (rows is List)
        for (final row in rows) ?CarddavAccount.of(row),
    ];
  });

  static List<CarddavAddressbook> _books(Object? answer) {
    final rows = answer is Map ? answer['data'] : null;
    return [
      if (rows is List)
        for (final row in rows) ?CarddavAddressbook.of(row),
    ];
  }

  Future<List<CarddavAddressbook>> addressbooks(CarddavAccount account) => _run(
    (api) async => _books(
      await api.get('/contacts/cardav/accounts/${account.id}/addressbooks'),
    ),
  );

  /// The server tries the connection and reads the address books first.
  Future<void> add(CarddavDraft draft) =>
      _run((api) => api.post('/contacts/cardav/accounts', body: draft.body));

  /// Saved without a test; an empty password keeps the stored one.
  Future<void> update(CarddavAccount account, CarddavDraft draft) => _run(
    (api) =>
        api.put('/contacts/cardav/accounts/${account.id}', body: draft.body),
  );

  Future<void> remove(CarddavAccount account) =>
      _run((api) => api.delete('/contacts/cardav/accounts/${account.id}'));

  Future<void> setEnabled(CarddavAddressbook book, {required bool enabled}) =>
      _run(
        (api) => api.put(
          '/contacts/cardav/addressbooks/${book.id}',
          body: {'enabled': enabled},
        ),
      );

  /// Reads the address books of [account] anew; the choice stays.
  Future<List<CarddavAddressbook>> refresh(CarddavAccount account) => _run(
    (api) async => _books(
      await api.post(
        '/contacts/cardav/accounts/${account.id}/addressbooks/refresh',
      ),
    ),
  );

  Future<void> sync(CarddavAccount account) =>
      _run((api) => api.post('/contacts/cardav/accounts/${account.id}/sync'));
}

final carddavAccountsProvider = Provider<CarddavAccounts>(CarddavAccounts.new);
