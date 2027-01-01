/// The words [parseQuickDateTime] knows in one language, as the web app lists
/// them, so that both read the same out of the same title.
class QuickAddWords {
  const QuickAddWords({
    required this.relativeDays,
    required this.weekdays,
    required this.shortWeekdays,
    required this.ambiguousWeekdays,
    required this.months,
    required this.datePrepositions,
    required this.timePrepositions,
    required this.weekdayModifiers,
    required this.recurrenceWords,
    required this.hourSuffixes,
    required this.numberWords,
    required this.dayParts,
    required this.amMarkers,
    required this.pmMarkers,
    required this.clock24,
    required this.dottedDates,
    this.weekdayMornings = const [],
    this.amWords = const [],
    this.pmWords = const {},
    this.eveningMeals = const [],
    this.halfWord,
  });

  /// "tomorrow" and how many days from today it means.
  final Map<String, int> relativeDays;

  /// What means the morning right after a weekday ("Montag morgen").
  final List<String> weekdayMornings;

  /// The days of the week and their short forms; Sunday is 0.
  final Map<String, int> weekdays;

  /// Short forms that need a dot or a preposition to be taken for a day.
  final Set<String> shortWeekdays;

  /// Those of them that are words of their own, so that a morning behind
  /// them proves nothing.
  final Set<String> ambiguousWeekdays;
  final Map<String, int> months;
  final List<String> datePrepositions;
  final List<String> timePrepositions;

  /// "next", "this".
  final List<String> weekdayModifiers;

  /// "every": the weekday behind it is no single day.
  final List<String> recurrenceWords;
  final List<String> hourSuffixes;
  final Map<String, int> numberWords;

  /// "noon" and the time it means.
  final Map<String, String> dayParts;
  final List<String> amMarkers;
  final List<String> pmMarkers;

  /// What puts the hour or the day it stands at in the morning.
  final List<String> amWords;

  /// The same for afternoon and evening, with the earliest hour meant.
  final Map<String, int> pmWords;

  /// What puts an hour from one to seven in the evening.
  final List<String> eveningMeals;

  /// Whether "7:30" and "7 Uhr" are read as written.
  final bool clock24;

  /// "15.5." rather than "5/15".
  final bool dottedDates;

  /// "halb", of "halb vier", which is half past three.
  final String? halfWord;
}

/// The words for [locale]; `null` where there are none.
QuickAddWords? quickAddWords(String locale) =>
    switch (locale.trim().toLowerCase().split(RegExp('[-_]')).first) {
      'de' => _german,
      'en' => _english,
      _ => null,
    };

