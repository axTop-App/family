import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../areas/area_store.dart';
import '../time/household_time.dart';
import 'housekeeper_draft.dart';

// The household help: who helps, when they came and went this month, and
// coming and going itself. The help has no account to sign in with; a
// member of the household notes the visits. What the server calls a work
// session is a visit.

const housekeepingArea = 'housekeeping';

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

num? _number(Object? value) => value is num ? value : null;

/// A day as the server writes it, `YYYY-MM-DD`.
DateTime? _day(Object? value) {
  if (value is! String || value.length < 10) return null;
  final parsed = DateTime.tryParse(value.substring(0, 10));
  return parsed == null
      ? null
      : DateTime(parsed.year, parsed.month, parsed.day);
}

DateTime? _instant(Object? value) {
  if (value is! String) return null;
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return null;
  // Older rows carry no zone; the server writes them in UTC.
  return parsed.isUtc
      ? parsed
      : DateTime.utc(
          parsed.year,
          parsed.month,
          parsed.day,
          parsed.hour,
          parsed.minute,
          parsed.second,
        );
}

/// One visit: from coming to going, with what it costs where the account
/// may see amounts (`null` where not, never 0).
class HousekeepingVisit {
  const HousekeepingVisit({
    required this.id,
    required this.workerId,
    required this.checkIn,
    this.checkOut,
    this.workerName,
    this.rateType = 'daily',
    this.dailyRate,
    this.hourlyRate,
    this.extras,
    this.total,
    this.minutesWorked,
    this.paidAt,
    this.canEdit = false,
    this.canDelete = false,
    this.canMarkPaid = false,
    this.canMarkUnpaid = false,
    this.paymentTaskId,
    this.receiptId,
    this.receiptName,
    this.hasReceipt = false,
  });

  final int id;
  final int workerId;
  final String? workerName;
  final DateTime checkIn;

  /// `null` while the help is still there.
  final DateTime? checkOut;
  final String rateType;
  final num? dailyRate;
  final num? hourlyRate;
  final num? extras;
  final num? total;

  /// Paid by the hour: the minutes the server counted at going.
  final int? minutesWorked;
  final DateTime? paidAt;
  final bool canEdit;
  final bool canDelete;
  final bool canMarkPaid;
  final bool canMarkUnpaid;

  /// The task that reminds to pay, where the household has them.
  final int? paymentTaskId;

  /// The receipt in the documents, and its name.
  final int? receiptId;
  final String? receiptName;

  /// A receipt hangs at the visit; where [receiptId] is `null` with it,
  /// it is a document the account may not see.
  final bool hasReceipt;

  bool get receiptHidden => hasReceipt && receiptId == null;

  bool get open => checkOut == null;

  /// Changed at the server: it sets going to the time of coming then, and
  /// the visit has no span any more.
  bool get corrected => checkOut != null && checkOut == checkIn;
  bool get hourly => rateType == 'hourly';

  static HousekeepingVisit? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final worker = row['worker_id'];
    final checkIn = _instant(row['check_in']);
    if (id is! int || worker is! int || checkIn == null) return null;
    final minutes = row['minutes_worked'];
    final task = row['payment_task_id'];
    final receipt = row['receipt_document_id'];
    return HousekeepingVisit(
      id: id,
      workerId: worker,
      workerName: _text(row['worker_name']),
      checkIn: checkIn,
      checkOut: _instant(row['check_out']),
      rateType: row['rate_type'] == 'hourly' ? 'hourly' : 'daily',
      dailyRate: _number(row['daily_rate']),
      hourlyRate: _number(row['hourly_rate']),
      extras: _number(row['extras']),
      total: _number(row['total_amount']),
      minutesWorked: minutes is int ? minutes : null,
      paidAt: _instant(row['paid_at']),
      canEdit: row['can_edit'] == true,
      canDelete: row['can_delete'] == true,
      canMarkPaid: row['can_mark_paid'] == true,
      canMarkUnpaid: row['can_mark_unpaid'] == true,
      paymentTaskId: task is int ? task : null,
      receiptId: receipt is int ? receipt : null,
      receiptName: _text(row['receipt_document_name']),
      hasReceipt: row['has_receipt'] == true || receipt is int,
    );
  }
}

