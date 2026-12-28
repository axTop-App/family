import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/money/money.dart';

/// Reading the rows of the pocket money, and amounts in and out.
void main() {
  setUpAll(initializeDateFormatting);

  const account = {
    'id': 4,
    'display_name': 'Kind',
    'balance_minor': 500,
    'currency': 'EUR',
    'minor_unit': 2,
    'plan': {
      'amount_minor': 200,
      'frequency': 'weekly',
      'next_run_date': '2026-11-30',
      'paused': false,
    },
  };

  Map<String, dynamic> request(
    int id,
    String status, {
    String kind = 'withdrawal',
    int cost = 200,
    String at = '2026-11-26T19:57:14Z',
    String? decidedAt,
  }) => {
    'id': id,
    'kind': kind,
    'cost': cost,
    'status': status,
    'note': 'Kiosk',
    'created_at': at,
    'decided_at': decidedAt,
    'decided_by_name': decidedAt == null ? null : 'Dev Admin',
    'minor_unit': 2,
  };

  Map<String, dynamic> entry(
    int id,
    int delta,
    String type, {
    String? reason,
    String? allowance,
    String? requestKind,
    String at = '2026-11-28T14:09:01Z',
  }) => {
    'id': id,
    'user_id': 4,
    'delta': delta,
    'type': type,
    'reason': reason,
    'allowance_date': allowance,
    'request_kind': requestKind,
    'actor_name': allowance == null ? 'Dev Admin' : null,
    'created_at': at,
  };

  String plain(String text) => text.replaceAll(' ', ' ');

  group('rows', () {
    test('each row has the id of its kind', () {
      expect(moneyRowId(account), 'account');
      expect(moneyRowId(request(4, 'pending')), 'r4');
      expect(moneyRowId(entry(49, -400, 'redeem')), 'e49');
      expect(moneyRowId({'name': 'x'}), isNull);
    });

    test('the account is read with its plan', () {
      final book = MoneyBook.of([account]);
      final held = book.account!;
      expect(
        (held.userId, held.balance, held.currency, held.digits),
        (4, 500, 'EUR', 2),
      );
      expect(
        (held.plan!.amount, held.plan!.monthly, held.plan!.nextDay),
        (200, false, '2026-11-30'),
      );
      expect(held.plan!.paused, isFalse);
    });

    test('a paused monthly plan and an account without a plan', () {
      final paused = MoneyAccount.of({
        ...account,
        'plan': {
          'amount_minor': 1000,
          'frequency': 'monthly',
          'next_run_date': '2026-11-30',
          'paused': true,
        },
      })!;
      expect((paused.plan!.monthly, paused.plan!.paused), (true, true));
      expect(MoneyAccount.of({...account, 'plan': null})!.plan, isNull);
    });

    test('without rows there is no account', () {
      expect(const MoneyBook().account, isNull);
      expect(MoneyBook.of(const []).account, isNull);
    });

    test('open requests stand apart from decided ones, each in its state', () {
      final book = MoneyBook.of([
        account,
        request(4, 'pending'),
        request(17, 'fulfilled', decidedAt: '2026-11-28T14:08:53Z'),
        request(
          18,
          'cancelled',
          kind: 'deposit',
          decidedAt: '2026-11-28T14:08:54Z',
        ),
        request(20, 'rejected', decidedAt: '2026-11-28T14:09:01Z'),
        {...request(21, 'pending'), 'kind': 'reward'},
      ]);
      expect([for (final r in book.open) r.id], [4]);
      expect(
        [for (final r in book.decided) (r.id, r.state)],
        [
          (20, MoneyRequestState.rejected),
          (18, MoneyRequestState.withdrawn),
          (17, MoneyRequestState.accepted),
        ],
      );
      expect(book.decided[1].kind, MoneyRequestKind.deposit);
      expect(book.decided.first.decidedBy, 'Dev Admin');
    });

    test('the kind of an entry follows from what the server keeps', () {
      MoneyEntryKind kind(Map<String, dynamic> row) => MoneyEntry.of(row)!.kind;
      expect(
        kind(entry(4, 500, 'bonus', reason: 'Taschengeld November')),
        MoneyEntryKind.credit,
      );
      expect(
        kind(entry(53, 200, 'bonus', allowance: '2026-11-28')),
        MoneyEntryKind.allowance,
      );
      expect(kind(entry(52, -50, 'adjust')), MoneyEntryKind.adjustment);
      expect(
        kind(entry(49, -400, 'redeem', requestKind: 'withdrawal')),
        MoneyEntryKind.withdrawal,
      );
      expect(
        kind(entry(50, 50, 'bonus', requestKind: 'deposit')),
        MoneyEntryKind.deposit,
      );
      expect(kind(entry(60, 1, 'interest')), MoneyEntryKind.other);
    });

    test('entries are the newest first, and a blank reason is none', () {
      final book = MoneyBook.of([
        entry(4, 500, 'bonus', at: '2026-11-26T19:56:26Z'),
        entry(52, -50, 'adjust', reason: '  '),
        entry(51, 400, 'bonus'),
      ]);
      expect([for (final e in book.entries) e.id], [52, 51, 4]);
      expect(book.entries.first.reason, isNull);
      expect(book.entries.first.actor, 'Dev Admin');
      expect(book.entriesFull, isFalse);
    });

    test('with as many entries as one read holds, older ones may exist', () {
      final book = MoneyBook.of([
        for (var i = 1; i <= moneyEntryLimit; i++) entry(i, 1, 'bonus'),
      ]);
      expect(book.entriesFull, isTrue);
    });
  });

  group('amounts', () {
    test('an amount is written in the currency and the way of the device', () {
      expect(plain(formatMoney(500, 2, 'EUR', 'de')), '5,00 €');
      expect(plain(formatMoney(500, 2, 'EUR', 'en')), '€5.00');
      expect(plain(formatMoney(-50, 2, 'EUR', 'de')), '−0,50 €');
      expect(plain(formatMoney(1500, 0, 'JPY', 'de')), '1.500 ¥');
    });

    test('an entry carries its sign', () {
      expect(plain(formatMoneyDelta(500, 2, 'EUR', 'de')), '+5,00 €');
      expect(plain(formatMoneyDelta(-400, 2, 'EUR', 'de')), '−4,00 €');
    });

    test('what a person types becomes the smallest unit', () {
      expect(parseAmount('2,5', 2), 250);
      expect(parseAmount('2.50', 2), 250);
      expect(parseAmount(' 10 ', 2), 1000);
      expect(parseAmount('10,', 2), 1000);
      expect(parseAmount('1500', 0), 1500);
    });

    test('what is no amount is none', () {
      expect(parseAmount('1,234', 2), isNull);
      expect(parseAmount('0', 2), isNull);
      expect(parseAmount('0,00', 2), isNull);
      expect(parseAmount('', 2), isNull);
      expect(parseAmount(',5', 2), isNull);
      expect(parseAmount('1.000,00', 2), isNull);
      expect(parseAmount('-1', 2), isNull);
      expect(parseAmount('1,5', 0), isNull);
      expect(parseAmount('10000000000,01', 2), isNull);
    });

    test('the server gets a decimal text with a point', () {
      expect(amountText(250, 2), '2.50');
      expect(amountText(1000, 2), '10.00');
      expect(amountText(5, 2), '0.05');
      expect(amountText(1500, 0), '1500');
    });
  });
}
