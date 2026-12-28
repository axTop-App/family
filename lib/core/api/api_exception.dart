enum ApiErrorKind {
  /// No answer: no network, DNS failure, timeout, TLS problem.
  network,

  /// 401: the credential is not accepted (any more).
  unauthorized,

  /// 403.
  forbidden,

  /// 404.
  notFound,

  /// 400, 409, 422: the server understood the request and refused it.
  rejected,

  /// 429.
  rateLimited,

  /// 5xx.
  server,

  /// The answer is not what a Yuvomi server sends.
  protocol,
}

/// The case of the document storage ([ApiException.storageCode]) a server
/// names where its settings were changed during an upload (since v2.96.0):
/// a conflict, nothing is filed, and sending again helps.
const storageConfigChanged = 'DOCUMENT_STORAGE_CONFIG_CHANGED';

class ApiException implements Exception {
  const ApiException(
    this.kind, {
    this.statusCode,
    this.reason,
    this.message,
    this.detail,
    this.retryAfter,
    this.conflict,
    this.orphanedOverrides,
    this.count,
    this.limit,
    this.storageCode,
    this.errorCode,
    this.lastBooked,
    this.params,
    this.rowErrors,
    this.fieldPaths = const [],
    this.maybeDelivered = false,
  });

  final ApiErrorKind kind;
  final int? statusCode;

  /// Machine-readable case the server names next to `error`.
  final String? reason;

  /// The server's own wording, in English.
  final String? message;

  /// Where a foreign server refused or could not be reached: its class as
  /// the server names it (`HTTP 401`, `ECONNREFUSED`, `timeout`).
  final String? detail;
  final Duration? retryAfter;

  /// What a 409 says the request collides with, where the server names the
  /// case there and not in [reason]: `calendar_override_orphans` for a
  /// change to a series that asks to be confirmed.
  final String? conflict;

  /// With [conflict] `calendar_override_orphans`: how many changed
  /// occurrences the series would let go of. The request goes through when
  /// it is sent again with this number.
  final int? orphanedOverrides;

  /// How many things stand in the way, where a refusal counts them: the
  /// contacts of a category that is to be deleted.
  final int? count;

  /// The limit a refusal names (`max`): the most installments of a loan.
  final int? limit;

  /// Where the document storage refused: its own case
  /// (`DOCUMENT_STORAGE_CONFIG_PROTECTED` and kin), often without [reason].
  final String? storageCode;

  /// Where a router names its case as `errorCode` and not in [reason]:
  /// CardDAV (`account_duplicate`, `password_required` and kin).
  final String? errorCode;

  /// With [reason] `next_run_not_after_last_booking`: the last day a
  /// recurring shared expense booked (`YYYY-MM-DD`).
  final String? lastBooked;

  /// The numbers and names a refusal carries for its sentence (`params`):
  /// the status a feed answered with, the size it may have.
  final Map<String, Object?>? params;

  /// `errors` of a refused import: the server's own sentences, one per row.
  final List<String>? rowErrors;

  /// Where a request did not match the server's schema (`fields[].path`):
  /// `body/unit`, `query/from`. Empty where the refusal names none.
  final List<String> fieldPaths;

  /// For [ApiErrorKind.network]: whether the request may have reached the
  /// server although no answer came back. `false` when no connection came
  /// about, so that nothing was sent; `true` when it broke off afterwards or
  /// the answer did not come in time.
  final bool maybeDelivered;

  /// Whether sending the same request again later can succeed.
  bool get isTransient =>
      kind == ApiErrorKind.network ||
      kind == ApiErrorKind.rateLimited ||
      kind == ApiErrorKind.server;

  @override
  String toString() =>
      'ApiException(${kind.name}, $statusCode, $reason, $message)';
}