/// A household help as the server describes them.
class Housekeeper {
  const Housekeeper({
    required this.id,
    required this.name,
    this.color,
    this.phone,
    this.email,
    this.notes,
    this.username,
    this.birthDate,
    this.birthYearUnknown = false,
    this.calendarColor,
    this.picture,
    this.rateType = 'daily',
    this.dailyRate,
    this.hourlyRate,
    this.paymentSchedule = 'monthly',
    this.current,
    this.today,
  });

  final int id;
  final String name;

  /// `#RRGGBB`.
  final String? color;
  final String? phone;
  final String? email;
  final String? notes;

  /// The name of the account the server keeps for the help; nobody signs
  /// in with it.
  final String? username;

  /// The birthday, a day without time; where the year is unknown, the
  /// server's placeholder year.
  final DateTime? birthDate;
  final bool birthYearUnknown;

  /// The colour of the visits in the calendar.
  final String? calendarColor;

  /// The picture as a data URL.
  final String? picture;
  final String rateType;
  final num? dailyRate;
  final num? hourlyRate;

  /// `daily`, `twice_monthly` or `monthly`.
  final String paymentSchedule;

  /// The visit that is still open: the help is here.
  final HousekeepingVisit? current;

  /// The last visit of the household's day, also one that is over.
  final HousekeepingVisit? today;

  bool get hourly => rateType == 'hourly';
  bool get present => current != null;

  static Housekeeper? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    if (id is! int) return null;
    final schedule = row['payment_schedule'];
    return Housekeeper(
      id: id,
      name: _text(row['display_name']) ?? _text(row['username']) ?? '',
      color: _text(row['avatar_color']),
      phone: _text(row['phone']),
      email: _text(row['email']),
      notes: _text(row['notes']),
      username: _text(row['username']),
      birthDate: _day(row['birth_date']),
      birthYearUnknown: row['birth_year_unknown'] == true,
      calendarColor: _text(row['calendar_color']),
      picture: _text(row['avatar_data']),
      rateType: row['rate_type'] == 'hourly' ? 'hourly' : 'daily',
      dailyRate: _number(row['daily_rate']),
      hourlyRate: _number(row['hourly_rate']),
      paymentSchedule: schedule == 'daily' || schedule == 'twice_monthly'
          ? schedule as String
          : 'monthly',
      current: HousekeepingVisit.of(row['current_session']),
      today: HousekeepingVisit.of(row['today_session']),
    );
  }
}

/// Whether a cleaning task is due, by the days of the household.
enum TaskDue { overdue, today, ok }

/// A cleaning task that comes again every [frequencyDays] days.
class HousekeepingTask {
  const HousekeepingTask({
    required this.id,
    required this.name,
    required this.area,
    required this.frequencyDays,
    this.lastCompleted,
  });

  final int id;
  final String name;

  /// Where in the house: free text.
  final String area;
  final int frequencyDays;

  /// When it was done last, as the server wrote it: an instant with a
  /// zone, or the wall clock of the household without one. `null`: never.
  /// Undoing a "done" writes it back as it was.
  final String? lastCompleted;

  static HousekeepingTask? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final days = row['frequency_days'];
    if (id is! int) return null;
    return HousekeepingTask(
      id: id,
      name: _text(row['name']) ?? '',
      area: _text(row['area']) ?? '',
      frequencyDays: days is num && days >= 1 ? days.round() : 1,
      lastCompleted: _text(row['last_completed']),
    );
  }

  /// The day and time of the household when it was done last.
  DateTime? doneAt(String? zone) {
    final raw = lastCompleted;
    final parsed = raw == null ? null : DateTime.tryParse(raw);
    if (parsed == null) return null;
    return parsed.isUtc
        ? wallClockAt(parsed, zone: zone)
        : DateTime.utc(
            parsed.year,
            parsed.month,
            parsed.day,
            parsed.hour,
            parsed.minute,
            parsed.second,
          );
  }

  /// As the server reckons it: due on the day it was done plus
  /// [frequencyDays], late after that; never done is late. The device
  /// reckons it itself, so that it is right on the next day offline too.
  TaskDue due(String? zone, [DateTime? now]) {
    final done = doneAt(zone);
    if (done == null) return TaskDue.overdue;
    final dueDay = DateTime.utc(
      done.year,
      done.month,
      done.day + frequencyDays,
    );
    final clock = householdToday(zone, now);
    final today = DateTime.utc(clock.year, clock.month, clock.day);
    if (today.isAfter(dueDay)) return TaskDue.overdue;
    return today == dueDay ? TaskDue.today : TaskDue.ok;
  }

  /// How much of the time between two cleanings has passed: above 1 it is
  /// late. Never done counts as the most.
  double share(String? zone, [DateTime? now]) {
    final done = doneAt(zone);
    if (done == null) return double.infinity;
    final minutes = householdToday(zone, now).difference(done).inMinutes;
    return math.max(0, minutes) / (24 * 60) / frequencyDays;
  }
}

