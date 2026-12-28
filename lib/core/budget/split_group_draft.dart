/// A group of the shared expenses as its form holds it, checked as the web
/// app checks it, and the body `POST` and `PATCH` take.
library;

import 'package:flutter/foundation.dart';

import 'split_expense_draft.dart'
    show splitDecimal, splitHundredths, splitShareValid;
import 'split_expenses.dart';

/// The kinds of group, in the order of the web app's list.
const splitGroupTypes = [
  'household',
  'couple',
  'travel',
  'event',
  'shopping',
  'general',
];

/// The ways a group may split by default, in the order of the web app.
const splitDefaultMethods = ['equal', 'percentage', 'shares'];

/// What keeps a group from going to the server.
enum SplitGroupFault {
  name,

  /// The values of the default split do not add up or cannot be read.
  defaults,
}

@immutable
class SplitGroupDraft {
  const SplitGroupDraft({
    required this.name,
    required this.type,
    required this.currency,
    this.description = '',
    this.method = 'equal',
    this.members = const [],
    this.values = const {},
  });

  /// A new group in [currency], the household's.
  factory SplitGroupDraft.fresh(String currency) =>
      SplitGroupDraft(name: '', type: 'general', currency: currency);

  /// [group] as stored, with its [members] for the default split.
  factory SplitGroupDraft.of(SplitGroup group, List<int> members) {
    final method = splitDefaultMethods.contains(group.defaultMethod)
        ? group.defaultMethod
        : 'equal';
    return SplitGroupDraft(
      name: group.name,
      description: group.description ?? '',
      type: splitGroupTypes.contains(group.type) ? group.type : 'general',
      currency: group.currency,
      method: method,
      members: members,
      values: {
        if (method != 'equal')
          method: {
            for (final MapEntry(:key, :value) in group.defaultConfig.entries)
              key: value.replaceAll('.', ','),
          },
      },
    );
  }

  final String name;
  final String description;
  final String type;
  final String currency;

  /// `equal`, `percentage` or `shares`.
  final String method;

  /// The members of the group in their order; empty for a new group.
  final List<int> members;

  /// What was typed for each member, per way of splitting.
  final Map<String, Map<int, String>> values;

  String valueOf(int user) => values[method]?[user] ?? '';

  SplitGroupDraft copyWith({
    String? name,
    String? description,
    String? type,
    String? currency,
    String? method,
  }) => SplitGroupDraft(
    name: name ?? this.name,
    description: description ?? this.description,
    type: type ?? this.type,
    currency: currency ?? this.currency,
    method: method ?? this.method,
    members: members,
    values: values,
  );

  SplitGroupDraft withValue(int user, String text) => SplitGroupDraft(
    name: name,
    description: description,
    type: type,
    currency: currency,
    method: method,
    members: members,
    values: {
      ...values,
      method: {...?values[method], user: text},
    },
  );

  List<int> get _filled => [
    for (final user in members)
      if (valueOf(user).trim().isNotEmpty) user,
  ];

  /// With "Prozent": what the filled values add up to, in hundredths of a
  /// percent; `null` where none is filled or one cannot be read.
  int? get percentTotal {
    if (method != 'percentage' || _filled.isEmpty) return null;
    var sum = 0;
    for (final user in _filled) {
      final value = splitHundredths(valueOf(user));
      if (value == null) return null;
      sum += value;
    }
    return sum;
  }

  /// The first thing that keeps the group from the server; `null` when it
  /// may go.
  SplitGroupFault? get fault {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 200) return SplitGroupFault.name;
    final filled = _filled;
    if (filled.isEmpty) return null;
    if (method == 'percentage' && percentTotal != 10000) {
      return SplitGroupFault.defaults;
    }
    if (method == 'shares') {
      for (final user in filled) {
        if (!splitShareValid(valueOf(user))) return SplitGroupFault.defaults;
      }
    }
    return null;
  }

  /// What the server takes; only when [fault] is `null`. A new group goes
  /// without a default split, as in the web app.
  Map<String, Object?> body({bool edit = false}) {
    final note = description.trim();
    return {
      'name': name.trim(),
      'description': note.isEmpty ? null : note,
      'type': type,
      'default_currency': currency,
      if (edit) ...{
        'default_split_method': method,
        'default_split_config': [
          if (method != 'equal')
            for (final user in _filled)
              method == 'shares'
                  ? {'user_id': user, 'shares': int.parse(valueOf(user).trim())}
                  : {
                      'user_id': user,
                      'percentage': splitDecimal(
                        splitHundredths(valueOf(user))!,
                        2,
                      ),
                    },
        ],
      },
    };
  }

  List<Object?> get _props => [
    name,
    description,
    type,
    currency,
    method,
    for (final way in splitDefaultMethods)
      for (final user in members) values[way]?[user] ?? '',
  ];

  @override
  bool operator ==(Object other) =>
      other is SplitGroupDraft && listEquals(other._props, _props);

  @override
  int get hashCode => Object.hashAll(_props);
}

/// What can be wrong with a guest before it is sent.
enum SplitGuestFault {
  /// The name shown is empty or longer than 128 characters.
  name,

  /// The password is shorter than 8 characters.
  password,
}

/// A guest of the shared expenses with an own account, as the web app
/// asks for one: the name shown, a user name the server makes up where it
/// is empty or does not fit, a first password, and phone, email and birth
/// date for the household's contacts and birthdays.
class SplitGuestDraft {
  const SplitGuestDraft({
    this.name = '',
    this.username = '',
    this.password = '',
    this.phone = '',
    this.email = '',
    this.birthDate,
  });

  final String name;
  final String username;
  final String password;
  final String phone;
  final String email;

  /// `YYYY-MM-DD`.
  final String? birthDate;

  bool get blank =>
      name.isEmpty &&
      username.isEmpty &&
      password.isEmpty &&
      phone.isEmpty &&
      email.isEmpty &&
      birthDate == null;

  SplitGuestDraft copyWith({
    String? name,
    String? username,
    String? password,
    String? phone,
    String? email,
    String? Function()? birthDate,
  }) => SplitGuestDraft(
    name: name ?? this.name,
    username: username ?? this.username,
    password: password ?? this.password,
    phone: phone ?? this.phone,
    email: email ?? this.email,
    birthDate: birthDate == null ? this.birthDate : birthDate(),
  );

  SplitGuestFault? get fault {
    final shown = name.trim();
    if (shown.isEmpty || shown.length > 128) return SplitGuestFault.name;
    if (password.length < 8) return SplitGuestFault.password;
    return null;
  }

  /// What the server takes; only when [fault] is `null`. Empty fields
  /// stay out.
  Map<String, Object?> body() {
    String? filled(String text) => text.trim().isEmpty ? null : text.trim();
    return {
      'display_name': name.trim(),
      'username': ?filled(username),
      'password': password,
      'phone': ?filled(phone),
      'email': ?filled(email),
      'birth_date': ?birthDate,
    };
  }
}
