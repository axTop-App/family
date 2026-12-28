import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/auth_api.dart';
import 'package:yuvomi_mobile/core/auth/session.dart';
import 'package:yuvomi_mobile/core/calendar/event_rights.dart';
import 'package:yuvomi_mobile/core/db/database.dart';

import '../support/events.dart';

void main() {
  Session session({
    int user = 1,
    String calendar = 'write',
    Map<String, String> capabilities = const {'calendar_edit_others': 'allow'},
  }) => Session(
    server: Uri.parse('https://yuvomi.test'),
    credential: 'device-credential',
    account: Account(
      user: SessionUser(
        id: user,
        username: 'user$user',
        displayName: 'User $user',
        avatarColor: '#FF2D55',
      ),
      modules: {'calendar': calendar},
      capabilities: capabilities,
    ),
  );

  CalendarEventRow single() => event('Zahnarzt', '2026-11-25T11:00');
  CalendarEventRow series({bool? canOverride = true}) => event(
    'Schwimmen',
    '2026-11-24T16:00',
    id: 5,
    seriesId: 5,
    occurrence: '2026-11-24T16:00:00',
    recurrenceRule: 'FREQ=WEEKLY',
  ).copyWith(canOverrideOccurrence: Value(canOverride));

  group('Wer Termine ändern darf', () {
    test('an account that may write changes single appointments and '
        'series', () {
      expect(eventLock(single(), session()), isNull);
      expect(eventLock(series(), session()), isNull);
    });

    test('an account that only reads changes nothing', () {
      expect(
        eventLock(single(), session(calendar: 'read')),
        EventLock.readOnly,
      );
      expect(
        eventLock(single(), session(calendar: 'none')),
        EventLock.readOnly,
      );
      expect(eventLock(single(), null), EventLock.readOnly);
    });

    group('an account that may not change appointments of others', () {
      final child = session(
        user: 4,
        capabilities: const {'calendar_edit_others': 'none'},
      );

      test('cannot change one somebody else created', () {
        expect(eventLock(single(), child), EventLock.notOwner);
        expect(eventLock(series(), child), EventLock.notOwner);
      });

      test('can change one it created itself', () {
        expect(
          eventLock(single().copyWith(createdBy: const Value(4)), child),
          isNull,
        );
      });

      test('can change one it is assigned to', () {
        final assigned = event(
          'Elternabend',
          '2026-11-26T19:00',
          assignees: [
            (id: 1, name: 'Ada', color: '#FF2D55'),
            (id: 4, name: 'Kind', color: '#34C759'),
          ],
        );
        expect(eventLock(assigned, child), isNull);
      });
    });

    test('a sign-in stored before the app asked counts as allowed', () {
      final old = session(user: 4, capabilities: const {});
      expect(old.mayEditOthers('calendar'), isTrue);
      expect(eventLock(single(), old), isNull);
    });
  });

  group('Termine, die die App nicht ändert', () {
    test('a birthday and a name day', () {
      final birthday = event(
        'Geburtstag: Oma Hilde',
        '2026-11-26',
        allDay: true,
        birthdayName: 'Oma Hilde',
        birthdayKind: 'birthday',
        recurrenceRule: 'FREQ=YEARLY;INTERVAL=1',
      );
      expect(eventLock(birthday, session()), EventLock.birthday);
      // Also for an account that could not change anything anyway: it
      // says where birthdays are kept.
      expect(
        eventLock(birthday, session(calendar: 'read')),
        EventLock.birthday,
      );
    });

    test('an appointment from a subscription or a connected calendar is '
        'changed like an own one, as in the web app', () {
      for (final source in ['ics', 'google', 'apple', 'caldav']) {
        final foreign = single().copyWith(externalSource: source);
        expect(eventLock(foreign, session()), isNull, reason: source);
        expect(
          eventLock(foreign, session(calendar: 'read')),
          EventLock.readOnly,
          reason: source,
        );
      }
      final mirrored = single().copyWith(syncTarget: const Value(true));
      expect(eventLock(mirrored, session()), isNull);
    });

    test('a series of which the server lets no single occurrence be '
        'changed, or does not say, is changed as a whole', () {
      for (final canOverride in [false, null]) {
        final own = series(canOverride: canOverride);
        expect(eventLock(own, session()), isNull);
        expect(wholeSeriesOnly(own), SeriesOrigin.own);
        expect(eventLock(own, session(calendar: 'read')), EventLock.readOnly);
      }
    });

    test('where such a series comes from', () {
      SeriesOrigin? origin(String source) => wholeSeriesOnly(
        series(canOverride: false).copyWith(externalSource: source),
      );
      expect(origin('local'), SeriesOrigin.own);
      expect(origin('ics'), SeriesOrigin.subscribed);
      for (final source in ['caldav', 'google', 'apple', 'outlook']) {
        expect(origin(source), SeriesOrigin.connected, reason: source);
      }
    });

    test('a series with changeable occurrences and a single appointment '
        'are none of that', () {
      expect(wholeSeriesOnly(series()), isNull);
      expect(wholeSeriesOnly(single()), isNull);
      expect(
        wholeSeriesOnly(single().copyWith(externalSource: 'caldav')),
        isNull,
      );
    });

    test('an imported appointment is the household\'s own and can be '
        'changed', () {
      final imported = event(
        'Import UTC',
        '2026-11-30T17:00:00Z',
        end: '2026-11-30T18:00:00Z',
      ).copyWith(syncTarget: const Value(false));
      expect(eventLock(imported, session()), isNull);
    });
  });

  group('what the account may do', () {
    test('is read from what /auth/me reports', () {
      final account = Account.fromJson({
        'user': {'id': 4, 'username': 'kind', 'display_name': 'Kind'},
        'permissions': {
          'modules': {'calendar': 'write', 'tasks': 'read'},
          'capabilities': {
            'calendar_edit_others': 'none',
            'notes_edit_others': 'allow',
          },
        },
      });
      expect(account.modules, {'calendar': 'write', 'tasks': 'read'});
      expect(account.capabilities['calendar_edit_others'], 'none');
      final signedIn = Session(
        server: Uri.parse('https://yuvomi.test'),
        credential: 'c',
        account: account,
      );
      expect(signedIn.mayEditOthers('calendar'), isFalse);
      expect(signedIn.mayEditOthers('notes'), isTrue);
    });

    test('survives being stored and read again', () {
      final before = session(
        user: 4,
        capabilities: const {'calendar_edit_others': 'none'},
      );
      final after = Session.fromJson(
        jsonDecode(jsonEncode(before.toJson())) as Map<String, dynamic>,
      )!;
      expect(after.account.capabilities, {'calendar_edit_others': 'none'});
      expect(after.mayEditOthers('calendar'), isFalse);
      expect(after.canWrite('calendar'), isTrue);
    });

    test('a sign-in stored without capabilities still reads', () {
      final stored = {
        'server': 'https://yuvomi.test',
        'credential': 'c',
        'account': {
          'user': {'id': 1, 'username': 'dev', 'display_name': 'Dev'},
          'permissions': {
            'modules': {'calendar': 'write'},
          },
        },
      };
      final read = Session.fromJson(stored)!;
      expect(read.account.capabilities, isEmpty);
      expect(read.mayEditOthers('calendar'), isTrue);
    });
  });

  group('canResetEvent', () {
    CalendarEventRow subscribed({int by = 1, bool? changed = true}) =>
        single().copyWith(
          externalSource: 'ics',
          createdBy: Value(by),
          userModified: Value(changed),
        );

    test('an own subscription changed here may be set back', () {
      expect(canResetEvent(subscribed(), session()), isTrue);
    });

    test('not unchanged, not of somebody else, not without the right to '
        'write, not of a connected calendar', () {
      expect(canResetEvent(subscribed(changed: false), session()), isFalse);
      expect(canResetEvent(subscribed(changed: null), session()), isFalse);
      expect(canResetEvent(subscribed(by: 2), session()), isFalse);
      expect(canResetEvent(subscribed(), session(calendar: 'read')), isFalse);
      expect(
        canResetEvent(
          subscribed().copyWith(externalSource: 'caldav'),
          session(),
        ),
        isFalse,
      );
      expect(canResetEvent(subscribed(), null), isFalse);
    });
  });
}
