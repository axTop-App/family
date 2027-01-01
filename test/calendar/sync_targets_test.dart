import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/calendar/sync_targets.dart';

void main() {
  const familie = 'http://dav.test/anna/familie/';

  final answer = {
    'data': {
      'google': [
        {
          'id': 'ada@example.com',
          'summary': 'Ada',
          'defaultAssigneeUserIds': [1],
          'defaultAssigneeUserId': 1,
        },
      ],
      'caldav': [
        {
          'accountId': 4,
          'accountName': 'Radicale',
          'calendarUrl': familie,
          'calendarName': 'Familie',
          'defaultAssigneeUserIds': [2],
          'defaultAssigneeUserId': 2,
        },
        {
          'accountId': 4,
          'accountName': 'Radicale',
          'calendarUrl': 'http://dav.test/anna/beide/',
          'calendarName': '',
          'defaultAssigneeUserIds': [1, 2],
          'defaultAssigneeUserId': null,
        },
      ],
      'outlook': [
        {
          'accountId': 7,
          'accountName': 'Büro',
          'calendarId': 'AAMk',
          'calendarName': 'Kalender',
        },
      ],
    },
  };

  group('a copy goes first', () {
    SyncTargetChoice google(String id, int? ref) => SyncTargetChoice(
      target: GoogleTarget(id),
      name: id,
      kind: SyncTargetKind.google,
      calendarRef: ref,
    );
    SyncTargetChoice caldav(int account, int? ref) => SyncTargetChoice(
      target: CaldavTarget(account, familie),
      name: 'Familie',
      kind: SyncTargetKind.caldav,
      calendarRef: ref,
    );
    final choices = [google('ada', 5), caldav(4, 6), caldav(8, 6)];

    test('to the calendar of the original', () {
      expect(
        copiedTarget(choices, {
          'external_source': 'google',
          'source_calendar_ref_id': 5,
        }),
        const GoogleTarget('ada'),
      );
      // Two accounts share an address: the one of the original decides.
      expect(
        copiedTarget(choices, {
          'external_source': 'caldav',
          'source_calendar_ref_id': 6,
          'caldav_account_id': 8,
        }),
        const CaldavTarget(8, familie),
      );
      expect(
        copiedTarget(choices, {
          'external_source': 'caldav',
          'source_calendar_ref_id': 6,
        }),
        const LocalTarget(),
      );
      expect(
        copiedTarget(choices, {
          'external_source': 'local',
          'target_google_calendar_id': 'ada',
        }),
        const GoogleTarget('ada'),
      );
    });

    test('nowhere else where that calendar cannot be chosen', () {
      for (final event in [
        {'external_source': 'local'},
        {'external_source': 'apple'},
        {'external_source': 'google', 'source_calendar_ref_id': 77},
        {'external_source': 'ics', 'subscription_shared': 0},
      ]) {
        expect(
          copiedTarget(choices, event),
          const LocalTarget(),
          reason: '$event',
        );
      }
    });

    test('by the rule for new ones from a shared subscription', () {
      const shared = {'external_source': 'ics', 'subscription_shared': 1};
      expect(ofUnsharedSubscription(shared), isFalse);
      expect(copiedTarget(choices, shared), isNull);
      // A server that does not say counts as unshared.
      expect(ofUnsharedSubscription({'external_source': 'ics'}), isTrue);
    });
  });

  test('targets read and write as the web app does', () {
    expect(SyncTarget.parse(''), const LocalTarget());
    expect(SyncTarget.parse(null), const LocalTarget());
    expect(
      SyncTarget.parse('google:ada@example.com'),
      const GoogleTarget('ada@example.com'),
    );
    expect(
      SyncTarget.parse('caldav:4|$familie'),
      const CaldavTarget(4, familie),
    );
    expect(SyncTarget.parse('outlook:7|AAMk'), const OutlookTarget(7, 'AAMk'));
    for (final broken in [
      'google:',
      'caldav:x|y',
      'caldav:4|',
      'caldav:0|u',
      'x:1',
    ]) {
      expect(SyncTarget.parse(broken), isNull, reason: broken);
    }
    expect(const CaldavTarget(4, familie).value, 'caldav:4|$familie');
    expect(const CaldavTarget(4, familie).fields, {
      'target_caldav_account_id': 4,
      'target_caldav_calendar_url': familie,
    });
    expect(const GoogleTarget('g').fields, {'target_google_calendar_id': 'g'});
    expect(const OutlookTarget(7, 'AAMk').fields, {
      'target_outlook_account_id': 7,
      'target_outlook_calendar_id': 'AAMk',
    });
    expect(const LocalTarget().fields, isEmpty);
    expect(const OutlookTarget(7, 'AAMk').leavesOwnCalendar, isFalse);
    expect(const GoogleTarget('g').leavesOwnCalendar, isTrue);
  });

  test('the choices come Google first, named, with their accounts', () {
    final choices = syncTargetsOf(answer);

    expect(
      [for (final c in choices) c.name],
      ['Ada', 'Familie', 'http://dav.test/anna/beide/', 'Kalender'],
    );
    expect(choices[1].account, 'Radicale');
    expect(choices[1].kind, SyncTargetKind.caldav);
    expect(choices[2].assignees, [1, 2]);
    expect(choices[3].assignees, isEmpty);
    expect(syncTargetsOf({'data': null}), isEmpty);
    expect(syncTargetsOf('nonsense'), isEmpty);
  });

  test('the people choose the one calendar that names exactly them', () {
    final choices = syncTargetsOf(answer);

    expect(assigneeTarget(choices, [2]).target, const CaldavTarget(4, familie));
    expect(
      assigneeTarget(choices, [1]).target,
      const GoogleTarget('ada@example.com'),
    );
    expect(
      assigneeTarget(choices, [2, 1]).target,
      const CaldavTarget(4, 'http://dav.test/anna/beide/'),
    );
    expect(assigneeTarget(choices, []).target, isNull);
  });

  test('several fitting calendars or several people without one say so', () {
    final twice = syncTargetsOf({
      'data': {
        'google': [
          {
            'id': 'a',
            'summary': 'A',
            'defaultAssigneeUserIds': [2],
          },
        ],
        'caldav': [
          {
            'accountId': 4,
            'accountName': 'R',
            'calendarUrl': familie,
            'calendarName': 'Familie',
            'defaultAssigneeUserIds': [2],
          },
        ],
      },
    });
    final ambiguous = assigneeTarget(twice, [2]);
    expect(ambiguous.target, isNull);
    expect(ambiguous.ambiguous, isTrue);

    final several = assigneeTarget(twice, [2, 3]);
    expect(several.target, isNull);
    expect(several.severalPeople, isTrue);
    expect(assigneeTarget(twice, [3, 5]).severalPeople, isFalse);
    expect(assigneeTarget(twice, [3]).severalPeople, isFalse);
  });

  test('the target of an appointment, as the server answers it', () {
    expect(SyncTarget.ofEvent(null), const LocalTarget());
    expect(
      SyncTarget.ofEvent({'target_google_calendar_id': null}),
      const LocalTarget(),
    );
    expect(
      SyncTarget.ofEvent({'target_google_calendar_id': 'ada@example.com'}),
      const GoogleTarget('ada@example.com'),
    );
    expect(
      SyncTarget.ofEvent({
        'target_caldav_account_id': 1,
        'target_caldav_calendar_url': 'http://dav/anna/familie/',
        'target_outlook_account_id': 7,
        'target_outlook_calendar_id': 'AAMk',
      }),
      const CaldavTarget(1, 'http://dav/anna/familie/'),
    );
    expect(
      SyncTarget.ofEvent({
        'target_outlook_account_id': 7,
        'target_outlook_calendar_id': 'AAMk',
      }),
      const OutlookTarget(7, 'AAMk'),
    );
  });

  test('a change sends every target field, as the web app does', () {
    expect(const LocalTarget().changeFields, {
      'target_google_calendar_id': null,
      'target_caldav_account_id': null,
      'target_caldav_calendar_url': null,
      'target_outlook_account_id': null,
      'target_outlook_calendar_id': null,
    });
    expect(const GoogleTarget('ada@example.com').changeFields, {
      'target_google_calendar_id': 'ada@example.com',
      'target_caldav_account_id': null,
      'target_caldav_calendar_url': null,
      'target_outlook_account_id': null,
      'target_outlook_calendar_id': null,
    });
  });
}
