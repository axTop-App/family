import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';

import '../../core/budget/budget.dart';
import '../../core/look/clock.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../../l10n/app_localizations.dart';
import 'budget_conversion_note.dart';
import 'budget_providers.dart';
import 'budget_screen.dart' show BudgetMonthName;

/// The day [steps] stretches of [range] after [anchor], for months that
/// start on [startDay].
DateTime budgetAnchorShift(
  BudgetRange range,
  DateTime anchor,
  int steps, [
  int startDay = budgetFirstDay,
]) {
  final month = budgetMonthOf(anchor, startDay);
  return switch (range) {
    BudgetRange.week => DateTime(
      anchor.year,
      anchor.month,
      anchor.day + 7 * steps,
    ),
    BudgetRange.month => budgetMonthDays(
      budgetMonthShift(month, steps),
      startDay,
    ).first,
    BudgetRange.year => budgetMonthDays(
      '${'${budgetMonthDate(month).year + steps}'.padLeft(4, '0')}-01',
      startDay,
    ).first,
  };
}

/// What a category may cost, beside what it did: red once it is over.
class _Target extends StatelessWidget {
  const _Target({
    required this.amount,
    required this.spent,
    required this.target,
  });

  final String amount;
  final int spent;
  final int target;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    return Text(
      l.budgetPlanTargetOf(amount),
      semanticsLabel: l.budgetPlanTargetSr(
        amount,
        target > 0 ? '${(spent * 100 / target).round()} %' : '–',
      ),
      textAlign: TextAlign.end,
      style: theme.textTheme.bodySmall?.copyWith(
        color: target > 0 && spent > target
            ? theme.colorScheme.error
            : theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// The share of a category as a bar, with a mark where its [target] lies.
class _ShareBar extends StatelessWidget {
  const _ShareBar({required this.share, this.target});

  final double share;
  final double? target;

  @override
  Widget build(BuildContext context) {
    final bar = LinearProgressIndicator(value: share);
    return switch (target) {
      null => bar,
      final target => SizedBox(
        height: 12,
        child: Stack(
          children: [
            Align(child: bar),
            Align(
              alignment: AlignmentDirectional(target * 2 - 1, 0),
              child: Container(
                key: const ValueKey('budget target'),
                width: 3,
                height: 12,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    };
  }
}

/// "Auswertung": a week, a month or a year with its sums, the stretch
/// before, the course and the categories. Only with a connection.
class BudgetStatsScreen extends ConsumerStatefulWidget {
  const BudgetStatsScreen({super.key});

  @override
  ConsumerState<BudgetStatsScreen> createState() => _BudgetStatsScreenState();
}

class _BudgetStatsScreenState extends ConsumerState<BudgetStatsScreen> {
  var _range = BudgetRange.month;
  DateTime? _anchor;

  String _label(
    AppLocalizations l,
    DateTime anchor,
    BudgetStats? stats,
    int startDay,
  ) {
    final named = budgetMonthDate(budgetMonthOf(anchor, startDay));
    switch (_range) {
      case BudgetRange.year:
        return DateFormat.y(l.localeName).format(named);
      case BudgetRange.month:
        return DateFormat.yMMMM(l.localeName).format(named);
      case BudgetRange.week:
        final from = DateTime.tryParse(stats?.from ?? '');
        final to = DateTime.tryParse(stats?.to ?? '');
        if (from == null || to == null) return numericDate(anchor);
        return '${numericDayMonth(from)} – ${numericDate(to)}';
    }
  }

  /// The days a month or a year covers where they are not those of the
  /// calendar.
  BudgetDays? _days(DateTime anchor, int startDay) {
    if (_range == BudgetRange.week || startDay == budgetFirstDay) return null;
    final month = budgetMonthOf(anchor, startDay);
    if (_range == BudgetRange.month) return budgetMonthDays(month, startDay);
    final year = month.substring(0, 4);
    return (
      first: budgetMonthDays('$year-01', startDay).first,
      last: budgetMonthDays('$year-12', startDay).last,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final now = ref.watch(budgetTodayProvider);
    final anchor = _anchor ?? DateTime(now.year, now.month, now.day);
    final scope = ref.watch(budgetScopeProvider);
    final key = (_range, anchor, scope);
    final stats = ref.watch(budgetStatsProvider(key));
    final startDay =
        stats.value?.startDay ?? ref.watch(budgetHeldProvider).startDay;

    void shift(int steps) => setState(
      () => _anchor = budgetAnchorShift(_range, anchor, steps, startDay),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l.budgetStats)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SegmentedButton<BudgetRange>(
              segments: [
                ButtonSegment(
                  value: BudgetRange.week,
                  label: Text(l.budgetRangeWeek),
                ),
                ButtonSegment(
                  value: BudgetRange.month,
                  label: Text(l.budgetRangeMonth),
                ),
                ButtonSegment(
                  value: BudgetRange.year,
                  label: Text(l.budgetRangeYear),
                ),
              ],
              selected: {_range},
              onSelectionChanged: (choice) =>
                  setState(() => _range = choice.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                IconButton(
                  tooltip: l.budgetEarlier,
                  onPressed: () => shift(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: BudgetMonthName(
                    _label(l, anchor, stats.value, startDay),
                    days: _days(anchor, startDay),
                  ),
                ),
                IconButton(
                  tooltip: l.budgetLater,
                  onPressed: () => shift(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          ...switch (stats) {
            AsyncData(:final value) => _parts(context, value),
            AsyncError(:final error) => [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Text(
                      budgetFailureText(l, error),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => ref.invalidate(budgetStatsProvider(key)),
                      child: Text(l.retry),
                    ),
                  ],
                ),
              ),
            ],
            _ => [
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
          },
        ],
      ),
    );
  }

  List<Widget> _parts(BuildContext context, BudgetStats stats) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final currency = ref.watch(householdCurrencyProvider).value ?? 'EUR';
    final categories = ref.watch(budgetHeldProvider).categories;
    String money(int cents, {bool sign = false}) =>
        budgetAmountText(cents, currency, l.localeName, sign: sign);

    Widget figure(String label, int now, int before, {bool sign = false}) =>
        Expanded(
          child: Semantics(
            container: true,
            child: Column(
              children: [
                Text(label, style: theme.textTheme.labelMedium),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    money(now, sign: sign),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l.budgetCompared(money(before, sign: sign)),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );

    final expenses = [
      for (final item in stats.categories)
        if (item.expenses != 0) item,
    ]..sort((a, b) => a.expenses.compareTo(b.expenses));
    final income = [
      for (final item in stats.categories)
        if (item.income != 0) item,
    ]..sort((a, b) => b.income.compareTo(a.income));

    List<Widget> shares(String title, List<BudgetCategoryTotal> items) {
      if (items.isEmpty) return const [];
      final total = items.fold<int>(
        0,
        (sum, item) => sum + (item.income + item.expenses).abs(),
      );
      int? targetOf(BudgetCategoryTotal item) =>
          item.expenses < 0 ? stats.plans[item.category] : null;
      // With a plan the bars stand on one scale with their targets, so that a
      // target beyond the largest amount still has its place.
      final planned = items.any((item) => targetOf(item) != null);
      final full = planned
          ? items.fold<int>(
              0,
              (most, item) => math.max(
                most,
                math.max(
                  (item.income + item.expenses).abs(),
                  targetOf(item) ?? 0,
                ),
              ),
            )
          : total;
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
          child: Text(title, style: theme.textTheme.titleSmall),
        ),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Semantics(
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          budgetCategoryLabel(l, categories, item.category),
                        ),
                      ),
                      Text(money(item.income + item.expenses)),
                    ],
                  ),
                  if (targetOf(item) case final target?)
                    _Target(
                      amount: money(target),
                      spent: (item.income + item.expenses).abs(),
                      target: target,
                    ),
                  const SizedBox(height: 4),
                  ExcludeSemantics(
                    child: _ShareBar(
                      share: full == 0
                          ? 0
                          : (item.income + item.expenses).abs() / full,
                      target: switch (targetOf(item)) {
                        final target? when full > 0 => target / full,
                        _ => null,
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
      ];
    }

    final empty =
        stats.totals.income == 0 &&
        stats.totals.expenses == 0 &&
        stats.categories.isEmpty;
    return [
      Card(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              figure(
                l.budgetIncome,
                stats.totals.income,
                stats.comparison.income,
              ),
              figure(
                l.budgetExpenses,
                stats.totals.expenses,
                stats.comparison.expenses,
              ),
              figure(
                l.budgetBalance,
                stats.totals.balance,
                stats.comparison.balance,
                sign: true,
              ),
            ],
          ),
        ),
      ),
      BudgetConversionNote(budgetConversionText(l, stats.conversion)),
      BudgetConversionNote(
        budgetPreviousConversionText(
          l,
          stats.comparisonConversion,
          l.budgetCompared,
          current: stats.conversion,
        ),
      ),
      if (empty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text(l.budgetStatsEmpty, textAlign: TextAlign.center),
        )
      else ...[
        Semantics(
          label: l.budgetChart,
          image: true,
          excludeSemantics: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: SizedBox(
              height: 180,
              child: CustomPaint(
                painter: BudgetBarsPainter(
                  series: stats.series,
                  labels: _axis(l, stats),
                  income: scheme.primary,
                  expenses: scheme.error,
                  text: theme.textTheme.labelSmall!.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  line: scheme.outlineVariant,
                ),
              ),
            ),
          ),
        ),
        ...shares(l.budgetExpensesByCategory, expenses),
        ...shares(l.budgetIncomeByCategory, income),
      ],
    ];
  }

  /// What stands under each bar; empty where nothing should, or where the
  /// server names a period the app does not read.
  List<String> _axis(AppLocalizations l, BudgetStats stats) {
    String named(String pattern, String date) {
      final day = DateTime.tryParse(date);
      return day == null ? '' : DateFormat(pattern, l.localeName).format(day);
    }

    return [
      for (final (index, period) in stats.series.indexed)
        switch (stats.range) {
          BudgetRange.week => named('E', period.period),
          BudgetRange.month =>
            index == 0 || (index + 1) % 5 == 0
                ? '${DateTime.tryParse(period.period)?.day ?? ''}'
                : '',
          BudgetRange.year => named('MMMMM', '${period.period}-01'),
        },
    ];
  }
}

/// Income above the middle line, expenses below, one pair a period.
class BudgetBarsPainter extends CustomPainter {
  BudgetBarsPainter({
    required this.series,
    required this.labels,
    required this.income,
    required this.expenses,
    required this.text,
    required this.line,
  });

  final List<BudgetPeriod> series;
  final List<String> labels;
  final Color income;
  final Color expenses;
  final TextStyle text;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    if (series.isEmpty) return;
    const labelSpace = 18.0;
    final height = size.height - labelSpace;
    final middle = height / 2;
    final largest = series.fold<int>(
      1,
      (most, p) => math.max(most, math.max(p.income, p.expenses.abs())),
    );
    final slot = size.width / series.length;
    final bar = math.max(1.0, slot * 0.6);
    canvas.drawLine(
      Offset(0, middle),
      Offset(size.width, middle),
      Paint()
        ..color = line
        ..strokeWidth = 1,
    );
    for (final (index, period) in series.indexed) {
      final left = slot * index + (slot - bar) / 2;
      final up = middle * period.income / largest;
      final down = middle * period.expenses.abs() / largest;
      if (up > 0) {
        canvas.drawRect(
          Rect.fromLTWH(left, middle - up, bar, up),
          Paint()..color = income,
        );
      }
      if (down > 0) {
        canvas.drawRect(
          Rect.fromLTWH(left, middle, bar, down),
          Paint()..color = expenses,
        );
      }
      final label = index < labels.length ? labels[index] : '';
      if (label.isEmpty) continue;
      final painter = TextPainter(
        text: TextSpan(text: label, style: text),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        Offset(slot * index + (slot - painter.width) / 2, height + 4),
      );
    }
  }

  @override
  bool shouldRepaint(BudgetBarsPainter old) =>
      old.series != series ||
      old.income != income ||
      old.expenses != expenses ||
      old.text != text;
}
