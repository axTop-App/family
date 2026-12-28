/// The shared expenses as measured on the throwaway server, for tests.
library;

import 'fake_server.dart';

Map<String, dynamic> splitGroupRow(
  int id,
  String name,
  String type, {
  int members = 2,
  bool archived = false,
  String role = 'owner',
}) => {
  'id': id,
  'name': name,
  'description': null,
  'type': type,
  'avatar_color': '#0F766E',
  'default_currency': 'EUR',
  'status': archived ? 'archived' : 'active',
  'member_count': members,
  'member_role': role,
};

Map<String, dynamic> splitExpenseRow(
  int id,
  String title,
  String amount, {
  String payer = 'Ben',
  int payerId = 2,
  String date = '2026-12-10',
  String? category,
  String method = 'equal',
  List<(int, String, String)> splits = const [],
  String? notes,
  int createdBy = 2,
}) => {
  'id': id,
  'group_id': 1,
  'group_name': 'WG',
  'title': title,
  'description': notes,
  'amount': amount,
  'currency': 'EUR',
  'payer_id': payerId,
  'payer_name': payer,
  'category': 'general',
  'budget_category': category,
  'split_method': method,
  'expense_date': date,
  'created_at': '2026-12-13T09:59:15Z',
  'created_by': createdBy,
  'recurring_rule_id': null,
  'splits': [
    for (final (user, name, share) in splits)
      {
        'user_id': user,
        'display_name': name,
        'amount': share,
        'currency': 'EUR',
      },
  ],
  'attachments': <Object>[],
};

/// The WG as measured: Ben paid the groceries, Ada the electricity, Ada
/// paid Ben 10\u00a0€ back, so Ben owes Ada 10\u00a0€.
void seedSplit(FakeServer server) {
  server
    ..splitGroups.addAll([
      splitGroupRow(2, 'Urlaub Lissabon', 'travel', members: 1),
      splitGroupRow(1, 'WG', 'household'),
      splitGroupRow(3, 'Alte Reise', 'travel', members: 1, archived: true),
    ])
    ..splitDashboard = {
      'total_owed': <Object>[],
      'total_owing': [
        {
          'currency': 'EUR',
          'user_id': 2,
          'display_name': 'Ben',
          'net_minor': -1000,
          'amount_minor': 1000,
          'amount': '10.00',
        },
      ],
      'groups': <Object>[],
      'recent_expenses': <Object>[],
    }
    ..splitMembers[1] = [
      {'user_id': 2, 'display_name': 'Ben', 'role': 'owner'},
      {'user_id': 1, 'display_name': 'Ada', 'role': 'admin'},
    ]
    ..splitBalances[1] = {
      'balances': [
        {
          'currency': 'EUR',
          'user_id': 1,
          'display_name': 'Ada',
          'net': '10.00',
        },
        {
          'currency': 'EUR',
          'user_id': 2,
          'display_name': 'Ben',
          'net': '-10.00',
        },
      ],
      'simplified_debts': [
        {
          'from_user_id': 2,
          'from_name': 'Ben',
          'to_user_id': 1,
          'to_name': 'Ada',
          'currency': 'EUR',
          'amount': '10.00',
        },
      ],
      'member_totals': [
        {
          'currency': 'EUR',
          'user_id': 1,
          'display_name': 'Ada',
          'paid': '45.30',
          'share': '45.30',
        },
        {
          'currency': 'EUR',
          'user_id': 2,
          'display_name': 'Ben',
          'paid': '60.00',
          'share': '60.00',
        },
      ],
      'category_totals': <Object>[],
      'budget_category_totals': [
        {'budget_category': 'groceries', 'currency': 'EUR', 'total': '60.00'},
        {'budget_category': null, 'currency': 'EUR', 'total': '45.30'},
      ],
    }
    ..splitExpenses[1] = [
      splitExpenseRow(
        2,
        'Strom Dezember',
        '45.30',
        payer: 'Ada',
        payerId: 1,
        date: '2026-12-12',
        method: 'exact',
        splits: [(1, 'Ada', '15.30'), (2, 'Ben', '30.00')],
        notes: 'Abschlag',
      ),
      splitExpenseRow(
        1,
        'Wocheneinkauf',
        '60.00',
        category: 'groceries',
        splits: [(1, 'Ada', '30.00'), (2, 'Ben', '30.00')],
      ),
    ]
    ..splitActivity[1] = [
      {
        'id': 5,
        'type': 'payment_registered',
        'actor_name': 'Ben',
        'created_at': '2026-12-13T09:59:15Z',
        'metadata': {'amount': '10.00', 'currency': 'EUR'},
        'settlement': {
          'id': 1,
          'can_reverse': true,
          'payer_name': 'Ada',
          'payee_name': 'Ben',
          'amount': '10.00',
          'currency': 'EUR',
          'reversed_at': null,
        },
      },
      {
        'id': 3,
        'type': 'expense_created',
        'actor_name': 'Ben',
        'created_at': '2026-12-13T09:59:15Z',
        'metadata': {
          'title': 'Wocheneinkauf',
          'amount': '60.00',
          'currency': 'EUR',
        },
        'expense': {'id': 1, 'deleted_at': '2026-12-13T10:00:00Z'},
      },
      {
        'id': 2,
        'type': 'member_added',
        'actor_name': 'Ben',
        'created_at': '2025-11-02T09:00:00Z',
        'metadata': {'role': 'admin'},
      },
    ];
}