/// The tasks as the web app lists them: late ones first, then those of
/// today, then the rest; the one waiting longest first in each.
List<HousekeepingTask> tasksByDue(
  Iterable<HousekeepingTask> tasks,
  String? zone, [
  DateTime? now,
]) => tasks.toList()
  ..sort((a, b) {
    final byDue = a.due(zone, now).index.compareTo(b.due(zone, now).index);
    if (byDue != 0) return byDue;
    final byShare = b.share(zone, now).compareTo(a.share(zone, now));
    if (byShare != 0) return byShare;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });

/// What the form of a task sends.
typedef TaskDraft = ({String name, String area, int frequencyDays});

/// A note in the maintenance log: something to repair, with a photo.
class MaintenanceEntry {
  const MaintenanceEntry({
    required this.id,
    required this.description,
    required this.createdAt,
    this.photo,
  });

  final int id;
  final String description;
  final DateTime createdAt;

  /// A data URL.
  final String? photo;

  static MaintenanceEntry? of(Object? row) {
    if (row is! Map) return null;
    final id = row['id'];
    final created = _instant(row['created_at']);
    if (id is! int || created == null) return null;
    return MaintenanceEntry(
      id: id,
      description: _text(row['description']) ?? '',
      createdAt: created,
      photo: _text(row['photo_url']),
    );
  }
}

/// What the device holds of the household help: the helps, the visits of
/// the running month and their sums.
class HousekeepingState {
  const HousekeepingState({
    this.workers = const [],
    this.visits = const [],
    this.month,
    this.totals,
    this.payments,
    this.canManage = false,
    this.tasks = const [],
    this.notes = const [],
  });

  final List<Housekeeper> workers;

  /// The visits of [month], the latest first.
  final List<HousekeepingVisit> visits;

  /// `YYYY-MM` of the household.
  final String? month;

  /// What the month costs, what is paid and what is open; `null` where
  /// the account may not see amounts.
  final ({num total, num paid, num pending})? totals;

  /// The months of the last six in which something was due, the latest
  /// first; `null` where the account may not see amounts.
  final List<MonthPayments>? payments;

  /// Whether the account may set up helps (in the web app).
  final bool canManage;

  /// The cleaning tasks, in no order: [tasksByDue] sorts them by the day.
  final List<HousekeepingTask> tasks;

  /// The maintenance log, the latest first.
  final List<MaintenanceEntry> notes;
}

/// What a month cost and how much of it is open; [month] is `YYYY-MM`.
typedef MonthPayments = ({String month, num total, num pending});

/// How the rows of the area are told apart.
String? housekeepingRowId(Map<String, dynamic> row) => switch (row['row']) {
  'worker' => 'worker:${row['id']}',
  'visit' => 'visit:${row['id']}',
  'task' => 'task:${row['id']}',
  'note' => 'note:${row['id']}',
  'month' => 'month',
  _ => null,
};

