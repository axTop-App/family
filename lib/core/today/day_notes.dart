import 'dart:convert';

import 'countdowns.dart';
import 'quick_links.dart';

// What the overview of the server knows about a day and the app has no
// data of its own for: the collections of the waste module, the
// signed-in person's shift and the countdowns. Each entry carries its day, so that a device
// without a connection shows it on that day and on no other.

/// A collection of the waste module.
class WastePickup {
  const WastePickup({
    required this.day,
    required this.name,
    this.color,
    this.link,
  });

  /// The day of the collection as the household counts it, `YYYY-MM-DD`.
  final String day;
  final String name;
  final String? color;

  /// The query the web app opens its waste page with for this collection.
  final String? link;

  Map<String, dynamic> toJson() => {
    'day': day,
    'name': name,
    'color': color,
    'link': link,
  };
}

/// What the signed-in person has open in the shared expenses.
class OpenSplit {
  const OpenSplit({
    required this.owing,
    required this.name,
    required this.group,
    required this.currency,
    required this.mills,
    this.more = 0,
  });

  /// Out of `splitBalance` of the overview; `null` where nothing is open. The
  /// sum over all groups decides: it leaves out a currency that evens out,
  /// while the positions of each group stay.
  static OpenSplit? fromOverview(Object? json) {
    if (json is! Map) return null;
    final sums = json['net'];
    final open = json['positions'];
    if (sums is! List || open is! List) return null;
    final net = sums
        .whereType<Map>()
        .where((sum) => sum['netMinor'] is num && sum['netMinor'] != 0)
        .firstOrNull;
    final amount = num.tryParse('${net?['amount']}');
    final top = open
        .whereType<Map>()
        .where((position) => position['currency'] == net?['currency'])
        .firstOrNull;
    if (top == null || amount == null) return null;
    return OpenSplit.fromJson({
      ...top,
      'owing': top['direction'] == 'owe',
      'mills': (amount * 1000).round(),
      'more': open.length - 1,
    });
  }

  static OpenSplit? fromJson(Object? json) => switch (json) {
    {
      'owing': final bool owing,
      'name': final String name,
      'groupId': final int group,
      'currency': final String currency,
      'mills': final int mills,
      'more': final int more,
    } =>
      OpenSplit(
        owing: owing,
        name: name,
        group: group,
        currency: currency,
        mills: mills,
        more: more,
      ),
    _ => null,
  };

  /// Whether the person owes the one named, or is owed by them: the largest
  /// of what is open.
  final bool owing;
  final String name;
  final int group;

  /// All that is open in [currency] together, in thousandths; below zero
  /// where the person owes.
  final String currency;
  final int mills;

  /// How many more are open beside the one named.
  final int more;

  Map<String, dynamic> toJson() => {
    'owing': owing,
    'name': name,
    'groupId': group,
    'currency': currency,
    'mills': mills,
    'more': more,
  };
}

/// A shift of the signed-in person.
class Shift {
  const Shift({
    required this.day,
    required this.name,
    this.start,
    this.end,
    this.color,
    this.crossesMidnight = false,
  });

  final String day;
  final String name;

  /// `HH:MM`, where the schedule keeps times for this kind of shift.
  final String? start;
  final String? end;
  final String? color;

  /// The shift ends on the day after [day].
  final bool crossesMidnight;

  Map<String, dynamic> toJson() => {
    'day': day,
    'name': name,
    'start': start,
    'end': end,
    'color': color,
    'crossesMidnight': crossesMidnight,
  };
}

final _dayPattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

