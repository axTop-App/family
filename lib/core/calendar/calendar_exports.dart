// The export feeds of the household's own calendars: a link per calendar
// a calendar app subscribes to. Only an admin manages them, with the
// administration; the server names them to no device (measured on
// 19.12.2026).

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../account/own_account.dart';
import '../api/api_client.dart';
import '../api/api_exception.dart';
import 'own_calendars.dart';

/// One of the own calendars and where its export stands.
class CalendarExport {
  const CalendarExport(this.calendar, {this.url});

  final OwnCalendar calendar;

  /// The address of the export; `null` while it is off.
  final String? url;
  bool get on => url != null;
}

/// The calendar is gone; somebody deleted it meanwhile.
class CalendarExportGone implements Exception {
  const CalendarExportGone();
}

/// The administration is open, but the server does not let it act as an
/// admin.
class CalendarExportAdminOnly implements Exception {
  const CalendarExportAdminOnly();
}

/// Reads and changes the export feeds, all with the administration.
class CalendarExports {
  CalendarExports(this._ref);

  final Ref _ref;

  Future<T> _administered<T>(Future<T> Function(ApiClient api) action) =>
      _ref.read(ownAccountProvider).administered((api) async {
        try {
          return await action(api);
        } on ApiException catch (e) {
          switch (e.reason) {
            case 'calendar_calendar_not_found':
              throw const CalendarExportGone();
            case 'admin_required':
              throw const CalendarExportAdminOnly();
          }
          rethrow;
        }
      });

  Future<List<CalendarExport>> read() => _administered((api) async {
    final answer = await api.get('/calendar/calendars');
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    if (data is! List) throw const ApiException(ApiErrorKind.protocol);
    return [
      for (final row in data)
        if (OwnCalendar.of(row) case final calendar?)
          CalendarExport(calendar, url: _url(row)),
    ];
  });

  /// Switches the export of [calendar] on, or gives it a new link; the old
  /// one delivers nothing afterwards. Answers the new address.
  Future<String> renew(OwnCalendar calendar) => _administered((api) async {
    final answer = await api.post(
      '/calendar/calendars/${calendar.id}/feed/regenerate',
    );
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    final url = data is Map<String, dynamic> ? data['url'] : null;
    if (url is! String || url.isEmpty) {
      throw const ApiException(ApiErrorKind.protocol);
    }
    return url;
  });

  /// Switches the export of [calendar] off; its link delivers nothing.
  Future<void> disable(OwnCalendar calendar) => _administered(
    (api) => api.delete('/calendar/calendars/${calendar.id}/feed'),
  );

  static String? _url(Object? row) {
    if (row is! Map<String, dynamic>) return null;
    final url = row['feed_url'];
    return row['feed_token'] != null && url is String && url.isNotEmpty
        ? url
        : null;
  }
}

final calendarExportsProvider = Provider<CalendarExports>(CalendarExports.new);