/// The rows the device keeps from the answers of `/housekeeping/workers`,
/// `/housekeeping/visits`, for the payments of the last months
/// `/housekeeping/dashboard`, and of `/housekeeping/decay-tasks` and
/// `/housekeeping/maintenance-log`.
List<Map<String, dynamic>> housekeepingRows(
  Object? workers,
  Object? visits, [
  Object? dashboard,
  Object? tasks,
  Object? log,
]) {
  final helpers = workers is Map ? workers['data'] : null;
  final month = visits is Map ? visits['data'] : null;
  final overview = dashboard is Map ? dashboard['data'] : null;
  final chores = tasks is Map ? tasks['data'] : null;
  final notes = log is Map ? log['data'] : null;
  return [
    if (chores is List)
      for (final row in chores)
        if (row is Map<String, dynamic>) {...row, 'row': 'task'},
    if (notes is List)
      for (final row in notes)
        if (row is Map<String, dynamic>) {...row, 'row': 'note'},
    if (helpers is List)
      for (final row in helpers)
        if (row is Map<String, dynamic>) {...row, 'row': 'worker'},
    if (month is Map)
      if (month['visits'] case final List list)
        for (final row in list)
          if (row is Map<String, dynamic>) {...row, 'row': 'visit'},
    {
      'row': 'month',
      'month': month is Map ? month['month'] : null,
      'totals': month is Map ? month['totals'] : null,
      'can_manage': workers is Map && workers['can_manage'] == true,
      'payments': overview is Map ? overview['monthly_payments'] : null,
    },
  ];
}

/// What the device holds, read back from its rows.
HousekeepingState housekeepingOf(List<Map<String, dynamic>> rows) {
  final workers = <Housekeeper>[];
  final visits = <HousekeepingVisit>[];
  final tasks = <HousekeepingTask>[];
  final notes = <MaintenanceEntry>[];
  Map<String, dynamic>? month;
  for (final row in rows) {
    switch (row['row']) {
      case 'task':
        if (HousekeepingTask.of(row) case final task?) tasks.add(task);
      case 'note':
        if (MaintenanceEntry.of(row) case final note?) notes.add(note);
      case 'worker':
        if (Housekeeper.of(row) case final worker?) workers.add(worker);
      case 'visit':
        if (HousekeepingVisit.of(row) case final visit?) visits.add(visit);
      case 'month':
        month = row;
    }
  }
  workers.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  visits.sort((a, b) {
    final byTime = b.checkIn.compareTo(a.checkIn);
    return byTime != 0 ? byTime : b.id.compareTo(a.id);
  });
  notes.sort((a, b) {
    final byTime = b.createdAt.compareTo(a.createdAt);
    return byTime != 0 ? byTime : b.id.compareTo(a.id);
  });
  final totals = month?['totals'];
  final payments = month?['payments'];
  return HousekeepingState(
    workers: workers,
    visits: visits,
    month: month?['month'] is String ? month!['month'] as String : null,
    totals: totals is Map
        ? (
            total: _number(totals['total']) ?? 0,
            paid: _number(totals['paid']) ?? 0,
            pending: _number(totals['pending']) ?? 0,
          )
        : null,
    payments: payments is List
        ? [
            for (final row in payments.reversed)
              if (row is Map &&
                  row['month'] is String &&
                  (_number(row['total']) ?? 0) > 0)
                (
                  month: row['month'] as String,
                  total: _number(row['total'])!,
                  pending: _number(row['pending']) ?? 0,
                ),
          ]
        : null,
    canManage: month?['can_manage'] == true,
    tasks: tasks,
    notes: notes,
  );
}

/// Reads the helps, the visits of the running month, the payments of the
/// last months, the cleaning tasks and the maintenance log.
Future<List<Map<String, dynamic>>> readHousekeepingRows(ApiClient api) async {
  final workers = await api.get('/housekeeping/workers');
  final visits = await api.get('/housekeeping/visits');
  final dashboard = await api.get('/housekeeping/dashboard');
  final tasks = await api.get('/housekeeping/decay-tasks');
  final log = await api.get('/housekeeping/maintenance-log');
  return housekeepingRows(workers, visits, dashboard, tasks, log);
}

/// A suggested task as the server offers it: [key] names it in the
/// language of the app, [name] and [area] are English.
typedef TaskTemplate = ({
  String? key,
  String name,
  String area,
  int frequencyDays,
});

/// Reads the suggestions for a new task, to show, not to keep.
Future<List<TaskTemplate>> readTaskTemplates(ApiClient api) async {
  final answer = await api.get('/housekeeping/task-templates');
  final rows = answer is Map ? answer['data'] : null;
  return [
    if (rows is List)
      for (final row in rows)
        if (row is Map && _text(row['name']) != null)
          (
            key: _text(row['key']),
            name: _text(row['name'])!,
            area: _text(row['area']) ?? '',
            frequencyDays: row['frequency_days'] is num
                ? math.max(1, (row['frequency_days'] as num).round())
                : 7,
          ),
  ];
}

