// Reading an ICS file or a shared feed once into an own calendar, as the
// web app does under "Kalender importieren".

import 'dart:async';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'calendar_subscriptions.dart';

/// The MIME types of a calendar file the device offers to choose.
const icsMimeTypes = ['text/calendar', 'application/ics', 'text/x-vcalendar'];

/// What an import brought: new events, events that were there already, and
/// of those the ones that got the people of the run.
class ImportCount {
  const ImportCount({
    this.imported = 0,
    this.skipped = 0,
    this.assigned = 0,
    this.total = 0,
  });

  final int imported;
  final int skipped;
  final int assigned;
  final int total;

  static ImportCount of(Object? answer) {
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    int number(String key) {
      final value = data is Map ? data[key] : null;
      return value is int ? value : 0;
    }

    return ImportCount(
      imported: number('imported'),
      skipped: number('skipped'),
      assigned: number('assigned'),
      total: number('total'),
    );
  }
}

/// What became of an import: the [count], or the [problem] why not.
typedef ImportOutcome = ({ImportCount? count, SubscriptionProblem? problem});

/// Reads calendars in, with a connection only.
class CalendarImporter {
  CalendarImporter({
    required this.api,
    required this.refresh,
    required this.refreshRights,
    required this.sessionEnded,
  });

  final ApiClient api;

  /// Reads the appointments again. Started after an import, not awaited.
  final Future<void> Function() refresh;

  /// Reads again what the account may do.
  final Future<void> Function() refreshRights;

  /// The server no longer accepts the sign-in.
  final Future<void> Function() sessionEnded;

  /// Reads [ics] (the text of a file) or else the feed at [url] into the
  /// calendar [calendarId], or into a new one named [newCalendar], which is
  /// filed first and deleted again when the import fails; without either
  /// into the default calendar. [color] is the colour of the events, and of
  /// a new calendar; [assignees] get the events of this run.
  Future<ImportOutcome> run({
    String? ics,
    String? url,
    required String color,
    int? calendarId,
    String? newCalendar,
    List<int> assignees = const [],
  }) async {
    int? created;
    try {
      var target = calendarId;
      if (newCalendar != null) {
        final answer = await api.post(
          '/calendar/calendars',
          body: {'name': newCalendar.trim(), 'color': color},
        );
        final data = answer is Map<String, dynamic> ? answer['data'] : null;
        final id = data is Map ? data['id'] : null;
        if (id is! int) throw const ApiException(ApiErrorKind.protocol);
        created = target = id;
      }
      final answer = await api.post(
        '/calendar/import',
        body: {
          if (ics != null) 'ics': ics else 'url': url?.trim(),
          'color': color,
          'local_calendar_id': ?target,
          if (assignees.isNotEmpty) 'assignee_user_ids': assignees,
        },
      );
      unawaited(refresh());
      return (count: ImportCount.of(answer), problem: null);
    } on ApiException catch (error) {
      if (created != null) {
        try {
          await api.delete('/calendar/calendars/$created');
        } on ApiException {
          // The calendar stays; the person sees it and can delete it.
        }
      }
      final problem = subscriptionProblemOf(error);
      if (error.kind == ApiErrorKind.unauthorized) await sessionEnded();
      if (problem.kind == SubscriptionFailure.notAllowed) await refreshRights();
      return (count: null, problem: problem);
    }
  }
}
