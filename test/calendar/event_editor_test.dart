import 'dart:io';
import 'dart:ui' show Locale;

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:yuvomi_mobile/core/account/own_defaults.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/calendar/event_attachment.dart';
import 'package:yuvomi_mobile/core/calendar/event_draft.dart';
import 'package:yuvomi_mobile/core/calendar/event_editor.dart';
import 'package:yuvomi_mobile/core/calendar/event_form_loader.dart';
import 'package:yuvomi_mobile/core/calendar/event_people.dart';
import 'package:yuvomi_mobile/core/calendar/event_reminders.dart';
import 'package:yuvomi_mobile/core/calendar/event_scope.dart';
import 'package:yuvomi_mobile/core/calendar/event_writer.dart';
import 'package:yuvomi_mobile/core/calendar/repeat.dart';
import 'package:yuvomi_mobile/core/calendar/sync_targets.dart';
import 'package:yuvomi_mobile/core/calendar/write_failure.dart';
import 'package:yuvomi_mobile/core/db/database.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_choice.dart';
import 'package:yuvomi_mobile/core/reminders/reminder_service.dart';
import 'package:yuvomi_mobile/core/share/shared_content.dart';
import 'package:yuvomi_mobile/core/sync/outbox.dart';
import 'package:yuvomi_mobile/core/sync/sync_engine.dart';
import 'package:yuvomi_mobile/core/sync/sync_lock.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

import '../support/fake_notifier.dart';
import '../support/fake_server.dart';
import '../support/memory_session_store.dart';
import '../support/zones.dart';