/// Reads the visits of another [month] (`YYYY-MM`), to show, not to keep.
Future<HousekeepingState> readHousekeepingMonth(
  ApiClient api,
  String month,
) async => housekeepingOf(
  housekeepingRows(
    null,
    await api.get('/housekeeping/visits', query: {'month': month}),
  ),
);

/// Why coming or going did not go through.
enum HousekeepingFailure {
  /// No connection came about. Nothing was sent.
  offline,

  /// The request was sent and no answer came back.
  unanswered,

  /// The server cannot right now.
  temporary,

  /// The server no longer accepts the sign-in of the device.
  signedOut,

  /// The account may read the household help, not write it.
  readOnly,

  /// The account may not read it at all, or not any more.
  noAccess,

  /// Somebody noted the coming already.
  alreadyIn,

  /// Somebody noted the going already.
  notIn,

  /// Undoing the going is too late: ten minutes are over, or it is paid.
  tooLate,

  /// The help or the visit is gone.
  gone,

  /// Only an admin may: undo a payment, change or delete a paid visit.
  /// The device is never one.
  adminOnly,

  /// Paying needs the right to see the amounts.
  amountsHidden,

  /// The server does not take what was entered.
  invalid,

  /// Something for the shopping list, and the account may not write it.
  noShopping,

  /// Refused for a reason the app does not know.
  refused,
}

HousekeepingFailure housekeepingFailureOf(ApiException error) {
  switch (error.kind) {
    case ApiErrorKind.network:
      return error.maybeDelivered
          ? HousekeepingFailure.unanswered
          : HousekeepingFailure.offline;
    case ApiErrorKind.protocol:
      return HousekeepingFailure.unanswered;
    case ApiErrorKind.server || ApiErrorKind.rateLimited:
      return HousekeepingFailure.temporary;
    case ApiErrorKind.unauthorized:
      return HousekeepingFailure.signedOut;
    case ApiErrorKind.forbidden:
      return switch (error.reason) {
        'module_read_only' => HousekeepingFailure.readOnly,
        'module_access_denied' => HousekeepingFailure.noAccess,
        'device_credential' => HousekeepingFailure.adminOnly,
        'amounts_hidden' => HousekeepingFailure.amountsHidden,
        'cross_module_access' => HousekeepingFailure.noShopping,
        _ => HousekeepingFailure.refused,
      };
    case ApiErrorKind.notFound:
      return error.reason == 'housekeeping_open_session_not_found'
          ? HousekeepingFailure.notIn
          : HousekeepingFailure.gone;
    case ApiErrorKind.rejected:
      return switch (error.reason) {
        'housekeeping_already_checked_in' => HousekeepingFailure.alreadyIn,
        'housekeeping_reopen_expired' => HousekeepingFailure.tooLate,
        // Opened again meanwhile: what undoing wanted is so.
        'housekeeping_visit_open' => HousekeepingFailure.alreadyIn,
        _ =>
          error.statusCode == 400
              ? HousekeepingFailure.invalid
              : HousekeepingFailure.refused,
      };
  }
}

/// The texts the server writes into the appointment and the payment task
/// of a visit, in the language of the app, as the web app sends them.
typedef VisitTexts = ({String event, String payment, String description});

/// What the form for a visit changes: the day it shows and the day it
/// showed when it opened (`YYYY-MM-DD`), the rate by the day or the
/// minutes by the hour, and the extras. Amounts stay `null` where the
/// account may not see them. [receipt] is a document filed as the
/// receipt just now; `null` leaves the receipt as it is.
typedef VisitDraft = ({
  String date,
  String originalDate,
  num? dailyRate,
  int? minutes,
  num? extras,
  int? receipt,
});

/// Notes coming and going of a help, and takes a going back. Only with a
/// connection: the server takes the time of the request, a note made
/// offline would carry the wrong one.
class HousekeepingWriter {
  HousekeepingWriter({
    required this.api,
    required this.store,
    required this.sessionEnded,
    required this.refreshRights,
    this.administered,
  });

