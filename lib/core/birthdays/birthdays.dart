import '../api/api_client.dart';
import '../areas/day_keys.dart';
import '../contacts/contacts.dart' show foldText;

/// Where the device keeps the birthdays of the household.
const birthdaysArea = 'birthdays';

/// The right that decides about birthdays: they belong to the calendar.
const birthdaysModule = 'calendar';

/// The name under which the household switches birthdays off.
const birthdaysSwitch = 'birthdays';

/// The year the server keeps for a birthday whose year nobody knows; a leap
/// year, so that the 29th of February stays a day.
const birthdayNoYear = 2000;

/// What the list carries for every entry and the device does not keep: a
/// member's picture comes with the members. The birthday's own photo is
/// kept, as the pictures of the members are: the app and the web app send
/// small JPEGs.
const _notKept = ['family_avatar_data'];

String? birthdayRowId(Map<String, dynamic> row) => switch (row['id']) {
  final int id => '$id',
  _ => null,
};

/// [json] as the device keeps it.
Map<String, dynamic> birthdayRow(Map<String, dynamic> json) => {
  for (final entry in json.entries)
    if (!_notKept.contains(entry.key)) entry.key: entry.value,
};

/// Reads the birthdays of the household.
Future<List<Map<String, dynamic>>> readBirthdayRows(ApiClient api) async {
  final answer = await api.get('/birthdays');
  final data = answer is Map ? answer['data'] : null;
  return [
    if (data is List)
      for (final row in data)
        if (row is Map<String, dynamic>) birthdayRow(row),
  ];
}

/// A day of the year without a year, as the 19th of November.
class MonthDay {
  const MonthDay(this.month, this.day);

  /// `MM-DD`, as the server writes a name day; `null` for anything else.
  static MonthDay? parse(Object? text) {
    if (text is! String) return null;
    final day = parseDayKey('$birthdayNoYear-$text');
    return day == null ? null : MonthDay(day.month, day.day);
  }

  final int month;
  final int day;

  String get key =>
      '${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  /// The day in [year]; the 29th of February is the 28th where the year
  /// has none, as the server counts.
  DateTime inYear(int year) => DateTime.utc(
    year,
    month,
    month == 2 && day == 29 && !_leap(year) ? 28 : day,
  );

  /// The next time this day comes, [today] included.
  DateTime nextFrom(DateTime today) {
    final start = DateTime.utc(today.year, today.month, today.day);
    final now = inYear(start.year);
    return now.isBefore(start) ? inYear(start.year + 1) : now;
  }

  @override
  bool operator ==(Object other) =>
      other is MonthDay && other.month == month && other.day == day;

  @override
  int get hashCode => Object.hash(month, day);
}

bool _leap(int year) => year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

/// What a yearly day is. Since Yuvomi 2.104 the server keeps anniversaries
/// and memorial days among the birthdays; an older one names no kind.
enum YearlyDayKind {
  birthday,
  anniversary,
  memorial,
  other;

  static YearlyDayKind of(Object? name) =>
      values.asNameMap()[name] ?? YearlyDayKind.birthday;
}

/// Somebody a yearly day concerns, as the server names them.
typedef BirthdayPerson = ({int id, String name, String color});

/// Whether the server that sent [rows] knows the kinds of yearly days and
/// whom they concern: since Yuvomi 2.104 every row says so.
bool yearlyDaysNamed(List<Map<String, dynamic>> rows) =>
    rows.any((row) => row.containsKey('kind') && row.containsKey('people'));

/// One birthday as the device holds it.
class Birthday {
  const Birthday({
    required this.id,
    required this.name,
    required this.birthDate,
    this.kind = YearlyDayKind.birthday,
    this.yearUnknown = false,
    this.nameDay,
    this.notes,
    this.reminderOffset,
    this.reminderAmount,
    this.reminderUnit,
    this.createdBy,
    this.memberId,
    this.memberName,
    this.memberColor,
    this.eventId,
    this.nameDayEventId,
    this.contactId,
    this.contactName,
    this.suggestedContactId,
    this.photo,
    this.people = const [],
  });

