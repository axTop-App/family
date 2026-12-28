part of 'sync_engine.dart';

/// Reading the appointments of the window around today, and who is
/// available.
extension SyncCalendar on SyncEngine {
  /// The days the device keeps appointments for right now.
  CalendarWindow get _window => calendarWindowAt(clock());

  Future<bool> _calendarDue(bool fresh) async {
    if (fresh) return true;
    // A new month moved the window on.
    if (await db.readMeta(calendarWindowKey) != '$_window') return true;
    return _isStale(calendarReadAtKey, _calendarMaxAge);
  }

  /// Reads the appointments of the window and brings the device in line:
  /// what is new comes in, what changed is replaced, what the server no
  /// longer lists goes. A row is only written when it differs, so a read
  /// that found nothing new leaves every screen alone.
  ///
  /// Nothing on the device changes appointments, so no waiting change has
  /// to be spared here.
  Future<void> pullCalendar() async {
    final window = _window;
    // One day more on both sides: a device in another time zone shows an
    // appointment near midnight on the neighbouring day, and the server
    // leaves out what ends before the first day it is asked for.
    final answer = await api.get(
      '/calendar',
      query: {'from': shiftDay(window.from, -1), 'to': shiftDay(window.to, 1)},
    );
    final listed = eventsOfAnswer(answer, window);
    // The holidays of the same days. Where they cannot be read, the ones
    // the device holds stay and the appointments count all the same.
    final holidays = await readHolidayRows(
      api,
      shiftDay(window.from, -1),
      shiftDay(window.to, 1),
    );

    await db.transaction(() async {
      final held = {
        for (final row in await db.select(db.calendarEvents).get())
          (row.eventId, row.occurrence): row,
      };
      for (final row in listed) {
        final before = held.remove((row.eventId, row.occurrence));
        if (before == null) {
          await db.into(db.calendarEvents).insert(row);
        } else if (before != row) {
          await db.update(db.calendarEvents).replace(row);
        }
      }
      for (final gone in held.values) {
        await (db.delete(db.calendarEvents)..where(
              (e) =>
                  e.eventId.equals(gone.eventId) &
                  e.occurrence.equals(gone.occurrence),
            ))
            .go();
      }
      if (holidays != null) {
        await db.writeMeta(calendarHolidaysKey, jsonEncode(holidays));
      }
      await db.writeMeta(calendarWindowKey, '$window');
      await _touch(calendarReadAtKey);
    });
  }

  /// Takes the appointments off the device: the account may not read the
  /// calendar, or not any more.
  Future<void> _forgetCalendar() {
    return db.transaction(() async {
      await db.delete(db.calendarEvents).go();
      await (db.delete(db.meta)..where(
            (m) => m.key.isIn(const [
              calendarWindowKey,
              calendarReadAtKey,
              calendarHolidaysKey,
            ]),
          ))
          .go();
    });
  }

  /// Reads collections and shifts from the overview of the server. Like the
  /// time zone, nothing else depends on this read: when it fails, the notes
  /// known so far go on applying and the run carries on.
  /// The statuses change with what the members do, so they are read as
  /// often as the calendar. A server that had no such route is asked again
  /// only when the reference data is due.
  Future<bool> _availabilityDue(bool fresh) async {
    if (fresh) return true;
    if (!await _isStale(availabilityMissingKey)) return false;
    return _isStale(AreaStore.readAtKey(availabilityArea), _calendarMaxAge);
  }

  /// The availability statuses of the household. A server before v2.98.0
  /// has no such route: then the device holds none and offers none. Any
  /// other failure keeps what the device holds and does not fail the run.
  Future<void> _readAvailability() async {
    try {
      await pullAvailability(api, db);
      await _touch(AreaStore.readAtKey(availabilityArea));
      await (db.delete(
        db.meta,
      )..where((m) => m.key.equals(availabilityMissingKey))).go();
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) rethrow;
      if (e.kind == ApiErrorKind.notFound || e.kind == ApiErrorKind.forbidden) {
        await AreaStore(db).forget(availabilityArea);
        await _touch(availabilityMissingKey);
      }
    }
  }
}