  final ApiClient api;
  final AreaStore store;
  final Future<void> Function() sessionEnded;
  final Future<void> Function() refreshRights;

  /// Runs a request with the sign-in of the administration, its refusals
  /// as `AccountException`: a paid visit is an admin's, and a device is
  /// never one.
  final Future<T> Function<T>(Future<T> Function(ApiClient api) action)?
  administered;

  /// Notes that [worker] came, now. Paid by the day, the help's own rate
  /// goes along; the server takes it from the profile where the account
  /// may not see amounts. One key for the try: sent again, it is noted
  /// once.
  Future<HousekeepingFailure?> checkIn(
    Housekeeper worker,
    VisitTexts texts, {
    String? zone,
  }) => _write(
    () => api.post(
      '/housekeeping/work-sessions/check-in',
      body: {
        'worker_id': worker.id,
        'daily_rate': worker.hourly ? 0 : (worker.dailyRate ?? 0),
        'extras': 0,
        'timezone': ?zone,
        'event_title': texts.event,
        'payment_title': texts.payment,
        'payment_description': texts.description,
      },
      idempotencyKey: const Uuid().v4(),
    ),
  );

  /// Notes that [worker] went, now.
  Future<HousekeepingFailure?> checkOut(Housekeeper worker) => _write(
    () => api.post(
      '/housekeeping/work-sessions/check-out',
      body: {'worker_id': worker.id},
    ),
  );

  /// Takes the going of [visit] back: the help is here again. The server
  /// allows it for ten minutes and only while it is not paid.
  Future<HousekeepingFailure?> reopen(int visit) => _write(
    () => api.post('/housekeeping/work-sessions/$visit/reopen', body: {}),
  );

  /// Marks [visit] as paid, and ticks its payment task off.
  Future<HousekeepingFailure?> pay(int visit) =>
      _write(() => api.post('/housekeeping/visits/$visit/pay', body: {}));

  /// Changes [visit]. The day the form showed goes along, so that a change
  /// of the amount alone leaves the time. The server ends an open visit
  /// on any change and sets going to the time of coming.
  Future<HousekeepingFailure?> update(
    HousekeepingVisit visit,
    VisitDraft draft,
    VisitTexts texts,
  ) => _write(
    () => api.put(
      '/housekeeping/visits/${visit.id}',
      body: _visitBody(visit, draft, texts),
    ),
  );

  Map<String, Object?> _visitBody(
    HousekeepingVisit visit,
    VisitDraft draft,
    VisitTexts texts,
  ) => {
    'date': draft.date,
    'original_date': draft.originalDate,
    if (visit.hourly)
      'minutes_worked': ?draft.minutes
    else
      'daily_rate': ?draft.dailyRate,
    'extras': ?draft.extras,
    // Left out, the receipt stays as it is.
    'receipt_document_id': ?draft.receipt,
    'event_title': texts.event,
    'payment_title': texts.payment,
    'payment_description': texts.description,
  };

  /// Takes the payment of a paid [visit] back; it is open again, and a
  /// payment task is opened again too. An admin's, with the administration.
  Future<HousekeepingFailure?> unpaySettled(int visit) => _settled(
    (api) => api.post('/housekeeping/visits/$visit/unpay', body: {}),
  );

  /// Changes a paid [visit]; it stays paid. With the administration.
  Future<HousekeepingFailure?> updateSettled(
    HousekeepingVisit visit,
    VisitDraft draft,
    VisitTexts texts,
  ) => _settled(
    (api) => api.put(
      '/housekeeping/visits/${visit.id}',
      body: _visitBody(visit, draft, texts),
    ),
  );

  /// Deletes a paid [visit]. With the administration.
  Future<HousekeepingFailure?> deleteSettled(int visit) =>
      _settled((api) => api.delete('/housekeeping/visits/$visit'));

  /// Sets up a help, or changes the help [id], with the administration.
  /// A refusal about the help comes back as a [WorkerProblem]; one of the
  /// administration as `AccountException`.
  Future<WorkerProblem?> saveWorker(HousekeeperDraft draft, {int? id}) async {
    final run = administered;
    if (run == null) return WorkerProblem.invalid;
    final problem = await run<WorkerProblem?>((admin) async {
      try {
        await admin.post('/housekeeping/worker', body: draft.body(id: id));
        return null;
      } on ApiException catch (error) {
        return workerProblemOf(error) ?? (throw error);
      }
    });
    await reread();
    return problem;
  }

