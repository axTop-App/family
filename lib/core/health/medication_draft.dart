// What the form of a medication holds, what the app checks before it sends
// it, and what the server gets: the whole of a new one, and of a changed
// one only what the person changed since the form opened.

import 'health.dart';

/// The limits of the server.
const medicationNameMax = 200;
const medicationDosageMax = 100;

/// What it comes as, and what its stock is counted in.
const medicationUnitMax = 30;
const medicationNoteMax = 5000;

/// The longest wait between two doses taken when needed: four weeks.
const medicationIntervalMaxHours = 672;
const medicationSchedulesMax = 48;

/// Every day of the week, Monday as bit 0.
const everyDay = 127;

/// A number as a person types it, with a comma or a point; `null` for what
/// is none.
num? parseAmount(String text) {
  final value = num.tryParse(text.trim().replaceAll(',', '.'));
  return value == null || value.isNaN || value.isInfinite ? null : value;
}

/// [value] as a form shows it: without digits it does not need.
String amountText(num? value) {
  if (value == null) return '';
  return value == value.roundToDouble()
      ? value.round().toString()
      : value.toString();
}

String? _orNull(String text) => text.trim().isEmpty ? null : text.trim();

/// The days a plan entry holds on as the app compares them: every day is
/// no choice of days.
int? _days(int? mask) =>
    mask == null || mask & everyDay == everyDay ? null : mask & everyDay;

/// Where in the form something is wrong.
enum MedicationField {
  name,
  dosage,
  form,
  interval,
  prnDose,
  stock,
  unit,
  threshold,
  note,
  schedules,
}

/// Why the app does not send a draft.
enum MedicationFault {
  missing,
  tooLong,
  notANumber,
  negative,

  /// The wait between two doses is not above nothing, or longer than the
  /// server takes.
  intervalRange,
  tooMany,
}

/// One time of the plan as the form holds it.
class ScheduleDraft {
  const ScheduleDraft({
    this.id,
    this.key,
    required this.hour,
    required this.minute,
    this.daysMask,
    this.doseQty = '',
    this.startDate,
    this.endDate,
    this.active = true,
  });

  factory ScheduleDraft.of(DoseSchedule schedule) => ScheduleDraft(
    id: schedule.id,
    hour: schedule.hour,
    minute: schedule.minute,
    daysMask: schedule.daysMask,
    doseQty: amountText(schedule.doseQty),
    startDate: schedule.startDate,
    endDate: schedule.endDate,
    active: schedule.active,
  );

  /// `null` for a time the server does not know yet.
  final int? id;

  /// Names the try to file this time, for as long as the form stands: sent
  /// again under the same key, the server files it once.
  final String? key;
  final int hour;
  final int minute;

  /// The days of the week, Monday as bit 0; `null` for every day.
  final int? daysMask;

  /// As typed; empty for no amount.
  final String doseQty;

  // What the form shows and never changes: the web app has no fields for
  // them either.
  final DateTime? startDate;
  final DateTime? endDate;
  final bool active;

  /// The time of day as the server takes it.
  String get time =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  num? get dose => doseQty.trim().isEmpty ? null : parseAmount(doseQty);

  MedicationFault? get fault {
    if (doseQty.trim().isEmpty) return null;
    final amount = parseAmount(doseQty);
    if (amount == null) return MedicationFault.notANumber;
    return amount < 0 ? MedicationFault.negative : null;
  }

  /// This time under [key].
  ScheduleDraft keyed(String key) => ScheduleDraft(
    id: id,
    key: key,
    hour: hour,
    minute: minute,
    daysMask: daysMask,
    doseQty: doseQty,
    startDate: startDate,
    endDate: endDate,
    active: active,
  );

  /// What files this time new.
  Map<String, dynamic> toBody() => {
    'time_of_day': time,
    'days_mask': ?_days(daysMask),
    'dose_qty': ?dose,
  };

  /// What writes this time over what it was [before]: only what differs.
  Map<String, dynamic> changesOver(ScheduleDraft before) => {
    if (hour != before.hour || minute != before.minute) 'time_of_day': time,
    if (_days(daysMask) != _days(before.daysMask)) 'days_mask': _days(daysMask),
    if (dose != before.dose) 'dose_qty': dose,
  };
}

