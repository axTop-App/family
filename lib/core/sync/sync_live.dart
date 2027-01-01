part of 'sync_engine.dart';

/// What other devices changed: since v2.104 the server counts the changes of
/// tasks, calendar and rewards per account (`GET /dashboard/versions`). The
/// number says that an area changed, never what.
extension SyncLive on SyncEngine {
  /// Whether an area changed since the last run that got through. Cheap
  /// enough to ask every few seconds; `false` where the server does not
  /// count, or cannot be reached: the next run finds that out itself.
  Future<bool> changedElsewhere() async {
    if (_liveSeen == null) return false;
    try {
      return _movedSince(await _liveVersions()).isNotEmpty;
    } on ApiException {
      // The sign-in ended: a run says so.
      return true;
    }
  }

  Set<String> _movedSince(Map<String, int>? live) {
    final seen = _liveSeen;
    if (live == null || seen == null) return const {};
    return {
      for (final MapEntry(key: area, value: version) in live.entries)
        if (seen[area] != version) area,
    };
  }

  Future<Map<String, int>?> _liveVersions() async {
    final missing = _liveMissingAt;
    if (missing != null &&
        clock().difference(missing).abs() < _referenceDataMaxAge) {
      return null;
    }
    try {
      final answer = await api.get('/dashboard/versions');
      final rows = answer is Map<String, dynamic> ? answer['data'] : null;
      if (rows is! List) return null;
      return {
        for (final row in rows)
          if (row case {
            'area': final String area,
            'version': final int version,
          })
            area: version,
      };
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) rethrow;
      if (e.kind == ApiErrorKind.notFound || e.kind == ApiErrorKind.forbidden) {
        _liveMissingAt = clock();
      }
      return null;
    }
  }
}