  /// Sends [send] with the administration. A refusal about the visit
  /// itself comes back as a [HousekeepingFailure]; one of the
  /// administration (not signed in, no network) as `AccountException`.
  Future<HousekeepingFailure?> _settled(
    Future<Object?> Function(ApiClient api) send,
  ) async {
    final run = administered;
    if (run == null) return HousekeepingFailure.adminOnly;
    final failure = await run<HousekeepingFailure?>((admin) async {
      try {
        await send(admin);
        return null;
      } on ApiException catch (error) {
        if (error.kind == ApiErrorKind.network ||
            error.kind == ApiErrorKind.unauthorized ||
            error.kind == ApiErrorKind.protocol) {
          rethrow;
        }
        return housekeepingFailureOf(error);
      }
    });
    await reread();
    return failure;
  }

  /// Deletes [visit] with its appointment and payment task.
  Future<HousekeepingFailure?> delete(int visit) =>
      _write(() => api.delete('/housekeeping/visits/$visit'));

  /// Notes that [task] was done, now.
  Future<HousekeepingFailure?> completeTask(int task) => _write(
    () => api.post('/housekeeping/decay-tasks/$task/complete', body: {}),
  );

  /// Takes a "done" back: [lastCompleted] as it was before, also `null`.
  Future<HousekeepingFailure?> restoreTask(int task, String? lastCompleted) =>
      _write(
        () => api.patch(
          '/housekeeping/decay-tasks/$task',
          body: {'last_completed': lastCompleted},
        ),
      );

  /// Sets up a task, or changes [task].
  Future<HousekeepingFailure?> saveTask(TaskDraft draft, {int? task}) {
    final body = {
      'name': draft.name,
      'area': draft.area,
      'frequency_days': draft.frequencyDays,
    };
    return _write(
      () => task == null
          ? api.post(
              '/housekeeping/decay-tasks',
              body: body,
              idempotencyKey: const Uuid().v4(),
            )
          : api.patch('/housekeeping/decay-tasks/$task', body: body),
    );
  }

  /// Deletes [task].
  Future<HousekeepingFailure?> deleteTask(int task) =>
      _write(() => api.delete('/housekeeping/decay-tasks/$task'));

  /// Puts what is missing on the shopping list: the server takes its
  /// oldest list, or sets one up.
  Future<HousekeepingFailure?> requestSupply(String name, String? quantity) =>
      _write(
        () => api.post(
          '/housekeeping/supply-requests',
          body: {'name': name, 'quantity': ?quantity},
          idempotencyKey: const Uuid().v4(),
        ),
      );

  /// Notes something to repair, with a photo as a data URL.
  Future<HousekeepingFailure?> addMaintenance(
    String description,
    String? photo,
  ) => _write(
    () => api.post(
      '/housekeeping/maintenance-log',
      body: {'description': description, 'photo_url': ?photo},
      idempotencyKey: const Uuid().v4(),
    ),
  );

  /// Reads the area again, so that what was done shows at once. A read
  /// that fails leaves what the device held; the next sync tells.
  Future<void> reread() async {
    try {
      await store.replace(
        housekeepingArea,
        await readHousekeepingRows(api),
        idOf: housekeepingRowId,
      );
    } on ApiException {
      // Shown as it was until the next sync.
    }
  }

  Future<HousekeepingFailure?> _write(Future<Object?> Function() send) async {
    try {
      await send();
    } on ApiException catch (error) {
      final failure = housekeepingFailureOf(error);
      switch (failure) {
        case HousekeepingFailure.signedOut:
          await sessionEnded();
          return failure;
        case HousekeepingFailure.readOnly ||
            HousekeepingFailure.noAccess ||
            HousekeepingFailure.noShopping:
          await refreshRights();
          return failure;
        // Somebody else was quicker, or the help is gone: the device shows
        // how it stands now.
        case HousekeepingFailure.alreadyIn ||
            HousekeepingFailure.notIn ||
            HousekeepingFailure.gone:
          await reread();
          return failure;
        default:
          return failure;
      }
    }
    await reread();
    return null;
  }
}