/// The form of an appointment at work against a stand-in server: what it
/// reads when it opens, what it sends when it is saved, and what the device
/// shows and plans afterwards.
void main() {
  const berlin = 'Europe/Berlin';
  const min15 = LeadReminder(Duration(minutes: 15));
  const hour1 = LeadReminder(Duration(hours: 1));
  const day1 = LeadReminder(Duration(days: 1));

  late FakeServer server;
  late AppDatabase db;
  late ApiClient api;
  late SyncEngine engine;
  late FakeNotifier notifier;
  late ReminderService reminders;
  late EventWriter writer;
  late DateTime utcNow;
  late int rightsRead;
  late int sessionsEnded;
  late int monthsDropped;
  late List<int> asked;

  // A device at home; a quarter past one in Berlin on 25 November 2026.
  DateTime clock() => utcNow;
  final device = deviceAt(berlin);

  setUpAll(initializeDateFormatting);

  setUp(() {
    utcNow = DateTime.utc(2026, 11, 25, 12, 15);
    rightsRead = 0;
    sessionsEnded = 0;
    monthsDropped = 0;
    asked = [];
    server = FakeServer()..clock = clock;
    db = AppDatabase(NativeDatabase.memory());
    api = ApiClient(
      server: Uri.parse('https://yuvomi.test'),
      credential: server.credential,
      httpClient: server.client,
    );
    final queue = OutboxQueue(db, clock: clock);
    engine = SyncEngine(
      db: db,
      queue: queue,
      api: api,
      lock: SyncLock(db, clock: clock),
      clock: () => DateTime(2026, 11, 25, 13, 15),
    )..readableModules = const {'shopping', 'tasks', 'calendar'};
    notifier = FakeNotifier();
    reminders = ReminderService(
      db: db,
      queue: queue,
      notifier: notifier,
      settings: MemorySessionStore(),
      api: api,
      lock: SyncLock(db, clock: clock),
      clock: clock,
      texts: () => lookupAppLocalizations(const Locale('de')),
    );
    writer = EventWriter(
      api: api,
      db: db,
      reminders: reminders,
      userId: server.userId,
      clock: () => DateTime(2026, 11, 25, 13, 15),
      refreshCalendar: () async {
        try {
          await engine.run(fresh: true);
          return true;
        } on ApiException {
          return false;
        }
      },
      refreshPlan: () async {
        try {
          await reminders.refresh();
        } on ApiException {
          // The next refresh tries again.
        }
      },
      refreshRights: () async => rightsRead++,
      sessionEnded: () async => sessionsEnded++,
      calendarChanged: () => monthsDropped++,
    );
  });

  tearDown(() => db.close());

  DateTime at(int year, int month, int day, [int hour = 0, int minute = 0]) =>
      DateTime.utc(year, month, day, hour, minute);

  Future<bool> yes(int count) async {
    asked.add(count);
    return true;
  }

  Future<bool> no(int count) async {
    asked.add(count);
    return false;
  }

  EventEditor editorOf({
    CalendarEventRow? held,
    CalendarEventRow? copyOf,
    EventScope scope = EventScope.single,
    String? day,
    List<int>? people,
    EventDefaults defaults = const EventDefaults(),
    int? me,
  }) => EventEditor(
    loader: EventFormLoader(api: api, db: db),
    writer: writer,
    held: held,
    copyOf: copyOf,
    scope: scope,
    day: day,
    people: people,
    zone: berlin,
    device: device,
    defaults: defaults,
    me: me,
    clock: clock,
  );

  Future<List<CalendarEventRow>> held() =>
      (db.select(db.calendarEvents)..orderBy([
            (e) => OrderingTerm.asc(e.startsAt),
            (e) => OrderingTerm.asc(e.eventId),
          ]))
          .get();

  Future<CalendarEventRow> heldRow(int id, [String occurrence = '']) async =>
      (await held()).singleWhere(
        (e) => e.eventId == id && e.occurrence == occurrence,
      );

  /// Start and title of what the device shows between two days.
  Future<List<String>> shown(String from, String to) async => [
    for (final e in await held())
      if (e.startsAt.substring(0, 10).compareTo(from) >= 0 &&
          e.startsAt.substring(0, 10).compareTo(to) <= 0)
        '${e.startsAt} ${e.title}',
  ];

  List<String> sentAfter(int mark) => server.requests.sublist(mark);

  /// A weekly series on Mondays at six, as the web app would create it,
  /// known to the device.
  Future<int> weekly() async {
    final answer = await api.post(
      '/calendar',
      body: {
        'title': 'Chor',
        'start_datetime': '2026-12-07T18:00',
        'end_datetime': '2026-12-07T19:00',
        'recurrence_rule': 'FREQ=WEEKLY',
      },
    );
    await engine.run(fresh: true);
    return (answer as Map<String, dynamic>)['data']['id'] as int;
  }

  group('Duplizieren', () {
    Future<int> file(Map<String, Object?> body) async {
      final answer = await api.post('/calendar', body: body);
      await engine.run(fresh: true);
      return (answer as Map<String, dynamic>)['data']['id'] as int;
    }

    test('takes over what says what, when, where and who, but neither the '
        'repetition nor the countdown', () async {
      final id = await file({
        'title': 'Chor',
        'start_datetime': '2026-12-07T18:00',
        'end_datetime': '2026-12-07T19:30',
        'recurrence_rule': 'FREQ=WEEKLY;COUNT=3',
        'location': 'Aula',
        'description': 'Noten',
        'countdown': true,
        'is_marker': true,
        'visibility': 'assignees',
        'color': '#FF2D55',
        'assigned_to': [2, 1],
      });
      final row = (await held()).where((e) => e.eventId == id).toList()[1];
      final editor = editorOf(
        copyOf: row,
        defaults: const EventDefaults(assignMe: true),
        me: 1,
      );
      await editor.open();

      expect(editor.isNew, isTrue);
      expect(editor.draft.start, at(2026, 12, 14, 18));
      expect(editor.draft.repeat, const NoRepeat());
      expect(server.requests.where((r) => r.startsWith('POST')), hasLength(1));

      await editor.save(confirm: yes);
      final body = Map.of(server.bodies['POST /calendar'] as Map);
      expect((body.remove('assigned_to') as List).toSet(), {1, 2});
      expect(body, {
        'title': 'Chor',
        'start_datetime': '2026-12-14T18:00',
        'end_datetime': '2026-12-14T19:30',
        'all_day': false,
        'location': 'Aula',
        'description': 'Noten',
        'is_marker': true,
        'visibility': 'assignees',
        'color': '#FF2D55',
      });
      expect(await shown('2026-12-14', '2026-12-14'), [
        '2026-12-14T18:00 Chor',
        '2026-12-14T18:00 Chor',
      ]);
    });

    test('from a subscription only its owner sees it stays private', () async {
      server.subscriptions.add({'id': 9, 'name': 'Verein', 'shared': false});
      final id = server.addEvent(
        'Spiel',
        '2026-12-05T15:00',
        fields: {'external_source': 'ics', 'subscription_id': 9},
      );
      await engine.run(fresh: true);
      final editor = editorOf(copyOf: await heldRow(id));
      await editor.open();
      expect(editor.draft.visibility, 'private');
      expect(editor.draft.title, 'Spiel');

      server.subscriptions.last['shared'] = true;
      await editor.open();
      expect(editor.draft.visibility, 'all');
    });

    test('the place comes along in one line, a link unchanged', () async {
      Future<String> copied(String place) async {
        final id = server.addEvent(
          'Spiel',
          '2026-12-05T15:00',
          fields: {'location': place},
        );
        await engine.run(fresh: true);
        final editor = editorOf(copyOf: await heldRow(id));
        await editor.open();
        return editor.draft.location;
      }

      expect(
        await copied('Halle\\, Ring 7\n50667 Köln'),
        'Halle, Ring 7, 50667 Köln',
      );
      expect(
        await copied('Raum 3\nhttps://meet.example/a;b'),
        'Raum 3 https://meet.example/a;b',
      );
    });

    test('without a connection what the device holds has to do', () async {
      final id = await file({
        'title': 'Zahnarzt',
        'start_datetime': '2026-12-03T09:00',
        'end_datetime': '2026-12-03T10:00',
      });
      final row = await heldRow(id);
      server.offline = true;
      final editor = editorOf(copyOf: row);
      await editor.open();
      expect(editor.draft.title, 'Zahnarzt');
      expect(editor.draft.start, at(2026, 12, 3, 9));
    });
  });

  group('Vorgaben eines Kalenders', () {
    int calendar(List<int> people, String visibility) {
      server.localCalendars.add({
        'id': 7,
        'name': 'Eltern',
        'color': '#34C759',
        'is_default': false,
        'sort_order': 1,
        'default_visibility': visibility,
        'default_assignee_user_ids': people,
      });
      return 7;
    }

    test('come with the choice of the calendar and go with another', () async {
      final parents = calendar([2], 'assignees');
      await engine.run();
      final editor = editorOf(
        day: '2026-12-03',
        defaults: const EventDefaults(assignMe: true),
        me: 1,
      );
      await editor.open();
      expect(editor.draft.assignees, [1]);

      editor.edit((d) => d.withCalendar(parents));
      expect(editor.draft.assignees, [2]);
      expect(editor.draft.visibility, 'assignees');

      editor.edit((d) => d.withCalendar(1));
      expect(editor.draft.assignees, [1]);
      expect(editor.draft.visibility, 'all');
    });

    test('leave alone what the person chose', () async {
      final parents = calendar([2], 'assignees');
      await engine.run();
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      editor
        ..edit((d) => d.copyWith(assignees: [1]))
        ..edit((d) => d.copyWith(visibility: 'private'))
        ..edit((d) => d.withCalendar(parents));
      expect(editor.draft.assignees, [1]);
      expect(editor.draft.visibility, 'private');
    });

    test('do not touch an appointment that exists', () async {
      final parents = calendar([2], 'private');
      final id = server.addEvent('Zahnarzt', '2026-12-03T09:00');
      await engine.run(fresh: true);
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      editor.edit((d) => d.withCalendar(parents));
      expect(editor.draft.assignees, isEmpty);
      expect(editor.draft.visibility, 'all');
    });

    test(
      'keep the appointment where its people have a connected calendar',
      () async {
        final parents = calendar([2], 'all');
        server.syncTargets = {
          'google': [
            {
              'id': 'ben@example.com',
              'summary': 'Ben',
              'defaultAssigneeUserIds': [2],
            },
          ],
          'caldav': <Map<String, dynamic>>[],
          'outlook': <Map<String, dynamic>>[],
        };
        await engine.run();
        final editor = editorOf(day: '2026-12-03');
        await editor.open();
        editor.edit((d) => d.withCalendar(parents));
        expect(editor.draft.assignees, [2]);
        expect(editor.draft.target, const LocalTarget());
      },
    );
  });

  group('Ein Wochentag im Monat', () {
    test('moves along with the start', () async {
      await engine.run();
      final editor = editorOf(day: '2026-12-17');
      await editor.open();
      expect(editor.data!.offersMonthWeekday, isTrue);
      editor
        ..edit(
          (d) => d.copyWith(
            title: 'Stammtisch',
            repeat: const RuleRepeat(
              RepeatFreq.monthly,
              nth: MonthWeekday(3, 'TH'),
            ),
          ),
        )
        ..edit((d) => withStart(d, at(2026, 12, 8, 19)));
      expect(ruleOf(editor.draft.repeat), 'FREQ=MONTHLY;BYDAY=2TU');
      await editor.save(confirm: yes);
      expect(await shown('2026-12-01', '2027-02-28'), [
        '2026-12-08T19:00 Stammtisch',
        '2027-01-12T19:00 Stammtisch',
        '2027-02-09T19:00 Stammtisch',
      ]);
    });

    test('is not offered by an older server, nor is the thin band', () async {
      server.version = '2.95.0';
      await engine.run();
      final editor = editorOf(day: '2026-12-17');
      await editor.open();
      expect(editor.data!.offersMonthWeekday, isFalse);
      expect(editor.data!.offersMarker, isFalse);
    });
  });

  group('Sync-Ziel', () {
    const familie = 'http://dav.test/anna/familie/';

    void offer() => server.syncTargets = {
      'google': [
        {
          'id': 'ada@example.com',
          'summary': 'Ada',
          'defaultAssigneeUserIds': [1],
        },
      ],
      'caldav': [
        {
          'accountId': 4,
          'accountName': 'Radicale',
          'calendarUrl': familie,
          'calendarName': 'Familie',
          'defaultAssigneeUserIds': [2],
        },
      ],
      'outlook': <Map<String, dynamic>>[],
    };

    test('without connected calendars nothing changes', () async {
      await engine.run();
      final editor = editorOf(day: '2026-12-03');
      await editor.open();

      expect(editor.data!.targets, isEmpty);
      expect(editor.draft.target, const LocalTarget());
      expect(server.requests, contains('GET /calendar/sync-targets'));
    });

    test('the people choose the calendar, and it goes with the appointment '
        'instead of an own calendar', () async {
      offer();
      await engine.run();
      final editor = editorOf(
        day: '2026-12-03',
        defaults: const EventDefaults(assignMe: true),
        me: 2,
      );
      await editor.open();

      expect(editor.draft.target, const CaldavTarget(4, familie));
      expect(editor.dirty, isFalse);
      editor.draft = editor.draft.copyWith(title: 'Elternabend');
      await editor.save(confirm: yes);

      final body = server.bodies['POST /calendar'] as Map;
      expect(body['target_caldav_account_id'], 4);
      expect(body['target_caldav_calendar_url'], familie);
      expect(body.containsKey('local_calendar_id'), isFalse);
    });

    test('opened for somebody it starts with them and their calendar, not '
        'with the own default; for nobody with nobody', () async {
      offer();
      await engine.run();
      final editor = editorOf(
        day: '2026-12-03',
        people: [1, 99],
        defaults: const EventDefaults(assignMe: true),
        me: 2,
      );
      await editor.open();
      // 99 is not in the household.
      expect(editor.draft.assignees, [1]);
      expect(editor.draft.target, const GoogleTarget('ada@example.com'));
      expect(editor.dirty, isFalse);

      final family = editorOf(
        day: '2026-12-03',
        people: const [],
        defaults: const EventDefaults(assignMe: true),
        me: 2,
      );
      await family.open();
      expect(family.draft.assignees, isEmpty);
      expect(family.draft.target, const LocalTarget());
    });

    test('changing the people changes it, until the person chooses', () async {
      offer();
      await engine.run();
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      expect(editor.draft.target, const LocalTarget());

      editor.draft = editor.draft.copyWith(assignees: [1]);
      editor.followPeople();
      expect(editor.draft.target, const GoogleTarget('ada@example.com'));

      editor.chooseTarget(const LocalTarget());
      editor.draft = editor.draft.copyWith(assignees: [2]);
      editor.followPeople();
      expect(editor.draft.target, const LocalTarget());
      expect(editor.dirty, isTrue);
    });

    test(
      'without fitting people the own default applies, where offered',
      () async {
        offer();
        await engine.run();
        var editor = editorOf(
          day: '2026-12-03',
          defaults: const EventDefaults(target: 'google:ada@example.com'),
        );
        await editor.open();
        expect(editor.draft.target, const GoogleTarget('ada@example.com'));

        editor = editorOf(
          day: '2026-12-03',
          defaults: const EventDefaults(target: 'caldav:9|http://weg/'),
        );
        await editor.open();
        expect(editor.draft.target, const LocalTarget());
      },
    );

    test('several people without a calendar of their own say so', () async {
      offer();
      await engine.run();
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      editor.draft = editor.draft.copyWith(assignees: [1, 2]);
      editor.followPeople();

      expect(editor.draft.target, const LocalTarget());
      expect(editor.targetHint, TargetHint.severalPeople);
      editor.chooseTarget(const CaldavTarget(4, familie));
      expect(editor.targetHint, isNull);
    });

    test('an existing appointment reads the targets, but its people do not '
        'choose one', () async {
      offer();
      final answer = await api.post(
        '/calendar',
        body: {
          'title': 'Zahnarzt',
          'start_datetime': '2026-12-03T09:00',
          'end_datetime': '2026-12-03T10:00',
        },
      );
      await engine.run(fresh: true);
      final id = (answer as Map<String, dynamic>)['data']['id'] as int;
      final row = await heldRow(id);
      server.requests.clear();
      final editor = editorOf(held: row);
      await editor.open();

      // Since Nr. 32a the target of an appointment that exists may be
      // changed by hand; opening and saving moves nothing.
      expect(editor.data!.targets, isNotEmpty);
      expect(server.requests, contains('GET /calendar/sync-targets'));
      editor.draft = editor.draft.copyWith(assignees: [2]);
      editor.followPeople();
      expect(editor.draft.target, const LocalTarget());
    });

    test('without network the form offers none', () async {
      offer();
      await engine.run();
      server.offline = true;
      final editor = editorOf(day: '2026-12-03');
      await editor.open();

      expect(editor.data!.targets, isEmpty);
      expect(editor.draft.target, const LocalTarget());
    });
  });

  group('Termin anlegen', () {
    test('a new appointment on the chosen day is with the server and in '
        'the calendar at once', () async {
      await engine.run();
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      expect(editor.isNew, isTrue);
      expect(editor.draft.start, at(2026, 12, 3, 9));
      expect(editor.dirty, isFalse);

      editor.draft = editor.draft.copyWith(title: 'Zahnarzt');
      expect(editor.dirty, isTrue);
      final outcome = await editor.save(confirm: yes);

      expect(outcome, isA<EventSaved>());
      expect(server.bodies['POST /calendar'], {
        'title': 'Zahnarzt',
        'start_datetime': '2026-12-03T09:00',
        'end_datetime': '2026-12-03T10:00',
        'all_day': false,
      });
      final event = server.events.single;
      expect(event['local_calendar_id'], 1);
      expect(event['visibility'], 'all');
      expect(event['assigned_to'], isNull);
      expect(await shown('2026-12-03', '2026-12-03'), [
        '2026-12-03T09:00 Zahnarzt',
      ]);
      expect(server.requests, isNot(contains('PUT /reminders')));
      expect(monthsDropped, 1);
    });

    test('it is in the calendar also when the appointments cannot be read '
        'again afterwards', () async {
      await engine.run();
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      editor.draft = editor.draft.copyWith(title: 'Zahnarzt');

      server.failures.add((method: 'GET', path: '/calendar', status: 500));
      final outcome = await editor.save(confirm: yes);

      expect((outcome as EventSaved).calendarFresh, isFalse);
      expect(await shown('2026-12-03', '2026-12-03'), [
        '2026-12-03T09:00 Zahnarzt',
      ]);
    });

    test('today the form proposes the next full hour', () async {
      final editor = editorOf(day: '2026-11-25');
      await editor.open();
      expect(editor.draft.start, at(2026, 11, 25, 14));
      expect(editor.draft.end, at(2026, 11, 25, 15));
    });

    test('without a title nothing is sent', () async {
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      expect(editor.problems, {DraftProblem.titleMissing});
      final mark = server.requests.length;
      expect(() => editor.save(confirm: yes), throwsStateError);
      expect(sentAfter(mark), isEmpty);
    });

    test('an end before the start never reaches the server, which would '
        'take it', () async {
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      editor.draft = editor.draft
          .copyWith(title: 'Verkehrt')
          .withEnd(at(2026, 12, 3, 8));
      expect(editor.problems, {DraftProblem.endBeforeStart});
      expect(() => editor.save(confirm: yes), throwsStateError);
      expect(server.events, isEmpty);
    });

    test('two quick taps on "save" make one appointment', () async {
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      editor.draft = editor.draft.copyWith(title: 'Zahnarzt');
      final outcomes = await Future.wait([
        editor.save(confirm: yes),
        editor.save(confirm: yes),
      ]);
      expect(outcomes, everyElement(isA<EventSaved>()));
      expect(server.events, hasLength(1));
    });

    test('where the household has several calendars the form shows the '
        'default one and files where the person chose', () async {
      server.localCalendars.add({
        'id': 2,
        'name': 'Schule',
        'color': '#34C759',
        'is_default': false,
        'sort_order': 1,
      });
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      expect(editor.showsCalendar, isTrue);
      expect(editor.draft.calendarId, 1);

      editor.draft = editor.draft
          .copyWith(title: 'Elternabend')
          .withCalendar(2);
      await editor.save(confirm: yes);
      expect(server.events.single['local_calendar_name'], 'Schule');
    });

    test('with one calendar the form does not ask and sends none', () async {
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      expect(editor.showsCalendar, isFalse);
      expect(editor.draft.calendarId, isNull);
    });

    test('a new weekly series stands in the calendar with its '
        'occurrences', () async {
      final editor = editorOf(day: '2026-12-07');
      await editor.open();
      editor.draft = editor.draft
          .copyWith(
            title: 'Chor',
            start: at(2026, 12, 7, 18),
            repeat: const RuleRepeat(RepeatFreq.weekly),
          )
          .withEnd(at(2026, 12, 7, 19));
      expect(editor.remindsBeforeFirstOnly, isTrue);

      final outcome = await editor.save(confirm: yes);

      expect(outcome, isA<EventSaved>());
      expect(await shown('2026-12-07', '2026-12-21'), [
        '2026-12-07T18:00 Chor',
        '2026-12-14T18:00 Chor',
        '2026-12-21T18:00 Chor',
      ]);
      expect(
        (await heldRow(
          server.events.first['id'] as int,
          '2026-12-14T18:00:00',
        )).canOverrideOccurrence,
        isTrue,
      );
    });
  });

  group('Termin bearbeiten', () {
    late int id;

    setUp(() async {
      id = server.addEvent(
        'Zahnarzt',
        '2026-12-03T09:00',
        end: '2026-12-03T10:00',
        fields: {'location': 'Praxis', 'color': '#34C759'},
      );
      await engine.run();
    });

    test('a changed title is all the server is sent', () async {
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      expect(editor.before!.location, 'Praxis');

      editor.draft = editor.draft.copyWith(title: 'Zahnärztin');
      final outcome = await editor.save(confirm: yes);

      expect(outcome, isA<EventSaved>());
      expect(server.bodies['PUT /calendar/$id'], {'title': 'Zahnärztin'});
      final event = server.eventRow(id)!;
      expect(event['start_datetime'], '2026-12-03T09:00');
      expect(event['color'], '#34C759');
      expect((await heldRow(id)).title, 'Zahnärztin');
    });

    test('nothing changed sends nothing', () async {
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      final mark = server.requests.length;

      expect(await editor.save(confirm: yes), isA<EventSaved>());
      expect(sentAfter(mark), isEmpty);
    });

    test('what somebody else changed meanwhile stays', () async {
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      // In the web app, while the form is open.
      server.eventRow(id)!['location'] = 'Neue Praxis';

      editor.draft = editor.draft.copyWith(title: 'Zahnärztin');
      await editor.save(confirm: yes);

      expect(server.eventRow(id)!['title'], 'Zahnärztin');
      expect(server.eventRow(id)!['location'], 'Neue Praxis');
      expect((await heldRow(id)).location, 'Neue Praxis');
    });

    test(
      'a moved appointment stands on its new day and not on the old',
      () async {
        final editor = editorOf(held: await heldRow(id));
        await editor.open();
        editor.draft = withStart(editor.draft, at(2026, 12, 4, 14));
        await editor.save(confirm: yes);

        expect(await shown('2026-12-03', '2026-12-04'), [
          '2026-12-04T14:00 Zahnarzt',
        ]);
        expect(server.eventRow(id)!['end_datetime'], '2026-12-04T15:00');
      },
    );

    test('an imported appointment keeps its instant when only the title '
        'changes', () async {
      final imported = server.addEvent(
        'Import UTC',
        '2026-11-30T17:00:00Z',
        end: '2026-11-30T18:00:00Z',
      );
      await engine.run(fresh: true);
      final editor = editorOf(held: await heldRow(imported));
      await editor.open();
      expect(editor.draft.start, at(2026, 11, 30, 18));

      editor.draft = editor.draft.copyWith(title: 'Import');
      await editor.save(confirm: yes);

      expect(server.bodies['PUT /calendar/$imported'], {'title': 'Import'});
      expect(
        server.eventRow(imported)!['start_datetime'],
        '2026-11-30T17:00:00Z',
      );
    });

    test('a device in another zone sends the time of the household and '
        'says whose time the form shows', () async {
      final editor = EventEditor(
        loader: EventFormLoader(api: api, db: db),
        writer: writer,
        held: await heldRow(id),
        zone: berlin,
        device: deviceAt('Europe/Lisbon'),
        clock: clock,
      );
      await editor.open();
      // Nine in Berlin shows as eight in Lisbon.
      expect(editor.draft.start, at(2026, 12, 3, 8));
      expect(editor.otherZoneThanHousehold, isTrue);

      editor.draft = withStart(editor.draft, at(2026, 12, 3, 18));
      await editor.save(confirm: yes);
      expect(server.eventRow(id)!['start_datetime'], '2026-12-03T19:00');

      final atHome = editorOf(held: await heldRow(id));
      await atHome.open();
      expect(atHome.otherZoneThanHousehold, isFalse);
    });
  });

  group('Umfang einer Änderung an einer Serie', () {
    late int series;

    setUp(() async => series = await weekly());

    Future<EventEditor> opened(String slot, EventScope scope) async {
      final editor = editorOf(held: await heldRow(series, slot), scope: scope);
      await editor.open();
      return editor;
    }

    test(
      'only this appointment: one occurrence moves, the others stay',
      () async {
        final editor = await opened('2026-12-14T18:00:00', EventScope.thisOnly);
        expect(editor.showsRepeat, isFalse);
        expect(editor.showsCalendar, isFalse);

        editor.draft = withStart(editor.draft, at(2026, 12, 14, 19, 30));
        final outcome = await editor.save(confirm: yes);

        expect(outcome, isA<EventSaved>());
        expect(
          server.requests,
          contains('PUT /calendar/$series/occurrences/2026-12-14T18%3A00%3A00'),
        );
        expect(await shown('2026-12-07', '2026-12-21'), [
          '2026-12-07T18:00 Chor',
          '2026-12-14T19:30 Chor',
          '2026-12-21T18:00 Chor',
        ]);
      },
    );

    test('this and all following: later occurrences change, earlier ones '
        'stay', () async {
      final editor = await opened('2027-01-04T18:00:00', EventScope.following);
      expect(editor.showsRepeat, isTrue);
      expect(editor.offersNoRepeat, isFalse);
      expect(editor.showsCalendar, isFalse);

      editor.draft = withStart(editor.draft, at(2027, 1, 4, 20));
      await editor.save(confirm: yes);

      expect(await shown('2026-12-21', '2027-01-11'), [
        '2026-12-21T18:00 Chor',
        '2026-12-28T18:00 Chor',
        '2027-01-04T20:00 Chor',
        '2027-01-11T20:00 Chor',
      ]);
    });

    test('this and all following with another repetition', () async {
      final editor = await opened('2027-01-04T18:00:00', EventScope.following);
      editor.draft = editor.draft.copyWith(
        repeat: const RuleRepeat(RepeatFreq.weekly, interval: 2),
      );
      await editor.save(confirm: yes);

      expect(await shown('2026-12-28', '2027-02-01'), [
        '2026-12-28T18:00 Chor',
        '2027-01-04T18:00 Chor',
        '2027-01-18T18:00 Chor',
        '2027-02-01T18:00 Chor',
      ]);
    });

    test('all appointments: a new time is the time of every occurrence, '
        'also the earlier ones; a changed one keeps its own', () async {
      await api.put(
        '/calendar/$series/occurrences/2026-12-14T18%3A00%3A00',
        body: {
          'start_datetime': '2026-12-14T19:30',
          'end_datetime': '2026-12-14T20:30',
        },
      );
      await engine.run(fresh: true);
      final editor = await opened('2027-01-04T18:00:00', EventScope.all);
      expect(editor.data!.seriesStart, '2026-12-07T18:00');
      expect(editor.data!.series!.end, '2026-12-07T19:00');

      editor.draft = withStart(editor.draft, at(2027, 1, 4, 17));
      final outcome = await editor.save(confirm: yes);

      expect(outcome, isA<EventSaved>());
      expect(server.bodies['PUT /calendar/$series'], {
        'start_datetime': '2026-12-07T17:00',
        'end_datetime': '2026-12-07T18:00',
      });
      expect(await shown('2026-12-07', '2026-12-21'), [
        '2026-12-07T17:00 Chor',
        '2026-12-14T19:30 Chor',
        '2026-12-21T17:00 Chor',
      ]);
      expect(asked, isEmpty);
    });

    test('all appointments moved by a day: the series takes place on the '
        'new weekday from its first appointment on', () async {
      final editor = await opened('2027-01-04T18:00:00', EventScope.all);
      editor.draft = withStart(editor.draft, at(2027, 1, 5, 18));
      await editor.save(confirm: yes);

      expect(await shown('2026-12-07', '2026-12-16'), [
        '2026-12-08T18:00 Chor',
        '2026-12-15T18:00 Chor',
      ]);
    });

    test('a foreign rule stays when something else changes, and its '
        'days cannot be moved', () async {
      final answer = await api.post(
        '/calendar',
        body: {
          'title': 'Training',
          'start_datetime': '2026-12-07T17:00',
          'recurrence_rule': 'FREQ=DAILY;BYDAY=MO,WE,FR',
        },
      );
      final training = (answer as Map<String, dynamic>)['data']['id'] as int;
      await engine.run(fresh: true);
      final editor = editorOf(
        held: await heldRow(training, '2026-12-09T17:00:00'),
        scope: EventScope.all,
      );
      await editor.open();
      expect(editor.foreignRepeat, isTrue);
      expect(editor.dayFixed, isTrue);

      editor.draft = editor.draft.copyWith(location: 'Halle 2');
      await editor.save(confirm: yes);

      expect(server.bodies['PUT /calendar/$training'], {'location': 'Halle 2'});
      expect(
        [
          for (final line in await shown('2026-12-07', '2026-12-11'))
            if (line.endsWith('Training')) line,
        ],
        [
          '2026-12-07T17:00 Training',
          '2026-12-09T17:00 Training',
          '2026-12-11T17:00 Training',
        ],
      );
    });

    test('an appointment that does not repeat is not asked about its '
        'reach', () async {
      final single = server.addEvent('Zahnarzt', '2026-12-03T09:00');
      await engine.run(fresh: true);
      expect(isOccurrence(await heldRow(single)), isFalse);
      expect(
        isOccurrence(await heldRow(series, '2026-12-14T18:00:00')),
        isTrue,
      );
    });
  });

  group('Rückfrage bei verlegten Vorkommen', () {
    late int series;

    setUp(() async {
      series = await weekly();
      await api.put(
        '/calendar/$series/occurrences/2026-12-14T18%3A00%3A00',
        body: {'title': 'Chor in der Kirche'},
      );
      await engine.run(fresh: true);
    });

    Future<EventEditor> movedToTuesday() async {
      final editor = editorOf(
        held: await heldRow(series, '2026-12-21T18:00:00'),
        scope: EventScope.all,
      );
      await editor.open();
      editor.draft = withStart(editor.draft, at(2026, 12, 22, 18));
      return editor;
    }

    test('confirmed: the series moves and the changed occurrence stays as '
        'an appointment of its own', () async {
      final editor = await movedToTuesday();
      final outcome = await editor.save(confirm: yes);

      expect(outcome, isA<EventSaved>());
      expect(asked, [1]);
      expect(
        server.bodies['PUT /calendar/$series']!['confirmed_orphan_count'],
        1,
      );
      expect(await shown('2026-12-07', '2026-12-16'), [
        '2026-12-08T18:00 Chor',
        '2026-12-14T18:00 Chor in der Kirche',
        '2026-12-15T18:00 Chor',
      ]);
      final loose = (await held()).singleWhere(
        (e) => e.title == 'Chor in der Kirche',
      );
      expect(loose.seriesId, isNull);
    });

    test('not confirmed: nothing changes and the form keeps what was '
        'entered', () async {
      final editor = await movedToTuesday();
      final outcome = await editor.save(confirm: no);

      expect(outcome, isA<SaveCancelled>());
      expect(asked, [1]);
      expect(await shown('2026-12-07', '2026-12-08'), [
        '2026-12-07T18:00 Chor',
      ]);
      expect(editor.draft.start, at(2026, 12, 22, 18));
      expect(editor.dirty, isTrue);
    });

    test('the number changed meanwhile: the app asks again with the new '
        'one', () async {
      final editor = await movedToTuesday();
      final outcome = await editor.save(
        confirm: (count) async {
          asked.add(count);
          if (asked.length == 1) {
            // Somebody changes another occurrence while the question is open.
            await api.put(
              '/calendar/$series/occurrences/2026-12-28T18%3A00%3A00',
              body: {'title': 'Chor, Weihnachtsfeier'},
            );
          }
          return true;
        },
      );

      expect(outcome, isA<EventSaved>());
      expect(asked, [1, 2]);
    });
  });

  group('Vorkommen und Serien löschen', () {
    late int series;

    setUp(() async => series = await weekly());

    Future<DeleteOutcome> delete(String slot, EventScope scope) async =>
        writer.delete(EventTarget.of(await heldRow(series, slot)), scope);

    test('only this occurrence', () async {
      final outcome = await delete('2026-12-21T18:00:00', EventScope.thisOnly);
      expect(outcome, isA<EventDeleted>());
      expect(await shown('2026-12-14', '2026-12-28'), [
        '2026-12-14T18:00 Chor',
        '2026-12-28T18:00 Chor',
      ]);
    });

    test('this and all following', () async {
      await delete('2026-12-21T18:00:00', EventScope.following);
      expect(await shown('2026-12-01', '2027-03-01'), [
        '2026-12-07T18:00 Chor',
        '2026-12-14T18:00 Chor',
      ]);
    });

    test('all appointments, with the ones that were changed', () async {
      await api.put(
        '/calendar/$series/occurrences/2026-12-14T18%3A00%3A00',
        body: {'title': 'Chor in der Kirche'},
      );
      await engine.run(fresh: true);
      await delete('2026-12-21T18:00:00', EventScope.all);

      expect(await held(), isEmpty);
      expect(server.events, isEmpty);
    });

    test('the device shows it gone before anything is read again', () async {
      server.failures.add((method: 'GET', path: '/calendar', status: 500));
      final outcome = await delete('2026-12-21T18:00:00', EventScope.thisOnly);

      expect((outcome as EventDeleted).calendarFresh, isFalse);
      expect(await shown('2026-12-21', '2026-12-21'), isEmpty);
      expect(await shown('2026-12-14', '2026-12-14'), hasLength(1));
    });
  });

  group('Termin löschen', () {
    late int id;

    setUp(() async {
      id = server.addEvent('Probe', '2026-11-26T10:00');
      server.addReminder('event', id, utcNow.add(const Duration(hours: 20)), {
        'entity_title': 'Probe',
      });
      await engine.run();
      await reminders.refresh();
    });

    test('it is gone from the server and the calendar, and nothing '
        'reminds of it', () async {
      expect(notifier.planned, hasLength(1));
      final outcome = await writer.delete(
        EventTarget.of(await heldRow(id)),
        EventScope.single,
      );

      expect(outcome, isA<EventDeleted>());
      expect(server.events, isEmpty);
      expect(await held(), isEmpty);
      expect(notifier.planned, isEmpty);
      expect(await db.select(db.reminderPlan).get(), isEmpty);
    });

    test('without a connection it stays, and the app says why', () async {
      final target = EventTarget.of(await heldRow(id));
      server.offline = true;
      final outcome = await writer.delete(target, EventScope.single);

      expect((outcome as NotDeleted).failure, WriteFailure.offline);
      server.offline = false;
      expect(server.events, hasLength(1));
      expect(await held(), hasLength(1));
      expect(notifier.planned, hasLength(1));
    });

    test(
      'one that somebody else just deleted is gone without an error',
      () async {
        final target = EventTarget.of(await heldRow(id));
        server.removeEvent(id);
        final outcome = await writer.delete(target, EventScope.single);

        expect(outcome, isA<EventDeleted>());
        expect(await held(), isEmpty);
        expect(notifier.planned, isEmpty);
      },
    );

    test('an account that may not delete it is told so, and its rights '
        'are read again', () async {
      final target = EventTarget.of(await heldRow(id));
      server.calendar = 'read';
      final outcome = await writer.delete(target, EventScope.single);

      expect((outcome as NotDeleted).failure, WriteFailure.readOnly);
      expect(rightsRead, 1);
      expect(await held(), hasLength(1));
    });
  });

  group('Erinnerungen am Termin', () {
    late int id;

    setUp(() async {
      // Nine in the morning in Berlin on 3 December is eight in UTC.
      id = server.addEvent(
        'Zahnarzt',
        '2026-12-03T09:00',
        end: '2026-12-03T10:00',
      );
      await engine.run();
    });

    test('a new appointment with a reminder: both are with the server and '
        'the device plans it at once', () async {
      final editor = editorOf(day: '2026-12-04');
      await editor.open();
      expect(editor.remindersEditable, isTrue);
      expect(editor.reminders, isEmpty);

      editor.draft = editor.draft.copyWith(title: 'Friseur');
      editor.setReminders(const [min15]);
      final outcome = await editor.save(confirm: yes);

      final created = (outcome as EventSaved).target!.eventId;
      expect(server.remindersOfEvent(created), [at(2026, 12, 4, 7, 45)]);
      expect(notifier.planned.values.single.at, at(2026, 12, 4, 7, 45));
    });

    test('a new appointment starts with the own defaults and keeps them '
        'when saved', () async {
      final editor = editorOf(
        day: '2026-12-04',
        defaults: const EventDefaults(
          leads: [Duration(minutes: 15), Duration(days: 1)],
          assignMe: true,
          length: Duration(minutes: 30),
        ),
        me: server.userId,
      );
      await editor.open();

      expect(editor.draft.start, at(2026, 12, 4, 9));
      expect(editor.draft.end, at(2026, 12, 4, 9, 30));
      expect(editor.draft.assignees, [server.userId]);
      expect(editor.reminders, const [min15, day1]);
      // Nothing entered yet: closing asks nothing.
      expect(editor.dirty, isFalse);

      editor.draft = editor.draft.copyWith(title: 'Friseur');
      final created =
          ((await editor.save(confirm: yes)) as EventSaved).target!.eventId;
      expect(server.remindersOfEvent(created), [
        at(2026, 12, 3, 8),
        at(2026, 12, 4, 7, 45),
      ]);
      final row = await heldRow(created);
      expect(row.endsAt, '2026-12-04T09:30');
      expect(assigneesOf(row).map((a) => a.id), [server.userId]);
    });

    test('an appointment that exists keeps what it has', () async {
      final editor = editorOf(
        held: await heldRow(id),
        defaults: const EventDefaults(
          leads: [Duration(minutes: 15)],
          assignMe: true,
        ),
        me: server.userId,
      );
      await editor.open();
      expect(editor.reminders, isEmpty);
      expect(editor.draft.assignees, isEmpty);
    });

    test('reminders set in the web app show with their lead times', () async {
      server.replaceReminders('event', id, [
        at(2026, 12, 2, 8),
        at(2026, 12, 3, 7, 45),
      ]);
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      expect(editor.reminders, const [day1, min15]);
      expect(editor.reminderAnchorNow, at(2026, 12, 3, 8));
    });

    test('two reminders are saved together, and only the reminders are '
        'sent', () async {
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      editor.setReminders(const [day1, hour1]);
      final mark = server.requests.length;
      await editor.save(confirm: yes);

      expect(server.remindersOfEvent(id), [
        at(2026, 12, 2, 8),
        at(2026, 12, 3, 7),
      ]);
      expect(sentAfter(mark), isNot(contains('PUT /calendar/$id')));
    });

    test('taking the only one away leaves none on the server', () async {
      server.replaceReminders('event', id, [at(2026, 12, 3, 7)]);
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      editor.setReminders(const []);
      await editor.save(confirm: yes);
      expect(server.remindersOfEvent(id), isEmpty);
    });

    test('with five there is no room for another', () async {
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      expect(editor.canAddReminder, isTrue);
      editor.setReminders([
        for (final lead in reminderLeads.take(5)) LeadReminder(lead),
      ]);
      expect(editor.canAddReminder, isFalse);
      expect(editor.reminderIssue, isNull);
    });

    test('only the place changed: nothing is asked about reminders, and '
        'what was planned stays planned', () async {
      server.addReminder('event', id, at(2026, 12, 3, 7), {
        'entity_title': 'Zahnarzt',
      });
      await reminders.refresh();
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      editor.draft = editor.draft.copyWith(location: 'Praxis');
      final mark = server.requests.length;
      await editor.save(confirm: yes);

      expect(sentAfter(mark), isNot(contains('PUT /reminders')));
      expect(notifier.planned.values.single.at, at(2026, 12, 3, 7));
      expect(notifier.calls.where((c) => c.startsWith('cancel')), isEmpty);
    });

    test('moved by a week, the reminders set in the web app move along, '
        'and the device reminds at the new time, not the old', () async {
      server.replaceReminders('event', id, [
        at(2026, 12, 2, 8),
        at(2026, 12, 3, 7, 45),
      ]);
      for (final r in server.reminders.values) {
        r['entity_title'] = 'Zahnarzt';
      }
      await reminders.refresh();
      expect(notifier.planned, hasLength(2));

      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      editor.draft = withStart(editor.draft, at(2026, 11, 28, 9));
      await editor.save(confirm: yes);

      expect(server.remindersOfEvent(id), [
        at(2026, 11, 27, 8),
        at(2026, 11, 28, 7, 45),
      ]);
      expect([for (final p in notifier.planned.values) p.at]..sort(), [
        at(2026, 11, 27, 8),
        at(2026, 11, 28, 7, 45),
      ]);
    });

    test('moved, and the plan cannot be brought in line: nothing reminds '
        'at the old time', () async {
      server.addReminder('event', id, at(2026, 12, 3, 7), {
        'entity_title': 'Zahnarzt',
      });
      await reminders.refresh();
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      editor.draft = withStart(editor.draft, at(2026, 12, 3, 15));
      server.failures.add((
        method: 'GET',
        path: '/reminders/upcoming',
        status: 500,
      ));
      await editor.save(confirm: yes);

      expect(notifier.planned, isEmpty);
      await reminders.refresh();
      expect(notifier.planned.values.single.at, at(2026, 12, 3, 13));
    });

    test('a moment of its own stays where it is', () async {
      final own = at(2026, 12, 3, 6, 30);
      server.replaceReminders('event', id, [own]);
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      expect(editor.reminders, [MomentReminder(own)]);

      editor.draft = withStart(editor.draft, at(2026, 12, 3, 15));
      final mark = server.requests.length;
      await editor.save(confirm: yes);

      expect(server.remindersOfEvent(id), [own]);
      expect(sentAfter(mark), isNot(contains('PUT /reminders')));
    });

    test('a reminder of somebody else is not shown and not touched', () async {
      server.addReminder('event', id, at(2026, 12, 3, 7), {'created_by': 2});
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      expect(editor.reminders, isEmpty);

      editor.setReminders(const [min15]);
      await editor.save(confirm: yes);
      expect(
        server.reminders.values.where((r) => r['created_by'] == 2),
        hasLength(1),
      );
    });
  });

  group('Erinnerungen eines Termins lesen', () {
    late int id;

    setUp(() async {
      id = server.addEvent(
        'Zahnarzt',
        '2026-12-03T09:00',
        end: '2026-12-03T10:00',
      );
      server.replaceReminders('event', id, [at(2026, 12, 3, 7)]);
      await engine.run();
    });

    test('opened without a connection they cannot be changed, the rest '
        'can', () async {
      server.offline = true;
      final editor = editorOf(held: await heldRow(id));
      await editor.open();

      expect(editor.data!.fresh, isFalse);
      expect(editor.remindersReadable, isFalse);
      expect(editor.remindersEditable, isFalse);
      expect(editor.canAddReminder, isFalse);
      expect(editor.reminders, isEmpty);
      expect(editor.draft.title, 'Zahnarzt');
    });

    test('opened without a connection, moved and saved with one: they are '
        'read then and move along', () async {
      server.offline = true;
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      editor.draft = withStart(editor.draft, at(2026, 12, 3, 14));

      server.offline = false;
      final outcome = await editor.save(confirm: yes);

      expect(outcome, isA<EventSaved>());
      expect(server.eventRow(id)!['start_datetime'], '2026-12-03T14:00');
      expect(server.remindersOfEvent(id), [at(2026, 12, 3, 12)]);
    });

    test('opened without a connection and only renamed: they are left '
        'alone', () async {
      server.offline = true;
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      editor.draft = editor.draft.copyWith(title: 'Zahnärztin');
      server.offline = false;
      final mark = server.requests.length;
      await editor.save(confirm: yes);

      expect(sentAfter(mark), [
        'PUT /calendar/$id',
        ...sentAfter(mark).skip(1),
      ]);
      expect(sentAfter(mark), isNot(contains('PUT /reminders')));
      expect(server.remindersOfEvent(id), [at(2026, 12, 3, 7)]);
    });
  });

  group('Erinnerungen an Serien', () {
    late int series;

    setUp(() async {
      series = await weekly();
      // A quarter of an hour before the first appointment: 16:45 in UTC.
      server.replaceReminders('event', series, [at(2026, 12, 7, 16, 45)]);
    });

    test('all appointments: the reminders are those of the series, '
        'counted from its first start', () async {
      final editor = editorOf(
        held: await heldRow(series, '2027-01-04T18:00:00'),
        scope: EventScope.all,
      );
      await editor.open();
      expect(editor.reminders, const [min15]);
      expect(editor.reminderAnchorNow, at(2026, 12, 7, 17));
      expect(editor.remindsBeforeFirstOnly, isTrue);

      editor.setReminders(const [hour1]);
      await editor.save(confirm: yes);
      expect(server.remindersOfEvent(series), [at(2026, 12, 7, 16)]);
    });

    test('all appointments at another time: the reminder of the series '
        'keeps its lead time', () async {
      final editor = editorOf(
        held: await heldRow(series, '2027-01-04T18:00:00'),
        scope: EventScope.all,
      );
      await editor.open();
      editor.draft = withStart(editor.draft, at(2027, 1, 4, 20));
      expect(editor.reminderAnchorNow, at(2026, 12, 7, 19));
      await editor.save(confirm: yes);

      expect(server.remindersOfEvent(series), [at(2026, 12, 7, 18, 45)]);
    });

    test('one occurrence without reminders of its own shows none and says '
        'where those of the series remind', () async {
      final editor = editorOf(
        held: await heldRow(series, '2026-12-14T18:00:00'),
        scope: EventScope.thisOnly,
      );
      await editor.open();
      expect(editor.reminders, isEmpty);
      expect(editor.seriesRemindersElsewhere, isTrue);
      expect(editor.remindersEditable, isTrue);
      expect(editor.latestReminder, at(2026, 12, 14, 17));
    });

    test(
      'one occurrence gets a reminder of its own; the others get none',
      () async {
        final editor = editorOf(
          held: await heldRow(series, '2026-12-14T18:00:00'),
          scope: EventScope.thisOnly,
        );
        await editor.open();
        editor.setReminders(const [hour1]);
        expect(editor.reminderIssue, isNull);
        final outcome = await editor.save(confirm: yes);

        final own = (outcome as EventSaved).target!.eventId;
        expect(own, isNot(series));
        expect(server.remindersOfEvent(own), [at(2026, 12, 14, 16)]);
        expect(server.remindersOfEvent(series), [at(2026, 12, 7, 16, 45)]);
        expect(server.requests, isNot(contains('PUT /reminders')));

        // Opened again, it shows its own.
        final again = editorOf(
          held: await heldRow(own, '2026-12-14T18:00:00'),
          scope: EventScope.thisOnly,
        );
        await again.open();
        expect(again.reminders, const [hour1]);
        expect(again.seriesRemindersElsewhere, isFalse);
      },
    );

    test('the same reminders as the series cannot be set at one '
        'occurrence, and nothing is sent', () async {
      final editor = editorOf(
        held: await heldRow(series, '2026-12-14T18:00:00'),
        scope: EventScope.thisOnly,
      );
      await editor.open();
      editor.setReminders(const [min15]);
      expect(editor.reminderIssue, ReminderProblem.sameAsSeries);
      final mark = server.requests.length;
      expect(() => editor.save(confirm: yes), throwsStateError);
      expect(sentAfter(mark), isEmpty);
    });

    test('a moment after the start cannot be set at one occurrence', () async {
      final editor = editorOf(
        held: await heldRow(series, '2026-12-14T18:00:00'),
        scope: EventScope.thisOnly,
      );
      await editor.open();
      expect(
        editor.reminderIssueOf([MomentReminder(at(2026, 12, 14, 18))]),
        ReminderProblem.afterStart,
      );
    });

    test('this and all following show the lead time of the series before '
        'this occurrence, and the new series reminds with it', () async {
      final editor = editorOf(
        held: await heldRow(series, '2027-01-04T18:00:00'),
        scope: EventScope.following,
      );
      await editor.open();
      expect(editor.reminders, const [min15]);
      expect(editor.reminderAnchorNow, at(2027, 1, 4, 17));
      expect(editor.remindsBeforeFirstOnly, isTrue);

      editor.draft = editor.draft.copyWith(title: 'Chor, neue Leitung');
      final outcome = await editor.save(confirm: yes);

      final successor = (outcome as EventSaved).target!.eventId;
      expect(successor, isNot(series));
      expect(server.remindersOfEvent(successor), [at(2027, 1, 4, 16, 45)]);
    });
  });

  group('Schreiben braucht Netz', () {
    test('without a connection the form keeps what was entered, nothing '
        'is noted on the device, and a second try sends the same', () async {
      await engine.run();
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      editor.draft = editor.draft.copyWith(
        title: 'Zahnarzt',
        location: 'Praxis',
      );

      server.offline = true;
      final first = await editor.save(confirm: yes);
      expect((first as NotSaved).failure, WriteFailure.offline);
      expect(await held(), isEmpty);
      expect(await db.select(db.outbox).get(), isEmpty);
      expect(editor.draft.location, 'Praxis');
      expect(editor.dirty, isTrue);

      server.offline = false;
      expect(await editor.save(confirm: yes), isA<EventSaved>());
      expect(server.events.single['location'], 'Praxis');
    });

    test(
      'a server that cannot right now, and one that has had enough',
      () async {
        final editor = editorOf(day: '2026-12-03');
        await editor.open();
        editor.draft = editor.draft.copyWith(title: 'Zahnarzt');

        server.failures.add((method: 'POST', path: '/calendar', status: 503));
        expect(
          ((await editor.save(confirm: yes)) as NotSaved).failure,
          WriteFailure.temporary,
        );
        server.failures.add((method: 'POST', path: '/calendar', status: 429));
        expect(
          ((await editor.save(confirm: yes)) as NotSaved).failure,
          WriteFailure.rateLimited,
        );
        expect(server.events, isEmpty);
        expect(await editor.save(confirm: yes), isA<EventSaved>());
      },
    );

    test('the answer stays out but the appointment was created: the app '
        'finds it and goes on with it, reminders and all', () async {
      await engine.run();
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      editor.draft = editor.draft.copyWith(title: 'Zahnarzt');
      editor.setReminders(const [hour1]);

      server.unanswered.add((method: 'POST', path: '/calendar'));
      final outcome = await editor.save(confirm: yes);

      expect(outcome, isA<EventSaved>());
      expect(server.events, hasLength(1));
      final id = server.events.single['id'] as int;
      expect((outcome as EventSaved).target!.eventId, id);
      expect(server.remindersOfEvent(id), [at(2026, 12, 3, 7)]);
    });

    test(
      'the answer stays out and nothing was created: the form says it '
      'is not known and stays open; trying again makes exactly one',
      () async {
        await engine.run();
        final editor = editorOf(day: '2026-12-03');
        await editor.open();
        editor.draft = editor.draft.copyWith(title: 'Zahnarzt');

        var broken = false;
        server.onRequest = (request) async {
          if (request == 'POST /calendar' && !broken) {
            broken = true;
            throw http.ClientException('Connection closed');
          }
        };
        final first = await editor.save(confirm: yes);
        expect((first as NotSaved).failure, WriteFailure.unanswered);
        // The appointments were read again to see whether it is there.
        expect(server.requests.last, isNot('POST /calendar'));
        expect(server.requests, contains('GET /calendar'));

        expect(await editor.save(confirm: yes), isA<EventSaved>());
        expect(server.events, hasLength(1));
      },
    );

    test('an appointment with the same title and start that was there '
        'before is not mistaken for the new one', () async {
      server.addEvent('Zahnarzt', '2026-12-03T09:00', end: '2026-12-03T10:00');
      await engine.run();
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      editor.draft = editor.draft.copyWith(title: 'Zahnarzt');

      server.onRequest = (request) async {
        if (request == 'POST /calendar') {
          server.onRequest = null;
          throw http.ClientException('Connection closed');
        }
      };
      final outcome = await editor.save(confirm: yes);
      expect((outcome as NotSaved).failure, WriteFailure.unanswered);
      expect(server.events, hasLength(1));
    });
  });

  group('Termin gespeichert, Erinnerungen nicht', () {
    test('the connection breaks in between: the appointment is in the '
        'calendar, and trying again sends only the reminders', () async {
      await engine.run();
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      editor.draft = editor.draft.copyWith(title: 'Zahnarzt');
      editor.setReminders(const [hour1]);

      server.onRequest = (request) async {
        if (request == 'PUT /reminders') throw const SocketException('gone');
      };
      final first = await editor.save(confirm: yes);

      expect((first as SavedWithoutReminders).failure, WriteFailure.offline);
      expect(editor.pending, isNotNull);
      expect(await shown('2026-12-03', '2026-12-03'), [
        '2026-12-03T09:00 Zahnarzt',
      ]);
      expect(server.remindersOfEvent(first.owner), isEmpty);

      server.onRequest = null;
      final mark = server.requests.length;
      final second = await editor.save(confirm: yes);

      expect(second, isA<EventSaved>());
      expect(editor.pending, isNull);
      expect(sentAfter(mark).first, 'PUT /reminders');
      expect(sentAfter(mark), isNot(contains('POST /calendar')));
      expect(server.events, hasLength(1));
      expect(server.remindersOfEvent(first.owner), [at(2026, 12, 3, 7)]);
      expect(notifier.planned.values.single.at, at(2026, 12, 3, 7));
    });

    test('the server refuses the reminders: the appointment is saved, the '
        'app says so, and the rights are read again', () async {
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      editor.draft = editor.draft.copyWith(title: 'Zahnarzt');
      editor.setReminders(const [hour1]);

      server.failures.add((method: 'PUT', path: '/reminders', status: 403));
      final outcome = await editor.save(confirm: yes);

      expect(
        (outcome as SavedWithoutReminders).failure,
        WriteFailure.forbidden,
      );
      expect(server.events, hasLength(1));
      expect(rightsRead, 1);
    });
  });

  group('Server verweigert das Recht', () {
    late int id;
    late EventEditor editor;

    setUp(() async {
      id = server.addEvent('Zahnarzt', '2026-12-03T09:00');
      await engine.run();
      editor = editorOf(held: await heldRow(id));
      await editor.open();
      editor.draft = editor.draft.copyWith(title: 'Zahnärztin');
    });

    test('write access was taken away', () async {
      server.calendar = 'read';
      final outcome = await editor.save(confirm: yes);
      expect((outcome as NotSaved).failure, WriteFailure.readOnly);
      expect(rightsRead, 1);
      expect(server.eventRow(id)!['title'], 'Zahnarzt');
      expect((await heldRow(id)).title, 'Zahnarzt');
    });

    test('the appointment is somebody else\'s', () async {
      server
        ..userId = 2
        ..editOthers = false;
      final outcome = await editor.save(confirm: yes);
      expect((outcome as NotSaved).failure, WriteFailure.notOwner);
      expect(rightsRead, 1);
      expect(server.eventRow(id)!['title'], 'Zahnarzt');
    });

    test('the calendar is no longer the account\'s to read', () async {
      server.calendar = 'none';
      final outcome = await editor.save(confirm: yes);
      expect((outcome as NotSaved).failure, WriteFailure.noAccess);
      expect(rightsRead, 1);
    });

    test('the sign-in is no longer accepted', () async {
      server.credential = 'another';
      final outcome = await editor.save(confirm: yes);
      expect((outcome as NotSaved).failure, WriteFailure.signedOut);
      expect(sessionsEnded, 1);
    });
  });

  group('Stand auf dem Server hat sich geändert', () {
    test('deleted elsewhere while it was edited: the app says so and the '
        'calendar no longer shows it', () async {
      final id = server.addEvent('Zahnarzt', '2026-12-03T09:00');
      await engine.run();
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      editor.draft = editor.draft.copyWith(title: 'Zahnärztin');

      server.removeEvent(id);
      final outcome = await editor.save(confirm: yes);

      expect((outcome as NotSaved).failure, WriteFailure.gone);
      expect(stateIsStale(outcome.failure), isTrue);
      expect(await held(), isEmpty);
    });

    test('the series got another time while one of its occurrences was '
        'edited: the app says so and shows the new state', () async {
      final series = await weekly();
      final editor = editorOf(
        held: await heldRow(series, '2026-12-14T18:00:00'),
        scope: EventScope.thisOnly,
      );
      await editor.open();
      editor.draft = editor.draft.copyWith(title: 'Chor im Dom');

      await api.put(
        '/calendar/$series',
        body: {
          'start_datetime': '2026-12-07T17:00',
          'end_datetime': '2026-12-07T18:00',
        },
      );
      final outcome = await editor.save(confirm: yes);

      expect((outcome as NotSaved).failure, WriteFailure.stale);
      expect(await shown('2026-12-14', '2026-12-14'), [
        '2026-12-14T17:00 Chor',
      ]);
    });

    test('already gone when the form opens', () async {
      final id = server.addEvent('Zahnarzt', '2026-12-03T09:00');
      await engine.run();
      final row = await heldRow(id);
      server.removeEvent(id);

      final editor = editorOf(held: row);
      await editor.open();

      expect(editor.gone, isTrue);
      expect(await held(), isEmpty);
    });

    test(
      'an occurrence the series no longer has when the form opens',
      () async {
        final series = await weekly();
        final row = await heldRow(series, '2026-12-14T18:00:00');
        await api.put(
          '/calendar/$series',
          body: {
            'start_datetime': '2026-12-07T17:00',
            'end_datetime': '2026-12-07T18:00',
          },
        );

        final editor = editorOf(held: row, scope: EventScope.thisOnly);
        await editor.open();

        expect(editor.gone, isTrue);
        expect(await shown('2026-12-14', '2026-12-14'), [
          '2026-12-14T17:00 Chor',
        ]);
      },
    );
  });

  group('Server lehnt die Eingaben ab', () {
    late EventEditor editor;

    setUp(() async {
      editor = editorOf(day: '2026-12-03');
      await editor.open();
      editor.draft = editor.draft.copyWith(title: 'Zahnarzt');
    });

    test('a person who is no longer in the household', () async {
      editor.draft = editor.draft.copyWith(assignees: [2]);
      server.members.removeWhere((m) => m['id'] == 2);
      final outcome = await editor.save(confirm: yes);

      expect((outcome as NotSaved).failure, WriteFailure.refused);
      expect(outcome.error!.reason, isNull);
      expect(server.events, isEmpty);
      // Read again, the household no longer offers that person.
      final again = await EventFormLoader(
        api: api,
        db: db,
      ).load(scope: EventScope.single);
      expect([for (final m in again.members) m.id], [1]);
    });

    test('a calendar that is gone', () async {
      editor.draft = editor.draft.withCalendar(7);
      final outcome = await editor.save(confirm: yes);
      expect((outcome as NotSaved).failure, WriteFailure.calendarGone);
    });

    test('a repetition that comes to no appointment', () async {
      final series = await weekly();
      final following = editorOf(
        held: await heldRow(series, '2026-12-14T18:00:00'),
        scope: EventScope.following,
      );
      await following.open();
      // The server is the second barrier; this is what it would say.
      server.failures.add((method: 'PUT', path: '/calendar', status: 400));
      following.draft = following.draft.copyWith(title: 'x');
      final outcome = await following.save(confirm: yes);
      expect((outcome as NotSaved).failure, WriteFailure.refused);

      final direct = await writer.save(
        EventSave(
          target: EventTarget.of(await heldRow(series, '2026-12-14T18:00:00')),
          scope: EventScope.following,
          body: const {'recurrence_rule': 'FREQ=DAILY;UNTIL=20261201'},
        ),
        confirm: yes,
      );
      expect((direct as NotSaved).failure, WriteFailure.repeatEmpty);
    });
  });

  group('what the form reads when it opens', () {
    test('with a connection the appointment, the household and its '
        'calendars come from the server', () async {
      final id = server.addEvent(
        'Zahnarzt',
        '2026-12-03T09:00',
        fields: {
          'assigned_to': 2,
          'assigned_users': [
            {'id': 1, 'display_name': 'Ada', 'color': '#FF2D55'},
            {'id': 2, 'display_name': 'Ben', 'color': '#0A84FF'},
          ],
        },
      );
      await engine.run();
      final row = await heldRow(id);
      // Changed in the web app since the device last read.
      server.eventRow(id)!['title'] = 'Zahnärztin';

      final editor = editorOf(held: row);
      await editor.open();

      expect(editor.data!.fresh, isTrue);
      expect(editor.draft.title, 'Zahnärztin');
      expect(editor.draft.assignees, [2, 1]);
      expect(
        [for (final m in editor.data!.members) m.displayName],
        ['Ada', 'Ben'],
      );
      expect(editor.data!.calendars.single.name, 'Yuvomi');
      expect(editor.data!.calendarId, 1);
      expect(editor.remindersReadable, isTrue);
    });

    test('without a connection it fills from the device: the people it '
        'knows, no calendar, no reminders', () async {
      final id = server.addEvent(
        'Zahnarzt',
        '2026-12-03T09:00',
        fields: {
          'assigned_users': [
            {'id': 5, 'display_name': 'Oma', 'color': '#34C759'},
          ],
        },
      );
      // The household as the device knows it comes with the tasks.
      await engine.run();
      final row = await heldRow(id);

      server.offline = true;
      final editor = editorOf(held: row);
      await editor.open();

      expect(editor.data!.fresh, isFalse);
      expect(editor.gone, isFalse);
      expect(editor.draft.title, 'Zahnarzt');
      expect(
        [for (final m in editor.data!.members) m.displayName],
        ['Ada', 'Ben', 'Oma'],
      );
      expect(editor.data!.calendars, isEmpty);
      expect(editor.showsCalendar, isFalse);
      expect(editor.remindersReadable, isFalse);
    });

    test(
      'a refusal makes the app read again what the account may do',
      () async {
        final id = server.addEvent('Zahnarzt', '2026-12-03T09:00');
        await engine.run();
        final row = await heldRow(id);
        server.calendar = 'none';

        final editor = editorOf(held: row);
        await editor.open();

        expect(rightsRead, 1);
        expect(editor.data!.fresh, isFalse);
        expect(editor.remindersReadable, isFalse);
        // The household is every account's to read.
        expect(editor.data!.members, hasLength(2));
      },
    );

    test('a sign-in the server no longer accepts ends the session', () async {
      final id = server.addEvent('Zahnarzt', '2026-12-03T09:00');
      await engine.run();
      final row = await heldRow(id);
      server.credential = 'another';

      final editor = editorOf(held: row);
      await editor.open();
      expect(sessionsEnded, 1);
    });

    test(
      'for all appointments it reads the start of the series itself',
      () async {
        final series = await weekly();
        final editor = editorOf(
          held: await heldRow(series, '2027-01-04T18:00:00'),
          scope: EventScope.all,
        );
        await editor.open();
        expect(editor.data!.seriesStart, '2026-12-07T18:00');
        expect(editor.draft.start, at(2027, 1, 4, 18));
      },
    );
  });

  group('Farbe, Symbol und Countdown', () {
    test('a new appointment goes with its icon, colour and countdown, and '
        'the device holds them', () async {
      await engine.run();
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      expect(editor.draft.icon, 'calendar');
      expect(editor.draft.color, isNull);
      expect(editor.draft.countdown, isFalse);

      editor.draft = editor.draft
          .copyWith(title: 'Zahnarzt', icon: 'tooth', countdown: true)
          .withColor('#CE5053');
      expect(await editor.save(confirm: yes), isA<EventSaved>());

      final body = server.bodies['POST /calendar'] as Map<String, dynamic>;
      expect(body['icon'], 'tooth');
      expect(body['color'], '#CE5053');
      expect(body['countdown'], isTrue);
      final event = server.events.single;
      expect(event['icon'], 'tooth');
      expect(event['countdown'], 1);
      final kept = (await held()).single;
      expect(kept.icon, 'tooth');
      expect(kept.color, '#CE5053');
      expect(kept.countdown, isTrue);
    });

    test('a new appointment without them sends none of the three', () async {
      await engine.run();
      final editor = editorOf(day: '2026-12-03');
      await editor.open();
      editor.draft = editor.draft.copyWith(title: 'Zahnarzt');
      await editor.save(confirm: yes);

      final body = server.bodies['POST /calendar'] as Map<String, dynamic>;
      expect(body.keys, isNot(contains('icon')));
      expect(body.keys, isNot(contains('color')));
      expect(body.keys, isNot(contains('countdown')));
      expect(server.events.single['icon'], 'calendar');
    });

    test('the form reads them from the appointment', () async {
      final id = server.addEvent(
        'Zahnarzt',
        '2026-12-03T09:00',
        fields: {'icon': 'tooth', 'color': '#3CA368', 'countdown': 1},
      );
      await engine.run();
      final editor = editorOf(held: await heldRow(id));
      await editor.open();

      expect(editor.draft.icon, 'tooth');
      expect(editor.draft.color, '#3CA368');
      expect(editor.draft.countdown, isTrue);
      expect(editor.dirty, isFalse);
    });

    test(
      'no colour of its own sends null, and only what changed goes',
      () async {
        final id = server.addEvent(
          'Zahnarzt',
          '2026-12-03T09:00',
          fields: {'icon': 'tooth', 'color': '#3CA368', 'countdown': 1},
        );
        await engine.run();
        final editor = editorOf(held: await heldRow(id));
        await editor.open();

        editor.draft = editor.draft.withColor(null).copyWith(countdown: false);
        await editor.save(confirm: yes);

        expect(server.bodies['PUT /calendar/$id'], {
          'color': null,
          'countdown': false,
        });
        final event = server.eventRow(id)!;
        expect(event['color'], isNull);
        expect(event['countdown'], 0);
        expect(event['icon'], 'tooth');
        expect((await heldRow(id)).countdown, isFalse);
      },
    );

    test(
      'an icon the app does not offer stays when only the title changes',
      () async {
        final id = server.addEvent(
          'Notfall',
          '2026-12-03T09:00',
          fields: {'icon': 'ambulance', 'color': '#CE5053', 'countdown': 1},
        );
        await engine.run();
        final editor = editorOf(held: await heldRow(id));
        await editor.open();
        expect(editor.draft.icon, 'ambulance');

        editor.draft = editor.draft.copyWith(title: 'Notfallübung');
        await editor.save(confirm: yes);

        expect(server.bodies['PUT /calendar/$id'], {'title': 'Notfallübung'});
        expect(server.eventRow(id)!['icon'], 'ambulance');
      },
    );

    test(
      'back to the calendar icon sends it, which is none of its own',
      () async {
        final id = server.addEvent(
          'Zahnarzt',
          '2026-12-03T09:00',
          fields: {'icon': 'tooth'},
        );
        await engine.run();
        final editor = editorOf(held: await heldRow(id));
        await editor.open();

        editor.draft = editor.draft.copyWith(icon: 'calendar');
        await editor.save(confirm: yes);

        expect(server.bodies['PUT /calendar/$id'], {'icon': 'calendar'});
        expect(server.eventRow(id)!['icon'], 'calendar');
      },
    );

    test('one occurrence of a series takes an icon of its own', () async {
      final series = await weekly();
      final editor = editorOf(
        held: await heldRow(series, '2026-12-14T18:00:00'),
        scope: EventScope.thisOnly,
      );
      await editor.open();

      editor.draft = editor.draft.copyWith(icon: 'music');
      await editor.save(confirm: yes);

      expect(
        server
            .bodies['PUT /calendar/$series/occurrences/2026-12-14T18%3A00%3A00'],
        {'icon': 'music'},
      );
      final kept = [
        for (final e in await held())
          if (e.seriesId == series) (e.startsAt, e.icon),
      ];
      expect(kept, contains(('2026-12-14T18:00', 'music')));
      expect(kept, contains(('2026-12-07T18:00', 'calendar')));
    });
  });

  group('Anhang', () {
    late Directory dir;
    late SharedFile pdf;
    final words = (
      folder: 'Kalendereinträge',
      name: (String title, String file) => '$title - $file',
      description: (String title) =>
          'Anhang für Kalendereintrag "$title" hochgeladen.',
    );

    setUp(() {
      dir = Directory.systemTemp.createTempSync('anhang');
      final file = File('${dir.path}/brief.pdf')
        ..writeAsBytesSync('%PDF-1.4 Brief'.codeUnits);
      pdf = SharedFile(path: file.path, name: 'brief.pdf', size: 14);
    });

    tearDown(() => dir.deleteSync(recursive: true));

    Future<CalendarEventRow> zahnarzt() async {
      final answer = await api.post(
        '/calendar',
        body: {
          'title': 'Zahnarzt',
          'start_datetime': '2026-12-03T09:00',
          'end_datetime': '2026-12-03T10:00',
        },
      );
      final id = (answer as Map<String, dynamic>)['data']['id'] as int;
      await engine.run(fresh: true);
      return heldRow(id);
    }

    test('a file is checked for its type and, where known, its size', () {
      expect(attachmentFault(pdf), isNull);
      expect(attachmentFault(pdf, maxSize: 13), AttachmentFault.size);
      expect(
        attachmentFault(
          const SharedFile(path: '/x/liste.csv', name: 'liste.csv', size: 3),
        ),
        AttachmentFault.type,
      );
      expect(
        attachmentFault(
          const SharedFile(
            path: '/x/bild.gif',
            name: 'bild.gif',
            size: 3,
            mime: 'image/gif',
          ),
        ),
        isNull,
      );
      // OpenDocument only where the server takes it.
      const odt = SharedFile(path: '/x/plan.odt', name: 'plan.odt', size: 3);
      expect(
        attachmentFault(odt, types: attachmentTypes(openDocument: false)),
        AttachmentFault.type,
      );
      expect(
        attachmentFault(odt, types: attachmentTypes(openDocument: true)),
        isNull,
      );
      // A photo without a name of its own is called after its path.
      expect(
        const NewAttachment(
          SharedFile(path: '/cache/IMG_1.jpg', name: '', size: 3),
        ).name,
        'IMG_1.jpg',
      );
    });

    test('a new appointment files its attachment as the web app does, and '
        'the device knows its document', () async {
      await engine.run();
      final editor = editorOf(day: '2026-12-03')..attachmentWords = words;
      await editor.open();
      editor
        ..draft = editor.draft.copyWith(title: 'Zahnarzt')
        ..attachment = NewAttachment(pdf);
      expect(editor.dirty, isTrue);

      final outcome = await editor.save(confirm: yes);

      expect(outcome, isA<EventSaved>());
      final body = server.bodies['POST /calendar'] as Map;
      expect(body['attachment_name'], 'brief.pdf');
      expect(
        body['attachment_data'],
        'data:application/pdf;base64,JVBERi0xLjQgQnJpZWY=',
      );
      expect(body['document_folder_name'], 'Kalendereinträge');
      expect(body['document_name'], 'Zahnarzt - brief.pdf');
      expect(
        body['document_description'],
        'Anhang für Kalendereintrag "Zahnarzt" hochgeladen.',
      );
      final document = server.documents.single;
      expect(document['name'], 'Zahnarzt - brief.pdf');
      final row = (await held()).single;
      expect(row.attachmentName, 'brief.pdf');
      expect(row.attachmentDocumentId, document['id']);
    });

    test('taking it off sends only that, and the document stays', () async {
      final before = await zahnarzt();
      final filed = editorOf(held: before)..attachmentWords = words;
      await filed.open();
      filed.attachment = NewAttachment(pdf);
      await filed.save(confirm: yes);

      final row = await heldRow(before.eventId);
      final editor = editorOf(held: row)..attachmentWords = words;
      await editor.open();
      editor.attachment = const RemoveAttachment();
      expect(editor.dirty, isTrue);
      final outcome = await editor.save(confirm: yes);

      expect(outcome, isA<EventSaved>());
      expect(server.bodies['PUT /calendar/${row.eventId}'], {
        'remove_attachment': true,
      });
      final after = await heldRow(row.eventId);
      expect(after.attachmentName, isNull);
      expect(after.attachmentDocumentId, isNull);
      expect(server.documents, hasLength(1));
    });

    test('a save that leaves it alone sends nothing about it', () async {
      final row = await zahnarzt();
      final editor = editorOf(held: row)..attachmentWords = words;
      await editor.open();
      expect(editor.dirty, isFalse);
      editor.draft = editor.draft.copyWith(title: 'Zahnärztin');
      await editor.save(confirm: yes);

      expect(server.bodies['PUT /calendar/${row.eventId}'], {
        'title': 'Zahnärztin',
      });
    });

    test('without the right to write documents the server says no, the '
        'rights are read again and the file stays chosen', () async {
      final row = await zahnarzt();
      server.areaAccess['documents'] = 'read';
      final editor = editorOf(held: row)..attachmentWords = words;
      await editor.open();
      editor.attachment = NewAttachment(pdf);

      final outcome = await editor.save(confirm: yes);

      expect(outcome, isA<NotSaved>());
      expect(
        (outcome as NotSaved).failure,
        WriteFailure.attachmentUploadRefused,
      );
      expect(rightsRead, 1);
      expect(editor.attachment, isA<NewAttachment>());
      expect(server.documents, isEmpty);
    });

    test('without sight of documents taking it off is refused', () async {
      final row = await zahnarzt();
      server.areaAccess['documents'] = 'none';
      final editor = editorOf(held: row)..attachmentWords = words;
      await editor.open();
      editor.attachment = const RemoveAttachment();

      final outcome = await editor.save(confirm: yes);

      expect(
        (outcome as NotSaved).failure,
        WriteFailure.attachmentChangeRefused,
      );
      expect(rightsRead, 0);
    });

    test('a file that cannot be read sends nothing; without network the '
        'choice waits', () async {
      final row = await zahnarzt();
      final editor = editorOf(held: row)..attachmentWords = words;
      await editor.open();
      final mark = server.requests.length;
      editor.attachment = const NewAttachment(
        SharedFile(path: '/nicht/da.pdf', name: 'da.pdf', size: 3),
      );
      final unread = await editor.save(confirm: yes);
      expect((unread as NotSaved).failure, WriteFailure.attachmentUnreadable);
      expect(sentAfter(mark), isEmpty);

      editor.attachment = NewAttachment(pdf);
      server.offline = true;
      final offline = await editor.save(confirm: yes);
      expect((offline as NotSaved).failure, WriteFailure.offline);
      expect(editor.attachment, isA<NewAttachment>());
    });

    test('a file larger than the server takes is refused as too large', () {
      expect(
        writeFailureOf(
          const ApiException(
            ApiErrorKind.rejected,
            statusCode: 413,
            message: 'Request body too large (max. 5 MB per file).',
          ),
        ),
        WriteFailure.attachmentTooLarge,
      );
    });
  });

  group('Wiederholungen wie in der Web-App', () {
    test('a new series every two weeks on two days, six times, is with the '
        'server as the web app writes it', () async {
      await engine.run();
      // 17.12.2026 is a Thursday.
      final editor = editorOf(day: '2026-12-17');
      await editor.open();
      editor.draft = editor.draft.copyWith(
        title: 'Lauftreff',
        repeat: const RuleRepeat(
          RepeatFreq.weekly,
          interval: 2,
          days: ['MO', 'TH'],
          count: 6,
        ),
      );
      final outcome = await editor.save(confirm: yes);

      expect(outcome, isA<EventSaved>());
      expect(
        server.bodies['POST /calendar']!['recurrence_rule'],
        'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH;COUNT=6',
      );
      expect(
        [
          for (final line in await shown('2026-12-14', '2027-02-28'))
            if (line.endsWith('Lauftreff')) line.substring(0, 10),
        ],
        [
          '2026-12-17',
          '2026-12-28',
          '2026-12-31',
          '2027-01-11',
          '2027-01-14',
          '2027-01-25',
        ],
      );
    });

    test('a rule of the web app opens as one of the form, goes unsent while '
        'it stays, and is sent when it changes', () async {
      final answer = await api.post(
        '/calendar',
        body: {
          'title': 'Miete',
          'start_datetime': '2026-12-31T08:00',
          'end_datetime': '2026-12-31T08:30',
          'recurrence_rule': 'FREQ=MONTHLY;BYMONTHDAY=-1;UNTIL=20270630',
        },
      );
      final rent = (answer as Map<String, dynamic>)['data']['id'] as int;
      await engine.run(fresh: true);
      var editor = editorOf(
        held: await heldRow(rent, '2027-01-31T08:00:00'),
        scope: EventScope.all,
      );
      await editor.open();
      expect(editor.foreignRepeat, isFalse);
      expect(editor.dayFixed, isFalse);
      expect(
        editor.draft.repeat,
        const RuleRepeat(
          RepeatFreq.monthly,
          lastDay: true,
          until: '2027-06-30',
        ),
      );

      editor.draft = editor.draft.copyWith(location: 'Bank');
      await editor.save(confirm: yes);
      expect(server.bodies['PUT /calendar/$rent'], {'location': 'Bank'});

      await engine.run(fresh: true);
      editor = editorOf(
        held: await heldRow(rent, '2027-01-31T08:00:00'),
        scope: EventScope.all,
      );
      await editor.open();
      final rule = editor.draft.repeat as RuleRepeat;
      editor.draft = editor.draft.copyWith(
        repeat: rule.copyWith(until: () => null, count: () => 3),
      );
      await editor.save(confirm: yes);
      expect(server.bodies['PUT /calendar/$rent'], {
        'recurrence_rule': 'FREQ=MONTHLY;BYMONTHDAY=-1;COUNT=3',
      });
      expect(
        [
          for (final line in await shown('2026-12-01', '2027-06-30'))
            if (line.endsWith('Miete')) line.substring(0, 10),
        ],
        ['2026-12-31', '2027-01-31', '2027-02-28'],
      );
    });
  });

  group('Verbundene Kalender und Abos', () {
    test('an appointment of a connected calendar is changed without an own '
        'calendar; the server writes it back', () async {
      server.localCalendars.add({
        'id': 2,
        'name': 'Verein',
        'color': '#16A34A',
        'is_default': false,
        'sort_order': 1,
      });
      final id = server.addEvent(
        'Elterncafe',
        '2026-12-15T17:00:00Z',
        end: '2026-12-15T18:00:00Z',
        fields: {
          'external_source': 'caldav',
          'external_calendar_id': 'radi-ev-1@test',
          'local_calendar_id': null,
          'user_modified': 0,
          'created_by': 1,
        },
      );
      await engine.run(fresh: true);
      final row = await heldRow(id);
      expect(row.userModified, isFalse);

      final editor = editorOf(held: row);
      await editor.open();
      expect(editor.data!.calendars, hasLength(2));
      expect(editor.data!.ownCalendar, isFalse);
      expect(editor.showsCalendar, isFalse);

      editor.draft = editor.draft.copyWith(title: 'Elterncafe neu');
      await editor.save(confirm: yes);
      final body = server.bodies['PUT /calendar/$id'] as Map;
      expect(body, {'title': 'Elterncafe neu'});
      expect((await heldRow(id)).userModified, isTrue);
    });

    test('an own appointment still asks for its calendar', () async {
      server.localCalendars.add({
        'id': 2,
        'name': 'Verein',
        'color': '#16A34A',
        'is_default': false,
        'sort_order': 1,
      });
      final id = server.addEvent('Zahnarzt', '2026-12-17T08:00:00Z');
      await engine.run(fresh: true);
      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      expect(editor.data!.ownCalendar, isTrue);
      expect(editor.showsCalendar, isTrue);
    });

    test('an appointment of an own subscription that was changed here is set '
        'back to its feed', () async {
      const url = 'https://feeds.test/verein.ics';
      server.icsFeeds[url] = [
        {'title': 'Sommerfest', 'start': '2026-12-19T15:00:00Z'},
      ];
      await api.post(
        '/calendar/subscriptions',
        body: {'name': 'Verein', 'url': url, 'color': '#16A34A'},
      );
      await engine.run(fresh: true);
      final id = (await held())
          .singleWhere((e) => e.title == 'Sommerfest')
          .eventId;

      final editor = editorOf(held: await heldRow(id));
      await editor.open();
      editor.draft = editor.draft.copyWith(title: 'Sommerfest im Park');
      await editor.save(confirm: yes);
      final changed = await heldRow(id);
      expect(
        (changed.title, changed.userModified),
        ('Sommerfest im Park', true),
      );

      final outcome = await writer.reset(EventTarget.of(changed));
      expect(
        outcome,
        isA<EventReset>().having((r) => r.restored, 'restored', isTrue),
      );
      expect(server.requests, contains('POST /calendar/$id/reset'));
      final back = await heldRow(id);
      expect((back.title, back.userModified), ('Sommerfest', false));
    });

    test('the subscription of somebody else is not reset', () async {
      final id = server.addEvent(
        'Restmüll',
        '2026-12-18',
        allDay: true,
        fields: {'external_source': 'ics', 'user_modified': 1, 'created_by': 1},
      );
      server.userId = 2;
      await engine.run(fresh: true);
      final outcome = await writer.reset(EventTarget.of(await heldRow(id)));
      expect(outcome, isA<NotReset>());
      expect((outcome as NotReset).failure, WriteFailure.forbidden);

      server.events.firstWhere((e) => e['id'] == id)['external_source'] =
          'caldav';
      server.events.firstWhere((e) => e['id'] == id)['created_by'] = 2;
      final caldav = await writer.reset(EventTarget.of(await heldRow(id)));
      expect((caldav as NotReset).failure, WriteFailure.refused);
    });
  });

  group('Sync-Ziel beim Bearbeiten', () {
    const familie = 'http://dav.test/anna/familie/';
    const arbeit = 'http://dav.test/anna/arbeit/';

    void offer() => server.syncTargets = {
      'google': [
        {'id': 'ada@example.com', 'summary': 'Ada'},
      ],
      'caldav': [
        {
          'accountId': 4,
          'accountName': 'Radicale',
          'calendarUrl': familie,
          'calendarName': 'Familie',
        },
      ],
      'outlook': [
        {
          'accountId': 7,
          'accountName': 'Firma',
          'calendarId': 'AAMk',
          'calendarName': 'Kalender',
        },
      ],
    };

    test('a local appointment moves into a connected calendar and leaves '
        'its own calendar', () async {
      offer();
      final id = server.addEvent('Elternabend', '2026-12-16T18:30:00Z');
      await engine.run(fresh: true);
      final editor = editorOf(held: await heldRow(id));
      await editor.open();

      expect(editor.showsTarget, isTrue);
      expect(editor.offersLocal, isTrue);
      expect(editor.targetChoices, hasLength(3));
      expect(editor.draft.target, const LocalTarget());
      expect(editor.dirty, isFalse);

      editor.chooseTarget(const CaldavTarget(4, familie));
      await editor.save(confirm: yes);
      expect(server.bodies['PUT /calendar/$id'], {
        'target_google_calendar_id': null,
        'target_caldav_account_id': 4,
        'target_caldav_calendar_url': familie,
        'target_outlook_account_id': null,
        'target_outlook_calendar_id': null,
      });
      final row = server.events.firstWhere((e) => e['id'] == id);
      expect(row['local_calendar_id'], isNull);
      expect((await heldRow(id)).syncTarget, isTrue);
    });

    test('one in a CalDAV calendar keeps it, moves only between connected '
        'calendars, and keeps one no longer offered', () async {
      offer();
      final id = server.addEvent(
        'Teammeeting',
        '2026-12-16T09:00:00Z',
        fields: {
          'external_source': 'caldav',
          'local_calendar_id': null,
          'target_caldav_account_id': 4,
          'target_caldav_calendar_url': arbeit,
        },
      );
      await engine.run(fresh: true);
      var editor = editorOf(held: await heldRow(id));
      await editor.open();

      expect(editor.draft.target, const CaldavTarget(4, arbeit));
      expect(editor.offersLocal, isFalse);
      expect(
        [for (final c in editor.targetChoices) c.target.value],
        ['google:ada@example.com', 'caldav:4|$familie', 'caldav:4|$arbeit'],
      );
      editor.draft = editor.draft.copyWith(title: 'Teamrunde');
      await editor.save(confirm: yes);
      expect(server.bodies['PUT /calendar/$id'], {'title': 'Teamrunde'});

      editor = editorOf(held: await heldRow(id));
      await editor.open();
      editor.chooseTarget(const CaldavTarget(4, familie));
      await editor.save(confirm: yes);
      expect(
        server.bodies['PUT /calendar/$id']?['target_caldav_calendar_url'],
        familie,
      );
    });

    test('one mirrored from a connected calendar, an occurrence and an '
        'appointment opened without a connection are not asked', () async {
      offer();
      final mirrored = server.addEvent(
        'Elterncafe',
        '2026-12-15T17:00:00Z',
        fields: {'external_source': 'caldav', 'local_calendar_id': null},
      );
      final series = await weekly();
      await engine.run(fresh: true);

      var editor = editorOf(held: await heldRow(mirrored));
      await editor.open();
      expect(editor.data!.targets, isNotEmpty);
      expect(editor.showsTarget, isFalse);

      final slot = (await held())
          .firstWhere((e) => e.eventId == series)
          .occurrence;
      editor = editorOf(
        held: await heldRow(series, slot),
        scope: EventScope.thisOnly,
      );
      await editor.open();
      expect(editor.showsTarget, isFalse);

      server.offline = true;
      final local = server.addEvent('Zahnarzt', '2026-12-17T08:00:00Z');
      editor = editorOf(
        held: (await heldRow(mirrored)).copyWith(eventId: local),
      );
      await editor.open();
      expect(editor.showsTarget, isFalse);
    });
  });
}