String? _text(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

String? _clock(Object? value) {
  final text = _text(value);
  return text != null && text.length >= 5 ? text.substring(0, 5) : null;
}

/// What the overview names for a wall (`audience=household`): what runs
/// out of the pantry today and whether the household help is in the house.
/// A paired display reads it, which may read neither module itself.
class WallNotes {
  const WallNotes({
    required this.day,
    this.expiring = const [],
    this.expiringCount = 0,
    this.helpPresent = false,
    this.helpSince,
    this.helpName,
  });

  /// The day this was read for, `YYYY-MM-DD`.
  final String day;

  /// The names of what runs out today, as many as the server names, and
  /// how many there are in all.
  final List<String> expiring;
  final int expiringCount;

  final bool helpPresent;

  /// The instant the help came, as the server wrote it.
  final String? helpSince;
  final String? helpName;

  /// Reads `pantryExpiring` and `housekeeping` out of an answer of `GET
  /// /dashboard?audience=household`.
  factory WallNotes.fromOverview(Object? answer, String day) {
    final overview = answer is Map<String, dynamic> ? answer : const {};
    final pantry = overview['pantryExpiring'];
    final help = overview['housekeeping'];
    final names = [
      if (pantry is Map && pantry['todayItems'] is List)
        for (final item in pantry['todayItems'] as List)
          if (item is Map) ?_text(item['name']),
    ];
    final count = pantry is Map ? pantry['todayCount'] : null;
    final present = help is Map && help['present'] == true;
    return WallNotes(
      day: day,
      expiring: names,
      expiringCount: count is int && count > names.length
          ? count
          : names.length,
      helpPresent: present,
      helpSince: present ? _text(help['presentSince']) : null,
      helpName: present ? _text(help['workerName']) : null,
    );
  }

  static WallNotes? fromJson(Object? json) {
    if (json is! Map<String, dynamic> || json['day'] is! String) return null;
    final names = json['expiring'];
    final count = json['expiringCount'];
    return WallNotes(
      day: json['day'] as String,
      expiring: [if (names is List) ...names.whereType<String>()],
      expiringCount: count is int ? count : 0,
      helpPresent: json['helpPresent'] == true,
      helpSince: _text(json['helpSince']),
      helpName: _text(json['helpName']),
    );
  }

  Map<String, dynamic> toJson() => {
    'day': day,
    'expiring': expiring,
    'expiringCount': expiringCount,
    'helpPresent': helpPresent,
    'helpSince': helpSince,
    'helpName': helpName,
  };
}

class DayNotes {
  const DayNotes({
    this.pickups = const [],
    this.shifts = const [],
    this.countdowns = const [],
    this.countdownTotal = 0,
    this.quickLinks = const [],
    this.split,
    this.wall,
  });

  final OpenSplit? split;

  /// Only where the account is a paired display.
  final WallNotes? wall;

  final List<WastePickup> pickups;
  final List<Shift> shifts;

  /// The nearest countdowns, at most five, and how many there are in all.
  final List<Countdown> countdowns;
  final int countdownTotal;

  /// The household's links for the overview, in its order.
  final List<QuickLink> quickLinks;

  /// Reads `wastePickups`, `myShiftsToday`, `countdowns`,
  /// `countdownTotal` and `quicklinks` out of an answer of `GET
  /// /dashboard`. They are empty
  /// there for an account that may not read the module. Everything else in
  /// the answer is left alone.
  factory DayNotes.fromOverview(Object? answer, {WallNotes? wall}) {
    final overview = answer is Map<String, dynamic> ? answer : const {};
    final pickups = overview['wastePickups'];
    final shifts = overview['myShiftsToday'];
    final countdowns = _countdowns(overview['countdowns']);
    final total = overview['countdownTotal'];
    return DayNotes(
      wall: wall,
      quickLinks: _quickLinks(overview['quicklinks']),
      split: OpenSplit.fromOverview(overview['splitBalance']),
      countdowns: countdowns,
      countdownTotal: total is int && total > countdowns.length
          ? total
          : countdowns.length,
      pickups: [
        if (pickups is List)
          for (final p in pickups)
            if (p is Map<String, dynamic>)
              if ((_text(p['date_key']), _text(p['type_name']))
                  case (final day?, final name?) when _dayPattern.hasMatch(day))
                WastePickup(
                  day: day,
                  name: name,
                  color: _text(p['type_color']),
                  link: _text(p['deep_link']),
                ),
      ],
      shifts: [
        if (shifts is List)
          for (final s in shifts)
            if (s is Map<String, dynamic>)
              if ((_text(s['date_key']), s['shift_type'])
                  case (final day?, final Map<String, dynamic> kind)
                  when _dayPattern.hasMatch(day) && _text(kind['name']) != null)
                Shift(
                  day: day,
                  name: kind['name'] as String,
                  start: _clock(kind['start_time']),
                  end: _clock(kind['end_time']),
                  color: _text(kind['color']),
                  crossesMidnight: s['crosses_midnight'] == true,
                ),
      ],
    );
  }

  /// What [encode] wrote; nothing for anything else.
  factory DayNotes.decode(String? stored) {
    if (stored == null) return const DayNotes();
    final Object? json;
    try {
      json = jsonDecode(stored);
    } on FormatException {
      return const DayNotes();
    }
    if (json is! Map<String, dynamic>) return const DayNotes();
    final pickups = json['pickups'];
    final shifts = json['shifts'];
    final countdowns = _countdowns(json['countdowns']);
    final total = json['countdownTotal'];
    return DayNotes(
      wall: WallNotes.fromJson(json['wall']),
      quickLinks: _quickLinks(json['quickLinks']),
      split: OpenSplit.fromJson(json['split']),
      countdowns: countdowns,
      countdownTotal: total is int ? total : countdowns.length,
      pickups: [
        if (pickups is List)
          for (final p in pickups.whereType<Map<String, dynamic>>())
            if (p['day'] is String && p['name'] is String)
              WastePickup(
                day: p['day'] as String,
                name: p['name'] as String,
                color: _text(p['color']),
                link: _text(p['link']),
              ),
      ],
      shifts: [
        if (shifts is List)
          for (final s in shifts.whereType<Map<String, dynamic>>())
            if (s['day'] is String && s['name'] is String)
              Shift(
                day: s['day'] as String,
                name: s['name'] as String,
                start: _text(s['start']),
                end: _text(s['end']),
                color: _text(s['color']),
                crossesMidnight: s['crossesMidnight'] == true,
              ),
      ],
    );
  }

  String encode() => jsonEncode({
    'pickups': [for (final p in pickups) p.toJson()],
    'shifts': [for (final s in shifts) s.toJson()],
    'countdowns': [for (final c in countdowns) c.toJson()],
    'countdownTotal': countdownTotal,
    'quickLinks': [for (final link in quickLinks) link.toJson()],
    'split': ?split?.toJson(),
    'wall': ?wall?.toJson(),
  });
}

List<QuickLink> _quickLinks(Object? json) => [
  if (json is List)
    for (final entry in json) ?QuickLink.of(entry),
];

List<Countdown> _countdowns(Object? json) => [
  if (json is List)
    for (final entry in json) ?Countdown.of(entry),
];
