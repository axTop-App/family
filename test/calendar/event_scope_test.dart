import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_client.dart';
import 'package:yuvomi_mobile/core/calendar/event_scope.dart';

import '../support/events.dart';

void main() {
  const single = EventTarget(eventId: 17);
  const occurrence = EventTarget(
    eventId: 26,
    seriesId: 26,
    occurrence: '2026-12-14T18:00:00',
  );

  test('a new appointment is posted', () {
    for (final scope in EventScope.values) {
      expect(changeRoute(null, scope), (method: 'POST', path: '/calendar'));
    }
  });

  test('an appointment that does not repeat is reached by its id', () {
    expect(changeRoute(single, EventScope.single), (
      method: 'PUT',
      path: '/calendar/17',
    ));
    expect(deleteRoute(single, EventScope.single), (
      method: 'DELETE',
      path: '/calendar/17',
    ));
  });

  test('every reach of a series has its own route', () {
    const slot = '/calendar/26/occurrences/2026-12-14T18%3A00%3A00';
    expect(changeRoute(occurrence, EventScope.thisOnly), (
      method: 'PUT',
      path: slot,
    ));
    expect(deleteRoute(occurrence, EventScope.thisOnly), (
      method: 'DELETE',
      path: slot,
    ));
    expect(changeRoute(occurrence, EventScope.following), (
      method: 'PUT',
      path: '$slot/following',
    ));
    expect(deleteRoute(occurrence, EventScope.following), (
      method: 'DELETE',
      path: '$slot/following',
    ));
    expect(changeRoute(occurrence, EventScope.all), (
      method: 'PUT',
      path: '/calendar/26',
    ));
    expect(deleteRoute(occurrence, EventScope.all), (
      method: 'DELETE',
      path: '/calendar/26',
    ));
  });

  test('a changed occurrence is reached through its series, never through '
      'its own id', () {
    const moved = EventTarget(
      eventId: 36,
      seriesId: 26,
      occurrence: '2026-12-14T18:00:00',
    );
    for (final scope in [
      EventScope.thisOnly,
      EventScope.following,
      EventScope.all,
    ]) {
      final path = changeRoute(moved, scope).path;
      expect(path, startsWith('/calendar/26'), reason: scope.name);
      expect(path, isNot(contains('36')), reason: scope.name);
    }
  });

  test('the recurrence_id goes back as it came, in each of its three '
      'forms', () {
    String path(String id) => changeRoute(
      EventTarget(eventId: 5, seriesId: 5, occurrence: id),
      EventScope.thisOnly,
    ).path;

    expect(path('2026-12-16'), '/calendar/5/occurrences/2026-12-16');
    expect(
      path('2026-12-14T18:00:00'),
      '/calendar/5/occurrences/2026-12-14T18%3A00%3A00',
    );
    expect(
      path('2026-12-14T17:00:00Z'),
      '/calendar/5/occurrences/2026-12-14T17%3A00%3A00Z',
    );

    // The address the request is sent to names the same occurrence.
    final api = ApiClient(server: Uri.parse('https://yuvomi.test'));
    final sent = api.uri(path('2026-12-14T18:00:00'));
    expect(Uri.decodeComponent(sent.pathSegments.last), '2026-12-14T18:00:00');
    expect(sent.pathSegments, hasLength(6));
  });

  test('a reach of a series cannot be asked of a single appointment', () {
    expect(() => changeRoute(single, EventScope.thisOnly), throwsArgumentError);
    expect(() => deleteRoute(single, EventScope.all), throwsArgumentError);
  });

  test('a row says whether it is an occurrence of a series', () {
    expect(isOccurrence(event('Zahnarzt', '2026-11-25T11:00')), isFalse);
    final row = event(
      'Schwimmen',
      '2026-11-24T16:00',
      id: 5,
      seriesId: 5,
      occurrence: '2026-11-24T16:00:00',
      recurrenceRule: 'FREQ=WEEKLY',
    );
    expect(isOccurrence(row), isTrue);
    expect(
      EventTarget.of(row),
      const EventTarget(
        eventId: 5,
        seriesId: 5,
        occurrence: '2026-11-24T16:00:00',
      ),
    );
  });

  test('reminders of an appointment hang at its own id or at its series', () {
    expect(reminderOwners(single), {17});
    expect(
      reminderOwners(
        const EventTarget(eventId: 36, seriesId: 26, occurrence: 'x'),
      ),
      {36, 26},
    );
  });

  test('the form has an address for a new appointment and one for each '
      'reach of a change', () {
    expect(newEventRoute('2026-12-03'), '/calendar/new?day=2026-12-03');
    expect(
      editEventRoute(
        event('Zahnarzt', '2026-11-25T11:00', id: 17),
        EventScope.single,
      ),
      '/calendar/event/17/edit?scope=single',
    );
    final row = event(
      'Schwimmen',
      '2026-11-24T16:00',
      id: 5,
      seriesId: 5,
      occurrence: '2026-11-24T16:00:00',
    );
    final route = Uri.parse(editEventRoute(row, EventScope.following));
    expect(route.path, '/calendar/event/5/edit');
    expect(route.queryParameters, {
      'occ': '2026-11-24T16:00:00',
      'scope': 'following',
    });
  });
}
