import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../db/database.dart';
import '../providers.dart';
import '../sync/sync_engine.dart' show householdCurrencyKey;
import 'regions.dart';

/// Where the household's way of writing dates is kept, as `/preferences`
/// names it under `date_format`.
const dateFormatKey = 'date_format';

/// Where the household's way of writing times is kept (`time_format`).
const timeFormatKey = 'time_format';

/// Where the day the household's weeks begin with is kept (`week_start`).
const weekStartKey = 'week_start';

/// Where the region the household chose is kept (`region` of
/// `/preferences`); empty where it chose none.
const householdRegionKey = 'household_region';

/// The days a week may begin with, in the web app's order.
const offeredWeekStarts = ['monday', 'sunday', 'saturday'];

/// The ways of writing a date the web app offers, in its order. The server
/// also knows `dmy_dot`, which writes the same as `dmy`.
const offeredDateFormats = [
  'mdy',
  'dmy',
  'dmy_slash',
  'dmy_dash',
  'ymd',
  'mdy_dot',
  'ymd_dot',
  'ymd_slash',
];

/// How the household writes dates in digits and times of day, and the day
/// its weeks begin with. Every member may change it, for everybody.
class HouseholdFormats {
  const HouseholdFormats({
    this.date = 'dmy',
    this.time = '24h',
    this.weekStart = 'monday',
    this.numberLocale,
  });

  /// What the device holds: the three formats, and the locale of the
  /// numbers from the [region] the household kept and its [currency].
  factory HouseholdFormats.held({
    String? date,
    String? time,
    String? weekStart,
    String? region,
    String? currency,
  }) => HouseholdFormats(
    date: date ?? 'dmy',
    time: time ?? '24h',
    weekStart: weekStart ?? 'monday',
    numberLocale: numberLocaleFor(
      region: region == null || region.isEmpty ? null : region,
      currency: currency,
      date: date,
      time: time,
    ),
  );

  /// One of the server's names, such as `dmy`; an unknown one counts as
  /// `mdy`, as in the web app.
  final String date;

  /// `24h` or `12h`.
  final String time;

  /// `monday`, `sunday` or `saturday`; an unknown one counts as Monday,
  /// as in the web app.
  final String weekStart;

  /// The locale numbers and amounts are written in, from the region of
  /// the household; `null` where the language of the device counts.
  final String? numberLocale;

  bool get twelveHours => time == '12h';

  /// The first day of a week, as [DateTime.weekday] counts.
  int get firstWeekday => switch (weekStart) {
    'sunday' => DateTime.sunday,
    'saturday' => DateTime.saturday,
    _ => DateTime.monday,
  };

  /// The seven days of a week in order, as [DateTime.weekday] counts.
  List<int> get weekdays => [
    for (var i = 0; i < 7; i++) (firstWeekday - 1 + i) % 7 + 1,
  ];

  /// The first day of the week [day] lies in.
  DateTime weekOf(DateTime day) => DateTime(
    day.year,
    day.month,
    day.day - (day.weekday - firstWeekday + 7) % 7,
  );

  HouseholdFormats copyWith({String? date, String? time, String? weekStart}) =>
      HouseholdFormats(
        date: date ?? this.date,
        time: time ?? this.time,
        weekStart: weekStart ?? this.weekStart,
        numberLocale: numberLocale,
      );

  @override
  bool operator ==(Object other) =>
      other is HouseholdFormats &&
      other.date == date &&
      other.time == time &&
      other.weekStart == weekStart &&
      other.numberLocale == numberLocale;

  @override
  int get hashCode => Object.hash(date, time, weekStart, numberLocale);
}

/// The formats as last read. Kept here as well for what has no widget to
/// ask: notifications, the widget on the home screen, texts to share.
HouseholdFormats householdFormats = const HouseholdFormats();

/// Reads the formats the sync kept into [householdFormats].
Future<HouseholdFormats> loadHouseholdFormats(AppDatabase db) async {
  return householdFormats = HouseholdFormats.held(
    date: await db.readMeta(dateFormatKey),
    time: await db.readMeta(timeFormatKey),
    weekStart: await db.readMeta(weekStartKey),
    region: await db.readMeta(householdRegionKey),
    currency: await db.readMeta(householdCurrencyKey),
  );
}

/// The locale to write a number or an amount in: that of the household's
/// region, else [language], the language of the device. Only for what is
/// shown; what a field is filled with stays in the language, which is what
/// the field reads again.
String numberLocale(String language, [HouseholdFormats? formats]) =>
    (formats ?? householdFormats).numberLocale ?? language;

/// The formats as last read, watched.
final householdFormatsProvider = StreamProvider<HouseholdFormats>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(db.meta)..where(
        (m) => m.key.isIn(const [
          dateFormatKey,
          timeFormatKey,
          weekStartKey,
          householdRegionKey,
          householdCurrencyKey,
        ]),
      ))
      .watch()
      .map((rows) {
        String? value(String key) => rows
            .where((row) => row.key == key)
            .map((row) => row.value)
            .firstOrNull;
        return householdFormats = HouseholdFormats.held(
          date: value(dateFormatKey),
          time: value(timeFormatKey),
          weekStart: value(weekStartKey),
          region: value(householdRegionKey),
          currency: value(householdCurrencyKey),
        );
      });
});

