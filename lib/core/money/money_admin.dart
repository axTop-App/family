import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../providers.dart';
import '../rewards/rewards_reader.dart';
import 'money.dart';

/// The longest reason the server keeps for a booking.
const maxMoneyReason = 200;

/// How many bookings the page of an account shows, as the web app does.
const accountEntries = 20;

/// An account of pocket money in the household, as the administration
/// reads it.
class HouseholdAccount {
  const HouseholdAccount({
    required this.account,
    required this.name,
    required this.color,
    required this.former,
    required this.closable,
  });

  /// Balance, currency and plan.
  final MoneyAccount account;
  final String name;
  final String color;

  /// The member left the household: the account is only paid out.
  final bool former;

  /// Nothing hangs on it any more: no balance, no plan, nothing open.
  final bool closable;

  int get userId => account.userId;

  static HouseholdAccount? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final account = MoneyAccount.of(json);
    final name = json['display_name'];
    if (account == null || name is! String) return null;
    final color = json['avatar_color'];
    return HouseholdAccount(
      account: account,
      name: name,
      color: color is String ? color : '#8E8E93',
      former: json['former'] == true,
      closable: json['closable'] == true,
    );
  }
}

/// A member without an account.
typedef MoneyCandidate = ({int id, String name});

typedef HouseholdMoney = ({
  List<HouseholdAccount> accounts,
  List<MoneyCandidate> candidates,
});

Future<HouseholdMoney> readHouseholdMoney(ApiClient api) async {
  final answer = await api.get('/rewards/money');
  final data = answer is Map<String, dynamic> ? answer['data'] : null;
  if (data is! Map<String, dynamic>) {
    throw const ApiException(ApiErrorKind.protocol);
  }
  final accounts = data['accounts'];
  final candidates = data['candidates'];
  return (
    accounts: [
      if (accounts is List)
        for (final row in accounts) ?HouseholdAccount.fromJson(row),
    ],
    candidates: <MoneyCandidate>[
      if (candidates is List)
        for (final row in candidates.whereType<Map<String, dynamic>>())
          if (row['id'] case final int id)
            (id: id, name: row['display_name'] as String? ?? ''),
    ],
  );
}

/// What came of a booking.
sealed class MoneyOutcome {
  const MoneyOutcome();
}

class MoneyBooked extends MoneyOutcome {
  const MoneyBooked(this.balance);

  /// The balance afterwards, in the smallest unit.
  final int balance;
}

/// The balance no longer covers the amount taken.
class MoneyNotCovered extends MoneyOutcome {
  const MoneyNotCovered();
}

/// The member left the household; the account is only paid out.
class MoneyDeactivated extends MoneyOutcome {
  const MoneyDeactivated();
}

/// Books [minor] onto the account of [userId], or takes it off; [key]
/// names the try, so that the same booking sent again books once.
Future<MoneyOutcome> bookMoney(
  ApiClient api, {
  required int userId,
  required bool credit,
  required int minor,
  required int digits,
  String? reason,
  required String key,
}) async {
  try {
    final answer = await api.post(
      '/rewards/money/entries',
      body: {
        'user_id': userId,
        'direction': credit ? 'credit' : 'debit',
        'amount': amountText(minor, digits),
        'reason': ?reason,
      },
      idempotencyKey: key,
    );
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final balance = data is Map<String, dynamic> ? data['balance_minor'] : null;
    return MoneyBooked(balance is int ? balance : 0);
  } on ApiException catch (e) {
    switch (e.reason) {
      case 'insufficient_funds':
        return const MoneyNotCovered();
      case 'account_deactivated':
        return const MoneyDeactivated();
    }
    rethrow;
  }
}

/// Reads and changes the household's pocket money with the sign-in of the
/// administration; refusals come as [AccountException]. After a change the
/// next sync reads the rewards and the own pocket money.
class MoneyAdmin {
  MoneyAdmin(this._ref);

  final Ref _ref;

  Future<T> _run<T>(Future<T> Function(ApiClient api) action) =>
      _ref.read(ownAccountProvider).administered(action);

  Future<void> _changed() async {
    await _ref.read(databaseProvider).writeMeta(rewardsDueKey, '1');
    _ref.read(accountSyncProvider)();
  }

  Future<HouseholdMoney> read() => _run(readHouseholdMoney);

  /// Opens an account for [userId]; one that is there already counts.
  Future<void> open(int userId) async {
    await _run((api) async {
      try {
        await api.post('/rewards/money/accounts', body: {'user_id': userId});
      } on ApiException catch (e) {
        if (e.reason != 'money_account_exists') rethrow;
      }
    });
    await _changed();
  }

  /// Closes the account of [userId]; `false` where something still hangs
  /// on it (balance, plan or an open request), which the server checks
  /// again. One that is gone counts as closed.
  Future<bool> close(int userId) async {
    final closed = await _run((api) async {
      try {
        await api.delete('/rewards/money/accounts/$userId');
      } on ApiException catch (e) {
        if (e.reason == 'money_account_not_empty') return false;
        if (e.reason != 'rewards_money_account_not_found') rethrow;
      }
      return true;
    });
    await _changed();
    return closed;
  }

  /// The latest bookings of the account of [userId].
  Future<List<MoneyEntry>> entries(int userId) => _run((api) async {
    final answer = await api.get(
      '/rewards/money/ledger',
      query: {'user_id': '$userId', 'limit': '$accountEntries'},
    );
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return [
      if (data is List)
        for (final row in data.whereType<Map<String, dynamic>>())
          ?MoneyEntry.of(row),
    ];
  });

  /// Sets the plan of [userId]: [minor] every week on [anchorDay] (1
  /// Monday to 7 Sunday) or every month on that day. Where the day is
  /// today, the server credits at once.
  Future<void> savePlan({
    required int userId,
    required int minor,
    required int digits,
    required bool monthly,
    required int anchorDay,
    required bool paused,
  }) async {
    await _run(
      (api) => api.put(
        '/rewards/money/plans/$userId',
        body: {
          'amount': amountText(minor, digits),
          'frequency': monthly ? 'monthly' : 'weekly',
          'anchor_day': anchorDay,
          'paused': paused,
        },
      ),
    );
    await _changed();
  }

  /// Ends the plan of [userId]; balance and history stay. One that is gone
  /// counts as ended.
  Future<void> endPlan(int userId) async {
    await _run((api) async {
      try {
        await api.delete('/rewards/money/plans/$userId');
      } on ApiException catch (e) {
        if (e.reason != 'rewards_money_plan_not_found') rethrow;
      }
    });
    await _changed();
  }

  Future<MoneyOutcome> book({
    required int userId,
    required bool credit,
    required int minor,
    required int digits,
    String? reason,
    required String key,
  }) async {
    final outcome = await _run(
      (api) => bookMoney(
        api,
        userId: userId,
        credit: credit,
        minor: minor,
        digits: digits,
        reason: reason,
        key: key,
      ),
    );
    await _changed();
    return outcome;
  }
}

final moneyAdminProvider = Provider<MoneyAdmin>(MoneyAdmin.new);
