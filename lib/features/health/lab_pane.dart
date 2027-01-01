import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/areas/day_keys.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/health/health.dart';
import '../../core/health/health_failure.dart';
import '../../core/health/labs.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'health_person.dart';
import 'health_providers.dart';
import 'lab_trend_sheet.dart';

/// Reads and files lab reports; `null` while nobody is signed in.
final labClientProvider = Provider<LabClient?>((ref) {
  final api = ref.watch(apiClientProvider);
  if (api == null) return null;
  return LabClient(
    api: api,
    sessionEnded: () => ref.read(authProvider.notifier).sessionEnded(),
    refreshRights: () => ref.read(syncProvider.notifier).refreshAccount(),
  );
});

/// What the form for a report gets.
class LabFormArgs {
  const LabFormArgs({
    required this.today,
    this.forUser,
    this.report,
    this.onFiled,
  });

  /// A new report starts at this day.
  final DateTime today;

  /// The person a new report is for, where it is not the account.
  final int? forUser;

  /// The report to change; `null` for a new one.
  final LabReport? report;

  /// Called once part of a change is at the server, also where the rest
  /// then fails and the form is left.
  final void Function()? onFiled;
}

enum LabOutcome { saved, deleted, gone }

/// A day of a report, without the year in the current one.
String labDayText(String key, DateTime today) {
  final day = parseDayKey(key);
  if (day == null) return key;
  return day.year == today.year ? numericDayMonth(day) : numericDate(day);
}

/// The reference as the web app writes it: `lo – hi`, `≥ lo` or `≤ hi`;
/// `null` without one.
String? labReferenceText(AppLocalizations l, num? low, num? high) =>
    switch ((low, high)) {
      (final num lo, final num hi) =>
        '${healthNumber(l, lo)} – ${healthNumber(l, hi)}',
      (final num lo, null) => '≥ ${healthNumber(l, lo)}',
      (null, final num hi) => '≤ ${healthNumber(l, hi)}',
      _ => null,
    };

/// A value with its unit.
String labValueText(AppLocalizations l, num? value, String? unit) {
  if (value == null) return '–';
  final number = healthNumber(l, value);
  return unit == null ? number : '$number $unit';
}

String? labFlagText(AppLocalizations l, String? flag) => switch (flag) {
  'low' => l.healthLabFlagLow,
  'high' => l.healthLabFlagHigh,
  'normal' => l.healthLabFlagNormal,
  _ => null,
};

/// The colour of a flag: outside the reference stands out.
Color labFlagColor(ColorScheme scheme, String? flag) => switch (flag) {
  'low' || 'high' => scheme.tertiary,
  _ => scheme.onSurfaceVariant,
};

/// Arrow down, arrow up or a tick, with the word, as in the web app.
class LabFlag extends StatelessWidget {
  const LabFlag({super.key, required this.flag});

  final String? flag;

  @override
  Widget build(BuildContext context) {
    final text = labFlagText(context.l10n, flag);
    if (text == null) return const SizedBox.shrink();
    final color = labFlagColor(Theme.of(context).colorScheme, flag);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          switch (flag) {
            'low' => Icons.arrow_downward,
            'high' => Icons.arrow_upward,
            _ => Icons.check,
          },
          size: 16,
          color: color,
        ),
        const SizedBox(width: 2),
        Text(text, style: TextStyle(color: color)),
      ],
    );
  }
}

/// The part "Laborwerte" of the health page: the reports of a person with
/// their values, and the course of a value. Only with a connection.
class LabPane extends ConsumerStatefulWidget {
  const LabPane({
    super.key,
    required this.userId,
    required this.access,
    required this.today,
    this.cared = const {},
    this.names = const {},
  });

  final int? userId;
  final String access;
  final DateTime today;
  final Set<int> cared;
  final Map<int, String> names;

  @override
  ConsumerState<LabPane> createState() => _LabPaneState();
}

class _LabPaneState extends ConsumerState<LabPane> {
  List<LabReport>? _reports;
  HealthFailure? _failed;
  var _round = 0;

  int? get _person => healthPersonOf(
    ref.read(healthPersonProvider),
    widget.userId,
    widget.names,
  );

