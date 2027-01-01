import '../areas/day_keys.dart';
import 'birthdays.dart';

/// The reminders the web app offers for a birthday, as the server keeps
/// them: none, noon of the day, minutes before noon, or a number of units.
const birthdayReminderPresets = ['', '0', '1440', '2880', '10080', 'custom'];

/// The units of a reminder of its own, as the server names them.
const birthdayReminderUnits = ['minutes', 'hours', 'days', 'weeks'];

/// The largest number of units a reminder of its own may have.
const birthdayReminderAmountMax = 999;

/// What a new birthday reminds of: a day before, as in the web app.
const _newReminder = '1440';

/// What the choice shows for a stored [offset]. No value means noon of the
/// day, as the server counts it; a value no preset names in this spelling
/// ("01440") stands on the preset that does the same; any other stays as
/// it is and is offered as a choice of its own.
String shownReminderOffset(String? offset) {
  if (offset == null) return '0';
  if (birthdayReminderPresets.contains(offset)) return offset;
  final preset = '${reminderMinutes(offset)}';
  return birthdayReminderPresets.contains(preset) ? preset : offset;
}

/// The minutes before noon, as the server reads them from [offset].
int reminderMinutes(String offset) =>
    int.tryParse(RegExp(r'^-?\d+').stringMatch(offset) ?? '') ?? 0;

/// A birthday as the form holds it.
class BirthdayDraft {
  const BirthdayDraft({
    this.name = '',
    this.kind = YearlyDayKind.birthday,
    this.birthDate,
    this.yearUnknown = false,
    this.nameDay,
    this.notes = '',
    this.reminderOffset = _newReminder,
    this.reminderAmount = '1',
    this.reminderUnit = 'days',
    this.contactId,
    this.photo,
    this.personIds = const [],
  });

  factory BirthdayDraft.of(Birthday birthday) => BirthdayDraft(
    name: birthday.name,
    kind: birthday.kind,
    birthDate: birthday.birthDate,
    yearUnknown: birthday.yearUnknown,
    nameDay: birthday.nameDay,
    notes: birthday.notes ?? '',
    reminderOffset: shownReminderOffset(birthday.reminderOffset),
    reminderAmount: '${birthday.reminderAmount ?? 1}',
    reminderUnit: birthdayReminderUnits.contains(birthday.reminderUnit)
        ? birthday.reminderUnit!
        : 'days',
    contactId: birthday.contactId,
    photo: birthday.photo,
    personIds: [for (final person in birthday.people) person.id],
  );

  final String name;
  final YearlyDayKind kind;

  /// UTC midnight; the year means nothing where [yearUnknown].
  final DateTime? birthDate;
  final bool yearUnknown;
  final MonthDay? nameDay;
  final String notes;

  /// As the choice shows it; see [shownReminderOffset].
  final String reminderOffset;

  /// The number of a reminder of its own, as typed.
  final String reminderAmount;
  final String reminderUnit;

  /// The contact the birthday is linked to.
  final int? contactId;

  /// The photo as a data URL.
  final String? photo;

  /// Whom the day concerns; empty for everybody.
  final List<int> personIds;

  BirthdayDraft copyWith({
    String? name,
    YearlyDayKind? kind,
    DateTime? birthDate,
    bool? yearUnknown,
    MonthDay? Function()? nameDay,
    String? notes,
    String? reminderOffset,
    String? reminderAmount,
    String? reminderUnit,
    int? Function()? contactId,
    String? Function()? photo,
    List<int>? personIds,
  }) => BirthdayDraft(
    name: name ?? this.name,
    kind: kind ?? this.kind,
    birthDate: birthDate ?? this.birthDate,
    yearUnknown: yearUnknown ?? this.yearUnknown,
    nameDay: nameDay == null ? this.nameDay : nameDay(),
    notes: notes ?? this.notes,
    reminderOffset: reminderOffset ?? this.reminderOffset,
    reminderAmount: reminderAmount ?? this.reminderAmount,
    reminderUnit: reminderUnit ?? this.reminderUnit,
    contactId: contactId == null ? this.contactId : contactId(),
    photo: photo == null ? this.photo : photo(),
    personIds: personIds ?? this.personIds,
  );

  /// The day as the server wants it: with the placeholder year where the
  /// year is unknown.
  String? get sentBirthDate => switch (birthDate) {
    final day? => dayKey(
      yearUnknown ? DateTime.utc(birthdayNoYear, day.month, day.day) : day,
    ),
    null => null,
  };

  int? get _amount {
    final amount = int.tryParse(reminderAmount.trim());
    return amount != null && amount >= 1 && amount <= birthdayReminderAmountMax
        ? amount
        : null;
  }

  /// The reminder as it is sent: the choice with its number and unit. A
  /// number of a preset that is no longer valid is left out, as the web app
  /// does.
  Map<String, Object> get reminderFields => {
    'reminder_offset': reminderOffset,
    if (_amount case final amount?) ...{
      'reminder_custom_amount': amount,
      'reminder_custom_unit': reminderUnit,
    },
  };

  bool get nameMissing => name.trim().isEmpty;
  bool get dateMissing => birthDate == null;
  bool get amountInvalid => reminderOffset == 'custom' && _amount == null;
}

/// What the form sends: everything for a new birthday ([before] `null`),
/// only what changed for one that exists. The day goes with its year
/// switch, the reminder with its number and unit, the contact and the
/// photo where they changed. A server that knows no kinds is sent none: a
/// birthday for everybody names neither.
Map<String, Object?> birthdayBody(BirthdayDraft draft, BirthdayDraft? before) {
  final body = <String, Object?>{};
  final name = draft.name.trim();
  if (before == null || name != before.name.trim()) body['name'] = name;
  if (draft.kind != (before?.kind ?? YearlyDayKind.birthday)) {
    body['kind'] = draft.kind.name;
  }
  if (before == null ||
      draft.sentBirthDate != before.sentBirthDate ||
      draft.yearUnknown != before.yearUnknown) {
    body['birth_date'] = draft.sentBirthDate;
    body['year_unknown'] = draft.yearUnknown;
  }
  if (before == null) {
    if (draft.nameDay case final day?) body['name_day'] = day.key;
  } else if (draft.nameDay != before.nameDay) {
    body['name_day'] = draft.nameDay?.key;
  }
  final notes = draft.notes.trim();
  if (before == null ? notes.isNotEmpty : notes != before.notes.trim()) {
    body['notes'] = notes;
  }
  final reminder = draft.reminderFields;
  if (before == null || !_same(reminder, before.reminderFields)) {
    body.addAll(reminder);
  }
  // The link goes only where it changed; a new birthday without one sends
  // nothing.
  if (before == null
      ? draft.contactId != null
      : draft.contactId != before.contactId) {
    body['contact_id'] = draft.contactId;
  }
  if (before == null ? draft.photo != null : draft.photo != before.photo) {
    body['photo_data'] = draft.photo;
  }
  final people = draft.personIds.toSet();
  final had = (before?.personIds ?? const <int>[]).toSet();
  if (people.length != had.length || !people.containsAll(had)) {
    body['person_ids'] = [...people];
  }
  return body;
}

bool _same(Map<String, Object> a, Map<String, Object> b) =>
    a.length == b.length && a.keys.every((key) => a[key] == b[key]);
