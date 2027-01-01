import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/api/api_exception.dart';
import 'package:yuvomi_mobile/core/calendar/write_failure.dart';
import 'package:yuvomi_mobile/l10n/app_localizations.dart';

void main() {
  WriteFailure of(
    ApiErrorKind kind, {
    int? status,
    String? reason,
    String? conflict,
    bool maybeDelivered = false,
  }) => writeFailureOf(
    ApiException(
      kind,
      statusCode: status,
      reason: reason,
      conflict: conflict,
      maybeDelivered: maybeDelivered,
    ),
  );

  test('no connection is "offline"; a connection that broke after the '
      'request was sent leaves it open whether it took effect', () {
    expect(of(ApiErrorKind.network), WriteFailure.offline);
    expect(
      of(ApiErrorKind.network, maybeDelivered: true),
      WriteFailure.unanswered,
    );
  });

  test('a server that cannot right now, and one that has had enough', () {
    expect(of(ApiErrorKind.server, status: 500), WriteFailure.temporary);
    expect(of(ApiErrorKind.server, status: 503), WriteFailure.temporary);
    expect(of(ApiErrorKind.protocol), WriteFailure.temporary);
    expect(of(ApiErrorKind.rateLimited, status: 429), WriteFailure.rateLimited);
  });

  test('a sign-in the server no longer accepts', () {
    expect(of(ApiErrorKind.unauthorized, status: 401), WriteFailure.signedOut);
  });

  test('a right the account does not have, by its reason', () {
    WriteFailure forbidden(String? reason) =>
        of(ApiErrorKind.forbidden, status: 403, reason: reason);
    expect(forbidden('module_read_only'), WriteFailure.readOnly);
    expect(forbidden('not_owner'), WriteFailure.notOwner);
    expect(forbidden('module_access_denied'), WriteFailure.noAccess);
    expect(forbidden('something_new'), WriteFailure.forbidden);
    expect(forbidden(null), WriteFailure.forbidden);
    for (final failure in [
      WriteFailure.readOnly,
      WriteFailure.notOwner,
      WriteFailure.noAccess,
      WriteFailure.forbidden,
    ]) {
      expect(rightsAreStale(failure), isTrue, reason: failure.name);
      expect(stateIsStale(failure), isFalse, reason: failure.name);
    }
  });

  test('an appointment or a series that is gone', () {
    for (final reason in [
      'calendar_event_not_found',
      'calendar_series_not_found',
      null,
    ]) {
      expect(
        of(ApiErrorKind.notFound, status: 404, reason: reason),
        WriteFailure.gone,
      );
    }
    expect(stateIsStale(WriteFailure.gone), isTrue);
    expect(rightsAreStale(WriteFailure.gone), isFalse);
  });

  test('an occurrence the series no longer has', () {
    expect(
      of(ApiErrorKind.rejected, status: 400, reason: 'invalid_recurrence_id'),
      WriteFailure.stale,
    );
    expect(
      of(
        ApiErrorKind.rejected,
        status: 400,
        reason: 'calendar_occurrence_route_required',
      ),
      WriteFailure.stale,
    );
    expect(
      of(ApiErrorKind.rejected, status: 409, reason: 'ambiguous_recurrence_id'),
      WriteFailure.stale,
    );
    expect(stateIsStale(WriteFailure.stale), isTrue);
  });

  test('a conflict saving again resolves: the series or the storage of the '
      'documents changed during the upload; the form stays', () {
    expect(
      of(ApiErrorKind.rejected, status: 409, reason: 'calendar_series_changed'),
      WriteFailure.seriesChanged,
    );
    expect(
      writeFailureOf(
        const ApiException(
          ApiErrorKind.rejected,
          statusCode: 409,
          message: 'The document storage settings changed during the upload.',
          storageCode: 'DOCUMENT_STORAGE_CONFIG_CHANGED',
        ),
      ),
      WriteFailure.storageChanged,
    );
    for (final failure in [
      WriteFailure.seriesChanged,
      WriteFailure.storageChanged,
    ]) {
      expect(stateIsStale(failure), isFalse);
      expect(rightsAreStale(failure), isFalse);
    }
    final l = lookupAppLocalizations(const Locale('de'));
    expect(
      l.eventWriteFailure(WriteFailure.seriesChanged.name),
      'Die Serie wurde gerade an anderer Stelle geändert. Bitte erneut '
      'speichern.',
    );
    expect(
      l.eventWriteFailure(WriteFailure.storageChanged.name),
      'Der Speicherort der Dokumente wurde gerade geändert. Bitte erneut '
      'speichern.',
    );
    expect(
      lookupAppLocalizations(const Locale('en'))
          .eventWriteFailure(WriteFailure.seriesChanged.name),
      'The series was just changed elsewhere. Please save again.',
    );
  });

  test('a change the server wants confirmed', () {
    expect(
      of(
        ApiErrorKind.rejected,
        status: 409,
        conflict: 'calendar_override_orphans',
      ),
      WriteFailure.needsConfirmation,
    );
  });

  test('an end before the start is named', () {
    final failure = of(
      ApiErrorKind.rejected,
      status: 400,
      reason: 'calendar_end_before_start',
    );
    expect(failure, WriteFailure.endBeforeStart);
    for (final locale in ['de', 'en']) {
      final l = lookupAppLocalizations(Locale(locale));
      expect(
        l.eventWriteFailure(failure.name),
        isNot(l.eventWriteFailure('refused')),
      );
    }
  });

  test('a repetition that comes to no appointment', () {
    for (final reason in [
      'calendar_series_ends_before_start',
      'calendar_series_no_occurrence',
      'empty_successor_series',
    ]) {
      expect(
        of(ApiErrorKind.rejected, status: 400, reason: reason),
        WriteFailure.repeatEmpty,
        reason: reason,
      );
    }
  });

  test('a calendar that is gone', () {
    expect(
      of(
        ApiErrorKind.rejected,
        status: 400,
        reason: 'calendar_selected_calendar_not_found',
      ),
      WriteFailure.calendarGone,
    );
  });

  test('anything else the server does not take, named or not', () {
    expect(
      of(ApiErrorKind.rejected, status: 400, reason: 'validation'),
      WriteFailure.refused,
    );
    // A person who is no longer in the household comes without a reason.
    expect(of(ApiErrorKind.rejected, status: 400), WriteFailure.refused);
    expect(of(ApiErrorKind.rejected, status: 409), WriteFailure.refused);
    expect(rightsAreStale(WriteFailure.refused), isFalse);
    expect(stateIsStale(WriteFailure.refused), isFalse);
  });
}