  bool get _mayWrite => mayWriteHealthOf(
    _person,
    userId: widget.userId,
    access: widget.access,
    cared: widget.cared,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Sets nothing before the sign-in is there, so that it may run from
  /// [initState].
  Future<void> _load() async {
    final round = ++_round;
    await ref.read(authProvider.future);
    if (!mounted) return;
    final client = ref.read(labClientProvider);
    final person = _person;
    List<LabReport>? reports;
    HealthFailure? failed;
    if (client == null || person == null) {
      failed = HealthFailure.signedOut;
    } else {
      try {
        reports = await client.read(person);
      } on LabException catch (e) {
        failed = e.failure;
      }
    }
    if (!mounted || round != _round) return;
    setState(() {
      _reports = reports;
      _failed = failed;
    });
  }

  void _reload() {
    setState(() {
      _reports = null;
      _failed = null;
    });
    _load();
  }

  Future<void> _open([LabReport? report]) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final person = _person;
    var filed = false;
    final outcome = await context.push<LabOutcome>(
      report == null ? '/more/health/labs/new' : '/more/health/labs/edit',
      extra: LabFormArgs(
        today: widget.today,
        forUser: person == widget.userId ? null : person,
        report: report,
        onFiled: () => filed = true,
      ),
    );
    if (!mounted) return;
    if (outcome == null) {
      if (filed) _reload();
      return;
    }
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(switch (outcome) {
            LabOutcome.saved => l.healthLabSaved,
            LabOutcome.deleted => l.healthLabDeleted,
            LabOutcome.gone => l.healthFailGone,
          }),
        ),
      );
    _reload();
  }

  void _trend(LabResult result) {
    final reports = _reports;
    if (reports == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => LabTrendSheet(
        analyte: result.analyte,
        unit: result.unit,
        points: labTrend(reports, result.analyte),
        today: widget.today,
      ),
    );
  }

  // The part is one child of a list: without this a screen reader reads
  // every text of it as one node, before its buttons.
  @override
  Widget build(BuildContext context) =>
      Semantics(explicitChildNodes: true, child: _build(context));

  Widget _build(BuildContext context) {
    final l = context.l10n;
    ref.watch(healthPersonProvider);
    final reports = _reports;
    final failed = _failed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HealthPersonPicker(
          userId: widget.userId,
          person: _person,
          names: widget.names,
          mayWrite: _mayWrite,
          onChanged: (chosen) {
            ref.read(healthPersonProvider.notifier).choose(chosen);
            _reload();
          },
        ),
        if (reports != null && _mayWrite)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                key: const ValueKey('lab add'),
                onPressed: () => _open(),
                icon: const Icon(Icons.add),
                label: Text(l.healthLabAdd),
              ),
            ),
          ),
        if (failed != null)
          HealthLoadFailed(
            failure: failed,
            fallback: l.healthLabLoadError,
            onRetry: _reload,
          )
        else if (reports == null)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (reports.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 48),
            child: EmptyState(
              icon: Icons.science_outlined,
              title: l.healthLabEmptyTitle,
              description: l.healthLabEmptyBody,
            ),
          )
        else ...[
          SectionHeader(l.healthLabReportsTitle),
          for (final (index, report) in reports.indexed)
            _ReportCard(
              key: ValueKey('lab ${report.id}'),
              report: report,
              today: widget.today,
              open: index == 0,
              onTrend: _trend,
              onEdit: _mayWrite ? () => _open(report) : null,
            ),
        ],
      ],
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    super.key,
    required this.report,
    required this.today,
    required this.open,
    required this.onTrend,
    this.onEdit,
  });

  final LabReport report;
  final DateTime today;
  final bool open;
  final ValueChanged<LabResult> onTrend;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final outside = report.outsideCount;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final results = labResultsShown(report);
    return Card.outlined(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: open,
        shape: const Border(),
        title: Row(
          children: [
            Text(
              labDayText(report.reportDate, today),
              style: theme.textTheme.titleMedium,
            ),
            if (outside > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 14,
                      color: scheme.onTertiaryContainer,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      l.healthLabAbnormal(outside),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onTertiaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        subtitle: Text(
          [
            ?report.labName,
            l.healthLabAnalyteCount(report.results.length),
          ].join('\n'),
        ),
        childrenPadding: const EdgeInsets.only(bottom: 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (report.note case final String note)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(note, style: muted),
            ),
          if (results.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(l.healthLabNoAnalytes, style: muted),
            ),
          for (final result in results)
            _ResultTile(result: result, onTap: () => onTrend(result)),
          if (onEdit != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  key: ValueKey('lab edit ${report.id}'),
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(l.healthLabEdit),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({required this.result, required this.onTap});

  final LabResult result;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final reference = labReferenceText(l, result.refLow, result.refHigh);
    return Semantics(
      hint: l.healthLabTrendShowFor(result.analyte),
      child: ListTile(
        key: ValueKey('lab result ${result.id}'),
        dense: true,
        title: Text(result.analyte),
        subtitle: reference == null && result.flag == null
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (reference != null)
                        Text(l.healthLabReference(reference)),
                      LabFlag(flag: result.flag),
                    ],
                  ),
                  if (labPosition(result.value, result.refLow, result.refHigh)
                      case final position?)
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 2),
                      child: LabRangeBar(
                        key: ValueKey('lab range ${result.id}'),
                        position: position,
                        color: labFlagColor(scheme, result.flag),
                      ),
                    ),
                ],
              ),
        trailing: Text(
          labValueText(l, result.value, result.unit),
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(color: result.outside ? scheme.tertiary : null),
        ),
        onTap: onTap,
      ),
    );
  }
}

/// A value on its reference: the reference as a band, the value as a point.
/// Not for the screen reader; the row says value, reference and flag.
class LabRangeBar extends StatelessWidget {
  const LabRangeBar({super.key, required this.position, required this.color});

  final LabPosition position;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 240),
      child: CustomPaint(
        size: const Size(double.infinity, 12),
        painter: _LabRangePainter(
          position: position,
          rtl: Directionality.of(context) == TextDirection.rtl,
          track: scheme.outlineVariant,
          band: scheme.outline,
          point: color,
          surface: scheme.surface,
        ),
      ),
    );
  }
}

class _LabRangePainter extends CustomPainter {
  const _LabRangePainter({
    required this.position,
    required this.rtl,
    required this.track,
    required this.band,
    required this.point,
    required this.surface,
  });

  final LabPosition position;
  final bool rtl;
  final Color track;
  final Color band;
  final Color point;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    double x(double share) => size.width * (rtl ? 1 - share : share);
    void line(double from, double to, double height, Color color) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromPoints(
              Offset(x(from), middle - height / 2),
              Offset(x(to), middle + height / 2),
            ),
            Radius.circular(height / 2),
          ),
          Paint()..color = color,
        );
    line(0, 1, 2, track);
    line(position.from, position.to, 4, band);
    final at = Offset(x(position.point), middle);
    canvas
      ..drawCircle(at, 6, Paint()..color = surface)
      ..drawCircle(at, 4.5, Paint()..color = point);
  }

  @override
  bool shouldRepaint(_LabRangePainter old) =>
      old.position != position ||
      old.rtl != rtl ||
      old.track != track ||
      old.band != band ||
      old.point != point ||
      old.surface != surface;
}
