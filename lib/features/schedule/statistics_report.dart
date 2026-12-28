/// What the evaluation of a range says, laid down once: the page shows it,
/// the text to share and the sheet to print repeat it.
library;

import 'dart:convert';

import 'package:intl/intl.dart';

import '../../core/schedule/schedule_statistics.dart';
import '../../l10n/app_localizations.dart';
import 'schedule_sheets.dart';
import '../../core/look/clock.dart' show numberLocale;

/// "7,5": hours with at most one digit after the decimal sign.
String hoursNumber(AppLocalizations l, int minutes) =>
    NumberFormat('#,##0.#', numberLocale(l.localeName)).format(minutes / 60);

/// One number of the evaluation with what it counts. [warning] marks the
/// one that says something is over.
typedef ReportMetric = ({
  String label,
  String value,
  String note,
  bool warning,
});

/// One kind of shift in a list: its name, what it adds up to, the same as
/// a number to compare by, and its colour as the server names it.
typedef ReportRow = ({String name, String value, int size, String? color});

/// A list of the evaluation under its heading. [empty] is what it says
/// where it has no rows; without it, it then says nothing.
typedef ReportSection = ({
  String title,
  String hint,
  String? empty,
  List<ReportRow> rows,
});

/// The evaluation of one range in words and numbers.
class StatisticsReport {
  const StatisticsReport({
    required this.period,
    required this.metrics,
    required this.sections,
  });

  factory StatisticsReport.of(
    AppLocalizations l,
    StatisticsSnapshot snapshot,
    OvertimeSetting setting,
  ) {
    final period = l.scheduleStatsPeriod(
      scheduleDayText(l, snapshot.from),
      scheduleDayText(l, snapshot.to),
    );
    final result = statisticsOf(snapshot.days);
    if (result.isEmpty) {
      return StatisticsReport(
        period: period,
        metrics: const [],
        sections: const [],
      );
    }
    // Off means off: nothing is worked out, nothing is said.
    final excess = setting.enabled
        ? overtimeMinutes(snapshot.days, setting.hours)
        : 0;
    String hours(int minutes) => l.scheduleStatsHours(hoursNumber(l, minutes));
    return StatisticsReport(
      period: period,
      metrics: [
        (
          label: l.scheduleStatsCount,
          value: '${result.totalCount}',
          note: result.freeDays > 0
              ? '${l.scheduleStatsShifts} · '
                    '${l.scheduleStatsFreeDays(result.freeDays)}'
              : l.scheduleStatsShifts,
          warning: false,
        ),
        (
          label: l.scheduleStatsTotalHours,
          value: hours(result.totalMinutes),
          note: l.scheduleStatsPlanned,
          warning: false,
        ),
        if (excess > 0)
          (
            label: l.scheduleStatsOvertime,
            value: l.scheduleStatsOver(hoursNumber(l, excess)),
            note: l.scheduleStatsOvertimeNote(setting.hours),
            warning: true,
          ),
      ],
      sections: [
        (
          title: l.scheduleStatsCount,
          hint: l.scheduleStatsCountHint,
          empty: null,
          rows: [
            for (final type in result.types)
              (
                name: type.name,
                value: '${type.count}',
                size: type.count,
                color: type.color,
              ),
          ],
        ),
        (
          title: l.scheduleStatsHoursTitle,
          hint: l.scheduleStatsHoursHint,
          empty: l.scheduleStatsNoHours,
          rows: [
            for (final type in result.timed)
              (
                name: type.name,
                value: hours(type.minutes),
                size: type.minutes,
                color: type.color,
              ),
          ],
        ),
      ],
    );
  }

  /// The first and the last day, as the page names them.
  final String period;

  /// The numbers; none for a range that holds nothing at all.
  final List<ReportMetric> metrics;
  final List<ReportSection> sections;

  /// Whether the range holds nothing at all.
  bool get isEmpty => metrics.isEmpty;
}

/// Whom and which days the evaluation is about: [name] before the range,
/// or the range alone.
String _who(StatisticsReport report, String name) =>
    name.trim().isEmpty ? report.period : '${name.trim()} · ${report.period}';

/// The lists that have something to say.
Iterable<ReportSection> _told(StatisticsReport report) => report.sections.where(
  (section) => section.rows.isNotEmpty || section.empty != null,
);