/// Hands the formats down the tree, so that what shows a date or a time is
/// built anew when they change.
class FormatsScope extends InheritedWidget {
  const FormatsScope({super.key, required this.formats, required super.child});

  final HouseholdFormats formats;

  /// The formats in force where [context] is; the last read where no scope
  /// is above it.
  static HouseholdFormats of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FormatsScope>()?.formats ??
      householdFormats;

  @override
  bool updateShouldNotify(FormatsScope oldWidget) =>
      formats != oldWidget.formats;
}

/// Puts [formats] over [child], for every page of the app: what shows a
/// date or a time asks [FormatsScope], the time pickers follow the 12 or 24
/// hours.
Widget withHouseholdFormats(
  BuildContext context,
  HouseholdFormats formats,
  Widget? child,
) => FormatsScope(
  formats: formats,
  child: MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(alwaysUse24HourFormat: !formats.twelveHours),
    child: child ?? const SizedBox.shrink(),
  ),
);

/// A time of day in the household's way: `15:30` (written as [locale]
/// writes it) or `3:30 PM`.
String clockText(DateTime time, String locale, [HouseholdFormats? formats]) =>
    _clock(time.hour, time.minute, locale, formats ?? householdFormats);

/// A time of day the server wrote as `HH:MM` (or `HH:MM:SS`), in the
/// household's way; what is no time stays as it is.
String clockOfText(String text, String locale, [HouseholdFormats? formats]) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$').firstMatch(text);
  if (match == null) return text;
  final hour = int.parse(match[1]!);
  final minute = int.parse(match[2]!);
  if (hour > 23 || minute > 59) return text;
  return _clock(hour, minute, locale, formats ?? householdFormats);
}

String _clock(int hour, int minute, String locale, HouseholdFormats formats) {
  if (formats.twelveHours) {
    final shown = hour % 12 == 0 ? 12 : hour % 12;
    return '$shown:${'$minute'.padLeft(2, '0')} ${hour >= 12 ? 'PM' : 'AM'}';
  }
  return DateFormat.Hm(locale).format(DateTime(2000, 1, 1, hour, minute));
}

/// A date in digits, in the household's way, such as `11.12.2026`.
String numericDate(DateTime date, [HouseholdFormats? formats]) {
  final d = '${date.day}'.padLeft(2, '0');
  final m = '${date.month}'.padLeft(2, '0');
  final y = '${date.year}'.padLeft(4, '0');
  return switch ((formats ?? householdFormats).date) {
    'dmy' || 'dmy_dot' => '$d.$m.$y',
    'mdy_dot' => '$m.$d.$y',
    'dmy_slash' => '$d/$m/$y',
    'dmy_dash' => '$d-$m-$y',
    'ymd' => '$y-$m-$d',
    'ymd_dot' => '$y.$m.$d',
    'ymd_slash' => '$y/$m/$d',
    _ => '$m/$d/$y',
  };
}

/// A day and month in digits, without the year, in the household's way.
String numericDayMonth(DateTime date, [HouseholdFormats? formats]) {
  final d = '${date.day}'.padLeft(2, '0');
  final m = '${date.month}'.padLeft(2, '0');
  return switch ((formats ?? householdFormats).date) {
    'dmy' || 'dmy_dot' => '$d.$m.',
    'mdy_dot' => '$m.$d.',
    'dmy_slash' => '$d/$m',
    'dmy_dash' => '$d-$m',
    'ymd' => '$m-$d',
    'ymd_dot' => '$m.$d.',
    'ymd_slash' => '$m/$d',
    _ => '$m/$d',
  };
}

/// What the formats look like, for choosing one: [offeredDateFormats] as the
/// web app names them.
String dateFormatPattern(String format) => switch (format) {
  'mdy' => 'MM/DD/YYYY',
  'dmy' || 'dmy_dot' => 'DD.MM.YYYY',
  'dmy_slash' => 'DD/MM/YYYY',
  'dmy_dash' => 'DD-MM-YYYY',
  'ymd' => 'YYYY-MM-DD',
  'mdy_dot' => 'MM.DD.YYYY',
  'ymd_dot' => 'YYYY.MM.DD',
  'ymd_slash' => 'YYYY/MM/DD',
  _ => format,
};

/// Writes times of day in the household's way; stands where
/// `DateFormat.Hm(locale)` stood.
class ClockFormat {
  const ClockFormat(this.locale, [this.formats]);

  final String locale;
  final HouseholdFormats? formats;

  String format(DateTime time) => clockText(time, locale, formats);
}

/// A date as [day] writes it with the time of day after it, in the
/// household's way; stands where `day.add_Hm()` stood.
String dayAndClock(DateFormat day, DateTime time, String locale) =>
    '${day.format(time)} ${clockText(time, locale)}';

