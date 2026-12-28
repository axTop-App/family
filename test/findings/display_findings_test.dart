import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/contacts/vcard.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/health/health.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_days.dart';
import 'package:yuvomi_mobile/core/schedule/schedule_patterns.dart';
import 'package:yuvomi_mobile/core/sync/sync_controller.dart';
import 'package:yuvomi_mobile/core/tasks/task_rotation.dart';
import 'package:yuvomi_mobile/core/tasks/task_tags.dart';
import 'package:yuvomi_mobile/core/text/nfc.dart';
import 'package:yuvomi_mobile/core/waste/waste_import.dart';
import 'package:yuvomi_mobile/core/waste/waste_schedules.dart';
import 'package:yuvomi_mobile/features/contacts/contact_screen.dart';
import 'package:yuvomi_mobile/features/documents/documents_providers.dart';
import 'package:yuvomi_mobile/features/health/cycle_import_screen.dart';
import 'package:yuvomi_mobile/features/tasks/task_rotation_sheet.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

DateTime day(int y, int m, int d) => DateTime.utc(y, m, d);

Session sessionWith(Map<String, String> modules) => Session(
  server: Uri.parse('https://example.test'),
  credential: 'device',
  account: Account(
    user: const SessionUser(
      id: 1,
      username: 'ada',
      displayName: 'Ada',
      avatarColor: '#000000',
    ),
    modules: modules,
  ),
);

