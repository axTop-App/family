import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../providers.dart';
import 'caldav_accounts.dart';

/// The outside calendars whose sign-in the household has to renew.
enum CalendarProviderKind { google, outlook }

/// Which outside calendars no longer take the sign-in the server keeps, so
/// that nothing syncs until an admin connects them anew. Every account may
/// read it, but only an admin is asked for: nobody else can do anything
/// about it. Asked for each time the calendar opens; none where it could
/// not be read.
final calendarReauthProvider =
    FutureProvider.autoDispose<Set<CalendarProviderKind>>((ref) async {
      final asks = ref.watch(
        authProvider.select((auth) {
          final session = auth.value;
          return session != null &&
              !session.display &&
              session.account.user.isAdmin &&
              session.canRead('calendar');
        }),
      );
      final api = ref.watch(apiClientProvider);
      if (!asks || api == null) return const {};
      final (google, outlook) = await (
        _orNull(api.get('/calendar/google/status')),
        _orNull(api.get('/calendar/outlook/status')),
      ).wait;
      final status = GoogleStatus.of(google);
      return {
        if (status.reauth) CalendarProviderKind.google,
        if (OutlookStatus.of(outlook).accounts.any((a) => a.reauth))
          CalendarProviderKind.outlook,
      };
    }, retry: (_, _) => null);

Future<Object?> _orNull(Future<Object?> answer) async {
  try {
    return await answer;
  } on ApiException {
    return null;
  }
}