  /// The row as the server sent it; `null` where it is no birthday.
  static Birthday? of(Map<String, dynamic> row) {
    final id = row['id'];
    final name = row['name'];
    final born = parseDayKey(row['birth_date']);
    if (id is! int || name is! String || born == null) return null;
    String? text(String key) => switch (row[key]) {
      final String value when value.isNotEmpty => value,
      _ => null,
    };
    int? number(String key) => switch (row[key]) {
      final int value => value,
      final String value => int.tryParse(value),
      _ => null,
    };
    return Birthday(
      id: id,
      name: name,
      birthDate: born,
      kind: YearlyDayKind.of(row['kind']),
      yearUnknown: row['year_unknown'] == 1 || row['year_unknown'] == true,
      nameDay: MonthDay.parse(row['name_day']),
      notes: text('notes'),
      reminderOffset: switch (row['reminder_offset']) {
        final String value => value,
        final int value => '$value',
        _ => null,
      },
      reminderAmount: number('reminder_custom_amount'),
      reminderUnit: text('reminder_custom_unit'),
      createdBy: number('created_by'),
      memberId: number('family_user_id'),
      memberName: text('family_display_name'),
      memberColor: text('family_avatar_color'),
      eventId: number('calendar_event_id'),
      nameDayEventId: number('name_day_calendar_event_id'),
      contactId: number('contact_id'),
      contactName: text('contact_name'),
      suggestedContactId: number('suggested_contact_id'),
      photo: text('photo_data'),
      people: [
        if (row['people'] case final List<dynamic> people)
          for (final person in people)
            if (person is Map && person['id'] is int)
              (
                id: person['id'] as int,
                name: '${person['display_name'] ?? ''}',
                color: '${person['color'] ?? ''}',
              ),
      ],
    );
  }

  final int id;
  final String name;

  /// UTC midnight; the year is [birthdayNoYear] where [yearUnknown].
  final DateTime birthDate;
  final YearlyDayKind kind;
  final bool yearUnknown;
  final MonthDay? nameDay;
  final String? notes;

  /// As the server keeps it: `''` for none, `null` or `'0'` for noon of
  /// the day, minutes before noon, or `'custom'`.
  final String? reminderOffset;
  final int? reminderAmount;
  final String? reminderUnit;
  final int? createdBy;

  /// The member whose birthday it is; it then follows the member's profile.
  final int? memberId;
  final String? memberName;
  final String? memberColor;

  /// The yearly appointments the server keeps for the birthday and the
  /// name day.
  final int? eventId;
  final int? nameDayEventId;

  /// The contact the birthday is linked to; its name only where the account
  /// may read the contacts.
  final int? contactId;
  final String? contactName;

  /// A contact of the same name that carries no birthday yet, as the
  /// server suggests it to an account that may read the contacts.
  final int? suggestedContactId;

  /// The birthday's own photo, as a data URL.
  final String? photo;

  /// Whom the day concerns; empty for everybody.
  final List<BirthdayPerson> people;

  bool concerns(int userId) => people.any((person) => person.id == userId);

  MonthDay get monthDay => MonthDay(birthDate.month, birthDate.day);

  /// The next birthday, [today] included, as the server counts.
  DateTime nextBirthday(DateTime today) => monthDay.nextFrom(today);

  int daysUntil(DateTime today) => daysBetween(today, nextBirthday(today));

  /// How old the person becomes on the next birthday, or how many years ago
  /// the day then was; `null` without a year.
  int? nextAge(DateTime today) =>
      yearUnknown ? null : nextBirthday(today).year - birthDate.year;

  DateTime? nextNameDay(DateTime today) => nameDay?.nextFrom(today);

  int? nameDayDaysUntil(DateTime today) => switch (nextNameDay(today)) {
    final day? => daysBetween(today, day),
    null => null,
  };
}

/// The birthdays of [rows] by the next one, then by name, as the server
/// orders them.
List<Birthday> birthdaysOf(List<Map<String, dynamic>> rows, DateTime today) {
  final list = [for (final row in rows) ?Birthday.of(row)];
  list.sort((a, b) {
    final days = a.daysUntil(today).compareTo(b.daysUntil(today));
    if (days != 0) return days;
    return foldText(a.name).compareTo(foldText(b.name));
  });
  return list;
}

Birthday? birthdayOf(List<Map<String, dynamic>> rows, int id) {
  for (final row in rows) {
    if (row['id'] == id) return Birthday.of(row);
  }
  return null;
}

/// The birthday a yearly appointment of the calendar stands for.
Birthday? birthdayOfEvent(List<Map<String, dynamic>> rows, int eventId) {
  for (final row in rows) {
    final birthday = Birthday.of(row);
    if (birthday == null) continue;
    if (birthday.eventId == eventId || birthday.nameDayEventId == eventId) {
      return birthday;
    }
  }
  return null;
}

bool birthdayMatches(Birthday birthday, String query) {
  final wanted = foldText(query.trim());
  return wanted.isEmpty || foldText(birthday.name).contains(wanted);
}