/// Material's own texts, with two changes: the week begins with the
/// household's [weekStart], so the date pickers and the month of the
/// calendar do; and German knows the 12 hours too. Whether the time picker
/// and `TimeOfDay.format` show them then follows `alwaysUse24HourFormat`
/// alone, which [withHouseholdFormats] sets from the household's choice.
/// Stands before Material's own delegates.
class HouseholdMaterialLocalizations
    extends LocalizationsDelegate<MaterialLocalizations> {
  const HouseholdMaterialLocalizations({this.weekStart = 'monday'});

  final String weekStart;

  @override
  bool isSupported(Locale locale) =>
      GlobalMaterialLocalizations.delegate.isSupported(locale);

  @override
  Future<MaterialLocalizations> load(Locale locale) {
    final name = locale.languageCode;
    if (name != 'de' && name != 'en') {
      return GlobalMaterialLocalizations.delegate.load(locale);
    }
    // Material counts from Sunday as 0.
    final firstDay = HouseholdFormats(weekStart: weekStart).firstWeekday % 7;
    final fullYearFormat = DateFormat.y(name);
    final compactDateFormat = DateFormat.yMd(name);
    final shortDateFormat = DateFormat.yMMMd(name);
    final mediumDateFormat = DateFormat.MMMEd(name);
    final longDateFormat = DateFormat.yMMMMEEEEd(name);
    final yearMonthFormat = DateFormat.yMMMM(name);
    final shortMonthDayFormat = DateFormat.MMMd(name);
    final decimalFormat = NumberFormat.decimalPattern(name);
    final twoDigitZeroPaddedFormat = NumberFormat('00', name);
    return SynchronousFuture(
      name == 'de'
          ? _GermanWithTwelveHours(
              firstDay: firstDay,
              fullYearFormat: fullYearFormat,
              compactDateFormat: compactDateFormat,
              shortDateFormat: shortDateFormat,
              mediumDateFormat: mediumDateFormat,
              longDateFormat: longDateFormat,
              yearMonthFormat: yearMonthFormat,
              shortMonthDayFormat: shortMonthDayFormat,
              decimalFormat: decimalFormat,
              twoDigitZeroPaddedFormat: twoDigitZeroPaddedFormat,
            )
          : _EnglishWithWeekStart(
              firstDay: firstDay,
              fullYearFormat: fullYearFormat,
              compactDateFormat: compactDateFormat,
              shortDateFormat: shortDateFormat,
              mediumDateFormat: mediumDateFormat,
              longDateFormat: longDateFormat,
              yearMonthFormat: yearMonthFormat,
              shortMonthDayFormat: shortMonthDayFormat,
              decimalFormat: decimalFormat,
              twoDigitZeroPaddedFormat: twoDigitZeroPaddedFormat,
            ),
    );
  }

  @override
  bool shouldReload(HouseholdMaterialLocalizations old) =>
      old.weekStart != weekStart;
}

class _EnglishWithWeekStart extends MaterialLocalizationEn {
  const _EnglishWithWeekStart({
    required this.firstDay,
    required super.fullYearFormat,
    required super.compactDateFormat,
    required super.shortDateFormat,
    required super.mediumDateFormat,
    required super.longDateFormat,
    required super.yearMonthFormat,
    required super.shortMonthDayFormat,
    required super.decimalFormat,
    required super.twoDigitZeroPaddedFormat,
  });

  final int firstDay;

  @override
  int get firstDayOfWeekIndex => firstDay;
}

class _GermanWithTwelveHours extends MaterialLocalizationDe {
  const _GermanWithTwelveHours({
    required this.firstDay,
    required super.fullYearFormat,
    required super.compactDateFormat,
    required super.shortDateFormat,
    required super.mediumDateFormat,
    required super.longDateFormat,
    required super.yearMonthFormat,
    required super.shortMonthDayFormat,
    required super.decimalFormat,
    required super.twoDigitZeroPaddedFormat,
  });

  final int firstDay;

  @override
  int get firstDayOfWeekIndex => firstDay;

  // With `alwaysUse24HourFormat` Material turns it into `HH:mm` again.
  @override
  TimeOfDayFormat get timeOfDayFormatRaw => TimeOfDayFormat.h_colon_mm_space_a;
}

/// What a shift says about its times, as the schedule keeps them: from
/// when, until when, and that it ends on the next day.
String? shiftTimesText(
  AppLocalizations l, {
  required String? start,
  required String? end,
  required bool crossesMidnight,
}) {
  if (start == null) return null;
  if (end == null) return l.eventTimeFrom(clockOfText(start, l.localeName));
  return crossesMidnight
      ? l.todayShiftUntilTomorrow(
          clockOfText(start, l.localeName),
          clockOfText(end, l.localeName),
        )
      : l.eventTimeRange(
          clockOfText(start, l.localeName),
          clockOfText(end, l.localeName),
        );
}
