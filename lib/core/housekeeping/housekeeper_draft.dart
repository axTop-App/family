import '../api/api_exception.dart';
import '../areas/day_keys.dart';
import '../birthdays/birthdays.dart' show birthdayNoYear;
import 'housekeeping.dart';

/// The colour a new help gets, as in the web app.
const newHousekeeperColor = '#0891B2';

/// What the name of the help's account may be, as the server checks it.
final housekeeperUsername = RegExp(r'^[a-zA-Z0-9._-]{3,64}$');

/// Why the server did not keep a help.
enum WorkerProblem {
  /// The name of the account does not fit.
  usernameInvalid,

  /// Another account has that name.
  usernameTaken,

  /// The help is gone.
  gone,

  /// The server does not take what was entered.
  invalid,
}

/// What the server answered about the help itself; `null` for anything
/// else.
WorkerProblem? workerProblemOf(ApiException error) => switch (error) {
  ApiException(reason: 'housekeeping_username_taken') =>
    WorkerProblem.usernameTaken,
  ApiException(reason: 'housekeeping_username_invalid') =>
    WorkerProblem.usernameInvalid,
  ApiException(kind: ApiErrorKind.notFound) => WorkerProblem.gone,
  ApiException(statusCode: 400) => WorkerProblem.invalid,
  _ => null,
};

/// The profile of a help as the form holds it. The server clears what is
/// not sent, so [body] always has every field, as the web app sends it.
class HousekeeperDraft {
  const HousekeeperDraft({
    this.name = '',
    this.username = '',
    this.rateType = 'daily',
    this.dailyRate = 0,
    this.hourlyRate = 0,
    this.schedule = 'monthly',
    this.phone = '',
    this.email = '',
    this.birthDate,
    this.yearUnknown = false,
    this.calendarColor = newHousekeeperColor,
    this.avatarColor = newHousekeeperColor,
    this.picture,
    this.notes = '',
  });

  /// As [worker] is saved.
  factory HousekeeperDraft.of(Housekeeper worker) => HousekeeperDraft(
    name: worker.name,
    username: worker.username ?? '',
    rateType: worker.rateType,
    dailyRate: worker.dailyRate ?? 0,
    hourlyRate: worker.hourlyRate ?? 0,
    schedule: worker.paymentSchedule,
    phone: worker.phone ?? '',
    email: worker.email ?? '',
    birthDate: worker.birthDate,
    yearUnknown: worker.birthDate != null && worker.birthYearUnknown,
    calendarColor: worker.calendarColor ?? newHousekeeperColor,
    avatarColor: worker.color ?? newHousekeeperColor,
    picture: worker.picture,
    notes: worker.notes ?? '',
  );

  final String name;
  final String username;
  final String rateType;
  final num dailyRate;
  final num hourlyRate;
  final String schedule;
  final String phone;
  final String email;
  final DateTime? birthDate;
  final bool yearUnknown;
  final String calendarColor;
  final String avatarColor;

  /// The picture as a data URL; `null` for none.
  final String? picture;
  final String notes;

  bool get hourly => rateType == 'hourly';

  bool get nameMissing => name.trim().isEmpty;

  /// A name of the account is free to leave out; one that is given must
  /// fit.
  bool get usernameInvalid {
    final given = username.trim();
    return given.isNotEmpty && !housekeeperUsername.hasMatch(given);
  }

  /// Whether one of the fields behind "Weitere Angaben" holds something.
  bool get hasMore =>
      phone.trim().isNotEmpty ||
      email.trim().isNotEmpty ||
      birthDate != null ||
      notes.trim().isNotEmpty;

  HousekeeperDraft copyWith({
    String? name,
    String? username,
    String? rateType,
    num? dailyRate,
    num? hourlyRate,
    String? schedule,
    String? phone,
    String? email,
    DateTime? Function()? birthDate,
    bool? yearUnknown,
    String? calendarColor,
    String? avatarColor,
    String? Function()? picture,
    String? notes,
  }) => HousekeeperDraft(
    name: name ?? this.name,
    username: username ?? this.username,
    rateType: rateType ?? this.rateType,
    dailyRate: dailyRate ?? this.dailyRate,
    hourlyRate: hourlyRate ?? this.hourlyRate,
    schedule: schedule ?? this.schedule,
    phone: phone ?? this.phone,
    email: email ?? this.email,
    birthDate: birthDate == null ? this.birthDate : birthDate(),
    yearUnknown: yearUnknown ?? this.yearUnknown,
    calendarColor: calendarColor ?? this.calendarColor,
    avatarColor: avatarColor ?? this.avatarColor,
    picture: picture == null ? this.picture : picture(),
    notes: notes ?? this.notes,
  );

  @override
  bool operator ==(Object other) =>
      other is HousekeeperDraft &&
      other.name == name &&
      other.username == username &&
      other.rateType == rateType &&
      other.dailyRate == dailyRate &&
      other.hourlyRate == hourlyRate &&
      other.schedule == schedule &&
      other.phone == phone &&
      other.email == email &&
      other.birthDate == birthDate &&
      other.yearUnknown == yearUnknown &&
      other.calendarColor == calendarColor &&
      other.avatarColor == avatarColor &&
      other.picture == picture &&
      other.notes == notes;

  @override
  int get hashCode => Object.hash(
    name,
    username,
    rateType,
    dailyRate,
    hourlyRate,
    schedule,
    phone,
    email,
    birthDate,
    yearUnknown,
    calendarColor,
    avatarColor,
    picture,
    notes,
  );

  /// What `POST /housekeeping/worker` gets: every field, empty ones as
  /// `null`; the day of birth without a year in the placeholder year.
  Map<String, Object?> body({int? id}) {
    String? given(String text) => text.trim().isEmpty ? null : text.trim();
    final day = birthDate;
    return {
      'id': ?id,
      'display_name': name.trim(),
      'username': given(username),
      'phone': given(phone),
      'email': given(email),
      'birth_date': day == null
          ? null
          : dayKey(
              yearUnknown ? DateTime(birthdayNoYear, day.month, day.day) : day,
            ),
      'birth_year_unknown': day != null && yearUnknown,
      'daily_rate': dailyRate,
      'rate_type': rateType,
      'hourly_rate': hourlyRate,
      'payment_schedule': schedule,
      'calendar_color': calendarColor,
      'avatar_color': avatarColor,
      'avatar_data': picture,
      'notes': given(notes),
    };
  }
}