class MedicationDraft {
  const MedicationDraft({
    this.name = '',
    this.dosageText = '',
    this.form = '',
    this.active = true,
    this.prn = false,
    this.minIntervalHours = '',
    this.prnDoseQty = '',
    this.visibility,
    this.stockQty = '',
    this.stockUnit = '',
    this.refillThreshold = '',
    this.note = '',
    this.schedules = const [],
    this.userId,
  });

  /// What the form shows of [medication].
  factory MedicationDraft.of(Medication medication) => MedicationDraft(
    name: medication.name,
    dosageText: medication.dosageText ?? '',
    form: medication.form ?? '',
    active: medication.active,
    prn: medication.prn,
    minIntervalHours: amountText(medication.minIntervalHours),
    prnDoseQty: amountText(medication.prnDoseQty),
    visibility: medication.visibility,
    stockQty: amountText(medication.stockQty),
    stockUnit: medication.stockUnit ?? '',
    refillThreshold: amountText(medication.refillThreshold),
    note: medication.note ?? '',
    schedules: [
      for (final schedule in medication.schedules) ScheduleDraft.of(schedule),
    ],
    userId: medication.userId,
  );

  final String name;

  /// How much one dose is, in words.
  final String dosageText;

  /// What it comes as.
  final String form;
  final bool active;

  /// Taken when needed.
  final bool prn;

  // The two that count for a medication taken when needed only. Numbers
  // stand as typed.
  final String minIntervalHours;
  final String prnDoseQty;

  /// `private` or `family`; `null` leaves it to the server.
  final String? visibility;
  final String stockQty;
  final String stockUnit;
  final String refillThreshold;
  final String note;
  final List<ScheduleDraft> schedules;

  /// Whose a new medication is; `null` for the person who is signed in.
  final int? userId;

  /// What the server would not take, or would take unchecked, by where it
  /// stands in the form.
  Map<MedicationField, MedicationFault> get faults {
    final found = <MedicationField, MedicationFault>{};
    void text(MedicationField field, String value, int max) {
      if (value.trim().length > max) found[field] = MedicationFault.tooLong;
    }

    // Empty is no number and that is fine; less than nothing is not.
    void amount(MedicationField field, String value) {
      if (value.trim().isEmpty) return;
      final number = parseAmount(value);
      if (number == null) {
        found[field] = MedicationFault.notANumber;
      } else if (number < 0) {
        found[field] = MedicationFault.negative;
      }
    }

    if (name.trim().isEmpty) {
      found[MedicationField.name] = MedicationFault.missing;
    }
    text(MedicationField.name, name, medicationNameMax);
    text(MedicationField.dosage, dosageText, medicationDosageMax);
    text(MedicationField.form, form, medicationUnitMax);
    text(MedicationField.unit, stockUnit, medicationUnitMax);
    text(MedicationField.note, note, medicationNoteMax);
    amount(MedicationField.stock, stockQty);
    amount(MedicationField.threshold, refillThreshold);
    if (prn) {
      amount(MedicationField.prnDose, prnDoseQty);
      if (minIntervalHours.trim().isNotEmpty) {
        final hours = parseAmount(minIntervalHours);
        if (hours == null) {
          found[MedicationField.interval] = MedicationFault.notANumber;
        } else if (hours <= 0 || hours > medicationIntervalMaxHours) {
          found[MedicationField.interval] = MedicationFault.intervalRange;
        }
      }
    }
    if (schedules.length > medicationSchedulesMax) {
      found[MedicationField.schedules] = MedicationFault.tooMany;
    } else {
      for (final schedule in schedules) {
        if (schedule.fault case final fault?) {
          found[MedicationField.schedules] = fault;
        }
      }
    }
    return found;
  }

  num? get _interval => prn ? _number(minIntervalHours) : null;
  num? get _prnDose => prn ? _number(prnDoseQty) : null;

  static num? _number(String text) =>
      text.trim().isEmpty ? null : parseAmount(text);

  /// Tells two drafts apart that would be sent differently.
  String get print => [
    name.trim(),
    dosageText.trim(),
    form.trim(),
    active,
    prn,
    _interval,
    _prnDose,
    visibility,
    _number(stockQty),
    stockUnit.trim(),
    _number(refillThreshold),
    note.trim(),
    userId,
    for (final schedule in schedules)
      '${schedule.id}/${schedule.time}/${_days(schedule.daysMask)}/'
          '${schedule.dose}',
  ].join('\u0000');
}