const _german = QuickAddWords(
  relativeDays: {
    'heute': 0,
    'morgen': 1,
    'übermorgen': 2,
    'uebermorgen': 2,
    'gestern': -1,
  },
  weekdayMornings: ['morgen'],
  weekdays: {
    'sonntag': 0,
    'so': 0,
    'montag': 1,
    'mo': 1,
    'dienstag': 2,
    'di': 2,
    'mittwoch': 3,
    'mi': 3,
    'donnerstag': 4,
    'do': 4,
    'freitag': 5,
    'fr': 5,
    'samstag': 6,
    'sa': 6,
    'sonnabend': 6,
  },
  shortWeekdays: {'so', 'mo', 'di', 'mi', 'do', 'fr', 'sa'},
  ambiguousWeekdays: {'so', 'do'},
  months: {
    'januar': 1,
    'jan': 1,
    'jänner': 1,
    'februar': 2,
    'feb': 2,
    'märz': 3,
    'maerz': 3,
    'mrz': 3,
    'april': 4,
    'apr': 4,
    'mai': 5,
    'juni': 6,
    'jun': 6,
    'juli': 7,
    'jul': 7,
    'august': 8,
    'aug': 8,
    'september': 9,
    'sep': 9,
    'sept': 9,
    'oktober': 10,
    'okt': 10,
    'november': 11,
    'nov': 11,
    'dezember': 12,
    'dez': 12,
  },
  datePrepositions: ['am', 'für', 'fuer', 'zum', 'ab'],
  timePrepositions: ['um', 'ab', 'gegen'],
  weekdayModifiers: [
    'nächsten',
    'nächster',
    'nächstes',
    'nächste',
    'naechsten',
    'naechster',
    'naechstes',
    'naechste',
    'kommenden',
    'kommender',
    'kommendes',
    'kommende',
    'diesen',
    'dieser',
    'dieses',
    'diese',
  ],
  recurrenceWords: ['jeden', 'jede', 'jedes', 'alle'],
  hourSuffixes: ['uhr'],
  numberWords: {
    'ein': 1,
    'eine': 1,
    'eins': 1,
    'zwei': 2,
    'zwo': 2,
    'drei': 3,
    'vier': 4,
    'fünf': 5,
    'fuenf': 5,
    'sechs': 6,
    'sieben': 7,
    'acht': 8,
    'neun': 9,
    'zehn': 10,
    'elf': 11,
    'zwölf': 12,
    'zwoelf': 12,
    'dreizehn': 13,
    'vierzehn': 14,
    'fünfzehn': 15,
    'fuenfzehn': 15,
    'sechzehn': 16,
    'siebzehn': 17,
    'achtzehn': 18,
    'neunzehn': 19,
    'zwanzig': 20,
    'einundzwanzig': 21,
    'zweiundzwanzig': 22,
    'dreiundzwanzig': 23,
  },
  dayParts: {'mittag': '12:00', 'mitternacht': '00:00'},
  amMarkers: ['morgens', 'früh', 'frueh', 'vormittags'],
  amWords: ['morgens', 'früh', 'frueh', 'vormittag', 'vormittags'],
  pmWords: {'nachmittag': 1, 'nachmittags': 1, 'abend': 4, 'abends': 4},
  eveningMeals: ['abendessen', 'abendbrot'],
  pmMarkers: ['nachmittags', 'abends'],
  clock24: true,
  halfWord: 'halb',
  dottedDates: true,
);

const _english = QuickAddWords(
  relativeDays: {
    'today': 0,
    'tomorrow': 1,
    'tmrw': 1,
    'tmr': 1,
    'yesterday': -1,
  },
  weekdays: {
    'sunday': 0,
    'sun': 0,
    'monday': 1,
    'mon': 1,
    'tuesday': 2,
    'tue': 2,
    'tues': 2,
    'wednesday': 3,
    'wed': 3,
    'thursday': 4,
    'thu': 4,
    'thur': 4,
    'thurs': 4,
    'friday': 5,
    'fri': 5,
    'saturday': 6,
    'sat': 6,
  },
  shortWeekdays: {'sun', 'sat', 'wed'},
  ambiguousWeekdays: {'sun', 'sat', 'wed'},
  months: {
    'january': 1,
    'jan': 1,
    'february': 2,
    'feb': 2,
    'march': 3,
    'mar': 3,
    'april': 4,
    'apr': 4,
    'may': 5,
    'june': 6,
    'jun': 6,
    'july': 7,
    'jul': 7,
    'august': 8,
    'aug': 8,
    'september': 9,
    'sep': 9,
    'sept': 9,
    'october': 10,
    'oct': 10,
    'november': 11,
    'nov': 11,
    'december': 12,
    'dec': 12,
  },
  datePrepositions: ['on', 'for', 'by'],
  timePrepositions: ['at'],
  weekdayModifiers: ['next', 'this'],
  recurrenceWords: ['every'],
  hourSuffixes: ["o'clock", 'oclock'],
  numberWords: {
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'eleven': 11,
    'twelve': 12,
  },
  dayParts: {'noon': '12:00', 'midday': '12:00', 'midnight': '00:00'},
  amMarkers: ['am', 'a.m.', 'a.m'],
  pmMarkers: ['pm', 'p.m.', 'p.m'],
  clock24: false,
  dottedDates: false,
);