/// The evaluation as plain text for another app: the heading, [name] and
/// the range, each number with what it counts, and the lists.
String statisticsReportText(
  AppLocalizations l,
  StatisticsReport report, {
  String name = '',
}) => [
  l.scheduleStatsDocTitle,
  _who(report, name),
  '',
  for (final metric in report.metrics)
    '${metric.label}: ${metric.value} (${metric.note})',
  for (final section in _told(report)) ...[
    '',
    section.title,
    if (section.rows.isEmpty) section.empty!,
    for (final row in section.rows) l.scheduleStatsRow(row.name, row.value),
  ],
].join('\n');

/// The colour of a bar on the sheet: what the server names where that is
/// `#` and six hex digits, grey else. Nothing else gets into the style.
String sheetColor(String? color) =>
    color != null && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color)
    ? color
    : '#666666';

// A bar is a border: a border is always printed, a background need not be.
const _sheetStyle =
    '@page{margin:15mm}'
    'body{font-family:sans-serif;font-size:11pt;color:#000;margin:0}'
    'h1{font-size:17pt;margin:0 0 4pt}'
    '.who{font-size:12pt;font-weight:bold;margin:0 0 14pt}'
    '.metrics{display:flex;gap:10pt;margin:0 0 18pt}'
    '.metric{flex:1;border:1px solid #888;border-radius:6pt;padding:8pt 10pt}'
    '.label{font-weight:bold}'
    '.metric .value{font-size:19pt;margin:2pt 0}'
    '.note{font-size:9pt;color:#444;margin:0}'
    '.lists{display:flex;gap:24pt}'
    'section{flex:1;min-width:0}'
    'h2{font-size:12pt;margin:0 0 2pt}'
    '.row{margin-top:8pt;break-inside:avoid}'
    '.line{display:flex;justify-content:space-between;gap:12pt}'
    '.name{overflow-wrap:anywhere}'
    '.line .value{font-weight:bold;white-space:nowrap}'
    '.bar{border-top:5pt solid #666666;margin-top:3pt}';

/// The evaluation as a page to print: the same as the text, with the
/// numbers in boxes and a bar in its colour under each kind of shift. The
/// page runs no script and names no other source; every text in it is
/// escaped.
String statisticsReportHtml(
  AppLocalizations l,
  StatisticsReport report, {
  String name = '',
}) {
  const escape = HtmlEscape();
  final title = escape.convert(l.scheduleStatsDocTitle);
  final page = StringBuffer()
    ..write('<!DOCTYPE html>')
    ..write(
      '<html lang="${escape.convert(l.localeName.replaceAll('_', '-'))}">',
    )
    ..write('<head><meta charset="utf-8">')
    ..write('<title>$title</title><style>$_sheetStyle</style></head>')
    ..write('<body><h1>$title</h1>')
    ..write('<p class="who">${escape.convert(_who(report, name))}</p>')
    ..write('<div class="metrics">');
  for (final metric in report.metrics) {
    page
      ..write('<div class="metric">')
      ..write('<div class="label">${escape.convert(metric.label)}</div>')
      ..write('<div class="value">${escape.convert(metric.value)}</div>')
      ..write('<div class="note">${escape.convert(metric.note)}</div>')
      ..write('</div>');
  }
  page.write('</div><div class="lists">');
  for (final section in _told(report)) {
    page
      ..write('<section><h2>${escape.convert(section.title)}</h2>')
      ..write('<p class="note">${escape.convert(section.hint)}</p>');
    if (section.rows.isEmpty) {
      page.write('<p>${escape.convert(section.empty!)}</p>');
    }
    final largest = section.rows.fold(
      1,
      (max, row) => row.size > max ? row.size : max,
    );
    for (final row in section.rows) {
      // A floor keeps the smallest bar visible.
      final share = (row.size * 100 / largest).round().clamp(3, 100);
      page
        ..write('<div class="row"><div class="line">')
        ..write('<span class="name">${escape.convert(row.name)}</span>')
        ..write('<span class="value">${escape.convert(row.value)}</span>')
        ..write('</div><div class="bar" style="width:$share%;')
        ..write('border-color:${sheetColor(row.color)}"></div></div>');
    }
    page.write('</section>');
  }
  page.write('</div></body></html>');
  return page.toString();
}