/// What the server gets to file [draft] with its plan, in one go. What is
/// empty does not go along.
Map<String, dynamic> medicationCreateBody(MedicationDraft draft) => {
  'name': draft.name.trim(),
  'dosage_text': ?_orNull(draft.dosageText),
  'form': ?_orNull(draft.form),
  'active': draft.active,
  'prn': draft.prn,
  'min_interval_hours': ?draft._interval,
  'prn_dose_qty': ?draft._prnDose,
  'visibility': ?draft.visibility,
  'stock_qty': ?MedicationDraft._number(draft.stockQty),
  'stock_unit': ?_orNull(draft.stockUnit),
  'refill_threshold': ?MedicationDraft._number(draft.refillThreshold),
  'note': ?_orNull(draft.note),
  'schedules': [for (final schedule in draft.schedules) schedule.toBody()],
  'user_id': ?draft.userId,
};

/// What the server gets for a medication the form showed as [before] and
/// now holds as [draft]: only what the person changed, so that nothing they
/// left alone is touched, whatever has become of it on the server
/// meanwhile. A text that was emptied goes as an empty one, a number as
/// `null`. A medication that is no longer taken when needed loses its wait
/// and its amount. The plan goes its own way ([scheduleChanges]).
Map<String, dynamic> medicationPatchBody(
  MedicationDraft draft,
  MedicationDraft before,
) {
  final body = <String, dynamic>{};
  void text(String key, String now, String was) {
    if (now.trim() != was.trim()) body[key] = now.trim();
  }

  void number(String key, num? now, num? was) {
    if (now != was) body[key] = now;
  }

  num? amount(String text) => MedicationDraft._number(text);

  text('name', draft.name, before.name);
  text('dosage_text', draft.dosageText, before.dosageText);
  text('form', draft.form, before.form);
  if (draft.active != before.active) body['active'] = draft.active;
  if (draft.prn != before.prn) body['prn'] = draft.prn;
  number('min_interval_hours', draft._interval, before._interval);
  number('prn_dose_qty', draft._prnDose, before._prnDose);
  if (draft.visibility != null && draft.visibility != before.visibility) {
    body['visibility'] = draft.visibility;
  }
  number('stock_qty', amount(draft.stockQty), amount(before.stockQty));
  text('stock_unit', draft.stockUnit, before.stockUnit);
  number(
    'refill_threshold',
    amount(draft.refillThreshold),
    amount(before.refillThreshold),
  );
  text('note', draft.note, before.note);
  return body;
}

/// A time of the plan that the server holds and the person changed:
/// [body] is what differs, [whole] the time as it is to be, should the
/// server no longer know it.
typedef ChangedSchedule = ({
  int id,
  String? key,
  Map<String, dynamic> body,
  Map<String, dynamic> whole,
});

/// A time of the plan the server does not know yet.
typedef AddedSchedule = ({String? key, Map<String, dynamic> body});

/// What turns the plan the form opened with into the one it holds now.
typedef ScheduleChanges = ({
  List<int> removed,
  List<ChangedSchedule> changed,
  List<AddedSchedule> added,
});

/// The steps from the plan the form showed as [before] to [wanted]: what
/// the person took away, changed and added. What they left alone is no
/// step, whatever has become of it on the server meanwhile.
ScheduleChanges scheduleChanges(
  List<ScheduleDraft> wanted,
  List<ScheduleDraft> before,
) {
  final byId = {for (final row in before) ?row.id: row};
  final kept = <int>{};
  final changed = <ChangedSchedule>[];
  final added = <AddedSchedule>[];
  for (final row in wanted) {
    final own = byId[row.id];
    final id = row.id;
    if (own == null || id == null || !kept.add(id)) {
      added.add((key: row.key, body: row.toBody()));
      continue;
    }
    final body = row.changesOver(own);
    if (body.isNotEmpty) {
      changed.add((id: id, key: row.key, body: body, whole: row.toBody()));
    }
  }
  return (
    removed: [
      for (final id in byId.keys)
        if (!kept.contains(id)) id,
    ],
    changed: changed,
    added: added,
  );
}
