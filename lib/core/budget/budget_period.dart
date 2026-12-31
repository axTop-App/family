// Which days a month of the budget covers. The household may let it start on
// another day than the first (`budget_month_start`, 1 to 28, from Yuvomi
// 2.102 on). A month is named as in the web app
// (`public/shared/budget-period.ts`): starting on day 1 to 15 it carries the
// calendar month it starts in, from 16 on the one it ends in.

/// The first day of the month where the household set none.
const budgetFirstDay = 1;

/// The first day and the last day, both included.
typedef BudgetDays = ({DateTime first, DateTime last});

/// The day the months start on, from the `period` an answer covers; the
/// first where a server before 2.102 names none.
int budgetStartDayOf(Object? period) {
  final from = period is Map ? DateTime.tryParse('${period['from']}') : null;
  final day = from?.day ?? budgetFirstDay;
  return day <= 28 ? day : budgetFirstDay;
}

String _name(int year, int month) {
  final first = DateTime(year, month);
  return '${first.year.toString().padLeft(4, '0')}-'
      '${first.month.toString().padLeft(2, '0')}';
}

/// The month (`2026-12`) the budget counts [day] to.
String budgetMonthOf(DateTime day, [int startDay = budgetFirstDay]) {
  final started = day.day >= startDay;
  if (startDay <= 15) {
    return _name(day.year, started ? day.month : day.month - 1);
  }
  return _name(day.year, started ? day.month + 1 : day.month);
}

/// The month [steps] months after [month] (`YYYY-MM`); before it where
/// negative.
String budgetMonthShift(String month, int steps) {
  final named = budgetMonthDate(month);
  return _name(named.year, named.month + steps);
}

/// The first of the calendar month [month] is named after, to write its
/// name; the days it covers are [budgetMonthDays].
DateTime budgetMonthDate(String month) =>
    DateTime(int.parse(month.substring(0, 4)), int.parse(month.substring(5)));

/// The days [month] covers.
BudgetDays budgetMonthDays(String month, [int startDay = budgetFirstDay]) {
  final named = budgetMonthDate(month);
  final start = startDay <= 15 ? named.month : named.month - 1;
  return (
    first: DateTime(named.year, start, startDay),
    last: DateTime(named.year, start + 1, startDay - 1),
  );
}