void main() {
  final l = lookupAppLocalizations(const Locale('de'));

  group('unit of a measurement', () {
    test('takes lbs and another case as the known unit', () {
      expect(knownVitalUnit(['kg', 'lb'], 'lbs'), 'lb');
      expect(knownVitalUnit(['kg', 'lb'], 'LB'), 'lb');
      expect(knownVitalUnit(['kg', 'lb'], ' Kg '), 'kg');
    });

    test('knows nothing of a unit that is none of them', () {
      expect(knownVitalUnit(['kg', 'lb'], 'st'), isNull);
      expect(knownVitalUnit(['kg', 'lb'], null), isNull);
      expect(knownVitalUnit(['kg', 'lb'], ''), isNull);
    });
  });

  group('row of a cycle import', () {
    test('says a start that is no date in the app\'s words', () {
      final text = cycleImportRowText(
        l,
        'Row 3: start_date "32.01.2026" is not a valid date (YYYY-MM-DD).',
      );
      expect(text, contains('Zeile 3'));
      expect(text, contains('32.01.2026'));
      expect(text, isNot(contains('start_date')));
    });

    test('says an end before the start', () {
      expect(
        cycleImportRowText(l, 'Row 7: end_date must not be before start_date.'),
        l.cycleImportRowOrder(7),
      );
    });

    test('leaves a sentence it does not know as it came', () {
      expect(
        cycleImportRowText(l, 'Row 2: something new.'),
        'Row 2: something new.',
      );
    });
  });

  group('label of a contact entry', () {
    test('translates the words of other apps', () {
      expect(contactLabelText(l, 'cell'), l.contactLabelCell);
      expect(contactLabelText(l, 'WORK'), l.contactLabelWork);
      expect(contactLabelText(l, ' home '), l.contactLabelHome);
    });

    test('leaves out "other" and nothing, keeps what was typed', () {
      expect(contactLabelText(l, 'other'), isNull);
      expect(contactLabelText(l, null), isNull);
      expect(contactLabelText(l, 'Ferienhaus'), 'Ferienhaus');
    });
  });

  test('a card shared as text is known by its first line', () {
    expect(isVCardText('BEGIN:VCARD\nVERSION:3.0\nEND:VCARD'), isTrue);
    expect(isVCardText('  begin:vcard\n'), isTrue);
    expect(isVCardText('Milch kaufen'), isFalse);
  });

  group('rights of the last sync', () {
    test('are the same text for the same rights', () {
      expect(
        rightsKeyOf(sessionWith({'tasks': 'write', 'calendar': 'read'})),
        rightsKeyOf(sessionWith({'calendar': 'read', 'tasks': 'write'})),
      );
    });

    test('differ where a right was taken or given back', () {
      expect(
        rightsKeyOf(sessionWith({'contacts': 'none', 'calendar': 'read'})),
        isNot(
          rightsKeyOf(sessionWith({'contacts': 'read', 'calendar': 'read'})),
        ),
      );
    });
  });

  group('next collections of a rhythm', () {
    test('every second week on two days, from the week of the first', () {
      final draft = WasteScheduleDraft(
        kind: WasteRecurrence.weekly,
        anchor: day(2026, 12, 1), // a Tuesday
        interval: 2,
        weekdays: const {2, 5},
      );
      expect(draft.upcoming(day(2026, 12, 1)), [
        day(2026, 12, 1),
        day(2026, 12, 4),
        day(2026, 12, 15),
      ]);
    });

    test('a day of the month a month lacks is its last', () {
      final draft = WasteScheduleDraft(
        kind: WasteRecurrence.monthDay,
        anchor: day(2027, 1, 31),
      );
      expect(draft.movesUpInShortMonths, isTrue);
      expect(draft.upcoming(day(2027, 2, 1)), [
        day(2027, 2, 28),
        day(2027, 3, 31),
        day(2027, 4, 30),
      ]);
    });

    test('a day every month has is no reason for the hint', () {
      final draft = WasteScheduleDraft(
        kind: WasteRecurrence.monthDay,
        anchor: day(2027, 1, 15),
      );
      expect(draft.movesUpInShortMonths, isFalse);
    });

    test('the second Wednesday of every month', () {
      final draft = WasteScheduleDraft(
        kind: WasteRecurrence.monthWeekday,
        anchor: day(2027, 1, 13),
      );
      expect(draft.upcoming(day(2027, 1, 14), count: 2), [
        day(2027, 2, 10),
        day(2027, 3, 10),
      ]);
    });

    test('stops where the rhythm ends, and has none switched off', () {
      final draft = WasteScheduleDraft(
        kind: WasteRecurrence.weekly,
        anchor: day(2026, 12, 1),
        weekdays: const {2},
        validUntil: day(2026, 12, 8),
      );
      expect(draft.upcoming(day(2026, 12, 1)), [
        day(2026, 12, 1),
        day(2026, 12, 8),
      ]);
      expect(
        WasteScheduleDraft(
          kind: WasteRecurrence.weekly,
          anchor: day(2026, 12, 1),
          weekdays: const {2},
          active: false,
        ).upcoming(day(2026, 12, 1)),
        isEmpty,
      );
    });
  });

  test('a calendar file is known by its kind or its name', () {
    expect(isCalendarFile('abfuhr.ICS', null), isTrue);
    expect(isCalendarFile('plan', 'text/calendar; charset=utf-8'), isTrue);
    expect(isCalendarFile('plan.pdf', 'application/pdf'), isFalse);
  });

  group('extra shifts filed in a row', () {
    ShiftDay extra(
      int id,
      DateTime on, {
      int type = 4,
      String? note,
      int user = 1,
    }) => ShiftDay(
      userId: user,
      day: on,
      source: ShiftSource.extra,
      typeId: type,
      extraId: id,
      note: note,
    );

    test('are the days around it with the same kind and note', () {
      final days = [
        extra(1, day(2027, 1, 4)),
        extra(2, day(2027, 1, 5)),
        extra(3, day(2027, 1, 6)),
        extra(4, day(2027, 1, 8)),
        extra(5, day(2027, 1, 7), type: 9),
        extra(6, day(2027, 1, 3), user: 2),
      ];
      expect([for (final d in extraRunOf(days, days[1])) d.extraId], [1, 2, 3]);
    });

    test('is the day alone where nothing lies beside it', () {
      final one = extra(1, day(2027, 1, 4));
      expect(extraRunOf([one], one), [one]);
    });
  });

  group('a pattern hidden from a day to come', () {
    final old = ShiftPattern(
      id: 1,
      userId: 1,
      name: 'Alt',
      anchor: day(2026, 1, 5),
      cycle: 7,
    );
    final coming = ShiftPattern(
      id: 2,
      userId: 1,
      name: 'Neu',
      anchor: day(2027, 3, 1),
      cycle: 7,
      validFrom: day(2027, 3, 1),
    );

    test('names the day and the pattern that takes over', () {
      final later = laterHiddenBy([old, coming], old, day(2027, 1, 10));
      expect(later?.day, day(2027, 3, 1));
      expect(later?.by.name, 'Neu');
    });

    test('is none for the pattern that takes over, and none once it has', () {
      expect(laterHiddenBy([old, coming], coming, day(2027, 1, 10)), isNull);
      expect(laterHiddenBy([old, coming], old, day(2027, 3, 2)), isNull);
    });
  });

  group('composed text', () {
    test('two spellings of a tag are one', () {
      expect(taskTagKey('Cafe\u0301'), taskTagKey('Caf\u00e9'));
    });

    test('a password is counted as the server counts it', () {
      // Seven letters and an accent of its own: seven signs composed.
      expect(passwordTooShort('abcdefe\u0301'), isTrue);
      expect(passwordTooShort('abcdefg\u00e9'), isFalse);
    });
  });

  test('a rotation counts who is no longer a member', () {
    const members = [
      MemberRow(id: 1, displayName: 'Ada', avatarColor: '#000000'),
      MemberRow(id: 2, displayName: 'Ben', avatarColor: '#000000'),
    ];
    final text = describeTaskRotation(
      l,
      const TaskRotation(mode: roundRobin, pool: [1, 7, 2]),
      members,
    );
    expect(text, contains('Ada'));
    expect(text, contains('Ben'));
    expect(text, contains(l.taskRotationGoneShort(1)));
  });

  test('the size of a file takes its unit from the texts', () {
    expect(fileSizeText(l, 512), l.fileSizeBytes('512'));
    expect(fileSizeText(l, 2048), l.fileSizeKilo('2,0'));
    expect(fileSizeText(l, 3 * 1024 * 1024), l.fileSizeMega('3,0'));
  });
}
